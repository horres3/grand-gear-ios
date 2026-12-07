import GrandGearSim
import XCTest

final class DynoTests: XCTestCase {
    private let ids = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]

    private func kaze() throws -> CarConfig { try SharedData.car("kaze_sx2") }

    private func manualRun(_ car: CarConfig, at: Double) -> DynoRun {
        let run = DynoRun(car)
        while !run.finished { run.step(throttle: 1.0, shift: run.rpm >= at ? 1 : 0) }
        return run
    }

    private func autoRun(_ car: CarConfig) -> DynoRun {
        let run = DynoRun(car, auto: true)
        while !run.finished { run.step(throttle: 1.0, shift: 0) }
        return run
    }

    func testKazePeaksMatchTheTorqueCurve() throws {
        let torque = Dyno.peakTorque(try kaze())
        XCTAssertEqual(torque.value, 352.0, accuracy: 1.0)
        XCTAssertEqual(torque.rpm, 4000.0, accuracy: 10.0)
        let power = Dyno.peakPower(try kaze())
        XCTAssertEqual(power.value, 179.0, accuracy: 1.5)
        XCTAssertEqual(power.rpm, 5850.0, accuracy: 60.0)
        XCTAssertEqual(power.value * Dyno.kwToHp, 240.0, accuracy: 2.0)
    }

    func testEveryCarHasAPeakInsideItsRevRange() throws {
        for id in ids {
            let car = try SharedData.car(id)
            let peak = Dyno.peakTorque(car)
            XCTAssertGreaterThan(peak.value, 0, id)
            XCTAssertGreaterThanOrEqual(peak.rpm, car.engine.idleRpm, id)
            XCTAssertLessThanOrEqual(peak.rpm, car.engine.redlineRpm, id)
        }
    }

    func testPowerIsTorqueTimesAngularSpeed() throws {
        let rpm = 5000.0
        XCTAssertEqual(Dyno.powerKw(try kaze(), rpm: rpm), Dyno.torqueNm(try kaze(), rpm: rpm) * rpm * 2 * Double.pi / 60 / 1000, accuracy: 1e-9)
    }

    func testTheSamePressesGiveTheSamePoints() throws {
        let a = manualRun(try kaze(), at: 6000.0)
        let b = manualRun(try kaze(), at: 6000.0)
        XCTAssertEqual(a.points, b.points)
        XCTAssertEqual(a.shifts, b.shifts)
    }

    func testAFullPullEndsAtTheLimiterInTheLastGear() throws {
        let car = try kaze()
        let run = manualRun(car, at: 6000.0)
        XCTAssertTrue(run.finished)
        XCTAssertFalse(run.aborted)
        XCTAssertEqual(run.gear, car.transmission.gearRatios.count - 1)
        XCTAssertEqual(run.shifts.map(\.from), [1, 2, 3, 4])
        XCTAssertTrue(run.shifts.allSatisfy { $0.rpm >= 6000.0 })
        XCTAssertLessThanOrEqual(run.speedKmh, Dyno.speedKmh(car, gear: run.gear, rpm: car.engine.redlineRpm) + 0.5)
        XCTAssertEqual(try XCTUnwrap(run.points.last).rpm, car.engine.redlineRpm, accuracy: 1e-6)
    }

    func testWithoutShiftsThePullNeverFinishesAndIsCutAfterNinetySeconds() throws {
        let run = DynoRun(try kaze())
        while !run.finished { run.step(throttle: 1.0, shift: 0) }
        XCTAssertTrue(run.aborted)
        XCTAssertEqual(run.time, Dyno.maxTimeS, accuracy: 0.1)
        XCTAssertEqual(run.gear, 0)
    }

    func testReleasingTheThrottleAddsNoPoints() throws {
        let run = DynoRun(try kaze())
        for _ in 0..<240 { run.step(throttle: 0.0, shift: 0) }
        XCTAssertTrue(run.points.isEmpty)
    }

    func testAutoShiftsAtTheRaceThresholdAndIsDeterministic() throws {
        let car = try kaze()
        let run = autoRun(car)
        XCTAssertTrue(run.finished && !run.aborted)
        XCTAssertEqual(run.shifts.count, car.transmission.gearRatios.count - 1)
        XCTAssertTrue(run.shifts.allSatisfy { $0.rpm >= car.autoShiftRpm && $0.rpm <= car.engine.redlineRpm })
        XCTAssertEqual(run.points, autoRun(car).points)
    }

    func testBestShiftIsTheLimiterWhenTheCurvesDoNotCross() throws {
        XCTAssertEqual(try Dyno.bestShiftRpm(try kaze(), gear: 0), try kaze().engine.redlineRpm)
    }

    func testKazeBestShiftsFollowTheForceCrossings() throws {
        XCTAssertEqual(try Dyno.bestShiftRpm(try kaze(), gear: 2), 6760.0, accuracy: 80.0)
        XCTAssertEqual(try Dyno.bestShiftRpm(try kaze(), gear: 3), 6780.0, accuracy: 80.0)
    }

    func testBestShiftNeverExceedsTheLimiterAndStaysAboveTheTorquePeak() throws {
        for id in ids {
            let car = try SharedData.car(id)
            for gear in 0..<car.transmission.gearRatios.count - 1 {
                let best = try Dyno.bestShiftRpm(car, gear: gear)
                XCTAssertTrue(best >= car.engine.peakTorqueRpm && best <= car.engine.redlineRpm, "\(id) \(gear)")
            }
        }
    }

    func testThereIsNoBestShiftOutOfTheLastGear() throws {
        let car = try kaze()
        XCTAssertThrowsError(try Dyno.bestShiftRpm(car, gear: car.transmission.gearRatios.count - 1))
        XCTAssertThrowsError(try Dyno.bestShiftRpm(car, gear: -1))
    }

    func testEveryCarFinishesAnAutoPull() throws {
        for id in ids {
            let run = autoRun(try SharedData.car(id))
            XCTAssertTrue(run.finished && !run.aborted, id)
        }
    }
}
