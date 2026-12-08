import XCTest

final class RewardsUITests: XCTestCase {
    private static let raceHoldS = 27.0
    private static let hourMs = 3_600_000
    private static let dayMs = 86_400_000
    private static let stocked = "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{\"final_drive_gear\":[5,0,0]},"
        + "\"shards\":{\"suspension_spring\":3},\"consumables\":{\"INSURANCE\":1},\"owned\":[\"kaze_sx2\"],\"seed\":\"7\",\"dailyClaims\":5,"
        + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
        + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{}}"

    override func setUp() {
        continueAfterFailure = false
    }

    private func openBoxes(_ app: XCUIApplication) {
        app.buttons["rewards"].tap()
        XCTAssertTrue(app.buttons["tabBoxes"].waitForExistence(timeout: 5))
        app.buttons["tabBoxes"].tap()
    }

    func testRussianEntryRaceBoxAndStockSurviveARestart() throws {
        var app = launch(language: "ru", locale: "ru_RU")
        XCTAssertEqual(label(app, "balance"), "1 000")
        XCTAssertEqual(label(app, "menuBox"), "первый заезд")
        app.buttons["rewards"].tap()
        passRay(app)
        XCTAssertEqual(label(app, "streak"), "Серия: 0 из 7")
        XCTAssertEqual((0..<7).map { label(app, "day\($0)") }, ["Фрагмент", "Фрагмент", "Фрагмент", "Фрагмент", "Деталь", "Бокс", "Деталей: 2"])
        XCTAssertEqual(app.buttons["claim"].label, "ЗАБРАТЬ")
        keep(XCUIScreen.main.screenshot(), "ru-rewards-0-entry")
        app.buttons["claim"].tap()
        keep(XCUIScreen.main.screenshot(), "ru-rewards-1-claimed")
        XCTAssertEqual(label(app, "streak"), "Серия: 1 из 7")
        XCTAssertEqual(app.buttons["claim"].label, "ЗАВТРА")
        XCTAssertTrue(label(app, "dayLeft").hasPrefix("Новый день через "))
        app.buttons["claim"].tap()
        XCTAssertEqual(label(app, "streak"), "Серия: 1 из 7")

        app.buttons["tabBoxes"].tap()
        XCTAssertEqual((0..<4).map { label(app, "slotEmpty\($0)") }, ["ПУСТО", "ПУСТО", "ПУСТО", "ПУСТО"])
        XCTAssertEqual(label(app, "boxesHint"), "Боксы открываются по очереди: один за раз")
        app.buttons["odds"].tap()
        XCTAssertEqual(label(app, "oddsTitle"), "СОДЕРЖИМОЕ И ШАНСЫ БОКСОВ")
        XCTAssertEqual(label(app, "oddsAlways0"), "Всегда: кредитов: 100-200, фрагментов: 1")
        XCTAssertEqual(label(app, "oddsBonus1"), "Шанс 20 %: ещё одна деталь (серая)")
        XCTAssertEqual(label(app, "oddsBonus2"), "Шанс 25 %: ещё одна деталь (синяя)")
        keep(XCUIScreen.main.screenshot(), "ru-rewards-2-odds")
        app.buttons["oddsClose"].tap()
        app.buttons["rewardsBack"].tap()

        app.buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: RewardsUITests.raceHoldS)
        XCTAssertEqual(label(app, "resultBox"), "Бронзовый бокс")
        XCTAssertEqual(label(app, "resultBalance"), "Баланс 1 100")
        keep(XCUIScreen.main.screenshot(), "ru-rewards-3-result")
        app.buttons["toMenu"].tap()
        XCTAssertEqual(label(app, "menuBox"), "снова завтра")
        openBoxes(app)
        XCTAssertEqual(label(app, "slotKind0"), "БРОНЗОВЫЙ")
        XCTAssertTrue(label(app, "slotTimer0").hasPrefix("00:5"), label(app, "slotTimer0"))
        XCTAssertFalse(app.buttons["slot0"].isSelected)
        app.buttons["slot0"].tap()
        keep(XCUIScreen.main.screenshot(), "ru-rewards-4-opening")
        app.terminate()

        app = launch(language: "ru", locale: "ru_RU", save: nil, clockOffsetMs: RewardsUITests.hourMs)
        XCTAssertEqual(label(app, "balance"), "1 100")
        openBoxes(app)
        XCTAssertTrue(app.buttons["slot0"].isSelected)
        keep(XCUIScreen.main.screenshot(), "ru-rewards-5-ready")
        app.buttons["slot0"].tap()
        XCTAssertEqual(label(app, "revealTitle"), "БРОНЗОВЫЙ БОКС")
        let credits = label(app, "revealLine0")
        XCTAssertTrue(credits.hasPrefix("+") && credits.hasSuffix(" кредитов"), credits)
        XCTAssertTrue(label(app, "revealLine1").hasPrefix("Фрагмент: "))
        keep(XCUIScreen.main.screenshot(), "ru-rewards-6-reveal")
        app.buttons["revealClose"].tap()
        XCTAssertEqual(label(app, "slotEmpty0"), "ПУСТО")
        app.buttons["rewardsBack"].tap()
        let paid = try XCTUnwrap(Int(credits.dropFirst().dropLast(" кредитов".count)))
        XCTAssertTrue((100...200).contains(paid), credits)
        XCTAssertEqual(label(app, "balance").replacingOccurrences(of: " ", with: ""), String(1100 + paid))

        app.buttons["garage"].tap()
        app.buttons["stock"].tap()
        passRay(app)
        let shards = (0..<3).map { label(app, "shards\($0)") }
        XCTAssertEqual(shards.compactMap { Int($0.prefix(1)) }.reduce(0, +), 2, "\(shards)")
        XCTAssertEqual((0..<3).map { label(app, "count\($0)0") }, ["x0", "x0", "x0"])
        XCTAssertEqual(label(app, "stockNote"), "Деталей одной редкости для слияния: 5")
        keep(XCUIScreen.main.screenshot(), "ru-rewards-7-stock")
        app.buttons["stockBack"].tap()
        XCTAssertTrue(app.buttons["garageBack"].waitForExistence(timeout: 5))
    }

    func testEnglishStockAssemblesMergesAndTheNextDayGivesTheNextReward() throws {
        var app = launch(language: "en", locale: "en_US", save: RewardsUITests.stocked)
        XCTAssertEqual(label(app, "balance"), "500")
        app.buttons["rewards"].tap()
        XCTAssertEqual(label(app, "streak"), "Streak: 5 of 7")
        app.buttons["claim"].tap()
        XCTAssertEqual(label(app, "streak"), "Streak: 6 of 7")
        app.buttons["tabBoxes"].tap()
        XCTAssertEqual(label(app, "slotKind0"), "SILVER")
        keep(XCUIScreen.main.screenshot(), "en-rewards-0-silver")
        app.buttons["rewardsBack"].tap()

        app.buttons["garage"].tap()
        app.buttons["stock"].tap()
        XCTAssertEqual(label(app, "count10"), "x5")
        XCTAssertEqual(label(app, "shards2"), "3 / 3")
        XCTAssertEqual(label(app, "consumable0"), "x1")
        XCTAssertEqual(label(app, "consumable1"), "x0")
        XCTAssertTrue(app.buttons["chip10"].isSelected)
        XCTAssertFalse(app.buttons["assemble0"].isSelected)
        keep(XCUIScreen.main.screenshot(), "en-rewards-1-stock")
        app.buttons["assemble2"].tap()
        keep(XCUIScreen.main.screenshot(), "en-rewards-2-assembled")
        XCTAssertEqual(label(app, "count20"), "x1")
        XCTAssertEqual(label(app, "shards2"), "0 / 3")

        app.buttons["chip10"].tap()
        XCTAssertEqual(label(app, "mergeGoal"), "Final Drive Gear: 5 grey > 1 blue")
        XCTAssertEqual(app.buttons["mergeAction"].label, "START")
        keep(XCUIScreen.main.screenshot(), "en-rewards-3-merge")
        app.buttons["mergeAction"].tap()
        app.buttons["mergeAction"].tap()
        let result = label(app, "mergeResult")
        keep(XCUIScreen.main.screenshot(), "en-rewards-4-merged")
        XCTAssertEqual(app.buttons["mergeAction"].label, "TO STOCK")
        app.buttons["mergeAction"].tap()
        let grey = label(app, "count10")
        if result == "Merged: 1 blue part" {
            XCTAssertEqual(label(app, "count11"), "x1")
            XCTAssertTrue(["x0", "x1", "x2"].contains(grey), grey)
        } else {
            XCTAssertEqual(result, "Missed: the parts stay. Next try in 30 min")
            XCTAssertEqual(grey, "x5")
            XCTAssertEqual(label(app, "count11"), "x0")
            XCTAssertTrue(label(app, "stockNote").hasPrefix("Next merge in "))
            XCTAssertFalse(app.buttons["chip10"].isSelected)
        }
        keep(XCUIScreen.main.screenshot(), "en-rewards-5-stock-after")
        app.terminate()

        app = launch(language: "en", locale: "en_US", save: nil, clockOffsetMs: RewardsUITests.dayMs)
        XCTAssertEqual(label(app, "balance"), "500")
        app.buttons["rewards"].tap()
        XCTAssertEqual(label(app, "streak"), "Streak: 6 of 7")
        XCTAssertEqual(app.buttons["claim"].label, "CLAIM")
        app.buttons["claim"].tap()
        keep(XCUIScreen.main.screenshot(), "en-rewards-6-week")
        XCTAssertEqual(label(app, "streak"), "Streak: 7 of 7")
        app.buttons["tabBoxes"].tap()
        XCTAssertTrue(app.buttons["slot0"].isSelected)
        app.buttons["slot0"].tap()
        XCTAssertEqual(label(app, "revealTitle"), "SILVER BOX")
        keep(XCUIScreen.main.screenshot(), "en-rewards-7-reveal")
        app.buttons["revealClose"].tap()
        app.buttons["rewardsBack"].tap()
        app.buttons["garage"].tap()
        app.buttons["stock"].tap()
        let greyAfter = (0..<3).compactMap { Int(label(app, "count\($0)0").dropFirst()) }
        let greyBefore = try XCTUnwrap(Int(grey.dropFirst())) + 1
        XCTAssertEqual(greyAfter.count, 3)
        XCTAssertTrue((greyBefore + 2...greyBefore + 3).contains(greyAfter.reduce(0, +)), "\(greyAfter) after \(greyBefore)")
        keep(XCUIScreen.main.screenshot(), "en-rewards-8-stock-next-day")
    }
}
