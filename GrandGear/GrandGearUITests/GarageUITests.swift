import XCTest

final class GarageUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func label(_ app: XCUIApplication, _ id: String) -> String {
        let text = app.staticTexts[id]
        XCTAssertTrue(text.waitForExistence(timeout: 5), id)
        return text.label
    }

    func testRussianGarageSellsAConnectorOnceAndRefusesTheGear() throws {
        let app = launch(language: "ru", locale: "ru_RU")
        XCTAssertEqual(label(app, "balance"), "1 000")
        XCTAssertEqual(label(app, "menuReward"), "+100 кредитов")
        XCTAssertEqual(label(app, "menuRewardsLeft"), "5 из 5")
        keep(XCUIScreen.main.screenshot(), "ru-garage-0-menu")

        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")
        XCTAssertEqual(label(app, "balance"), "1 000")
        for card in 0..<3 { XCTAssertEqual(label(app, "stock\(card)"), "В наличии: 0") }
        XCTAssertFalse(app.buttons["buy3"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-garage-1-garage")

        app.buttons["buy1"].tap()
        XCTAssertEqual(label(app, "offerName"), "Шестерня главной пары")
        XCTAssertEqual(label(app, "offerMissing"), "Не хватает 100 кредитов")
        keep(XCUIScreen.main.screenshot(), "ru-garage-2-not-enough")
        app.buttons["buyConfirm"].tap()
        XCTAssertTrue(app.staticTexts["offerMissing"].exists)
        app.buttons["buyCancel"].tap()
        XCTAssertEqual(label(app, "balance"), "1 000")
        XCTAssertEqual(label(app, "stock1"), "В наличии: 0")

        app.buttons["buy0"].tap()
        XCTAssertEqual(label(app, "offerPrice"), "750")
        XCTAssertEqual(label(app, "offerBalance"), "1 000")
        XCTAssertEqual(label(app, "offerAfter"), "250")
        XCTAssertEqual(label(app, "offerStock"), "0 > 1")
        keep(XCUIScreen.main.screenshot(), "ru-garage-3-offer")
        app.buttons["buyCancel"].tap()
        XCTAssertEqual(label(app, "balance"), "1 000")
        XCTAssertEqual(label(app, "stock0"), "В наличии: 0")

        app.buttons["buy0"].tap()
        app.buttons["buyConfirm"].doubleTap()
        keep(XCUIScreen.main.screenshot(), "ru-garage-4-bought")
        XCTAssertEqual(label(app, "balance"), "250")
        XCTAssertEqual(label(app, "stock0"), "В наличии: 1")

        app.buttons["part0"].tap()
        keep(XCUIScreen.main.screenshot(), "ru-garage-5-soon")
        XCTAssertEqual(label(app, "stock0"), "В наличии: 1")
        XCTAssertEqual(label(app, "balance"), "250")

        app.buttons["garageNext"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Apex Ultra")
        XCTAssertEqual(label(app, "locked0"), "Нет в вашем гараже")
        XCTAssertFalse(app.buttons["buy0"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-garage-6-locked")
        app.buttons["garagePrev"].tap()

        app.buttons["garageBack"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        XCTAssertEqual(label(app, "balance"), "250")
    }

    func testEnglishRacePaysOnceAndALeftRacePaysNothing() throws {
        let app = launch(language: "en", locale: "en_US")
        XCTAssertEqual(label(app, "balance"), "1,000")
        XCTAssertEqual(label(app, "menuReward"), "+100 credits")
        XCTAssertEqual(label(app, "menuRewardsLeft"), "5 of 5")
        keep(XCUIScreen.main.screenshot(), "en-garage-0-menu")

        app.buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: 2)
        app.buttons["back"].tap()
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        XCTAssertEqual(label(app, "balance"), "1,000")
        XCTAssertEqual(label(app, "menuRewardsLeft"), "5 of 5")

        app.buttons["start"].tap()
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: 27)
        XCTAssertEqual(label(app, "resultReward"), "+100 credits")
        XCTAssertEqual(label(app, "resultBalance"), "Balance 1,100")
        XCTAssertEqual(label(app, "resultRewardsLeft"), "Rewards left today: 4")
        keep(XCUIScreen.main.screenshot(), "en-garage-1-result")
        app.buttons["toMenu"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        XCTAssertEqual(label(app, "balance"), "1,100")
        XCTAssertEqual(label(app, "menuRewardsLeft"), "4 of 5")

        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")
        XCTAssertTrue(app.buttons["buy1"].isSelected)
        app.buttons["buy1"].tap()
        XCTAssertEqual(label(app, "offerAfter"), "0")
        keep(XCUIScreen.main.screenshot(), "en-garage-2-offer")
        app.buttons["buyConfirm"].tap()
        XCTAssertEqual(label(app, "balance"), "0")
        XCTAssertEqual(label(app, "stock1"), "In stock: 1")
        keep(XCUIScreen.main.screenshot(), "en-garage-3-bought")
    }
}
