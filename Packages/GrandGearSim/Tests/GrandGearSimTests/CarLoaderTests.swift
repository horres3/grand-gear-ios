import GrandGearSim
import XCTest

final class CarLoaderTests: XCTestCase {
    private let ids = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]

    func testEveryCarLoadsFromTheSharedJson() throws {
        for id in ids {
            let car = try SharedData.car(id)
            XCTAssertEqual(car.id, id)
            XCTAssertFalse(car.name.isEmpty)
            XCTAssertGreaterThanOrEqual(car.engine.torqueCurve.count, Sim.torqueCurveMinPoints)
        }
    }

    func testKazeNumbersComeFromTheJson() throws {
        let kaze = try SharedData.car("kaze_sx2")
        XCTAssertEqual(kaze.name, "Kaze SX-2")
        XCTAssertEqual(kaze.body.massKg, 1240)
        XCTAssertEqual(kaze.body.drivetrain, .rwd)
        XCTAssertEqual(kaze.engine.redlineRpm, 7200)
        XCTAssertEqual(kaze.transmission.gearRatios.count, 5)
        XCTAssertEqual(kaze.shiftLightRpm, 6600)
    }

    func testMissingFieldIsAnErrorNotADefault() throws {
        let text = try SharedData.text("assets/cars/kaze_sx2.json").replacingOccurrences(of: "\"massKg\"", with: "\"massKilograms\"")
        XCTAssertThrowsError(try CarLoader.fromJson(text)) { error in
            XCTAssertTrue("\(error)".contains("massKg"))
        }
    }

    func testBrokenJsonIsAnError() {
        XCTAssertThrowsError(try CarLoader.fromJson("{\"id\": \"x\""))
        XCTAssertThrowsError(try CarLoader.fromJson("[]"))
    }

    func testOutOfRangeSuspensionStopsTheRace() throws {
        var car = try SharedData.car("kaze_sx2")
        car.suspension = try Suspension(stiffnessNPerM: 1_000, dampingNsPerM: 3_000, clearanceM: 0.12)
        XCTAssertThrowsError(try Race(car: car, distanceM: Sim.halfMileM, input: RaceInput(), suspension: try SharedData.suspension()))
    }
}
