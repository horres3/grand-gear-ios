import XCTest

final class TuneSceneUITests: XCTestCase {
    private static let marks = ["Weak": "1 / 4", "Normal": "2 / 4", "Good": "3 / 4", "Excellent": "4 / 4",
                                "Слабая": "1 / 4", "Нормальная": "2 / 4", "Хорошая": "3 / 4", "Отличная": "4 / 4"]
    private static let stocked = "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{\"ecu_connector\":[2,0,0]},\"shards\":{},"
        + "\"consumables\":{},\"owned\":[\"kaze_sx2\"],\"seed\":\"7\",\"dailyClaims\":0,\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,"
        + "\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{}}"

    override func setUp() {
        continueAfterFailure = false
    }

    private func openTune(_ app: XCUIApplication) {
        app.buttons["part0"].tap()
        app.buttons["enterConfirm"].tap()
        XCTAssertTrue(app.staticTexts["tuneTitle"].waitForExistence(timeout: 5))
    }

    private func background(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.activate()
    }

    private func gone(_ element: XCUIElement, _ timeout: TimeInterval) -> Bool {
        let done = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter.wait(for: [done], timeout: timeout) == .completed
    }

    func testRussianFirstEntryPausesTheWarmupCoachesTheKnockAndNamesTheMixture() {
        let app = launch(language: "ru", locale: "ru_RU", save: TuneSceneUITests.stocked, tuneRuns: 0)
        app.buttons["garage"].tap()
        openTune(app)
        XCTAssertEqual(label(app, "tuneCard"), "1 / 3")
        app.buttons["tuneSkip"].tap()
        XCTAssertTrue(app.staticTexts["tuneWarmup"].waitForExistence(timeout: 6))
        app.buttons["tuneRollback"].tap()
        XCTAssertFalse(app.buttons["tuneToTune"].waitForExistence(timeout: 0.5))
        background(app)
        XCTAssertTrue(app.staticTexts["tunePaused"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["tuneWarmup"].exists)
        let rpm = label(app, "tuneRpm")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(label(app, "tuneRpm"), rpm)
        keep(XCUIScreen.main.screenshot(), "ru-scene-0-warmup-paused")
        app.buttons["tuneResume"].tap()

        let quiet = app.staticTexts["tuneQuiet"]
        XCTAssertTrue(quiet.waitForExistence(timeout: 6))
        keep(XCUIScreen.main.screenshot(), "ru-scene-1-quiet")
        XCTAssertEqual(quiet.label, "Пока тихо")
        let coach = app.staticTexts["tuneCoach2"]
        XCTAssertTrue(coach.waitForExistence(timeout: 8))
        let coached = coach.label
        keep(XCUIScreen.main.screenshot(), "ru-scene-2-coach")
        app.buttons["tuneRollback"].tap()
        XCTAssertEqual(coached, "Жмите ОТКАТ")
        XCTAssertTrue(app.buttons["tuneToTune"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["tuneCoach1"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-scene-3-rollback-settled")
        app.buttons["tuneToTune"].tap()

        XCTAssertEqual((0..<3).map { label(app, "tuneAfr\($0)") }, ["НОРМА", "НОРМА", "НОРМА"])
        app.buttons["tuneFuelPlus0"].press(forDuration: 4)
        app.buttons["tuneFuelMinus2"].press(forDuration: 4)
        XCTAssertEqual(label(app, "tuneFuel0"), "10,4")
        XCTAssertEqual(label(app, "tuneFuel2"), "15,6")
        XCTAssertEqual((0..<3).map { label(app, "tuneAfr\($0)") }, ["БОГАТО", "НОРМА", "БЕДНО"])
        keep(XCUIScreen.main.screenshot(), "ru-scene-4-mixture")
        app.buttons["tuneReset"].tap()
        XCTAssertEqual((0..<3).map { label(app, "tuneAfr\($0)") }, ["НОРМА", "НОРМА", "НОРМА"])
        for zone in 0..<3 {
            for _ in 0..<8 {
                app.buttons["tuneFuelPlus\(zone)"].tap()
                app.buttons["tuneIgnPlus\(zone)"].tap()
            }
        }

        app.buttons["tuneRun2"].tap()
        XCTAssertTrue(app.staticTexts["tuneResultTitle"].waitForExistence(timeout: 25))
        background(app)
        if app.buttons["tuneResume"].waitForExistence(timeout: 1) { app.buttons["tuneResume"].tap() }
        XCTAssertTrue(app.staticTexts["tuneResultRating"].waitForExistence(timeout: 6))
        XCTAssertEqual(label(app, "tuneResultRating"), "Нормальная")
        XCTAssertEqual(label(app, "tuneResultMarks"), "2 / 4")
        XCTAssertEqual(label(app, "tuneResultTorque"), "371 Нм при 4000 об/мин")
        XCTAssertEqual(label(app, "tuneResultPower"), "189 кВт (253 л.с.) при 5850 об/мин")
        XCTAssertEqual(label(app, "tuneResultGain"), "+5,3 %")
        keep(XCUIScreen.main.screenshot(), "ru-scene-5-result-after-background")
        app.buttons["tuneFlash"].tap()
        XCTAssertEqual(label(app, "stock0"), "В наличии: 1")
    }

    func testEnglishTheEntryCounterSurvivesARelaunchAndAnEarlyRollbackSaysTheLimitIsAbove() {
        var app = launch(language: "en", locale: "en_US", save: TuneSceneUITests.stocked, tuneRuns: 2)
        app.buttons["garage"].tap()
        openTune(app)
        XCTAssertEqual(label(app, "tuneCard"), "1 / 3")
        XCTAssertEqual(app.buttons["tuneSkip"].label, "SKIP")
        keep(XCUIScreen.main.screenshot(), "en-scene-0-third-entry-cards")
        app.buttons["tuneBack"].tap()
        app.buttons["tuneGo"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 1")
        app.terminate()

        app = launch(language: "en", locale: "en_US", save: nil, tuneRuns: nil)
        app.buttons["garage"].tap()
        openTune(app)
        XCTAssertFalse(app.staticTexts["tuneCard"].exists)
        XCTAssertTrue(app.staticTexts["tuneCount"].exists)
        keep(XCUIScreen.main.screenshot(), "en-scene-1-fourth-entry-countdown")
        let warmup = app.staticTexts["tuneWarmup"]
        XCTAssertTrue(warmup.waitForExistence(timeout: 6))
        XCTAssertTrue(gone(warmup, 4))
        app.buttons["tuneRollback"].tap()
        XCTAssertTrue(app.buttons["tuneToTune"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["tuneQuiet"].exists)
        XCTAssertFalse(app.staticTexts["tuneCoach1"].exists)
        XCTAssertEqual(label(app, "tunePressNote"), "The record is quiet before your press: the limit is above this point.")
        keep(XCUIScreen.main.screenshot(), "en-scene-2-early-rollback")
        app.buttons["tuneToTune"].tap()
        XCTAssertEqual((0..<3).map { label(app, "tuneAfr\($0)") }, ["NORMAL", "NORMAL", "NORMAL"])
        app.buttons["tuneFuelMinus1"].press(forDuration: 4)
        XCTAssertEqual(label(app, "tuneAfr1"), "LEAN")
        app.buttons["tuneFuelPlus1"].press(forDuration: 6)
        XCTAssertEqual(label(app, "tuneAfr1"), "RICH")
        keep(XCUIScreen.main.screenshot(), "en-scene-3-mixture")
        app.buttons["tuneRun2"].tap()
        XCTAssertTrue(app.staticTexts["tuneResultRating"].waitForExistence(timeout: 30))
        let rating = label(app, "tuneResultRating")
        XCTAssertEqual(label(app, "tuneResultMarks"), TuneSceneUITests.marks[rating], rating)
        let gain = label(app, "tuneResultGain")
        XCTAssertEqual(gain.hasPrefix("+"), !gain.hasPrefix("-") && gain != "0.0 %", gain)
        keep(XCUIScreen.main.screenshot(), "en-scene-4-rich-result")
        app.buttons["tuneCancel"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 0")
    }
}
