import XCTest

final class InfobookUITests: XCTestCase {
    private static let halfHoldS = 22.4 + 4
    private static let parts = "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{\"ecu_connector\":[1,0,0],\"final_drive_gear\":[6,0,0],\"suspension_spring\":[1,0,0]},"
        + "\"shards\":{},\"consumables\":{},\"owned\":[\"kaze_sx2\"],\"seed\":\"7\",\"dailyClaims\":5,"
        + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
        + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{}}"

    override func setUp() {
        continueAfterFailure = false
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    private func page(_ app: XCUIApplication, _ i: Int, _ title: String, _ shot: String) {
        app.buttons["infobookPage\(i)"].tap()
        XCTAssertTrue(app.buttons["infobookPage\(i)"].isSelected)
        XCTAssertEqual(label(app, "infobookPageTitle"), title)
        keep(XCUIScreen.main.screenshot(), shot)
    }

    private func readBook(_ language: String, _ locale: String, names: [String], lamps: String, autoTime: String, sixty: String, sixtyLimit: String, king: String) {
        let app = launch(language: language, locale: locale)
        app.buttons["settings"].tap()
        app.buttons["settingsInfobook"].tap()
        XCTAssertTrue(app.buttons["infobookBack"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["infobookPage0"].isSelected)
        XCTAssertTrue(label(app, "infobookCar").hasPrefix("Kaze SX-2"), label(app, "infobookCar"))
        XCTAssertEqual(label(app, "infobookPageTitle"), names[0])
        XCTAssertEqual(label(app, "infobookSplit3"), lamps)
        XCTAssertEqual(any(app, "infobookLine3").exists, true)
        keep(XCUIScreen.main.screenshot(), "\(language)-book-0")
        page(app, 1, names[1], "\(language)-book-1")
        XCTAssertEqual((0..<3).map { label(app, "infobookLamp\($0)") }, ["6100", "6350", "6600"])
        XCTAssertTrue(label(app, "infobookLimiter").hasSuffix("7200"), label(app, "infobookLimiter"))
        XCTAssertEqual(label(app, "infobookHalfLamps"), lamps)
        XCTAssertEqual(label(app, "infobookHalfAuto"), autoTime)
        page(app, 2, names[2], "\(language)-book-2")
        XCTAssertTrue(label(app, "infobookShare").hasSuffix("0 %") || label(app, "infobookShare").hasSuffix("0%"), label(app, "infobookShare"))
        page(app, 3, names[3], "\(language)-book-3")
        page(app, 4, names[4], "\(language)-book-4")
        XCTAssertEqual(label(app, "infobookSixtyNow"), sixty)
        XCTAssertEqual(label(app, "infobookSixtyLimit"), sixtyLimit)
        page(app, 5, names[5], "\(language)-book-5")
        XCTAssertEqual(label(app, "infobookMerge"), "5 > 1")
        page(app, 6, names[6], "\(language)-book-6")
        XCTAssertEqual(label(app, "infobookKing0"), king)
        page(app, 7, names[7], "\(language)-book-7")
        app.buttons["infobookBack"].tap()
        app.buttons["settingsBack"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
    }

    func testRussianBookShowsTheNumbersOfTheKaze() {
        readBook(
            "ru", "ru_RU",
            names: ["Старт и заезд", "Переключения", "Прошивка ЭБУ", "Обкатка коробки", "Стенд подвески", "Детали и слияние", "Кампания и остывание", "Разбор заезда"],
            lamps: "22,05 с", autoTime: "22,32 с", sixty: "60 футов сейчас: 2,73 с", sixtyLimit: "На пределе: 2,58 с", king: "Король двора"
        )
    }

    func testEnglishBookShowsTheNumbersOfTheKaze() {
        let app = launch(language: "en", locale: "en_US")
        app.buttons["settings"].tap()
        app.buttons["settingsInfobook"].tap()
        XCTAssertTrue(app.buttons["infobookBack"].waitForExistence(timeout: 10))
        var names: [String] = []
        for i in 0..<8 {
            app.buttons["infobookPage\(i)"].tap()
            names.append(label(app, "infobookPageTitle"))
            keep(XCUIScreen.main.screenshot(), "en-book-\(i)")
        }
        XCTAssertEqual(names.count, Set(names).count)
        app.buttons["infobookPage1"].tap()
        XCTAssertEqual(label(app, "infobookHalfLamps"), "22.05 s")
        XCTAssertEqual(label(app, "infobookHalfAuto"), "22.32 s")
        app.buttons["infobookBack"].tap()
        app.buttons["settingsBack"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
    }

    private func help(_ app: XCUIApplication, _ title: String, _ shot: String, back: String) {
        XCTAssertTrue(app.buttons["help"].waitForExistence(timeout: 5))
        keep(XCUIScreen.main.screenshot(), shot + "-help")
        app.buttons["help"].tap()
        XCTAssertTrue(app.buttons["infobookBack"].waitForExistence(timeout: 10))
        XCTAssertEqual(label(app, "infobookPageTitle"), title)
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["infobookBack"].tap()
        XCTAssertTrue(any(app, back).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["infobookBack"].exists)
    }

    func testRussianEveryMiniGameOpensItsOwnPage() {
        let app = launch(language: "ru", locale: "ru_RU", save: InfobookUITests.parts)
        app.buttons["garage"].tap()
        app.buttons["part0"].tap()
        app.buttons["enterNovice"].tap()
        help(app, "Прошивка ЭБУ", "ru-help-flash", back: "flashPaused")
        app.buttons["flashResume"].tap()
        app.buttons["flashBack"].tap()
        app.buttons["flashGo"].tap()

        XCTAssertTrue(app.buttons["part1"].waitForExistence(timeout: 5))
        app.buttons["part1"].tap()
        app.buttons["enterConfirm"].tap()
        help(app, "Обкатка коробки", "ru-help-gearbox", back: "gearboxTitle")
        app.buttons["gearboxButton"].tap()
        XCTAssertFalse(app.buttons["help"].exists)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["gearboxPaused"].waitForExistence(timeout: 5))
        help(app, "Обкатка коробки", "ru-help-gearbox-paused", back: "gearboxPaused")
        app.buttons["gearboxResume"].tap()
        app.buttons["gearboxBack"].tap()
        if app.buttons["gearboxGo"].waitForExistence(timeout: 2) { app.buttons["gearboxGo"].tap() }

        XCTAssertTrue(app.buttons["part2"].waitForExistence(timeout: 5))
        app.buttons["part2"].tap()
        app.buttons["enterConfirm"].tap()
        help(app, "Стенд подвески", "ru-help-rig", back: "rigTitle")
        app.buttons["rigBack"].tap()
        if app.buttons["rigGo"].waitForExistence(timeout: 2) { app.buttons["rigGo"].tap() }

        XCTAssertTrue(app.buttons["stock"].waitForExistence(timeout: 5))
        app.buttons["stock"].tap()
        app.buttons["chip10"].tap()
        help(app, "Детали и слияние", "ru-help-merge", back: "mergeGoal")
    }

    func testRussianStageOneOpensTheEcuPage() {
        let app = launch(language: "ru", locale: "ru_RU", tuneRuns: 0)
        app.buttons["garage"].tap()
        app.buttons["buy0"].tap()
        app.buttons["buyConfirm"].tap()
        app.buttons["part0"].tap()
        app.buttons["enterMaster"].tap()
        XCTAssertTrue(app.staticTexts["tuneTitle"].waitForExistence(timeout: 5))
        help(app, "Прошивка ЭБУ", "ru-help-tune", back: "tuneTitle")
    }

    func testRussianABreakdownLineOpensThePageAboutIt() {
        let app = launch(language: "ru", locale: "ru_RU")
        app.buttons["track"].tap()
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 10))
        app.buttons["campaignStart"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: InfobookUITests.halfHoldS)
        XCTAssertTrue(any(app, "breakdownOpen").waitForExistence(timeout: 10))
        app.buttons["breakdownOpen"].tap()
        XCTAssertTrue(app.buttons["breakdownHelp0_0"].waitForExistence(timeout: 5))
        keep(XCUIScreen.main.screenshot(), "ru-help-breakdown-rows")
        app.buttons["breakdownHelp0_0"].tap()
        XCTAssertTrue(app.buttons["infobookBack"].waitForExistence(timeout: 10))
        XCTAssertEqual(label(app, "infobookPageTitle"), "Переключения")
        keep(XCUIScreen.main.screenshot(), "ru-help-breakdown-page")
        app.buttons["infobookBack"].tap()
        XCTAssertTrue(app.buttons["breakdownBack"].waitForExistence(timeout: 5))
        app.buttons["breakdownHelp1_2"].tap()
        XCTAssertEqual(label(app, "infobookPageTitle"), "Стенд подвески")
        app.buttons["infobookBack"].tap()
        app.buttons["breakdownBack"].tap()
        XCTAssertTrue(app.buttons["retry"].waitForExistence(timeout: 5))
    }
}
