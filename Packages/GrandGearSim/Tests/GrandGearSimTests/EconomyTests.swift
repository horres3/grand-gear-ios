import GrandGearSim
import XCTest

final class EconomyTests: XCTestCase {
    private let kaze = "kaze_sx2"
    private let apex = "apex_ultra"
    private let ecu = "ecu_connector"
    private let gear = "final_drive_gear"
    private let spring = "suspension_spring"

    private func fresh() throws -> Economy {
        Economy(try EconomyData.config())
    }

    private func fresh2() throws -> Economy {
        var config = try EconomyData.config()
        config.startCars = [kaze, apex]
        return Economy(config)
    }

    private func loadWith(_ startCars: String) throws -> EconomyConfig {
        let json = try EconomyData.economyText().replacingOccurrences(of: "\"startCars\": [\"kaze_sx2\"]", with: startCars)
        return try EconomyLoader.fromJson(json, try EconomyData.partsText())
    }

    private func fill(_ e: Economy, _ partId: String) {
        _ = e.addCredits("fill", 2_000_000)
        for i in 1...999 { _ = e.buy("f\(i)", kaze, partId) }
    }

    func testTheFilesHoldTheAgreedNumbers() throws {
        let config = try EconomyData.config()
        XCTAssertEqual(config.startBalance, 1000)
        XCTAssertEqual(config.firstWinReward, 450)
        XCTAssertEqual(config.freeRaceReward, 100)
        XCTAssertEqual(config.parts.map { $0.price }, [750, 1100, 1500, 1300])
        XCTAssertEqual(config.parts.map { $0.id }, [ecu, gear, spring, "crank_kit"])
        XCTAssertEqual(config.dropParts.map { $0.id }, [ecu, gear, spring])
        XCTAssertEqual(config.daily.count, 7)
        XCTAssertEqual(config.startCars, [kaze])
        XCTAssertEqual(config.maxStock, 999)
    }

    func testANewEconomyStartsWithTheStartBalanceAndNoParts() throws {
        let e = try fresh()
        XCTAssertEqual(e.balance, 1000)
        XCTAssertEqual(e.config.parts.map { e.count(kaze, $0.id) }, [0, 0, 0, 0])
    }

    func testBuyingTakesThePriceAndAddsOnePart() throws {
        let e = try fresh()
        XCTAssertEqual(e.buy("op1", kaze, ecu), .bought(partId: ecu, price: 750))
        XCTAssertEqual(e.balance, 250)
        XCTAssertEqual(e.count(kaze, ecu), 1)
    }

    func testAPartCanBeBoughtAgainAndAgain() throws {
        let e = try fresh()
        _ = e.buy("op1", kaze, ecu)
        _ = e.addCredits("top-up", 500)
        _ = e.buy("op2", kaze, ecu)
        XCTAssertEqual(e.count(kaze, ecu), 2)
        XCTAssertEqual(e.balance, 0)
    }

    func testNotEnoughCreditsChangesNothingAndSaysHowManyAreMissing() throws {
        let e = try fresh()
        XCTAssertEqual(e.buy("op1", kaze, gear), .notEnoughCredits(missing: 100))
        XCTAssertEqual(e.balance, 1000)
        XCTAssertEqual(e.count(kaze, gear), 0)
    }

    func testABalanceEqualToThePriceBuysThePartAndEndsAtZero() throws {
        let e = try fresh()
        _ = e.buy("op1", kaze, ecu)
        _ = e.addCredits("top-up", 500)
        XCTAssertEqual(e.balance, 750)
        _ = e.buy("op2", kaze, ecu)
        XCTAssertEqual(e.balance, 0)
        XCTAssertEqual(e.buy("op3", kaze, ecu), .notEnoughCredits(missing: 750))
        XCTAssertEqual(e.balance, 0)
    }

    func testTheSameOperationIdIsAppliedOnlyOnce() throws {
        let e = try fresh()
        _ = e.buy("op1", kaze, ecu)
        XCTAssertEqual(e.buy("op1", kaze, ecu), .alreadyDone)
        XCTAssertEqual(e.balance, 250)
        XCTAssertEqual(e.count(kaze, ecu), 1)
    }

    func testAnUnknownPartIsRefused() throws {
        let e = try fresh()
        XCTAssertEqual(e.buy("op1", kaze, "turbo"), .unknownPart)
        XCTAssertEqual(e.balance, 1000)
    }

    func testARacePaysItsRewardOnce() throws {
        let e = try fresh()
        XCTAssertEqual(e.rewardRace("race1", 100, 10), 100)
        XCTAssertEqual(e.balance, 1100)
        XCTAssertEqual(e.rewardRace("race1", 100, 10), 0)
        XCTAssertEqual(e.balance, 1100)
        XCTAssertEqual(e.raceRewardsLeft(10), 4)
    }

    func testAFirstWinPaysTheFullRewardOnceAndLeavesTheDailyLimitAlone() throws {
        let e = try fresh()
        XCTAssertEqual(e.rewardFirstWin("win1"), 450)
        XCTAssertEqual(e.rewardFirstWin("win1"), 0)
        XCTAssertEqual(e.balance, 1450)
        XCTAssertEqual(e.raceRewardsLeft(10), 5)
    }

    func testTheSameOperationsGiveTheSameState() throws {
        func run() throws -> [Int] {
            let e = try fresh()
            _ = e.rewardRace("r1", 100, 10)
            _ = e.buy("b1", kaze, ecu)
            _ = EconomyData.claim(e, "d5", 10)
            return [e.balance, e.count(kaze, ecu), e.count(kaze, gear)]
        }
        XCTAssertEqual(try run(), try run())
    }

    func testTheBalanceNeverGoesBelowZero() throws {
        let e = try fresh()
        for i in 1...10 { _ = e.buy("op\(i)", kaze, spring) }
        XCTAssertEqual(e.balance, 1000)
    }

    func testCreditsCannotBeAddedAsANegativeNumber() throws {
        let e = try fresh()
        XCTAssertEqual(e.addCredits("neg", -5), 0)
        XCTAssertEqual(e.balance, 1000)
    }

    func testStockIsSharedByAllCars() throws {
        let e = try fresh2()
        _ = e.addCredits("top", 1000)
        _ = e.buy("b1", kaze, ecu)
        _ = e.buy("b2", apex, gear)
        XCTAssertEqual(e.count(kaze, ecu), 1)
        XCTAssertEqual(e.count(apex, ecu), 1)
        XCTAssertEqual(e.spend("s1", apex, ecu), .spent(left: 0))
        XCTAssertEqual(e.count(kaze, ecu), 0)
        XCTAssertEqual(e.count(kaze, gear), 1)
    }

    func testSpendingTakesOnePartAndSaysHowManyAreLeft() throws {
        let e = try fresh()
        _ = e.buy("b1", kaze, ecu)
        _ = e.addCredits("top", 500)
        _ = e.buy("b2", kaze, ecu)
        XCTAssertEqual(e.spend("s1", kaze, ecu), .spent(left: 1))
        XCTAssertEqual(e.spend("s2", kaze, ecu), .spent(left: 0))
        XCTAssertEqual(e.count(kaze, ecu), 0)
    }

    func testSpendingWithNoPartChangesNothingAndLeavesTheIdFree() throws {
        let e = try fresh()
        XCTAssertEqual(e.spend("s1", kaze, ecu), .noPart)
        _ = e.buy("b1", kaze, ecu)
        XCTAssertEqual(e.spend("s1", kaze, ecu), .spent(left: 0))
    }

    func testSpendingTheSameOperationTwiceTakesOnePart() throws {
        let e = try fresh()
        _ = e.buy("b1", kaze, ecu)
        _ = e.addCredits("top", 500)
        _ = e.buy("b2", kaze, ecu)
        _ = e.spend("s1", kaze, ecu)
        XCTAssertEqual(e.spend("s1", kaze, ecu), .alreadyDone)
        XCTAssertEqual(e.count(kaze, ecu), 1)
    }

    func testSpendingAnUnknownPartIsRefused() throws {
        XCTAssertEqual(try fresh().spend("s1", kaze, "turbo"), .unknownPart)
    }

    func testAFullStockStopsBuyingAndChargesNothing() throws {
        let e = try fresh()
        fill(e, spring)
        XCTAssertEqual(e.count(kaze, spring), 999)
        let before = e.balance
        XCTAssertEqual(e.buy("over", kaze, spring), .stockFull)
        XCTAssertEqual(e.balance, before)
        XCTAssertEqual(e.count(kaze, spring), 999)
    }

    func testOnePartSpentMakesRoomForOneMore() throws {
        let e = try fresh()
        fill(e, spring)
        _ = e.spend("s1", kaze, spring)
        XCTAssertEqual(e.buy("again", kaze, spring), .bought(partId: spring, price: 1500))
        XCTAssertEqual(e.count(kaze, spring), 999)
    }

    func testABadStartCarsListIsRefusedWithAClearMessage() throws {
        XCTAssertEqual(try loadWith("\"startCars\": [\"a\", \"b\"]").startCars, ["a", "b"])
        for bad in ["\"startCars\": []", "\"startCars\": [1]", "\"startCars\": [\"a\", \"a\"]", "\"startCars\": 5"] {
            XCTAssertThrowsError(try loadWith(bad), bad) { error in
                XCTAssertTrue("\(error)".hasPrefix("startCars"), "\(error)")
            }
        }
    }

    func testACarThatIsNotOwnedCannotBuyOrSpendParts() throws {
        let e = try fresh()
        XCTAssertEqual(e.buy("b1", apex, ecu), .notOwned)
        XCTAssertEqual(e.balance, 1000)
        XCTAssertEqual(e.spend("s1", apex, ecu), .notOwned)
        XCTAssertEqual(e.count(apex, ecu), 0)
    }

    func testThreeShardsOfOneKindMakeACommonPart() throws {
        let e = try fresh()
        XCTAssertTrue(e.addShard("a", spring))
        XCTAssertTrue(e.addShard("b", spring))
        XCTAssertEqual(e.assemble("x", spring), .notEnoughShards(have: 2))
        XCTAssertTrue(e.addShard("c", spring))
        XCTAssertTrue(e.addShard("d", gear))
        XCTAssertEqual(e.assemble("x", spring), .assembled(partId: spring, shardsLeft: 0))
        XCTAssertEqual(e.assemble("x", spring), .alreadyDone)
        XCTAssertEqual(e.count(spring, .common), 1)
        XCTAssertEqual(e.shards(spring), 0)
        XCTAssertEqual(e.shards(gear), 1)
        XCTAssertEqual(e.assemble("y", "turbo"), .unknownPart)
        XCTAssertFalse(e.addShard("a", spring))
        XCTAssertEqual(e.shards(spring), 0)
    }

    func testPartsOfEveryTierAreCountedApartAndSpentByTier() throws {
        let e = try fresh()
        XCTAssertTrue(e.addPart("p1", ecu, .rare))
        XCTAssertTrue(e.addPart("p2", ecu, .epic))
        _ = e.buy("b1", kaze, ecu)
        XCTAssertEqual(e.count(ecu, .common), 1)
        XCTAssertEqual(e.count(ecu, .rare), 1)
        XCTAssertEqual(e.count(ecu, .epic), 1)
        XCTAssertEqual(e.count(kaze, ecu), 3)
        XCTAssertEqual(e.spend("s1", kaze, ecu, .rare), .spent(left: 2, tier: .rare))
        XCTAssertEqual(e.spend("s2", kaze, ecu, .rare), .noPart)
        XCTAssertEqual(e.spend("s3", kaze, ecu), .spent(left: 1, tier: .common))
        XCTAssertEqual(e.spend("s4", kaze, ecu), .spent(left: 0, tier: .epic))
        XCTAssertFalse(e.addPart("p1", ecu, .rare))
        XCTAssertFalse(e.addPart("p9", "turbo", .common))
    }

    func testConsumablesAreAddedAndUsedOnce() throws {
        let e = try fresh()
        XCTAssertFalse(e.useConsumable("u0", .insurance))
        XCTAssertTrue(e.addConsumable("c1", .insurance))
        XCTAssertFalse(e.addConsumable("c1", .insurance))
        XCTAssertEqual(e.consumables(.insurance), 1)
        XCTAssertEqual(e.consumables(.extraTry), 0)
        XCTAssertTrue(e.useConsumable("u1", .insurance))
        XCTAssertFalse(e.useConsumable("u1", .insurance))
        XCTAssertEqual(e.consumables(.insurance), 0)
    }

    func testASavedEconomyComesBackTheSame() throws {
        let e = try fresh()
        _ = e.buy("b1", kaze, ecu)
        _ = e.addPart("p1", gear, .rare)
        _ = e.addShard("s1", spring)
        _ = e.addShard("s2", spring)
        _ = e.addConsumable("c1", .extraTry)
        _ = EconomyData.claim(e, "d5", 100)
        let back = try EconomyData.resaved(e)
        XCTAssertEqual(back, e.snapshot())
        let other = try fresh()
        try other.restore(back)
        XCTAssertEqual(other.snapshot(), e.snapshot())
        XCTAssertEqual(other.balance, e.balance)
        XCTAssertEqual(other.count(gear, .rare), 1)
        XCTAssertEqual(other.shards(spring), 2)
        XCTAssertTrue(other.owns(kaze))
    }

    func testARefusedSaveLeavesTheEconomyUntouched() throws {
        let e = try fresh()
        let before = e.snapshot()
        var bad = before
        bad.balance = 99999
        bad.parts = [ecu: [3, 0, 0]]
        bad.consumables = [.insurance: -1]
        XCTAssertThrowsError(try e.restore(bad))
        XCTAssertEqual(e.snapshot(), before)
    }

    func testABrokenSaveIsRefusedAndUnknownPartsAreDropped() throws {
        let good = try fresh().snapshot()
        var negative = good
        negative.balance = -5
        XCTAssertThrowsError(try fresh().restore(negative))
        var short = good
        short.parts = [ecu: [1, 2]]
        XCTAssertThrowsError(try fresh().restore(short))
        var shards = good
        shards.shards = [ecu: -1]
        XCTAssertThrowsError(try fresh().restore(shards))
        let e = try fresh()
        var unknown = good
        unknown.parts = ["turbo": [1, 0, 0], ecu: [2, 0, 0]]
        try e.restore(unknown)
        XCTAssertEqual(e.count(kaze, ecu), 2)
        XCTAssertEqual(e.snapshot().parts, [ecu: [2, 0, 0]])
        XCTAssertThrowsError(try EconomyData.saved("{\"balance\":1.5,\"parts\":{},\"shards\":{},\"consumables\":{},\"owned\":[]}"))
    }

    func testAGiftedPartIsGivenOnceAndAFullStockGetsItsPriceInstead() throws {
        let e = try fresh()
        let before = e.balance
        XCTAssertEqual(e.giftPart("ray-gear", gear, .common), .placed(partId: gear, tier: .common))
        XCTAssertEqual(e.giftPart("ray-gear", gear, .common), .alreadyDone)
        XCTAssertEqual(e.count(gear, .common), 1)
        XCTAssertEqual(e.balance, before)
        let full = try fresh()
        for i in 0..<full.config.maxStock { XCTAssertTrue(full.addPart("fill\(i)", gear, .common)) }
        let price = try XCTUnwrap(full.part(gear)).price
        XCTAssertEqual(full.giftPart("ray-gear", gear, .common), .paid(credits: price))
        XCTAssertEqual(full.giftPart("ray-gear", gear, .common), .alreadyDone)
        XCTAssertEqual(full.count(kaze, gear), full.config.maxStock)
        XCTAssertEqual(full.balance, before + price)
        let refused = try fresh()
        XCTAssertEqual(refused.giftPart("ray-gear", "turbo", .common), .unknownPart)
        XCTAssertEqual(refused.giftPart("ray-gear", gear, .common), .placed(partId: gear, tier: .common))
    }
}
