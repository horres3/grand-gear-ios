import XCTest

final class TuneEdgeUITests: XCTestCase {
    private static let factoryHalfOnKaze = "22.32 s"
    private static let raceHoldS = 27.0
    private static let pullS = 30.0
    private static func save(connectors: Int) -> String {
        "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{\"ecu_connector\":[\(connectors),0,0]},\"shards\":{},\"consumables\":{},"
            + "\"owned\":[\"kaze_sx2\",\"apex_ultra\",\"zephyr_37\",\"horizon_gtx\",\"vanguard_v8\"],\"seed\":\"7\",\"dailyClaims\":0,\"claimedDay\":-1,"
            + "\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],\"boxQueue\":[],\"boxesGranted\":0,"
            + "\"bronzeDay\":-1},\"cars\":{}}"
    }

    override func setUp() {
        continueAfterFailure = false
    }

    private func openTune(_ app: XCUIApplication) {
        app.buttons["part0"].tap()
        app.buttons["enterMaster"].tap()
        XCTAssertTrue(app.staticTexts["tuneTitle"].waitForExistence(timeout: 5))
    }

    private func askAndStay(_ app: XCUIApplication, _ shot: String) {
        app.buttons["tuneBack"].tap()
        XCTAssertTrue(app.staticTexts["tuneLeaveTitle"].waitForExistence(timeout: 3))
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["tuneStay"].tap()
        XCTAssertFalse(app.staticTexts["tuneLeaveTitle"].exists)
    }

    private func askAndLeave(_ app: XCUIApplication) {
        app.buttons["tuneBack"].tap()
        XCTAssertTrue(app.buttons["tuneGo"].waitForExistence(timeout: 3))
        app.buttons["tuneGo"].tap()
        XCTAssertTrue(app.staticTexts["garageCar"].waitForExistence(timeout: 5))
    }

    private func probe(_ app: XCUIApplication) {
        app.buttons["tuneSkip"].tap()
        XCTAssertTrue(app.staticTexts["tuneKnock"].waitForExistence(timeout: 12))
        app.buttons["tuneRollback"].tap()
        XCTAssertTrue(app.buttons["tuneToTune"].waitForExistence(timeout: 3))
        app.buttons["tuneToTune"].tap()
    }

    private func flash(_ app: XCUIApplication, steps: Int, _ shot: String) -> String {
        openTune(app)
        probe(app)
        for zone in 0..<3 {
            for _ in 0..<steps {
                app.buttons["tuneFuelPlus\(zone)"].tap()
                app.buttons["tuneIgnPlus\(zone)"].tap()
            }
        }
        app.buttons["tuneRun2"].tap()
        XCTAssertTrue(app.staticTexts["tuneResultTitle"].waitForExistence(timeout: 25))
        let torque = label(app, "tuneResultTorque")
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["tuneFlash"].tap()
        XCTAssertTrue(app.staticTexts["garageCar"].waitForExistence(timeout: 5))
        return String(torque.prefix { $0 != " " })
    }

    private func dynoPeak(_ app: XCUIApplication, _ shot: String) -> String {
        app.buttons["dyno"].tap()
        XCTAssertTrue(app.staticTexts["dynoFactory"].exists)
        app.buttons["dynoAuto"].tap()
        app.buttons["dynoGas"].press(forDuration: TuneEdgeUITests.pullS)
        let torque = label(app, "dynoResultTorque")
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["dynoClose"].tap()
        return String(torque.prefix { $0 != " " })
    }

    private func dynoIsFactory(_ app: XCUIApplication, _ shot: String) {
        app.buttons["dyno"].tap()
        XCTAssertTrue(app.buttons["dynoGas"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["dynoFactory"].exists)
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["dynoBack"].tap()
    }

    private func raceTime(_ app: XCUIApplication, _ shot: String) -> String {
        XCTAssertEqual(label(app, "carName"), "Kaze SX-2")
        app.buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["problem"].exists)
        gas.press(forDuration: TuneEdgeUITests.raceHoldS)
        let time = label(app, "resultTime")
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["retry"].tap()
        XCTAssertTrue(gas.waitForExistence(timeout: 5))
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        return time
    }

    func testRussianBackOnEveryStepAsksStayKeepsTheSpotAndLeaveKeepsThePartSpent() {
        let app = launch(language: "ru", locale: "ru_RU", save: TuneEdgeUITests.save(connectors: 3))
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock0"), "В наличии: 3")
        openTune(app)

        app.buttons["tuneNext"].tap()
        askAndStay(app, "ru-tune-edge-0-leave-cards")
        XCTAssertEqual(label(app, "tuneCard"), "2 / 3")

        app.buttons["tuneSkip"].tap()
        XCTAssertEqual(label(app, "tuneProbeTitle"), "Прогон 1: разведка")
        app.buttons["tuneBack"].tap()
        XCTAssertEqual(label(app, "tuneLeaveTitle"), "Выйти в гараж?")
        XCTAssertEqual(app.buttons["tuneStay"].label, "ОСТАТЬСЯ")
        let rpm = label(app, "tuneRpm")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(label(app, "tuneRpm"), rpm)
        keep(XCUIScreen.main.screenshot(), "ru-tune-edge-1-leave-probe")
        app.buttons["tuneStay"].tap()
        XCTAssertTrue(app.staticTexts["tuneKnock"].waitForExistence(timeout: 12))
        app.buttons["tuneRollback"].tap()
        XCTAssertTrue(app.buttons["tuneToTune"].waitForExistence(timeout: 3))
        askAndStay(app, "ru-tune-edge-2-leave-rollback")
        app.buttons["tuneToTune"].tap()

        app.buttons["tuneFuelPlus0"].tap()
        app.buttons["tuneIgnPlus2"].tap()
        let fuel = label(app, "tuneFuel0")
        let ignition = label(app, "tuneIgn2")
        XCTAssertNotEqual(fuel, "12,5")
        askAndStay(app, "ru-tune-edge-3-leave-tune")
        XCTAssertEqual(label(app, "tuneFuel0"), fuel)
        XCTAssertEqual(label(app, "tuneIgn2"), ignition)
        app.buttons["tuneReset"].tap()
        XCTAssertEqual((0..<3).map { label(app, "tuneFuel\($0)") }, ["12,5", "12,5", "12,5"])
        XCTAssertEqual((0..<3).map { label(app, "tuneIgn\($0)") }, ["0,0", "0,0", "0,0"])

        app.buttons["tuneRun2"].tap()
        XCTAssertEqual(label(app, "tuneCheckRun"), "Стенд проверяет вашу карту")
        askAndStay(app, "ru-tune-edge-4-leave-check")
        XCTAssertTrue(app.staticTexts["tuneResultTitle"].waitForExistence(timeout: 25))
        XCTAssertFalse(app.buttons["tuneBack"].exists)
        app.buttons["tuneCancel"].tap()
        XCTAssertEqual(label(app, "stock0"), "В наличии: 2")

        openTune(app)
        askAndLeave(app)
        XCTAssertEqual(label(app, "stock0"), "В наличии: 1")
        openTune(app)
        probe(app)
        askAndLeave(app)
        XCTAssertEqual(label(app, "stock0"), "В наличии: 0")
        keep(XCUIScreen.main.screenshot(), "ru-tune-edge-5-garage-after-leaves")
        dynoIsFactory(app, "ru-tune-edge-6-dyno-factory")
    }

    func testRussianTheBackgroundDuringTheProbePausesUntilATap() {
        let app = launch(language: "ru", locale: "ru_RU", save: TuneEdgeUITests.save(connectors: 1))
        app.buttons["garage"].tap()
        openTune(app)
        app.buttons["tuneSkip"].tap()
        Thread.sleep(forTimeInterval: 1)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        app.activate()
        XCTAssertTrue(app.staticTexts["tunePaused"].waitForExistence(timeout: 5))
        XCTAssertEqual(label(app, "tunePaused"), "ПАУЗА. Коснитесь, чтобы продолжить.")
        let rpm = label(app, "tuneRpm")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(label(app, "tuneRpm"), rpm)
        keep(XCUIScreen.main.screenshot(), "ru-tune-edge-7-probe-paused")
        app.buttons["tuneResume"].tap()
        XCTAssertFalse(app.staticTexts["tunePaused"].exists)
        XCTAssertTrue(app.staticTexts["tuneKnock"].waitForExistence(timeout: 12))
        app.buttons["tuneRollback"].tap()
        XCTAssertTrue(app.buttons["tuneToTune"].waitForExistence(timeout: 3))
        keep(XCUIScreen.main.screenshot(), "ru-tune-edge-8-probe-after-pause")
    }

    func testEnglishFlashBelongsToItsCarASecondFlashReplacesTheFirstAndARelaunchKeepsIt() {
        var app = launch(language: "en", locale: "en_US", save: TuneEdgeUITests.save(connectors: 2))
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")
        XCTAssertEqual(flash(app, steps: 8, "en-tune-edge-0-first-result"), "371")
        let first = dynoPeak(app, "en-tune-edge-1-first-dyno")
        XCTAssertTrue(first.hasPrefix("37"), first)

        app.buttons["garagePrev"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Vanguard V8")
        dynoIsFactory(app, "en-tune-edge-2-vanguard-factory")
        app.buttons["garageNext"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")

        let tuned = flash(app, steps: 3, "en-tune-edge-3-second-result")
        XCTAssertNotEqual(tuned, "371")
        let second = dynoPeak(app, "en-tune-edge-4-second-dyno")
        XCTAssertNotEqual(second, first)
        XCTAssertNotEqual(second, "352")
        app.buttons["garageBack"].tap()
        let flashed = raceTime(app, "en-tune-edge-5-flashed-race")
        XCTAssertNotEqual(flashed, TuneEdgeUITests.factoryHalfOnKaze)
        app.terminate()

        app = launch(language: "en", locale: "en_US", save: nil)
        XCTAssertEqual(raceTime(app, "en-tune-edge-6-race-after-relaunch"), flashed)
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 0")
        XCTAssertEqual(dynoPeak(app, "en-tune-edge-7-dyno-after-relaunch"), second)
        app.buttons["garagePrev"].tap()
        dynoIsFactory(app, "en-tune-edge-8-vanguard-after-relaunch")
    }
}
