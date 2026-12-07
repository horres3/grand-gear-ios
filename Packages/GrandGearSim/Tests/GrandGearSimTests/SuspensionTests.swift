import GrandGearSim
import XCTest

final class SuspensionTests: XCTestCase {
    private let rearDrive = ["kaze_sx2", "apex_ultra", "zephyr_37", "vanguard_v8"]

    private func cfg() throws -> SuspensionConfig {
        try SharedData.suspension()
    }

    private func with(_ car: CarConfig, _ s: Suspension) -> CarConfig {
        var tuned = car
        tuned.suspension = s
        return tuned
    }

    private func clearance(_ car: CarConfig, _ m: Double) throws -> CarConfig {
        with(car, try Suspension(stiffnessNPerM: car.suspension.stiffnessNPerM, dampingNsPerM: car.suspension.dampingNsPerM, clearanceM: m))
    }

    private func run(_ car: CarConfig, _ distance: Double) throws -> RaceResult {
        try simulate(car, RaceInput(), distanceM: distance, suspension: try cfg())
    }

    private func time(_ car: CarConfig, _ distance: Double) throws -> Double {
        try XCTUnwrap(try run(car, distance).timeFinish)
    }

    func testTheFactorySuspensionLeavesEveryResultAsItWas() throws {
        for id in rearDrive + ["horizon_gtx"] {
            let c = try SharedData.car(id)
            for distance in [Sim.halfMileM, Sim.mileM] {
                let before = try simulate(c, RaceInput(), distanceM: distance)
                let now = try run(c, distance)
                XCTAssertEqual(try XCTUnwrap(before.timeFinish), try XCTUnwrap(now.timeFinish), accuracy: 1e-9, "\(id) \(distance)")
                XCTAssertEqual(try XCTUnwrap(before.time60ft), try XCTUnwrap(now.time60ft), accuracy: 1e-9, "\(id) \(distance)")
                XCTAssertFalse(now.bottomedOut, "\(id) \(distance)")
            }
            XCTAssertEqual(SuspensionModel.share(c, try cfg()), 0.0, id)
        }
    }

    func testTheFactorySuspensionIsAStreetSetup() throws {
        for id in rearDrive + ["horizon_gtx"] {
            let c = try SharedData.car(id)
            XCTAssertEqual(SuspensionModel.frequencyHz(c, c.suspension), 1.6, accuracy: 0.02, id)
            XCTAssertEqual(SuspensionModel.dampingRatio(c, c.suspension), 0.5, accuracy: 0.01, id)
        }
    }

    func testTheBestSetupGainsAThirdToHalfASecondOnTheHalfMile() throws {
        for id in rearDrive {
            let c = try SharedData.car(id)
            let best = with(c, try SuspensionCheck.shareSetup(c, try cfg(), share: 1.0))
            XCTAssertEqual(SuspensionModel.share(best, try cfg()), 1.0, accuracy: 1e-9, id)
            let gain = try time(c, Sim.halfMileM) - time(best, Sim.halfMileM)
            XCTAssertTrue((0.35...0.50).contains(gain), "\(id) gain \(gain)")
            XCTAssertLessThan(try XCTUnwrap(try run(best, Sim.halfMileM).time60ft), try XCTUnwrap(try run(c, Sim.halfMileM).time60ft), id)
            XCTAssertFalse(try run(best, Sim.halfMileM).bottomedOut, id)
        }
    }

    func testABiggerShareIsAlwaysFaster() throws {
        for id in rearDrive {
            let c = try SharedData.car(id)
            let times = try [0.0, 0.3, 0.5, 1.0].map { share -> Double in
                let setup = try SuspensionCheck.shareSetup(c, try cfg(), share: share)
                XCTAssertEqual(SuspensionModel.share(with(c, setup), try cfg()), share, accuracy: 1e-6, "\(id) \(share)")
                XCTAssertEqual(setup.clearanceM, c.factorySuspension.clearanceM, id)
                return try time(with(c, setup), Sim.halfMileM)
            }
            XCTAssertTrue(zip(times, times.dropFirst()).allSatisfy { $1 < $0 - 0.05 }, "\(id) \(times)")
        }
        let kaze = try SharedData.car("kaze_sx2")
        XCTAssertThrowsError(try SuspensionCheck.shareSetup(kaze, try cfg(), share: 1.2))
        XCTAssertThrowsError(try SuspensionCheck.shareSetup(kaze, try cfg(), share: -0.1))
    }

    func testTheStiffestSetupIsSlowerThanTheFactoryOne() throws {
        let hard = try Suspension(stiffnessNPerM: try cfg().stiffnessNPerM.upperBound, dampingNsPerM: try cfg().dampingNsPerM.upperBound, clearanceM: 0.12)
        for id in rearDrive {
            let c = try SharedData.car(id)
            XCTAssertLessThan(SuspensionModel.share(with(c, hard), try cfg()), 0, id)
            XCTAssertGreaterThanOrEqual(try time(with(c, hard), Sim.halfMileM) - time(c, Sim.halfMileM), 0.3, id)
        }
    }

    func testAHeavierCarNeedsStifferSprings() throws {
        let vanguard = try SuspensionCheck.shareSetup(try SharedData.car("vanguard_v8"), try cfg(), share: 1.0)
        let kaze = try SuspensionCheck.shareSetup(try SharedData.car("kaze_sx2"), try cfg(), share: 1.0)
        XCTAssertGreaterThan(vanguard.stiffnessNPerM, kaze.stiffnessNPerM * 1.3)
    }

    func testSpringsDoNothingForTheAllWheelDriveCar() throws {
        let gtx = try SharedData.car("horizon_gtx")
        let best = with(gtx, try SuspensionCheck.shareSetup(gtx, try cfg(), share: 1.0))
        XCTAssertEqual(try time(best, Sim.halfMileM), try time(gtx, Sim.halfMileM), accuracy: 1e-9)
        XCTAssertLessThan(try time(clearance(gtx, 0.08), Sim.mileM), try time(gtx, Sim.mileM) - 0.1)
    }

    func testTheSameSetupGivesTheSameRace() throws {
        let kaze = try SharedData.car("kaze_sx2")
        let setup = with(kaze, try SuspensionCheck.shareSetup(kaze, try cfg(), share: 0.5))
        XCTAssertEqual(try run(setup, Sim.halfMileM), try run(setup, Sim.halfMileM))
    }

    func testAHighCarLaunchesBetterAndALowCarIsFasterOnTheMile() throws {
        for id in rearDrive {
            let c = try SharedData.car(id)
            let high = try clearance(c, 0.16)
            let low = try clearance(c, 0.10)
            XCTAssertLessThan(try time(high, Sim.halfMileM), try time(c, Sim.halfMileM), id)
            XCTAssertGreaterThan(try time(high, Sim.mileM), try time(c, Sim.mileM), id)
            XCTAssertLessThan(try time(low, Sim.mileM), try time(c, Sim.mileM), id)
        }
    }

    func testASoftLowCarBottomsOutAndLosesToAStifferOne() throws {
        let kaze = try SharedData.car("kaze_sx2")
        let best = try SuspensionCheck.shareSetup(kaze, try cfg(), share: 1.0)
        let soft = with(kaze, try Suspension(stiffnessNPerM: best.stiffnessNPerM, dampingNsPerM: best.dampingNsPerM, clearanceM: 0.08))
        let stiff = with(kaze, try Suspension(stiffnessNPerM: best.stiffnessNPerM * 2.2, dampingNsPerM: best.dampingNsPerM * 1.5, clearanceM: 0.08))
        XCTAssertTrue(try run(soft, Sim.halfMileM).bottomedOut)
        XCTAssertFalse(try run(stiff, Sim.halfMileM).bottomedOut)
        XCTAssertLessThan(try time(stiff, Sim.halfMileM), try time(soft, Sim.halfMileM))
        XCTAssertFalse(try run(with(kaze, best), Sim.halfMileM).bottomedOut)
    }

    func testTheBestSetupDependsOnTheDistance() throws {
        let kaze = try SharedData.car("kaze_sx2")
        let half = with(kaze, try SuspensionCheck.bestSetup(kaze, try cfg(), distanceM: Sim.halfMileM))
        let mile = with(kaze, try SuspensionCheck.bestSetup(kaze, try cfg(), distanceM: Sim.mileM))
        XCTAssertLessThan(mile.suspension.clearanceM, half.suspension.clearanceM, "half \(half.suspension) mile \(mile.suspension)")
        XCTAssertFalse(try run(half, Sim.halfMileM).bottomedOut)
        XCTAssertFalse(try run(mile, Sim.mileM).bottomedOut)
        XCTAssertLessThan(try time(mile, Sim.mileM), try time(half, Sim.mileM))
        XCTAssertLessThan(try time(half, Sim.halfMileM), try time(mile, Sim.halfMileM))
        XCTAssertLessThanOrEqual(try time(half, Sim.halfMileM), try time(with(kaze, try SuspensionCheck.shareSetup(kaze, try cfg(), share: 1.0)), Sim.halfMileM))
    }

    func testValuesOutsideTheRangeAreRefused() throws {
        let kaze = try SharedData.car("kaze_sx2")
        let s = kaze.suspension
        XCTAssertThrowsError(try Suspension(stiffnessNPerM: 0.0, dampingNsPerM: 3_000, clearanceM: 0.12))
        XCTAssertThrowsError(try run(with(kaze, try Suspension(stiffnessNPerM: 5_000, dampingNsPerM: 3_000, clearanceM: 0.12)), Sim.halfMileM))
        XCTAssertThrowsError(try run(with(kaze, try Suspension(stiffnessNPerM: s.stiffnessNPerM, dampingNsPerM: 20_000, clearanceM: s.clearanceM)), Sim.halfMileM))
        XCTAssertThrowsError(try run(with(kaze, try Suspension(stiffnessNPerM: s.stiffnessNPerM, dampingNsPerM: s.dampingNsPerM, clearanceM: 0.3)), Sim.halfMileM))
        let text = try SharedData.text("assets/tune/suspension.json")
        func load(_ from: String, _ to: String) throws -> SuspensionConfig {
            XCTAssertTrue(text.contains(from), from)
            return try SuspensionLoader.fromJson(text.replacingOccurrences(of: from, with: to))
        }
        XCTAssertThrowsError(try load("\"gripGain\": 0.10", "\"gripGain\": 0"))
        XCTAssertThrowsError(try load("\"bottomOutGrip\": 0.85", "\"bottomOutGrip\": 1.2"))
        XCTAssertThrowsError(try load("\"stopGapM\": 0.06", "\"stopGapM\": 0.09"))
        XCTAssertThrowsError(try load("[12000, 100000]", "[12000]"))
        XCTAssertThrowsError(try load("\"bestDampingRatio\": 0.70,", ""))
    }
}
