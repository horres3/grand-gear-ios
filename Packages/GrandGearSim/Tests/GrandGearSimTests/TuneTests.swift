import GrandGearSim
import XCTest

final class TuneTests: XCTestCase {
    private let ids = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]

    private func text() throws -> String {
        try SharedData.text("assets/tune/stage1.json")
    }

    private func config() throws -> TuneConfig {
        try TuneLoader.fromJson(try text())
    }

    private func kaze() throws -> CarConfig {
        try SharedData.car("kaze_sx2")
    }

    private func good() throws -> Tune {
        try Tune(fuel: [1.08, 1.08, 1.08], ignition: [1.04, 1.05, 1.06])
    }

    private func halfMile(_ car: CarConfig) throws -> RaceResult {
        try simulate(car, RaceInput(), distanceM: Sim.halfMileM)
    }

    private func onsetRpm(_ p: ProbeRun) throws -> Double {
        try XCTUnwrap(p.sensor.first { $0.noise > 0 }).rpm
    }

    func testTheZonesCoverTheRpmRangesOfThePrdOnKaze() throws {
        let cfg = try config()
        let car = try kaze()
        let z = (0...2).map { cfg.zoneRpm(car, $0) }
        XCTAssertEqual(z[0].lowerBound, 2700.0, accuracy: 1e-9)
        XCTAssertEqual(z[0].upperBound, 3600.0, accuracy: 1e-9)
        XCTAssertEqual(z[1].lowerBound, 4500.0, accuracy: 1e-9)
        XCTAssertEqual(z[1].upperBound, 5400.0, accuracy: 1e-9)
        XCTAssertEqual(z[2].lowerBound, 6300.0, accuracy: 1e-9)
        XCTAssertEqual(z[2].upperBound, 7200.0, accuracy: 1e-9)
    }

    func testATuneWritesOnlyTheZoneCellsAtFullLoadAndClampsToTheEcuWindow() throws {
        let cfg = try config()
        let maps = try cfg.maps(try Tune(fuel: [1.1, 1.05, 0.5], ignition: [1.02, 1.03, 9.0]))
        for row in 0..<Ecu.size {
            for col in 0..<Ecu.size where !(cfg.zones.contains { $0.contains(col) } && cfg.loadRows.contains(row)) {
                XCTAssertEqual(maps.fuel.cell(load: row, rpm: col), 1.0)
                XCTAssertEqual(maps.ignition.cell(load: row, rpm: col), 1.0)
            }
        }
        XCTAssertEqual(maps.fuel.cell(load: 7, rpm: 2), 1.1)
        XCTAssertEqual(maps.ignition.cell(load: 6, rpm: 3), 1.02)
        XCTAssertEqual(maps.fuel.cell(load: 7, rpm: 7), cfg.min)
        XCTAssertEqual(maps.ignition.cell(load: 7, rpm: 6), cfg.max)
        XCTAssertEqual(maps.fuel.cell(load: 5, rpm: 2), 1.0)
        XCTAssertEqual(maps.fuel.cell(load: 7, rpm: 1), 1.0)
    }

    func testTheProbeOnKazeStartsToKnockAroundThe3250RpmOfThePrd() throws {
        let rpm = try onsetRpm(try ProbeRun.replay(try kaze(), try config(), rollbackStep: nil))
        XCTAssertTrue((3200.0...3400.0).contains(rpm), "onset at \(rpm)")
    }

    func testEveryEngineKnocksBeforeTheLimiterSoTheProbeAlwaysHasSomethingToFind() throws {
        let cfg = try config()
        for id in ids {
            let car = try SharedData.car(id)
            let p = try ProbeRun.replay(car, cfg, rollbackStep: nil)
            XCTAssertNotNil(p.onsetStep, id)
            XCTAssertEqual(p.outcome, .failed, id)
            XCTAssertLessThan(try onsetRpm(p), car.engine.redlineRpm - 500, id)
        }
    }

    func testTheSameRollbackStepGivesTheSameRun() throws {
        let cfg = try config()
        let car = try kaze()
        let onset = try XCTUnwrap(try ProbeRun.replay(car, cfg, rollbackStep: nil).onsetStep)
        let a = try ProbeRun.replay(car, cfg, rollbackStep: onset + 30)
        let b = try ProbeRun.replay(car, cfg, rollbackStep: onset + 30)
        XCTAssertEqual(a.rollbackStep, b.rollbackStep)
        XCTAssertEqual(a.rollbackRpm, b.rollbackRpm)
        XCTAssertEqual(a.rollbackIgnition, b.rollbackIgnition)
        XCTAssertEqual(a.sensor, b.sensor)
        XCTAssertEqual(a.rollbackStep, onset + 30)
        XCTAssertEqual(a.outcome, .rolledBack)
    }

    func testAPressInsideTheWindowSavesTheRunAndALaterOneIsTooLate() throws {
        let cfg = try config()
        let car = try kaze()
        let last = try XCTUnwrap(try ProbeRun.replay(car, cfg, rollbackStep: nil).onsetStep) + cfg.failSteps
        XCTAssertEqual(try ProbeRun.replay(car, cfg, rollbackStep: last - 1).outcome, .rolledBack)
        XCTAssertEqual(try ProbeRun.replay(car, cfg, rollbackStep: last).outcome, .rolledBack)
        XCTAssertEqual(try ProbeRun.replay(car, cfg, rollbackStep: last + 1).outcome, .failed)
        XCTAssertEqual(try ProbeRun.replay(car, cfg, rollbackStep: nil).outcome, .failed)
    }

    func testALatePressInsideTheWindowCostsNothingExceptALongerNoiseInTheRecord() throws {
        let cfg = try config()
        let car = try kaze()
        let onset = try XCTUnwrap(try ProbeRun.replay(car, cfg, rollbackStep: nil).onsetStep)
        let early = try ProbeRun.replay(car, cfg, rollbackStep: onset + 5)
        let late = try ProbeRun.replay(car, cfg, rollbackStep: onset + cfg.failSteps - 5)
        XCTAssertEqual(early.outcome, .rolledBack)
        XCTAssertEqual(late.outcome, .rolledBack)
        XCTAssertGreaterThan(late.sensor.filter { $0.noise > 0 }.count, early.sensor.filter { $0.noise > 0 }.count)
    }

    func testAPressBeforeTheKnockLeavesAQuietRecordAndNoOnset() throws {
        let cfg = try config()
        let car = try kaze()
        let p = try ProbeRun.replay(car, cfg, rollbackStep: 10)
        XCTAssertEqual(p.outcome, .rolledBack)
        XCTAssertNil(p.onsetStep)
        XCTAssertTrue(p.sensor.allSatisfy { $0.noise == 0.0 })
        XCTAssertLessThan(p.rollbackRpm, try onsetRpm(try ProbeRun.replay(car, cfg, rollbackStep: nil)))
    }

    func testTheSeverityGrowsFromZeroToOneInsideTheWindowAndDropsOnRollback() throws {
        let cfg = try config()
        let car = try kaze()
        let p = try ProbeRun(car, cfg)
        var last = 0.0
        var sawKnock = false
        while !p.finished {
            p.step(rollback: false)
            if p.knocking {
                sawKnock = true
                XCTAssertGreaterThanOrEqual(p.severity, last)
                last = p.severity
            } else {
                XCTAssertEqual(p.severity, 0.0)
            }
        }
        XCTAssertTrue(sawKnock)
        XCTAssertGreaterThan(last, 0.95)
        XCTAssertEqual(p.severity, 0.0)

        let q = try ProbeRun(car, cfg)
        while q.severity < 0.5 { q.step(rollback: false) }
        q.step(rollback: true)
        XCTAssertEqual(q.severity, 0.0)
        XCTAssertTrue(q.finished)
    }

    func testTheFactoryTuneGivesNoGainAndAWeakRating() throws {
        let r = try TuneCheck.check(try kaze(), try config(), .factory)
        XCTAssertEqual(r.gain, 0.0, accuracy: 1e-12)
        XCTAssertEqual(r.rating, .weak)
        XCTAssertFalse(r.knock)
        XCTAssertEqual(r.peakTorque, r.stockPeakTorque)
    }

    func testTheBestSafeTuneNeverKnocksAndEarnsTheTopRatingOnEveryCar() throws {
        let cfg = try config()
        for id in ids {
            let car = try SharedData.car(id)
            let r = try TuneCheck.check(car, cfg, try TuneCheck.bestTune(car, cfg))
            XCTAssertFalse(r.knock, "\(id) knocks")
            XCTAssertEqual(r.score, 1.0, accuracy: 1e-9, id)
            XCTAssertEqual(r.rating, .excellent, id)
            XCTAssertTrue((0.05...0.2).contains(r.gain), "\(id) gain \(r.gain)")
            XCTAssertTrue(r.zones.allSatisfy { $0.margin >= -1e-9 })
        }
    }

    func testACarefulHandTuneOnKazeIsGoodOrBetterWithoutKnock() throws {
        let r = try TuneCheck.check(try kaze(), try config(), try good())
        XCTAssertFalse(r.knock)
        XCTAssertGreaterThanOrEqual(r.rating, .good)
        XCTAssertTrue((0.06...0.12).contains(r.gain), "gain \(r.gain)")
        XCTAssertGreaterThan(r.peakTorque.value, r.stockPeakTorque.value)
        XCTAssertGreaterThan(r.peakPower.value, r.stockPeakPower.value)
        XCTAssertTrue(r.zones.allSatisfy { $0.margin > 0 })
    }

    func testTooMuchIgnitionInTheMiddleZoneKnocksThereCutsTorqueAndGivesAWeakRating() throws {
        let cfg = try config()
        let car = try kaze()
        let over = try Tune(fuel: try good().fuel, ignition: [1.04, 1.12, 1.06])
        let r = try TuneCheck.check(car, cfg, over)
        XCTAssertEqual(r.zones.map { $0.knock }, [false, true, false])
        XCTAssertLessThan(r.zones[1].margin, 0)
        XCTAssertEqual(r.rating, .weak)
        XCTAssertLessThan(r.gain, try TuneCheck.check(car, cfg, try good()).gain)
        XCTAssertLessThan(
            Dyno.torqueNm(try TuneCheck.withTune(car, cfg, over), rpm: 4800.0),
            Dyno.torqueNm(try TuneCheck.withTune(car, cfg, try good()), rpm: 4800.0)
        )
    }

    func testTheStandPullCutsTorqueWhereTheMapKnocksLikeTheCurveDoes() throws {
        let cfg = try config()
        let car = try kaze()
        let knocking = try TuneCheck.withTune(car, cfg, try Tune(fuel: [1.08, 1.08, 1.08], ignition: [1.12, 1.12, 1.12]))
        let safe = try TuneCheck.withTune(car, cfg, try good())
        func pull(_ c: CarConfig) -> DynoRun {
            let run = DynoRun(c, auto: true)
            while !run.finished { run.step(throttle: 1.0, shift: 0) }
            return run
        }
        let slow = pull(knocking)
        let fast = pull(safe)
        XCTAssertFalse(slow.aborted || fast.aborted)
        XCTAssertGreaterThan(slow.time, fast.time)
        let rpm = 5000.0
        let risk = EngineModel.knockRisk(knocking, rpm: rpm, load: 1.0)
        XCTAssertEqual(Dyno.torqueNm(knocking, rpm: rpm), EngineModel.torqueNm(knocking, rpm: rpm, load: 1.0, risk: risk), accuracy: 1e-12)
        XCTAssertGreaterThan(risk, 0.0)
        XCTAssertEqual(EngineModel.knockRisk(safe, rpm: rpm, load: 1.0), 0.0)
    }

    func testALeanMixtureOnFullLoadKnocksAndANegativeGainIsWeak() throws {
        let r = try TuneCheck.check(try kaze(), try config(), try Tune(fuel: [0.9, 0.9, 0.9], ignition: [1.0, 1.0, 1.0]))
        XCTAssertTrue(r.knock)
        XCTAssertLessThan(r.gain, 0)
        XCTAssertEqual(r.rating, .weak)
    }

    func testTheRatingBoundsDecideTheGrade() throws {
        let r = try TuneCheck.check(try kaze(), try config(), try Tune(fuel: [1.08, 1.08, 1.08], ignition: [1.02, 1.02, 1.02]))
        XCTAssertFalse(r.knock)
        let expected: TuneRating = r.score >= 0.85 ? .excellent : r.score >= 0.60 ? .good : r.score >= 0.25 ? .normal : .weak
        XCTAssertEqual(r.rating, expected)
        XCTAssertTrue((0.01...0.99).contains(r.score))
    }

    func testTheSameTuneAlwaysGivesTheSameResult() throws {
        XCTAssertEqual(try TuneCheck.check(try kaze(), try config(), try good()), try TuneCheck.check(try kaze(), try config(), try good()))
    }

    func testAFlashedMapChangesTheRaceAsTheCheckPromises() throws {
        let cfg = try config()
        let car = try kaze()
        let stock = try halfMile(car)
        let tuned = try halfMile(try TuneCheck.withTune(car, cfg, try good()))
        let tunedTime = try XCTUnwrap(tuned.timeFinish)
        XCTAssertLessThan(tunedTime, try XCTUnwrap(stock.timeFinish) - 0.25)
        XCTAssertFalse(tuned.detonation)
        let over = try halfMile(try TuneCheck.withTune(car, cfg, try Tune(fuel: [1.08, 1.08, 1.08], ignition: [1.12, 1.12, 1.12])))
        XCTAssertTrue(over.detonation)
        XCTAssertGreaterThan(over.engineWear, tuned.engineWear)
        XCTAssertGreaterThan(try XCTUnwrap(over.timeFinish), tunedTime)
    }

    func testTheConfigRefusesBrokenNumbers() throws {
        let cfg = try config()
        let source = try text()
        func refused(_ from: String, _ to: String, line: UInt = #line) {
            XCTAssertTrue(source.contains(from), from, line: line)
            XCTAssertThrowsError(try TuneLoader.fromJson(source.replacingOccurrences(of: from, with: to)), from, line: line) {
                XCTAssertTrue($0 is SimError, line: line)
            }
        }
        refused("[[2, 3], [4, 5], [6, 7]]", "[[2, 3], [3, 5], [6, 7]]")
        refused("\"min\": 0.8", "\"min\": 0.5")
        refused("\"good\": 0.60", "\"good\": 0.20")
        refused("[[2, 3], [4, 5], [6, 7]]", "[[2, 3], [4, 5]]")
        refused("\"ramp\": 0.12", "\"ramp\": 0.5")
        let high = try TuneLoader.fromJson(source.replacingOccurrences(of: "\"startRpm\": 2500.0", with: "\"startRpm\": 9000.0"))
        XCTAssertFalse(high.fits(try kaze()))
        XCTAssertTrue(try ids.allSatisfy { cfg.fits(try SharedData.car($0)) })
        XCTAssertThrowsError(try high.probeMaps(try kaze())) { XCTAssertTrue($0 is SimError) }
        XCTAssertEqual(cfg.failSteps, 240)
        refused("\"min\": 0.8", "\"min\": 1.05")
        refused("\"max\": 1.2", "\"max\": 0.95")
        refused("\"failWindowS\": 2.0", "\"failWindowS\": 0.001")
        refused("\"countdownS\": 3", "\"countdownS\": 2.5")
        refused("\"startRpm\": 2500.0", "\"startRpm\": \"2500\"")
        refused("[[2, 3], [4, 5], [6, 7]]", "[[2, 3.5], [4, 5], [6, 7]]")
        refused("[[2, 3], [4, 5], [6, 7]]", "[[3, 2], [4, 5], [6, 7]]")
        refused("\"fuelStep\": 0.01", "\"fuelStep\": 0.0")
        refused("\"maxAmplitude\": 255", "\"maxAmplitude\": 300")
        refused("\"fastestMs\": 80.0", "\"fastestMs\": 500.0")
        refused("\"pulseMs\": 40", "\"pulseMs\": 1e300")
    }

    func testTheKnockFlagMatchesAContinuousSweepOfTheFlashedMapIncludingTheGapsBetweenZones() throws {
        let cfg = try config()
        let tunes = [
            try TuneCheck.bestTune(try kaze(), cfg),
            try good(),
            try Tune(fuel: [1.0, 1.08, 1.12], ignition: [1.03, 1.06, 1.08]),
            try Tune(fuel: [1.08, 1.0, 1.08], ignition: [1.06, 1.0, 1.1]),
            try Tune(fuel: [1.15, 1.15, 1.15], ignition: [1.09, 1.10, 1.12]),
            try Tune(fuel: [0.95, 1.05, 1.1], ignition: [1.0, 1.05, 1.07]),
        ]
        for id in ids {
            let car = try SharedData.car(id)
            let e = car.engine
            for tune in tunes {
                let r = try TuneCheck.check(car, cfg, tune)
                if r.zones.contains(where: { abs($0.margin) < 1e-6 }) { continue }
                let flashed = try TuneCheck.withTune(car, cfg, tune)
                var sweepKnock = false
                var rpm = cfg.columnRpm(car, cfg.zones[0].lowerBound)
                while rpm <= e.redlineRpm {
                    let frac = (rpm - e.idleRpm) / (e.redlineRpm - e.idleRpm)
                    let risk = EcuSafety.risk(
                        rpmFraction: frac,
                        load: 1.0,
                        fuel: flashed.ecu.fuel.sample(rpmFraction: frac, load: 1.0),
                        ignition: flashed.ecu.ignition.sample(rpmFraction: frac, load: 1.0),
                        margin: e.knockMargin
                    )
                    if risk > 0.0 { sweepKnock = true }
                    rpm += 5.0
                }
                XCTAssertEqual(r.knock, sweepKnock, "\(id) \(tune)")
            }
        }
    }

    func testTheKnockStartsAtLeastASecondAndAHalfInRealTimeAfterTheRampBeginsOnEveryCar() throws {
        let cfg = try config()
        XCTAssertEqual(cfg.probeTimeScale, 0.6, accuracy: 1e-12)
        for id in ids {
            let onset = try XCTUnwrap(try ProbeRun.replay(try SharedData.car(id), cfg, rollbackStep: nil).onsetStep)
            let realSeconds = Double(onset) * Sim.dt / cfg.probeTimeScale
            XCTAssertGreaterThanOrEqual(realSeconds, 1.2, "\(id) knocks after \(realSeconds) s")
        }
    }

    func testTheIntroNumbersComeFromTheConfigAndBadOnesAreRefused() throws {
        let cfg = try config()
        let source = try text()
        XCTAssertEqual(cfg.onboardingRuns, 3)
        XCTAssertEqual(cfg.countdownS, 3)
        XCTAssertEqual(cfg.warmupS, 2.0)
        XCTAssertLessThan(cfg.afrRichBelow, cfg.afrLeanAbove)
        XCTAssertThrowsError(try TuneLoader.fromJson(source.replacingOccurrences(of: "\"timeScale\": 0.6", with: "\"timeScale\": 1.5")))
        XCTAssertThrowsError(try TuneLoader.fromJson(source.replacingOccurrences(of: "\"afrRichBelow\": 11.4", with: "\"afrRichBelow\": 14.0")))
    }

    func testAnEngineThatNeverKnocksOnTheRampEndsTheProbeWithNoKnockAndNoPress() throws {
        let weak = try TuneLoader.fromJson(try text().replacingOccurrences(of: "\"ramp\": 0.12", with: "\"ramp\": 0.01"))
        let p = try ProbeRun.replay(try SharedData.car("vanguard_v8"), weak, rollbackStep: nil)
        XCTAssertEqual(p.outcome, .noKnock)
        XCTAssertNil(p.onsetStep)
        XCTAssertNil(p.rollbackStep)
        XCTAssertTrue(p.sensor.allSatisfy { $0.noise == 0.0 })
    }
}
