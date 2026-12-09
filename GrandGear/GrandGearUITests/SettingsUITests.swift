import XCTest

final class SettingsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func open(_ app: XCUIApplication) {
        app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["settingsBack"].waitForExistence(timeout: 5))
    }

    private func pass(language: String, locale: String, title: String, rows: [String], soon: String, book: String) {
        let app = launch(language: language, locale: locale)
        open(app)
        XCTAssertEqual(label(app, "settingsTitle"), title)
        XCTAssertEqual((0..<8).map { label(app, "settingsRow\($0)") }, rows)
        XCTAssertEqual(label(app, "settingsVersion"), "v0.1.0")
        XCTAssertTrue(app.buttons["settingsLanguage\(language == "ru" ? 0 : 1)"].isSelected)
        XCTAssertTrue(app.buttons["settingsSound0"].isSelected)
        XCTAssertTrue(app.buttons["settingsVibration0"].isSelected)
        XCTAssertFalse(app.buttons["settingsCrashes0"].isSelected)
        keep(XCUIScreen.main.screenshot(), "\(language)-settings-0")

        app.buttons["settingsTheme1"].tap()
        XCTAssertTrue(app.buttons["settingsTheme1"].isSelected)
        app.buttons["settingsGoogle"].tap()
        XCTAssertEqual(label(app, "settingsSoon"), soon)
        keep(XCUIScreen.main.screenshot(), "\(language)-settings-1-soon")
        XCTAssertTrue(app.staticTexts["settingsSoon"].waitForNonExistence(timeout: 3))
        app.buttons["settingsTaps0"].tap()
        XCTAssertTrue(app.staticTexts["settingsSoon"].waitForExistence(timeout: 2))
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
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 10))
        open(app)
        XCTAssertTrue(app.buttons["settingsSound1"].isSelected)
        XCTAssertTrue(app.buttons["settingsVibration0"].isSelected)
        XCTAssertTrue(app.buttons["settingsTheme0"].isSelected)
        app.buttons["settingsSound0"].tap()
        XCTAssertTrue(app.buttons["settingsSound0"].isSelected)
        app.buttons["settingsBack"].tap()
    }

    func testRussianSettingsKeepTheSoundAndOpenTheBook() {
        pass(
            language: "ru", locale: "ru_RU", title: "НАСТРОЙКИ",
            rows: ["Тема", "Единицы", "Язык", "Аккаунт", "Инфобук", "Вибрация", "Звук", "Отчёты и статистика"], soon: "СКОРО", book: "Старт и заезд"
        )
    }

    func testEnglishSettingsKeepTheSoundAndOpenTheBook() {
        pass(
            language: "en", locale: "en_US", title: "SETTINGS",
            rows: ["Theme", "Units", "Language", "Account", "Infobook", "Vibration", "Sound", "Reports and statistics"], soon: "SOON", book: "Start and run"
        )
    }
}
