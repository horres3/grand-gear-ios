import Foundation
import GrandGearSim
import XCTest

final class EngineWorksTests: XCTestCase {
    private static let exact = 1e-12
    private static let rounding = 1e-12

    private var worksText = ""
    private var works: EngineWorksConfig!
    private var tune: TuneConfig!
    private var suspension: SuspensionConfig!
    private var cars: [CarConfig] = []
    private var kaze: CarConfig { cars[0] }

    override func setUpWithError() throws {
        worksText = try SharedData.text("assets/tune/engineworks.json")
        works = try EngineWorksLoader.fromJson(worksText)
        tune = try TuneLoader.fromJson(try SharedData.text("assets/tune/stage1.json"))
        suspension = try SharedData.suspension()
        cars = try ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"].map { try SharedData.car($0) }
    }

    private func fitted(_ car: CarConfig, _ quality: [String: Double]) throws -> CarConfig {
        try EngineBuild.car(car, works, try EngineSetup(quality: quality))
    }

    private func bestHand(_ car: CarConfig, _ distance: Double) throws -> Double {
        try XCTUnwrap(try ShiftSearch.bestTime(car, distanceM: distance))
    }

    private func refusal(_ block: () throws -> Any) -> String {
        do {
            _ = try block()
            XCTFail("expected a refusal")
            return ""
        } catch {
            return (error as? SimError)?.message ?? "\(error)"
        }
    }

    private func oneWork(_ effect: WorkEffect) throws -> EngineWorksConfig {
        try EngineWorksConfig(
            systems: [try EngineSystem(id: "s", nodes: [try EngineNode(id: "n", works: [try EngineWork(id: "w", kits: 1, fee: 0, minutes: 1, scaled: effect)])], kit: "k")],
            highFrom: works.highFrom, highFull: works.highFull, tailFloor: works.tailFloor,
            greyShare: works.greyShare, blueShare: works.blueShare, purpleShare: works.purpleShare, shop: works.shop
        )
    }

    private func onlyW() throws -> EngineSetup { try EngineSetup(quality: ["w": 1.0]) }

    private func replaceFirst(_ text: String, _ of: String, _ with: String) -> String {
        guard let range = text.range(of: of) else { return text }
        return text.replacingCharacters(in: range, with: with)
    }

    private func replaced(_ of: String, _ with: String) -> String {
        worksText.replacingOccurrences(of: of, with: with)
    }

    private func copy(_ car: CarConfig, engine: EngineSpec? = nil, shiftRpm: Double? = nil) throws -> CarConfig {
        try CarConfig(
            id: car.id, name: car.name, body: car.body, engine: engine ?? car.engine, transmission: car.transmission,
            ecu: car.ecu, suspension: car.suspension, shiftRpm: shiftRpm ?? car.shiftRpm, bestGears: car.bestGears,
            shiftLightRpm: car.shiftLightRpm
        )
    }

    func testFactorySetupLeavesEveryCarAsItIs() throws {
        for car in cars {
            let built = try EngineBuild.car(car, works, .factorySetup)
            XCTAssertEqual(car, built, car.id)
            XCTAssertEqual(car.engine, car.factoryEngine, car.id)
            for distance in [Sim.halfMileM, Sim.mileM] {
                XCTAssertEqual(try simulate(car, RaceInput(), distanceM: distance), try simulate(built, RaceInput(), distanceM: distance), car.id)
            }
        }
    }

    func testTheStockCarIsTheFactoryEngineWithTheFactoryMapAndLights() throws {
        var built = try fitted(kaze, ["pistons_light": 0.55])
        built.ecu = try TuneCheck.withTune(kaze, tune, try TuneCheck.shareTune(kaze, tune, share: 0.5)).ecu
        XCTAssertNotEqual(built.engine, kaze.engine)
        let stock = built.stockCar
        XCTAssertEqual(stock.engine, kaze.engine)
        XCTAssertEqual(stock.ecu, .neutral)
        XCTAssertEqual(stock.shiftLightRpm, kaze.shiftLightRpm)
        XCTAssertEqual(stock.shiftRpm, kaze.shiftRpm)
        XCTAssertEqual(stock.transmission, built.transmission)
        XCTAssertEqual(kaze.stockCar, kaze)
    }

    func testCatalogueHoldsTheCrankTrainAndSixSystemsToCome() throws {
        XCTAssertEqual(works.systems.map(\.id), ["crank_train", "valvetrain", "fuel", "air", "oil", "cooling", "exhaust"])
        XCTAssertEqual(works.systems[0].nodes.map(\.id), ["flywheel", "pistons", "crank"])
        XCTAssertTrue(works.systems.dropFirst().allSatisfy { $0.nodes.isEmpty })
        let table = Dictionary(uniqueKeysWithValues: works.works.map { ($0.id, [$0.kits, $0.fee, $0.minutes]) })
        XCTAssertEqual(table, [
            "flywheel_light": [1, 200, 30],
            "flywheel_superlight": [1, 400, 45],
            "pistons_light": [1, 800, 120],
            "pistons_short": [1, 800, 120],
            "crank_balance": [1, 400, 60],
        ])
        XCTAssertEqual(try works.nodeOf("pistons_short"), "pistons")
    }

    func testEveryWorkKeepsTheFactoryMapFreeOfKnock() throws {
        for car in cars {
            try works.check(car)
            for work in works.works {
                for quality in [0.4, 0.55, 0.7, 1.0] {
                    let built = try fitted(car, [work.id: quality])
                    XCTAssertTrue((Sim.knockMarginMin...Sim.knockMarginMax).contains(built.engine.knockMargin), "\(car.id) \(work.id)")
                    var rpm = built.engine.idleRpm
                    while rpm <= built.engine.redlineRpm {
                        XCTAssertEqual(EngineModel.knockRisk(built, rpm: rpm, load: 1.0), 0.0, accuracy: Self.rounding, "\(car.id) \(work.id) \(rpm)")
                        rpm += 100.0
                    }
                }
            }
        }
    }

    func testLightFlywheelOnlyLowersInertiaAndTheLaunch() throws {
        let built = try fitted(kaze, ["flywheel_light": 1.0])
        XCTAssertEqual(built.engine.flywheelInertiaKgM2, kaze.engine.flywheelInertiaKgM2 * 0.80, accuracy: Self.exact)
        XCTAssertEqual(built.engine.launchGripFactor, 0.985, accuracy: Self.exact)
        XCTAssertEqual(built.engine.launchRpmFactor, 0.97, accuracy: Self.exact)
        XCTAssertEqual(built.engine.torqueCurve, kaze.engine.torqueCurve)
        XCTAssertEqual(built.engine.redlineRpm, kaze.engine.redlineRpm)
        XCTAssertEqual(built.engine.knockMargin, kaze.engine.knockMargin)
        XCTAssertEqual(built.shiftLightRpm, kaze.shiftLightRpm)
        XCTAssertEqual(built.factoryEngine, kaze.engine)
    }

    func testLightPistonsRaiseTheRedlineAndTheTopOfTheCurve() throws {
        let built = try fitted(kaze, ["pistons_light": 1.0])
        let e = built.engine
        XCTAssertEqual(e.redlineRpm, 7600.0, accuracy: Self.exact)
        XCTAssertEqual(e.flywheelInertiaKgM2, kaze.engine.flywheelInertiaKgM2 * 0.94, accuracy: Self.exact)
        XCTAssertEqual(e.knockMargin, -0.020, accuracy: 1e-9)
        XCTAssertEqual(e.baseTorque(rpm: 4000.0), kaze.engine.baseTorque(rpm: 4000.0), accuracy: Self.exact)
        XCTAssertEqual(e.baseTorque(rpm: 7000.0), kaze.engine.baseTorque(rpm: 7000.0) * 1.015, accuracy: 1e-9)
        XCTAssertEqual(e.launchGripFactor, 1.0)
        XCTAssertEqual(e.launchRpmFactor, 1.0)
        XCTAssertEqual(built.shiftLightRpm, kaze.shiftLightRpm + 400.0, accuracy: Self.exact)
        XCTAssertEqual(built.autoShiftRpm, 7600.0 * 0.97, accuracy: 1e-9)
    }

    func testQualityScalesTheGainButNotThePrice() throws {
        let half = try fitted(kaze, ["pistons_light": 0.5]).engine
        XCTAssertEqual(half.redlineRpm, 7400.0, accuracy: Self.exact)
        XCTAssertEqual(half.flywheelInertiaKgM2, kaze.engine.flywheelInertiaKgM2 * 0.97, accuracy: Self.exact)
        XCTAssertEqual(half.baseTorque(rpm: 7000.0), kaze.engine.baseTorque(rpm: 7000.0) * 1.0075, accuracy: 1e-9)
        XCTAssertEqual(half.knockMargin, -0.020, accuracy: 1e-9)

        let short = try fitted(kaze, ["pistons_short": 0.5]).engine
        XCTAssertEqual(short.knockMargin, kaze.engine.knockMargin + 0.010, accuracy: 1e-9)
        XCTAssertEqual(short.redlineRpm, kaze.engine.redlineRpm)
        for point in kaze.engine.torqueCurve {
            XCTAssertEqual(short.baseTorque(rpm: point.rpm), point.nm * 0.995, accuracy: 1e-9)
        }
    }

    func testTorqueBeyondTheFactoryRedlineFallsWithTheLastSlopeButNotBelowHalf() throws {
        let balanced = try fitted(kaze, ["crank_balance": 1.0]).engine
        XCTAssertEqual(balanced.redlineRpm, 7400.0, accuracy: Self.exact)
        XCTAssertEqual(balanced.baseTorque(rpm: 7400.0), (225.0 - 10.0) * 1.01, accuracy: 1e-9)
        XCTAssertEqual(balanced.baseTorque(rpm: 7200.0), 225.0 * 1.01, accuracy: 1e-9)

        let far = try EngineBuild.engine(kaze.engine, try oneWork(try WorkEffect(redlineRpm: 6000.0)), try onlyW())
        XCTAssertEqual(far.redlineRpm, 13200.0, accuracy: Self.exact)
        XCTAssertEqual(far.baseTorque(rpm: 8200.0), 175.0, accuracy: 1e-9)
        XCTAssertEqual(far.baseTorque(rpm: 9450.0), 112.5, accuracy: 1e-9)
        XCTAssertEqual(far.baseTorque(rpm: 11000.0), 112.5, accuracy: 1e-9)
        XCTAssertEqual(far.baseTorque(rpm: 13200.0), 112.5, accuracy: 1e-9)

        let cut = try EngineBuild.engine(kaze.engine, try oneWork(try WorkEffect(redlineRpm: -300.0)), try onlyW())
        XCTAssertEqual(cut.redlineRpm, 6900.0, accuracy: Self.exact)
        XCTAssertEqual(try XCTUnwrap(cut.torqueCurve.last).nm, kaze.engine.baseTorque(rpm: 6900.0), accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(cut.torqueCurve.last).rpm, 6900.0, accuracy: Self.exact)

        let zephyr = cars[2]
        let stroked = try EngineBuild.engine(zephyr.engine, try oneWork(try WorkEffect(redlineRpm: -600.0, torque: 0.02)), try onlyW())
        XCTAssertEqual(stroked.redlineRpm, 6900.0, accuracy: Self.exact)
        for rpm in [1000.0, 4000.0, 5200.0, 6900.0] {
            XCTAssertEqual(stroked.baseTorque(rpm: rpm), zephyr.engine.baseTorque(rpm: rpm) * 1.02, accuracy: 1e-9)
        }
        let short = try EngineBuild.engine(zephyr.engine, try oneWork(try WorkEffect(redlineRpm: -600.0)), try onlyW())
        for rpm in [1000.0, 4500.0, 6000.0, 6900.0] {
            XCTAssertEqual(short.baseTorque(rpm: rpm), zephyr.engine.baseTorque(rpm: rpm), accuracy: 1e-9)
        }
        let deep = try oneWork(try WorkEffect(redlineRpm: -5000.0))
        XCTAssertTrue(refusal { try deep.check(self.kaze) }.contains("torque peak"))
        XCTAssertTrue(refusal { try EngineBuild.engine(self.kaze.engine, deep, try self.onlyW()) }.contains("torque peak"))
    }

    func testRefiningAddsAShareOfWhatIsLeft() throws {
        XCTAssertEqual(try works.refined(0.55, .purple), 0.865, accuracy: Self.exact)
        XCTAssertEqual(
            try fitted(kaze, ["flywheel_light": 0.865]).engine.flywheelInertiaKgM2,
            kaze.engine.flywheelInertiaKgM2 * (1 - 0.173), accuracy: Self.exact
        )
        func chain(_ grade: WorkGrade, _ times: Int) throws -> Double {
            var q = 0.0
            for _ in 0..<times { q = try works.refined(q, grade) }
            return q
        }
        XCTAssertEqual(try chain(.purple, 1), 0.70, accuracy: Self.exact)
        XCTAssertEqual(try chain(.purple, 2), 0.91, accuracy: Self.exact)
        XCTAssertEqual(try chain(.purple, 3), 0.973, accuracy: Self.exact)
        XCTAssertEqual(try chain(.blue, 2), 0.7975, accuracy: Self.exact)
        XCTAssertEqual(try chain(.grey, 5), 0.92224, accuracy: Self.exact)
        XCTAssertThrowsError(try works.refined(1.2, .grey))
    }

    func testWorksOfDifferentNodesAddUpAndRebuildingIsStable() throws {
        let pairs = [("crank_balance", 0.7), ("flywheel_light", 0.55), ("pistons_light", 0.55)]
        let setup = try EngineSetup(quality: Dictionary(uniqueKeysWithValues: pairs))
        let built = try EngineBuild.car(kaze, works, setup)
        XCTAssertEqual(built.engine.redlineRpm, kaze.engine.redlineRpm + 400.0 * 0.55 + 200.0 * 0.7, accuracy: 1e-9)
        XCTAssertEqual(
            built.engine.flywheelInertiaKgM2, kaze.engine.flywheelInertiaKgM2 * (1 - 0.20 * 0.55) * (1 - 0.06 * 0.55), accuracy: Self.exact
        )
        XCTAssertEqual(try EngineBuild.car(built, works, setup), built)
        XCTAssertEqual(try EngineBuild.car(kaze, works, try EngineSetup(quality: Dictionary(uniqueKeysWithValues: pairs.reversed()))), built)
        XCTAssertEqual(try EngineBuild.car(built, works, .factorySetup), kaze)
    }

    func testTheBestShiftSearchIsTheFastestOfItsGridAndKnowsTheSuspension() throws {
        let best = try bestHand(kaze, Sim.halfMileM)
        var fastest = Double.greatestFiniteMagnitude
        for i in 0...40 {
            let shift = kaze.engine.redlineRpm * (0.80 + Double(i) * 0.005)
            fastest = min(fastest, try XCTUnwrap(try ShiftSearch.handTime(kaze, distanceM: Sim.halfMileM, shiftRpm: shift)))
        }
        XCTAssertEqual(best, fastest)
        XCTAssertEqual(try XCTUnwrap(try ShiftSearch.handTime(kaze, distanceM: Sim.halfMileM, shiftRpm: kaze.shiftLightRpm)), best, accuracy: 0.001)
        XCTAssertEqual(try bestHand(kaze, Sim.halfMileM), best)
        XCTAssertEqual(try XCTUnwrap(try ShiftSearch.bestTime(kaze, distanceM: Sim.halfMileM, suspension: suspension)), best)
        var stiff = kaze
        stiff.suspension = try SuspensionCheck.shareSetup(kaze, suspension, share: 1.0)
        XCTAssertLessThan(try XCTUnwrap(try ShiftSearch.bestTime(stiff, distanceM: Sim.halfMileM, suspension: suspension)), best)
    }

    func testASetupIsRefusedWhenItDoesNotFitTheCatalogue() {
        XCTAssertTrue(refusal { try self.fitted(self.kaze, ["turbo_big": 1.0]) }.contains("unknown works"))
        XCTAssertTrue(refusal { try self.fitted(self.kaze, ["flywheel_light": 0.5, "flywheel_superlight": 0.5]) }.contains("only one work fits"))
        XCTAssertTrue(refusal { try EngineSetup(quality: ["flywheel_light": 0.0]) }.contains("quality"))
        XCTAssertTrue(refusal { try EngineSetup(quality: ["flywheel_light": 1.01]) }.contains("quality"))
    }

    func testSuperlightFlywheelLosesTheLaunchAndWinsTheMile() throws {
        func mile(_ car: CarConfig) throws -> RaceResult { try simulate(car, RaceInput(), distanceM: Sim.mileM) }
        let factory = try mile(kaze)
        let light = try mile(try fitted(kaze, ["flywheel_light": 1.0]))
        let superlight = try mile(try fitted(kaze, ["flywheel_superlight": 1.0]))
        XCTAssertGreaterThan(try XCTUnwrap(light.time60ft), try XCTUnwrap(factory.time60ft))
        XCTAssertGreaterThan(try XCTUnwrap(superlight.time60ft), try XCTUnwrap(light.time60ft))
        XCTAssertLessThan(try XCTUnwrap(light.timeFinish), try XCTUnwrap(factory.timeFinish))
        XCTAssertLessThan(try XCTUnwrap(superlight.timeFinish), try XCTUnwrap(factory.timeFinish))
    }

    func testShortPistonsLoseOnTheFactoryMapAndWinOnTheBestOne() throws {
        let short = try fitted(kaze, ["pistons_short": 1.0])
        func mile(_ car: CarConfig, _ ecuShare: Double) throws -> Double {
            let shared = try ShareBuild.car(car, ecuShare: ecuShare, gearboxShare: 0, suspensionShare: 0, tune: tune, suspension: suspension)
            return try XCTUnwrap(try simulate(shared, RaceInput(), distanceM: Sim.mileM, suspension: suspension).timeFinish)
        }
        XCTAssertGreaterThan(try mile(short, 0.0), try mile(kaze, 0.0))
        XCTAssertLessThan(try mile(short, 1.0), try mile(kaze, 1.0))
    }

    func testLightPistonsOnTheFactoryKazeGiveTheNumbersOfTheOrderCard() throws {
        let light = try fitted(kaze, ["pistons_light": 1.0])
        XCTAssertEqual(try bestHand(light, Sim.halfMileM) - bestHand(kaze, Sim.halfMileM), -0.09, accuracy: 0.005)
        XCTAssertEqual(try bestHand(light, Sim.mileM) - bestHand(kaze, Sim.mileM), -0.16, accuracy: 0.005)
    }

    func testTheSameShareOnTheBuiltEngineGivesAMapWithoutKnock() throws {
        let light = try fitted(kaze, ["pistons_light": 1.0])
        XCTAssertTrue(try TuneCheck.check(light, tune, try TuneCheck.bestTune(kaze, tune)).knock)
        for car in [light, try fitted(kaze, ["pistons_short": 1.0])] {
            for share in [0.0, 0.5, 1.0] {
                let result = try TuneCheck.check(car, tune, try TuneCheck.shareTune(car, tune, share: share))
                XCTAssertFalse(result.knock, "share \(share)")
                XCTAssertEqual(result.score, share, accuracy: 1e-3, "share \(share)")
            }
        }
    }

    func testHeldLaunchRpmDropsWithTheFlywheel() throws {
        func held(_ car: CarConfig, _ input: RaceInput) throws -> Double {
            let race = try Race(car: car, distanceM: Sim.mileM, input: input)
            race.step(throttle: 1.0, shift: 0)
            return race.rpm
        }
        let superlight = try fitted(kaze, ["flywheel_superlight": 1.0])
        XCTAssertEqual(try held(kaze, RaceInput()), 4000.0)
        XCTAssertEqual(try held(superlight, RaceInput()), 4000.0 * 0.93, accuracy: Self.exact)
        XCTAssertEqual(try held(superlight, RaceInput(launchRpm: 5000.0)), 5000.0 * 0.93, accuracy: Self.exact)
        XCTAssertEqual(try held(superlight, RaceInput(launchRpm: 900.0)), kaze.engine.idleRpm)
    }

    func testABuildDoesNotDependOnTheBuildsBeforeIt() throws {
        let first = try EngineSetup(quality: ["pistons_light": 0.55, "flywheel_light": 0.4])
        let second = try EngineSetup(quality: ["pistons_light": 0.865, "crank_balance": 0.7975, "flywheel_superlight": 0.91])
        for car in cars {
            let straight = try EngineBuild.car(car, works, second)
            XCTAssertEqual(try EngineBuild.car(try EngineBuild.car(car, works, first), works, second), straight, car.id)
            XCTAssertEqual(try EngineBuild.car(straight, works, .factorySetup), car, car.id)
        }
        let own = try copy(kaze, shiftRpm: 7000.0)
        XCTAssertEqual(try EngineBuild.car(own, works, try EngineSetup(quality: ["pistons_light": 1.0])).autoShiftRpm, 7400.0, accuracy: Self.exact)
    }

    func testEveryCarRunsFasterWithTheWholeCrankTrain() throws {
        let whole = try EngineSetup(quality: ["flywheel_light": 1.0, "pistons_light": 1.0, "crank_balance": 1.0])
        for car in cars {
            let built = try EngineBuild.car(car, works, whole)
            for distance in [Sim.halfMileM, Sim.mileM] {
                let before = try simulate(car, RaceInput(), distanceM: distance)
                let after = try simulate(built, RaceInput(), distanceM: distance)
                XCTAssertFalse(after.detonation, car.id)
                XCTAssertLessThan(try XCTUnwrap(after.timeFinish), try XCTUnwrap(before.timeFinish), car.id)
                XCTAssertGreaterThan(after.maxRpm, before.maxRpm, car.id)
            }
            XCTAssertGreaterThan(Dyno.peakPower(built).value, Dyno.peakPower(car).value, car.id)
        }
    }

    func testLoaderRefusesABrokenCatalogue() throws {
        func refused(_ of: String, _ with: String) -> String {
            refusal { try EngineWorksLoader.fromJson(self.replaced(of, with)) }
        }
        XCTAssertTrue(refused("\"highTorque\": 0.01 ", "\"boost\": 0.01 ").contains("unknown effects"))
        XCTAssertTrue(refused("\"fixed\": { \"torque\"", "\"fixd\": { \"torque\"").contains("unknown fields"))
        XCTAssertTrue(refused("\"inertia\": -0.35", "\"inertia\": -1.35").contains("cannot remove all"))
        XCTAssertTrue(refused("\"fee\": 200", "\"fee\": -200").contains("negative price"))
        XCTAssertTrue(refused("\"minutes\": 30", "\"minutes\": 0").contains("no duration"))
        XCTAssertTrue(refused("\"minutes\": 30", "\"minutes\": 30.5").contains("whole number"))
        XCTAssertTrue(refused("\"flywheel_superlight\"", "\"flywheel_light\"").contains("work ids must be unique"))
        XCTAssertTrue(refused("\"id\": \"crank\"", "\"id\": \"pistons\"").contains("node ids must be unique"))
        XCTAssertTrue(refused("\"blue\": 0.55", "\"blue\": 0.75").contains("quality shares"))
        XCTAssertTrue(refused("\"launchGrip\": -0.05", "\"launchGrip\": 0.05").contains("can only drop"))
        let deeper = try EngineWorksLoader.fromJson(replaced("\"knockMargin\": -0.005", "\"knockMargin\": -0.010"))
        XCTAssertTrue(refusal { try deeper.check(self.kaze) }.contains("knock margin of kaze_sx2"))
        XCTAssertTrue(refusal { try EngineBuild.car(self.kaze, deeper, try EngineSetup(quality: ["pistons_light": 1.0])) }.contains("knock margin"))
    }

    func testTheCatalogueRefusesWhatTheSaveCannotHold() throws {
        let limit = "limits of the save"
        XCTAssertTrue(refusal { try EngineWorksLoader.fromJson(self.replaceFirst(self.worksText, "\"kits\": 1,", "\"kits\": 10,")) }.contains(limit))
        XCTAssertTrue(refusal { try EngineWorksLoader.fromJson(self.replaced("\"fee\": 200", "\"fee\": 1000001")) }.contains(limit))
        XCTAssertTrue(refusal { try EngineWorksLoader.fromJson(self.replaced("\"minutes\": 30", "\"minutes\": 43201")) }.contains(limit))
        XCTAssertTrue(refusal { try EngineWorksLoader.fromJson(self.replaced("\"swapMinutes\": 10", "\"swapMinutes\": 43201")) }.contains(limit))
        let widest = replaceFirst(worksText, "\"kits\": 1,", "\"kits\": 9,")
            .replacingOccurrences(of: "\"fee\": 200", with: "\"fee\": 1000000")
            .replacingOccurrences(of: "\"minutes\": 30", with: "\"minutes\": 43200")
        XCTAssertEqual(try EngineWorksLoader.fromJson(widest).work("flywheel_light").minutes, 43200)

        let plain = "must not hold"
        for id in ["fly\"wheel", "fly\\wheel", "fly\nwheel"] {
            XCTAssertTrue(refusal { try EngineWork(id: id, kits: 1, fee: 0, minutes: 1, scaled: .none) }.contains(plain), id)
            XCTAssertTrue(refusal {
                try EngineNode(id: id, works: [try EngineWork(id: "w", kits: 1, fee: 0, minutes: 1, scaled: .none)])
            }.contains(plain), id)
            XCTAssertTrue(refusal { try EngineSystem(id: id, nodes: []) }.contains(plain), id)
            XCTAssertTrue(refusal { try EngineSystem(id: "s", nodes: [], kit: id) }.contains(plain), id)
        }
    }

    func testACarWhoseCurveDoesNotEndAtTheRedlineIsRefused() throws {
        for car in cars { try works.check(car) }
        let engine = kaze.engine
        func with(_ curve: [TorquePoint]) throws -> EngineSpec {
            try EngineSpec(
                idleRpm: engine.idleRpm, redlineRpm: engine.redlineRpm, flywheelInertiaKgM2: engine.flywheelInertiaKgM2, torqueCurve: curve,
                knockMargin: engine.knockMargin, launchGripFactor: engine.launchGripFactor, launchRpmFactor: engine.launchRpmFactor
            )
        }
        let past = try with(engine.torqueCurve + [TorquePoint(rpm: engine.redlineRpm + 300.0, nm: 200.0)])
        let short = try with(Array(engine.torqueCurve.dropLast()))
        for broken in [past, short] {
            let car = try copy(kaze, engine: broken)
            XCTAssertTrue(refusal { try self.works.check(car) }.contains("must end at the redline"))
            XCTAssertTrue(refusal {
                try EngineBuild.engine(broken, self.works, try EngineSetup(quality: ["pistons_light": 1.0]))
            }.contains("must end at the redline"))
            XCTAssertEqual(try EngineBuild.engine(broken, works, .factorySetup), broken)
        }
    }

    func testEveryNumberMatchesTheTranscriptOfTheKotlinModel() throws {
        let world = try CampaignWorld.load()
        func hex(_ value: Double) -> String { String(value.bitPattern, radix: 16) }
        var lines: [String] = []
        for race in world.full.races where !race.engine.factory {
            lines.append("oppw \(race.id) \(hex(try world.time(race)))")
        }
        let setups: [(String, [String: Double])] = [
            ("whole", ["flywheel_light": 1.0, "pistons_light": 1.0, "crank_balance": 1.0]),
            ("second", ["pistons_light": 0.865, "crank_balance": 0.7975, "flywheel_superlight": 0.91]),
            ("short", ["pistons_short": 0.55, "flywheel_light": 0.7]),
        ]
        for car in cars {
            for (name, quality) in setups {
                let b = try fitted(car, quality)
                let e = b.engine
                let curve = e.torqueCurve.map { hex($0.rpm) + ":" + hex($0.nm) }.joined(separator: ",")
                let half = try XCTUnwrap(try simulate(b, RaceInput(), distanceM: Sim.halfMileM, suspension: suspension).timeFinish)
                let mile = try XCTUnwrap(try simulate(b, RaceInput(), distanceM: Sim.mileM, suspension: suspension).timeFinish)
                let hand = try XCTUnwrap(try ShiftSearch.bestTime(b, distanceM: Sim.halfMileM, suspension: suspension))
                lines.append(
                    "built \(car.id) \(name) \(hex(e.redlineRpm)) \(hex(e.flywheelInertiaKgM2)) \(hex(e.knockMargin)) \(hex(e.launchGripFactor))"
                        + " \(hex(e.launchRpmFactor)) \(hex(b.shiftLightRpm)) \(hex(b.autoShiftRpm)) \(curve) \(hex(half)) \(hex(mile)) \(hex(hand))"
                )
            }
        }
        let expected = EngineWorksTests.kotlin.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.count, expected.count)
        for (a, e) in zip(lines, expected) where a != e {
            XCTFail("\nswift:  \(a)\nkotlin: \(e)")
        }
    }

    private static let kotlin = """
        oppw club_dyno 4040f97f3ca373f1
        oppw club_king 4040e60d7880f2fb
        built kaze_sx2 whole 40be780000000000 3fc15379fa97e133 bf947ae147ae147b 3fef851eb851eb85 3fef0a3d70a3d70a 40bc200000000000 40bd8e0000000000 408f400000000000:405e000000000000,4091300000000000:405f400000000000,4092c00000000000:4060400000000000,4094500000000000:4060e00000000000,4095e00000000000:4061800000000000,4097700000000000:4062200000000000,4099000000000000:4062c00000000000,409a900000000000:4063600000000000,409c200000000000:4064000000000000,409db00000000000:4064a00000000000,409f400000000000:4065400000000000,40a0680000000000:4066c00000000000,40a1300000000000:4068400000000000,40a1f80000000000:4069c00000000000,40a2c00000000000:406b400000000000,40a3880000000000:406cc00000000000,40a4500000000000:406e800000000000,40a5180000000000:4070200000000000,40a5e00000000000:4071000000000000,40a6a80000000000:4071e00000000000,40a7700000000000:4072c00000000000,40a8380000000000:4073400000000000,40a9000000000000:4073c00000000000,40a9c80000000000:4074400000000000,40aa900000000000:4074c00000000000,40ab580000000000:4075400000000000,40ac200000000000:4075666666666666,40ace80000000000:40758ccccccccccd,40adb00000000000:4075b33333333333,40ae780000000000:4075d9999999999a,40af400000000000:4076000000000000,40b0040000000000:4075e9999999999a,40b0680000000000:4075d33333333333,40b0cc0000000000:4075bccccccccccd,40b1300000000000:4075aa45a0a07d89,40b1940000000000:40759edfda8d04f9,40b1f80000000000:407579aad8da9bff,40b25c0000000000:40755444c9360c36,40b2c00000000000:40752eadab9f559b,40b3240000000000:407508e580167830,40b3880000000000:4074e2ec469b73f4,40b3ec0000000000:4074ac85e7b272f6,40b4500000000000:407475de20dbe8e1,40b4b40000000000:40743ef4f217d5b7,40b5180000000000:407407ca5b663976,40b57c0000000000:4073d05e5cc71420,40b5e00000000000:4073884bfdca1a12,40b6440000000000:407338b851eb851f,40b6a80000000000:4072e6b53f7ced91,40b70c0000000000:407294b22d0e5604,40b7700000000000:407242af1a9fbe77,40b7d40000000000:4071f0ac083126ea,40b8380000000000:40719ea8f5c28f5c,40b89c0000000000:40714ca5e353f7cf,40b9000000000000:4070faa2d0e56042,40b9640000000000:4070a89fbe76c8b4,40b9c80000000000:4070569cac083127,40ba2c0000000000:407004999999999a,40ba900000000000:406f652d0e560419,40baf40000000000:406ec126e978d4fe,40bb580000000000:406e1d20c49ba5e3,40bbbc0000000000:406d791a9fbe76c9,40bc200000000000:406cd5147ae147ae,40bc840000000000:406c310e56041894,40bce80000000000:406b8d083126e979,40bd4c0000000000:406ae9020c49ba5e,40bdb00000000000:406a44fbe76c8b44,40be140000000000:4069a0f5c28f5c29,40be780000000000:4068fcef9db22d0e 40362142c54497d1 4041783985ee638f 4035d87cee013d03
        built kaze_sx2 second 40be198000000000 3fbdc60fb760b27c bf947ae147ae147b 3fee8b4395810625 3fedf62b6ae7d567 40bbc18000000000 40bd3255c28f5c29 408f400000000000:405e000000000000,4091300000000000:405f400000000000,4092c00000000000:4060400000000000,4094500000000000:4060e00000000000,4095e00000000000:4061800000000000,4097700000000000:4062200000000000,4099000000000000:4062c00000000000,409a900000000000:4063600000000000,409c200000000000:4064000000000000,409db00000000000:4064a00000000000,409f400000000000:4065400000000000,40a0680000000000:4066c00000000000,40a1300000000000:4068400000000000,40a1f80000000000:4069c00000000000,40a2c00000000000:406b400000000000,40a3880000000000:406cc00000000000,40a4500000000000:406e800000000000,40a5180000000000:4070200000000000,40a5e00000000000:4071000000000000,40a6a80000000000:4071e00000000000,40a7700000000000:4072c00000000000,40a8380000000000:4073400000000000,40a9000000000000:4073c00000000000,40a9c80000000000:4074400000000000,40aa900000000000:4074c00000000000,40ab580000000000:4075400000000000,40ac200000000000:4075666666666666,40ace80000000000:40758ccccccccccd,40adb00000000000:4075b33333333333,40ae780000000000:4075d9999999999a,40af400000000000:4076000000000000,40b0040000000000:4075e9999999999a,40b0680000000000:4075d33333333333,40b0cc0000000000:4075bccccccccccd,40b1300000000000:4075a9a42c34d704,40b1940000000000:40759c739dd3f0ad,40b1f80000000000:4075757c9039890e,40b25c0000000000:40754e5c7228f93a,40b2c00000000000:4075271343a24133,40b3240000000000:4074ffa104a560f9,40b3880000000000:4074d805b532588a,40b3ec0000000000:4074a00f078536a8,40b4500000000000:407467e1993a89d7,40b4b40000000000:40742f7d6a525216,40b5180000000000:4073f6e27acc8f65,40b57c0000000000:4073be10caa941c6,40b5e00000000000:407374b3d3c20120,40b6440000000000:4073250e82c6ef3d,40b6a80000000000:4072d35f55ee491f,40b70c0000000000:407281b02915a300,40b7700000000000:40723000fc3cfce1,40b7d40000000000:4071de51cf6456c2,40b8380000000000:40718ca2a28bb0a3,40b89c0000000000:40713af375b30a84,40b9000000000000:4070e94448da6465,40b9640000000000:407097951c01be46,40b9c80000000000:407045e5ef291827,40ba2c0000000000:406fe86d84a0e411,40ba900000000000:406f450f2aef97d3,40baf40000000000:406ea1b0d13e4b96,40bb580000000000:406dfe52778cff58,40bbbc0000000000:406d5af41ddbb31a,40bc200000000000:406cb795c42a66dc,40bc840000000000:406c14376a791a9e,40bce80000000000:406b70d910c7ce61,40bd4c0000000000:406acd7ab7168223,40bdb00000000000:406a2a1c5d6535e5,40be140000000000:406986be03b3e9a7,40be198000000000:40697dc1c9027b38 40362275298c927f 4041772cb4c3b963 4035de178d976e54
        built kaze_sx2 short 40bc200000000000 3fc3d07c84b5dcc6 bf70624dd2f1a9fa 3fefa9fbe76c8b44 3fef53f7ced91687 40b9c80000000000 40bb480000000000 408f400000000000:405dd9999999999a,4091300000000000:405f180000000000,4092c00000000000:40602b3333333333,4094500000000000:4060ca6666666666,4095e00000000000:406169999999999a,4097700000000000:406208cccccccccd,4099000000000000:4062a80000000000,409a900000000000:4063473333333333,409c200000000000:4063e66666666666,409db00000000000:406485999999999a,409f400000000000:406524cccccccccd,40a0680000000000:4066a2e147ae147b,40a1300000000000:406820f5c28f5c29,40a1f80000000000:40699f0a3d70a3d7,40a2c00000000000:406b1d1eb851eb85,40a3880000000000:406c9b3333333333,40a4500000000000:406e58f5c28f5c29,40a5180000000000:40700b5c28f5c28f,40a5e00000000000:4070ea3d70a3d70a,40a6a80000000000:4071c91eb851eb85,40a7700000000000:4072a80000000000,40a8380000000000:4073275c28f5c28f,40a9000000000000:4073a6b851eb851f,40a9c80000000000:407426147ae147ae,40aa900000000000:4074a570a3d70a3d,40ab580000000000:407524cccccccccd,40ac200000000000:40754b020c49ba5e,40ace80000000000:407571374bc6a7f0,40adb00000000000:4075976c8b439581,40ae780000000000:4075bda1cac08313,40af400000000000:4075e3d70a3d70a4,40b0040000000000:4075cd8d4fdf3b65,40b0680000000000:4075b74395810625,40b0cc0000000000:4075a0f9db22d0e6,40b1300000000000:40758ab020c49ba5,40b1940000000000:4075746666666666,40b1f80000000000:407544a3d70a3d71,40b25c0000000000:407514e147ae147b,40b2c00000000000:4074e51eb851eb85,40b3240000000000:4074b55c28f5c28f,40b3880000000000:407485999999999a,40b3ec0000000000:407445eb851eb852,40b4500000000000:4074063d70a3d70a,40b4b40000000000:4073c68f5c28f5c3,40b5180000000000:407386e147ae147b,40b57c0000000000:4073473333333333,40b5e00000000000:4072f7999999999a,40b6440000000000:4072a80000000000,40b6a80000000000:4072586666666666,40b70c0000000000:407208cccccccccd,40b7700000000000:4071b93333333333,40b7d40000000000:407169999999999a,40b8380000000000:40711a0000000000,40b89c0000000000:4070ca6666666666,40b9000000000000:40707acccccccccd,40b9640000000000:40702b3333333333,40b9c80000000000:406fb73333333333,40ba2c0000000000:406f180000000000,40ba900000000000:406e78cccccccccd,40baf40000000000:406dd9999999999a,40bb580000000000:406d3a6666666666,40bbbc0000000000:406c9b3333333333,40bc200000000000:406bfc0000000000 4036486cc1aa38ab 4041900cd3d18db8 403604946d69b018
        built apex_ultra whole 40bce80000000000 3fc52d234eb9a177 bf916872b020c49c 3fef851eb851eb85 3fef0a3d70a3d70a 40bcb60000000000 40bc0a0000000000 408f400000000000:4062c00000000000,4091300000000000:4063a00000000000,4092c00000000000:4064800000000000,4094500000000000:4065600000000000,4095e00000000000:4066400000000000,4097700000000000:4067200000000000,4099000000000000:4068000000000000,409a900000000000:4068e00000000000,409c200000000000:4069c00000000000,409db00000000000:406aa00000000000,409f400000000000:406b800000000000,40a0680000000000:406e400000000000,40a1300000000000:4070800000000000,40a1f80000000000:4071e00000000000,40a2c00000000000:4073400000000000,40a3880000000000:4074a00000000000,40a4500000000000:4075c00000000000,40a5180000000000:4076e00000000000,40a5e00000000000:4078000000000000,40a6a80000000000:4079200000000000,40a7700000000000:407a400000000000,40a8380000000000:407a780000000000,40a9000000000000:407ab00000000000,40a9c80000000000:407ae80000000000,40aa900000000000:407b200000000000,40ab580000000000:407b580000000000,40ac200000000000:407b900000000000,40ace80000000000:407b7c71c71c71c7,40adb00000000000:407b68e38e38e38e,40ae780000000000:407b555555555555,40af400000000000:407b41c71c71c71c,40b0040000000000:407b2e38e38e38e4,40b0680000000000:407b29357e1c7d6f,40b0cc0000000000:407b241d1ca825fc,40b1300000000000:407b1eefbf313290,40b1940000000000:407b19ad65b7a329,40b1f80000000000:407b07c2e6bdc805,40b25c0000000000:407af5b6113404ea,40b2c00000000000:407ae386e51a59d7,40b3240000000000:407ad1356270c6ca,40b3880000000000:407abec189374bc7,40b3ec0000000000:407ab19d4c3b2a19,40b4500000000000:407aa45c71c71c72,40b4b40000000000:407a96fef9db22d1,40b5180000000000:407a7ba89e60f04c,40b57c0000000000:407a605242e6bdc8,40b5e00000000000:407a44fbe76c8b44,40b6440000000000:4079d7a27983c132,40b6a80000000000:40796a490b9af720,40b70c0000000000:4078fcef9db22d0e,40b7700000000000:40788f962fc962fc,40b7d40000000000:4078223cc1e098eb,40b8380000000000:4077b4e353f7ced9,40b89c0000000000:40772c338a94d243,40b9000000000000:4076a383c131d5ac,40b9640000000000:40761ad3f7ced917,40b9c80000000000:407592242e6bdc81,40ba2c0000000000:407509746508dfea,40ba900000000000:407480c49ba5e354,40baf40000000000:4073f814d242e6be,40bb580000000000:40736f6508dfea27,40bbbc0000000000:4072e6b53f7ced91,40bc200000000000:40725e057619f0fc,40bc840000000000:4071d555acb6f465,40bce80000000000:40714ca5e353f7cf 4035304c26244889 40409de67b52dd1f 4034efd06e1c1e9e
        built apex_ultra second 40bc898000000000 3fc231ed28f3fb4c bf916872b020c49c 3fee8b4395810625 3fedf62b6ae7d567 40bc578000000000 40bbae55c28f5c29 408f400000000000:4062c00000000000,4091300000000000:4063a00000000000,4092c00000000000:4064800000000000,4094500000000000:4065600000000000,4095e00000000000:4066400000000000,4097700000000000:4067200000000000,4099000000000000:4068000000000000,409a900000000000:4068e00000000000,409c200000000000:4069c00000000000,409db00000000000:406aa00000000000,409f400000000000:406b800000000000,40a0680000000000:406e400000000000,40a1300000000000:4070800000000000,40a1f80000000000:4071e00000000000,40a2c00000000000:4073400000000000,40a3880000000000:4074a00000000000,40a4500000000000:4075c00000000000,40a5180000000000:4076e00000000000,40a5e00000000000:4078000000000000,40a6a80000000000:4079200000000000,40a7700000000000:407a400000000000,40a8380000000000:407a780000000000,40a9000000000000:407ab00000000000,40a9c80000000000:407ae80000000000,40aa900000000000:407b200000000000,40ab580000000000:407b580000000000,40ac200000000000:407b900000000000,40ace80000000000:407b7c71c71c71c7,40adb00000000000:407b68e38e38e38e,40ae780000000000:407b555555555555,40af400000000000:407b41c71c71c71c,40b0040000000000:407b2e38e38e38e4,40b0680000000000:407b26d71ae50054,40b0cc0000000000:407b1f63c13c6f76,40b1300000000000:407b17ded6948648,40b1940000000000:407b10485aed44ca,40b1f80000000000:407afc1294d9cfa4,40b25c0000000000:407ae7c0100d3e57,40b2c00000000000:407ad350cc8790e6,40b3240000000000:407abec4ca48c753,40b3880000000000:407aaa1c0950e19a,40b3ec0000000000:407a9ac3d33a21db,40b4500000000000:407a8b53a8de7555,40b4b40000000000:407a7bcb8a3ddc04,40b5180000000000:407a609125f5a4a4,40b57c0000000000:407a4556c1ad6d45,40b5e00000000000:407a2a1c5d6535e5,40b6440000000000:4079bd32cc445866,40b6a80000000000:407950493b237ae8,40b70c0000000000:4078e35faa029d69,40b7700000000000:4078767618e1bfeb,40b7d40000000000:4078098c87c0e26d,40b8380000000000:40779ca2f6a004ee,40b89c0000000000:4077147f0136f010,40b9000000000000:40768c5b0bcddb31,40b9640000000000:407604371664c653,40b9c80000000000:40757c1320fbb176,40ba2c0000000000:4074f3ef2b929c97,40ba900000000000:40746bcb362987b9,40baf40000000000:4073e3a740c072db,40bb580000000000:40735b834b575dfc,40bbbc0000000000:4072d35f55ee491f,40bc200000000000:40724b3b60853441,40bc840000000000:4071c3176b1c1f62,40bc898000000000:4071bb9a8f88435b 403536d29b8da089 40409fe7565a7deb 4034f819b3d31838
        built apex_ultra short 40ba900000000000 3fc837b4a2339c0f bf50624dd2f1a9f8 3fefa9fbe76c8b44 3fef53f7ced91687 40ba5e0000000000 40b9c40000000000 408f400000000000:4062a80000000000,4091300000000000:406386e147ae147b,4092c00000000000:406465c28f5c28f6,4094500000000000:406544a3d70a3d71,4095e00000000000:406623851eb851eb,4097700000000000:4067026666666666,4099000000000000:4067e147ae147ae1,409a900000000000:4068c028f5c28f5c,409c200000000000:40699f0a3d70a3d7,409db00000000000:406a7deb851eb852,409f400000000000:406b5ccccccccccd,40a0680000000000:406e1947ae147ae1,40a1300000000000:40706ae147ae147b,40a1f80000000000:4071c91eb851eb85,40a2c00000000000:4073275c28f5c28f,40a3880000000000:407485999999999a,40a4500000000000:4075a428f5c28f5c,40a5180000000000:4076c2b851eb851f,40a5e00000000000:4077e147ae147ae1,40a6a80000000000:4078ffd70a3d70a4,40a7700000000000:407a1e6666666666,40a8380000000000:407a561eb851eb85,40a9000000000000:407a8dd70a3d70a4,40a9c80000000000:407ac58f5c28f5c3,40aa900000000000:407afd47ae147ae1,40ab580000000000:407b350000000000,40ac200000000000:407b6cb851eb851f,40ace80000000000:407b594320fedcba,40adb00000000000:407b45cdf0123456,40ae780000000000:407b3258bf258bf2,40af400000000000:407b1ee38e38e38e,40b0040000000000:407b0b6e5d4c3b2b,40b0680000000000:407af7f92c5f92c6,40b0cc0000000000:407ae483fb72ea62,40b1300000000000:407ad10eca8641fe,40b1940000000000:407abd999999999a,40b1f80000000000:407a9dc28f5c28f6,40b25c0000000000:407a7deb851eb852,40b2c00000000000:407a5e147ae147ae,40b3240000000000:407a3e3d70a3d70a,40b3880000000000:407a1e6666666666,40b3ec0000000000:407a03ddddddddde,40b4500000000000:4079e95555555556,40b4b40000000000:4079cecccccccccd,40b5180000000000:4079b44444444444,40b57c0000000000:407999bbbbbbbbbc,40b5e00000000000:40797f3333333333,40b6440000000000:4079151111111111,40b6a80000000000:4078aaeeeeeeeeef,40b70c0000000000:407840cccccccccd,40b7700000000000:4077d6aaaaaaaaaa,40b7d40000000000:40776c8888888889,40b8380000000000:4077026666666666,40b89c0000000000:40767dbbbbbbbbbc,40b9000000000000:4075f91111111111,40b9640000000000:4075746666666666,40b9c80000000000:4074efbbbbbbbbbc,40ba2c0000000000:40746b1111111111,40ba900000000000:4073e66666666666 4035604a4e5898c0 4040c10070ec2fed 40351a0f269b23c9
        built zephyr_37 whole 40bfa40000000000 3fc3404ea4a8c155 3f747ae147ae147b 3fef851eb851eb85 3fef0a3d70a3d70a 40bf720000000000 40beb10000000000 408f400000000000:406a400000000000,4091300000000000:406ae00000000000,4092c00000000000:406b800000000000,4094500000000000:406c200000000000,4095e00000000000:406cc00000000000,4097700000000000:406d600000000000,4099000000000000:406e000000000000,409a900000000000:406ea00000000000,409c200000000000:406f400000000000,409db00000000000:406fe00000000000,409f400000000000:4070400000000000,40a0680000000000:4070800000000000,40a1300000000000:4070c00000000000,40a1f80000000000:4071000000000000,40a2c00000000000:4071400000000000,40a3880000000000:4071800000000000,40a4500000000000:4071c00000000000,40a5180000000000:4072000000000000,40a5e00000000000:4072400000000000,40a6a80000000000:4072800000000000,40a7700000000000:4072c00000000000,40a8380000000000:4073080000000000,40a9000000000000:4073500000000000,40a9c80000000000:4073980000000000,40aa900000000000:4073e00000000000,40ab580000000000:4074280000000000,40ac200000000000:4074700000000000,40ace80000000000:4074b80000000000,40adb00000000000:4075000000000000,40ae780000000000:4075480000000000,40af400000000000:4075900000000000,40b0040000000000:4075a80000000000,40b0680000000000:4075c00000000000,40b0cc0000000000:4075d80000000000,40b1300000000000:4075f00000000000,40b1940000000000:40760bf0aec33e20,40b1f80000000000:40762e823dcdd8c5,40b25c0000000000:4076512ab1386366,40b2c00000000000:407673ea0902de01,40b3240000000000:407696c0452d4897,40b3880000000000:4076b9ad65b7a328,40b3ec0000000000:4076dcb16aa1edb4,40b4500000000000:4076ffcc53ec283b,40b4b40000000000:4076fa5e5d0e17e1,40b5180000000000:4076f4e123456789,40b57c0000000000:4076ef54a6921736,40b5e00000000000:4076e9b8e6f426e5,40b6440000000000:4076e40de46b9698,40b6a80000000000:4076de539ef8664f,40b70c0000000000:4076cf41205bc01a,40b7700000000000:4076beda1cac0831,40b7d40000000000:4076a2f7c99ae925,40b8380000000000:407687157689ca19,40b89c0000000000:40766b332378ab0c,40b9000000000000:40764f50d0678c00,40b9640000000000:4076336e7d566cf4,40b9c80000000000:4076178c2a454de8,40ba2c0000000000:4075fba9d7342edc,40ba900000000000:4075dfc784230fcf,40baf40000000000:4075c3e53111f0c3,40bb580000000000:4075a802de00d1b7,40bbbc0000000000:40754c2862f5989e,40bc200000000000:4074f04de7ea5f85,40bc840000000000:407494736cdf266b,40bce80000000000:40743898f1d3ed53,40bd4c0000000000:4073dcbe76c8b439,40bdb00000000000:407380e3fbbd7b20,40be140000000000:4073250980b24207,40be780000000000:4072c92f05a708ee,40bedc0000000000:40726d548a9bcfd4,40bf400000000000:4072117a0f9096bc,40bfa40000000000:4071b59f94855da2 4034e1268b82d21f 404067559761fb8c 4034a5732d556738
        built zephyr_37 second 40bf458000000000 3fc08a7a82522a45 3f747ae147ae147b 3fee8b4395810625 3fedf62b6ae7d567 40bf138000000000 40be5555c28f5c29 408f400000000000:406a400000000000,4091300000000000:406ae00000000000,4092c00000000000:406b800000000000,4094500000000000:406c200000000000,4095e00000000000:406cc00000000000,4097700000000000:406d600000000000,4099000000000000:406e000000000000,409a900000000000:406ea00000000000,409c200000000000:406f400000000000,409db00000000000:406fe00000000000,409f400000000000:4070400000000000,40a0680000000000:4070800000000000,40a1300000000000:4070c00000000000,40a1f80000000000:4071000000000000,40a2c00000000000:4071400000000000,40a3880000000000:4071800000000000,40a4500000000000:4071c00000000000,40a5180000000000:4072000000000000,40a5e00000000000:4072400000000000,40a6a80000000000:4072800000000000,40a7700000000000:4072c00000000000,40a8380000000000:4073080000000000,40a9000000000000:4073500000000000,40a9c80000000000:4073980000000000,40aa900000000000:4073e00000000000,40ab580000000000:4074280000000000,40ac200000000000:4074700000000000,40ace80000000000:4074b80000000000,40adb00000000000:4075000000000000,40ae780000000000:4075480000000000,40af400000000000:4075900000000000,40b0040000000000:4075a80000000000,40b0680000000000:4075c00000000000,40b0cc0000000000:4075d80000000000,40b1300000000000:4075f00000000000,40b1940000000000:40760b4c627d9aa7,40b1f80000000000:40762c25408c0ea0,40b25c0000000000:40764d11486b4007,40b2c00000000000:40766e107a1b2edb,40b3240000000000:40768f22d59bdb1c,40b3880000000000:4076b0485aed44cb,40b3ec0000000000:4076d1810a0f6be7,40b4500000000000:4076f2cce3025071,40b4b40000000000:4076eba627451db1,40b5180000000000:4076e472a4fcc1fe,40b57c0000000000:4076dd325c293d59,40b5e00000000000:4076d5e54cca8fbe,40b6440000000000:4076ce8b76e0b930,40b6a80000000000:4076c724da6bb9af,40b70c0000000000:4076b7ebac4166fe,40b7700000000000:4076a79570161291,40b7d40000000000:40768bcfa366030c,40b8380000000000:40767009d6b5f387,40b89c0000000000:407654440a05e401,40b9000000000000:4076387e3d55d47b,40b9640000000000:40761cb870a5c4f6,40b9c80000000000:407600f2a3f5b571,40ba2c0000000000:4075e52cd745a5ec,40ba900000000000:4075c9670a959666,40baf40000000000:4075ada13de586e1,40bb580000000000:407591db7135775b,40bbbc0000000000:4075365eed0f9e95,40bc200000000000:4074dae268e9c5cf,40bc840000000000:40747f65e4c3ed08,40bce80000000000:407423e9609e1442,40bd4c0000000000:4073c86cdc783b7b,40bdb00000000000:40736cf0585262b4,40be140000000000:40731173d42c89ef,40be780000000000:4072b5f75006b128,40bedc0000000000:40725a7acbe0d862,40bf400000000000:4071fefe47baff9b,40bf458000000000:4071f9f626dcc1c3 4034f7f165b5f232 404075c979221953 4034ba1ab280f2c6
        built zephyr_37 short 40bd4c0000000000 3fc604189374bc6b 3f95810624dd2f1b 3fefa9fbe76c8b44 3fef53f7ced91687 40bd1a0000000000 40bc6b0000000000 408f400000000000:406a1e6666666666,4091300000000000:406abd999999999a,4092c00000000000:406b5ccccccccccd,4094500000000000:406bfc0000000000,4095e00000000000:406c9b3333333333,4097700000000000:406d3a6666666666,4099000000000000:406dd9999999999a,409a900000000000:406e78cccccccccd,409c200000000000:406f180000000000,409db00000000000:406fb73333333333,409f400000000000:40702b3333333333,40a0680000000000:40706ae147ae147b,40a1300000000000:4070aa8f5c28f5c3,40a1f80000000000:4070ea3d70a3d70a,40a2c00000000000:407129eb851eb852,40a3880000000000:407169999999999a,40a4500000000000:4071a947ae147ae1,40a5180000000000:4071e8f5c28f5c29,40a5e00000000000:407228a3d70a3d71,40a6a80000000000:40726851eb851eb8,40a7700000000000:4072a80000000000,40a8380000000000:4072efa3d70a3d71,40a9000000000000:40733747ae147ae1,40a9c80000000000:40737eeb851eb852,40aa900000000000:4073c68f5c28f5c3,40ab580000000000:40740e3333333333,40ac200000000000:407455d70a3d70a4,40ace80000000000:40749d7ae147ae14,40adb00000000000:4074e51eb851eb85,40ae780000000000:40752cc28f5c28f6,40af400000000000:4075746666666666,40b0040000000000:40758c47ae147ae1,40b0680000000000:4075a428f5c28f5c,40b0cc0000000000:4075bc0a3d70a3d7,40b1300000000000:4075d3eb851eb852,40b1940000000000:4075ebcccccccccd,40b1f80000000000:407603ae147ae148,40b25c0000000000:40761b8f5c28f5c3,40b2c00000000000:40763370a3d70a3d,40b3240000000000:40764b51eb851eb8,40b3880000000000:4076633333333333,40b3ec0000000000:40767b147ae147ae,40b4500000000000:407692f5c28f5c29,40b4b40000000000:4076830a3d70a3d7,40b5180000000000:4076731eb851eb85,40b57c0000000000:4076633333333333,40b5e00000000000:40765347ae147ae1,40b6440000000000:4076435c28f5c28f,40b6a80000000000:40763370a3d70a3d,40b70c0000000000:407623851eb851eb,40b7700000000000:407613999999999a,40b7d40000000000:4075f889374bc6a8,40b8380000000000:4075dd78d4fdf3b7,40b89c0000000000:4075c26872b020c4,40b9000000000000:4075a75810624dd3,40b9640000000000:40758c47ae147ae1,40b9c80000000000:407571374bc6a7f0,40ba2c0000000000:40755626e978d4fe,40ba900000000000:40753b16872b020c,40baf40000000000:4075200624dd2f1a,40bb580000000000:407504f5c28f5c29,40bbbc0000000000:4074abced916872b,40bc200000000000:407452a7ef9db22d,40bc840000000000:4073f9810624dd2f,40bce80000000000:4073a05a1cac0832,40bd4c0000000000:4073473333333333 4035375a7b60962b 4040b27c4271ae72 4034ed7f50cafe68
        built horizon_gtx whole 40c0cc0000000000 3fc3404ea4a8c155 bf847ae147ae147b 3fef851eb851eb85 3fef0a3d70a3d70a 40bfa40000000000 40c04b0000000000 408f400000000000:4060400000000000,4091300000000000:4060e00000000000,4092c00000000000:4061800000000000,4094500000000000:4062200000000000,4095e00000000000:4062c00000000000,4097700000000000:4063600000000000,4099000000000000:4064000000000000,409a900000000000:4064a00000000000,409c200000000000:4065400000000000,409db00000000000:4065e00000000000,409f400000000000:4066800000000000,40a0680000000000:4068000000000000,40a1300000000000:4069800000000000,40a1f80000000000:406b000000000000,40a2c00000000000:406c800000000000,40a3880000000000:406e000000000000,40a4500000000000:406f400000000000,40a5180000000000:4070400000000000,40a5e00000000000:4070e00000000000,40a6a80000000000:4071800000000000,40a7700000000000:4072200000000000,40a8380000000000:4072a00000000000,40a9000000000000:4073200000000000,40a9c80000000000:4073a00000000000,40aa900000000000:4074200000000000,40ab580000000000:4074a00000000000,40ac200000000000:4074c8e38e38e38e,40ace80000000000:4074f1c71c71c71c,40adb00000000000:40751aaaaaaaaaab,40ae780000000000:4075438e38e38e39,40af400000000000:40756c71c71c71c7,40b0040000000000:4075955555555555,40b0680000000000:4075be38e38e38e4,40b0cc0000000000:4075e71c71c71c72,40b1300000000000:4076100000000000,40b1940000000000:4076080000000000,40b1f80000000000:4076000000000000,40b25c0000000000:4075f80000000000,40b2c00000000000:4075f3ec63f14121,40b3240000000000:4075f5b65bd76772,40b3880000000000:4075f7792c5f92c6,40b3ec0000000000:4075d904303de527,40b4500000000000:4075ba6b6f46508e,40b4b40000000000:40759baee978d4fe,40b5180000000000:40757cce9ed57276,40b57c0000000000:40755dca8f5c28f5,40b5e00000000000:40753ea2bb0cf87e,40b6440000000000:40751f5721e7e10e,40b6a80000000000:4074ffe7c3ece2a5,40b70c0000000000:4074e054a11bfd45,40b7700000000000:4074c09db97530ed,40b7d40000000000:4074820f4fdf3b65,40b8380000000000:407443424dd2f1aa,40b89c0000000000:4073fb7f9db22d0e,40b9000000000000:4073b3bced916873,40b9640000000000:40736bfa3d70a3d7,40b9c80000000000:407324378d4fdf3b,40ba2c0000000000:4072dc74dd2f1aa0,40ba900000000000:407294b22d0e5604,40baf40000000000:407242af1a9fbe77,40bb580000000000:4071f0ac083126ea,40bbbc0000000000:40719ea8f5c28f5c,40bc200000000000:40714ca5e353f7cf,40bc840000000000:4070faa2d0e56042,40bce80000000000:4070a89fbe76c8b4,40bd4c0000000000:4070569cac083127,40bdb00000000000:407004999999999a,40be140000000000:406f652d0e560419,40be780000000000:406ec126e978d4fe,40bedc0000000000:406e1d20c49ba5e3,40bf400000000000:406d791a9fbe76c9,40bfa40000000000:406cd5147ae147ae,40c0040000000000:406c310e56041894,40c0360000000000:406b8d083126e979,40c0680000000000:406ae9020c49ba5e,40c09a0000000000:406a44fbe76c8b44,40c0cc0000000000:4069a0f5c28f5c29 4034f325fd57db63 4040f17c300a8080 40349e84927f9896
        built horizon_gtx second 40c09cc000000000 3fc08a7a82522a45 bf847ae147ae147b 3fee8b4395810625 3fedf62b6ae7d567 40bf458000000000 40c01d2ae147ae14 408f400000000000:4060400000000000,4091300000000000:4060e00000000000,4092c00000000000:4061800000000000,4094500000000000:4062200000000000,4095e00000000000:4062c00000000000,4097700000000000:4063600000000000,4099000000000000:4064000000000000,409a900000000000:4064a00000000000,409c200000000000:4065400000000000,409db00000000000:4065e00000000000,409f400000000000:4066800000000000,40a0680000000000:4068000000000000,40a1300000000000:4069800000000000,40a1f80000000000:406b000000000000,40a2c00000000000:406c800000000000,40a3880000000000:406e000000000000,40a4500000000000:406f400000000000,40a5180000000000:4070400000000000,40a5e00000000000:4070e00000000000,40a6a80000000000:4071800000000000,40a7700000000000:4072200000000000,40a8380000000000:4072a00000000000,40a9000000000000:4073200000000000,40a9c80000000000:4073a00000000000,40aa900000000000:4074200000000000,40ab580000000000:4074a00000000000,40ac200000000000:4074c8e38e38e38e,40ace80000000000:4074f1c71c71c71c,40adb00000000000:40751aaaaaaaaaab,40ae780000000000:4075438e38e38e39,40af400000000000:40756c71c71c71c7,40b0040000000000:4075955555555555,40b0680000000000:4075be38e38e38e4,40b0cc0000000000:4075e71c71c71c72,40b1300000000000:4076100000000000,40b1940000000000:4076080000000000,40b1f80000000000:4076000000000000,40b25c0000000000:4075f80000000000,40b2c00000000000:4075f348caa67723,40b3240000000000:4075f37a9420f78a,40b3880000000000:4075f3a6608a3cbe,40b3ec0000000000:4075d3a37706b438,40b4500000000000:4075b3829c2d03b7,40b4b40000000000:40759343cffd2b39,40b5180000000000:407572e712772ac1,40b57c0000000000:4075526c639b024f,40b5e00000000000:407531d3c368b1e2,40b6440000000000:4075111d31e03979,40b6a80000000000:4074f048af019916,40b70c0000000000:4074cf563accd0b7,40b7700000000000:4074ae45d541e05d,40b7d40000000000:40746e81080fd8bb,40b8380000000000:40742e87d4870b22,40b89c0000000000:4073e70e8d4979c7,40b9000000000000:40739f95460be86c,40b9640000000000:4073581bfece5711,40b9c80000000000:407310a2b790c5b6,40ba2c0000000000:4072c9297053345b,40ba900000000000:407281b02915a300,40baf40000000000:40723000fc3cfce1,40bb580000000000:4071de51cf6456c2,40bbbc0000000000:40718ca2a28bb0a3,40bc200000000000:40713af375b30a84,40bc840000000000:4070e94448da6465,40bce80000000000:407097951c01be46,40bd4c0000000000:407045e5ef291827,40bdb00000000000:406fe86d84a0e411,40be140000000000:406f450f2aef97d3,40be780000000000:406ea1b0d13e4b96,40bedc0000000000:406dfe52778cff58,40bf400000000000:406d5af41ddbb31a,40bfa40000000000:406cb795c42a66dc,40c0040000000000:406c14376a791a9e,40c0360000000000:406b70d910c7ce61,40c0680000000000:406acd7ab7168223,40c09a0000000000:406a2a1c5d6535e5,40c09cc000000000:406a212022b3c776 4034eade6c7c1621 4040ec5bcfbc4433 40349b03bf7186b2
        built horizon_gtx short 40bf400000000000 3fc604189374bc6b 3f789374bc6a7efb 3fefa9fbe76c8b44 3fef53f7ced91687 40bd4c0000000000 40be500000000000 408f400000000000:40602b3333333333,4091300000000000:4060ca6666666666,4092c00000000000:406169999999999a,4094500000000000:406208cccccccccd,4095e00000000000:4062a80000000000,4097700000000000:4063473333333333,4099000000000000:4063e66666666666,409a900000000000:406485999999999a,409c200000000000:406524cccccccccd,409db00000000000:4065c40000000000,409f400000000000:4066633333333333,40a0680000000000:4067e147ae147ae1,40a1300000000000:40695f5c28f5c28f,40a1f80000000000:406add70a3d70a3d,40a2c00000000000:406c5b851eb851eb,40a3880000000000:406dd9999999999a,40a4500000000000:406f180000000000,40a5180000000000:40702b3333333333,40a5e00000000000:4070ca6666666666,40a6a80000000000:407169999999999a,40a7700000000000:407208cccccccccd,40a8380000000000:40728828f5c28f5c,40a9000000000000:407307851eb851eb,40a9c80000000000:407386e147ae147b,40aa900000000000:4074063d70a3d70a,40ab580000000000:407485999999999a,40ac200000000000:4074ae48d159e26b,40ace80000000000:4074d6f8091a2b3c,40adb00000000000:4074ffa740da740e,40ae780000000000:40752856789abcdf,40af400000000000:40755105b05b05b0,40b0040000000000:407579b4e81b4e81,40b0680000000000:4075a2641fdb9753,40b0cc0000000000:4075cb13579be025,40b1300000000000:4075f3c28f5c28f6,40b1940000000000:4075ebcccccccccd,40b1f80000000000:4075e3d70a3d70a4,40b25c0000000000:4075dbe147ae147b,40b2c00000000000:4075d3eb851eb852,40b3240000000000:4075cbf5c28f5c29,40b3880000000000:4075c40000000000,40b3ec0000000000:40759c3333333333,40b4500000000000:4075746666666666,40b4b40000000000:40754c999999999a,40b5180000000000:407524cccccccccd,40b57c0000000000:4074fd0000000000,40b5e00000000000:4074d53333333333,40b6440000000000:4074ad6666666666,40b6a80000000000:407485999999999a,40b70c0000000000:40745dcccccccccd,40b7700000000000:4074360000000000,40b7d40000000000:4073f0599999999a,40b8380000000000:4073aab333333333,40b89c0000000000:4073650ccccccccd,40b9000000000000:40731f6666666666,40b9640000000000:4072d9c000000000,40b9c80000000000:407294199999999a,40ba2c0000000000:40724e7333333333,40ba900000000000:407208cccccccccd,40baf40000000000:4071b93333333333,40bb580000000000:407169999999999a,40bbbc0000000000:40711a0000000000,40bc200000000000:4070ca6666666666,40bc840000000000:40707acccccccccd,40bce80000000000:40702b3333333333,40bd4c0000000000:406fb73333333333,40bdb00000000000:406f180000000000,40be140000000000:406e78cccccccccd,40be780000000000:406dd9999999999a,40bedc0000000000:406d3a6666666666,40bf400000000000:406c9b3333333333 403520e64f697ec0 404114191aaeb603 4034d8b4ebd61196
        built vanguard_v8 whole 40bdb00000000000 3fcaf3a14cec41de 3f8eb851eb851eb8 3fef851eb851eb85 3fef0a3d70a3d70a 40bd7e0000000000 40bccc0000000000 408f400000000000:4072c00000000000,4091300000000000:4073600000000000,4092c00000000000:4074000000000000,4094500000000000:4074a00000000000,4095e00000000000:4075400000000000,4097700000000000:4075e00000000000,4099000000000000:4076800000000000,409a900000000000:4077200000000000,409c200000000000:4077c00000000000,409db00000000000:4078600000000000,409f400000000000:4079000000000000,40a0680000000000:4079700000000000,40a1300000000000:4079e00000000000,40a1f80000000000:407a500000000000,40a2c00000000000:407ac00000000000,40a3880000000000:407b300000000000,40a4500000000000:407ba00000000000,40a5180000000000:407c100000000000,40a5e00000000000:407c800000000000,40a6a80000000000:407cf00000000000,40a7700000000000:407d600000000000,40a8380000000000:407d9c0000000000,40a9000000000000:407dd80000000000,40a9c80000000000:407e140000000000,40aa900000000000:407e500000000000,40ab580000000000:407e8c0000000000,40ac200000000000:407ec80000000000,40ace80000000000:407f040000000000,40adb00000000000:407f400000000000,40ae780000000000:407f349249249249,40af400000000000:407f292492492492,40b0040000000000:407f1db6db6db6db,40b0680000000000:407f17d7b900aec4,40b0cc0000000000:407f1c42a36c0ade,40b1300000000000:407f20a1dfdab310,40b1940000000000:407f24f56e4ca75b,40b1f80000000000:407f24a0dc536701,40b25c0000000000:407f243bf05ec463,40b2c00000000000:407f23c6aa6ebf7f,40b3240000000000:407f23410a835857,40b3880000000000:407f22ab109c8ee8,40b3ec0000000000:407f11b84b432afb,40b4500000000000:407f00a4d1f30283,40b4b40000000000:407eef70a4ac1582,40b5180000000000:407ede1bc36e63f5,40b57c0000000000:407ec126e978d4fe,40b5e00000000000:407e6f23d70a3d71,40b6440000000000:407e1d20c49ba5e3,40b6a80000000000:407dcb1db22d0e56,40b70c0000000000:407d791a9fbe76c9,40b7700000000000:407d27178d4fdf3b,40b7d40000000000:407cd5147ae147ae,40b8380000000000:407c83116872b021,40b89c0000000000:407c310e56041894,40b9000000000000:407bdf0b43958106,40b9640000000000:407b8d083126e979,40b9c80000000000:407b3b051eb851ec,40ba2c0000000000:407ad48147ae147b,40ba900000000000:407a6dfd70a3d70a,40baf40000000000:407a07799999999a,40bb580000000000:4079a0f5c28f5c29,40bbbc0000000000:40793a71eb851eb8,40bc200000000000:4078d3ee147ae148,40bc840000000000:40786d6a3d70a3d7,40bce80000000000:407806e666666666,40bd4c0000000000:4077a0628f5c28f6,40bdb00000000000:407739deb851eb85 4034c63a10b2d35f 404044cd912672d1 403493253afbb2d1
        built vanguard_v8 second 40bd518000000000 3fc728451cd96e61 3f8eb851eb851eb8 3fee8b4395810625 3fedf62b6ae7d567 40bd1f8000000000 40bc7055c28f5c29 408f400000000000:4072c00000000000,4091300000000000:4073600000000000,4092c00000000000:4074000000000000,4094500000000000:4074a00000000000,4095e00000000000:4075400000000000,4097700000000000:4075e00000000000,4099000000000000:4076800000000000,409a900000000000:4077200000000000,409c200000000000:4077c00000000000,409db00000000000:4078600000000000,409f400000000000:4079000000000000,40a0680000000000:4079700000000000,40a1300000000000:4079e00000000000,40a1f80000000000:407a500000000000,40a2c00000000000:407ac00000000000,40a3880000000000:407b300000000000,40a4500000000000:407ba00000000000,40a5180000000000:407c100000000000,40a5e00000000000:407c800000000000,40a6a80000000000:407cf00000000000,40a7700000000000:407d600000000000,40a8380000000000:407d9c0000000000,40a9000000000000:407dd80000000000,40a9c80000000000:407e140000000000,40aa900000000000:407e500000000000,40ab580000000000:407e8c0000000000,40ac200000000000:407ec80000000000,40ace80000000000:407f040000000000,40adb00000000000:407f400000000000,40ae780000000000:407f349249249249,40af400000000000:407f292492492492,40b0040000000000:407f1db6db6db6db,40b0680000000000:407f16f001f4d701,40b0cc0000000000:407f18c62a200146,40b1300000000000:407f1a928b539be2,40b1940000000000:407f1c55258fa6d2,40b1f80000000000:407f19732e1abe55,40b25c0000000000:407f1683867e731f,40b2c00000000000:407f13862ebac52a,40b3240000000000:407f107b26cfb47a,40b3880000000000:407f0d626ebd4110,40b3ec0000000000:407ef9fc089816ec,40b4500000000000:407ee67a42242751,40b4b40000000000:407ed2dd1b617240,40b5180000000000:407ebf24944ff7b5,40b57c0000000000:407ea1b0d13e4b96,40b5e00000000000:407e5001a465a577,40b6440000000000:407dfe52778cff58,40b6a80000000000:407daca34ab45939,40b70c0000000000:407d5af41ddbb31a,40b7700000000000:407d0944f1030cfb,40b7d40000000000:407cb795c42a66dc,40b8380000000000:407c65e69751c0bd,40b89c0000000000:407c14376a791a9e,40b9000000000000:407bc2883da0747f,40b9640000000000:407b70d910c7ce61,40b9c80000000000:407b1f29e3ef2842,40ba2c0000000000:407ab90eebe0589b,40ba900000000000:407a52f3f3d188f4,40baf40000000000:4079ecd8fbc2b94e,40bb580000000000:407986be03b3e9a7,40bbbc0000000000:407920a30ba51a01,40bc200000000000:4078ba8813964a5a,40bc840000000000:4078546d1b877ab3,40bce80000000000:4077ee522378ab0d,40bd4c0000000000:407788372b69db66,40bd518000000000:4077829986baf661 4034cf22996db42b 40404b5e9d82a0d6 40349a5f0e39dbf4
        built vanguard_v8 short 40bb580000000000 3fced288ce703afc 3f9fbe76c8b43958 3fefa9fbe76c8b44 3fef53f7ced91687 40bb260000000000 40ba860000000000 408f400000000000:4072a80000000000,4091300000000000:4073473333333333,4092c00000000000:4073e66666666666,4094500000000000:407485999999999a,4095e00000000000:407524cccccccccd,4097700000000000:4075c40000000000,4099000000000000:4076633333333333,409a900000000000:4077026666666666,409c200000000000:4077a1999999999a,409db00000000000:407840cccccccccd,409f400000000000:4078e00000000000,40a0680000000000:40794f70a3d70a3d,40a1300000000000:4079bee147ae147b,40a1f80000000000:407a2e51eb851eb8,40a2c00000000000:407a9dc28f5c28f6,40a3880000000000:407b0d3333333333,40a4500000000000:407b7ca3d70a3d71,40a5180000000000:407bec147ae147ae,40a5e00000000000:407c5b851eb851eb,40a6a80000000000:407ccaf5c28f5c29,40a7700000000000:407d3a6666666666,40a8380000000000:407d76199999999a,40a9000000000000:407db1cccccccccd,40a9c80000000000:407ded8000000000,40aa900000000000:407e293333333333,40ab580000000000:407e64e666666666,40ac200000000000:407ea0999999999a,40ace80000000000:407edc4ccccccccd,40adb00000000000:407f180000000000,40ae780000000000:407f0ca0ea0ea0ea,40af400000000000:407f0141d41d41d4,40b0040000000000:407ef5e2be2be2be,40b0680000000000:407eea83a83a83a9,40b0cc0000000000:407edf2492492493,40b1300000000000:407ed3c57c57c57c,40b1940000000000:407ec86666666666,40b1f80000000000:407eb87ae147ae14,40b25c0000000000:407ea88f5c28f5c3,40b2c00000000000:407e98a3d70a3d71,40b3240000000000:407e88b851eb851f,40b3880000000000:407e78cccccccccd,40b3ec0000000000:407e58f5c28f5c29,40b4500000000000:407e391eb851eb85,40b4b40000000000:407e1947ae147ae1,40b5180000000000:407df970a3d70a3d,40b57c0000000000:407dd9999999999a,40b5e00000000000:407d8a0000000000,40b6440000000000:407d3a6666666666,40b6a80000000000:407ceacccccccccd,40b70c0000000000:407c9b3333333333,40b7700000000000:407c4b999999999a,40b7d40000000000:407bfc0000000000,40b8380000000000:407bac6666666666,40b89c0000000000:407b5ccccccccccd,40b9000000000000:407b0d3333333333,40b9640000000000:407abd999999999a,40b9c80000000000:407a6e0000000000,40ba2c0000000000:407a0a8000000000,40ba900000000000:4079a70000000000,40baf40000000000:4079438000000000,40bb580000000000:4078e00000000000 4035122cd361db08 4040848e5bbb1933 4034d58426344964
        """
}
