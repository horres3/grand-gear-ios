import XCTest

final class DynoUITests: XCTestCase {
    private static let readouts = ["dynoGear", "dynoRpm", "dynoSpeed", "dynoTorque", "dynoPower"]

    override func setUp() {
        continueAfterFailure = false
    }

    private func readouts(_ app: XCUIApplication) -> [String] {
        DynoUITests.readouts.map { label(app, $0) }
    }

    private func column(_ app: XCUIApplication, _ id: String) -> [String] {
        (0..<4).map { label(app, "\(id)\($0)") }
    }

    func testRussianAutoPullDrawsTheChartsAndShowsTheResult() throws {
        let app = launch(language: "ru", locale: "ru_RU")
        app.buttons["garage"].tap()
        app.buttons["dyno"].tap()
        XCTAssertEqual(label(app, "dynoTitle"), "ДИНО-СТЕНД - Kaze SX-2")
        XCTAssertEqual(label(app, "dynoStatus"), "Держите ГАЗ")
        XCTAssertEqual(label(app, "dynoHint"), "ВВЕРХ переключает")
        XCTAssertEqual(readouts(app), ["1", "1500", "13", "-", "-"])
        XCTAssertEqual(DynoUITests.readouts.map { label(app, "\($0)Label") }, ["ПЕРЕДАЧА", "ОБОРОТЫ", "КМ/Ч", "МОМЕНТ, Нм", "МОЩНОСТЬ, кВт / л.с."])
        XCTAssertFalse(app.buttons["dynoUp"].isEnabled)
        XCTAssertEqual(app.buttons["dynoAuto"].label, "АВТО ВЫКЛ")
        XCTAssertFalse(app.staticTexts["dynoPeakTorque"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-dyno-0-open")

        app.buttons["dynoAuto"].tap()
        XCTAssertEqual(app.buttons["dynoAuto"].label, "АВТО ВКЛ")
        XCTAssertEqual(label(app, "dynoHint"), "Коробка автомат")
        keep(XCUIScreen.main.screenshot(), "ru-dyno-1-auto")

        let gas = app.buttons["dynoGas"]
        gas.press(forDuration: 8)
        XCTAssertEqual(label(app, "dynoStatus"), "Прогон идёт")
        XCTAssertFalse(app.staticTexts["dynoHint"].exists)
        XCTAssertEqual(label(app, "dynoTorque"), "-")
        XCTAssertEqual(label(app, "dynoPeakTorque"), "352 Нм / 4020")
        XCTAssertFalse(app.buttons["dynoUp"].isEnabled)
        app.buttons["dynoAuto"].tap()
        XCTAssertEqual(app.buttons["dynoAuto"].label, "АВТО ВКЛ")
        keep(XCUIScreen.main.screenshot(), "ru-dyno-2-released")

        gas.press(forDuration: 30)
        XCTAssertEqual(label(app, "dynoResultTitle"), "Прогон завершён")
        XCTAssertEqual(label(app, "dynoResultTorque"), "352 Нм при 4020 об/мин")
        XCTAssertTrue(label(app, "dynoResultPower").hasPrefix("179 кВт (240 л.с.) при 58"), label(app, "dynoResultPower"))
        XCTAssertEqual(column(app, "dynoShift"), ["1 > 2", "2 > 3", "3 > 4", "4 > 5"])
        XCTAssertEqual(label(app, "dynoYours0"), "6998")
        XCTAssertEqual(column(app, "dynoBest"), ["7200 (отсечка)", "7120", "6760", "6780"])
        XCTAssertEqual(label(app, "dynoDiff0"), "-202")
        XCTAssertFalse(app.staticTexts["dynoShift4"].exists)
        XCTAssertEqual(label(app, "dynoNote"), "По кривым тяги, без учёта паузы переключения и инерции.")
        XCTAssertEqual(label(app, "dynoStatus"), "Прогон завершён")
        keep(XCUIScreen.main.screenshot(), "ru-dyno-3-result")

        app.buttons["dynoAgain"].tap()
        XCTAssertFalse(app.staticTexts["dynoResultTitle"].exists)
        XCTAssertEqual(label(app, "dynoStatus"), "Держите ГАЗ")
        XCTAssertEqual(app.buttons["dynoAuto"].label, "АВТО ВКЛ")
        XCTAssertEqual(readouts(app), ["1", "1500", "13", "-", "-"])
        XCTAssertFalse(app.staticTexts["dynoPeakTorque"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-dyno-4-again")

        app.buttons["dynoBack"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")
        XCTAssertEqual(label(app, "balance"), "1 000")
    }

    func testEnglishManualPullShiftsOnTheLimiterAndComparesWithTheBestPoints() throws {
        let app = launch(language: "en", locale: "en_US")
        app.buttons["garage"].tap()
        app.buttons["dyno"].tap()
        XCTAssertEqual(label(app, "dynoTitle"), "DYNO - Kaze SX-2")
        XCTAssertEqual(label(app, "dynoStatus"), "Hold GAS")
        XCTAssertEqual(label(app, "dynoHint"), "Press UP to shift")
        XCTAssertEqual(app.buttons["dynoAuto"].label, "AUTO OFF")
        XCTAssertEqual(DynoUITests.readouts.map { label(app, "\($0)Label") }, ["GEAR", "RPM", "KM/H", "TORQUE, Nm", "POWER, kW / hp"])
        keep(XCUIScreen.main.screenshot(), "en-dyno-0-open")

        let gas = app.buttons["dynoGas"]
        let up = app.buttons["dynoUp"]
        for (gear, hold) in [4.0, 5, 7, 10].enumerated() {
            gas.press(forDuration: hold)
            XCTAssertEqual(label(app, "dynoRpm"), "7200")
            XCTAssertEqual(label(app, "dynoLimiter"), "LIMITER")
            XCTAssertTrue(up.isEnabled)
            if gear == 0 { keep(XCUIScreen.main.screenshot(), "en-dyno-1-limiter") }
            up.tap()
            XCTAssertEqual(label(app, "dynoGear"), String(gear + 2))
        }
        XCTAssertFalse(up.isEnabled)
        XCTAssertEqual(label(app, "dynoStatus"), "Pull in progress")
        keep(XCUIScreen.main.screenshot(), "en-dyno-2-last-gear")

        gas.press(forDuration: 15)
        XCTAssertEqual(label(app, "dynoResultTitle"), "Pull finished")
        XCTAssertTrue(label(app, "dynoResultTorque").hasPrefix("352 Nm at "), label(app, "dynoResultTorque"))
        XCTAssertTrue(label(app, "dynoResultPower").hasPrefix("179 kW (240 hp) at 58"), label(app, "dynoResultPower"))
        XCTAssertEqual(column(app, "dynoShift"), ["1 > 2", "2 > 3", "3 > 4", "4 > 5"])
        XCTAssertEqual(column(app, "dynoYours"), ["7200", "7200", "7200", "7200"])
        XCTAssertEqual(column(app, "dynoBest"), ["7200 (limiter)", "7120", "6760", "6780"])
        XCTAssertEqual(column(app, "dynoDiff"), ["0", "+80", "+440", "+420"])
        XCTAssertEqual(label(app, "dynoNote"), "By thrust curves, ignoring the shift pause and inertia.")
        keep(XCUIScreen.main.screenshot(), "en-dyno-3-result")

        app.buttons["dynoClose"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")
        XCTAssertEqual(label(app, "balance"), "1,000")
    }
}
