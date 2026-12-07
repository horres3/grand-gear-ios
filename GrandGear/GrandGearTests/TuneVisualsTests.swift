import GrandGearSim
import XCTest
@testable import GrandGear

final class TuneVisualsTests: XCTestCase {
    func testThePistonIsOnTopAtPhaseZeroAndOneAndAtTheBottomInTheMiddle() {
        XCTAssertEqual(TuneVisuals.pistonPos(0.0), 0.0, accuracy: 1e-9)
        XCTAssertEqual(TuneVisuals.pistonPos(1.0), 0.0, accuracy: 1e-9)
        XCTAssertEqual(TuneVisuals.pistonPos(0.5), 1.0, accuracy: 1e-9)
        for i in 0...100 { XCTAssertTrue((0.0...1.0).contains(TuneVisuals.pistonPos(Double(i) / 100.0))) }
    }

    func testMoreAdvanceFiresTheSparkEarlier() {
        XCTAssertLessThan(TuneVisuals.sparkPhase(4.0), TuneVisuals.sparkPhase(0.0))
        XCTAssertLessThan(TuneVisuals.sparkPhase(0.0), 1.0)
        XCTAssertGreaterThan(TuneVisuals.sparkPhase(0.0), 0.9)
    }

    func testTheFlameGrowsFromTheSparkAndIsGoneAfterwards() {
        let spark = TuneVisuals.sparkPhase(0.0)
        XCTAssertEqual(TuneVisuals.flame(spark - 0.05, 0.0), 0.0, accuracy: 1e-9)
        XCTAssertGreaterThan(TuneVisuals.flame(spark + 0.1, 0.0), TuneVisuals.flame(spark + 0.02, 0.0))
        XCTAssertEqual(TuneVisuals.flame(spark + 0.5, 0.0), 0.0, accuracy: 1e-9)
        XCTAssertTrue(TuneVisuals.sparkOn(spark + 0.01, 0.0))
        XCTAssertFalse(TuneVisuals.sparkOn(spark + 0.2, 0.0))
    }

    func testTheShockRingsStayInsideTheCylinderAndRunOut() {
        for i in 0...50 {
            for k in 0..<3 { XCTAssertTrue((0.0...1.0).contains(TuneVisuals.shockRing(Double(i) * 0.1, k, 3))) }
        }
        XCTAssertLessThan(TuneVisuals.shockRing(0.1, 0, 3), TuneVisuals.shockRing(0.3, 0, 3))
    }

    func testTheAfrZoneDependsOnlyOnTheNumberAndTheThresholds() {
        XCTAssertEqual(TuneVisuals.afrZone(14.0, leanAbove: 13.2, richBelow: 11.4), .lean)
        XCTAssertEqual(TuneVisuals.afrZone(12.5, leanAbove: 13.2, richBelow: 11.4), .normal)
        XCTAssertEqual(TuneVisuals.afrZone(10.9, leanAbove: 13.2, richBelow: 11.4), .rich)
        XCTAssertEqual(TuneVisuals.afrZone(13.2, leanAbove: 13.2, richBelow: 11.4), .normal)
        XCTAssertEqual(TuneVisuals.afrZone(11.4, leanAbove: 13.2, richBelow: 11.4), .normal)
    }

    func testTheCountUpRisesMonotonicallyAndEndsExactlyOnTheTarget() {
        var last = -1.0
        for i in 0...120 {
            let value = TuneVisuals.countUp(Double(i) / 100.0, 1.2, 379.0)
            XCTAssertGreaterThanOrEqual(value, last)
            last = value
        }
        XCTAssertEqual(TuneVisuals.countUp(1.2, 1.2, 379.0), 379.0)
        XCTAssertEqual(TuneVisuals.countUp(9.0, 1.2, 379.0), 379.0)
        XCTAssertEqual(TuneVisuals.countUp(0.0, 1.2, 379.0), 0.0)
        XCTAssertEqual(TuneVisuals.countUp(-1.0, 1.2, 379.0), 0.0)
    }

    func testTheStarsFollowTheRatingFromOneToFour() {
        XCTAssertEqual([TuneRating.weak, .normal, .good, .excellent].map(TuneVisuals.stars), [1, 2, 3, 4])
    }

    func testTheShakeNeverPassesItsMaximumAndFallsToZeroInThreeTenthsOfASecond() {
        for severity in [0.0, 0.3, 1.0, 5.0] {
            XCTAssertLessThanOrEqual(TuneVisuals.shakeTarget(knocking: true, severity: severity), TuneVisuals.shakeMax)
        }
        XCTAssertEqual(TuneVisuals.shakeTarget(knocking: false, severity: 1.0), 0.0)
        var amplitude = 0.0
        for _ in 0..<120 { amplitude = TuneVisuals.shakeStep(amplitude, TuneVisuals.shakeTarget(knocking: true, severity: 1.0), 1 / 60.0) }
        XCTAssertEqual(amplitude, TuneVisuals.shakeMax, accuracy: 1e-9)
        for _ in 0..<18 { amplitude = TuneVisuals.shakeStep(amplitude, 0.0, 1 / 60.0) }
        XCTAssertEqual(amplitude, 0.0, accuracy: 1e-9)
    }
}
