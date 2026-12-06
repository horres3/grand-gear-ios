import GrandGearSim
import XCTest

final class DynoTests: XCTestCase {
    func testKazePeakTorqueMatchesTheTorqueCurve() throws {
        let peak = Dyno.peakTorque(try SharedData.car("kaze_sx2"))
        XCTAssertEqual(peak.value, 352.0, accuracy: 1.0)
        XCTAssertEqual(peak.rpm, 4000.0, accuracy: 10.0)
    }

    func testEveryCarHasAPeakInsideItsRevRange() throws {
        for id in ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"] {
            let car = try SharedData.car(id)
            let peak = Dyno.peakTorque(car)
            XCTAssertGreaterThan(peak.value, 0, id)
            XCTAssertGreaterThanOrEqual(peak.rpm, car.engine.idleRpm, id)
            XCTAssertLessThanOrEqual(peak.rpm, car.engine.redlineRpm, id)
        }
    }
}
