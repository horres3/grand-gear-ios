import GrandGearSim
import XCTest

final class ShiftPointTests: XCTestCase {
    private static let three = ["flywheel_light", "pistons_light", "crank_balance"]
    private static let lampLossS = 0.01
    private static let redlineLossS = 0.03

    private var works: EngineWorksConfig!
    private var tune: TuneConfig!
    private var suspension: SuspensionConfig!
    private var cars: [CarConfig] = []

    override func setUpWithError() throws {
        works = try EngineWorksLoader.fromJson(try SharedData.text("assets/tune/engineworks.json"))
        tune = try TuneLoader.fromJson(try SharedData.text("assets/tune/stage1.json"))
        suspension = try SharedData.suspension()
        cars = try ["kaze_sx2", "horizon_gtx", "apex_ultra", "zephyr_37", "vanguard_v8"].map { try SharedData.car($0) }
    }

    private func tuned(_ car: CarConfig) throws -> CarConfig {
        try ShareBuild.car(car, ecuShare: 1.0, gearboxShare: 1.0, suspensionShare: 1.0, tune: tune, suspension: suspension)
    }

    private func onLamp(_ car: CarConfig) throws -> Double {
        try XCTUnwrap(try ShiftSearch.handTime(car, distanceM: Sim.mileM, shiftRpm: car.shiftLightRpm, suspension: suspension))
    }

    private func best(_ car: CarConfig) throws -> Double {
        try XCTUnwrap(try ShiftSearch.bestTime(car, distanceM: Sim.mileM, suspension: suspension))
    }

    private func three(_ quality: Double) throws -> EngineSetup {
        try EngineSetup(quality: Dictionary(uniqueKeysWithValues: Self.three.map { ($0, quality) }))
    }

    func testAFactoryEngineKeepsTheLampAndTheAutoPointOfItsFile() throws {
        for car in cars {
            let lit = try ShiftSearch.lit(try tuned(car), suspension: suspension)
            XCTAssertEqual(lit.shiftLightRpm, car.shiftLightRpm, car.id)
            XCTAssertEqual(lit.autoShiftRpm, car.autoShiftRpm, car.id)
            XCTAssertEqual(lit.shiftRpm, car.shiftRpm, car.id)
        }
    }

    func testAnEngineBackAtTheFactoryGetsTheFactoryLampAgain() throws {
        let kaze = cars[0]
        let built = try ShiftSearch.lit(try tuned(try EngineBuild.car(kaze, works, try EngineSetup(quality: ["pistons_light": 1.0]))), suspension: suspension)
        XCTAssertNotEqual(built.shiftLightRpm, kaze.shiftLightRpm)
        let back = try ShiftSearch.lit(try built.withEngine(built.factoryEngine, shiftLightRpm: built.shiftLightRpm, shiftRpm: built.shiftRpm), suspension: suspension)
        XCTAssertEqual(back.shiftLightRpm, kaze.shiftLightRpm)
        XCTAssertNil(back.shiftRpm)
    }

    func testTheLampOfABuiltEngineSitsAtTheBestShiftPoint() throws {
        for car in cars {
            for quality in [0.4, 0.55, 0.7, 0.91, 1.0] {
                let built = try tuned(try EngineBuild.car(car, works, try three(quality)))
                let name = "\(car.id) at \(quality)"
                XCTAssertLessThanOrEqual(try onLamp(built) - best(built), Self.lampLossS, name)
                let gap = min(car.engine.redlineRpm - car.shiftLightRpm, 50.0)
                XCTAssertLessThanOrEqual(built.shiftLightRpm, built.engine.redlineRpm - gap, name)
                let wanted = built.shiftLightRpm + car.autoShiftRpm - car.shiftLightRpm
                XCTAssertEqual(built.autoShiftRpm, min(wanted, built.engine.redlineRpm * 0.995), accuracy: 1e-9, name)
            }
        }
    }

    func testAHigherRedlineAloneNeverCostsTimeOnTheLamp() throws {
        let rev = try EngineWorksConfig(
            systems: [try EngineSystem(id: "s", nodes: [try EngineNode(id: "n", works: [try EngineWork(id: "rev", kits: 1, fee: 0, minutes: 1, scaled: try WorkEffect(redlineRpm: 600.0))])], kit: "k")],
            highFrom: works.highFrom, highFull: works.highFull, tailFloor: works.tailFloor,
            greyShare: works.greyShare, blueShare: works.blueShare, purpleShare: works.purpleShare, shop: works.shop
        )
        for car in cars {
            let factory = try tuned(car)
            let revved = try tuned(try EngineBuild.car(car, rev, try EngineSetup(quality: ["rev": 1.0])))
            let loss = try onLamp(revved) - onLamp(factory)
            XCTAssertLessThanOrEqual(loss, Self.redlineLossS, "\(car.id): \(loss)")
        }
    }

    func testTheFlashedCarCarriesTheSameMapAsTheShareBuildAndKeepsItsLamp() throws {
        let built = try EngineBuild.car(cars[0], works, try three(0.55))
        let flashed = try ShareBuild.flashed(built, ecuShare: 0.7, tune: tune)
        XCTAssertEqual(try ShareBuild.car(built, ecuShare: 0.7, gearboxShare: 0.0, suspensionShare: 0.0, tune: tune, suspension: suspension).ecu, flashed.ecu)
        XCTAssertEqual(flashed.shiftLightRpm, built.shiftLightRpm)
        XCTAssertEqual(try ShareBuild.flashed(flashed, ecuShare: 0.0, tune: tune).ecu, .neutral)
    }

    func testTheSearchIsDeterministic() throws {
        let built = try tuned(try EngineBuild.car(cars[0], works, try three(0.55)))
        XCTAssertEqual(try ShiftSearch.lit(built, suspension: suspension), built)
    }
}
