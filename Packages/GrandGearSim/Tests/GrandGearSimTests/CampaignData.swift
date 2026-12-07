import Foundation
import GrandGearSim
import XCTest

final class CampaignWorld {
    private static var cached: CampaignWorld?

    static func load() throws -> CampaignWorld {
        if let world = cached { return world }
        let world = try CampaignWorld()
        cached = world
        return world
    }

    static let manualFrom = 0.80
    static let manualStep = 0.005

    let text: String
    let full: CampaignConfig
    let tune: TuneConfig
    let suspension: SuspensionConfig
    let cars: [String: CarConfig]
    let economy: EconomyConfig
    let works: EngineWorksConfig
    private var times: [String: Double] = [:]

    private init() throws {
        text = try SharedData.text("assets/campaign/campaign.json")
        full = try CampaignLoader.fromJson(text)
        tune = try TuneLoader.fromJson(try SharedData.text("assets/tune/stage1.json"))
        suspension = try SharedData.suspension()
        let names = try FileManager.default.contentsOfDirectory(atPath: SharedData.root.appendingPathComponent("assets/cars").path)
        var cars: [String: CarConfig] = [:]
        for name in names where name.hasSuffix(".json") {
            let car = try CarLoader.fromJson(try SharedData.text("assets/cars/\(name)"))
            cars[car.id] = car
        }
        self.cars = cars
        economy = try EconomyData.config()
        works = try EngineWorksLoader.fromJson(try SharedData.text("assets/tune/engineworks.json"))
    }

    func time(_ race: CampaignRace) throws -> Double {
        if let time = times[race.id] { return time }
        let time = try ShareBuild.opponentTime(race, cars: cars, tune: tune, suspension: suspension, works: works)
        times[race.id] = time
        return time
    }

    func built(_ carId: String, _ ecu: Double, _ gearbox: Double, _ suspension: Double) throws -> CarConfig {
        try ShareBuild.car(
            try XCTUnwrap(cars[carId]), ecuShare: ecu, gearboxShare: gearbox, suspensionShare: suspension, tune: tune, suspension: self.suspension
        )
    }

    func auto(_ car: CarConfig, _ race: CampaignRace) throws -> Double {
        try XCTUnwrap(try simulate(car, RaceInput(), distanceM: race.distance.meters, suspension: suspension).timeFinish)
    }

    func hand(_ car: CarConfig, _ race: CampaignRace, _ shiftRpm: Double) throws -> Double {
        let run = try Race(car: car, distanceM: race.distance.meters, input: RaceInput(autoShift: false), suspension: suspension)
        while !run.finished {
            let up = !run.shifting && run.rpm >= shiftRpm && run.gear < run.gearCount - 1 && run.time > 0.05
            run.step(throttle: 1.0, shift: up ? 1 : 0)
        }
        return try XCTUnwrap(run.result().timeFinish)
    }

    func lights(_ car: CarConfig, _ race: CampaignRace) throws -> Double {
        try hand(car, race, car.shiftLightRpm)
    }

    func bestHand(_ car: CarConfig, _ race: CampaignRace) throws -> Double {
        var best = Double.greatestFiniteMagnitude
        var shiftAt = CampaignWorld.manualFrom
        while shiftAt <= 1.0 + 1e-9 {
            best = Swift.min(best, try hand(car, race, car.engine.redlineRpm * shiftAt))
            shiftAt += CampaignWorld.manualStep
        }
        return best
    }
}

func savedCampaign(_ text: String) throws -> CampaignSnapshot {
    try CampaignSave.fromMap(try XCTUnwrap(try Json.parse(text).object))
}

extension Campaign {
    func finish(_ index: Int, _ playerTime: Double, _ opponentTime: Double, _ economy: Economy) throws -> CampaignOutcome {
        try finish(index, playerTime: playerTime, opponentTime: opponentTime, economy: economy)
    }

    func finish(_ index: Int, _ playerTime: Double, _ opponentTime: Double, _ economy: Economy, _ carId: String, _ startMs: Int64, _ nowMs: Int64) throws -> CampaignOutcome {
        try finish(index, playerTime: playerTime, opponentTime: opponentTime, economy: economy, carId: carId, startMs: startMs, nowMs: nowMs)
    }

    func states() throws -> [StopState] {
        try (0..<size).map { try state($0) }
    }

    func mapStates() throws -> [StopState] {
        try (0..<mapCount).map { try mapState($0) }
    }
}

extension CampaignRace {
    func with(prizeCar: String?? = .none, onlyCar: String?? = .none, works: [String: Double]? = nil) throws -> CampaignRace {
        try CampaignRace(
            id: id, carId: carId, paint: paint, distance: distance, ecuShare: ecuShare, gearboxShare: gearboxShare, suspensionShare: suspensionShare,
            bonus: bonus, prizeCar: prizeCar ?? self.prizeCar, repeatReward: repeatReward, onlyCar: onlyCar ?? self.onlyCar, works: works ?? self.works
        )
    }
}

extension CampaignConfig {
    func with(races: [CampaignRace]? = nil, maps: [CampaignMap]? = nil) throws -> CampaignConfig {
        try CampaignConfig(playerCar: playerCar, races: races ?? self.races, heat: heat, maps: maps ?? self.maps)
    }
}

func won(_ firstWin: Bool, _ bonus: Int, _ prizeCar: String?, _ marginS: Double, unpaid: Bool = false, box: BoxGrant? = nil) -> CampaignOutcome {
    .won(CampaignWin(firstWin: firstWin, bonus: bonus, prizeCar: prizeCar, marginS: marginS, unpaid: unpaid, box: box))
}

func refusal(_ block: () throws -> Void, file: StaticString = #filePath, line: UInt = #line) -> String {
    do {
        try block()
        XCTFail("no refusal", file: file, line: line)
        return ""
    } catch {
        return "\(error)"
    }
}
