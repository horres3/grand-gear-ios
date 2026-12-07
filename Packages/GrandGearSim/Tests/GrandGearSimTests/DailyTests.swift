import GrandGearSim
import XCTest

final class DailyTests: XCTestCase {
    private let kaze = "kaze_sx2"

    private func ids() throws -> [String] {
        try EconomyData.config().dropParts.map { $0.id }
    }

    private func shardRun(_ seed: Int64, _ howMany: Int) throws -> [String] {
        var config = try EconomyData.config()
        config.daily = [.shard]
        let e = Economy(config, seed: seed)
        return try (1...howMany).map { day -> String in
            guard case .shard(let partId) = EconomyData.claim(e, "s\(day)", Int64(day)) else { throw SimError("not a shard on day \(day)") }
            return partId
        }
    }

    private func isShard(_ result: DailyResult) -> Bool {
        if case .shard = result { return true }
        return false
    }

    private func tiers(_ result: DailyResult) -> [PartTier]? {
        if case .parts(let parts, _) = result { return parts.map { $0.tier } }
        return nil
    }

    func testTheFileHoldsTheAgreedWeekAndRaceLimit() throws {
        let config = try EconomyData.config()
        XCTAssertEqual(config.daily, [.shard, .shard, .shard, .shard, .part, .box, .weekEnd])
        XCTAssertEqual(config.weekEndFirstCommonParts, 2)
        XCTAssertEqual(config.weekEndLaterRareParts, 1)
        XCTAssertEqual(config.raceRewardsPerDay, 5)
        XCTAssertEqual(config.raceRewardAfterLimit, 0)
    }

    func testAnyNineShardsInARowHoldThreeOfEachKind() throws {
        for seed in [0, 1, 42, -9, Int64.max] {
            let run = try shardRun(seed, 40)
            for from in 0...(run.count - 9) {
                let window = run[from..<(from + 9)]
                for id in try ids() { XCTAssertEqual(window.filter { $0 == id }.count, 3, "seed \(seed) from \(from)") }
            }
        }
    }

    func testDifferentSeedsGiveDifferentShardOrders() throws {
        let orders = Set(try (1...20).map { try shardRun(Int64($0), 9) })
        XCTAssertGreaterThan(orders.count, 10)
        XCTAssertEqual(try shardRun(7, 18), try shardRun(7, 18))
    }

    func testTheWeekPaysByTheTable() throws {
        let config = try EconomyData.config()
        let e = Economy(config, seed: 5)
        let results = (1...14).map { EconomyData.claim(e, "d\($0)", 100 + Int64($0)) }
        for day in [0, 1, 2, 3, 7, 8, 9, 10] { XCTAssertTrue(isShard(results[day]), "day \(day)") }
        XCTAssertEqual(tiers(results[4]), [.common])
        XCTAssertEqual(results[5], .box(grant: .placed(slot: 0)))
        XCTAssertEqual(tiers(results[6]), [.common, .common])
        XCTAssertEqual(tiers(results[13]), [.rare])
        let ids = try ids()
        XCTAssertEqual(ids.map { e.shards($0) }.reduce(0, +), 8)
        XCTAssertEqual(ids.map { e.count($0, .common) }.reduce(0, +), 4)
        XCTAssertEqual(ids.map { e.count($0, .rare) }.reduce(0, +), 1)
        XCTAssertEqual(e.balance, config.startBalance)
    }

    func testOneRewardADayAndARepeatedOperationGivesNothing() throws {
        let e = Economy(try EconomyData.config(), seed: 5)
        XCTAssertFalse(e.claimedDaily(100))
        XCTAssertTrue(isShard(EconomyData.claim(e, "a", 100)))
        XCTAssertTrue(e.claimedDaily(100))
        XCTAssertEqual(EconomyData.claim(e, "b", 100), .alreadyToday)
        XCTAssertEqual(EconomyData.claim(e, "c", 99), .alreadyToday)
        XCTAssertEqual(EconomyData.claim(e, "a", 101), .alreadyDone)
        XCTAssertEqual(e.dailyClaims, 1)
        XCTAssertEqual(try ids().map { e.shards($0) }.reduce(0, +), 1)
    }

    func testASkippedDayDoesNotResetTheStreak() throws {
        let e = Economy(try EconomyData.config(), seed: 5)
        _ = EconomyData.claim(e, "a", 100)
        _ = EconomyData.claim(e, "b", 101)
        XCTAssertEqual(e.dailyDay, 3)
        _ = EconomyData.claim(e, "c", 105)
        XCTAssertEqual(e.dailyDay, 4)
        XCTAssertEqual(e.dailyWeek, 0)
    }

    func testTheSameSeedGivesTheSameRewards() throws {
        let config = try EconomyData.config()
        func run(_ seed: Int64) -> [DailyResult] {
            let e = Economy(config, seed: seed)
            return (1...21).map { EconomyData.claim(e, "d\($0)", Int64($0)) }
        }
        XCTAssertEqual(run(11), run(11))
        XCTAssertNotEqual(run(11), run(12))
    }

    func testAPartOverTheStockLimitIsPaidInCredits() throws {
        var small = try EconomyData.config()
        small.maxStock = 1
        small.daily = [.part]
        let e = Economy(small, seed: 3)
        var credits = 0
        for i in 1...10 {
            guard case .parts(_, let paid) = EconomyData.claim(e, "p\(i)", Int64(i)) else { return XCTFail("day \(i)") }
            credits += paid
        }
        XCTAssertTrue(try ids().allSatisfy { e.count($0, .common) <= 1 })
        XCTAssertGreaterThan(credits, 0)
        XCTAssertEqual(e.balance, small.startBalance + credits)
    }

    func testFivePaidRacesADayThenNothing() throws {
        let config = try EconomyData.config()
        let e = Economy(config)
        XCTAssertEqual((1...6).map { e.rewardRace("r\($0)", 150, 200) }, [150, 150, 150, 150, 150, 0])
        XCTAssertEqual(e.balance, config.startBalance + 5 * 150)
        XCTAssertEqual(e.raceRewardsLeft(200), 0)
        XCTAssertEqual(e.nextRaceReward(200, 300), 0)
        XCTAssertEqual(e.raceRewardsLeft(201), 5)
        XCTAssertEqual(e.rewardRace("next", 300, 201), 300)
        XCTAssertEqual(e.raceRewardsLeft(201), 4)
    }

    func testAClockMovedBackDoesNotRefillTheLimit() throws {
        let e = Economy(try EconomyData.config())
        XCTAssertEqual(e.raceRewardsLeft(200), 5)
        for i in 1...5 { _ = e.rewardRace("r\(i)", 100, 200) }
        XCTAssertEqual(e.raceRewardsLeft(199), 0)
        XCTAssertEqual(e.rewardRace("back", 100, 199), 0)
    }

    func testADateFarInTheFutureDoesNotLockTheRewardsForLong() throws {
        let e = Economy(try EconomyData.config(), seed: 5)
        _ = EconomyData.claim(e, "wrong", 900)
        for i in 1...5 { _ = e.rewardRace("w\(i)", 100, 900) }
        XCTAssertTrue(e.claimedDaily(899))
        XCTAssertFalse(e.claimedDaily(200))
        XCTAssertTrue(isShard(EconomyData.claim(e, "right", 200)))
        XCTAssertEqual(EconomyData.claim(e, "again", 200), .alreadyToday)
        XCTAssertEqual(e.raceRewardsLeft(200), 5)
        XCTAssertEqual(e.rewardRace("r", 100, 200), 100)
        XCTAssertEqual(e.raceRewardsLeft(200), 4)
    }

    func testBadWeekEndNumbersAndABadSeedAreRefusedByName() throws {
        let text = try EconomyData.economyText()
        let parts = try EconomyData.partsText()
        let broken = [
            text.replacingOccurrences(of: "\"firstWeekCommonParts\": 2", with: "\"firstWeekCommonParts\": 0"),
            text.replacingOccurrences(of: "laterRareParts", with: "laterParts"),
            text.replacingOccurrences(of: "\"raceRewardAfterLimit\": 0,", with: ""),
            text.replacingOccurrences(of: "\"freeRaceReward\": 100", with: "\"freeRaceReward\": -1")
        ]
        for bad in broken {
            XCTAssertNotEqual(bad, text)
            XCTAssertThrowsError(try EconomyLoader.fromJson(bad, parts)) { error in
                XCTAssertTrue("\(error)".hasPrefix("economy:"), "\(error)")
            }
        }
        XCTAssertThrowsError(try EconomyData.saved("{\"balance\":1,\"parts\":{},\"shards\":{},\"consumables\":{},\"owned\":[],\"seed\":12345}"))
    }

    func testTheStreakAndTheRaceLimitSurviveASave() throws {
        let config = try EconomyData.config()
        let e = Economy(config, seed: 77)
        for i in 1...9 { _ = EconomyData.claim(e, "d\(i)", 300 + Int64(i)) }
        for i in 1...3 { _ = e.rewardRace("r\(i)", 100, 309) }
        let back = try EconomyData.resaved(e)
        XCTAssertEqual(back, e.snapshot())
        let other = Economy(config, seed: 1)
        try other.restore(back)
        XCTAssertEqual(other.dailyDay, e.dailyDay)
        XCTAssertTrue(other.claimedDaily(309))
        XCTAssertEqual(other.raceRewardsLeft(309), 2)
        XCTAssertEqual(EconomyData.claim(other, "next", 310), EconomyData.claim(e, "next", 310))
    }

    func testASaveWithoutTheNewFieldsStillLoads() throws {
        let old = try EconomyData.saved("{\"balance\":1450,\"parts\":{},\"shards\":{},\"consumables\":{},\"owned\":[\"\(kaze)\"],\"dayFiveClaims\":2}")
        let e = Economy(try EconomyData.config(), seed: 9)
        try e.restore(old)
        XCTAssertEqual(e.balance, 1450)
        XCTAssertEqual(e.dailyDay, 1)
        XCTAssertEqual(e.snapshot().seed, 9)
    }
}
