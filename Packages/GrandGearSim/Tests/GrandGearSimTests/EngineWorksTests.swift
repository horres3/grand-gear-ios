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
            shiftLightRpm: car.shiftLightRpm, aspirated: car.aspirated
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
            "pistons_tall": [1, 800, 120],
            "crank_balance": [1, 400, 60],
            "crank_stroke": [1, 1200, 180],
        ])
        XCTAssertEqual(try works.nodeOf("pistons_short"), "pistons")
    }

    func testEveryWorkKeepsTheFactoryMapFreeOfKnock() throws {
        for car in cars {
            try works.check(car)
            for work in works.works where work.fits(aspirated: car.aspirated) {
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
        XCTAssertEqual(built.engine.launchGripFactor, 0.9925, accuracy: Self.exact)
        XCTAssertEqual(built.engine.launchRpmFactor, 0.985, accuracy: Self.exact)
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
        XCTAssertEqual(e.baseTorque(rpm: 7000.0), kaze.engine.baseTorque(rpm: 7000.0) * 1.03, accuracy: 1e-9)
        XCTAssertEqual(e.launchGripFactor, 1.0)
        XCTAssertEqual(e.launchRpmFactor, 1.0)
        XCTAssertEqual(built.shiftLightRpm, kaze.shiftLightRpm + 400.0, accuracy: Self.exact)
        XCTAssertEqual(built.autoShiftRpm, 7600.0 * 0.97, accuracy: 1e-9)
    }

    func testQualityScalesTheGainButNotThePrice() throws {
        let half = try fitted(kaze, ["pistons_light": 0.5]).engine
        XCTAssertEqual(half.redlineRpm, 7400.0, accuracy: Self.exact)
        XCTAssertEqual(half.flywheelInertiaKgM2, kaze.engine.flywheelInertiaKgM2 * 0.97, accuracy: Self.exact)
        XCTAssertEqual(half.baseTorque(rpm: 7000.0), kaze.engine.baseTorque(rpm: 7000.0) * 1.015, accuracy: 1e-9)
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
        XCTAssertEqual(balanced.baseTorque(rpm: 7400.0), (225.0 - 10.0) * 1.02, accuracy: 1e-9)
        XCTAssertEqual(balanced.baseTorque(rpm: 7200.0), 225.0 * 1.02, accuracy: 1e-9)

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
        XCTAssertEqual(try bestHand(light, Sim.halfMileM) - bestHand(kaze, Sim.halfMileM), -0.15, accuracy: 0.005)
        XCTAssertEqual(try bestHand(light, Sim.mileM) - bestHand(kaze, Sim.mileM), -0.27, accuracy: 0.005)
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
        XCTAssertTrue(refused("\"highTorque\": 0.02 ", "\"boost\": 0.02 ").contains("unknown effects"))
        XCTAssertTrue(refused("\"fixed\": { \"torque\"", "\"fixd\": { \"torque\"").contains("unknown fields"))
        XCTAssertTrue(refused("\"inertia\": -0.35", "\"inertia\": -1.35").contains("cannot remove all"))
        XCTAssertTrue(refused("\"fee\": 200", "\"fee\": -200").contains("negative price"))
        XCTAssertTrue(refused("\"minutes\": 30", "\"minutes\": 0").contains("no duration"))
        XCTAssertTrue(refused("\"minutes\": 30", "\"minutes\": 30.5").contains("whole number"))
        XCTAssertTrue(refused("\"flywheel_superlight\"", "\"flywheel_light\"").contains("work ids must be unique"))
        XCTAssertTrue(refused("\"id\": \"crank\"", "\"id\": \"pistons\"").contains("node ids must be unique"))
        XCTAssertTrue(refused("\"blue\": 0.55", "\"blue\": 0.75").contains("quality shares"))
        XCTAssertTrue(refused("\"launchGrip\": -0.05", "\"launchGrip\": 0.05").contains("can only drop"))
        XCTAssertTrue(refused("\"refineKits\": 0", "\"refineKits\": -1").contains("negative number of kits"))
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

    func testOnlyTheTwoAspiratedCarsAreMarkedSo() {
        XCTAssertEqual(Set(cars.filter(\.aspirated).map(\.id)), ["zephyr_37", "vanguard_v8"])
    }

    func testTallPistonsAreOfferedAndBuiltOnlyForAspiratedEngines() throws {
        for car in cars {
            let offered = try works.variants("pistons", aspirated: car.aspirated).map(\.id)
            if car.aspirated {
                XCTAssertEqual(offered, ["pistons_light", "pistons_short", "pistons_tall"], car.id)
                let built = try fitted(car, ["pistons_tall": 1.0])
                XCTAssertEqual(built.engine.knockMargin, car.engine.knockMargin - 0.015, accuracy: Self.exact, car.id)
                XCTAssertEqual(built.engine.redlineRpm, car.engine.redlineRpm, car.id)
                for point in car.engine.torqueCurve {
                    XCTAssertEqual(built.engine.baseTorque(rpm: point.rpm), point.nm * 1.06, accuracy: 1e-9, car.id)
                }
                XCTAssertEqual(try fitted(car, ["pistons_tall": 0.4]).engine.knockMargin, car.engine.knockMargin - 0.015, accuracy: Self.exact, car.id)
            } else {
                XCTAssertEqual(offered, ["pistons_light", "pistons_short"], car.id)
                XCTAssertTrue(refusal { try self.fitted(car, ["pistons_tall": 1.0]) }.contains("do not fit the engine"), car.id)
            }
        }
    }

    func testTheStrokerCrankPullsHarderEverywhereAndPaysWithRevsAndWeight() throws {
        for car in cars {
            XCTAssertEqual(try works.variants("crank", aspirated: car.aspirated).map(\.id), ["crank_balance", "crank_stroke"], car.id)
            for quality in [0.4, 1.0] {
                let built = try fitted(car, ["crank_stroke": quality])
                XCTAssertEqual(built.engine.redlineRpm, car.engine.redlineRpm - 300.0, car.id)
                XCTAssertEqual(built.engine.flywheelInertiaKgM2, car.engine.flywheelInertiaKgM2 * 1.08, accuracy: Self.exact, car.id)
                XCTAssertEqual(built.engine.knockMargin, car.engine.knockMargin, car.id)
                for point in car.engine.torqueCurve where point.rpm < built.engine.redlineRpm {
                    XCTAssertEqual(built.engine.baseTorque(rpm: point.rpm), point.nm * (1 + 0.03 * quality), accuracy: 1e-9, car.id)
                }
            }
        }
    }

    func testTheNewWorksAtFullQualityAreFasterOverTheMileWhereThePrdSaysSo() throws {
        func gain(_ id: String, _ work: String) throws -> Double {
            let car = try XCTUnwrap(cars.first { $0.id == id })
            return try bestHand(try fitted(car, [work: 1.0]), Sim.mileM) - bestHand(car, Sim.mileM)
        }
        for id in ["kaze_sx2", "horizon_gtx"] { XCTAssertLessThan(try gain(id, "crank_stroke"), -0.1, id) }
        for id in ["zephyr_37", "vanguard_v8"] { XCTAssertLessThan(try gain(id, "pistons_tall"), -0.2, id) }
    }

    func testTheAspiratedOnlyMarkMustBeAFlag() {
        let text = replaced("\"aspiratedOnly\": true", "\"aspiratedOnly\": 1")
        XCTAssertNotEqual(text, worksText)
        XCTAssertTrue(refusal { try EngineWorksLoader.fromJson(text) }.contains("must be true or false"))
    }

    func testTheNewWorksBuildTogetherWithTheOldOnesWithoutKnockOnTheFactoryMap() throws {
        for car in cars {
            for piston in try works.variants("pistons", aspirated: car.aspirated).map(\.id) {
                for quality in [0.4, 1.0] {
                    let built = try fitted(car, ["crank_stroke": quality, piston: quality, "flywheel_light": quality])
                    let light = piston == "pistons_light" ? 400.0 * quality : 0.0
                    XCTAssertEqual(built.engine.redlineRpm, car.engine.redlineRpm - 300.0 + light, accuracy: 1e-9, "\(car.id) \(piston)")
                    XCTAssertTrue((Sim.knockMarginMin...Sim.knockMarginMax).contains(built.engine.knockMargin), "\(car.id) \(piston)")
                    var rpm = built.engine.idleRpm
                    while rpm <= built.engine.redlineRpm {
                        XCTAssertEqual(EngineModel.knockRisk(built, rpm: rpm, load: 1.0), 0.0, accuracy: Self.rounding, "\(car.id) \(piston) \(rpm)")
                        rpm += 100.0
                    }
                    let lit = try ShiftSearch.lit(built)
                    XCTAssertTrue(lit.shiftLightRpm < lit.engine.redlineRpm && lit.autoShiftRpm < lit.engine.redlineRpm, "\(car.id) \(piston)")
                }
            }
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
        oppw club_dyno 4040e9db75c817fe
        oppw club_king 4040d728530aae0f
        built kaze_sx2 whole 40be780000000000 3fc15379fa97e133 bf947ae147ae147b 3fefc28f5c28f5c3 3fef851eb851eb85 40bc200000000000 40bd8e0000000000 408f400000000000:405e000000000000,4091300000000000:405f400000000000,4092c00000000000:4060400000000000,4094500000000000:4060e00000000000,4095e00000000000:4061800000000000,4097700000000000:4062200000000000,4099000000000000:4062c00000000000,409a900000000000:4063600000000000,409c200000000000:4064000000000000,409db00000000000:4064a00000000000,409f400000000000:4065400000000000,40a0680000000000:4066c00000000000,40a1300000000000:4068400000000000,40a1f80000000000:4069c00000000000,40a2c00000000000:406b400000000000,40a3880000000000:406cc00000000000,40a4500000000000:406e800000000000,40a5180000000000:4070200000000000,40a5e00000000000:4071000000000000,40a6a80000000000:4071e00000000000,40a7700000000000:4072c00000000000,40a8380000000000:4073400000000000,40a9000000000000:4073c00000000000,40a9c80000000000:4074400000000000,40aa900000000000:4074c00000000000,40ab580000000000:4075400000000000,40ac200000000000:4075666666666666,40ace80000000000:40758ccccccccccd,40adb00000000000:4075b33333333333,40ae780000000000:4075d9999999999a,40af400000000000:4076000000000000,40b0040000000000:4075e9999999999a,40b0680000000000:4075d33333333333,40b0cc0000000000:4075bccccccccccd,40b1300000000000:4075ae30adbe4385,40b1940000000000:4075aded210f819b,40b1f80000000000:407593a412f568ae,40b25c0000000000:407578f8532b1605,40b2c00000000000:40755de9e1b089a0,40b3240000000000:40754278be85c37f,40b3880000000000:407526a4e9aac3a2,40b3ec0000000000:4074f9f57ca7a9b6,40b4500000000000:4074ccc2780eed7a,40b4b40000000000:40749f0bdbe08eee,40b5180000000000:407470d1a81c8e13,40b57c0000000000:40744213dcc2eae7,40b5e00000000000:40740207549e3fa7,40b6440000000000:4073b2e147ae147b,40b6a80000000000:40735ed4fdf3b646,40b70c0000000000:40730ac8b4395810,40b7700000000000:4072b6bc6a7ef9db,40b7d40000000000:407262b020c49ba6,40b8380000000000:40720ea3d70a3d71,40b89c0000000000:4071ba978d4fdf3b,40b9000000000000:4071668b43958106,40b9640000000000:4071127ef9db22d1,40b9c80000000000:4070be72b020c49c,40ba2c0000000000:40706a6666666666,40ba900000000000:4070165a1cac0831,40baf40000000000:406f849ba5e353f8,40bb580000000000:406edc83126e978d,40bbbc0000000000:406e346a7ef9db23,40bc200000000000:406d8c51eb851eb8,40bc840000000000:406ce4395810624e,40bce80000000000:406c3c20c49ba5e3,40bd4c0000000000:406b94083126e979,40bdb00000000000:406aebef9db22d0e,40be140000000000:406a43d70a3d70a4,40be780000000000:40699bbe76c8b439 403601cc6e4638d3 40415ab503250353 4035baa0ed86c840
        built kaze_sx2 second 40be198000000000 3fbdc60fb760b27c bf947ae147ae147b 3fee8b4395810625 3fedf62b6ae7d567 40bbc18000000000 40bd3255c28f5c29 408f400000000000:405e000000000000,4091300000000000:405f400000000000,4092c00000000000:4060400000000000,4094500000000000:4060e00000000000,4095e00000000000:4061800000000000,4097700000000000:4062200000000000,4099000000000000:4062c00000000000,409a900000000000:4063600000000000,409c200000000000:4064000000000000,409db00000000000:4064a00000000000,409f400000000000:4065400000000000,40a0680000000000:4066c00000000000,40a1300000000000:4068400000000000,40a1f80000000000:4069c00000000000,40a2c00000000000:406b400000000000,40a3880000000000:406cc00000000000,40a4500000000000:406e800000000000,40a5180000000000:4070200000000000,40a5e00000000000:4071000000000000,40a6a80000000000:4071e00000000000,40a7700000000000:4072c00000000000,40a8380000000000:4073400000000000,40a9000000000000:4073c00000000000,40a9c80000000000:4074400000000000,40aa900000000000:4074c00000000000,40ab580000000000:4075400000000000,40ac200000000000:4075666666666666,40ace80000000000:40758ccccccccccd,40adb00000000000:4075b33333333333,40ae780000000000:4075d9999999999a,40af400000000000:4076000000000000,40b0040000000000:4075e9999999999a,40b0680000000000:4075d33333333333,40b0cc0000000000:4075bccccccccccd,40b1300000000000:4075acea1a131a3a,40b1940000000000:4075a906910ecf4b,40b1f80000000000:40758b2f32363f5d,40b25c0000000000:40756d054b1b8950,40b2c00000000000:40754e88dbbead24,40b3240000000000:40752fb9e41faad8,40b3880000000000:40751098643e826e,40b3ec0000000000:4074e0bf41fd5ec9,40b4500000000000:4074b07814b95da5,40b4b40000000000:40747fc2dc727f02,40b5180000000000:40744e9f9928c2e0,40b57c0000000000:40741d0e4adc293e,40b5e00000000000:4073da65108d1295,40b6440000000000:40738b1b52c9d16f,40b6a80000000000:407337b8bc134125,40b70c0000000000:4072e456255cb0da,40b7700000000000:407290f38ea62090,40b7d40000000000:40723d90f7ef9046,40b8380000000000:4071ea2e6138fffb,40b89c0000000000:407196cbca826fb1,40b9000000000000:4071436933cbdf66,40b9640000000000:4070f0069d154f1c,40b9c80000000000:40709ca4065ebed2,40ba2c0000000000:407049416fa82e87,40ba900000000000:406febbdb1e33c7a,40baf40000000000:406f44f884761be5,40bb580000000000:406e9e335708fb50,40bbbc0000000000:406df76e299bdabc,40bc200000000000:406d50a8fc2eba27,40bc840000000000:406ca9e3cec19992,40bce80000000000:406c031ea15478fd,40bd4c0000000000:406b5c5973e75868,40bdb00000000000:406ab594467a37d4,40be140000000000:406a0ecf190d173f,40be198000000000:406a05a2f91cd94b 40360df10512cc16 404160f611ad9ef7 4035c9a8faca1c74
        built kaze_sx2 short 40bc200000000000 3fc3d07c84b5dcc6 bf70624dd2f1a9fa 3fefd4fdf3b645a2 3fefa9fbe76c8b44 40b9c80000000000 40bb480000000000 408f400000000000:405dd9999999999a,4091300000000000:405f180000000000,4092c00000000000:40602b3333333333,4094500000000000:4060ca6666666666,4095e00000000000:406169999999999a,4097700000000000:406208cccccccccd,4099000000000000:4062a80000000000,409a900000000000:4063473333333333,409c200000000000:4063e66666666666,409db00000000000:406485999999999a,409f400000000000:406524cccccccccd,40a0680000000000:4066a2e147ae147b,40a1300000000000:406820f5c28f5c29,40a1f80000000000:40699f0a3d70a3d7,40a2c00000000000:406b1d1eb851eb85,40a3880000000000:406c9b3333333333,40a4500000000000:406e58f5c28f5c29,40a5180000000000:40700b5c28f5c28f,40a5e00000000000:4070ea3d70a3d70a,40a6a80000000000:4071c91eb851eb85,40a7700000000000:4072a80000000000,40a8380000000000:4073275c28f5c28f,40a9000000000000:4073a6b851eb851f,40a9c80000000000:407426147ae147ae,40aa900000000000:4074a570a3d70a3d,40ab580000000000:407524cccccccccd,40ac200000000000:40754b020c49ba5e,40ace80000000000:407571374bc6a7f0,40adb00000000000:4075976c8b439581,40ae780000000000:4075bda1cac08313,40af400000000000:4075e3d70a3d70a4,40b0040000000000:4075cd8d4fdf3b65,40b0680000000000:4075b74395810625,40b0cc0000000000:4075a0f9db22d0e6,40b1300000000000:40758ab020c49ba5,40b1940000000000:4075746666666666,40b1f80000000000:407544a3d70a3d71,40b25c0000000000:407514e147ae147b,40b2c00000000000:4074e51eb851eb85,40b3240000000000:4074b55c28f5c28f,40b3880000000000:407485999999999a,40b3ec0000000000:407445eb851eb852,40b4500000000000:4074063d70a3d70a,40b4b40000000000:4073c68f5c28f5c3,40b5180000000000:407386e147ae147b,40b57c0000000000:4073473333333333,40b5e00000000000:4072f7999999999a,40b6440000000000:4072a80000000000,40b6a80000000000:4072586666666666,40b70c0000000000:407208cccccccccd,40b7700000000000:4071b93333333333,40b7d40000000000:407169999999999a,40b8380000000000:40711a0000000000,40b89c0000000000:4070ca6666666666,40b9000000000000:40707acccccccccd,40b9640000000000:40702b3333333333,40b9c80000000000:406fb73333333333,40ba2c0000000000:406f180000000000,40ba900000000000:406e78cccccccccd,40baf40000000000:406dd9999999999a,40bb580000000000:406d3a6666666666,40bbbc0000000000:406c9b3333333333,40bc200000000000:406bfc0000000000 4036444d6e80a47d 40418df5acea38bb 4036006d7323baae
        built apex_ultra whole 40bce80000000000 3fc52d234eb9a177 bf916872b020c49c 3fefc28f5c28f5c3 3fef851eb851eb85 40bcb60000000000 40bc0a0000000000 408f400000000000:4062c00000000000,4091300000000000:4063a00000000000,4092c00000000000:4064800000000000,4094500000000000:4065600000000000,4095e00000000000:4066400000000000,4097700000000000:4067200000000000,4099000000000000:4068000000000000,409a900000000000:4068e00000000000,409c200000000000:4069c00000000000,409db00000000000:406aa00000000000,409f400000000000:406b800000000000,40a0680000000000:406e400000000000,40a1300000000000:4070800000000000,40a1f80000000000:4071e00000000000,40a2c00000000000:4073400000000000,40a3880000000000:4074a00000000000,40a4500000000000:4075c00000000000,40a5180000000000:4076e00000000000,40a5e00000000000:4078000000000000,40a6a80000000000:4079200000000000,40a7700000000000:407a400000000000,40a8380000000000:407a780000000000,40a9000000000000:407ab00000000000,40a9c80000000000:407ae80000000000,40aa900000000000:407b200000000000,40ab580000000000:407b580000000000,40ac200000000000:407b900000000000,40ace80000000000:407b7c71c71c71c7,40adb00000000000:407b68e38e38e38e,40ae780000000000:407b555555555555,40af400000000000:407b41c71c71c71c,40b0040000000000:407b2e38e38e38e4,40b0680000000000:407b37ecb9de0c79,40b0cc0000000000:407b417658144482,40b1300000000000:407b4ad5be30e102,40b1940000000000:407b540aec33e1f6,40b1f80000000000:407b5060f04c756b,40b25c0000000000:407b4c71de69ad44,40b2c00000000000:407b483db68b897d,40b3240000000000:407b43c478b20a1b,40b3880000000000:407b3f0624dd2f1a,40b3ec0000000000:407b3f91a2b3c4d6,40b4500000000000:407b3fe38e38e38e,40b4b40000000000:407b3ffbe76c8b43,40b5180000000000:407b23f7ced91687,40b57c0000000000:407b07f3b645a1cb,40b5e00000000000:407aebef9db22d0e,40b6440000000000:407a7bdf3b645a1c,40b6a80000000000:407a0bced916872b,40b70c0000000000:40799bbe76c8b439,40b7700000000000:40792bae147ae147,40b7d40000000000:4078bb9db22d0e56,40b8380000000000:40784b8d4fdf3b64,40b89c0000000000:4077bf78d4fdf3b6,40b9000000000000:407733645a1cac08,40b9640000000000:4076a74fdf3b645a,40b9c80000000000:40761b3b645a1cac,40ba2c0000000000:40758f26e978d4fd,40ba900000000000:407503126e978d50,40baf40000000000:407476fdf3b645a2,40bb580000000000:4073eae978d4fdf3,40bbbc0000000000:40735ed4fdf3b646,40bc200000000000:4072d2c083126e98,40bc840000000000:407246ac083126e9,40bce80000000000:4071ba978d4fdf3b 403513dc8db7869b 404082afc22ddd58 4034d26b2c62f5bc
        built apex_ultra second 40bc898000000000 3fc231ed28f3fb4c bf916872b020c49c 3fee8b4395810625 3fedf62b6ae7d567 40bc578000000000 40bbae55c28f5c29 408f400000000000:4062c00000000000,4091300000000000:4063a00000000000,4092c00000000000:4064800000000000,4094500000000000:4065600000000000,4095e00000000000:4066400000000000,4097700000000000:4067200000000000,4099000000000000:4068000000000000,409a900000000000:4068e00000000000,409c200000000000:4069c00000000000,409db00000000000:406aa00000000000,409f400000000000:406b800000000000,40a0680000000000:406e400000000000,40a1300000000000:4070800000000000,40a1f80000000000:4071e00000000000,40a2c00000000000:4073400000000000,40a3880000000000:4074a00000000000,40a4500000000000:4075c00000000000,40a5180000000000:4076e00000000000,40a5e00000000000:4078000000000000,40a6a80000000000:4079200000000000,40a7700000000000:407a400000000000,40a8380000000000:407a780000000000,40a9000000000000:407ab00000000000,40a9c80000000000:407ae80000000000,40aa900000000000:407b200000000000,40ab580000000000:407b580000000000,40ac200000000000:407b900000000000,40ace80000000000:407b7c71c71c71c7,40adb00000000000:407b68e38e38e38e,40ae780000000000:407b555555555555,40af400000000000:407b41c71c71c71c,40b0040000000000:407b2e38e38e38e4,40b0680000000000:407b33222d68f39c,40b0cc0000000000:407b37e82910a0de,40b1300000000000:407b3c8ad68540ab,40b1940000000000:407b410a35c6d2ff,40b1f80000000000:407b38bc54c4c507,40b25c0000000000:407b3034adfacf95,40b2c00000000000:407b27734168f2a4,40b3240000000000:407b1e780f0f2e37,40b3880000000000:407b154316ed824e,40b3ec0000000000:407b1159d32a8525,40b4500000000000:407b0d406a964717,40b4b40000000000:407b08f6dd30c81e,40b5180000000000:407aed2b559e9805,40b57c0000000000:407ad15fce0c67ed,40b5e00000000000:407ab594467a37d4,40b6440000000000:407a466628317770,40b6a80000000000:4079d73809e8b70e,40b70c0000000000:40796809eb9ff6aa,40b7700000000000:4078f8dbcd573647,40b7d40000000000:407889adaf0e75e4,40b8380000000000:40781a7f90c5b581,40b89c0000000000:40778f85eaeac505,40b9000000000000:4077048c450fd488,40b9640000000000:407679929f34e40d,40b9c80000000000:4075ee98f959f391,40ba2c0000000000:4075639f537f0314,40ba900000000000:4074d8a5ada41299,40baf40000000000:40744dac07c9221d,40bb580000000000:4073c2b261ee31a0,40bbbc0000000000:407337b8bc134125,40bc200000000000:4072acbf163850a9,40bc840000000000:407221c5705d602d,40bc898000000000:40721a20ab152c8c 403522fc3fac8013 40408b34f1ff5f58 4034e39ca103fde7
        built apex_ultra short 40ba900000000000 3fc837b4a2339c0f bf50624dd2f1a9f8 3fefd4fdf3b645a2 3fefa9fbe76c8b44 40ba5e0000000000 40b9c40000000000 408f400000000000:4062a80000000000,4091300000000000:406386e147ae147b,4092c00000000000:406465c28f5c28f6,4094500000000000:406544a3d70a3d71,4095e00000000000:406623851eb851eb,4097700000000000:4067026666666666,4099000000000000:4067e147ae147ae1,409a900000000000:4068c028f5c28f5c,409c200000000000:40699f0a3d70a3d7,409db00000000000:406a7deb851eb852,409f400000000000:406b5ccccccccccd,40a0680000000000:406e1947ae147ae1,40a1300000000000:40706ae147ae147b,40a1f80000000000:4071c91eb851eb85,40a2c00000000000:4073275c28f5c28f,40a3880000000000:407485999999999a,40a4500000000000:4075a428f5c28f5c,40a5180000000000:4076c2b851eb851f,40a5e00000000000:4077e147ae147ae1,40a6a80000000000:4078ffd70a3d70a4,40a7700000000000:407a1e6666666666,40a8380000000000:407a561eb851eb85,40a9000000000000:407a8dd70a3d70a4,40a9c80000000000:407ac58f5c28f5c3,40aa900000000000:407afd47ae147ae1,40ab580000000000:407b350000000000,40ac200000000000:407b6cb851eb851f,40ace80000000000:407b594320fedcba,40adb00000000000:407b45cdf0123456,40ae780000000000:407b3258bf258bf2,40af400000000000:407b1ee38e38e38e,40b0040000000000:407b0b6e5d4c3b2b,40b0680000000000:407af7f92c5f92c6,40b0cc0000000000:407ae483fb72ea62,40b1300000000000:407ad10eca8641fe,40b1940000000000:407abd999999999a,40b1f80000000000:407a9dc28f5c28f6,40b25c0000000000:407a7deb851eb852,40b2c00000000000:407a5e147ae147ae,40b3240000000000:407a3e3d70a3d70a,40b3880000000000:407a1e6666666666,40b3ec0000000000:407a03ddddddddde,40b4500000000000:4079e95555555556,40b4b40000000000:4079cecccccccccd,40b5180000000000:4079b44444444444,40b57c0000000000:407999bbbbbbbbbc,40b5e00000000000:40797f3333333333,40b6440000000000:4079151111111111,40b6a80000000000:4078aaeeeeeeeeef,40b70c0000000000:407840cccccccccd,40b7700000000000:4077d6aaaaaaaaaa,40b7d40000000000:40776c8888888889,40b8380000000000:4077026666666666,40b89c0000000000:40767dbbbbbbbbbc,40b9000000000000:4075f91111111111,40b9640000000000:4075746666666666,40b9c80000000000:4074efbbbbbbbbbc,40ba2c0000000000:40746b1111111111,40ba900000000000:4073e66666666666 40355c72c9997003 4040bf0c7909a453 40351636d7e00065
        built zephyr_37 whole 40bfa40000000000 3fc3404ea4a8c155 3f747ae147ae147b 3fefc28f5c28f5c3 3fef851eb851eb85 40bf720000000000 40beb10000000000 408f400000000000:406a400000000000,4091300000000000:406ae00000000000,4092c00000000000:406b800000000000,4094500000000000:406c200000000000,4095e00000000000:406cc00000000000,4097700000000000:406d600000000000,4099000000000000:406e000000000000,409a900000000000:406ea00000000000,409c200000000000:406f400000000000,409db00000000000:406fe00000000000,409f400000000000:4070400000000000,40a0680000000000:4070800000000000,40a1300000000000:4070c00000000000,40a1f80000000000:4071000000000000,40a2c00000000000:4071400000000000,40a3880000000000:4071800000000000,40a4500000000000:4071c00000000000,40a5180000000000:4072000000000000,40a5e00000000000:4072400000000000,40a6a80000000000:4072800000000000,40a7700000000000:4072c00000000000,40a8380000000000:4073080000000000,40a9000000000000:4073500000000000,40a9c80000000000:4073980000000000,40aa900000000000:4073e00000000000,40ab580000000000:4074280000000000,40ac200000000000:4074700000000000,40ace80000000000:4074b80000000000,40adb00000000000:4075000000000000,40ae780000000000:4075480000000000,40af400000000000:4075900000000000,40b0040000000000:4075a80000000000,40b0680000000000:4075c00000000000,40b0cc0000000000:4075d80000000000,40b1300000000000:4075f00000000000,40b1940000000000:40760fed65b7a329,40b1f80000000000:40763d30c9b48ae6,40b25c0000000000:40766aa23c59050d,40b2c00000000000:40769841bda5119d,40b3240000000000:4076c60f4d98b095,40b3880000000000:4076f40aec33e1f7,40b3ec0000000000:407722349976a5c0,40b4500000000000:4077508c5560fbf2,40b4b40000000000:407755d0af016169,40b5180000000000:40775af654320fed,40b57c0000000000:40775ffd44f30783,40b5e00000000000:407764e581444826,40b6440000000000:407769af0925d1d9,40b6a80000000000:40776e59dc97a49d,40b70c0000000000:40776037b4a2339c,40b7700000000000:40774f6872b020c4,40b7d40000000000:407732d4e8fb00bd,40b8380000000000:407716415f45e0b5,40b89c0000000000:4076f9add590c0ac,40b9000000000000:4076dd1a4bdba0a5,40b9640000000000:4076c086c226809d,40b9c80000000000:4076a3f338716096,40ba2c0000000000:4076875faebc408e,40ba900000000000:40766acc25072085,40baf40000000000:40764e389b52007d,40bb580000000000:407631a5119ce076,40bbbc0000000000:4075d382d38476f2,40bc200000000000:40757560956c0d6f,40bc840000000000:4075173e5753a3ec,40bce80000000000:4074b91c193b3a69,40bd4c0000000000:40745af9db22d0e5,40bdb00000000000:4073fcd79d0a6762,40be140000000000:40739eb55ef1fddf,40be780000000000:4073409320d9945b,40bedc0000000000:4072e270e2c12ad7,40bf400000000000:4072844ea4a8c155,40bfa40000000000:4072262c669057d1 4034b44721fc4bf7 4040440fd7e921da 403478289d995bf9
        built zephyr_37 second 40bf458000000000 3fc08a7a82522a45 3f747ae147ae147b 3fee8b4395810625 3fedf62b6ae7d567 40bf138000000000 40be5555c28f5c29 408f400000000000:406a400000000000,4091300000000000:406ae00000000000,4092c00000000000:406b800000000000,4094500000000000:406c200000000000,4095e00000000000:406cc00000000000,4097700000000000:406d600000000000,4099000000000000:406e000000000000,409a900000000000:406ea00000000000,409c200000000000:406f400000000000,409db00000000000:406fe00000000000,409f400000000000:4070400000000000,40a0680000000000:4070800000000000,40a1300000000000:4070c00000000000,40a1f80000000000:4071000000000000,40a2c00000000000:4071400000000000,40a3880000000000:4071800000000000,40a4500000000000:4071c00000000000,40a5180000000000:4072000000000000,40a5e00000000000:4072400000000000,40a6a80000000000:4072800000000000,40a7700000000000:4072c00000000000,40a8380000000000:4073080000000000,40a9000000000000:4073500000000000,40a9c80000000000:4073980000000000,40aa900000000000:4073e00000000000,40ab580000000000:4074280000000000,40ac200000000000:4074700000000000,40ace80000000000:4074b80000000000,40adb00000000000:4075000000000000,40ae780000000000:4075480000000000,40af400000000000:4075900000000000,40b0040000000000:4075a80000000000,40b0680000000000:4075c00000000000,40b0cc0000000000:4075d80000000000,40b1300000000000:4075f00000000000,40b1940000000000:40760ea111d02fe6,40b1f80000000000:40763869114c4f12,40b25c0000000000:4076625794a30891,40b2c00000000000:40768c6c9bd45c63,40b3240000000000:4076b6a826e04a87,40b3880000000000:4076e10a35c6d2ff,40b3ec0000000000:40770b92c887f5c9,40b4500000000000:40773641df23b2e7,40b4b40000000000:4077380aac09b54a,40b5180000000000:407739b9cbb350ca,40b57c0000000000:40773b4f3e208569,40b5e00000000000:40773ccb03515326,40b6440000000000:40773e2d1b45ba02,40b6a80000000000:40773f7585fdb9fb,40b70c0000000000:407731051df9bb17,40b7700000000000:40772057cca204a1,40b7d40000000000:407703fdf58ce80d,40b8380000000000:4076e7a41e77cb7a,40b89c0000000000:4076cb4a4762aee5,40b9000000000000:4076aef0704d9251,40b9640000000000:40769296993875bd,40b9c80000000000:4076763cc2235929,40ba2c0000000000:407659e2eb0e3c95,40ba900000000000:40763d8913f92000,40baf40000000000:4076212f3ce4036c,40bb580000000000:407604d565cee6d8,40bbbc0000000000:4075a77137e3b5e0,40bc200000000000:40754a0d09f884ea,40bc840000000000:4074eca8dc0d53f2,40bce80000000000:40748f44ae2222fc,40bd4c0000000000:407431e08036f204,40bdb00000000000:4073d47c524bc10c,40be140000000000:4073771824609016,40be780000000000:407319b3f6755f1e,40bedc0000000000:4072bc4fc88a2e28,40bf400000000000:40725eeb9a9efd30,40bf458000000000:407259c8a7749d0e 4034db27645f69d9 40405cb850603cb7 40349cd274288c3d
        built zephyr_37 short 40bd4c0000000000 3fc604189374bc6b 3f95810624dd2f1b 3fefd4fdf3b645a2 3fefa9fbe76c8b44 40bd1a0000000000 40bc6b0000000000 408f400000000000:406a1e6666666666,4091300000000000:406abd999999999a,4092c00000000000:406b5ccccccccccd,4094500000000000:406bfc0000000000,4095e00000000000:406c9b3333333333,4097700000000000:406d3a6666666666,4099000000000000:406dd9999999999a,409a900000000000:406e78cccccccccd,409c200000000000:406f180000000000,409db00000000000:406fb73333333333,409f400000000000:40702b3333333333,40a0680000000000:40706ae147ae147b,40a1300000000000:4070aa8f5c28f5c3,40a1f80000000000:4070ea3d70a3d70a,40a2c00000000000:407129eb851eb852,40a3880000000000:407169999999999a,40a4500000000000:4071a947ae147ae1,40a5180000000000:4071e8f5c28f5c29,40a5e00000000000:407228a3d70a3d71,40a6a80000000000:40726851eb851eb8,40a7700000000000:4072a80000000000,40a8380000000000:4072efa3d70a3d71,40a9000000000000:40733747ae147ae1,40a9c80000000000:40737eeb851eb852,40aa900000000000:4073c68f5c28f5c3,40ab580000000000:40740e3333333333,40ac200000000000:407455d70a3d70a4,40ace80000000000:40749d7ae147ae14,40adb00000000000:4074e51eb851eb85,40ae780000000000:40752cc28f5c28f6,40af400000000000:4075746666666666,40b0040000000000:40758c47ae147ae1,40b0680000000000:4075a428f5c28f5c,40b0cc0000000000:4075bc0a3d70a3d7,40b1300000000000:4075d3eb851eb852,40b1940000000000:4075ebcccccccccd,40b1f80000000000:407603ae147ae148,40b25c0000000000:40761b8f5c28f5c3,40b2c00000000000:40763370a3d70a3d,40b3240000000000:40764b51eb851eb8,40b3880000000000:4076633333333333,40b3ec0000000000:40767b147ae147ae,40b4500000000000:407692f5c28f5c29,40b4b40000000000:4076830a3d70a3d7,40b5180000000000:4076731eb851eb85,40b57c0000000000:4076633333333333,40b5e00000000000:40765347ae147ae1,40b6440000000000:4076435c28f5c28f,40b6a80000000000:40763370a3d70a3d,40b70c0000000000:407623851eb851eb,40b7700000000000:407613999999999a,40b7d40000000000:4075f889374bc6a8,40b8380000000000:4075dd78d4fdf3b7,40b89c0000000000:4075c26872b020c4,40b9000000000000:4075a75810624dd3,40b9640000000000:40758c47ae147ae1,40b9c80000000000:407571374bc6a7f0,40ba2c0000000000:40755626e978d4fe,40ba900000000000:40753b16872b020c,40baf40000000000:4075200624dd2f1a,40bb580000000000:407504f5c28f5c29,40bbbc0000000000:4074abced916872b,40bc200000000000:407452a7ef9db22d,40bc840000000000:4073f9810624dd2f,40bce80000000000:4073a05a1cac0832,40bd4c0000000000:4073473333333333 403532a9787a5a28 4040b01cd9e7c543 4034e8c091709f34
        built horizon_gtx whole 40c0cc0000000000 3fc3404ea4a8c155 bf847ae147ae147b 3fefc28f5c28f5c3 3fef851eb851eb85 40bfa40000000000 40c04b0000000000 408f400000000000:4060400000000000,4091300000000000:4060e00000000000,4092c00000000000:4061800000000000,4094500000000000:4062200000000000,4095e00000000000:4062c00000000000,4097700000000000:4063600000000000,4099000000000000:4064000000000000,409a900000000000:4064a00000000000,409c200000000000:4065400000000000,409db00000000000:4065e00000000000,409f400000000000:4066800000000000,40a0680000000000:4068000000000000,40a1300000000000:4069800000000000,40a1f80000000000:406b000000000000,40a2c00000000000:406c800000000000,40a3880000000000:406e000000000000,40a4500000000000:406f400000000000,40a5180000000000:4070400000000000,40a5e00000000000:4070e00000000000,40a6a80000000000:4071800000000000,40a7700000000000:4072200000000000,40a8380000000000:4072a00000000000,40a9000000000000:4073200000000000,40a9c80000000000:4073a00000000000,40aa900000000000:4074200000000000,40ab580000000000:4074a00000000000,40ac200000000000:4074c8e38e38e38e,40ace80000000000:4074f1c71c71c71c,40adb00000000000:40751aaaaaaaaaab,40ae780000000000:4075438e38e38e39,40af400000000000:40756c71c71c71c7,40b0040000000000:4075955555555555,40b0680000000000:4075be38e38e38e4,40b0cc0000000000:4075e71c71c71c72,40b1300000000000:4076100000000000,40b1940000000000:4076080000000000,40b1f80000000000:4076000000000000,40b25c0000000000:4075f80000000000,40b2c00000000000:4075f7e4c2f837b5,40b3240000000000:4076039697301af1,40b3880000000000:40760f3a06d3a06d,40b3ec0000000000:4075fa6d32beb109,40b4500000000000:4075e55867c3ece3,40b4b40000000000:4075cffba5e353f8,40b5180000000000:4075ba56ed1ce649,40b57c0000000000:4075a46a3d70a3d7,40b5e00000000000:40758e3596de8ca1,40b6440000000000:407577b8f966a0a7,40b6a80000000000:407560f46508dfea,40b70c0000000000:407549e7d9c54a69,40b7700000000000:40753293579be024,40b7d40000000000:4074fb8d3f7ced92,40b8380000000000:4074c409374bc6a8,40b89c0000000000:40747a7e76c8b439,40b9000000000000:407430f3b645a1cb,40b9640000000000:4073e768f5c28f5c,40b9c80000000000:40739dde353f7ced,40ba2c0000000000:4073545374bc6a7f,40ba900000000000:40730ac8b4395810,40baf40000000000:4072b6bc6a7ef9db,40bb580000000000:407262b020c49ba6,40bbbc0000000000:40720ea3d70a3d71,40bc200000000000:4071ba978d4fdf3b,40bc840000000000:4071668b43958106,40bce80000000000:4071127ef9db22d1,40bd4c0000000000:4070be72b020c49c,40bdb00000000000:40706a6666666666,40be140000000000:4070165a1cac0831,40be780000000000:406f849ba5e353f8,40bedc0000000000:406edc83126e978d,40bf400000000000:406e346a7ef9db23,40bfa40000000000:406d8c51eb851eb8,40c0040000000000:406ce4395810624e,40c0360000000000:406c3c20c49ba5e3,40c0680000000000:406b94083126e979,40c09a0000000000:406aebef9db22d0e,40c0cc0000000000:406a43d70a3d70a4 4034cc374c4e2d05 4040d064a254ead8 403478df2fc2425f
        built horizon_gtx second 40c09cc000000000 3fc08a7a82522a45 bf847ae147ae147b 3fee8b4395810625 3fedf62b6ae7d567 40bf458000000000 40c01d2ae147ae14 408f400000000000:4060400000000000,4091300000000000:4060e00000000000,4092c00000000000:4061800000000000,4094500000000000:4062200000000000,4095e00000000000:4062c00000000000,4097700000000000:4063600000000000,4099000000000000:4064000000000000,409a900000000000:4064a00000000000,409c200000000000:4065400000000000,409db00000000000:4065e00000000000,409f400000000000:4066800000000000,40a0680000000000:4068000000000000,40a1300000000000:4069800000000000,40a1f80000000000:406b000000000000,40a2c00000000000:406c800000000000,40a3880000000000:406e000000000000,40a4500000000000:406f400000000000,40a5180000000000:4070400000000000,40a5e00000000000:4070e00000000000,40a6a80000000000:4071800000000000,40a7700000000000:4072200000000000,40a8380000000000:4072a00000000000,40a9000000000000:4073200000000000,40a9c80000000000:4073a00000000000,40aa900000000000:4074200000000000,40ab580000000000:4074a00000000000,40ac200000000000:4074c8e38e38e38e,40ace80000000000:4074f1c71c71c71c,40adb00000000000:40751aaaaaaaaaab,40ae780000000000:4075438e38e38e39,40af400000000000:40756c71c71c71c7,40b0040000000000:4075955555555555,40b0680000000000:4075be38e38e38e4,40b0cc0000000000:4075e71c71c71c72,40b1300000000000:4076100000000000,40b1940000000000:4076080000000000,40b1f80000000000:4076000000000000,40b25c0000000000:4075f80000000000,40b2c00000000000:4075f699d91732f7,40b3240000000000:4075ff120af9609f,40b3880000000000:4076077e33a73e0e,40b3ec0000000000:4075ef8c7af04352,40b4500000000000:4075d75e9433b776,40b4b40000000000:4075bef47f719a77,40b5180000000000:4075a64e3ca9ec57,40b57c0000000000:40758d6bcbdcad15,40b5e00000000000:4075744d2d09dcb1,40b6440000000000:40755af260317b2c,40b6a80000000000:4075415b65538885,40b70c0000000000:407527883c7004bc,40b7700000000000:40750d78e586efd2,40b7d40000000000:4074d3fef955ea17,40b8380000000000:40749a1bbc9b2661,40b89c0000000000:4074512578bb6820,40b9000000000000:4074082f34dba9df,40b9640000000000:4073bf38f0fbeb9e,40b9c80000000000:40737642ad1c2d5d,40ba2c0000000000:40732d4c693c6f1c,40ba900000000000:4072e456255cb0da,40baf40000000000:407290f38ea62090,40bb580000000000:40723d90f7ef9046,40bbbc0000000000:4071ea2e6138fffb,40bc200000000000:407196cbca826fb1,40bc840000000000:4071436933cbdf66,40bce80000000000:4070f0069d154f1c,40bd4c0000000000:40709ca4065ebed2,40bdb00000000000:407049416fa82e87,40be140000000000:406febbdb1e33c7a,40be780000000000:406f44f884761be5,40bedc0000000000:406e9e335708fb50,40bf400000000000:406df76e299bdabc,40bfa40000000000:406d50a8fc2eba27,40c0040000000000:406ca9e3cec19992,40c0360000000000:406c031ea15478fd,40c0680000000000:406b5c5973e75868,40c09a0000000000:406ab594467a37d4,40c09cc000000000:406aac682689f9e0 4034cbe58457a13f 4040d18695dcbde9 40347ce9ee44b3a2
        built horizon_gtx short 40bf400000000000 3fc604189374bc6b 3f789374bc6a7efb 3fefd4fdf3b645a2 3fefa9fbe76c8b44 40bd4c0000000000 40be500000000000 408f400000000000:40602b3333333333,4091300000000000:4060ca6666666666,4092c00000000000:406169999999999a,4094500000000000:406208cccccccccd,4095e00000000000:4062a80000000000,4097700000000000:4063473333333333,4099000000000000:4063e66666666666,409a900000000000:406485999999999a,409c200000000000:406524cccccccccd,409db00000000000:4065c40000000000,409f400000000000:4066633333333333,40a0680000000000:4067e147ae147ae1,40a1300000000000:40695f5c28f5c28f,40a1f80000000000:406add70a3d70a3d,40a2c00000000000:406c5b851eb851eb,40a3880000000000:406dd9999999999a,40a4500000000000:406f180000000000,40a5180000000000:40702b3333333333,40a5e00000000000:4070ca6666666666,40a6a80000000000:407169999999999a,40a7700000000000:407208cccccccccd,40a8380000000000:40728828f5c28f5c,40a9000000000000:407307851eb851eb,40a9c80000000000:407386e147ae147b,40aa900000000000:4074063d70a3d70a,40ab580000000000:407485999999999a,40ac200000000000:4074ae48d159e26b,40ace80000000000:4074d6f8091a2b3c,40adb00000000000:4074ffa740da740e,40ae780000000000:40752856789abcdf,40af400000000000:40755105b05b05b0,40b0040000000000:407579b4e81b4e81,40b0680000000000:4075a2641fdb9753,40b0cc0000000000:4075cb13579be025,40b1300000000000:4075f3c28f5c28f6,40b1940000000000:4075ebcccccccccd,40b1f80000000000:4075e3d70a3d70a4,40b25c0000000000:4075dbe147ae147b,40b2c00000000000:4075d3eb851eb852,40b3240000000000:4075cbf5c28f5c29,40b3880000000000:4075c40000000000,40b3ec0000000000:40759c3333333333,40b4500000000000:4075746666666666,40b4b40000000000:40754c999999999a,40b5180000000000:407524cccccccccd,40b57c0000000000:4074fd0000000000,40b5e00000000000:4074d53333333333,40b6440000000000:4074ad6666666666,40b6a80000000000:407485999999999a,40b70c0000000000:40745dcccccccccd,40b7700000000000:4074360000000000,40b7d40000000000:4073f0599999999a,40b8380000000000:4073aab333333333,40b89c0000000000:4073650ccccccccd,40b9000000000000:40731f6666666666,40b9640000000000:4072d9c000000000,40b9c80000000000:407294199999999a,40ba2c0000000000:40724e7333333333,40ba900000000000:407208cccccccccd,40baf40000000000:4071b93333333333,40bb580000000000:407169999999999a,40bbbc0000000000:40711a0000000000,40bc200000000000:4070ca6666666666,40bc840000000000:40707acccccccccd,40bce80000000000:40702b3333333333,40bd4c0000000000:406fb73333333333,40bdb00000000000:406f180000000000,40be140000000000:406e78cccccccccd,40be780000000000:406dd9999999999a,40bedc0000000000:406d3a6666666666,40bf400000000000:406c9b3333333333 40351f78f7ade535 4041135d605031b4 4034d748d856ad7f
        built vanguard_v8 whole 40bdb00000000000 3fcaf3a14cec41de 3f8eb851eb851eb8 3fefc28f5c28f5c3 3fef851eb851eb85 40bd7e0000000000 40bccc0000000000 408f400000000000:4072c00000000000,4091300000000000:4073600000000000,4092c00000000000:4074000000000000,4094500000000000:4074a00000000000,4095e00000000000:4075400000000000,4097700000000000:4075e00000000000,4099000000000000:4076800000000000,409a900000000000:4077200000000000,409c200000000000:4077c00000000000,409db00000000000:4078600000000000,409f400000000000:4079000000000000,40a0680000000000:4079700000000000,40a1300000000000:4079e00000000000,40a1f80000000000:407a500000000000,40a2c00000000000:407ac00000000000,40a3880000000000:407b300000000000,40a4500000000000:407ba00000000000,40a5180000000000:407c100000000000,40a5e00000000000:407c800000000000,40a6a80000000000:407cf00000000000,40a7700000000000:407d600000000000,40a8380000000000:407d9c0000000000,40a9000000000000:407dd80000000000,40a9c80000000000:407e140000000000,40aa900000000000:407e500000000000,40ab580000000000:407e8c0000000000,40ac200000000000:407ec80000000000,40ace80000000000:407f040000000000,40adb00000000000:407f400000000000,40ae780000000000:407f349249249249,40af400000000000:407f292492492492,40b0040000000000:407f1db6db6db6db,40b0680000000000:407f1d774588d370,40b0cc0000000000:407f31eb34df30b1,40b1300000000000:407f4647a491b0f7,40b1940000000000:407f5a8c94a05442,40b1f80000000000:407f6a134a4b2bdd,40b25c0000000000:407f79791a109ae4,40b2c00000000000:407f88be03f0a158,40b3240000000000:407f97e207eb3f37,40b3880000000000:407fa6e526007482,40b3ec0000000000:407fa52d91d2f852,40b4500000000000:407fa33431daaafb,40b4b40000000000:407fa0f906178c7b,40b5180000000000:407f9e7c0e899cd3,40b57c0000000000:407f849ba5e353f8,40b5e00000000000:407f308f5c28f5c2,40b6440000000000:407edc83126e978d,40b6a80000000000:407e8876c8b43958,40b70c0000000000:407e346a7ef9db23,40b7700000000000:407de05e353f7ced,40b7d40000000000:407d8c51eb851eb8,40b8380000000000:407d3845a1cac083,40b89c0000000000:407ce4395810624e,40b9000000000000:407c902d0e560418,40b9640000000000:407c3c20c49ba5e3,40b9c80000000000:407be8147ae147ae,40ba2c0000000000:407b7f051eb851eb,40ba900000000000:407b15f5c28f5c29,40baf40000000000:407aace666666666,40bb580000000000:407a43d70a3d70a4,40bbbc0000000000:4079dac7ae147ae1,40bc200000000000:407971b851eb851f,40bc840000000000:407908a8f5c28f5c,40bce80000000000:40789f9999999999,40bd4c0000000000:4078368a3d70a3d7,40bdb00000000000:4077cd7ae147ae14 40348e8038cb0734 40401c4dc05769f2 40345b1776824767
        built vanguard_v8 second 40bd518000000000 3fc728451cd96e61 3f8eb851eb851eb8 3fee8b4395810625 3fedf62b6ae7d567 40bd1f8000000000 40bc7055c28f5c29 408f400000000000:4072c00000000000,4091300000000000:4073600000000000,4092c00000000000:4074000000000000,4094500000000000:4074a00000000000,4095e00000000000:4075400000000000,4097700000000000:4075e00000000000,4099000000000000:4076800000000000,409a900000000000:4077200000000000,409c200000000000:4077c00000000000,409db00000000000:4078600000000000,409f400000000000:4079000000000000,40a0680000000000:4079700000000000,40a1300000000000:4079e00000000000,40a1f80000000000:407a500000000000,40a2c00000000000:407ac00000000000,40a3880000000000:407b300000000000,40a4500000000000:407ba00000000000,40a5180000000000:407c100000000000,40a5e00000000000:407c800000000000,40a6a80000000000:407cf00000000000,40a7700000000000:407d600000000000,40a8380000000000:407d9c0000000000,40a9000000000000:407dd80000000000,40a9c80000000000:407e140000000000,40aa900000000000:407e500000000000,40ab580000000000:407e8c0000000000,40ac200000000000:407ec80000000000,40ace80000000000:407f040000000000,40adb00000000000:407f400000000000,40ae780000000000:407f349249249249,40af400000000000:407f292492492492,40b0040000000000:407f1db6db6db6db,40b0680000000000:407f1ba294109ab5,40b0cc0000000000:407f2addfcb806c5,40b1300000000000:407f3a05bed5cb45,40b1940000000000:407f4919da69e838,40b1f80000000000:407f5376edbe6f52,40b25c0000000000:407f5db87e523f0b,40b2c00000000000:407f67de8c255767,40b3240000000000:407f71e91737b861,40b3880000000000:407f7bd81f8961fc,40b3ec0000000000:407f752b083bc7bc,40b4500000000000:407f6e46eb6cbebe,40b4b40000000000:407f672bc91c46ff,40b5180000000000:407f5fd9a14a6083,40b57c0000000000:407f44f884761be5,40b5e00000000000:407ef195edbf8b9b,40b6440000000000:407e9e335708fb50,40b6a80000000000:407e4ad0c0526b06,40b70c0000000000:407df76e299bdabc,40b7700000000000:407da40b92e54a71,40b7d40000000000:407d50a8fc2eba27,40b8380000000000:407cfd46657829dc,40b89c0000000000:407ca9e3cec19992,40b9000000000000:407c5681380b0948,40b9640000000000:407c031ea15478fd,40b9c80000000000:407bafbc0a9de8b3,40ba2c0000000000:407b4780ce39b456,40ba900000000000:407adf4591d57ff9,40baf40000000000:407a770a55714b9c,40bb580000000000:407a0ecf190d173f,40bbbc0000000000:4079a693dca8e2e2,40bc200000000000:40793e58a044ae85,40bc840000000000:4078d61d63e07a28,40bce80000000000:40786de2277c45cb,40bd4c0000000000:407805a6eb18116e,40bd518000000000:4077ffeb5721eab6 4034aa93996db180 40402e96bf9d80d5 4034751422c3144f
        built vanguard_v8 short 40bb580000000000 3fced288ce703afc 3f9fbe76c8b43958 3fefd4fdf3b645a2 3fefa9fbe76c8b44 40bb260000000000 40ba860000000000 408f400000000000:4072a80000000000,4091300000000000:4073473333333333,4092c00000000000:4073e66666666666,4094500000000000:407485999999999a,4095e00000000000:407524cccccccccd,4097700000000000:4075c40000000000,4099000000000000:4076633333333333,409a900000000000:4077026666666666,409c200000000000:4077a1999999999a,409db00000000000:407840cccccccccd,409f400000000000:4078e00000000000,40a0680000000000:40794f70a3d70a3d,40a1300000000000:4079bee147ae147b,40a1f80000000000:407a2e51eb851eb8,40a2c00000000000:407a9dc28f5c28f6,40a3880000000000:407b0d3333333333,40a4500000000000:407b7ca3d70a3d71,40a5180000000000:407bec147ae147ae,40a5e00000000000:407c5b851eb851eb,40a6a80000000000:407ccaf5c28f5c29,40a7700000000000:407d3a6666666666,40a8380000000000:407d76199999999a,40a9000000000000:407db1cccccccccd,40a9c80000000000:407ded8000000000,40aa900000000000:407e293333333333,40ab580000000000:407e64e666666666,40ac200000000000:407ea0999999999a,40ace80000000000:407edc4ccccccccd,40adb00000000000:407f180000000000,40ae780000000000:407f0ca0ea0ea0ea,40af400000000000:407f0141d41d41d4,40b0040000000000:407ef5e2be2be2be,40b0680000000000:407eea83a83a83a9,40b0cc0000000000:407edf2492492493,40b1300000000000:407ed3c57c57c57c,40b1940000000000:407ec86666666666,40b1f80000000000:407eb87ae147ae14,40b25c0000000000:407ea88f5c28f5c3,40b2c00000000000:407e98a3d70a3d71,40b3240000000000:407e88b851eb851f,40b3880000000000:407e78cccccccccd,40b3ec0000000000:407e58f5c28f5c29,40b4500000000000:407e391eb851eb85,40b4b40000000000:407e1947ae147ae1,40b5180000000000:407df970a3d70a3d,40b57c0000000000:407dd9999999999a,40b5e00000000000:407d8a0000000000,40b6440000000000:407d3a6666666666,40b6a80000000000:407ceacccccccccd,40b70c0000000000:407c9b3333333333,40b7700000000000:407c4b999999999a,40b7d40000000000:407bfc0000000000,40b8380000000000:407bac6666666666,40b89c0000000000:407b5ccccccccccd,40b9000000000000:407b0d3333333333,40b9640000000000:407abd999999999a,40b9c80000000000:407a6e0000000000,40ba2c0000000000:407a0a8000000000,40ba900000000000:4079a70000000000,40baf40000000000:4079438000000000,40bb580000000000:4078e00000000000 40350e6c4d09d2dc 404082a5636969c4 4034d1c092fc4f01
        """
}
