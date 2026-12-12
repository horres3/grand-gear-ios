import GrandGearSim

enum RayTask: Int, CaseIterable {
    case yard, gearbox, docks, suspension, ring, purple, boss

    var chapter: Int { [0, 1, 1, 2, 2, 3, 3][rawValue] }

    var inGarage: Bool { self == .gearbox || self == .suspension || self == .purple }

    var titleKey: String { "grand_gear_task_\(["yard", "gearbox", "docks", "suspension", "ring", "purple", "boss"][rawValue])" }
}

enum TaskState: Equatable {
    case done, now, later
}

enum RayTasks {
    static func current(wins: Int, ecu: Double, gearbox: Double, suspension: Double, purple: Double) -> RayTask? {
        switch wins {
        case 0: return .yard
        case 1: return gearbox <= 0 ? .gearbox : .docks
        case 2: return suspension <= 0 ? .suspension : .ring
        case 3: return Swift.min(ecu, Swift.min(gearbox, suspension)) < purple ? .purple : .boss
        default: return nil
        }
    }

    static func shown(_ state: Onboarding?) -> Bool { state?.inPrologue != true }

    static func state(_ task: RayTask, now: RayTask?) -> TaskState {
        guard let now, task.rawValue >= now.rawValue else { return .done }
        return task == now ? .now : .later
    }
}

struct KingOdds: Equatable {
    let auto: Double
    let lights: Double
    let next: Double?
}

struct Shares: Equatable {
    let ecu: Double
    let gearbox: Double
    let suspension: Double
}

struct Lap {
    let time: Double
    let finishSpeed: Double
}

enum KingOddsCalc {
    static let tuneStepPercent = 30
    static let tuneStep = Double(tuneStepPercent) / 100.0
    private static let launchS = 0.05

    static func run(_ car: CarConfig, distance: Double, suspension: SuspensionConfig, onLights: Bool) throws -> Lap {
        let race = try Race(car: car, distanceM: distance, input: RaceInput(autoShift: !onLights), suspension: suspension)
        while !race.finished {
            let up = onLights && !race.shifting && race.rpm >= car.shiftLightRpm && race.gear < race.gearCount - 1 && race.time > launchS
            race.step(throttle: 1.0, shift: up ? 1 : 0)
        }
        let result = race.result()
        guard let time = result.timeFinish else { throw SimError("odds: the car never finishes") }
        return Lap(time: time, finishSpeed: result.finishSpeedMs)
    }

    static func gap(_ player: Lap, _ opponentTime: Double) -> Double { (opponentTime - player.time) * player.finishSpeed }

    static func nextShares(_ task: RayTask?, _ now: Shares, purple: Double) -> Shares? {
        switch task {
        case .yard?: return now.ecu < tuneStep ? Shares(ecu: tuneStep, gearbox: now.gearbox, suspension: now.suspension) : nil
        case .gearbox?: return Shares(ecu: now.ecu, gearbox: Swift.max(now.gearbox, tuneStep), suspension: now.suspension)
        case .suspension?: return Shares(ecu: now.ecu, gearbox: now.gearbox, suspension: Swift.max(now.suspension, tuneStep))
        case .purple?: return Shares(ecu: Swift.max(now.ecu, purple), gearbox: Swift.max(now.gearbox, purple), suspension: Swift.max(now.suspension, purple))
        default: return nil
        }
    }

    static func upgrade(_ car: CarConfig, _ now: Shares, _ next: Shares, tune: TuneConfig, suspension: SuspensionConfig) throws -> CarConfig {
        var out = car
        if next.ecu > now.ecu {
            out.ecu = try ShareBuild.flashed(car, ecuShare: next.ecu, tune: tune).ecu
        }
        if next.gearbox > now.gearbox { out = try GearboxCheck.withShare(out, share: next.gearbox) }
        if next.suspension > now.suspension { out.suspension = try SuspensionCheck.shareSetup(out, suspension, share: next.suspension) }
        return out
    }
}

final class KingOddsBook {
    private let car: CarConfig
    private let upgraded: CarConfig?
    private let suspension: SuspensionConfig
    private var laps: [Double: [Lap?]] = [:]

    init(_ car: CarConfig, now: Shares, next: Shares?, tune: TuneConfig, suspension: SuspensionConfig) throws {
        self.car = car
        self.suspension = suspension
        upgraded = try next.map { try KingOddsCalc.upgrade(car, now, $0, tune: tune, suspension: suspension) }
    }

    func odds(distance: Double, opponentTime: Double) throws -> KingOdds {
        let l: [Lap?]
        if let known = laps[distance] {
            l = known
        } else {
            l = [
                try KingOddsCalc.run(car, distance: distance, suspension: suspension, onLights: false),
                try KingOddsCalc.run(car, distance: distance, suspension: suspension, onLights: true),
                try upgraded.map { try KingOddsCalc.run($0, distance: distance, suspension: suspension, onLights: true) },
            ]
            laps[distance] = l
        }
        guard let auto = l[0], let lights = l[1] else { throw SimError("odds: the laps are missing") }
        return KingOdds(
            auto: KingOddsCalc.gap(auto, opponentTime), lights: KingOddsCalc.gap(lights, opponentTime), next: l[2].map { KingOddsCalc.gap($0, opponentTime) }
        )
    }
}
