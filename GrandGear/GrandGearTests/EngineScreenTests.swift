@testable import GrandGear
import GrandGearSim
import XCTest

final class EngineScreenTests: XCTestCase {
    private let kazeId = "kaze_sx2"
    private let minute: Int64 = 60_000
    private let t0: Int64 = 1_795_000_000_000

    private static let data = Result { try GameData.load(preferredLanguages: ["en"]) }

    private var data: GameData { get throws { try EngineScreenTests.data.get() } }

    private func asset(_ path: String) throws -> String {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil)).appendingPathComponent(path)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func kaze() throws -> CarConfig { try data.cars[0].config }

    private func rich(kits: Int) throws -> Economy {
        let economy = Economy(try data.economy, seed: 5)
        _ = economy.addCredits("credits", 20_000)
        for i in 0..<kits { _ = economy.addPart("kit\(i)", "crank_kit", .common) }
        return economy
    }

    private func setup(_ quality: [String: Double]) throws -> EngineSetup { try EngineSetup(quality: quality) }

    private func gain(_ workId: String, _ share: Double, _ setup: EngineSetup, _ distance: Double) throws -> Double {
        let d = try data
        let kaze = try kaze()
        let flashed = share == 0 ? kaze : try TuneCheck.withTune(kaze, d.tune, try TuneCheck.shareTune(kaze, d.tune, share: share))
        let car = try EngineFit.built(flashed, d.works, setup, d.tune, share)
        return try XCTUnwrap(try EngineOrders.gain(car, d.works, setup, workId, d.tune, share, d.suspension, distanceM: distance))
    }

    private func hundredths(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    func testTheCutawayShowsOneRowOfCylindersAndTheTurbinesOfEachCar() throws {
        let expected = ["kaze_sx2": [4, 1], "apex_ultra": [6, 2], "horizon_gtx": [6, 2], "zephyr_37": [3, 0], "vanguard_v8": [4, 0]]
        for (carId, counts) in expected {
            let shape = try EngineShape.fromCarJson(try asset("cars/\(carId).json"))
            XCTAssertEqual([shape.cylinders, shape.turbines], counts, carId)
            XCTAssertTrue(!shape.name.isEmpty && shape.displacementL > 1, carId)
            XCTAssertEqual(try data.cars.first { $0.config.id == carId }?.shape, shape)
        }
        let text = try asset("cars/kaze_sx2.json")
        XCTAssertEqual(try EngineShape.fromCarJson(text).name, "KX20T")
        XCTAssertThrowsError(try EngineShape.fromCarJson(text.replacingOccurrences(of: "\"I4\"", with: "\"W12\"")))
        XCTAssertThrowsError(try EngineShape.fromCarJson(text.replacingOccurrences(of: "\"I4\"", with: "\"I8\"")))
        XCTAssertThrowsError(try EngineShape.fromCarJson(text.replacingOccurrences(of: "\"turbo\"", with: "\"supercharged\"")))
    }

    func testEveryCylinderFitsTheBlockAndTheThreeNodesHaveSeparateTouchZones() {
        let frame = EngineFrame.fit(EngineArtSize.area)
        let area = EngineArtSize.area
        for n in 3...6 {
            let geo = EngineGeometry(cylinders: n, turbines: 1)
            for i in 0..<n {
                XCTAssertTrue(geo.boreLeft(i) >= 170 && geo.boreLeft(i) + geo.bore <= 650, "\(n): bore \(i)")
                if i > 0 { XCTAssertTrue(geo.boreLeft(i) > geo.boreLeft(i - 1) + geo.bore, "\(n): bores \(i)") }
                let zone = geo.zone(.pistons)
                XCTAssertTrue(geo.pistonTop(i) >= zone.y && geo.pistonTop(i) + 48 <= zone.y + zone.h, "\(n): piston \(i)")
            }
            let crank = geo.crank()
            for i in 1..<crank.count { XCTAssertTrue(crank[i].x >= crank[i - 1].x, "\(n): crank \(i)") }
            for spot in EngineSpot.allCases {
                let z = geo.zone(spot)
                XCTAssertEqual(geo.spotAt(z.x + z.w / 2, z.y + z.h / 2), spot, "\(n) \(spot)")
                XCTAssertTrue(z.w * frame.scale >= 84 && z.h * frame.scale >= 84, "\(n) \(spot) is too small to tap")
                let shown = frame.rect(z)
                XCTAssertTrue(shown.minX >= area.minX && shown.maxX <= area.maxX && shown.minY >= area.minY && shown.maxY <= area.maxY, "\(n) \(spot) leaves the drawing")
                for other in EngineSpot.allCases where other != spot {
                    let o = geo.zone(other)
                    XCTAssertTrue(z.x + z.w <= o.x || o.x + o.w <= z.x || z.y + z.h <= o.y || o.y + o.h <= z.y, "\(n): \(spot) overlaps \(other)")
                }
                let m = geo.marker(spot)
                XCTAssertTrue(geo.inside(m.x, m.y), "\(n) \(spot) marker")
            }
            XCTAssertNil(geo.spotAt(120, 250))
        }
        XCTAssertEqual(frame.artY(frame.y(400)), 400, accuracy: 0.001)
        XCTAssertEqual(frame.artX(frame.x(300)), 300, accuracy: 0.001)
    }

    func testANodeGoesFromFactoryThroughTheShopToFittedAndTheWordsFollowIt() throws {
        let economy = try rich(kits: 6)
        let shop = Workshop(try data.works)
        XCTAssertEqual(EngineNodes.view(shop, carId: kazeId, nodeId: "pistons", nowMs: t0).state, .factory)
        guard case let .placed(pistons) = try shop.order("a", carId: kazeId, workId: "pistons_light", tier: .common, nowMs: t0, economy: economy),
            case let .placed(wheel) = try shop.order("b", carId: kazeId, workId: "flywheel_light", tier: .common, nowMs: t0, economy: economy)
        else { return XCTFail("the orders are not placed") }

        let working = EngineNodes.view(shop, carId: kazeId, nodeId: "pistons", nowMs: t0 + minute)
        XCTAssertEqual(working.state, .inShop)
        XCTAssertEqual(working.workId, "pistons_light")
        XCTAssertEqual(working.leftMs, 119 * minute)
        XCTAssertEqual(EngineNodes.view(shop, carId: kazeId, nodeId: "flywheel", nowMs: t0 + minute).state, .inQueue)
        XCTAssertEqual(EngineNodes.view(shop, carId: kazeId, nodeId: "crank", nowMs: t0 + minute).state, .factory)
        XCTAssertEqual(EngineNodes.view(shop, carId: "apex_ultra", nodeId: "pistons", nowMs: t0 + minute).state, .factory)
        XCTAssertEqual(EngineNodes.shelfReady(shop, nowMs: t0 + minute), 0)

        let later = t0 + 121 * minute
        XCTAssertEqual(EngineNodes.view(shop, carId: kazeId, nodeId: "pistons", nowMs: later).state, .ready)
        XCTAssertEqual(EngineNodes.view(shop, carId: kazeId, nodeId: "flywheel", nowMs: later).state, .inShop)
        XCTAssertEqual(EngineNodes.shelfReady(shop, nowMs: later), 1)

        guard case .fitted = try shop.install("i", number: pistons.number, outcome: .blue, nowMs: later) else { return XCTFail("the pistons are not fitted") }
        let fitted = EngineNodes.view(shop, carId: kazeId, nodeId: "pistons", nowMs: later)
        XCTAssertEqual(fitted.state, .fitted)
        XCTAssertEqual(try XCTUnwrap(fitted.fit).quality, 0.55, accuracy: 1e-12)
        XCTAssertNil(fitted.order)

        guard case .placed = try shop.order("c", carId: kazeId, workId: "pistons_light", tier: .common, nowMs: later, economy: economy) else {
            return XCTFail("the refine is not placed")
        }
        let refining = EngineNodes.view(shop, carId: kazeId, nodeId: "pistons", nowMs: later)
        XCTAssertEqual(refining.state, .inQueue)
        XCTAssertNotNil(refining.fit)
        XCTAssertNotEqual(refining.order?.number, wheel.number)
    }

    func testQualityNamesItsColourAndTheClockReadsLikeAClock() throws {
        let works = try data.works
        XCTAssertEqual(EngineNodes.tier(works, 0.40), .common)
        XCTAssertEqual(EngineNodes.tier(works, 0.55), .rare)
        XCTAssertEqual(EngineNodes.tier(works, 0.69), .rare)
        XCTAssertEqual(EngineNodes.tier(works, 0.70), .epic)
        XCTAssertEqual(EngineNodes.tier(works, 0.865), .epic)
        XCTAssertEqual(ShopClock.text(0), "0:00")
        XCTAssertEqual(ShopClock.text(1), "0:01")
        XCTAssertEqual(ShopClock.text(42 * minute + 10_000), "42:10")
        XCTAssertEqual(ShopClock.text(102 * minute + 9_001), "1:42:10")
        XCTAssertEqual(ShopClock.text(120 * minute), "2:00:00")
        XCTAssertEqual(ShopClock.text(-5), "0:00")
    }

    func testTheCardListsOnlyWhatAWorkChangesAndMarksWhatHurts() throws {
        let works = try data.works
        func rows(_ id: String) throws -> [String] { try EngineOrders.rows(try works.work(id)).map { "\($0.kind) \($0.value) \($0.good)" } }
        XCTAssertEqual(try rows("pistons_light"), ["redline 400.0 true", "inertia -0.06 true", "highTorque 0.03 true", "knock -0.005 false"])
        XCTAssertEqual(try rows("pistons_short"), ["torque -0.005 false", "knock 0.02 true"])
        XCTAssertEqual(try rows("flywheel_light"), ["inertia -0.2 true", "launchGrip -0.0075 false", "launchRpm -0.015 false"])
        XCTAssertEqual(try rows("crank_balance"), ["redline 200.0 true", "highTorque 0.02 true"])
    }

    func testTheCardPromisesTheGainAtTheBestShiftPoints() throws {
        let d = try data
        let kaze = try kaze()
        XCTAssertEqual(hundredths(try gain("pistons_light", 0, .factorySetup, Sim.halfMileM)), -0.15, accuracy: 1e-9)
        XCTAssertEqual(hundredths(try gain("pistons_light", 0, .factorySetup, Sim.mileM)), -0.27, accuracy: 1e-9)
        XCTAssertGreaterThan(try gain("pistons_short", 0, .factorySetup, Sim.mileM), 0.03)
        XCTAssertLessThan(try gain("pistons_short", 1, .factorySetup, Sim.mileM), -0.09)

        let built = try EngineFit.built(kaze, d.works, try setup(["pistons_light": 1]), d.tune, 0)
        let now = try XCTUnwrap(try ShiftSearch.bestTime(kaze, distanceM: Sim.mileM, suspension: d.suspension))
        let expected = try XCTUnwrap(try ShiftSearch.bestTime(built, distanceM: Sim.mileM, suspension: d.suspension)) - now
        XCTAssertEqual(try gain("pistons_light", 0, .factorySetup, Sim.mileM), expected, accuracy: 1e-12)
        XCTAssertEqual(
            try XCTUnwrap(try EngineOrders.gain(kaze, d.works, .factorySetup, "pistons_light", d.tune, 0, d.suspension, distanceM: Sim.mileM, nowTime: now)), expected,
            accuracy: 1e-12
        )
    }

    func testAFittedPartShowsWhatIsLeftAndAnotherVariantReplacesIt() throws {
        let d = try data
        let kaze = try kaze()
        let half = try setup(["pistons_light": 0.55, "flywheel_light": 0.55])
        let left = try gain("pistons_light", 0, half, Sim.mileM)
        let wheelOnly = try gain("pistons_light", 0, try setup(["flywheel_light": 0.55]), Sim.mileM)
        XCTAssertTrue(left < 0 && left > wheelOnly)
        XCTAssertEqual(try gain("pistons_light", 0, try setup(["pistons_light": 1]), Sim.mileM), 0, accuracy: 1e-12)

        let short = try setup(["pistons_short": 0.7])
        let car = try EngineFit.built(kaze, d.works, short, d.tune, 0)
        let shelf = try XCTUnwrap(try EngineOrders.gain(car, d.works, short, "pistons_light", d.tune, 0, d.suspension, distanceM: Sim.mileM, quality: 0.55))
        let back = try EngineFit.built(kaze, d.works, try setup(["pistons_light": 0.55]), d.tune, 0)
        let backTime = try XCTUnwrap(try ShiftSearch.bestTime(back, distanceM: Sim.mileM, suspension: d.suspension))
        let carTime = try XCTUnwrap(try ShiftSearch.bestTime(car, distanceM: Sim.mileM, suspension: d.suspension))
        XCTAssertEqual(shelf, backTime - carTime, accuracy: 1e-12)
        XCTAssertGreaterThan(shelf, try XCTUnwrap(try EngineOrders.gain(car, d.works, short, "pistons_light", d.tune, 0, d.suspension, distanceM: Sim.mileM)))

        XCTAssertEqual(try EngineOrders.withWork(d.works, half, "pistons_short", 1).quality, ["flywheel_light": 0.55, "pistons_short": 1])
        XCTAssertEqual(try EngineOrders.withWork(d.works, .factorySetup, "crank_balance", 1).quality, ["crank_balance": 1])
    }

    func testTheCheapestKitOnTheStockIsOfferedFirstAndTimeReadsInHoursAndMinutes() throws {
        let economy = Economy(try data.economy, seed: 3)
        XCTAssertEqual(EngineOrders.firstTier(economy, "crank_kit"), .common)
        _ = economy.addPart("a", "crank_kit", .epic)
        XCTAssertEqual(EngineOrders.firstTier(economy, "crank_kit"), .epic)
        _ = economy.addPart("b", "crank_kit", .rare)
        XCTAssertEqual(EngineOrders.firstTier(economy, "crank_kit"), .rare)
        XCTAssertEqual([EngineOrders.hours(7_200_000), EngineOrders.minutes(7_200_000)], [2, 0])
        XCTAssertEqual([EngineOrders.hours(2_700_000), EngineOrders.minutes(2_700_000)], [0, 45])
        XCTAssertEqual([EngineOrders.hours(3_900_000), EngineOrders.minutes(3_900_000)], [1, 5])
    }

    func testAWorkThatMovesTheRedlineKeepsTheEcuShareAndTheFactoryEngineComesBack() throws {
        let d = try data
        let kaze = try kaze()
        let flashed = try TuneCheck.withTune(kaze, d.tune, try TuneCheck.shareTune(kaze, d.tune, share: 0.5))
        let built = try EngineFit.built(flashed, d.works, try setup(["pistons_light": 0.55]), d.tune, 0.5)
        XCTAssertEqual(built.engine.redlineRpm, kaze.engine.redlineRpm + 220, accuracy: 1e-9)
        XCTAssertEqual(built.shiftLightRpm, kaze.shiftLightRpm + 220, accuracy: 1e-9)
        XCTAssertEqual(built.ecu, try TuneCheck.withTune(built, d.tune, try TuneCheck.shareTune(built, d.tune, share: 0.5)).ecu)

        let wheel = try EngineFit.built(flashed, d.works, try setup(["flywheel_light": 1]), d.tune, 0.5)
        XCTAssertEqual(wheel.ecu, flashed.ecu)
        XCTAssertEqual(wheel.engine.flywheelInertiaKgM2, kaze.engine.flywheelInertiaKgM2 * 0.8, accuracy: 1e-12)

        let pistons = try setup(["pistons_short": 1])
        XCTAssertEqual(try EngineFit.built(kaze, d.works, pistons, d.tune, 0).ecu, .neutral)
        let back = try EngineFit.built(try EngineFit.built(flashed, d.works, pistons, d.tune, 0.5), d.works, .factorySetup, d.tune, 0.5)
        XCTAssertEqual(back.engine, kaze.engine)
        XCTAssertEqual(back.ecu, flashed.ecu)
        XCTAssertEqual(back.shiftLightRpm, kaze.shiftLightRpm)
    }

    func testTheEngineOpensAfterTheCityBossAndTheBadgeFollowsTheShop() throws {
        let d = try data
        let config = d.campaign
        let city = try config.racesOfMap(0).map { config.races[$0].id }
        func campaign(_ won: [String]) throws -> Campaign {
            let c = Campaign(config)
            try c.restore(CampaignSnapshot(won: won, best: [:], carStop: 0))
            return c
        }
        XCTAssertEqual(city.last, "boss")
        XCTAssertFalse(EngineGate.open(try campaign([])))
        XCTAssertFalse(EngineGate.open(try campaign(Array(city.dropLast()))))
        XCTAssertTrue(EngineGate.open(try campaign(city)))
        XCTAssertTrue(EngineGate.open(try campaign(config.races.map(\.id))))

        let economy = try rich(kits: 3)
        let shop = Workshop(d.works)
        XCTAssertEqual(EngineGate.badge(false, shop, nowMs: t0), EngineBadge(open: false, leftMs: nil, ready: false))
        XCTAssertEqual(EngineGate.badge(true, shop, nowMs: t0), EngineBadge(open: true, leftMs: nil, ready: false))
        guard case .placed = try shop.order("a", carId: kazeId, workId: "pistons_light", tier: .common, nowMs: t0, economy: economy) else { return XCTFail("not placed") }
        XCTAssertEqual(EngineGate.badge(true, shop, nowMs: t0 + minute), EngineBadge(open: true, leftMs: 119 * minute, ready: false))
        XCTAssertEqual(EngineGate.badge(true, shop, nowMs: t0 + 121 * minute), EngineBadge(open: true, leftMs: nil, ready: true))
        XCTAssertEqual(EngineGate.badge(false, shop, nowMs: t0 + 121 * minute), EngineBadge(open: false, leftMs: nil, ready: false))
    }

    func testEveryWorkOfTheCatalogueHasANameAndALineInBothLanguages() throws {
        let works = try data.works.works
        for language in ["en", "ru"] {
            let words = EngineTexts(texts: try GameData.load(preferredLanguages: [language]).texts)
            for work in works {
                XCTAssertNotEqual(words.work(work.id), work.id, "\(language) \(work.id)")
                XCTAssertFalse(words.about(work.id).isEmpty, "\(language) \(work.id)")
            }
        }
    }

    func testTheSwapButtonOpensTheWorkFromTheShelfFirst() {
        let pistons = ["pistons_light", "pistons_short", "pistons_tall"]
        XCTAssertEqual(EngineNodes.swapChoice(pistons, "pistons_tall", ["pistons_short"]), "pistons_short")
        XCTAssertEqual(EngineNodes.swapChoice(pistons, "pistons_tall", []), "pistons_light")
        XCTAssertEqual(EngineNodes.swapChoice(pistons, "pistons_light", ["pistons_tall", "flywheel_light"]), "pistons_tall")
        XCTAssertNil(EngineNodes.swapChoice(["pistons_light"], "pistons_light", []))
    }

    func testAnAspiratedCarIsOfferedTallPistonsAndEveryCarTheStrokerCrank() throws {
        let d = try data
        for i in d.cars.indices {
            let pistons = EngineNodes.variants(d, i, "pistons").map(\.id)
            XCTAssertEqual(pistons.contains("pistons_tall"), ["zephyr_37", "vanguard_v8"].contains(d.cars[i].config.id), d.cars[i].config.id)
            XCTAssertEqual(EngineNodes.variants(d, i, "crank").map(\.id), ["crank_balance", "crank_stroke"])
        }
        XCTAssertEqual(d.aspirated, ["zephyr_37", "vanguard_v8"])
    }

    func testABuiltEngineLightsItsLampAtTheBestShiftPointAndAFactoryOneKeepsItsFile() throws {
        var d = try data
        let factory = d.built(0)
        XCTAssertEqual(factory.shiftLightRpm, d.cars[0].config.shiftLightRpm)
        let engine = try EngineBuild.car(d.cars[0].config, d.works, try EngineSetup(quality: ["pistons_light": 1.0]))
        try d.fitEngine(engine.id, engine: engine, ecu: factory.ecu)
        let built = d.built(0)
        XCTAssertEqual(built, try ShiftSearch.lit(engine, suspension: d.suspension))
        XCTAssertNotEqual(built.shiftLightRpm, engine.shiftLightRpm)
        let maps = EcuMaps(fuel: try EcuMap(cells: factory.ecu.fuel.cells.map { $0 + 0.01 }), ignition: factory.ecu.ignition)
        try d.flashMaps(engine.id, maps)
        var flashed = engine
        flashed.ecu = maps
        XCTAssertEqual(d.built(0), try ShiftSearch.lit(flashed, suspension: d.suspension))
        try d.fitEngine(engine.id, engine: nil, ecu: maps)
        XCTAssertEqual(d.built(0).shiftLightRpm, d.cars[0].config.shiftLightRpm)
        XCTAssertEqual(d.built(0).shiftRpm, d.cars[0].config.shiftRpm)
    }

    func testTheWordsOfTheEngineScreensReadInBothLanguages() throws {
        let en = EngineTexts(texts: try data.texts)
        let ru = EngineTexts(texts: try GameData.load(preferredLanguages: ["ru"]).texts)
        let works = try data.works
        let rows = try EngineOrders.rows(try works.work("pistons_light"))
        XCTAssertEqual(rows.map(en.value), ["+400 rpm", "-6%", "+3%", "less"])
        XCTAssertEqual(rows.map(ru.value).first?.hasPrefix("+400"), true)
        XCTAssertEqual(ru.value(rows[2]), "+3 %")
        XCTAssertEqual(en.duration(7_200_000), "2 h 00 min")
        XCTAssertEqual(en.duration(2_700_000), "45 min")
        XCTAssertEqual(en.retry(60_001), "Fit again in 2 min")
        XCTAssertEqual(en.gain("grand_gear_order_half", -0.0949), "half mile -0.09 s")
        XCTAssertEqual(en.gain("grand_gear_order_half", 0.004), "half mile 0.00 s")
        XCTAssertEqual(en.gain("grand_gear_order_half", nil), "-")
        XCTAssertEqual(en.orderName(try data.cars, works, carId: kazeId, workId: "crank_balance"), "Kaze SX-2 · Crankshaft · Balancing")
        XCTAssertEqual(en.orderName(try data.cars, works, carId: kazeId, workId: "turbo_big"), "Kaze SX-2 · turbo_big")
        XCTAssertEqual(en.tab("crank_train"), "CRANK")
        XCTAssertEqual(en.tab("nitrous"), "nitrous")
        XCTAssertEqual(en.about("nitrous"), "")
        for system in works.systems { XCTAssertNotEqual(ru.tab(system.id), system.id) }
        for work in works.works {
            XCTAssertNotEqual(ru.work(work.id), work.id)
            XCTAssertFalse(ru.about(work.id).isEmpty)
        }
    }

    func testACompareRowReadsBetterWorseOrSame() {
        XCTAssertEqual(CompareLines.trend(CompareRow(kind: .redline, was: 7200, now: 7420)), .better)
        XCTAssertEqual(CompareLines.trend(CompareRow(kind: .sixtyFeet, was: 2.401, now: 2.412)), .worse)
        XCTAssertEqual(CompareLines.trend(CompareRow(kind: .mile, was: 33.97, now: 33.85)), .better)
        XCTAssertEqual(CompareLines.trend(CompareRow(kind: .mile, was: 33.971, now: 33.973)), .same)
        XCTAssertEqual(CompareLines.trend(CompareRow(kind: .knockMargin, was: 0.02, now: 0.015)), .worse)
    }

    func testEveryCompareRowHasALabelInBothLanguagesAndTheTextsFit() throws {
        for texts in [try data.texts, try GameData.load(preferredLanguages: ["ru"]).texts] {
            for kind in CompareKind.allCases where kind != .sixtyFeet { XCTAssertLessThanOrEqual(CompareLines.label(kind, texts).count, 24, "\(kind)") }
            XCTAssertLessThanOrEqual(texts.get("grand_gear_compare_to_dyno").count, 12)
            XCTAssertLessThanOrEqual(texts.get("grand_gear_compare_plain_view").count, 12)
            XCTAssertLessThanOrEqual(texts.get("grand_gear_compare_title").count, 20)
            XCTAssertLessThanOrEqual(texts.get("grand_gear_compare_same_curve").count, 52)
            XCTAssertLessThanOrEqual(texts.get("grand_gear_compare_legend_before").count, 28)
        }
    }

    func testTheCompareLinesReadLikeAndroidInBothLanguages() throws {
        let rows = [
            CompareRow(kind: .redline, was: 7200, now: 7420), CompareRow(kind: .topPower, was: 200, now: 203),
            CompareRow(kind: .spinUp, was: 1.234, now: 1.2), CompareRow(kind: .knockMargin, was: 0.02, now: 0.015),
            CompareRow(kind: .sixtyFeet, was: 2.401, now: 2.412), CompareRow(kind: .mile, was: 33.971, now: 33.973),
        ]
        let en = CompareLines.of(rows, try data.texts)
        XCTAssertEqual(en.map(\.label), ["Rev limit, rpm", "Top-end power", "Spin-up, 2nd gear", "Knock margin", "60 feet", "Mile, on the lights"])
        XCTAssertEqual(en.map(\.value), ["7200 > 7420 (+220)", "+1.5 %", "1.23 > 1.20 s", "-0.5 %", "2.401 > 2.412 s", "33.97 > 33.97 s"])
        XCTAssertEqual(en.map(\.trend), [.better, .better, .better, .worse, .worse, .same])
        let ru = CompareLines.of(rows, try GameData.load(preferredLanguages: ["ru"]).texts)
        XCTAssertEqual(ru.map(\.value), ["7200 > 7420 (+220)", "+1,5 %", "1,23 > 1,20 с", "-0,5 %", "2,401 > 2,412 с", "33,97 > 33,97 с"])
        XCTAssertEqual(ru.last?.label, "Миля, по лампам")
    }

    func testAPistonFitComparesTheEngineBeforeAndAfterWithTheMileAlwaysLast() throws {
        let d = try data
        let kaze = try kaze()
        let after = try EngineFit.built(kaze, d.works, try EngineOrders.withWork(d.works, .factorySetup, "pistons_light", 1.0), d.tune, 0)
        let lines = CompareLines.of(try EngineCompare.rows(kaze, after, suspension: d.suspension), try d.texts)
        XCTAssertEqual(lines.first?.label, "Rev limit, rpm")
        XCTAssertEqual(lines.first?.trend, .better)
        XCTAssertEqual(lines.last?.label, "Mile, on the lights")
        XCTAssertEqual(CompareLines.of(try EngineCompare.rows(kaze, kaze, suspension: d.suspension), try d.texts).map(\.trend), [.same])
    }
}
