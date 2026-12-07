import XCTest

final class GearboxRunUITests: XCTestCase {
    private static let raceHoldS = 27.0
    private static let shiftWaitS = 5.0

    override func setUp() {
        continueAfterFailure = false
    }

    private func save(gears: Int, owned: [String]) -> String {
        let cars = owned.map { "\"\($0)\"" }.joined(separator: ",")
        return "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{\"final_drive_gear\":[\(gears),0,0]},"
            + "\"shards\":{},\"consumables\":{},\"owned\":[\(cars)],\"seed\":\"7\",\"dailyClaims\":5,"
            + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
            + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{}}"
    }

    private func enter(_ app: XCUIApplication) {
        app.buttons["part1"].tap()
        app.buttons["enterConfirm"].tap()
        XCTAssertTrue(app.staticTexts["gearboxTitle"].waitForExistence(timeout: 5))
    }

    private func shift(_ app: XCUIApplication, _ done: Int, of total: Int) {
        app.buttons["gearboxButton"].tap()
        if done == total {
            XCTAssertTrue(app.staticTexts["gearboxOutcome"].waitForExistence(timeout: GearboxRunUITests.shiftWaitS))
            return
        }
        let hits = app.staticTexts["gearboxHits"]
        let reached = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "\(done) / \(total)"), object: hits)
        XCTAssertEqual(XCTWaiter().wait(for: [reached], timeout: GearboxRunUITests.shiftWaitS), .completed, "shift \(done)")
    }

    private func run(_ app: XCUIApplication, shifts: Int) {
        app.buttons["gearboxButton"].tap()
        for done in 1...shifts { shift(app, done, of: shifts) }
    }

    private func raceTime(_ app: XCUIApplication) -> String {
        app.buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: GearboxRunUITests.raceHoldS)
        let time = label(app, "resultTime")
        keep(XCUIScreen.main.screenshot(), "ru-gearbox-6-race")
        app.buttons["retry"].tap()
        XCTAssertTrue(gas.waitForExistence(timeout: 5))
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        return time
    }

    func testRussianPurpleRunPauseLeaveKeptAndTheNewGearsDriveTheRace() throws {
        let app = launch(language: "ru", locale: "ru_RU", save: save(gears: 3, owned: ["kaze_sx2"]), gearboxHits: "PPPB")
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock1"), "В наличии: 3")
        enter(app)
        XCTAssertEqual(label(app, "gearboxTitle"), "ОБКАТКА КОРОБКИ: Kaze SX-2")
        XCTAssertEqual(app.buttons["gearboxButton"].label, "СТАРТ")
        XCTAssertEqual(label(app, "gearboxGear"), "ПЕРЕДАЧА 1 > 2")
        XCTAssertEqual(label(app, "gearboxAttempts"), "Осталось попыток: 2")
        XCTAssertEqual(label(app, "gearboxRule"), "Все переключения в зоне: 30 %. Точные все, кроме 1: 50 %.")
        XCTAssertEqual(label(app, "gearboxLegend0"), "КРАСНАЯ: отсечка, сгорит")
        XCTAssertEqual(label(app, "gearboxLegend3"), "СИРЕНЕВАЯ: точно")
        XCTAssertEqual(label(app, "gearboxHits"), "0 / 4")
        XCTAssertEqual(label(app, "gearboxTick0"), "900")
        keep(XCUIScreen.main.screenshot(), "ru-gearbox-0-start")

        app.buttons["gearboxBack"].tap()
        XCTAssertEqual(label(app, "gearboxLeaveTitle"), "Выйти в гараж?")
        XCTAssertEqual(label(app, "gearboxLeaveText"), "Шестерня уже потрачена: передачи останутся прежними.")
        keep(XCUIScreen.main.screenshot(), "ru-gearbox-1-leave")
        app.buttons["gearboxStay"].tap()
        XCTAssertFalse(app.staticTexts["gearboxLeaveTitle"].exists)

        app.buttons["gearboxButton"].tap()
        XCTAssertEqual(app.buttons["gearboxButton"].label, "ПЕРЕКЛЮЧИТЬ")
        shift(app, 1, of: 4)
        XCTAssertEqual(label(app, "gearboxGear"), "ПЕРЕДАЧА 2 > 3")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["gearboxPaused"].waitForExistence(timeout: 5))
        keep(XCUIScreen.main.screenshot(), "ru-gearbox-2-paused")
        app.buttons["gearboxResume"].tap()
        XCTAssertFalse(app.staticTexts["gearboxPaused"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-gearbox-3-running")
        for done in 2...4 { shift(app, done, of: 4) }
        XCTAssertEqual(label(app, "gearboxOutcome"), "Точная обкатка: коробка на 50 % потенциала.")
        XCTAssertEqual(label(app, "gearboxPotential"), "Потенциал коробки")
        XCTAssertEqual(label(app, "gearboxHalfLabel"), "Полмили")
        XCTAssertEqual(label(app, "gearboxMileLabel"), "Миля")
        let half = label(app, "gearboxHalf")
        let parts = half.components(separatedBy: " > ")
        XCTAssertEqual(parts.count, 2, half)
        XCTAssertTrue(half.hasSuffix(" с"), half)
        XCTAssertTrue(label(app, "gearboxMile").contains(" > "))
        XCTAssertFalse(app.staticTexts["gearboxAwd"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-gearbox-4-result")
        app.buttons["gearboxExit"].tap()
        XCTAssertEqual(label(app, "stock1"), "В наличии: 2")

        enter(app)
        run(app, shifts: 4)
        XCTAssertEqual(label(app, "gearboxKept"), "На машине коробка не хуже: она осталась.")
        XCTAssertFalse(app.staticTexts["gearboxHalf"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-gearbox-5-kept")
        app.buttons["gearboxExit"].tap()
        XCTAssertEqual(label(app, "stock1"), "В наличии: 1")

        enter(app)
        app.buttons["gearboxBack"].tap()
        app.buttons["gearboxGo"].tap()
        XCTAssertEqual(label(app, "stock1"), "В наличии: 0")

        app.buttons["garageBack"].tap()
        let now = try XCTUnwrap(parts.last)
        XCTAssertEqual(raceTime(app), now)
    }

    func testEnglishAllWheelDriveBlueRunShowsTheNoteAndNoGearsOffersToBuy() {
        let app = launch(language: "en", locale: "en_US", save: save(gears: 1, owned: ["kaze_sx2", "horizon_gtx"]), gearboxHits: "BBBBB")
        app.buttons["garage"].tap()
        for _ in 0..<3 { app.buttons["garageNext"].tap() }
        XCTAssertEqual(label(app, "garageCar"), "Horizon GT-X")
        enter(app)
        XCTAssertEqual(label(app, "gearboxTitle"), "GEARBOX RUN-IN: Horizon GT-X")
        XCTAssertEqual(app.buttons["gearboxButton"].label, "START")
        XCTAssertEqual(label(app, "gearboxHits"), "0 / 5")
        XCTAssertEqual(label(app, "gearboxTick4"), "8,000")
        keep(XCUIScreen.main.screenshot(), "en-gearbox-0-start")
        run(app, shifts: 5)
        XCTAssertEqual(label(app, "gearboxOutcome"), "A good run-in: the gearbox at 30 % of its potential.")
        XCTAssertEqual(label(app, "gearboxAwd"), "All-wheel drive: the gearbox barely changes the time")
        XCTAssertEqual(label(app, "gearboxHalfLabel"), "Half mile")
        XCTAssertTrue(label(app, "gearboxHalf").hasSuffix(" s"))
        keep(XCUIScreen.main.screenshot(), "en-gearbox-1-result")
        app.buttons["gearboxExit"].tap()
        XCTAssertEqual(label(app, "stock1"), "In stock: 0")

        app.buttons["part1"].tap()
        XCTAssertEqual(label(app, "offerName"), "Final Drive Gear")
        app.buttons["buyCancel"].tap()
        XCTAssertFalse(app.staticTexts["gearboxTitle"].exists)
        XCTAssertEqual(label(app, "balance"), "500")
    }
}
