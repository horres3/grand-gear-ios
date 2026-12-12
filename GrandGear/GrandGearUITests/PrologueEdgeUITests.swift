import XCTest

final class PrologueEdgeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    private func hint(_ app: XCUIApplication) -> String {
        let hint = any(app, "coachHint")
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        return hint.label
    }

    private func save(step: String, balance: Int, connectors: Int = 0) -> String {
        "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":\(balance),\"parts\":{\"ecu_connector\":[\(connectors),0,0]},"
            + "\"shards\":{},\"consumables\":{},\"owned\":[\"kaze_sx2\"],\"seed\":\"7\",\"dailyClaims\":5,"
            + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
            + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{},\"onboarding\":{\"step\":\"\(step)\",\"marks\":[]}}"
    }

    func testRussianAConnectorLostWithoutMoneySkipsTheFlashAndWithMoneyLeadsBackToTheShop() {
        var app = launch(language: "ru", locale: "ru_RU", save: save(step: "flash", balance: 500), prologue: true)
        XCTAssertEqual(hint(app), "Дело в гараже ещё не закончено. Заезжай.")
        openSpot(app, "garage")
        XCTAssertEqual(hint(app), "Глянем на стенде, что дала прошивка.")
        shot("ru-edge-1-lost-connector")
        app.terminate()
        app = launch(language: "ru", locale: "ru_RU", save: save(step: "flash", balance: 1000), prologue: true)
        openSpot(app, "garage")
        XCTAssertTrue(hint(app).contains("750"), hint(app))
        shot("ru-edge-2-buy-again")
    }

    func testEnglishTheFrameBlocksOtherTapsAndTheStepSurvivesARelaunch() {
        var app = launch(language: "en", locale: "en_US", save: save(step: "keys", balance: 1000), prologue: true)
        while app.buttons["coachNext"].waitForExistence(timeout: 1.5) {
            Thread.sleep(forTimeInterval: 0.4)
            app.buttons["coachNext"].tap()
        }
        XCTAssertEqual(hint(app), "The Yard King waits at the track. Half a mile, no head start.")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.08)).tap()
        XCTAssertFalse(app.buttons["garageBack"].waitForExistence(timeout: 1.5))
        XCTAssertFalse(app.buttons["settingsBack"].exists)
        XCTAssertFalse(app.buttons["gas"].exists)
        shot("en-edge-1-blocked")
        app.terminate()
        app = launch(language: "en", locale: "en_US", save: nil, prologue: true)
        XCTAssertEqual(hint(app), "The Yard King waits at the track. Half a mile, no head start.")
    }

    func testEnglishThePracticeCanOnlyBeShotOrSkippedAndSkippingKeepsTheConnector() {
        let app = launch(language: "en", locale: "en_US", save: save(step: "flash", balance: 250, connectors: 1), prologue: true)
        openSpot(app, "garage")
        XCTAssertTrue(app.buttons["part0"].waitForExistence(timeout: 5))
        let stock = any(app, "stock0").label
        app.buttons["part0"].tap()
        app.buttons["enterNovice"].tap()
        XCTAssertTrue(any(app, "flashTitle").waitForExistence(timeout: 5))
        app.buttons["flashBack"].tap()
        XCTAssertFalse(app.buttons["flashGo"].waitForExistence(timeout: 1.5))
        XCTAssertFalse(app.buttons["part0"].exists)
        XCTAssertTrue(any(app, "flashTitle").exists)
        XCTAssertEqual(hint(app), "Blue: more power. Red: the part burns. Grey: a miss. Take a practice shot first.")
        Thread.sleep(forTimeInterval: 0.5)
        app.buttons["coachSkip"].tap()
        XCTAssertTrue(any(app, "skipTitle").waitForExistence(timeout: 5))
        app.buttons["skipNo"].tap()
        XCTAssertFalse(any(app, "skipTitle").waitForExistence(timeout: 1))
        XCTAssertTrue(any(app, "coachHint").exists)
        app.buttons["coachSkip"].tap()
        app.buttons["skipYes"].tap()
        XCTAssertTrue(atHub(app, 5))
        XCTAssertFalse(any(app, "coachHint").waitForExistence(timeout: 1.5))
        openSpot(app, "garage")
        XCTAssertTrue(app.buttons["part0"].waitForExistence(timeout: 5))
        XCTAssertEqual(any(app, "stock0").label, stock)
        XCTAssertFalse(any(app, "coachHint").exists)
    }

    func testRussianTheRematchPauseSurvivesTheBackgroundAndALostRematchIsRetriedOnManual() {
        let app = launch(language: "ru", locale: "ru_RU", save: save(step: "rematch", balance: 250), prologue: true)
        openSpot(app, "track")
        XCTAssertTrue(app.buttons["shiftUp"].waitForExistence(timeout: 10))
        app.buttons["gas"].press(forDuration: 5)
        XCTAssertEqual(hint(app), "Три лампы горят. Жми ВВЕРХ!")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.activate()
        XCTAssertTrue(app.buttons["shiftUp"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(hint(app), "Три лампы горят. Жми ВВЕРХ!")
        app.buttons["shiftDown"].tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(hint(app), "Три лампы горят. Жми ВВЕРХ!")
        shot("ru-edge-3-pause-after-background")
        app.buttons["shiftUp"].tap()
        while !app.staticTexts["resultTime"].exists {
            if app.buttons["gas"].isHittable { app.buttons["gas"].press(forDuration: 3) }
            if app.staticTexts["resultTime"].waitForExistence(timeout: 3) { break }
            if app.buttons["shiftUp"].isHittable { app.buttons["shiftUp"].tap() }
        }
        XCTAssertTrue(any(app, "hintLine").exists)
        app.buttons["retry"].tap()
        XCTAssertTrue(app.buttons["shiftUp"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["auto"].exists)
        app.buttons["gas"].press(forDuration: 5)
        XCTAssertEqual(hint(app), "Три лампы горят. Жми ВВЕРХ!")
        shot("ru-edge-4-retry-manual")
    }

    func testTheSkipArgumentOnlyWorksInDebugAndAReleaseNewGameStartsThePrologue() {
        let app = launch(language: "en", locale: "en_US")
        let release = ProcessInfo.processInfo.environment["GG_RELEASE_APP"] == "1"
        XCTAssertEqual(any(app, "coachPart").waitForExistence(timeout: release ? 5 : 2), release)
        shot(release ? "release-keys" : "debug-no-keys")
    }
}
