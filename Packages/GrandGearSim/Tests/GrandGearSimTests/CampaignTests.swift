import GrandGearSim
import XCTest

final class CampaignTests: XCTestCase {
    private static let bossMarginS = 0.15
    private static let ringEdgeS = 0.01

    private struct Build {
        let ecu: Double
        let gearbox: Double
        let suspension: Double
    }

    private static let stock = Build(ecu: 0, gearbox: 0, suspension: 0)
    private static let blueAll = Build(ecu: 0.3, gearbox: 0.3, suspension: 0.3)
    private static let purpleAll = Build(ecu: 0.5, gearbox: 0.5, suspension: 0.5)

    private var world: CampaignWorld!
    private var config: CampaignConfig!

    override func setUpWithError() throws {
        world = try CampaignWorld.load()
        config = try world.full.firstMaps(1)
    }

    private func race(_ id: String) -> CampaignRace { config.races[config.indexOf(id)] }

    private func time(_ id: String) throws -> Double { try world.time(race(id)) }

    private func player(_ b: Build) throws -> CarConfig { try world.built(config.playerCar, b.ecu, b.gearbox, b.suspension) }

    private func auto(_ b: Build, _ id: String) throws -> Double { try world.auto(try player(b), race(id)) }

    private func bestHand(_ b: Build, _ id: String) throws -> Double { try world.bestHand(try player(b), race(id)) }

    private func lights(_ b: Build, _ id: String) throws -> Double {
        let kaze = try XCTUnwrap(world.cars[config.playerCar])
        let car = try player(b)
        return try world.hand(car, race(id), car.engine.redlineRpm * (kaze.shiftLightRpm / kaze.engine.redlineRpm))
    }

    private func beats(_ time: Double, _ id: String) throws -> Bool { time < (try self.time(id)) }

    private func economy() -> Economy { Economy(world.economy) }

    private func rounded(_ outcome: CampaignOutcome) -> CampaignOutcome {
        guard let w = outcome.win else { return outcome }
        let margin = (w.marginS * 100 + 0.5).rounded(.down) / 100.0
        return .won(CampaignWin(firstWin: w.firstWin, bonus: w.bonus, prizeCar: w.prizeCar, marginS: margin, unpaid: w.unpaid, box: w.box))
    }

    func testTheFileHoldsTheAgreedLadder() throws {
        XCTAssertEqual(config.playerCar, "kaze_sx2")
        XCTAssertEqual(config.races.map(\.id), ["yard", "docks", "ring", "boss"])
        XCTAssertEqual(config.races.map(\.bonus), [300, 500, 800, 2000])
        XCTAssertEqual(race("boss").carId, "horizon_gtx")
        XCTAssertEqual(race("boss").prizeCar, "horizon_gtx")
        for r in config.races {
            XCTAssertNotNil(world.cars[r.carId], r.id)
            if let prize = r.prizeCar { XCTAssertNotNil(world.cars[prize], prize) }
        }
        XCTAssertEqual(try time("yard"), 22.24, accuracy: 0.01)
        XCTAssertEqual(try time("docks"), 34.74, accuracy: 0.01)
        XCTAssertEqual(try time("ring"), 34.46, accuracy: 0.01)
        XCTAssertEqual(try time("boss"), 34.17, accuracy: 0.01)
    }

    func testTheOpponentIsTheSameEveryTime() throws {
        for r in config.races {
            XCTAssertEqual(try world.time(r), try ShareBuild.opponentTime(r, cars: world.cars, tune: world.tune, suspension: world.suspension), r.id)
        }
    }

    func testOpponentsGetFasterOnTheSameDistance() throws {
        for d in CampaignDistance.allCases {
            let ladder = try config.races.filter { $0.distance == d }.map { try world.time($0) }
            XCTAssertEqual(ladder, ladder.sorted(by: >), d.rawValue)
        }
    }

    func testTheBossFallsToAPurpleKazeOnTheHandOnly() throws {
        let purpleHand = try bestHand(Self.purpleAll, "boss")
        XCTAssertGreaterThanOrEqual(try time("boss") - purpleHand, Self.bossMarginS, "purple on the hand \(purpleHand)")
        XCTAssertFalse(try beats(try auto(Self.purpleAll, "boss"), "boss"), "purple on auto")
        XCTAssertFalse(try beats(try bestHand(Self.blueAll, "boss"), "boss"), "blue on the hand")
        XCTAssertFalse(try beats(try bestHand(Self.stock, "boss"), "boss"), "stock on the hand")
    }

    func testEachRaceBeforeTheBossHasTheWinsThePrdNames() throws {
        let ecu3 = Build(ecu: 0.3, gearbox: 0, suspension: 0)
        XCTAssertTrue(try beats(try bestHand(Self.stock, "yard"), "yard"))
        XCTAssertTrue(try beats(try auto(ecu3, "yard"), "yard"))
        XCTAssertTrue(try beats(try bestHand(ecu3, "docks"), "docks"))
        XCTAssertTrue(try beats(try auto(Self.blueAll, "docks"), "docks"))
        XCTAssertTrue(try beats(try bestHand(Build(ecu: 0.5, gearbox: 0, suspension: 0), "ring"), "ring"))
        XCTAssertTrue(try beats(try bestHand(Self.blueAll, "ring"), "ring"))
        for r in config.races { XCTAssertFalse(try beats(try auto(Self.stock, r.id), r.id), r.id) }
    }

    func testTheYardKingBeatsAStockKazeOnAutoButNotTheFirstLesson() throws {
        XCTAssertGreaterThanOrEqual(try auto(Self.stock, "yard") - (try time("yard")), 0.05, "an honest gap, not a tie")
        for lesson in [Build(ecu: 0.3, gearbox: 0, suspension: 0), Build(ecu: 0, gearbox: 0.3, suspension: 0), Build(ecu: 0, gearbox: 0, suspension: 0.3)] {
            XCTAssertTrue(try beats(try auto(lesson, "yard"), "yard"), "\(lesson) on auto")
        }
        XCTAssertTrue(try beats(try lights(Self.stock, "yard"), "yard"), "stock on the lights")
    }

    func testEachChapterGivesWhatItsKingAsksFor() throws {
        let ecu = Build(ecu: 0.3, gearbox: 0, suspension: 0)
        let ecuGear = Build(ecu: 0.3, gearbox: 0.3, suspension: 0)
        XCTAssertFalse(try beats(try auto(ecu, "docks"), "docks"))
        XCTAssertTrue(try beats(try lights(ecu, "docks"), "docks"))
        XCTAssertFalse(try beats(try auto(ecuGear, "docks"), "docks"))
        XCTAssertLessThan(try lights(ecuGear, "docks"), try lights(ecu, "docks"))
        XCTAssertFalse(try beats(try lights(ecu, "ring"), "ring"))
        XCTAssertEqual(try time("ring"), try lights(ecuGear, "ring"), accuracy: Self.ringEdgeS)
        XCTAssertGreaterThanOrEqual(try time("ring") - (try lights(Self.blueAll, "ring")), 0.15)
        XCTAssertFalse(try beats(try auto(Self.blueAll, "ring"), "ring"))
        XCTAssertFalse(try beats(try lights(Self.blueAll, "boss"), "boss"))
        XCTAssertTrue(try beats(try lights(Self.purpleAll, "boss"), "boss"))
        XCTAssertFalse(try beats(try auto(Self.purpleAll, "boss"), "boss"))
    }

    func testRacesOpenOneAfterAnother() throws {
        let c = Campaign(config)
        let e = economy()
        XCTAssertEqual(try c.states(), [.open, .locked, .locked, .locked])
        XCTAssertEqual(try c.finish(1, 30.0, 40.0, e), .locked)
        XCTAssertNotNil(try c.finish(0, 22.0, 22.32, e).win)
        XCTAssertEqual(try c.states(), [.won, .open, .locked, .locked])
        XCTAssertEqual(c.best(0), 22.0)
        XCTAssertNil(c.best(1))
    }

    func testATieOrASlowerTimeLoses() throws {
        let c = Campaign(config)
        let e = economy()
        XCTAssertEqual(try c.finish(0, 22.32, 22.32, e), .lost(marginS: 0.0))
        guard case .lost = try c.finish(0, 22.5, 22.32, e) else { return XCTFail("a slower time wins") }
        XCTAssertEqual(try c.state(0), .open)
        XCTAssertThrowsError(try c.finish(0, .nan, 22.32, e))
    }

    func testTheBonusIsPaidOnceAndTheBossGivesItsCar() throws {
        let c = Campaign(config)
        let e = economy()
        let start = e.balance
        XCTAssertEqual(rounded(try c.finish(0, 22.0, 22.32, e)), won(true, 300, nil, 0.32))
        XCTAssertEqual(e.balance, start + 300)
        XCTAssertEqual(rounded(try c.finish(0, 21.9, 22.32, e)), won(false, 0, nil, 0.42))
        XCTAssertEqual(c.best(0), 21.9)
        XCTAssertEqual(e.balance, start + 300)
        _ = try c.finish(1, 34.0, 34.74, e)
        _ = try c.finish(2, 34.0, 34.46, e)
        XCTAssertFalse(e.owns("horizon_gtx"))
        let boss = try XCTUnwrap(try c.finish(3, 33.9, 34.17, e).win)
        XCTAssertEqual(boss.bonus, 2000)
        XCTAssertEqual(boss.prizeCar, "horizon_gtx")
        XCTAssertTrue(e.owns("horizon_gtx"))
        XCTAssertEqual(e.balance, start + 300 + 500 + 800 + 2000)
    }

    func testAFirstWinPaysInFullARepeatPaysByTheRaceAndADefeatPaysNothing() throws {
        XCTAssertEqual(world.economy.firstWinReward, 450)
        XCTAssertEqual(config.races.map(\.repeatReward), [100, 150, 200, 300])
        let c = Campaign(config)
        let e = economy()
        let day: Int64 = 20_000
        var op = 0
        func paid(_ index: Int, _ playerTime: Double, _ opponentTime: Double) throws -> Int {
            let before = e.balance
            let outcome = try c.finish(index, playerTime, opponentTime, e)
            RacePay.duel(e, "race-\(op)", outcome, config.races[index], day)
            op += 1
            return e.balance - before
        }
        XCTAssertEqual(try paid(0, 22.0, 22.32), 450 + 300)
        XCTAssertEqual(e.raceRewardsLeft(day), 5)
        XCTAssertEqual(try paid(0, 21.9, 22.32), 100)
        XCTAssertEqual(try paid(0, 22.5, 22.32), 0)
        XCTAssertEqual(e.raceRewardsLeft(day), 4)
        XCTAssertEqual(try paid(1, 34.0, 34.74), 450 + 500)
        XCTAssertEqual(try paid(1, 34.0, 34.74), 150)
        XCTAssertEqual(try paid(0, 22.0, 22.32), 100)
        XCTAssertEqual(try paid(0, 22.0, 22.32), 100)
        XCTAssertEqual(try paid(1, 34.0, 34.74), 150)
        XCTAssertEqual(e.raceRewardsLeft(day), 0)
        XCTAssertEqual(try paid(0, 22.0, 22.32), 0)
        XCTAssertEqual(try paid(2, 34.0, 34.46), 450 + 800)
        XCTAssertEqual(try paid(3, 33.9, 34.17), 450 + 2000)
        XCTAssertEqual(try paid(3, 33.9, 34.17), 0)
        XCTAssertEqual(e.nextRaceReward(day + 1, config.races[3].repeatReward), 300)
    }

    func testAFreeRacePaysItsRewardInsideTheSameDailyLimit() {
        let e = economy()
        let day: Int64 = 20_000
        XCTAssertEqual(RacePay.free(e, "free-1", day), 100)
        XCTAssertEqual(RacePay.free(e, "free-1", day), 0)
        for i in 2...5 { RacePay.free(e, "free-\(i)", day) }
        XCTAssertEqual(e.raceRewardsLeft(day), 0)
        XCTAssertEqual(RacePay.free(e, "free-6", day), 0)
        XCTAssertEqual(RacePay.duel(e, "repeat", won(false, 0, nil, 0.1), config.races[0], day), 0)
        XCTAssertEqual(e.balance, world.economy.startBalance + 5 * 100)
    }

    func testTheCardShowsWhatTheFirstWinPays() {
        let e = economy()
        XCTAssertEqual(config.races.map { RacePay.firstWinTotal(e, $0) }, [750, 950, 1250, 2450])
    }

    func testAFinishedRaceIsPaidOnceEvenFromAFreshCampaign() throws {
        let e = economy()
        let start = e.balance
        XCTAssertNotNil(try Campaign(config).finish(0, 22.0, 22.32, e).win)
        XCTAssertNotNil(try Campaign(config).finish(0, 22.0, 22.32, e).win)
        XCTAssertEqual(e.balance, start + 300)
        XCTAssertTrue(e.grantCar("car", "apex_ultra"))
        XCTAssertFalse(e.grantCar("car", "zephyr_37"))
        XCTAssertFalse(e.grantCar("other", "apex_ultra"))
        XCTAssertFalse(e.owns("zephyr_37"))
    }

    func testTheBonusBelongsToTheRaceNotToTheCall() throws {
        let c = Campaign(config)
        let e = economy()
        let start = e.balance
        _ = try c.finish(0, 22.0, 22.32, e)
        _ = try c.finish(1, 34.0, 34.74, e)
        XCTAssertEqual(e.balance, start + 300 + 500)
        XCTAssertThrowsError(try c.state(9))
    }

    func testTheBossCarStaysInTheGarageAfterTheEconomySave() throws {
        let c = Campaign(config)
        let e = economy()
        for (i, time) in [(0, 22.32), (1, 34.74), (2, 34.46), (3, 34.17)] { _ = try c.finish(i, time - 0.1, time, e) }
        let restored = economy()
        try restored.restore(e.snapshot())
        XCTAssertTrue(restored.owns("horizon_gtx"))
    }

    func testABrokenCampaignSaveIsRefused() throws {
        _ = try savedCampaign("{\"won\":[],\"best\":{},\"carStop\":0}")
        for text in [
            "{\"best\":{},\"carStop\":0}",
            "{\"won\":[],\"carStop\":0}",
            "{\"won\":[],\"best\":{}}",
            "{\"won\":[1],\"best\":{},\"carStop\":0}",
            "{\"won\":[],\"best\":{},\"carStop\":0.5}",
            "{\"won\":[],\"best\":{\"yard\":\"fast\"},\"carStop\":0}",
        ] {
            XCTAssertThrowsError(try savedCampaign(text), text)
        }
    }

    func testACarFileWithoutTheAutomaticTimeIsRefused() throws {
        let text = try SharedData.text("assets/cars/kaze_sx2.json").replacingOccurrences(of: "\"autoShiftTimeS\"", with: "\"autoShiftTime\"")
        XCTAssertThrowsError(try CarLoader.fromJson(text))
    }

    func testTheCarDrivesToTheNextStopOnlyWhenTheMapShowsIt() throws {
        let c = Campaign(config)
        let e = economy()
        XCTAssertEqual(c.carStop, 0)
        XCTAssertEqual(c.targetStop(), 0)
        _ = try c.finish(0, 22.0, 22.32, e)
        XCTAssertEqual(c.carStop, 0)
        XCTAssertEqual(c.targetStop(), 1)
        c.carArrived()
        XCTAssertEqual(c.carStop, 1)
        _ = try c.finish(0, 21.0, 22.32, e)
        XCTAssertEqual(c.targetStop(), 1)
        for (i, time) in [(1, 34.74), (2, 34.46), (3, 34.17)] { _ = try c.finish(i, time - 0.1, time, e) }
        c.carArrived()
        XCTAssertEqual(c.carStop, 3)
        XCTAssertEqual(c.wins, 4)
    }

    func testProgressSurvivesTheSave() throws {
        let c = Campaign(config)
        let e = economy()
        _ = try c.finish(0, 21.93, 22.32, e)
        _ = try c.finish(1, 34.52, 34.74, e)
        c.carArrived()
        let back = try savedCampaign(try CampaignSave.toJson(c.snapshot()))
        XCTAssertEqual(back, c.snapshot())
        let restored = Campaign(config)
        try restored.restore(back)
        XCTAssertEqual(try restored.states(), try c.states())
        XCTAssertEqual(restored.best(0), 21.93)
        XCTAssertEqual(restored.carStop, 2)
    }

    func testASaveFromAnotherCampaignIsReadSafely() throws {
        let c = Campaign(config)
        try c.restore(CampaignSnapshot(won: ["yard", "gone"], best: ["gone": 10.0], carStop: 9))
        XCTAssertEqual(try c.state(0), .won)
        XCTAssertEqual(c.carStop, 1)
        XCTAssertThrowsError(try c.restore(CampaignSnapshot(won: [], best: ["yard": -1.0], carStop: 0)))
        XCTAssertThrowsError(try CampaignLoader.fromJson(world.text.replacingOccurrences(of: "\"ecu\": 0.5", with: "\"ecu\": 1.5")))
        XCTAssertThrowsError(try CampaignLoader.fromJson(world.text.replacingOccurrences(of: "\"distance\": \"half\"", with: "\"distance\": \"quarter\"")))
    }
}
