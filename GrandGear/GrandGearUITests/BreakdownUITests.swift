import XCTest

final class BreakdownUITests: XCTestCase {
    private static let halfHoldS = 22.4 + 4
    private static let mileHoldS = 36.0 + 4

    override func setUp() {
        continueAfterFailure = false
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    private func race(_ app: XCUIApplication, holdS: Double = BreakdownUITests.halfHoldS, cabin: Bool? = nil) {
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        if let cabin, app.buttons["view"].isSelected != cabin { app.buttons["view"].tap() }
        gas.press(forDuration: holdS)
        XCTAssertTrue(app.staticTexts["resultTime"].waitForExistence(timeout: 5))
        XCTAssertTrue(any(app, "breakdownMain").waitForExistence(timeout: 10))
    }

    private func breakdown(language: String, locale: String, verdict: String, reserve: String, sameRow: String, cabin: Bool) {
        let app = launch(language: language, locale: locale)
        app.buttons["start"].tap()
        race(app, cabin: cabin)
        XCTAssertTrue(any(app, "breakdownMain").label.contains(reserve), any(app, "breakdownMain").label)
        keep(XCUIScreen.main.screenshot(), "\(language)-1-strip")
        app.buttons["breakdownOpen"].tap()
        keep(XCUIScreen.main.screenshot(), "\(language)-1a-open")
        app.buttons["breakdownBack"].tap()
        XCTAssertTrue(app.buttons["retry"].waitForExistence(timeout: 5))
        app.buttons["breakdownOpen"].tap()
        XCTAssertTrue(app.buttons["breakdownBack"].waitForExistence(timeout: 5))
        XCTAssertEqual(any(app, "breakdownVerdict").label, verdict)
        XCTAssertTrue(any(app, "breakdownSection0").exists)
        XCTAssertTrue(any(app, "breakdownSection1").exists)
        XCTAssertTrue(app.buttons["breakdownLosses"].isSelected)
        keep(XCUIScreen.main.screenshot(), "\(language)-2-losses")
        app.buttons["breakdownCompare"].tap()
        XCTAssertTrue(any(app, "breakdownCompareNote").waitForExistence(timeout: 2))
        keep(XCUIScreen.main.screenshot(), "\(language)-2a-no-compare")
        app.buttons["breakdownBack"].tap()
        XCTAssertTrue(app.buttons["retry"].waitForExistence(timeout: 5))
        app.buttons["retry"].tap()
        race(app, cabin: false)
        app.buttons["breakdownOpen"].tap()
        app.buttons["breakdownCompare"].tap()
        XCTAssertTrue(app.buttons["breakdownCompare"].isSelected)
        XCTAssertEqual(any(app, "breakdownDiff3").label, sameRow)
        keep(XCUIScreen.main.screenshot(), "\(language)-3-compare")
        app.buttons["breakdownBack"].tap()
        app.buttons["toMenu"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        app.buttons["start"].tap()
        race(app)
        app.buttons["breakdownOpen"].tap()
        app.buttons["breakdownCompare"].tap()
        XCTAssertEqual(any(app, "breakdownDiff3").label, sameRow)
        app.buttons["breakdownBack"].tap()
        app.buttons["toMenu"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        app.buttons["distanceMile"].tap()
        app.buttons["start"].tap()
        race(app, holdS: BreakdownUITests.mileHoldS)
        app.buttons["breakdownOpen"].tap()
        app.buttons["breakdownCompare"].tap()
        XCTAssertTrue(any(app, "breakdownCompareNote").waitForExistence(timeout: 2))
        keep(XCUIScreen.main.screenshot(), "\(language)-4-mile-no-compare")
    }

    func testRussianFreeRunShowsTheBreakdownAndComparesWithTheLastRun() {
        breakdown(language: "ru", locale: "ru_RU", verdict: "НАСТРОЙКА", reserve: "Запас", sameRow: "так же", cabin: false)
    }

    func testEnglishFreeRunShowsTheBreakdownAndComparesWithTheLastRun() {
        breakdown(language: "en", locale: "en_US", verdict: "TUNE", reserve: "Reserve", sameRow: "same", cabin: true)
    }

    func testRussianYardDefeatOnTheAutomaticBlamesTheDriving() {
        let app = launch(language: "ru", locale: "ru_RU")
        app.buttons["track"].tap()
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 10))
        app.buttons["campaignStart"].tap()
        race(app)
        XCTAssertTrue(any(app, "resultTitle").label.contains("ПОРАЖЕНИЕ"))
        XCTAssertEqual(any(app, "breakdownMain").label, "ЕЗДА, По лампам 22,05 с: победа на 0,19 с")
        XCTAssertEqual(any(app, "breakdownBiggest").label, "Больше всего: автомат, 4 переключения -0,3 с")
        keep(XCUIScreen.main.screenshot(), "ru-4-yard-strip")
        app.buttons["breakdownOpen"].tap()
        XCTAssertEqual(any(app, "breakdownVerdict").label, "ЕЗДА")
        keep(XCUIScreen.main.screenshot(), "ru-5-yard-losses")
    }

    private func save(cars: String) -> String {
        "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{},"
            + "\"shards\":{},\"consumables\":{},\"owned\":[\"kaze_sx2\",\"apex_ultra\"],\"seed\":\"7\",\"dailyClaims\":5,"
            + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
            + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{\(cars)},"
            + "\"campaign\":{\"won\":[],\"best\":{},\"carStop\":0,\"heat\":{}}}"
    }

    private func startYard(_ app: XCUIApplication) {
        app.buttons["track"].tap()
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 10))
        app.buttons["campaignStart"].tap()
        XCTAssertTrue(app.buttons["gas"].waitForExistence(timeout: 10))
    }

    func testRussianYardDefeatByKnockShowsTheKnockRow() {
        let cells = (0..<64).map { _ in "1.0" }.joined(separator: ",")
        let knock = (0..<64).map { _ in "1.1" }.joined(separator: ",")
        let kaze = "\"kaze_sx2\":{\"flash\":0.5,\"fuel\":[\(cells)],\"ignition\":[\(knock)],\"suspension\":[19122.36,3408.63,0.1],\"gear\":0.0}"
        let app = launch(language: "ru", locale: "ru_RU", save: save(cars: kaze))
        startYard(app)
        race(app)
        XCTAssertTrue(app.staticTexts["knock"].exists)
        XCTAssertTrue(any(app, "breakdownBiggest").label.hasPrefix("Больше всего: ДЕТОНАЦИЯ"), any(app, "breakdownBiggest").label)
        keep(XCUIScreen.main.screenshot(), "ru-6-knock-strip")
        app.buttons["breakdownOpen"].tap()
        XCTAssertEqual(any(app, "breakdownVerdict").label, "НАСТРОЙКА")
        XCTAssertTrue((0..<4).contains { any(app, "breakdownLine1_\($0)").exists && any(app, "breakdownLine1_\($0)").label == "ДЕТОНАЦИЯ" })
        keep(XCUIScreen.main.screenshot(), "ru-7-knock-losses")
    }

    func testRussianManualDefeatNamesAFasterCarOfTheGarage() {
        let app = launch(language: "ru", locale: "ru_RU", save: save(cars: ""))
        startYard(app)
        let auto = app.buttons["auto"]
        if auto.isSelected { auto.tap() }
        XCTAssertFalse(auto.isSelected)
        while !app.staticTexts["resultTime"].exists {
            if app.buttons["gas"].isHittable { app.buttons["gas"].press(forDuration: 3) }
            if app.staticTexts["resultTime"].waitForExistence(timeout: 3) { break }
            if app.buttons["shiftUp"].isHittable { app.buttons["shiftUp"].tap() }
        }
        XCTAssertTrue(any(app, "resultTitle").label.contains("ПОРАЖЕНИЕ"))
        XCTAssertTrue(any(app, "breakdownBiggest").waitForExistence(timeout: 10))
        XCTAssertEqual(any(app, "breakdownBiggest").label, "В гараже есть машина быстрее: Apex Ultra")
        keep(XCUIScreen.main.screenshot(), "ru-8-faster-car")
        app.buttons["breakdownOpen"].tap()
        XCTAssertEqual(any(app, "breakdownVerdict").label, "ЕЗДА")
        keep(XCUIScreen.main.screenshot(), "ru-9-manual-losses")
    }
}
