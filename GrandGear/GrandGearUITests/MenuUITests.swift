import XCTest

final class MenuUITests: XCTestCase {
    private static let cars = ["Kaze SX-2", "Apex Ultra", "Zephyr 3.7", "Horizon GT-X", "Vanguard V8"]
    private static let leaveHoldS = 2.0

    override func setUp() {
        continueAfterFailure = false
    }

    private func keep(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launch(_ language: String, _ locale: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale, "-save", "\"\"", "-skipPrologue", "YES"]
        app.launch()
        XCTAssertTrue(atHub(app, 10))
        return app
    }

    private func card(_ app: XCUIApplication) -> [String] {
        [app.staticTexts["carName"].label, app.staticTexts["carSpecs"].label] + (0..<3).map { app.staticTexts["stat\($0)"].label }
    }

    private func cycle(_ language: String, _ locale: String, gearWords: [String]) {
        let app = launch(language, locale)
        XCTAssertFalse(app.buttons["start"].exists)
        menu(app)
        XCTAssertTrue(app.buttons["distanceHalf"].isSelected)
        var cards: [[String]] = []
        for (index, name) in MenuUITests.cars.enumerated() {
            let now = card(app)
            XCTAssertEqual(now[0], name)
            XCTAssertTrue(gearWords.contains { now[1].contains($0) }, now[1])
            cards.append(now)
            keep("\(language)-menu-\(index)")
            menu(app).buttons["carNext"].tap()
        }
        XCTAssertEqual(card(app), cards[0])
        for index in MenuUITests.cars.indices.reversed() {
            menu(app).buttons["carPrev"].tap()
            XCTAssertEqual(card(app), cards[index])
        }
        for field in 1..<5 {
            XCTAssertGreaterThan(Set(cards.map { $0[field] }).count, 1, "field \(field) is the same on every car")
        }
        menu(app).buttons["distanceMile"].tap()
        XCTAssertTrue(app.buttons["distanceMile"].isSelected)
        XCTAssertFalse(app.buttons["distanceHalf"].isSelected)
        menu(app).buttons["distanceHalf"].tap()
        XCTAssertTrue(app.buttons["distanceHalf"].isSelected)
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["freeRace"].waitForExistence(timeout: 5))
        app.buttons["back"].tap()
        XCTAssertTrue(atHub(app, 5))
    }

    func testRussianMenuTurnsThroughAllFiveCarsBothWaysAndTheWholeCardChanges() {
        cycle("ru", "ru_RU", gearWords: ["передачи", "передач"])
    }

    func testEnglishMenuTurnsThroughAllFiveCarsBothWaysAndTheWholeCardChanges() {
        cycle("en", "en_US", gearWords: ["gears"])
    }

    func testBackLeavesAtOnceBeforeTheStartAndTheLeaveQuestionGoesAwayAfterTwoSeconds() {
        let app = launch("en", "en_US")
        for _ in 0..<5 {
            menu(app).buttons["start"].tap()
            XCTAssertTrue(app.buttons["gas"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts["problem"].exists)
            app.buttons["back"].tap()
            XCTAssertTrue(atHub(app, 5))
        }
        menu(app).buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: 1.5)
        let back = app.buttons["back"]
        back.tap()
        XCTAssertTrue(back.isSelected)
        Thread.sleep(forTimeInterval: MenuUITests.leaveHoldS + 0.5)
        XCTAssertFalse(back.isSelected)
        XCTAssertFalse(app.buttons["start"].exists)
        back.tap()
        XCTAssertTrue(back.isSelected)
        back.tap()
        XCTAssertTrue(atHub(app, 5))
    }

    func testTheRaceStandsWhileTheAppIsInTheBackground() {
        let app = launch("ru", "ru_RU")
        menu(app).buttons["carPrev"].tap()
        menu(app).buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: 3)
        keep("ru-background-0-before")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 4)
        app.activate()
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        keep("ru-background-1-after")
        XCTAssertFalse(app.staticTexts["resultTime"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists)
        app.buttons["view"].tap()
        keep("ru-background-2-cockpit-vanguard")
        app.buttons["view"].tap()
    }
}
