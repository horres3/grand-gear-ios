import XCTest

final class DynoEdgeUITests: XCTestCase {
    private static let abortS = 90.0
    private static let pullStepS = 15.0
    private static let allCars = "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{},\"shards\":{},\"consumables\":{},"
        + "\"owned\":[\"kaze_sx2\",\"apex_ultra\",\"zephyr_37\",\"horizon_gtx\",\"vanguard_v8\"],\"seed\":\"7\",\"dailyClaims\":0,\"claimedDay\":-1,"
        + "\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],\"boxQueue\":[],\"boxesGranted\":0,"
        + "\"bronzeDay\":-1},\"cars\":{}}"
    private static let peakTorque = [("Kaze SX-2", 352), ("Apex Ultra", 441), ("Zephyr 3.7", 363), ("Horizon GT-X", 353), ("Vanguard V8", 500)]

    override func setUp() {
        continueAfterFailure = false
    }

    private func openDyno(_ language: String, _ locale: String, save: String? = "") -> XCUIApplication {
        let app = launch(language: language, locale: locale, save: save)
        app.buttons["garage"].tap()
        app.buttons["dyno"].tap()
        XCTAssertTrue(app.buttons["dynoGas"].waitForExistence(timeout: 5))
        return app
    }

    private func pullToTheEnd(_ app: XCUIApplication) {
        let result = app.staticTexts["dynoResultTitle"]
        for _ in 0..<8 where !result.exists {
            app.buttons["dynoGas"].press(forDuration: DynoEdgeUITests.pullStepS)
        }
        XCTAssertTrue(result.exists)
    }

    func testRussianTheBackgroundPausesThePullReleasesTheGasAndThePullEndsAsBefore() {
        let app = openDyno("ru", "ru_RU")
        app.buttons["dynoAuto"].tap()
        app.buttons["dynoGas"].press(forDuration: 3)
        XCTAssertEqual(label(app, "dynoStatus"), "Прогон идёт")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 4)
        app.activate()
        XCTAssertTrue(app.buttons["dynoGas"].waitForExistence(timeout: 5))
        XCTAssertEqual(label(app, "dynoStatus"), "Прогон идёт")
        XCTAssertEqual(label(app, "dynoTorque"), "-")
        XCTAssertFalse(app.staticTexts["dynoResultTitle"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-dyno-edge-0-after-background")
        pullToTheEnd(app)
        XCTAssertEqual(label(app, "dynoResultTitle"), "Прогон завершён")
        XCTAssertEqual(label(app, "dynoResultTorque"), "352 Нм при 4020 об/мин")
        XCTAssertEqual((0..<4).map { label(app, "dynoBest\($0)") }, ["7200 (отсечка)", "7120", "6760", "6780"])
        keep(XCUIScreen.main.screenshot(), "ru-dyno-edge-1-result-after-background")
    }

    func testRussianNinetySecondsInFirstGearAbortThePull() {
        let app = openDyno("ru", "ru_RU")
        app.buttons["dynoGas"].press(forDuration: DynoEdgeUITests.abortS + 5)
        XCTAssertEqual(label(app, "dynoResultTitle"), "Прогон прерван")
        XCTAssertEqual(label(app, "dynoStatus"), "Прогон прерван")
        keep(XCUIScreen.main.screenshot(), "ru-dyno-edge-2-aborted")
        app.buttons["dynoAgain"].tap()
        XCTAssertEqual(label(app, "dynoStatus"), "Держите ГАЗ")
        XCTAssertEqual(label(app, "dynoGear"), "1")
    }

    func testEnglishUpBeforeTheStartDoesNothingAndLeavingRightAfterGasLeavesNoGasHeld() {
        var app = openDyno("en", "en_US")
        XCTAssertFalse(app.buttons["dynoUp"].isEnabled)
        app.buttons["dynoUp"].tap()
        XCTAssertEqual(label(app, "dynoGear"), "1")
        XCTAssertEqual(label(app, "dynoStatus"), "Hold GAS")
        app.buttons["dynoGas"].press(forDuration: 2)
        app.buttons["dynoBack"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")
        app.buttons["dyno"].tap()
        XCTAssertEqual(label(app, "dynoStatus"), "Hold GAS")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(label(app, "dynoRpm"), "1500")
        XCTAssertEqual(label(app, "dynoTorque"), "-")
        app.buttons["dynoBack"].tap()
        app.buttons["garageBack"].tap()

        app.buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        XCTAssertFalse(gas.isSelected)
        XCTAssertFalse(app.staticTexts["problem"].exists)
        gas.press(forDuration: 3)
        keep(XCUIScreen.main.screenshot(), "en-dyno-edge-3-race-after-dyno")
        app.terminate()

        app = openDyno("en", "en_US", save: nil)
        app.buttons["dynoAuto"].tap()
        pullToTheEnd(app)
        app.buttons["dynoAgain"].tap()
        XCTAssertEqual(label(app, "dynoStatus"), "Hold GAS")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(label(app, "dynoRpm"), "1500")
        XCTAssertEqual(label(app, "dynoTorque"), "-")
    }

    func testEnglishEveryCarPullsOnAutoAndShowsItsPeakTorque() {
        let app = launch(language: "en", locale: "en_US", save: DynoEdgeUITests.allCars)
        app.buttons["garage"].tap()
        for (index, car) in DynoEdgeUITests.peakTorque.enumerated() {
            XCTAssertEqual(label(app, "garageCar"), car.0)
            app.buttons["dyno"].tap()
            XCTAssertEqual(label(app, "dynoTitle"), "DYNO - \(car.0)")
            keep(XCUIScreen.main.screenshot(), "en-dyno-edge-car\(index)-0-open")
            app.buttons["dynoAuto"].tap()
            pullToTheEnd(app)
            XCTAssertEqual(label(app, "dynoResultTitle"), "Pull finished")
            XCTAssertTrue(label(app, "dynoResultTorque").hasPrefix("\(car.1) Nm at "), label(app, "dynoResultTorque"))
            keep(XCUIScreen.main.screenshot(), "en-dyno-edge-car\(index)-1-result")
            app.buttons["dynoClose"].tap()
            XCTAssertEqual(label(app, "garageCar"), car.0)
            app.buttons["garageNext"].tap()
        }
    }
}
