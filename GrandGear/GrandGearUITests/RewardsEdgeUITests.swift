import XCTest

final class RewardsEdgeUITests: XCTestCase {
    private static let raceHoldS = 27.0
    private static let soonGoneS = 2.0
    private static let readyBox = "{\"kind\":\"BRONZE\",\"seed\":\"1\",\"grantedAt\":1,\"readyAt\":2}"
    private static let openingBox = "{\"kind\":\"BRONZE\",\"seed\":\"2\",\"grantedAt\":1,\"readyAt\":4000000000000000}"
    private static let waitingBox = "{\"kind\":\"BRONZE\",\"seed\":\"3\",\"grantedAt\":1,\"readyAt\":0}"

    override func setUp() {
        continueAfterFailure = false
    }

    private static func save(parts: String = "{}", shards: String = "{}", dailyClaims: Int = 0, boxes: [String?] = [nil, nil, nil, nil]) -> String {
        "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":\(parts),\"shards\":\(shards),\"consumables\":{},\"owned\":[\"kaze_sx2\"],\"seed\":\"7\","
            + "\"dailyClaims\":\(dailyClaims),\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,"
            + "\"boxes\":[\(boxes.map { $0 ?? "null" }.joined(separator: ","))],\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{}}"
    }

    private func openBoxes(_ app: XCUIApplication) {
        app.buttons["rewards"].tap()
        XCTAssertTrue(app.buttons["tabBoxes"].waitForExistence(timeout: 5))
        app.buttons["tabBoxes"].tap()
    }

    private func backToTheApp(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        app.activate()
    }

    private func race(_ app: XCUIApplication) {
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: RewardsEdgeUITests.raceHoldS)
        XCTAssertTrue(app.staticTexts["resultBalance"].waitForExistence(timeout: 10))
    }

    func testRussianFullSlotsQueueTheSilverBoxSaySoonAndARaceGivesNoBox() {
        let full = [RewardsEdgeUITests.openingBox, RewardsEdgeUITests.waitingBox, RewardsEdgeUITests.waitingBox, RewardsEdgeUITests.waitingBox]
        let app = launch(language: "ru", locale: "ru_RU", save: RewardsEdgeUITests.save(dailyClaims: 5, boxes: full))
        XCTAssertEqual(label(app, "menuBox"), "слоты заняты")
        keep(XCUIScreen.main.screenshot(), "ru-edge-0-menu-full")
        app.buttons["rewards"].tap()
        app.buttons["claim"].tap()
        XCTAssertEqual(label(app, "streak"), "Серия: 6 из 7")
        keep(XCUIScreen.main.screenshot(), "ru-edge-1-day6")
        app.buttons["tabBoxes"].tap()
        XCTAssertEqual(label(app, "boxesHint"), "Ждут свободного слота: 1")
        let soon = app.staticTexts["СКОРО"]
        app.buttons["slot0"].tap()
        XCTAssertTrue(soon.exists)
        keep(XCUIScreen.main.screenshot(), "ru-edge-2-soon")
        Thread.sleep(forTimeInterval: RewardsEdgeUITests.soonGoneS)
        XCTAssertFalse(soon.exists)
        app.buttons["slot1"].tap()
        XCTAssertTrue(soon.exists)
        app.buttons["rewardsBack"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        XCTAssertFalse(soon.exists)

        app.buttons["start"].tap()
        race(app)
        XCTAssertEqual(label(app, "resultBox"), "Нет слота бокса")
        XCTAssertEqual(label(app, "resultBalance"), "Баланс 600")
        keep(XCUIScreen.main.screenshot(), "ru-edge-3-result-no-slot")
        app.buttons["toMenu"].tap()
        XCTAssertEqual(label(app, "balance"), "600")
        openBoxes(app)
        XCTAssertEqual((0..<4).map { label(app, "slotKind\($0)") }, ["БРОНЗОВЫЙ", "БРОНЗОВЫЙ", "БРОНЗОВЫЙ", "БРОНЗОВЫЙ"])
        XCTAssertEqual(label(app, "boxesHint"), "Ждут свободного слота: 1")
    }

    func testEnglishTheBackgroundDuringTheRevealGivesTheBoxOnceAndTheSecondRaceGivesNoBox() throws {
        var app = launch(language: "en", locale: "en_US", save: RewardsEdgeUITests.save(boxes: [RewardsEdgeUITests.readyBox, nil, nil, nil]))
        XCTAssertEqual(label(app, "balance"), "500")
        openBoxes(app)
        XCTAssertTrue(app.buttons["slot0"].isSelected)
        app.buttons["slot0"].tap()
        backToTheApp(app)
        XCTAssertEqual(label(app, "revealTitle"), "BRONZE BOX")
        let credits = label(app, "revealLine0")
        keep(XCUIScreen.main.screenshot(), "en-edge-0-reveal-after-background")
        let paid = try XCTUnwrap(Int(credits.filter(\.isNumber)), credits)
        XCTAssertTrue((100...200).contains(paid), credits)
        app.buttons["revealClose"].tap()
        XCTAssertEqual(label(app, "slotEmpty0"), "EMPTY")
        app.buttons["rewardsBack"].tap()
        XCTAssertEqual(label(app, "balance"), String(500 + paid))
        app.terminate()

        app = launch(language: "en", locale: "en_US", save: nil)
        XCTAssertEqual(label(app, "balance"), String(500 + paid))
        openBoxes(app)
        XCTAssertEqual(label(app, "slotEmpty0"), "EMPTY")
        app.buttons["rewardsBack"].tap()

        app.buttons["start"].tap()
        race(app)
        XCTAssertEqual(label(app, "resultBox"), "Bronze box")
        app.buttons["retry"].tap()
        race(app)
        XCTAssertEqual(label(app, "resultBalance"), "Balance \(500 + paid + 200)")
        XCTAssertFalse(app.staticTexts["resultBox"].exists)
        keep(XCUIScreen.main.screenshot(), "en-edge-1-second-race")
    }

    private func openMerge(_ language: String, _ locale: String) -> XCUIApplication {
        let app = launch(language: language, locale: locale, save: RewardsEdgeUITests.save(parts: "{\"final_drive_gear\":[5,0,0]}"))
        app.buttons["garage"].tap()
        app.buttons["stock"].tap()
        XCTAssertTrue(app.buttons["chip10"].isSelected)
        app.buttons["chip10"].tap()
        XCTAssertTrue(app.buttons["mergeAction"].waitForExistence(timeout: 5))
        return app
    }

    private func missKeepsTheParts(_ app: XCUIApplication) {
        let action = app.buttons["mergeAction"]
        XCTAssertTrue(action.waitFor(label: "НА СКЛАД"))
        XCTAssertFalse(label(app, "mergeResult").isEmpty)
        action.tap()
        XCTAssertEqual(label(app, "count10"), "x5")
        XCTAssertEqual(label(app, "count11"), "x0")
        XCTAssertTrue(label(app, "stockNote").hasPrefix("Слияние через "))
        XCTAssertFalse(app.buttons["chip10"].isSelected)
    }

    func testRussianMergeBackWaitsForTheSweepToEnd() {
        let app = openMerge("ru", "ru_RU")
        let action = app.buttons["mergeAction"]
        XCTAssertEqual(action.label, "СТАРТ")
        action.tap()
        app.buttons["mergeBack"].tap()
        XCTAssertTrue(app.staticTexts["mergeGoal"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-edge-4-back-during-sweep")
        missKeepsTheParts(app)
    }

    func testRussianASweepLeftInTheBackgroundEndsOnceAsAMiss() {
        let app = openMerge("ru", "ru_RU")
        app.buttons["mergeAction"].tap()
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        app.activate()
        XCTAssertTrue(app.buttons["mergeAction"].waitForExistence(timeout: 5))
        keep(XCUIScreen.main.screenshot(), "ru-edge-5-sweep-after-background")
        missKeepsTheParts(app)
    }

    func testEnglishAFullStockKeepsTheShardsAndSaysSo() {
        let app = launch(language: "en", locale: "en_US", save: RewardsEdgeUITests.save(parts: "{\"suspension_spring\":[999,0,0]}", shards: "{\"suspension_spring\":3}"))
        app.buttons["garage"].tap()
        app.buttons["stock"].tap()
        XCTAssertEqual(label(app, "count20"), "x999")
        XCTAssertTrue(app.buttons["assemble2"].isSelected)
        app.buttons["assemble2"].tap()
        XCTAssertEqual(label(app, "stockNote"), "The stock of this part is full")
        XCTAssertEqual(label(app, "count20"), "x999")
        XCTAssertEqual(label(app, "shards2"), "3 / 3")
        keep(XCUIScreen.main.screenshot(), "en-edge-6-stock-full")
    }

    func testEnglishASpoiltSaveStartsANewGameEachTime() {
        var app = launch(language: "en", locale: "en_US", save: "not a save")
        XCTAssertEqual(label(app, "balance"), "1,000")
        app.terminate()
        app = launch(language: "en", locale: "en_US", save: "{\"version\":1,\"economy\":")
        XCTAssertEqual(label(app, "balance"), "1,000")
        keep(XCUIScreen.main.screenshot(), "en-edge-7-spoilt-save")
    }
}

private extension XCUIElement {
    func waitFor(label: String) -> Bool {
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: self)
        return XCTWaiter.wait(for: [done], timeout: 5) == .completed
    }
}
