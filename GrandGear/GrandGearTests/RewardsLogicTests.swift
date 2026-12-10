@testable import GrandGear
import GrandGearSim
import XCTest

final class TestWorld {
    static let startMs: Int64 = 1_794_000_000_000
    static let hourMs: Int64 = 3_600_000

    var elapsed: Int64 = 0
    var wall = TestWorld.startMs
    let store: UserDefaults

    init() {
        let name = "grand-gear-test-\(UUID().uuidString)"
        store = UserDefaults(suiteName: name) ?? .standard
        store.removePersistentDomain(forName: name)
    }

    func time() -> GameTime {
        GameTime(elapsedMs: { self.elapsed }, wallMs: { self.wall })
    }

    func wallet(_ data: GameData, seed: Int64 = 7, newGame: Onboarding = .told) -> Wallet {
        Wallet(config: data.economy, campaign: data.campaign, works: data.works, achievements: data.achievements, time: time(), store: store, seed: seed, newGame: newGame)
    }

    func pass(_ ms: Int64) {
        elapsed += ms
        wall += ms
    }
}

final class RewardsLogicTests: XCTestCase {
    private let gear = "final_drive_gear"

    private func data(_ language: String) throws -> GameData {
        try GameData.load(preferredLanguages: [language])
    }

    func testGameTimeFollowsTheMonotonicClockNotTheDeviceDate() {
        let world = TestWorld()
        let time = world.time()
        XCTAssertEqual(time.nowMs(), TestWorld.startMs)
        world.elapsed += 5000
        world.wall += 86_400_000
        XCTAssertEqual(time.nowMs(), TestWorld.startMs + 5000)
        world.wall -= 2 * 86_400_000
        XCTAssertEqual(time.nowMs(), TestWorld.startMs + 5000)
    }

    func testGameTimeTakesTheDeviceClockAgainAfterARestartOfTheDevice() {
        let world = TestWorld()
        world.elapsed = 900_000
        let time = world.time()
        world.elapsed = 100
        world.wall += 7000
        XCTAssertEqual(time.nowMs(), TestWorld.startMs + 7000)
        world.elapsed = 350
        XCTAssertEqual(time.nowMs(), TestWorld.startMs + 7250)
    }

    func testTheSaveKeepsTheAndroidLayout() throws {
        let data = try data("en")
        let wallet = TestWorld().wallet(data)
        _ = wallet.finishRace()
        let state = SaveState(opSeq: 2, economy: wallet.economy.snapshot())
        let text = try GameSave.encode(state)
        XCTAssertTrue(text.hasPrefix("{\"version\":1,\"opSeq\":2,\"economy\":{\"balance\":1100,"), text)
        XCTAssertTrue(text.hasSuffix(",\"cars\":{}}"), text)
        XCTAssertEqual(try GameSave.decode(text), state)
    }

    func testASaveWrittenByAndroidIsReadAndItsOtherSectionsAreSkipped() throws {
        let data = try data("en")
        let wallet = TestWorld().wallet(data)
        _ = wallet.buy(wallet.nextOp("buy"), carId: "kaze_sx2", partId: "ecu_connector")
        let economy = try EconomySave.toJson(wallet.economy.snapshot())
        let android = "{\"version\":1,\"opSeq\":41,\"economy\":\(economy),\"cars\":{\"kaze_sx2\":{\"flash\":0.5,\"fuel\":[1.0],\"ignition\":[2.0],"
            + "\"suspension\":[1.0,2.0,3.0],\"gear\":0.3}},\"campaign\":{\"won\":[\"yard\"],\"best\":{},\"carStop\":1,\"heat\":{}},\"onboarding\":{\"step\":\"rematch\",\"marks\":[\"docks_scene\"]},\"achievements\":{\"counts\":{\"lights\":3},\"done\":[\"rematch\"]},\"future\":{}}"
        let state = try GameSave.decode(android)
        XCTAssertEqual(state.opSeq, 41)
        XCTAssertEqual(state.economy.balance, 250)
        XCTAssertEqual(state.economy, wallet.economy.snapshot())
        XCTAssertEqual(state.campaign?.won, ["yard"])
        XCTAssertEqual(state.campaign?.carStop, 1)
        XCTAssertEqual(state.onboarding, Onboarding(step: .rematch, marks: [.docksScene]))
        XCTAssertEqual(state.achievements, AchievementState(counts: [.lights: 3], done: [.rematch]))
    }

    func testABadSaveIsRefusedWithItsReason() {
        let cases = [
            "[]": "save: the root must be an object",
            "{\"opSeq\":1}": "save: version is missing",
            "{\"version\":2,\"opSeq\":1}": "save: unknown version 2.0",
            "{\"version\":1}": "save: opSeq is missing",
            "{\"version\":1,\"opSeq\":-1}": "save: bad opSeq",
            "{\"version\":1,\"opSeq\":1.5}": "save: bad opSeq",
            "{\"version\":1,\"opSeq\":1}": "save: economy is missing",
        ]
        for (text, reason) in cases {
            XCTAssertThrowsError(try GameSave.decode(text), text) { XCTAssertEqual("\($0)", reason) }
        }
        XCTAssertThrowsError(try GameSave.decode("{\"version\":1,"))
    }

    func testEverythingEarnedIsThereAfterTheAppIsClosedAndOpenedAgain() throws {
        let data = try data("en")
        let world = TestWorld()
        var wallet = world.wallet(data)
        XCTAssertEqual(wallet.buy(wallet.nextOp("buy"), carId: "kaze_sx2", partId: "ecu_connector"), .bought(partId: "ecu_connector", price: 750))
        let pay = wallet.finishRace()
        XCTAssertEqual(pay.reward, 100)
        XCTAssertEqual(pay.box, .placed(slot: 0))
        let claimed = wallet.claimDaily()
        let before = wallet.economy.snapshot()

        world.pass(20 * 60_000)
        wallet = world.wallet(data, seed: 99)
        XCTAssertEqual(wallet.economy.snapshot(), before)
        XCTAssertEqual(wallet.balance, 350)
        XCTAssertEqual(wallet.economy.count("ecu_connector", .common), 1)
        XCTAssertEqual(wallet.raceRewardsLeft, 4)
        XCTAssertTrue(wallet.economy.claimedDaily(wallet.today))
        XCTAssertEqual(wallet.economy.boxPhase(0, wallet.now), .opening)
        XCTAssertEqual(wallet.economy.boxLeftMs(0, wallet.now), 40 * 60_000)
        XCTAssertEqual(wallet.nextOp("probe"), "probe-4")
        XCTAssertEqual(wallet.claimDaily(), .alreadyToday)
        XCTAssertNotEqual(claimed, .alreadyToday)
        XCTAssertNil(world.store.string(forKey: Wallet.rejectedKey))
    }

    func testEverySpoiltSaveIsKeptAndALaterOneDoesNotReplaceAnEarlierOne() throws {
        let data = try data("en")
        let world = TestWorld()
        let spoilt = ["not json", "{\"version\":7,\"opSeq\":0,\"economy\":{}}", "{\"version\":1"]
        for text in spoilt {
            world.store.set(text, forKey: Wallet.saveKey)
            XCTAssertEqual(world.wallet(data).balance, 1000, text)
        }
        XCTAssertEqual(world.store.string(forKey: Wallet.rejectedKey), spoilt[0])
        XCTAssertEqual(world.store.string(forKey: "\(Wallet.rejectedKey)-1"), spoilt[1])
        XCTAssertEqual(world.store.string(forKey: "\(Wallet.rejectedKey)-2"), spoilt[2])
        XCTAssertNil(world.store.string(forKey: "\(Wallet.rejectedKey)-3"))
    }

    func testASpoiltSaveStartsANewGameAndIsSetAside() throws {
        let data = try data("en")
        for spoilt in ["{\"version\":1,\"opSeq\":3,\"economy\":{\"balance\":-5}}", "not json", "{\"version\":7,\"opSeq\":0,\"economy\":{}}"] {
            let world = TestWorld()
            world.store.set(spoilt, forKey: Wallet.saveKey)
            let wallet = world.wallet(data)
            XCTAssertEqual(wallet.balance, 1000, spoilt)
            XCTAssertEqual(world.store.string(forKey: Wallet.rejectedKey), spoilt)
            XCTAssertEqual(wallet.finishRace().reward, 100)
            XCTAssertEqual(try GameSave.decode(try XCTUnwrap(world.store.string(forKey: Wallet.saveKey))).economy.balance, 1100)
        }
    }

    func testTheBronzeBoxOpensAfterAnHourEvenIfTheAppWasClosed() throws {
        let data = try data("ru")
        let words = RewardTexts(texts: data.texts, config: data.economy)
        let world = TestWorld()
        var wallet = world.wallet(data)
        XCTAssertEqual(words.outlook(wallet.economy.raceBoxOutlook(wallet.today)), "первый заезд")
        let first = wallet.finishRace()
        XCTAssertEqual(words.raceBox(first.box), "Бронзовый бокс")
        XCTAssertEqual(words.outlook(wallet.economy.raceBoxOutlook(wallet.today)), "снова завтра")
        let second = wallet.finishRace()
        XCTAssertEqual(second.box, .alreadyToday)
        XCTAssertEqual(words.raceBox(second.box), "")
        XCTAssertEqual(wallet.openBox(0), .notReady)

        world.pass(TestWorld.hourMs)
        wallet = world.wallet(data)
        XCTAssertEqual(wallet.economy.boxPhase(0, wallet.now), .ready)
        let balance = wallet.balance
        guard case .opened(let kind, let given, let stockCredits) = wallet.openBox(0) else { return XCTFail("the box did not open") }
        XCTAssertEqual(kind, .bronze)
        XCTAssertTrue((100...200).contains(given.credits))
        XCTAssertEqual(given.shards.count, 1)
        XCTAssertEqual(wallet.balance, balance + given.credits)
        XCTAssertEqual(wallet.economy.shards(given.shards[0]), 1)
        XCTAssertNil(wallet.economy.box(0))
        XCTAssertEqual(words.revealTitle(kind), "БРОНЗОВЫЙ БОКС")
        XCTAssertEqual(
            words.reveal(given, stockCredits: stockCredits),
            ["+\(given.credits) кредитов", "Фрагмент: \(words.part(given.shards[0]))"]
        )
        XCTAssertEqual(try GameSave.decode(try XCTUnwrap(world.store.string(forKey: Wallet.saveKey))).economy, wallet.economy.snapshot())
    }

    func testTheDailyEntryGivesOneRewardADayAndWalksTheWeek() throws {
        let data = try data("ru")
        let words = RewardTexts(texts: data.texts, config: data.economy)
        let world = TestWorld()
        let wallet = world.wallet(data)
        XCTAssertEqual(Streak(economy: wallet.economy, claimedNow: false), Streak(economy: wallet.economy, claimedNow: true))
        var lines: [String] = []
        for day in 1...7 {
            XCTAssertFalse(wallet.economy.claimedDaily(wallet.today))
            let before = Streak(economy: wallet.economy, claimedNow: false)
            XCTAssertEqual(before.inWeek, day - 1)
            XCTAssertEqual(before.week, 0)
            let result = wallet.claimDaily()
            lines.append(words.daily(result))
            if case .shard(let partId) = result { XCTAssertEqual(lines[day - 1], "Получен фрагмент: \(words.part(partId))") }
            XCTAssertEqual(wallet.claimDaily(), .alreadyToday)
            XCTAssertEqual(words.daily(.alreadyToday), "")
            let after = Streak(economy: wallet.economy, claimedNow: true)
            XCTAssertEqual(after.inWeek, day)
            XCTAssertEqual(after.week, 0)
            world.pass(Days.dayMs)
        }
        XCTAssertTrue(lines[4].hasPrefix("Получено: "), lines[4])
        XCTAssertTrue(lines[4].hasSuffix(" (серая)"), lines[4])
        XCTAssertEqual(lines[5], "Получен бокс")
        XCTAssertEqual(lines[6].components(separatedBy: "(серая)").count, 3, lines[6])
        XCTAssertEqual(wallet.economy.boxPhase(0, wallet.now), .ready)
        XCTAssertEqual(wallet.economy.box(0)?.kind, .silver)
        let next = Streak(economy: wallet.economy, claimedNow: false)
        XCTAssertEqual(next.inWeek, 0)
        XCTAssertEqual(next.week, 1)
        XCTAssertEqual(data.economy.daily.map { words.dayCaption($0, week: 0) }, ["Фрагмент", "Фрагмент", "Фрагмент", "Фрагмент", "Деталь", "Бокс", "Деталей: 2"])
        XCTAssertEqual(words.dayCaption(.weekEnd, week: 1), "Синяя")
    }

    func testAFullStockTurnsADailyPartIntoCredits() throws {
        let data = try data("en")
        let words = RewardTexts(texts: data.texts, config: data.economy)
        XCTAssertEqual(words.daily(.parts(parts: [], credits: 1100)), "Stock is full: +1100 credits instead of the part")
        XCTAssertEqual(
            words.daily(.parts(parts: [DailyGift(partId: gear, tier: .rare)], credits: 750)),
            "Received: Final Drive Gear (blue). Stock is full: +750 credits instead of the part"
        )
        XCTAssertEqual(words.daily(.box(grant: .queued)), "Silver box waits for a free slot")
    }

    func testTheOddsWindowTellsWhatEveryBoxHolds() throws {
        let russian = try data("ru")
        let english = try data("en")
        let ru = RewardTexts(texts: russian.texts, config: russian.economy)
        let en = RewardTexts(texts: english.texts, config: english.economy)
        XCTAssertEqual(ru.oddsHead(.bronze), "Первый заезд дня. Открывается 1 ч")
        XCTAssertEqual(ru.oddsAlways(.bronze), "Всегда: кредитов: 100-200, фрагментов: 1")
        XCTAssertEqual(ru.oddsBonus(.bronze), "Наград с шансом нет")
        XCTAssertEqual(ru.oddsHead(.silver), "6-й день входа. Открывается 3 ч")
        XCTAssertEqual(ru.oddsAlways(.silver), "Всегда: фрагментов: 2, расходников: 1")
        XCTAssertEqual(ru.oddsBonus(.silver), "Шанс 20 %: ещё одна деталь (серая)")
        XCTAssertEqual(ru.oddsAlways(.gold), "Всегда: серых деталей: 1, расходников: 1")
        XCTAssertEqual(ru.oddsBonus(.gold), "Шанс 25 %: ещё одна деталь (синяя)")
        XCTAssertEqual(en.oddsHead(.gold), "Beating a boss (later). Opens in 8 h")
        XCTAssertEqual(en.oddsAlways(.bronze), "Always: 100-200 credits, shards: 1")
        XCTAssertEqual(en.oddsBonus(.silver), "Chance 20 %: one more part (grey)")
        XCTAssertEqual(en.revealTitle(.silver), "SILVER BOX")
    }

    func testThreeShardsOfOneKindMakeAGreyPart() throws {
        let data = try data("en")
        let world = TestWorld()
        let wallet = world.wallet(data)
        XCTAssertTrue(wallet.economy.addShard("s1", gear))
        XCTAssertTrue(wallet.economy.addShard("s2", gear))
        XCTAssertEqual(wallet.assemble(gear), .notEnoughShards(have: 2))
        XCTAssertTrue(wallet.economy.addShard("s3", gear))
        XCTAssertEqual(wallet.assemble(gear), .assembled(partId: gear, shardsLeft: 0))
        XCTAssertEqual(wallet.economy.count(gear, .common), 1)
        XCTAssertEqual(world.wallet(data).economy.count(gear, .common), 1)
    }

    private func mergeGame(_ world: TestWorld, _ data: GameData, seed: Int64) throws -> MergeGame {
        let wallet = world.wallet(data)
        for n in 0..<5 { XCTAssertTrue(wallet.economy.addPart("gift-\(n)", gear, .common)) }
        let part = try XCTUnwrap(data.economy.parts.first { $0.id == gear })
        return MergeGame(wallet: wallet, part: part, tier: .common, seed: seed)
    }

    func testAMergeThatIsNotStoppedMissesKeepsThePartsAndWaitsHalfAnHour() throws {
        let data = try data("ru")
        let words = RewardTexts(texts: data.texts, config: data.economy)
        let world = TestWorld()
        let game = try mergeGame(world, data, seed: 3)
        XCTAssertEqual(words.mergeGoal(gear, .common), "Шестерня главной пары: 5 (серая) > 1 (синяя)")
        XCTAssertFalse(game.sweeping)
        game.advance(1)
        XCTAssertEqual(game.position, game.run.position)
        XCTAssertEqual(game.run.steps, 0)
        XCTAssertTrue(game.start())
        XCTAssertTrue(game.sweeping)
        for _ in 0..<40 where game.result == nil { game.advance(0.05) }
        XCTAssertEqual(game.zone, .miss)
        XCTAssertEqual(game.run.steps, data.economy.merge.sweepSteps)
        let economy = game.wallet.economy
        XCTAssertEqual(game.result, .missed(readyAtMs: TestWorld.startMs + 30 * 60_000))
        XCTAssertEqual(economy.count(gear, .common), 5)
        XCTAssertEqual(economy.count(gear, .rare), 0)
        XCTAssertFalse(economy.canMerge(gear, .common, game.wallet.now))
        XCTAssertEqual(words.mergeResult(try XCTUnwrap(game.result)).text, "Мимо: детали остались. Следующая попытка через 30 мин")
        XCTAssertFalse(game.start())
        world.pass(10 * 60_000)
        let later = world.wallet(data)
        XCTAssertEqual(later.economy.mergeCooldownLeftMs(later.now), 20 * 60_000)
        world.pass(20 * 60_000)
        XCTAssertTrue(later.economy.canMerge(gear, .common, later.now))
    }

    func testAMergeStoppedInAZoneGivesTheNextRarityAndReturnsParts() throws {
        let data = try data("en")
        let words = RewardTexts(texts: data.texts, config: data.economy)
        for seed in [1, 2, 3, 4, 5, 6, 7, 8] as [Int64] {
            let game = try mergeGame(TestWorld(), data, seed: seed)
            XCTAssertTrue(game.start())
            while game.run.zone == .miss && !game.run.finished { game.advance(Sim.dt) }
            let aimed = game.run.zone
            XCTAssertNotEqual(aimed, .miss)
            game.stop()
            game.advance(Sim.dt)
            let refund = data.economy.merge.refund(aimed)
            XCTAssertEqual(game.zone, aimed)
            XCTAssertEqual(game.result, .merged(partId: gear, tier: .rare, refunded: refund))
            XCTAssertEqual(game.wallet.economy.count(gear, .common), refund)
            XCTAssertEqual(game.wallet.economy.count(gear, .rare), 1)
            let lines = words.mergeResult(try XCTUnwrap(game.result))
            XCTAssertEqual(lines.text, "Merged: 1 blue part")
            XCTAssertEqual(lines.refund, refund > 0 ? "Parts returned to the stock: \(refund)" : "")
            game.advance(1)
            XCTAssertEqual(game.wallet.economy.count(gear, .rare), 1)
        }
    }

    func testTheLegendNamesWhatEveryZoneGives() throws {
        let data = try data("ru")
        let words = RewardTexts(texts: data.texts, config: data.economy)
        XCTAssertEqual(
            [MergeZone.green, .blue, .purple, .miss].map(words.mergeLegend),
            ["ЗЕЛЁНАЯ: слияние", "СИНЯЯ: вернётся 1", "СИРЕНЕВАЯ: вернётся 2", "МИМО: ждать 30 мин"]
        )
    }
}
