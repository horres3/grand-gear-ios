import XCTest

final class SettingsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func open(_ app: XCUIApplication) {
        openSpot(app, "settings")
        if !app.buttons["settingsBack"].waitForExistence(timeout: 3) { openSpot(app, "hubSettings") }
        XCTAssertTrue(app.buttons["settingsBack"].waitForExistence(timeout: 5))
    }

    private func pass(language: String, locale: String, title: String, rows: [String], book: String) {
        let app = launch(language: language, locale: locale)
        open(app)
        app.buttons["settingsSound0"].tap()
        app.buttons["settingsTheme0"].tap()
        XCTAssertEqual(label(app, "settingsTitle"), title)
        XCTAssertEqual((0..<8).map { label(app, "settingsRow\($0)") }, rows)
        XCTAssertNotNil(label(app, "settingsVersion").range(of: #"^v\d+\.\d+(\.\d+)?$"#, options: .regularExpression), label(app, "settingsVersion"))
        XCTAssertTrue(app.buttons["settingsLanguage\(language == "ru" ? 0 : 1)"].isSelected)
        XCTAssertTrue(app.buttons["settingsSound0"].isSelected)
        XCTAssertTrue(app.buttons["settingsVibration0"].isSelected)
        XCTAssertFalse(app.buttons["settingsCrashes0"].isSelected)
        keep(XCUIScreen.main.screenshot(), "\(language)-settings-0")

        app.buttons["settingsTheme1"].tap()
        XCTAssertTrue(app.buttons["settingsTheme1"].isSelected)
        app.buttons["settingsGoogle"].tap()
        keep(XCUIScreen.main.screenshot(), "\(language)-settings-1-soon")
        XCTAssertTrue(app.staticTexts["settingsSoon"].waitForNonExistence(timeout: 3))
        app.buttons["settingsTaps0"].tap()
        keep(XCUIScreen.main.screenshot(), "\(language)-settings-1-soon-taps")
        XCTAssertFalse(app.buttons["settingsTaps0"].isSelected)

        app.buttons["settingsSound1"].tap()
        app.buttons["settingsVibration1"].tap()
        XCTAssertTrue(app.buttons["settingsSound1"].isSelected)
        XCTAssertTrue(app.buttons["settingsVibration1"].isSelected)
        keep(XCUIScreen.main.screenshot(), "\(language)-settings-2-off")

        app.buttons["settingsInfobook"].tap()
        XCTAssertTrue(app.buttons["infobookBack"].waitForExistence(timeout: 10))
        XCTAssertEqual(label(app, "infobookPageTitle"), book)
        app.buttons["infobookBack"].tap()
        XCTAssertTrue(app.buttons["settingsSound1"].isSelected)
        app.buttons["settingsBack"].tap()
        XCTAssertTrue(atHub(app, 5))
        Thread.sleep(forTimeInterval: 1)
        keep(XCUIScreen.main.screenshot(), "\(language)-settings-3-street-by-day")

        app.terminate()
        app.launch()
        XCTAssertTrue(atHub(app, 10))
        open(app)
        XCTAssertTrue(app.buttons["settingsSound1"].isSelected)
        XCTAssertTrue(app.buttons["settingsVibration0"].isSelected)
        XCTAssertTrue(app.buttons["settingsTheme1"].isSelected)
        app.buttons["settingsSound0"].tap()
        app.buttons["settingsTheme0"].tap()
        XCTAssertTrue(app.buttons["settingsSound0"].isSelected)
        XCTAssertTrue(app.buttons["settingsTheme0"].isSelected)
        app.buttons["settingsBack"].tap()
    }

    func testRussianSettingsKeepTheSoundAndOpenTheBook() {
        pass(
            language: "ru", locale: "ru_RU", title: "НАСТРОЙКИ",
            rows: ["Тема", "Единицы", "Язык", "Аккаунт", "Инфобук", "Вибрация", "Звук", "Отчёты и статистика"], book: "Старт и заезд"
        )
    }

    func testEnglishSettingsKeepTheSoundAndOpenTheBook() {
        pass(
            language: "en", locale: "en_US", title: "SETTINGS",
            rows: ["Theme", "Units", "Language", "Account", "Infobook", "Vibration", "Sound", "Reports and statistics"], book: "Start and run"
        )
    }
}
