import GrandGearSim
import XCTest

final class EngineHeatTests: XCTestCase {
    private static let kaze = "kaze_sx2"
    private static let horizon = "horizon_gtx"
    private static let t: Int64 = 1_800_000_000_000
    private static let minute: Int64 = 60_000
    private static let window = 5 * minute
    private static let cooldown = 15 * minute
    private static let day: Int64 = 20_000

    private let kaze = EngineHeatTests.kaze
    private let horizon = EngineHeatTests.horizon
    private let t = EngineHeatTests.t
    private let minute = EngineHeatTests.minute
    private let window = EngineHeatTests.window
    private let cooldown = EngineHeatTests.cooldown
    private let day = EngineHeatTests.day

    private var world: CampaignWorld!

    override func setUpWithError() throws {
        world = try CampaignWorld.load()
    }

    private func heat() -> EngineHeat { EngineHeat(world.full.heat) }

    private func economy() -> Economy { Economy(world.economy) }

    @discardableResult
    private func race(_ h: EngineHeat, _ carId: String, _ startMs: Int64, _ finishMs: Int64) -> EngineState {
        h.won(carId, hotStart: h.state(carId, startMs) == .hot, finishMs)
    }

    func testTheFileHoldsAFiveMinuteWindowAndAFifteenMinuteCooldown() throws {
        XCTAssertEqual(world.full.heat, try HeatConfig(windowMs: window, cooldownMs: cooldown))
    }

    func testAWinOpensASilentWindowAndASecondWinStartedInsideItCools() {
        let h = heat()
        XCTAssertEqual(h.state(kaze, t), .cold)
        XCTAssertFalse(h.needsWarning(kaze, t))
        XCTAssertEqual(race(h, kaze, t - 30_000, t), .hot)
        XCTAssertEqual(h.hotLeftMs(kaze, t + 108_000), 192_000)
        XCTAssertTrue(h.needsWarning(kaze, t + 108_000))
        h.accept(kaze, t + 108_000)
        XCTAssertFalse(h.needsWarning(kaze, t + 108_000))
        XCTAssertEqual(race(h, kaze, t + 108_000, t + 140_000), .cooling)
        XCTAssertEqual(h.coolingLeftMs(kaze, t + 140_000), cooldown)
        XCTAssertEqual(h.coolingLeftMs(kaze, t + 141_000), cooldown - 1_000)
        XCTAssertFalse(h.needsWarning(kaze, t + 141_000))
    }

    func testADefeatAfterRaceKeepsTheWindowWithoutAskingAgain() {
        let h = heat()
        race(h, kaze, t - 30_000, t)
        h.accept(kaze, t + minute)
        XCTAssertEqual(h.state(kaze, t + 2 * minute), .hot)
        XCTAssertFalse(h.needsWarning(kaze, t + 2 * minute))
        XCTAssertEqual(h.hotLeftMs(kaze, t + 2 * minute), 3 * minute)
    }

    func testWaitingOutTheWindowLeavesTheCarCold() {
        let h = heat()
        race(h, kaze, t - 30_000, t)
        XCTAssertEqual(h.state(kaze, t + window - 1), .hot)
        XCTAssertEqual(h.state(kaze, t + window), .cold)
        XCTAssertFalse(h.needsWarning(kaze, t + window))
        XCTAssertEqual(race(h, kaze, t + window, t + window + 30_000), .hot)
        XCTAssertTrue(h.needsWarning(kaze, t + window + 30_000))
        XCTAssertEqual(h.hotLeftMs(kaze, t + window + 30_000), window)
    }

    func testARaceStartedInTheWindowCoolsEvenIfItEndsAfterIt() {
        let h = heat()
        race(h, kaze, t - 30_000, t)
        XCTAssertEqual(race(h, kaze, t + window - 1_000, t + window + 30_000), .cooling)
        XCTAssertEqual(h.coolingLeftMs(kaze, t + window + 30_000), cooldown)
    }

    func testCooldownEndsAndTheNextWinOpensANewWindow() {
        let h = heat()
        race(h, kaze, t - 30_000, t)
        race(h, kaze, t + minute, t + 2 * minute)
        XCTAssertEqual(h.state(kaze, t + 2 * minute + cooldown - 1), .cooling)
        XCTAssertEqual(h.state(kaze, t + 2 * minute + cooldown), .cold)
        XCTAssertEqual(race(h, kaze, t + 2 * minute + cooldown, t + 3 * minute + cooldown), .hot)
    }

    func testAWinWhileCoolingChangesNothing() {
        let h = heat()
        race(h, kaze, t - 30_000, t)
        race(h, kaze, t + minute, t + 2 * minute)
        let before = h.snapshot()
        XCTAssertEqual(h.won(kaze, hotStart: false, t + 3 * minute), .cooling)
        XCTAssertEqual(h.won(kaze, hotStart: true, t + 3 * minute), .cooling)
        XCTAssertEqual(h.snapshot(), before)
    }

    func testEachCarHasItsOwnEngine() {
        let h = heat()
        race(h, kaze, t - 30_000, t)
        race(h, kaze, t + minute, t + 2 * minute)
        XCTAssertEqual(h.state(kaze, t + 3 * minute), .cooling)
        XCTAssertEqual(h.state(horizon, t + 3 * minute), .cold)
        XCTAssertEqual(race(h, horizon, t + 3 * minute, t + 4 * minute), .hot)
        XCTAssertEqual(h.state(kaze, t + 4 * minute), .cooling)
    }

    func testAClockMovedBackNeverShowsMoreThanTheFullTimeAndTheCountRestarts() {
        let h = heat()
        race(h, kaze, t - 30_000, t)
        race(h, horizon, t - 30_000, t)
        race(h, horizon, t + minute, t + 2 * minute)
        let back = t - 60 * minute
        XCTAssertEqual(h.hotLeftMs(kaze, back), window)
        XCTAssertEqual(h.coolingLeftMs(horizon, back), cooldown)
        h.tick(back)
        XCTAssertEqual(h.hotLeftMs(kaze, back + minute), window - minute)
        XCTAssertEqual(h.coolingLeftMs(horizon, back + minute), cooldown - minute)
        XCTAssertEqual(h.state(horizon, back + cooldown), .cold)
    }

    func testTimePassingAloneNeverChangesTheSave() {
        let h = heat()
        race(h, kaze, t - 30_000, t)
        race(h, horizon, t - 30_000, t)
        race(h, horizon, t + minute, t + 2 * minute)
        let before = h.snapshot()
        for now in [t + 2 * minute, t + window, t + 2 * minute + cooldown, t + 1_000 * minute] {
            h.tick(now)
            XCTAssertEqual(h.snapshot(), before)
        }
        XCTAssertEqual(h.state(kaze, t + 1_000 * minute), .cold)
        XCTAssertEqual(h.state(horizon, t + 1_000 * minute), .cold)
    }

    func testAClockMovedForwardAndBackDoesNotSkipTheCooldown() {
        let h = heat()
        race(h, kaze, t - 30_000, t)
        race(h, kaze, t + minute, t + 2 * minute)
        h.tick(t + 60 * minute)
        XCTAssertEqual(h.state(kaze, t + 60 * minute), .cold)
        h.tick(t + 3 * minute)
        XCTAssertEqual(h.coolingLeftMs(kaze, t + 3 * minute), cooldown - minute)
    }

    private final class Table {
        let campaign: Campaign
        let economy: Economy
        private var op = 0

        init(_ campaign: Campaign, _ economy: Economy) {
            self.campaign = campaign
            self.economy = economy
        }

        @discardableResult
        func race(_ index: Int, _ carId: String, _ startMs: Int64, _ finishMs: Int64, won: Bool = true) throws -> (CampaignOutcome, Int) {
            let before = economy.balance
            let outcome = try campaign.finish(index, won ? 20.0 : 50.0, 40.0, economy, carId, startMs, finishMs)
            RacePay.duel(economy, "race-\(op)", outcome, campaign.config.races[index], EngineHeatTests.day)
            op += 1
            return (outcome, economy.balance - before)
        }

        func cooling() throws -> Int64 {
            let t = EngineHeatTests.t
            let minute = EngineHeatTests.minute
            try race(0, EngineHeatTests.kaze, t - 30 * minute, t - 29 * minute)
            try race(0, EngineHeatTests.kaze, t - 30_000, t)
            try race(0, EngineHeatTests.kaze, t + minute, t + 2 * minute)
            return t + 2 * minute + EngineHeatTests.cooldown
        }
    }

    private func table() -> Table { Table(Campaign(world.full), economy()) }

    func testFirstWinsNeverHeatTheEngineOrAskForAWarning() throws {
        let tb = table()
        XCTAssertEqual(try tb.race(0, kaze, t - 30_000, t).1, 450 + 300)
        XCTAssertEqual(tb.campaign.heat.state(kaze, t), .cold)
        XCTAssertFalse(try tb.campaign.needsWarning(1, carId: kaze, nowMs: t + minute))
        XCTAssertEqual(try tb.race(1, kaze, t + minute, t + 2 * minute).1, 450 + 500)
        XCTAssertEqual(tb.campaign.heat.state(kaze, t + 2 * minute), .cold)
        XCTAssertTrue(tb.campaign.snapshot().heat.isEmpty)
    }

    func testARepeatWinOpensTheWindowAndOnlyARepeatRaceWarns() throws {
        let tb = table()
        try tb.race(0, kaze, t - 30 * minute, t - 29 * minute)
        XCTAssertEqual(try tb.race(0, kaze, t - 30_000, t).1, 100)
        XCTAssertEqual(tb.campaign.heat.hotLeftMs(kaze, t), window)
        XCTAssertEqual(tb.campaign.heat.state(kaze, t + window), .cold)
        XCTAssertTrue(try tb.campaign.needsWarning(0, carId: kaze, nowMs: t + minute))
        XCTAssertFalse(try tb.campaign.needsWarning(1, carId: kaze, nowMs: t + minute))
        XCTAssertFalse(try tb.campaign.needsWarning(2, carId: kaze, nowMs: t + minute))
        XCTAssertEqual(try tb.race(1, kaze, t + minute, t + 2 * minute).1, 450 + 500)
        XCTAssertEqual(tb.campaign.heat.hotLeftMs(kaze, t + 2 * minute), 3 * minute)
        XCTAssertEqual(try tb.campaign.unpaidLeftMs(0, carId: kaze, nowMs: t + 2 * minute), 0)
    }

    func testARepeatWinStartedInTheWindowIsPaidAndStartsTheCooldown() throws {
        let tb = table()
        try tb.race(0, kaze, t - 30 * minute, t - 29 * minute)
        try tb.race(0, kaze, t - 30_000, t)
        tb.campaign.heat.accept(kaze, t + minute)
        XCTAssertFalse(try tb.campaign.needsWarning(0, carId: kaze, nowMs: t + minute))
        let (lost, nothing) = try tb.race(0, kaze, t + minute, t + 2 * minute, won: false)
        XCTAssertNil(lost.win)
        XCTAssertNotEqual(lost, .locked)
        XCTAssertEqual(nothing, 0)
        XCTAssertEqual(tb.campaign.heat.hotLeftMs(kaze, t + 2 * minute), 3 * minute)
        let (outcome, paid) = try tb.race(0, kaze, t + 2 * minute, t + 3 * minute)
        XCTAssertEqual(outcome, won(false, 0, nil, 20.0))
        XCTAssertEqual(paid, 100)
        XCTAssertEqual(tb.campaign.heat.coolingLeftMs(kaze, t + 3 * minute), cooldown)
        XCTAssertEqual(try tb.campaign.unpaidLeftMs(0, carId: kaze, nowMs: t + 3 * minute), cooldown)
        XCTAssertEqual(try tb.campaign.unpaidLeftMs(1, carId: kaze, nowMs: t + 3 * minute), 0)
    }

    func testARepeatWinAfterTheWindowOpensANewWindowWithoutCooling() throws {
        let tb = table()
        try tb.race(0, kaze, t - 30 * minute, t - 29 * minute)
        try tb.race(0, kaze, t - 30_000, t)
        XCTAssertFalse(try tb.campaign.needsWarning(0, carId: kaze, nowMs: t + window))
        XCTAssertEqual(try tb.race(0, kaze, t + window, t + window + 30_000).1, 100)
        XCTAssertEqual(tb.campaign.heat.state(kaze, t + window + 30_000), .hot)
        XCTAssertEqual(tb.campaign.heat.coolingLeftMs(kaze, t + window + 30_000), 0)
    }

    func testACoolingCarStillRacesButARepeatWinPaysNothingAndSparesTheDailyLimit() throws {
        let tb = table()
        let coolUntil = try tb.cooling()
        XCTAssertEqual(tb.economy.raceRewardsLeft(day), 3)
        let heatBefore = tb.campaign.snapshot().heat
        let (outcome, paid) = try tb.race(0, kaze, t + 10 * minute, t + 11 * minute)
        XCTAssertEqual(outcome, won(false, 0, nil, 20.0, unpaid: true))
        XCTAssertEqual(paid, 0)
        XCTAssertEqual(tb.economy.raceRewardsLeft(day), 3)
        XCTAssertEqual(tb.campaign.snapshot().heat, heatBefore)
        XCTAssertEqual(tb.campaign.heat.coolingLeftMs(kaze, t + 11 * minute), coolUntil - t - 11 * minute)
        XCTAssertEqual(RacePay.free(tb.economy, "free", day), 100)
        XCTAssertEqual(tb.economy.raceRewardsLeft(day), 2)
    }

    func testADefeatOrATieOnACoolingCarChangesNothing() throws {
        let tb = table()
        let coolUntil = try tb.cooling()
        let heatBefore = tb.campaign.snapshot().heat
        let (lost, paid) = try tb.race(0, kaze, t + 10 * minute, t + 11 * minute, won: false)
        XCTAssertEqual(lost, .lost(marginS: -10.0))
        XCTAssertEqual(paid, 0)
        XCTAssertEqual(try tb.campaign.finish(0, 40.0, 40.0, tb.economy, kaze, t + 11 * minute, t + 12 * minute), .lost(marginS: 0.0))
        XCTAssertEqual(tb.campaign.snapshot().heat, heatBefore)
        XCTAssertEqual(tb.economy.raceRewardsLeft(day), 3)
        XCTAssertEqual(tb.campaign.heat.coolingLeftMs(kaze, t + 12 * minute), coolUntil - t - 12 * minute)
    }

    func testAWinOnACoolingCarStaysUnpaidOnceTheDailyLimitIsSpent() throws {
        let tb = table()
        _ = try tb.cooling()
        for i in 1...3 { XCTAssertEqual(RacePay.free(tb.economy, "free-\(i)", day), 100) }
        XCTAssertEqual(tb.economy.raceRewardsLeft(day), 0)
        let (outcome, paid) = try tb.race(0, kaze, t + 10 * minute, t + 11 * minute)
        XCTAssertEqual(outcome, won(false, 0, nil, 20.0, unpaid: true))
        XCTAssertEqual(paid, 0)
        XCTAssertEqual(tb.economy.raceRewardsLeft(day), 0)
    }

    func testAnUnpaidWinStillSetsTheBestTime() throws {
        let tb = table()
        _ = try tb.cooling()
        XCTAssertEqual(tb.campaign.best(0), 20.0)
        let outcome = try tb.campaign.finish(0, 19.5, 40.0, tb.economy, kaze, t + 10 * minute, t + 11 * minute)
        XCTAssertEqual(outcome.win?.unpaid, true)
        XCTAssertEqual(tb.campaign.best(0), 19.5)
    }

    func testAFirstWinOnACoolingCarIsPaidInFullAndLeavesTheCooldownAlone() throws {
        let tb = table()
        let coolUntil = try tb.cooling()
        let heatBefore = tb.campaign.snapshot().heat
        XCTAssertFalse(try tb.campaign.needsWarning(1, carId: kaze, nowMs: t + 10 * minute))
        let (outcome, paid) = try tb.race(1, kaze, t + 10 * minute, t + 11 * minute)
        XCTAssertEqual(outcome, won(true, 500, nil, 20.0))
        XCTAssertEqual(paid, 450 + 500)
        XCTAssertEqual(tb.campaign.snapshot().heat, heatBefore)
        XCTAssertEqual(tb.campaign.heat.coolingLeftMs(kaze, t + 11 * minute), coolUntil - t - 11 * minute)
        XCTAssertEqual(try tb.race(3, kaze, t + 11 * minute, t + 12 * minute).0, .locked)
    }

    func testARaceStartedWhileCoolingIsUnpaidEvenIfTheCooldownEndsBeforeTheFinish() throws {
        let tb = table()
        let coolUntil = try tb.cooling()
        let (outcome, paid) = try tb.race(0, kaze, coolUntil - 1_000, coolUntil + 30_000)
        XCTAssertEqual(outcome.win?.unpaid, true)
        XCTAssertEqual(paid, 0)
        XCTAssertEqual(tb.campaign.heat.state(kaze, coolUntil + 30_000), .cold)
        XCTAssertEqual(try tb.race(0, kaze, coolUntil + 30_000, coolUntil + minute).1, 100)
        XCTAssertEqual(tb.campaign.heat.state(kaze, coolUntil + minute), .hot)
    }

    func testAnotherCarIsPaidWhileTheFirstOneCools() throws {
        let tb = table()
        _ = try tb.cooling()
        let (outcome, paid) = try tb.race(0, horizon, t + 10 * minute, t + 11 * minute)
        XCTAssertEqual(outcome, won(false, 0, nil, 20.0))
        XCTAssertEqual(paid, 100)
        XCTAssertEqual(tb.campaign.heat.state(horizon, t + 11 * minute), .hot)
        XCTAssertEqual(tb.campaign.heat.state(kaze, t + 11 * minute), .cooling)
    }

    func testASaveMadeWhileTheOldLockWasOnOpensTheRaceWithTheSameCountdown() throws {
        let old = "{\"won\":[\"yard\",\"docks\"],\"best\":{\"yard\":21.5},\"carStop\":2,\"heat\":{\"kaze_sx2\":{\"hotUntil\":0,\"coolUntil\":\(t + cooldown),\"warned\":false}}}"
        let c = Campaign(world.full)
        try c.restore(try savedCampaign(old))
        let e = economy()
        XCTAssertEqual(try c.unpaidLeftMs(0, carId: kaze, nowMs: t + minute), cooldown - minute)
        XCTAssertEqual(try c.unpaidLeftMs(2, carId: kaze, nowMs: t + minute), 0)
        let repeated = try c.finish(0, 20.0, 40.0, e, kaze, t + minute, t + 2 * minute)
        XCTAssertEqual(repeated.win?.unpaid, true)
        XCTAssertEqual(try c.finish(2, 20.0, 40.0, e, kaze, t + 2 * minute, t + 3 * minute), won(true, 800, nil, 20.0))
        XCTAssertEqual(c.heat.coolingLeftMs(kaze, t + 3 * minute), cooldown - 3 * minute)
    }

    func testTheHeatSurvivesTheCampaignSaveAndAnOldSaveIsCold() throws {
        let c = Campaign(world.full)
        _ = try c.finish(0, 21.93, 22.32, economy())
        race(c.heat, kaze, t - 30_000, t)
        c.heat.accept(kaze, t + minute)
        race(c.heat, horizon, t - 30_000, t)
        race(c.heat, horizon, t + minute, t + 2 * minute)
        let back = try savedCampaign(try CampaignSave.toJson(c.snapshot()))
        XCTAssertEqual(back, c.snapshot())
        let taken = c.snapshot()
        c.heat.won("zephyr_37", hotStart: false, t)
        XCTAssertNil(taken.heat["zephyr_37"])
        let restored = Campaign(world.full)
        try restored.restore(back)
        XCTAssertEqual(restored.heat.state(kaze, t + 2 * minute), .hot)
        XCTAssertFalse(restored.heat.needsWarning(kaze, t + 2 * minute))
        XCTAssertEqual(restored.heat.coolingLeftMs(horizon, t + 3 * minute), cooldown - minute)
        let old = try savedCampaign("{\"won\":[\"yard\"],\"best\":{},\"carStop\":0}")
        XCTAssertTrue(old.heat.isEmpty)
        try restored.restore(old)
        XCTAssertEqual(restored.heat.state(kaze, t + 2 * minute), .cold)
        XCTAssertEqual(restored.heat.state(horizon, t + 3 * minute), .cold)
    }

    func testABrokenHeatSaveIsRefused() {
        let bad = [
            "{\"kaze_sx2\":{\"hotUntil\":-1,\"coolUntil\":0,\"warned\":false}}",
            "{\"kaze_sx2\":{\"hotUntil\":1.5,\"coolUntil\":0,\"warned\":false}}",
            "{\"kaze_sx2\":{\"hotUntil\":0,\"coolUntil\":0}}",
            "{\"kaze_sx2\":7}",
            "[]",
            "{\"kaze_sx2\":{\"hotUntil\":\"5\",\"coolUntil\":0,\"warned\":false}}",
            "{\"kaze_sx2\":{\"hotUntil\":0,\"coolUntil\":0,\"warned\":\"false\"}}",
            "{\"kaze_sx2\":{\"coolUntil\":0,\"warned\":false}}",
            "{\"a\\\"b\":{\"hotUntil\":0,\"coolUntil\":0,\"warned\":false}}",
            "{\"a\\\\b\":{\"hotUntil\":0,\"coolUntil\":0,\"warned\":false}}",
        ]
        for heat in bad {
            XCTAssertThrowsError(try savedCampaign("{\"won\":[],\"best\":{},\"carStop\":0,\"heat\":\(heat)}"), heat)
        }
    }

    func testBadHeatNumbersInTheFileAreRefused() {
        let good = "\"heat\": { \"windowMinutes\": 5, \"cooldownMinutes\": 15 }"
        XCTAssertTrue(world.text.contains(good))
        for heat in [
            "\"heat\": { \"windowMinutes\": -5, \"cooldownMinutes\": 15 }", "\"heat\": { \"windowMinutes\": 5, \"cooldownMinutes\": 1.5 }",
            "\"heat\": { \"cooldownMinutes\": 15 }", "\"cold\": {}",
        ] {
            XCTAssertThrowsError(try CampaignLoader.fromJson(world.text.replacingOccurrences(of: good, with: heat)), heat)
        }
    }
}
