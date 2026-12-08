import GrandGearSim
import XCTest

struct BreakdownShiftAt {
    let rpm: Double
    var limiterS = 0.0
}

final class BreakdownDriver {
    var log = RunLog()
    let race: Race

    init(_ car: CarConfig, _ distanceM: Double, auto: Bool, suspension: SuspensionConfig?) throws {
        race = try Race(car: car, distanceM: distanceM, input: RaceInput(autoShift: auto), suspension: suspension)
    }

    func step(_ throttle: Double, _ shift: Int) throws {
        try log.add(throttle: throttle, shift: shift, autoShift: race.autoShift)
        race.step(throttle: throttle, shift: shift)
    }

    func toggleAuto() {
        race.autoShift = !race.autoShift
    }
}

final class BreakdownWorld {
    private static var cached: BreakdownWorld?

    static func load() throws -> BreakdownWorld {
        if let world = cached { return world }
        let world = try BreakdownWorld()
        cached = world
        return world
    }

    let campaign: CampaignWorld
    let gearbox: GearboxConfig
    var suspension: SuspensionConfig { campaign.suspension }
    var tune: TuneConfig { campaign.tune }

    private init() throws {
        campaign = try CampaignWorld.load()
        gearbox = try GearboxLoader.fromJson(try SharedData.text("assets/tune/gearbox.json"))
    }

    func build(_ id: String, _ ecu: Double, _ gear: Double, _ susp: Double) throws -> CarConfig {
        try ShareBuild.car(campaign.cars[id]!, ecuShare: ecu, gearboxShare: gear, suspensionShare: susp, tune: tune, suspension: suspension)
    }

    func stock(_ id: String) throws -> CarConfig { try build(id, 0.0, 0.0, 0.0) }

    func ceiling(_ car: CarConfig) throws -> TuneCeiling {
        try TuneCeiling.of(car, tune: tune, gearbox: gearbox, suspension: suspension)
    }

    func rival(_ id: String) throws -> Double {
        let config = campaign.full
        return try ShareBuild.opponentTime(config.races[config.indexOf(id)], cars: campaign.cars, tune: tune, suspension: suspension, works: campaign.works)
    }

    func driver(_ car: CarConfig, _ distanceM: Double, auto: Bool) throws -> BreakdownDriver {
        try BreakdownDriver(car, distanceM, auto: auto, suspension: suspension)
    }

    func autoRun(_ car: CarConfig, _ distanceM: Double) throws -> BreakdownDriver {
        let d = try driver(car, distanceM, auto: true)
        while !d.race.finished { try d.step(1.0, 0) }
        return d
    }

    func handRun(_ car: CarConfig, _ distanceM: Double, _ shifts: [BreakdownShiftAt]) throws -> BreakdownDriver {
        let d = try driver(car, distanceM, auto: false)
        let red = car.engine.redlineRpm - 1.0
        var onLimiterS = 0.0
        while !d.race.finished {
            let r = d.race
            var up = 0
            if !r.shifting && r.gear < r.gearCount - 1 && r.time > 0.05 {
                let s = shifts[r.gear]
                if s.rpm < red {
                    if r.rpm >= s.rpm { up = 1 }
                } else if r.rpm >= red && onLimiterS >= s.limiterS - 1e-9 {
                    up = 1
                }
            }
            if r.rpm >= red && !r.shifting { onLimiterS += Sim.dt } else { onLimiterS = 0.0 }
            if up == 1 { onLimiterS = 0.0 }
            try d.step(1.0, up)
        }
        return d
    }

    func lamps(_ car: CarConfig) -> [BreakdownShiftAt] {
        Array(repeating: BreakdownShiftAt(rpm: car.shiftLightRpm), count: car.transmission.gearRatios.count - 1)
    }

    func breakdown(_ car: CarConfig, _ distanceM: Double, _ d: BreakdownDriver) throws -> RunBreakdown {
        try XCTUnwrap(try RunBreakdowns.of(car, distanceM: distanceM, suspension: suspension, log: d.log, ceiling: try ceiling(car)))
    }

    func randomRun(_ car: CarConfig, _ distanceM: Double, seed: Int64, liftGas: Bool) throws -> BreakdownDriver {
        let rnd = SeedRandom(seed: seed)
        let d = try driver(car, distanceM, auto: try rnd.nextInt(bound: 2) == 0)
        let red = car.engine.redlineRpm
        let gears = car.transmission.gearRatios.count
        let targets = try (0..<gears).map { _ in 4500.0 + Double(try rnd.nextInt(bound: Int(red - 4500.0) + 1)) }
        let holds = try (0..<gears).map { _ in try rnd.nextInt(bound: 3) == 0 ? try rnd.nextInt(bound: 40) : 0 }
        let toggleAt = try rnd.nextInt(bound: 3) == 0 ? try rnd.nextInt(bound: 2400) : -1
        let liftFrom = liftGas ? try rnd.nextInt(bound: 2400) : -1
        let liftSteps = 1 + (try rnd.nextInt(bound: 60))
        let downAt = try rnd.nextInt(bound: 4) == 0 ? 600 + (try rnd.nextInt(bound: 1800)) : -1
        var limiterSteps = 0
        var step = 0
        while !d.race.finished {
            let r = d.race
            if step == toggleAt { d.toggleAuto() }
            let throttle = step >= liftFrom && step < liftFrom + liftSteps && liftFrom >= 0 ? 0.0 : 1.0
            var shift = 0
            if step == downAt && r.gear > 0 {
                shift = -1
            } else if !r.autoShift && !r.shifting && r.gear < gears - 1 && r.time > 0.05 {
                let target = targets[r.gear]
                if target < red - 1.0 {
                    if r.rpm >= target { shift = 1 }
                } else if r.rpm >= red - 1.0 && limiterSteps >= holds[r.gear] {
                    shift = 1
                }
            }
            if r.rpm >= red - 1.0 && !r.shifting { limiterSteps += 1 } else { limiterSteps = 0 }
            if shift != 0 { limiterSteps = 0 }
            try d.step(throttle, shift)
            step += 1
        }
        return d
    }
}

private let cleanBelowS = 0.05
private let sumEps = 1e-9

private extension RunBreakdown {
    var gas: Double { driving.compactMap { if case let .gas(s) = $0 { return s } else { return nil } }.first! }

    var shifts: [Int: (seconds: Double, rpm: Double?, limiterS: Double, reachedGear: Bool)] {
        var out: [Int: (seconds: Double, rpm: Double?, limiterS: Double, reachedGear: Bool)] = [:]
        for loss in driving {
            if case let .shift(s, gear, rpm, limiterS, reached) = loss { out[gear] = (s, rpm, limiterS, reached) }
        }
        return out
    }

    func part(_ part: TunePart) -> (seconds: Double, from: Double?, to: Double?)? {
        for loss in machine {
            if case let .part(s, p, from, to) = loss, p == part { return (s, from, to) }
        }
        return nil
    }

    var knock: Double? {
        machine.compactMap { if case let .knock(s) = $0 { return s } else { return nil } }.first
    }
}

final class BreakdownTests: XCTestCase {
    private var w: BreakdownWorld!

    override func setUpWithError() throws {
        w = try BreakdownWorld.load()
    }

    func testTheLogKeepsGasShiftAndAuto() throws {
        var log = RunLog()
        for i in 0..<3000 { try log.add(throttle: i % 3 == 0 ? 0.0 : 1.0, shift: i % 3 - 1, autoShift: i % 2 == 0) }
        XCTAssertEqual(log.size, 3000)
        XCTAssertEqual(log.throttle(0), 0.0)
        XCTAssertEqual(log.throttle(1), 1.0)
        XCTAssertEqual(log.shift(0), -1)
        XCTAssertEqual(log.shift(1), 0)
        XCTAssertEqual(log.shift(2), 1)
        XCTAssertTrue(log.autoShift(2998))
        XCTAssertFalse(log.autoShift(2999))
    }

    func testTheLogTakesOnlyFullOrNoGasAndOneShift() {
        var log = RunLog()
        XCTAssertThrowsError(try log.add(throttle: 0.5, shift: 0, autoShift: false))
        XCTAssertThrowsError(try log.add(throttle: 1.0, shift: 2, autoShift: false))
        XCTAssertEqual(log.size, 0)
    }

    func testAShortLogLeavesTheReplayUnfinished() throws {
        var log = RunLog()
        for _ in 0..<120 { try log.add(throttle: 1.0, shift: 0, autoShift: true) }
        let race = try RunReplay.race(try w.stock("kaze_sx2"), distanceM: Sim.halfMileM, suspension: w.suspension, log: log)
        XCTAssertFalse(race.finished)
        XCTAssertEqual(race.time, 1.0, accuracy: 1e-9)
    }

    func testTheLogReplaysTheRunBitForBit() throws {
        let car = try w.stock("kaze_sx2")
        let runs = [
            try w.autoRun(car, Sim.halfMileM), try w.handRun(car, Sim.mileM, w.lamps(car)),
            try w.randomRun(car, Sim.halfMileM, seed: 7, liftGas: true),
        ]
        for d in runs {
            let again = try RunReplay.race(car, distanceM: d.race.distanceM, suspension: w.suspension, log: d.log)
            XCTAssertTrue(again.finished)
            XCTAssertEqual(d.race.result().timeFinish!.bitPattern, again.result().timeFinish!.bitPattern)
            XCTAssertEqual(d.race.result().maxRpm.bitPattern, again.result().maxRpm.bitPattern)
        }
    }

    func testStockAutoOnTheHalfMileLosesToTheYardKingByDriving() throws {
        let car = try w.stock("kaze_sx2")
        let b = try w.breakdown(car, Sim.halfMileM, try w.autoRun(car, Sim.halfMileM))
        XCTAssertEqual(b.time, 22.321, accuracy: 0.001)
        XCTAssertEqual(b.reference, 22.050, accuracy: 0.001)
        let autos = b.driving.compactMap { if case let .auto(s, n) = $0 { return (s, n) } else { return nil } }
        XCTAssertEqual(autos.count, 1)
        XCTAssertEqual(autos[0].1, 4)
        XCTAssertEqual(autos[0].0, 0.271, accuracy: 0.001)
        XCTAssertTrue(b.shifts.values.allSatisfy { $0.seconds == 0.0 })
        XCTAssertEqual(b.gas, 0.0)
        let king = try w.rival("yard")
        XCTAssertEqual(king, 22.240, accuracy: 0.001)
        XCTAssertGreaterThan(b.time, king)
        XCTAssertEqual(b.verdict(rivalTime: king, cleanBelowS: cleanBelowS), .driving)
    }

    func testStockOnTheMileCannotCatchTheDocksKingWithoutTuning() throws {
        let car = try w.stock("kaze_sx2")
        let red = car.engine.redlineRpm
        let d = try w.handRun(
            car, Sim.mileM,
            [BreakdownShiftAt(rpm: 6000.0), BreakdownShiftAt(rpm: red, limiterS: 0.25), BreakdownShiftAt(rpm: car.shiftLightRpm), BreakdownShiftAt(rpm: 5800.0)]
        )
        let b = try w.breakdown(car, Sim.mileM, d)
        XCTAssertEqual(b.time, 34.997, accuracy: 0.002)
        XCTAssertEqual(b.reference, 34.802, accuracy: 0.001)
        let shifts = b.shifts
        XCTAssertEqual(shifts[0]!.seconds, -0.048, accuracy: 0.002)
        XCTAssertEqual(shifts[1]!.seconds, 0.145, accuracy: 0.002)
        XCTAssertEqual(shifts[2]!.seconds, 0.000, accuracy: 0.002)
        XCTAssertEqual(shifts[3]!.seconds, 0.099, accuracy: 0.002)
        XCTAssertEqual(shifts[0]!.rpm!, 6000.0, accuracy: 30.0)
        XCTAssertEqual(shifts[1]!.rpm!, red)
        XCTAssertEqual(shifts[1]!.limiterS, 0.25, accuracy: 0.02)
        XCTAssertEqual(shifts[3]!.limiterS, 0.0)
        XCTAssertEqual(b.drivingS, b.time - b.reference, accuracy: sumEps)
        XCTAssertEqual(b.gas, 0.0)
        let king = try w.rival("docks")
        XCTAssertEqual(king, 34.744, accuracy: 0.001)
        XCTAssertGreaterThan(b.reference, king)
        XCTAssertEqual(b.verdict(rivalTime: king, cleanBelowS: cleanBelowS), .tune)
        XCTAssertEqual(b.part(.ecu)!.seconds, 0.798, accuracy: 0.005)
        XCTAssertEqual(b.part(.gearbox)!.seconds, 0.148, accuracy: 0.005)
        XCTAssertEqual(b.part(.suspension)!.seconds, 0.534, accuracy: 0.005)
        XCTAssertEqual(b.ceiling, 33.321, accuracy: 0.005)
        XCTAssertEqual(b.machineS, b.reference - b.ceiling, accuracy: sumEps)
    }

    func testTheSuspensionRowCarriesTheSixtyFootTimes() throws {
        let car = try w.stock("kaze_sx2")
        let b = try w.breakdown(car, Sim.halfMileM, try w.handRun(car, Sim.halfMileM, w.lamps(car)))
        let susp = b.part(.suspension)!
        let before = try w.build("kaze_sx2", 1.0, w.gearbox.purpleShare, 0.0)
        let after = try w.build("kaze_sx2", 1.0, w.gearbox.purpleShare, 1.0)
        XCTAssertEqual(susp.from!, try w.handRun(before, Sim.halfMileM, w.lamps(before)).race.result().time60ft!, accuracy: 0.002)
        XCTAssertEqual(susp.to!, try w.handRun(after, Sim.halfMileM, w.lamps(after)).race.result().time60ft!, accuracy: 0.002)
        XCTAssertLessThan(susp.to!, susp.from! - 0.1)
    }

    func testARunByTheLampsLosesNothingToDriving() throws {
        for id in ["kaze_sx2", "horizon_gtx"] {
            let car = try w.stock(id)
            for distance in [Sim.halfMileM, Sim.mileM] {
                let b = try w.breakdown(car, distance, try w.handRun(car, distance, w.lamps(car)))
                XCTAssertTrue(b.driving.allSatisfy { $0.seconds == 0.0 }, "\(id) \(distance)")
                XCTAssertFalse(b.driving.contains { if case .auto = $0 { return true } else { return false } })
            }
        }
    }

    func testRowsAddUpOnRandomRuns() throws {
        for id in ["kaze_sx2", "horizon_gtx", "vanguard_v8"] {
            let car = try w.build(id, 0.3, 0.3, 0.3)
            for seed in Int64(1)...34 {
                let distance = seed % 2 == 0 ? Sim.halfMileM : Sim.mileM
                let d = try w.randomRun(car, distance, seed: seed * 31 + Int64(id.count), liftGas: seed % 3 != 0)
                let b = try w.breakdown(car, distance, d)
                XCTAssertEqual(b.time, d.race.result().timeFinish!, "\(id) \(seed)")
                XCTAssertEqual(b.drivingS, b.time - b.reference, accuracy: sumEps, "\(id) \(seed)")
                XCTAssertEqual(b.machineS, b.reference - b.ceiling, accuracy: sumEps, "\(id) \(seed)")
                XCTAssertTrue(b.machine.allSatisfy { $0.seconds >= 0.0 }, "\(id) \(seed)")
            }
        }
    }

    func testHeldGasLeavesTheGasRowAtZero() throws {
        let car = try w.stock("kaze_sx2")
        for seed in Int64(100)...140 {
            let b = try w.breakdown(car, Sim.halfMileM, try w.randomRun(car, Sim.halfMileM, seed: seed, liftGas: false))
            XCTAssertEqual(b.gas, 0.0, "seed \(seed)")
        }
    }

    func testLiftingTheGasCostsTime() throws {
        let car = try w.stock("kaze_sx2")
        let d = try w.driver(car, Sim.halfMileM, auto: false)
        let lamp = car.shiftLightRpm
        while !d.race.finished {
            let r = d.race
            let gas = r.time >= 5.0 && r.time < 5.3 ? 0.0 : 1.0
            let up = !r.shifting && r.gear < r.gearCount - 1 && r.time > 0.05 && r.rpm >= lamp ? 1 : 0
            try d.step(gas, up)
        }
        XCTAssertEqual(try w.breakdown(car, Sim.halfMileM, d).gas, 0.244, accuracy: 0.01)
    }

    func testAMissedShiftIsARowWithoutRpm() throws {
        let car = try w.stock("kaze_sx2")
        let lamp = BreakdownShiftAt(rpm: car.shiftLightRpm)
        let d = try w.handRun(car, Sim.mileM, [lamp, lamp, lamp, BreakdownShiftAt(rpm: car.engine.redlineRpm, limiterS: 1000.0)])
        let b = try w.breakdown(car, Sim.mileM, d)
        let last = b.shifts[3]!
        XCTAssertNil(last.rpm)
        XCTAssertTrue(last.reachedGear)
        XCTAssertGreaterThan(last.seconds, 0.1)
        XCTAssertGreaterThan(last.limiterS, 1.0)
        XCTAssertEqual(b.gas, 0.0)
    }

    func testADownshiftIsItsOwnRow() throws {
        let car = try w.stock("kaze_sx2")
        let lamp = car.shiftLightRpm
        let d = try w.driver(car, Sim.halfMileM, auto: false)
        var downDone = false
        while !d.race.finished {
            let r = d.race
            var shift = 0
            if !downDone && r.gear == 3 && !r.shifting && r.time > 12.0 {
                shift = -1
                downDone = true
            } else if !r.shifting && r.gear < r.gearCount - 1 && r.time > 0.05 && r.rpm >= lamp {
                shift = 1
            }
            try d.step(1.0, shift)
        }
        let b = try w.breakdown(car, Sim.halfMileM, d)
        let downs = b.driving.compactMap { if case let .downshift(s, n) = $0 { return (s, n) } else { return nil } }
        XCTAssertEqual(downs.count, 1)
        XCTAssertEqual(downs[0].1, 1)
        XCTAssertGreaterThan(downs[0].0, 0.0)
        XCTAssertEqual(b.drivingS, b.time - b.reference, accuracy: sumEps)
        XCTAssertEqual(b.gas, 0.0)
    }

    func testKnockIsAMachineRowAndTheSafeMapDoesNotKnock() throws {
        for id in ["kaze_sx2", "apex_ultra", "horizon_gtx"] {
            var car = try w.stock(id)
            car.ecu = try w.tune.maps(try Tune(fuel: [1.06, 1.06, 1.06], ignition: [1.10, 1.10, 1.10]))
            let d = try w.handRun(car, Sim.halfMileM, w.lamps(car))
            XCTAssertTrue(d.race.detonation, id)
            let b = try w.breakdown(car, Sim.halfMileM, d)
            XCTAssertGreaterThan(b.knock!, id == "kaze_sx2" ? 1.0 : 0.5, id)
            var safe = car
            safe.ecu = try EcuClip.safe(car)
            XCTAssertFalse(try w.handRun(safe, Sim.halfMileM, w.lamps(safe)).race.detonation, id)
            XCTAssertEqual(b.machineS, b.reference - b.ceiling, accuracy: sumEps)
        }
    }

    func testKnockOnTheLampsCountsEvenIfThePlayerShiftedEarly() throws {
        var car = try w.stock("kaze_sx2")
        car.ecu = try w.tune.maps(try Tune(fuel: [1.06, 1.06, 1.06], ignition: [1.0, 1.0, 1.12]))
        let early = BreakdownShiftAt(rpm: w.tune.columnRpm(car, 5))
        let d = try w.handRun(car, Sim.halfMileM, [early, early, early, early])
        XCTAssertFalse(d.race.detonation)
        let b = try w.breakdown(car, Sim.halfMileM, d)
        XCTAssertGreaterThan(b.knock!, 0.05)
        XCTAssertEqual(b.machineS, b.reference - b.ceiling, accuracy: sumEps)
    }

    func testNoKnockRowWithoutDetonation() throws {
        let car = try w.stock("kaze_sx2")
        XCTAssertNil(try w.breakdown(car, Sim.halfMileM, try w.handRun(car, Sim.halfMileM, w.lamps(car))).knock)
    }

    func testAPartAlreadyAtTheCeilingHasNoReserve() throws {
        let car = try w.build("kaze_sx2", 1.0, w.gearbox.purpleShare, 1.0)
        let b = try w.breakdown(car, Sim.halfMileM, try w.handRun(car, Sim.halfMileM, w.lamps(car)))
        XCTAssertTrue(b.machine.allSatisfy { $0.seconds == 0.0 })
        XCTAssertEqual(b.ceiling, b.reference)
        XCTAssertEqual(b.verdict(rivalTime: nil, cleanBelowS: cleanBelowS), .clean)
    }

    func testVerdictFollowsTheBiggerSumWithoutARival() throws {
        let car = try w.stock("kaze_sx2")
        XCTAssertEqual(try w.breakdown(car, Sim.halfMileM, try w.handRun(car, Sim.halfMileM, w.lamps(car))).verdict(rivalTime: nil, cleanBelowS: cleanBelowS), .tune)
        let tuned = try w.build("kaze_sx2", 1.0, w.gearbox.purpleShare, 1.0)
        XCTAssertEqual(try w.breakdown(tuned, Sim.halfMileM, try w.autoRun(tuned, Sim.halfMileM)).verdict(rivalTime: nil, cleanBelowS: cleanBelowS), .driving)
    }

    func testATieWithTheRivalIsALoss() throws {
        let car = try w.stock("horizon_gtx")
        let b = try w.breakdown(car, Sim.mileM, try w.autoRun(car, Sim.mileM))
        XCTAssertEqual(b.verdict(rivalTime: b.time, cleanBelowS: cleanBelowS), .driving)
        XCTAssertEqual(b.verdict(rivalTime: b.reference, cleanBelowS: cleanBelowS), .tune)
    }

    func testAWonDuelStillNamesTheBiggerReserve() throws {
        let car = try w.stock("kaze_sx2")
        let b = try w.breakdown(car, Sim.halfMileM, try w.handRun(car, Sim.halfMileM, w.lamps(car)))
        let king = try w.rival("yard")
        XCTAssertLessThan(b.time, king)
        XCTAssertEqual(b.verdict(rivalTime: king, cleanBelowS: cleanBelowS), .tune)
    }

    func testWithoutSuspensionConfigThereIsNoSuspensionRow() throws {
        let car = try w.stock("kaze_sx2")
        let d = try BreakdownDriver(car, Sim.halfMileM, auto: true, suspension: nil)
        while !d.race.finished { try d.step(1.0, 0) }
        let b = try XCTUnwrap(try RunBreakdowns.of(car, distanceM: Sim.halfMileM, suspension: nil, log: d.log, ceiling: try w.ceiling(car)))
        XCTAssertNil(b.part(.suspension))
        XCTAssertEqual(b.drivingS, b.time - b.reference, accuracy: sumEps)
        XCTAssertEqual(b.machineS, b.reference - b.ceiling, accuracy: sumEps)
    }

    func testARunThatDoesNotMatchTheExpectedTimeHasNoBreakdown() throws {
        let car = try w.stock("kaze_sx2")
        let d = try w.autoRun(car, Sim.halfMileM)
        let time = d.race.result().timeFinish!
        let ceiling = try w.ceiling(car)
        XCTAssertNotNil(try RunBreakdowns.of(car, distanceM: Sim.halfMileM, suspension: w.suspension, log: d.log, ceiling: ceiling, expectedTime: time))
        XCTAssertNil(try RunBreakdowns.of(car, distanceM: Sim.halfMileM, suspension: w.suspension, log: d.log, ceiling: ceiling, expectedTime: time + 1e-9))
        let other = try w.build("kaze_sx2", 0.5, 0.0, 0.0)
        XCTAssertNil(try RunBreakdowns.of(other, distanceM: Sim.halfMileM, suspension: w.suspension, log: d.log, ceiling: try w.ceiling(other), expectedTime: time))
    }

    func testAPressSoonAfterAShiftReplaysOnTheSameStep() throws {
        let car = try w.stock("kaze_sx2")
        let lamp = car.shiftLightRpm
        let d = try w.driver(car, Sim.mileM, auto: false)
        var firstRpmOfFourth = -1.0
        var lastRpm = 0.0
        var downDone = false
        while !d.race.finished {
            let r = d.race
            if r.gear == 3 && firstRpmOfFourth < 0.0 { firstRpmOfFourth = r.rpm }
            var shift = 0
            if !downDone && r.gear == 3 && !r.shifting && r.rpm > lastRpm && r.rpm <= firstRpmOfFourth {
                shift = -1
                downDone = true
            } else if !r.shifting && r.gear < r.gearCount - 1 && r.time > 0.05 && r.rpm >= lamp {
                shift = 1
            }
            lastRpm = r.rpm
            try d.step(1.0, shift)
        }
        XCTAssertTrue(downDone)
        XCTAssertEqual(try w.breakdown(car, Sim.mileM, d).gas, 0.0)
    }

    func testScriptedEdgeCasesReplayWithoutAGasRow() throws {
        let car = try w.stock("kaze_sx2")
        let red = car.engine.redlineRpm
        let lamp = car.shiftLightRpm
        let scripts: [(BreakdownDriver, Int) -> Int] = [
            { d, _ in
                let r = d.race
                if r.gear == 1 && r.rpm >= red - 1.0 && !r.autoShift { d.toggleAuto() }
                return !r.autoShift && !r.shifting && r.gear < r.gearCount - 1 && r.time > 0.05 && r.rpm >= lamp && r.gear != 1 ? 1 : 0
            },
            { d, step in
                if step == 700 && d.race.autoShift { d.toggleAuto() }
                let r = d.race
                return !r.autoShift && !r.shifting && r.gear < r.gearCount - 1 && r.rpm >= lamp ? 1 : 0
            },
            { d, _ in
                let r = d.race
                if r.shifting && r.gear == 2 { return 1 }
                return !r.shifting && r.gear < r.gearCount - 1 && r.time > 0.05 && r.rpm >= lamp ? 1 : 0
            },
            { d, step in
                let r = d.race
                if step == 12 && r.gear == 0 { return 1 }
                return !r.shifting && (1..<(r.gearCount - 1)).contains(r.gear) && r.rpm >= lamp ? 1 : 0
            },
        ]
        for (i, script) in scripts.enumerated() {
            let d = try w.driver(car, Sim.halfMileM, auto: i == 1)
            var step = 0
            while !d.race.finished {
                try d.step(1.0, script(d, step))
                step += 1
            }
            let b = try w.breakdown(car, Sim.halfMileM, d)
            XCTAssertEqual(b.gas, 0.0, "script \(i)")
            XCTAssertEqual(b.drivingS, b.time - b.reference, accuracy: sumEps, "script \(i)")
        }
    }

    func testTheSameRunGivesTheSameBreakdown() throws {
        let car = try w.stock("kaze_sx2")
        let one = try w.breakdown(car, Sim.mileM, try w.randomRun(car, Sim.mileM, seed: 5, liftGas: true))
        let two = try w.breakdown(car, Sim.mileM, try w.randomRun(car, Sim.mileM, seed: 5, liftGas: true))
        XCTAssertEqual(one, two)
    }

    func testAnUnfinishedRunHasNoBreakdown() throws {
        let car = try w.stock("kaze_sx2")
        let d = try w.driver(car, Sim.halfMileM, auto: true)
        for _ in 0..<600 { try d.step(1.0, 0) }
        XCTAssertNil(try RunBreakdowns.of(car, distanceM: Sim.halfMileM, suspension: w.suspension, log: d.log, ceiling: try w.ceiling(car)))
    }
}
