import GrandGearSim
import XCTest

final class GearboxTests: XCTestCase {
    private static let rearDriveCars = ["kaze_sx2", "apex_ultra", "zephyr_37", "vanguard_v8"]
    private static let allCars = rearDriveCars + ["horizon_gtx"]
    private static let searchSteps = 8.0
    private static let searchSlackS = 0.005
    private static let maxSteps = 100_000

    private func text() throws -> String { try SharedData.text("assets/tune/gearbox.json") }

    private func cfg() throws -> GearboxConfig { try GearboxLoader.fromJson(try text()) }

    private func half(_ car: CarConfig) throws -> Double { try XCTUnwrap(try simulate(car, RaceInput(), distanceM: Sim.halfMileM).timeFinish) }

    private func mile(_ car: CarConfig) throws -> Double { try XCTUnwrap(try simulate(car, RaceInput(), distanceM: Sim.mileM).timeFinish) }

    @discardableResult
    private func stepsTo(_ run: GearboxRun, _ zone: FlashZone) throws -> Int {
        var n = 0
        while run.zone != zone {
            run.step(press: false)
            n += 1
            if run.finished { throw SimError("the needle never reached \(zone)") }
        }
        return n
    }

    private func shiftIn(_ run: GearboxRun, _ zone: FlashZone) throws {
        try stepsTo(run, zone)
        run.step(press: true)
    }

    private func withBest(_ car: CarConfig, _ best: GearSet) throws -> CarConfig {
        try CarConfig(
            id: car.id, name: car.name, body: car.body, engine: car.engine, transmission: car.transmission, ecu: car.ecu, suspension: car.suspension,
            shiftRpm: car.shiftRpm, bestGears: best, shiftLightRpm: car.shiftLightRpm
        )
    }

    func testShareZeroIsTheFactoryGearboxAndBestGearsFitTheSpan() throws {
        let gearbox = try cfg()
        for id in GearboxTests.allCars {
            let c = try SharedData.car(id)
            try gearbox.check(c)
            XCTAssertEqual(c.transmission, try GearboxCheck.shareGears(c, share: 0.0), id)
            XCTAssertEqual(try half(c), try half(try GearboxCheck.withShare(c, share: 0.0)), id)
            XCTAssertEqual(c.bestGears.gearRatios, try GearboxCheck.shareGears(c, share: 1.0).gearRatios, id)
        }
        let kaze = try SharedData.car("kaze_sx2")
        XCTAssertThrowsError(try GearboxCheck.shareGears(kaze, share: 1.1))
        XCTAssertThrowsError(
            try gearbox.check(try withBest(kaze, GearSet(gearRatios: kaze.bestGears.gearRatios, finalDrive: kaze.transmission.finalDrive * 0.8)))
        )
        let car = try SharedData.text("assets/cars/kaze_sx2.json")
        XCTAssertThrowsError(try CarLoader.fromJson(car.replacingOccurrences(of: "\"bestGears\"", with: "\"otherGears\"")))
    }

    func testABiggerShareIsFasterOnBothDistances() throws {
        for id in GearboxTests.rearDriveCars {
            let c = try SharedData.car(id)
            let cars = try [0.0, 0.3, 0.5, 1.0].map { try GearboxCheck.withShare(c, share: $0) }
            let halves = try cars.map(half)
            let miles = try cars.map(mile)
            XCTAssertTrue(zip(halves, halves.dropFirst()).allSatisfy { $1 < $0 }, id)
            XCTAssertTrue(zip(miles, miles.dropFirst()).allSatisfy { $1 < $0 }, id)
            XCTAssertGreaterThanOrEqual(try half(c) - halves[1], 0.05, id)
        }
    }

    func testTheTunedGearboxKeepsItsShareWhenTheCarIsCopied() throws {
        let kaze = try SharedData.car("kaze_sx2")
        let tuned = try GearboxCheck.withShare(kaze, share: 0.5)
        XCTAssertEqual(kaze.transmission, tuned.factoryTransmission)
        XCTAssertEqual(try GearboxCheck.shareGears(kaze, share: 0.3), try GearboxCheck.shareGears(tuned, share: 0.3))
    }

    func testNoSingleStepInsideTheSpanBeatsTheBestGears() throws {
        let gearbox = try cfg()
        for id in GearboxTests.allCars {
            let c = try SharedData.car(id)
            let factory = c.transmission
            let best = try GearboxCheck.withShare(c, share: 1.0)
            let bestTime = try half(best) + mile(best)
            for i in -1..<factory.gearRatios.count {
                for dir in [-1.0, 1.0] {
                    let from = i < 0 ? factory.finalDrive : factory.gearRatios[i]
                    let now = i < 0 ? best.transmission.finalDrive : best.transmission.gearRatios[i]
                    let moved = now + dir * from * gearbox.span / GearboxTests.searchSteps
                    if abs(moved / from - 1) > gearbox.span { continue }
                    var ratios = best.transmission.gearRatios
                    if i >= 0 { ratios[i] = moved }
                    let tr = try TransmissionSpec(
                        gearRatios: ratios, finalDrive: i < 0 ? moved : best.transmission.finalDrive, efficiency: best.transmission.efficiency,
                        shiftTimeS: best.transmission.shiftTimeS, autoShiftTimeS: best.transmission.autoShiftTimeS
                    )
                    if !zip(tr.gearRatios, tr.gearRatios.dropFirst()).allSatisfy({ $0 >= $1 * gearbox.minGap }) { continue }
                    var other = best
                    other.transmission = tr
                    XCTAssertGreaterThanOrEqual(try half(other) + mile(other), bestTime - GearboxTests.searchSlackS, "\(id) number \(i) dir \(dir)")
                }
            }
        }
    }

    func testTheSameSeedAndPressesGiveTheSameRun() throws {
        let gearbox = try cfg()
        let presses = [250, 480, 700, 880]
        let a = try GearboxRun.replay(gearbox, seed: 9, shifts: 4, presses: presses, maxSteps: GearboxTests.maxSteps)
        let b = try GearboxRun.replay(gearbox, seed: 9, shifts: 4, presses: presses, maxSteps: GearboxTests.maxSteps)
        XCTAssertEqual(a.outcome, b.outcome)
        XCTAssertEqual(a.hits, b.hits)
        XCTAssertEqual(a.totalSteps, b.totalSteps)
    }

    func testThePurpleBandMovesWithTheSeedAndStaysInsideTheBlueZone() throws {
        let gearbox = try cfg()
        var places = Set<Double>()
        for seed in Int64(0)..<100 {
            let run = try GearboxRun(gearbox, seed: seed, shifts: 5)
            for shift in 0..<5 {
                let start = run.purpleStart(shift)
                XCTAssertTrue(start >= run.blueStart - 1e-9 && start + run.purpleWidth <= gearbox.redStart + 1e-9)
                places.insert(start)
            }
        }
        XCTAssertGreaterThan(places.count, 300)
    }

    func testBlueShiftsGiveThirtyPercentAndPurpleOnesFifty() throws {
        let gearbox = try cfg()
        let blue = try GearboxRun(gearbox, seed: 3, shifts: 4)
        for _ in 0..<4 { try shiftIn(blue, .blue) }
        XCTAssertEqual(blue.outcome, .blue)
        XCTAssertEqual(blue.share, 0.3)

        let purple = try GearboxRun(gearbox, seed: 3, shifts: 4)
        for _ in 0..<3 { try shiftIn(purple, .purple) }
        try shiftIn(purple, .blue)
        XCTAssertEqual(purple.outcome, .purple)
        XCTAssertEqual(purple.share, 0.5)

        let mixed = try GearboxRun(gearbox, seed: 3, shifts: 4)
        for _ in 0..<2 { try shiftIn(mixed, .purple) }
        for _ in 0..<2 { try shiftIn(mixed, .blue) }
        XCTAssertEqual(mixed.outcome, .blue)
        XCTAssertEqual(mixed.hits, [.purple, .purple, .blue, .blue])
    }

    func testAnEarlyShiftRepeatsTheGearAndTheSecondOneEndsTheRun() throws {
        let run = try GearboxRun(try cfg(), seed: 3, shifts: 4)
        try shiftIn(run, .blue)
        for _ in 0..<20 { run.step(press: false) }
        run.step(press: true)
        XCTAssertEqual(run.lastPress, .grey)
        XCTAssertEqual(run.attemptsLeft, 1)
        XCTAssertEqual(run.shift, 1)
        XCTAssertEqual(run.steps, 0)
        XCTAssertEqual(run.outcome, .running)
        run.step(press: true)
        XCTAssertEqual(run.outcome, .nothing)
        XCTAssertEqual(run.share, 0.0)
    }

    func testALateShiftOrNoShiftBurnsThePart() throws {
        let gearbox = try cfg()
        let late = try GearboxRun(gearbox, seed: 3, shifts: 4)
        try shiftIn(late, .red)
        XCTAssertEqual(late.outcome, .burned)

        let idle = try GearboxRun(gearbox, seed: 3, shifts: 4)
        var steps = 0
        while !idle.finished {
            idle.step(press: false)
            steps += 1
        }
        XCTAssertEqual(idle.outcome, .burned)
        XCTAssertEqual(steps, gearbox.sweepSteps(0))
        XCTAssertEqual(idle.share, 0.0)
    }

    func testEveryNextGearSweepsFaster() throws {
        let gearbox = try cfg()
        let steps = (0..<5).map { gearbox.sweepSteps($0) }
        XCTAssertEqual(steps[0], Int((gearbox.sweepS / Sim.dt + 0.5).rounded(.down)))
        XCTAssertTrue(zip(steps, steps.dropFirst()).allSatisfy { $1 < $0 }, "\(steps)")
        let run = try GearboxRun(gearbox, seed: 3, shifts: 5)
        let first = try stepsTo(run, .blue)
        run.step(press: true)
        let second = try stepsTo(run, .blue)
        XCTAssertLessThan(second, first)
    }

    func testTheSharesMatchTheEcuFlashBarAndBrokenNumbersAreRefused() throws {
        let gearbox = try cfg()
        let bar = try FlashBarLoader.fromJson(try SharedData.text("assets/tune/flashbar.json"))
        XCTAssertEqual(bar.blueShare, gearbox.blueShare)
        XCTAssertEqual(bar.purpleShare, gearbox.purpleShare)
        XCTAssertEqual(bar.attempts, gearbox.attempts)
        let original = try text()
        func load(_ from: String, _ to: String) throws -> GearboxConfig {
            XCTAssertTrue(original.contains(from), from)
            return try GearboxLoader.fromJson(original.replacingOccurrences(of: from, with: to))
        }
        XCTAssertThrowsError(try load("\"purpleWidth\": 0.06", "\"purpleWidth\": 0.4"))
        XCTAssertThrowsError(try load("\"attempts\": 2", "\"attempts\": 0"))
        XCTAssertThrowsError(try load("\"sweepFactor\": 0.85", "\"sweepFactor\": 1.5"))
        XCTAssertThrowsError(try load("\"blueShare\": 0.3", "\"blueShare\": 0.7"))
        XCTAssertThrowsError(try load("\"span\": 0.12,", ""))
    }
}
