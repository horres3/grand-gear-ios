@testable import GrandGear
import GrandGearSim
import XCTest

final class EconomyScreenTests: XCTestCase {
    private let kaze = "kaze_sx2"

    private func data(_ language: String) throws -> GameData {
        try GameData.load(preferredLanguages: [language])
    }

    private func part(_ data: GameData, _ slot: String) throws -> PartDef {
        try XCTUnwrap(Garage.parts(data.economy).first { $0.slot == slot })
    }

    func testNumbersAreGroupedTheWayTheLanguageWritesThem() throws {
        let english = try data("en").texts
        let russian = try data("ru").texts
        XCTAssertEqual(english.integer(1000), "1,000")
        XCTAssertEqual(russian.integer(1000), "1 000")
        XCTAssertEqual(english.integer(750), "750")
        XCTAssertEqual(russian.integer(1_234_567), "1 234 567")
        XCTAssertEqual(english.integer(-1500), "-1,500")
        XCTAssertEqual(english.integer(0), "0")
    }

    func testTheGarageSellsTheThreeTuningPartsAtTheAgreedPrices() throws {
        let parts = Garage.parts(try data("en").economy)
        XCTAssertEqual(parts.map { $0.id }, ["ecu_connector", "final_drive_gear", "suspension_spring"])
        XCTAssertEqual(parts.map { $0.price }, [750, 1100, 1500])
        XCTAssertEqual(Garage.shown(0), "0")
        XCTAssertEqual(Garage.shown(99), "99")
        XCTAssertEqual(Garage.shown(100), "99+")
    }

    func testANewWalletHoldsTheStartBalanceAndNoParts() throws {
        let data = try data("en")
        let wallet = TestWorld().wallet(data)
        XCTAssertEqual(wallet.balance, 1000)
        XCTAssertEqual(Garage.parts(data.economy).map { wallet.economy.count(kaze, $0.id) }, [0, 0, 0])
        XCTAssertTrue(wallet.economy.owns(kaze))
        XCTAssertFalse(wallet.economy.owns("apex_ultra"))
    }

    func testTheGarageListsTheSpecsOfTheCar() throws {
        let russian = try data("ru")
        let english = try data("en")
        let kazeCar = try XCTUnwrap(russian.cars.first { $0.config.id == kaze }).config
        XCTAssertEqual(Garage.specs(russian.texts, kazeCar).map(\.label), ["Масса", "Привод", "Передач", "Отсечка", "Момент"])
        XCTAssertEqual(Garage.specs(russian.texts, kazeCar).map(\.value), ["1240 кг", "RWD", "5", "7200 об/мин", "352 Нм"])
        XCTAssertEqual(Garage.specs(english.texts, kazeCar).map(\.value), ["1240 kg", "RWD", "5", "7200 rpm", "352 Nm"])
    }

    func testEnteringATuningShowsThatOnePartWillBeSpent() {
        XCTAssertEqual(Garage.spending(1), "1 > 0")
        XCTAssertEqual(Garage.spending(12), "12 > 11")
    }

    func testAnOfferShowsWhatIsLeftAfterBuying() throws {
        let data = try data("ru")
        let wallet = TestWorld().wallet(data)
        let offer = BuyOffer(texts: data.texts, wallet: wallet, carId: kaze, part: try part(data, "ecu"), hint: false)
        XCTAssertTrue(offer.canBuy)
        XCTAssertEqual(offer.name, "Коннектор ЭБУ")
        XCTAssertEqual(offer.price, "750")
        XCTAssertEqual(offer.balance, "1 000")
        XCTAssertEqual(offer.after, "250")
        XCTAssertEqual(offer.stock, "0 > 1")
        XCTAssertNil(offer.missing)
    }

    func testAnOfferSaysHowManyCreditsAreMissing() throws {
        let russian = try data("ru")
        let english = try data("en")
        let wallet = TestWorld().wallet(russian)
        let gear = BuyOffer(texts: russian.texts, wallet: wallet, carId: kaze, part: try part(russian, "gearbox"), hint: true)
        XCTAssertFalse(gear.canBuy)
        XCTAssertEqual(gear.missing, "Не хватает 100 кредитов")
        XCTAssertNil(gear.after)
        XCTAssertEqual(gear.stock, "0")
        XCTAssertEqual(wallet.buy(gear.opId, carId: kaze, partId: gear.part.id), .notEnoughCredits(missing: 100))
        XCTAssertEqual(wallet.balance, 1000)
        let spring = BuyOffer(texts: english.texts, wallet: wallet, carId: kaze, part: try part(english, "suspension"), hint: true)
        XCTAssertEqual(spring.missing, "Not enough: 500 credits")
        XCTAssertEqual(russian.texts.plural("grand_gear_garage_buy_missing", 1), "Не хватает 1 кредита")
    }

    func testConfirmingTheSameOfferTwiceChargesOnce() throws {
        let data = try data("en")
        let wallet = TestWorld().wallet(data)
        let offer = BuyOffer(texts: data.texts, wallet: wallet, carId: kaze, part: try part(data, "ecu"), hint: false)
        XCTAssertEqual(wallet.buy(offer.opId, carId: kaze, partId: offer.part.id), .bought(partId: "ecu_connector", price: 750))
        XCTAssertEqual(wallet.buy(offer.opId, carId: kaze, partId: offer.part.id), .alreadyDone)
        XCTAssertEqual(wallet.balance, 250)
        XCTAssertEqual(wallet.economy.count(kaze, "ecu_connector"), 1)
        let next = BuyOffer(texts: data.texts, wallet: wallet, carId: kaze, part: try part(data, "ecu"), hint: false)
        XCTAssertNotEqual(next.opId, offer.opId)
        XCTAssertEqual(next.missing, "Not enough: 500 credits")
    }

    func testEveryFinishedRacePaysOnceUntilTheDailyLimit() throws {
        let data = try data("en")
        let wallet = TestWorld().wallet(data)
        XCTAssertEqual(wallet.nextRaceReward, 100)
        XCTAssertEqual(wallet.raceRewardsLeft, 5)
        XCTAssertEqual((1...6).map { _ in wallet.finishRace().reward }, [100, 100, 100, 100, 100, 0])
        XCTAssertEqual(wallet.balance, 1500)
        XCTAssertEqual(wallet.raceRewardsLeft, 0)
        XCTAssertEqual(wallet.nextRaceReward, 0)
    }

    func testTheRewardLineNamesTheCreditsOrTheLimit() throws {
        let russian = try data("ru").texts
        let english = try data("en").texts
        XCTAssertEqual(RewardLine(texts: russian, amount: 100, limitKey: "grand_gear_race_result_limit").text, "+100 кредитов")
        XCTAssertEqual(RewardLine(texts: russian, amount: 1, limitKey: "grand_gear_race_result_limit").text, "+1 кредит")
        XCTAssertEqual(RewardLine(texts: russian, amount: 2, limitKey: "grand_gear_race_result_limit").text, "+2 кредита")
        XCTAssertEqual(RewardLine(texts: english, amount: 100, limitKey: "grand_gear_race_result_limit").text, "+100 credits")
        let limit = RewardLine(texts: english, amount: 0, limitKey: "grand_gear_race_result_limit")
        XCTAssertFalse(limit.paid)
        XCTAssertEqual(limit.text, "Daily limit reached")
        XCTAssertEqual(RewardLine(texts: russian, amount: 0, limitKey: "grand_gear_common_reward_limit").text, "лимит на сегодня")
    }

    func testTheDayChangesAtMidnightUtc() {
        XCTAssertEqual(Days.index(3 * Days.dayMs), 3)
        XCTAssertEqual(Days.index(3 * Days.dayMs - 1), 2)
        XCTAssertEqual(Days.index(1_794_000_000_000), 20763)
        XCTAssertEqual(Days.index(-1), -1)
        XCTAssertEqual(Days.msToNext(3 * Days.dayMs), Days.dayMs)
        XCTAssertEqual(Days.msToNext(3 * Days.dayMs - 1), 1)
        XCTAssertEqual(Days.clock(3600), "01:00:00")
        XCTAssertEqual(Days.clock(86_399), "23:59:59")
        XCTAssertEqual(Days.minutes(1800), "30:00")
    }
}
