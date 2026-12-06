import GrandGearSim
import XCTest

final class BoxesTests: XCTestCase {
    private let hourMs = EconomyData.hourMs
    private let nowMs = EconomyData.nowMs
    private let today = EconomyData.today
    private let boxSeedStep: Int64 = 0x2545_F491_4F6C_DD1D

    private func ids() throws -> [String] {
        try EconomyData.config().dropParts.map { $0.id }
    }

    private func roll(_ config: EconomyConfig, _ kind: BoxKind, _ seed: Int64) -> BoxContents {
        BoxRoll.contents(config.boxes.of(kind), config.dropParts, seed: seed)
    }

    private func full(_ config: EconomyConfig) -> Economy {
        let e = Economy(config, seed: 9)
        for i in 1...config.boxes.slots { XCTAssertEqual(e.grantBox("g\(i)", .gold, nowMs), .placed(slot: i - 1)) }
        return e
    }

    private func opened(_ result: BoxOpenResult) throws -> (kind: BoxKind, given: BoxContents, stockCredits: Int) {
        guard case .opened(let kind, let given, let stockCredits) = result else { throw SimError("the box did not open: \(result)") }
        return (kind, given, stockCredits)
    }

    func testTheFileHoldsTheAgreedBoxNumbers() throws {
        let boxes = try EconomyData.config().boxes
        XCTAssertEqual(boxes.slots, 4)
        XCTAssertEqual(BoxKind.allCases.map { boxes.of($0).timerMs }, [1 * hourMs, 3 * hourMs, 8 * hourMs])
        XCTAssertEqual(BoxKind.allCases.map { boxes.of($0).bonusChancePercent }, [0, 20, 25])
        XCTAssertEqual(BoxKind.allCases.map { boxes.of($0).waitsForSlot }, [false, true, true])
        XCTAssertEqual(boxes.of(.gold).bonusTier, .rare)
    }

    func testTheSameSeedGivesTheSameContents() throws {
        let config = try EconomyData.config()
        for kind in BoxKind.allCases {
            for seed in Int64(0)...200 { XCTAssertEqual(roll(config, kind, seed), roll(config, kind, seed)) }
            XCTAssertGreaterThan(Set((Int64(0)...200).map { roll(config, kind, $0) }).count, 3)
        }
    }

    func testTheContentsFollowTheTableOverTenThousandSeeds() throws {
        let config = try EconomyData.config()
        var silverBonus = 0
        var goldBonus = 0
        var shardKinds: [String: Int] = [:]
        var consumableKinds: [Consumable: Int] = [:]
        for seed in Int64(1)...10_000 {
            let bronze = roll(config, .bronze, seed)
            XCTAssertTrue((100...200).contains(bronze.credits))
            XCTAssertEqual(bronze.shards.count, 1)
            XCTAssertTrue(bronze.consumables.isEmpty && bronze.parts.isEmpty)
            shardKinds[bronze.shards[0], default: 0] += 1

            let silver = roll(config, .silver, seed)
            XCTAssertEqual(silver.credits, 0)
            XCTAssertEqual(silver.shards.count, 2)
            XCTAssertEqual(silver.consumables.count, 1)
            XCTAssertTrue(silver.parts.count <= 1 && silver.parts.allSatisfy { $0.tier == .common })
            silverBonus += silver.parts.count
            consumableKinds[silver.consumables[0], default: 0] += 1

            let gold = roll(config, .gold, seed)
            XCTAssertEqual(gold.consumables.count, 1)
            XCTAssertTrue(gold.shards.isEmpty)
            XCTAssertEqual(gold.parts.first?.tier, .common)
            XCTAssertTrue((1...2).contains(gold.parts.count) && gold.parts.dropFirst().allSatisfy { $0.tier == .rare })
            goldBonus += gold.parts.count - 1
        }
        XCTAssertTrue((1800...2200).contains(silverBonus), "silver \(silverBonus)")
        XCTAssertTrue((2300...2700).contains(goldBonus), "gold \(goldBonus)")
        XCTAssertEqual(Set(shardKinds.keys), Set(try ids()))
        XCTAssertTrue(shardKinds.values.allSatisfy { (3000...3700).contains($0) })
        XCTAssertTrue(consumableKinds.values.allSatisfy { (4700...5300).contains($0) })
    }

    func testTheFirstRaceOfTheDayGivesABronzeBoxOnce() throws {
        let e = Economy(try EconomyData.config(), seed: 3)
        XCTAssertEqual(e.grantRaceBox("r1", today, nowMs), .placed(slot: 0))
        XCTAssertEqual(e.grantRaceBox("r2", today, nowMs + 1000), .alreadyToday)
        XCTAssertEqual(e.grantRaceBox("r1", today + 1, nowMs), .alreadyDone)
        XCTAssertEqual(e.box(0)?.kind, .bronze)
        XCTAssertNil(e.box(1))
        XCTAssertEqual(e.grantRaceBox("r3", today + 1, nowMs + 24 * hourMs), .placed(slot: 1))
    }

    func testTheMenuPromisesExactlyWhatTheRacePays() throws {
        let config = try EconomyData.config()
        let e = Economy(config, seed: 3)
        XCTAssertEqual(e.raceBoxOutlook(today), .waits)
        _ = e.grantRaceBox("r", today, nowMs)
        XCTAssertEqual(e.raceBoxOutlook(today), .usedToday)
        XCTAssertEqual(e.raceBoxOutlook(today + 1), .waits)
        let free = config.freeRaceReward
        for i in 1...(config.raceRewardsPerDay + 2) {
            let promised = e.nextRaceReward(today, free)
            XCTAssertEqual(promised, i <= config.raceRewardsPerDay ? free : config.raceRewardAfterLimit)
            XCTAssertEqual(e.rewardRace("w\(i)", free, today), promised)
        }
        XCTAssertEqual(e.nextRaceReward(today + 1, free), free)
        XCTAssertEqual(e.rewardRace("next-day", free, today + 1), free)
    }

    func testABoxRefusedForLackOfASlotIsNotCalledReceived() throws {
        let e = full(try EconomyData.config())
        XCTAssertEqual(e.raceBoxOutlook(today), .noSlot)
        XCTAssertEqual(e.grantRaceBox("race", today, nowMs), .noSlot)
        XCTAssertEqual(e.raceBoxOutlook(today), .usedToday)
        XCTAssertEqual(e.raceBoxOutlook(today + 1), .noSlot)
    }

    func testWithFourBusySlotsTheBronzeBoxIsNotGivenAndTheSilverOneWaits() throws {
        var config = try EconomyData.config()
        let e = full(config)
        XCTAssertEqual(e.grantRaceBox("race", today, nowMs), .noSlot)
        XCTAssertEqual(e.grantRaceBox("race2", today, nowMs), .alreadyToday)
        config.daily = [.box]
        let d = full(config)
        XCTAssertEqual(d.claimDaily("day6", today, nowMs), .box(grant: .queued))
        XCTAssertEqual(d.queuedBoxes, 1)
        XCTAssertEqual(d.openBox("early", 0, nowMs + hourMs), .notReady)
        _ = try opened(d.openBox("o1", 0, nowMs + 8 * hourMs))
        XCTAssertEqual(d.queuedBoxes, 0)
        XCTAssertEqual(d.box(0)?.kind, .silver)
        XCTAssertEqual(d.boxPhase(0, nowMs + 8 * hourMs), .waiting)
    }

    func testBoxesOpenOneAtATimeAndTheTimerRunsWhileTheGameIsClosed() throws {
        let e = Economy(try EconomyData.config(), seed: 4)
        _ = e.grantBox("a", .bronze, nowMs)
        _ = e.grantBox("b", .silver, nowMs + 60_000)
        _ = e.grantBox("c", .bronze, nowMs + 120_000)
        XCTAssertEqual((0...3).map { e.boxPhase($0, nowMs + 120_000) }, [.opening, .waiting, .waiting, .empty])
        XCTAssertEqual(e.boxLeftMs(0, nowMs + 120_000), hourMs - 120_000)
        XCTAssertFalse(e.boxReady(nowMs + hourMs - 1))
        e.tickBoxes(nowMs + 2 * hourMs)
        XCTAssertEqual((0...2).map { e.boxPhase($0, nowMs + 2 * hourMs) }, [.ready, .opening, .waiting])
        XCTAssertEqual(e.boxLeftMs(1, nowMs + 2 * hourMs), 2 * hourMs)
        e.tickBoxes(nowMs + 6 * hourMs)
        XCTAssertEqual((0...2).map { e.boxPhase($0, nowMs + 6 * hourMs) }, [.ready, .ready, .ready])
        XCTAssertEqual(e.box(2)?.readyAtMs, nowMs + 5 * hourMs)
        _ = e.grantBox("d", .bronze, nowMs + 50 * hourMs)
        XCTAssertEqual(e.box(3)?.readyAtMs, nowMs + 51 * hourMs)
    }

    func testAClockMovedBackNeverMakesABoxWaitLongerThanItsTimer() throws {
        let e = Economy(try EconomyData.config(), seed: 4)
        _ = e.grantBox("a", .bronze, nowMs + 900 * hourMs)
        e.tickBoxes(nowMs)
        XCTAssertEqual(e.boxLeftMs(0, nowMs), hourMs)
        e.tickBoxes(nowMs + hourMs)
        XCTAssertEqual(e.boxPhase(0, nowMs + hourMs), .ready)
    }

    func testAnOpenedBoxPutsItsContentsOnTheStockOnce() throws {
        let config = try EconomyData.config()
        let ids = try ids()
        let e = Economy(config, seed: 21)
        _ = e.grantBox("g", .gold, nowMs)
        _ = e.grantBox("s", .silver, nowMs)
        let later = nowMs + 11 * hourMs
        XCTAssertEqual(e.openBox("none", 3, later), .empty)
        let silverSeed = try XCTUnwrap(e.snapshot().boxes[1]).seed
        let gold = try opened(e.openBox("o1", 0, later))
        XCTAssertEqual(gold.kind, .gold)
        XCTAssertEqual(gold.given, roll(config, .gold, silverSeed &- boxSeedStep))
        XCTAssertEqual(ids.map { id in PartTier.allCases.map { e.count(id, $0) }.reduce(0, +) }.reduce(0, +), gold.given.parts.count)
        XCTAssertEqual(Consumable.allCases.map { e.consumables($0) }.reduce(0, +), 1)
        XCTAssertNil(e.box(0))
        XCTAssertEqual(e.openBox("o1", 1, later), .alreadyDone)
        let silver = try opened(e.openBox("o2", 1, later))
        XCTAssertEqual(ids.map { e.shards($0) }.reduce(0, +), 2)
        XCTAssertEqual(Consumable.allCases.map { e.consumables($0) }.reduce(0, +), 2)
        XCTAssertEqual(silver.stockCredits, 0)
        XCTAssertEqual(e.balance, config.startBalance)
    }

    func testABronzeBoxPaysCreditsAndAFullStockTurnsAPartIntoCredits() throws {
        var config = try EconomyData.config()
        let ids = try ids()
        let e = Economy(config, seed: 8)
        _ = e.grantRaceBox("r", today, nowMs)
        let bronze = try opened(e.openBox("o", 0, nowMs + hourMs))
        XCTAssertEqual(e.balance, config.startBalance + bronze.given.credits)
        XCTAssertEqual(ids.map { e.shards($0) }.reduce(0, +), 1)

        config.maxStock = 1
        let small = Economy(config, seed: 8)
        for id in ids { _ = small.addPart("add\(id)", id, .common) }
        _ = small.grantBox("g", .gold, nowMs)
        let gold = try opened(small.openBox("o", 0, nowMs + 8 * hourMs))
        XCTAssertTrue(gold.given.parts.isEmpty)
        XCTAssertGreaterThanOrEqual(gold.stockCredits, try XCTUnwrap(config.dropParts.map { $0.price }.min()))
        XCTAssertEqual(small.balance, config.startBalance + gold.stockCredits)
    }

    func testEveryBoxGetsItsOwnSeedFromTheGameSeedAndTheGrantNumber() throws {
        let config = try EconomyData.config()
        func seeds(_ seed: Int64) -> [Int64?] {
            let e = Economy(config, seed: seed)
            for i in 1...3 { _ = e.grantBox("g\(i)", .silver, nowMs) }
            return (0...2).map { e.box($0)?.seed }
        }
        XCTAssertEqual(seeds(5), seeds(5))
        XCTAssertEqual(Set(seeds(5)).count, 3)
        XCTAssertNotEqual(seeds(5), seeds(6))
    }

    func testBoxesSurviveASaveAndAnOldSaveHasNone() throws {
        var config = try EconomyData.config()
        let e = full(config)
        _ = e.grantBox("q", .silver, nowMs)
        _ = e.grantRaceBox("r", today, nowMs)
        let back = try EconomyData.resaved(e)
        XCTAssertEqual(back, e.snapshot())
        let other = Economy(config, seed: 1)
        try other.restore(back)
        XCTAssertEqual(other.snapshot(), e.snapshot())
        XCTAssertEqual(other.grantRaceBox("r9", today, nowMs), .alreadyToday)
        XCTAssertEqual(other.boxLeftMs(0, nowMs + hourMs), 7 * hourMs)
        let slots = config.boxes.slots
        config.boxes = try BoxConfig(slots: 2, kinds: config.boxes.kinds)
        let narrow = Economy(config, seed: 1)
        try narrow.restore(back)
        XCTAssertEqual(narrow.balance, e.balance)
        XCTAssertEqual(narrow.queuedBoxes, e.queuedBoxes + 2)
        let fresh = Economy(try EconomyData.config(), seed: 1)
        try fresh.restore(try EconomyData.saved("{\"balance\":1,\"parts\":{},\"shards\":{},\"consumables\":{},\"owned\":[]}"))
        XCTAssertEqual((0..<slots).map { fresh.boxPhase($0, nowMs) }, Array(repeating: .empty, count: slots))
        XCTAssertThrowsError(try EconomyData.saved(
            "{\"balance\":1,\"parts\":{},\"shards\":{},\"consumables\":{},\"owned\":[],\"boxes\":[{\"kind\":\"WOOD\",\"seed\":\"1\",\"grantedAt\":1,\"readyAt\":0}]}"
        ))
    }

    func testBadBoxNumbersAreRefused() throws {
        let text = try EconomyData.economyText()
        let parts = try EconomyData.partsText()
        let broken = [
            text.replacingOccurrences(of: "\"bonusChancePercent\": 20", with: "\"bonusChancePercent\": 120"),
            text.replacingOccurrences(of: "\"creditsMin\": 100", with: "\"creditsMin\": 300"),
            text.replacingOccurrences(of: "\"timerMinutes\": 180", with: "\"timerMinutes\": 0"),
            text.replacingOccurrences(of: "\"bonusTier\": \"rare\"", with: "\"bonusTier\": \"gold\""),
            text.replacingOccurrences(of: "\"silver\":", with: "\"steel\":"),
            text.replacingOccurrences(of: "\"slots\": 4", with: "\"slots\": 0")
        ]
        for bad in broken {
            XCTAssertNotEqual(bad, text)
            XCTAssertThrowsError(try EconomyLoader.fromJson(bad, parts)) { error in
                XCTAssertTrue("\(error)".hasPrefix("economy"), "\(error)")
            }
        }
    }
}
