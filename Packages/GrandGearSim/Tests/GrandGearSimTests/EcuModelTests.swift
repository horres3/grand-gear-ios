import Foundation
import GrandGearSim
import XCTest

final class EcuModelTests: XCTestCase {
    private let ids = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]
    private let marginField = "\\s*\"knockMargin\": -?[0-9.]+,"

    private func json(_ id: String) throws -> String {
        try SharedData.text("assets/cars/\(id).json")
    }

    private func halfMile(_ car: CarConfig) throws -> Double {
        try XCTUnwrap(try simulate(car, RaceInput(), distanceM: Sim.halfMileM).timeFinish)
    }

    private func withFuel(_ car: CarConfig, _ k: Double) throws -> CarConfig {
        var tuned = car
        tuned.ecu = EcuMaps(fuel: try EcuMap.flat(k), ignition: .stock)
        return tuned
    }

    func testFuelFactorIsOneAtStockPeaksAtTheBestMixtureAndFallsOnBothSides() {
        XCTAssertEqual(fuelTorqueFactor(1.0), 1.0, accuracy: 1e-12)
        let best = fuelTorqueFactor(Ecu.fuelBest)
        XCTAssertGreaterThan(best, fuelTorqueFactor(1.0))
        XCTAssertGreaterThan(best, fuelTorqueFactor(1.12))
        XCTAssertEqual(best, 1.036, accuracy: 0.001)
        XCTAssertEqual(fuelTorqueFactor(1.12), 1.0, accuracy: 1e-9)
        XCTAssertLessThan(fuelTorqueFactor(0.95), 0.95)
        for k in [1.0, 1.02, 1.04, 1.05, 1.07, 1.08, 1.10] {
            XCTAssertLessThanOrEqual(fuelTorqueFactor(k), best + 1e-12, "k=\(k)")
        }
    }

    func testTheStockMapGivesTheSameRaceWhateverTheKnockMargin() throws {
        for id in ids {
            let text = try json(id)
            let flat = try CarLoader.fromJson(text.replacingOccurrences(of: marginField, with: "", options: .regularExpression))
            XCTAssertEqual(flat.engine.knockMargin, 0.0)
            XCTAssertEqual(try halfMile(flat), try halfMile(try CarLoader.fromJson(text)), id)
        }
    }

    func testKazeAndHorizonKeepTheirStockHalfMileTimes() throws {
        XCTAssertEqual(try halfMile(try SharedData.car("kaze_sx2")), 22.321, accuracy: 0.002)
        XCTAssertEqual(try halfMile(try SharedData.car("horizon_gtx")), 21.150, accuracy: 0.002)
    }

    func testTheStockMapNeverKnocksOnAnyEngine() throws {
        for id in ids {
            let e = try SharedData.car(id).engine
            var rpm = e.idleRpm
            while rpm <= e.redlineRpm {
                let part = (rpm - e.idleRpm) / (e.redlineRpm - e.idleRpm)
                XCTAssertEqual(EcuSafety.risk(rpmFraction: part, load: 1.0, fuel: 1.0, ignition: 1.0, margin: e.knockMargin), 0.0, "\(id) at \(rpm)")
                rpm += 50.0
            }
        }
    }

    func testTheEngineWithTheSmallerMarginKnocksEarlier() {
        let tight = -0.015
        let roomy = 0.02
        XCTAssertGreaterThan(EcuSafety.risk(rpmFraction: 0.5, load: 1.0, fuel: 1.0, ignition: 1.03, margin: tight), 0.0)
        XCTAssertEqual(EcuSafety.risk(rpmFraction: 0.5, load: 1.0, fuel: 1.0, ignition: 1.03, margin: roomy), 0.0)
        XCTAssertEqual(
            EcuSafety.ignitionMax(rpmFraction: 0.5, load: 1.0, fuel: 1.0, margin: roomy) - EcuSafety.ignitionMax(rpmFraction: 0.5, load: 1.0, fuel: 1.0, margin: tight),
            roomy - tight,
            accuracy: 1e-12
        )
    }

    func testTheRaceAndTheDynoUseTheSameFuelCurve() throws {
        let kaze = try SharedData.car("kaze_sx2")
        let stock = try halfMile(kaze)
        XCTAssertEqual(try halfMile(try withFuel(kaze, 1.12)), stock, accuracy: 1e-9)
        XCTAssertLessThan(try halfMile(try withFuel(kaze, 1.06)), stock)
        let rpm = 4500.0
        let base = Dyno.torqueNm(kaze, rpm: rpm)
        XCTAssertEqual(Dyno.torqueNm(try withFuel(kaze, 1.06), rpm: rpm), base * fuelTorqueFactor(1.06), accuracy: 1e-9)
        XCTAssertEqual(Dyno.torqueNm(try withFuel(kaze, 1.12), rpm: rpm), base, accuracy: 1e-9)
    }

    func testARichMixtureGivesMoreRoomForIgnitionButLessTorqueThanTheBestOne() throws {
        let kaze = try SharedData.car("kaze_sx2")
        let best = Dyno.peakTorque(try withFuel(kaze, Ecu.fuelBest)).value
        let rich = Dyno.peakTorque(try withFuel(kaze, 1.12)).value
        XCTAssertGreaterThan(best, rich)
        XCTAssertGreaterThan(
            EcuSafety.ignitionMax(rpmFraction: 0.5, load: 1.0, fuel: 1.12),
            EcuSafety.ignitionMax(rpmFraction: 0.5, load: 1.0, fuel: Ecu.fuelBest)
        )
    }

    func testEveryCarJsonCarriesItsOwnMarginInsideTheRange() throws {
        let margins = try ids.map { try SharedData.car($0).engine.knockMargin }
        XCTAssertTrue(margins.allSatisfy { $0 >= Sim.knockMarginMin && $0 <= Sim.knockMarginMax })
        XCTAssertEqual(Set(margins).count, ids.count)
        XCTAssertEqual(try SharedData.car("kaze_sx2").engine.knockMargin, -0.015, accuracy: 1e-12)
        XCTAssertEqual(try SharedData.car("vanguard_v8").engine.knockMargin, 0.02, accuracy: 1e-12)
    }

    func testAMarginOutsideTheRangeIsRefusedWithAClearMessage() throws {
        let bad = try json("kaze_sx2").replacingOccurrences(of: "\"knockMargin\": -0.015", with: "\"knockMargin\": -0.5")
        XCTAssertThrowsError(try CarLoader.fromJson(bad)) { error in
            XCTAssertTrue("\(error)".contains("knockMargin"), "\(error)")
        }
    }

    func testACarWithoutTheFieldGetsZero() throws {
        let text = try json("kaze_sx2").replacingOccurrences(of: marginField, with: "", options: .regularExpression)
        XCTAssertFalse(text.contains("knockMargin"))
        XCTAssertEqual(try CarLoader.fromJson(text).engine.knockMargin, 0.0)
    }
}
