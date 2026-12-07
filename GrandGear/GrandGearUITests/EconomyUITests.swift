import XCTest

final class EconomyUITests: XCTestCase {
    private static let kazeHalfMileHoldS = 27.0
    private static let raceTimeoutS = 180.0
    private static let wakeEveryS = 20.0

    override func setUp() {
        continueAfterFailure = false
    }

    private func shown(_ app: XCUIApplication, _ id: String) -> String {
        let text = app.staticTexts[id]
        XCTAssertTrue(text.waitForExistence(timeout: 10), id)
        return text.label
    }

    private func backToTheApp(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        app.activate()
    }

    func testEnglishFiveFinishedRacesPayAndTheSixthReachesTheDailyLimit() {
        let app = launch(language: "en", locale: "en_US")
        app.buttons["start"].tap()
        let gas = app.buttons["gas"]
        for race in 1...6 {
            XCTAssertTrue(gas.waitForExistence(timeout: 10))
            gas.press(forDuration: EconomyUITests.kazeHalfMileHoldS)
            if race <= 5 {
                XCTAssertEqual(shown(app, "resultReward"), "+100 credits", "race \(race)")
                XCTAssertEqual(shown(app, "resultBalance"), "Balance 1,\(race)00", "race \(race)")
                XCTAssertEqual(shown(app, "resultRewardsLeft"), "Rewards left today: \(5 - race)")
            } else {
                XCTAssertEqual(shown(app, "resultReward"), "Daily limit reached")
                XCTAssertEqual(shown(app, "resultBalance"), "Balance 1,500")
                XCTAssertEqual(shown(app, "resultRewardsLeft"), "Rewards left today: 0")
                keep(XCUIScreen.main.screenshot(), "en-economy-0-limit")
                app.buttons["toMenu"].tap()
                break
            }
            app.buttons["retry"].tap()
        }
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        XCTAssertEqual(shown(app, "balance"), "1,500")
        XCTAssertEqual(shown(app, "menuRewardsLeft"), "0 of 5")
        keep(XCUIScreen.main.screenshot(), "en-economy-1-menu-limit")
    }

    func testEnglishARaceThatEndsByTheTimeoutWithoutAFinishPaysNothing() {
        let app = launch(language: "en", locale: "en_US")
        app.buttons["start"].tap()
        XCTAssertTrue(app.buttons["gas"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        app.buttons["gas"].press(forDuration: 1)
        let reward = app.staticTexts["resultReward"]
        let emptyTrack = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.85))
        for _ in 0..<Int(EconomyUITests.raceTimeoutS / EconomyUITests.wakeEveryS) + 2 where !reward.exists {
            emptyTrack.tap()
            _ = reward.waitForExistence(timeout: EconomyUITests.wakeEveryS)
        }
        keep(XCUIScreen.main.screenshot(), "en-economy-2-timeout-wait")
        XCTAssertTrue(reward.exists)
        XCTAssertEqual(app.staticTexts["resultReward"].label, "No reward for a defeat")
        XCTAssertEqual(shown(app, "resultBalance"), "Balance 1,000")
        XCTAssertEqual(shown(app, "resultRewardsLeft"), "Rewards left today: 5")
        XCTAssertFalse(app.staticTexts["resultBox"].exists)
        keep(XCUIScreen.main.screenshot(), "en-economy-2-timeout")
        app.buttons["toMenu"].tap()
        XCTAssertEqual(shown(app, "balance"), "1,000")
        XCTAssertEqual(shown(app, "menuRewardsLeft"), "5 of 5")
    }

    func testRussianTheBackgroundKeepsTheOfferChargesItOnceAndPaysNothingForALeftRace() {
        let app = launch(language: "ru", locale: "ru_RU")
        app.buttons["garage"].tap()
        app.buttons["buy0"].tap()
        XCTAssertEqual(shown(app, "offerAfter"), "250")
        backToTheApp(app)
        XCTAssertEqual(shown(app, "offerAfter"), "250")
        keep(XCUIScreen.main.screenshot(), "ru-economy-0-offer-after-background")
        app.buttons["buyConfirm"].tap()
        XCTAssertEqual(shown(app, "balance"), "250")
        XCTAssertEqual(shown(app, "stock0"), "В наличии: 1")
        XCTAssertFalse(app.buttons["buyConfirm"].exists)
        app.buttons["garageBack"].tap()

        app.buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: 2)
        backToTheApp(app)
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["resultReward"].exists)
        app.buttons["back"].tap()
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        XCTAssertEqual(shown(app, "balance"), "250")
        XCTAssertEqual(shown(app, "menuRewardsLeft"), "5 из 5")
        keep(XCUIScreen.main.screenshot(), "ru-economy-1-menu")
    }
}
