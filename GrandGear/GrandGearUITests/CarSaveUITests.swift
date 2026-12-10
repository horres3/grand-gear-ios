import XCTest

final class CarSaveUITests: XCTestCase {
    private static let raceHoldS = 27.0
    private static let androidApex = "\"apex_ultra\":{\"flash\":0.0,\"fuel\":[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0],\"ignition\":[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0],\"suspension\":[37900.0,3800.0,0.135],\"gear\":0.5}"
    private static let androidKaze = "\"kaze_sx2\":{\"flash\":0.5,\"fuel\":[1.0,1.0013,1.0026,1.0039,1.0052,1.0065,1.0078,1.0091,1.0104,1.0117,1.013,1.0143,1.0156,1.0169,1.0182,1.0195,1.0208,1.0221,1.0234,1.0247,1.026,1.0273,1.0286,1.0299,1.0312,1.0325,1.0338,1.0351,1.0364,1.0377,1.039,1.0403,1.0416,1.0429,1.0442,1.0455,1.0468,1.0481,1.0493999999999999,1.0507,1.052,1.0533,1.0546,1.0559,1.0572,1.0585,1.0598,1.0611,1.0624,1.0637,1.065,1.0663,1.0676,1.0689,1.0702,1.0715,1.0728,1.0741,1.0754,1.0767,1.078,1.0793,1.0806,1.0819],\"ignition\":[0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97],\"suspension\":[19122.36,3408.63,0.1],\"gear\":0.3}"

    private static let workshop = ",\"workshop\":{\"cars\":{\"apex_ultra\":{\"fitted\":{\"crank_balance\":0.4},\"shelf\":{}},\"kaze_sx2\":{\"fitted\":{\"flywheel_superlight\":0.7,\"pistons_short\":0.55},\"shelf\":{\"flywheel_light\":0.55}}},"
        + "\"orders\":[{\"n\":3,\"car\":\"kaze_sx2\",\"work\":\"crank_balance\",\"kind\":\"NEW\",\"tier\":\"RARE\",\"kits\":1,\"fee\":400,\"notBefore\":0,\"duration\":3600000,\"cut\":0,\"retryAt\":0}],"
        + "\"placed\":3,\"stripped\":[\"pistons\"]}"

    override func setUp() {
        continueAfterFailure = false
    }

    private func save(parts: String, cars: String, owned: String = "\"kaze_sx2\"") -> String {
        "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{\(parts)},"
            + "\"shards\":{},\"consumables\":{},\"owned\":[\(owned)],\"seed\":\"7\",\"dailyClaims\":5,"
            + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
            + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{\(cars)}}"
    }

    private func raceTime(_ app: XCUIApplication, _ shot: String) -> String {
        app.buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["problem"].exists)
        gas.press(forDuration: CarSaveUITests.raceHoldS)
        let time = label(app, "resultTime")
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["retry"].tap()
        XCTAssertTrue(gas.waitForExistence(timeout: 5))
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        return time
    }

    private func shares(_ app: XCUIApplication, _ shot: String) -> [String] {
        app.buttons["track"].tap()
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 10) || app.staticTexts["lockedText"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists)
        let shown = (0..<3).map { label(app, "tuneShare\($0)") }
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        return shown
    }

    func testRussianFlashRigAndGearboxStayAfterARelaunchAndTheRaceTimeIsTheSame() {
        let parts = "\"ecu_connector\":[1,0,0],\"suspension_spring\":[1,0,0],\"final_drive_gear\":[1,0,0]"
        let app = launch(language: "ru", locale: "ru_RU", save: save(parts: parts, cars: ""), flashHits: "B", gearboxHits: "PPPB")
        XCTAssertEqual(shares(app, "ru-cars-0-factory"), ["0 %", "0 %", "0 %"])
        app.buttons["garage"].tap()
        app.buttons["part0"].tap()
        app.buttons["enterNovice"].tap()
        XCTAssertTrue(app.staticTexts["flashTitle"].waitForExistence(timeout: 5))
        app.buttons["flashButton"].tap()
        XCTAssertTrue(app.staticTexts["flashOutcome"].waitForExistence(timeout: 5))
        app.buttons["flashExit"].tap()

        app.buttons["part2"].tap()
        app.buttons["enterConfirm"].tap()
        XCTAssertTrue(app.staticTexts["rigTitle"].waitForExistence(timeout: 5))
        app.buttons["rigLaunch"].tap()
        XCTAssertTrue(app.staticTexts["rigSpring"].waitForExistence(timeout: 5))
        app.buttons["rigInstall"].tap()
        XCTAssertTrue(label(app, "rigResultLine").hasPrefix("Установлено: +"), label(app, "rigResultLine"))
        app.buttons["rigExit"].tap()

        app.buttons["part1"].tap()
        app.buttons["enterConfirm"].tap()
        XCTAssertTrue(app.staticTexts["gearboxTitle"].waitForExistence(timeout: 5))
        app.buttons["gearboxButton"].tap()
        app.buttons["gearboxButton"].tap()
        XCTAssertTrue(app.staticTexts["gearboxOutcome"].waitForExistence(timeout: 15))
        XCTAssertEqual(label(app, "gearboxOutcome"), "Точная обкатка: коробка на 50 % потенциала.")
        app.buttons["gearboxExit"].tap()
        XCTAssertEqual((0..<3).map { label(app, "stock\($0)") }, ["В наличии: 0", "В наличии: 0", "В наличии: 0"])
        app.buttons["garageBack"].tap()

        let tuned = shares(app, "ru-cars-1-tuned")
        XCTAssertEqual(tuned[0], "30 %")
        XCTAssertEqual(tuned[1], "50 %")
        XCTAssertNotEqual(tuned[2], "0 %")
        let time = raceTime(app, "ru-cars-2-race")
        app.terminate()

        let again = launch(language: "ru", locale: "ru_RU", save: nil)
        XCTAssertEqual(shares(again, "ru-cars-3-relaunch"), tuned)
        XCTAssertEqual(raceTime(again, "ru-cars-4-race-after-relaunch"), time)
        again.buttons["garage"].tap()
        XCTAssertEqual((0..<3).map { label(again, "stock\($0)") }, ["В наличии: 0", "В наличии: 0", "В наличии: 0"])
    }

    func testEnglishAnAndroidSaveDrivesTheTunedKazeToTheAndroidTime() {
        let app = launch(language: "en", locale: "en_US", save: save(parts: "", cars: CarSaveUITests.androidKaze))
        let tuned = shares(app, "en-cars-0-android")
        XCTAssertEqual(Array(tuned.prefix(2)), ["50%", "30%"])
        XCTAssertNotEqual(tuned[2], "0%")
        let time = raceTime(app, "en-cars-1-race")
        XCTAssertTrue(time.hasPrefix("21.71"), time)
        app.terminate()

        let again = launch(language: "en", locale: "en_US", save: nil)
        XCTAssertEqual(shares(again, "en-cars-2-relaunch"), tuned)
        XCTAssertEqual(raceTime(again, "en-cars-3-race-after-relaunch"), time)
    }

    func testEnglishAMasterMapOnKazeAndApexGearsStayApartAfterARelaunchAndARigLeftUninstalledChangesNothing() {
        let parts = "\"ecu_connector\":[1,0,0],\"suspension_spring\":[1,0,0]"
        let save = save(parts: parts, cars: CarSaveUITests.androidApex, owned: "\"kaze_sx2\",\"apex_ultra\"")
        let app = launch(language: "en", locale: "en_US", save: save)
        app.buttons["carNext"].tap()
        let apex = shares(app, "en-cars-4-apex-android")
        XCTAssertEqual(Array(apex.prefix(2)), ["0%", "50%"])
        app.buttons["carPrev"].tap()
        XCTAssertEqual(shares(app, "en-cars-5-kaze-factory"), ["0%", "0%", "0%"])

        app.buttons["garage"].tap()
        app.buttons["part0"].tap()
        app.buttons["enterMaster"].tap()
        XCTAssertTrue(app.staticTexts["tuneTitle"].waitForExistence(timeout: 5))
        app.buttons["tuneNext"].tap()
        app.buttons["tuneNext"].tap()
        app.buttons["tuneStart"].tap()
        app.buttons["tuneRollback"].tap()
        XCTAssertTrue(app.staticTexts["tuneKnock"].waitForExistence(timeout: 12))
        app.buttons["tuneRollback"].tap()
        XCTAssertTrue(app.buttons["tuneToTune"].waitForExistence(timeout: 3))
        app.buttons["tuneToTune"].tap()
        for zone in 0..<3 {
            for _ in 0..<8 { app.buttons["tuneFuelPlus\(zone)"].tap() }
            for _ in 0..<8 { app.buttons["tuneIgnPlus\(zone)"].tap() }
        }
        app.buttons["tuneRun2"].tap()
        XCTAssertTrue(app.staticTexts["tuneResultRating"].waitForExistence(timeout: 25))
        keep(XCUIScreen.main.screenshot(), "en-cars-6-master-result")
        app.buttons["tuneFlash"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 0")
        app.buttons["dyno"].tap()
        XCTAssertTrue(app.staticTexts["dynoFactory"].waitForExistence(timeout: 5))
        app.buttons["dynoBack"].tap()

        app.buttons["garageNext"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Apex Ultra")
        app.buttons["part2"].tap()
        app.buttons["enterConfirm"].tap()
        XCTAssertTrue(app.staticTexts["rigTitle"].waitForExistence(timeout: 5))
        app.buttons["rigLaunch"].tap()
        XCTAssertTrue(app.staticTexts["rigSpring"].waitForExistence(timeout: 5))
        app.buttons["rigBack"].tap()
        app.buttons["rigGo"].tap()
        XCTAssertEqual(label(app, "stock2"), "In stock: 0")
        app.buttons["garageBack"].tap()

        XCTAssertEqual(shares(app, "en-cars-7-apex-same"), apex)
        app.buttons["carPrev"].tap()
        let kaze = shares(app, "en-cars-8-kaze-master")
        XCTAssertNotEqual(kaze[0], "0%")
        XCTAssertEqual(Array(kaze.suffix(2)), ["0%", "0%"])
        app.terminate()

        let again = launch(language: "en", locale: "en_US", save: nil)
        XCTAssertEqual(shares(again, "en-cars-9-kaze-relaunch"), kaze)
        again.buttons["carNext"].tap()
        XCTAssertEqual(shares(again, "en-cars-10-apex-relaunch"), apex)
        again.buttons["carPrev"].tap()
        again.buttons["garage"].tap()
        XCTAssertEqual(label(again, "garageCar"), "Kaze SX-2")
        again.buttons["dyno"].tap()
        XCTAssertTrue(again.staticTexts["dynoFactory"].waitForExistence(timeout: 5))
        keep(XCUIScreen.main.screenshot(), "en-cars-11-dyno-relaunch")
    }

    private func worksSave() -> String {
        String(save(parts: "", cars: CarSaveUITests.androidKaze).dropLast()) + CarSaveUITests.workshop + "}"
    }

    private func engineWorksKeepTheirTime(language: String, locale: String, prefix: String) {
        let app = launch(language: language, locale: locale, save: worksSave())
        let tuned = shares(app, "\(prefix)-works-0-android")
        XCTAssertEqual(Array(tuned.prefix(2)), language == "ru" ? ["50 %", "30 %"] : ["50%", "30%"])
        let time = raceTime(app, "\(prefix)-works-1-race")
        XCTAssertTrue(time.replacingOccurrences(of: ",", with: ".").hasPrefix("21.69"), time)
        app.terminate()

        let again = launch(language: language, locale: locale, save: nil)
        XCTAssertEqual(shares(again, "\(prefix)-works-2-relaunch"), tuned)
        XCTAssertEqual(raceTime(again, "\(prefix)-works-3-race-after-relaunch"), time)
    }

    func testRussianAnAndroidSaveWithEngineWorksDrivesKazeToTheAndroidTimeAndKeepsItAfterARelaunch() {
        engineWorksKeepTheirTime(language: "ru", locale: "ru_RU", prefix: "ru")
    }

    func testEnglishAnAndroidSaveWithEngineWorksDrivesKazeToTheAndroidTimeAndKeepsItAfterARelaunch() {
        engineWorksKeepTheirTime(language: "en", locale: "en_US", prefix: "en")
    }
}
