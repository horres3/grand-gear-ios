import XCTest

final class TuneUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func enter(language: String, locale: String) -> XCUIApplication {
        let app = launch(language: language, locale: locale)
        app.buttons["garage"].tap()
        app.buttons["buy0"].tap()
        app.buttons["buyConfirm"].tap()
        app.buttons["part0"].tap()
        app.buttons["enterConfirm"].tap()
        XCTAssertTrue(app.staticTexts["tuneTitle"].waitForExistence(timeout: 5))
        return app
    }

    private func texts(_ app: XCUIApplication, _ id: String) -> [String] {
        (0..<3).map { label(app, "\(id)\($0)") }
    }

    private func tap(_ app: XCUIApplication, _ id: String, times: Int) {
        let button = app.buttons[id]
        for _ in 0..<times { button.tap() }
    }

    func testRussianTuneGoesFromTheCardsToAFlashedMapOnTheStand() throws {
        let app = enter(language: "ru", locale: "ru_RU")
        XCTAssertEqual(label(app, "tuneTitle"), "Stage 1: прошивка ЭБУ")
        XCTAssertEqual(label(app, "tuneCard"), "1 / 3")
        XCTAssertEqual(label(app, "tuneIntroTitle"), "Угол зажигания")
        XCTAssertEqual(label(app, "tuneIntroFirst"), "Искра поджигает смесь чуть раньше, чем поршень дойдёт до верха. Чем раньше искра, тем больше момент.")
        XCTAssertFalse(app.buttons["tuneStart"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-tune-0-card")
        app.buttons["tuneNext"].tap()
        XCTAssertEqual(label(app, "tuneIntroTitle"), "Детонация")
        app.buttons["tuneNext"].tap()
        XCTAssertEqual(label(app, "tuneCard"), "3 / 3")
        XCTAssertEqual(label(app, "tuneIntroTitle"), "Ваша задача")
        XCTAssertFalse(app.buttons["tuneNext"].exists)
        XCTAssertEqual(app.buttons["tuneStart"].label, "ПОНЯТНО, К СТЕНДУ")
        keep(XCUIScreen.main.screenshot(), "ru-tune-1-task")

        app.buttons["tuneStart"].tap()
        XCTAssertTrue(app.staticTexts["tuneKnock"].waitForExistence(timeout: 6))
        app.buttons["tuneRollback"].tap()
        XCTAssertTrue(app.buttons["tuneToTune"].waitForExistence(timeout: 3))
        XCTAssertEqual(label(app, "tuneProbeTitle"), "Прогон 1: разведка")
        XCTAssertEqual(label(app, "tuneSensor"), "ДАТЧИК ДЕТОНАЦИИ")
        XCTAssertTrue(label(app, "tunePress").hasPrefix("Ваш ОТКАТ: "), label(app, "tunePress"))
        XCTAssertTrue(label(app, "tunePress").contains(" об/мин, опережение +"), label(app, "tunePress"))
        XCTAssertEqual(label(app, "tunePressNote"), "В записи есть шум до вашего нажатия: вы нажали с опозданием.")
        XCTAssertEqual(label(app, "tuneProbeNote"), "Стенд не называет точку начала детонации: читайте её по записи.")
        XCTAssertFalse(app.staticTexts["tuneKnock"].exists)
        XCTAssertEqual(label(app, "tuneIgn"), "0,0 град")
        keep(XCUIScreen.main.screenshot(), "ru-tune-2-rollback")

        app.buttons["tuneToTune"].tap()
        XCTAssertEqual(texts(app, "tuneZone"), ["2700-3600 об/мин", "4500-5400 об/мин", "6300-7200 об/мин"])
        XCTAssertEqual(texts(app, "tuneFuel"), ["12,5", "12,5", "12,5"])
        XCTAssertEqual(texts(app, "tuneIgn"), ["0,0", "0,0", "0,0"])
        XCTAssertEqual(label(app, "tuneFuelLabel0"), "ТОПЛИВО, AFR")
        XCTAssertEqual(label(app, "tuneIgnLabel0"), "УГОЛ ЗАЖИГАНИЯ")
        XCTAssertEqual(label(app, "tuneRunsLeft"), "Прогонов осталось: 1")
        XCTAssertEqual(label(app, "tuneTuneHint"), "Предел растёт с оборотами и с богатой смесью.")
        keep(XCUIScreen.main.screenshot(), "ru-tune-3-factory")
        for zone in 0..<3 {
            tap(app, "tuneFuelPlus\(zone)", times: 8)
            tap(app, "tuneIgnPlus\(zone)", times: 8)
        }
        XCTAssertEqual(texts(app, "tuneFuel"), ["11,6", "11,6", "11,6"])
        XCTAssertEqual(texts(app, "tuneIgn"), ["+0,8", "+0,8", "+0,8"])
        app.buttons["tuneIgnMinus2"].tap()
        XCTAssertEqual(label(app, "tuneIgn2"), "+0,7")
        app.buttons["tuneIgnPlus2"].tap()
        keep(XCUIScreen.main.screenshot(), "ru-tune-4-set")

        app.buttons["tuneRun2"].tap()
        XCTAssertEqual(label(app, "tuneCheckTitle"), "Прогон 2: проверка")
        XCTAssertEqual(label(app, "tuneCheckRun"), "Стенд проверяет вашу карту")
        XCTAssertTrue(app.staticTexts["tuneResultTitle"].waitForExistence(timeout: 20))
        XCTAssertEqual(label(app, "tuneResultTitle"), "Итог")
        XCTAssertEqual(label(app, "tuneResultTorque"), "371 Нм при 4000 об/мин")
        XCTAssertEqual(label(app, "tuneResultPower"), "189 кВт (253 л.с.) при 5850 об/мин")
        XCTAssertEqual(label(app, "tuneResultGain"), "+5,3 %")
        XCTAssertEqual(label(app, "tuneResultRating"), "Нормальная")
        XCTAssertEqual(texts(app, "tuneResultZoneName"), ["2700-3600 об/мин", "4500-5400 об/мин", "6300-7200 об/мин"])
        XCTAssertEqual(texts(app, "tuneResultZone"), ["запас 1,1 град", "запас 1,6 град", "запас 2,1 град"])
        XCTAssertFalse(app.staticTexts["tuneResultWarn"].exists)
        XCTAssertFalse(app.buttons["tuneBack"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-tune-5-result")

        app.buttons["tuneFlash"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")
        XCTAssertEqual(label(app, "stock0"), "В наличии: 0")
        XCTAssertEqual(label(app, "balance"), "250")
        app.buttons["dyno"].tap()
        XCTAssertEqual(label(app, "dynoFactory"), "заводская карта (пунктир)")
        app.buttons["dynoAuto"].tap()
        app.buttons["dynoGas"].press(forDuration: 30)
        XCTAssertTrue(label(app, "dynoResultTorque").hasPrefix("37"), label(app, "dynoResultTorque"))
        keep(XCUIScreen.main.screenshot(), "ru-tune-6-dyno-result")
        app.buttons["dynoClose"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")
    }

    func testEnglishKnockLeftAloneEndsInFailureAndTheMapStaysFactory() throws {
        let app = enter(language: "en", locale: "en_US")
        XCTAssertEqual(label(app, "tuneTitle"), "Stage 1: ECU tune")
        XCTAssertEqual(app.buttons["tuneSkip"].label, "SKIP")
        app.buttons["tuneSkip"].tap()
        XCTAssertEqual(label(app, "tuneProbeTitle"), "Run 1: recon")
        XCTAssertEqual(label(app, "tuneHint"), "Watch the sensor. Press ROLLBACK when the engine knocks.")
        XCTAssertEqual(app.buttons["tuneRollback"].label, "ROLLBACK")
        XCTAssertTrue(app.staticTexts["tuneKnock"].waitForExistence(timeout: 6))
        keep(XCUIScreen.main.screenshot(), "en-tune-0-knock")
        XCTAssertTrue(app.staticTexts["tuneFailTitle"].waitForExistence(timeout: 8))
        XCTAssertEqual(label(app, "tuneFailTitle"), "FAILURE")
        XCTAssertEqual(label(app, "tuneFailText1"), "Knock was not stopped in time: the engine is damaged.")
        XCTAssertEqual(label(app, "tuneFailText2"), "The connector is spent, the ECU map stays factory.")
        XCTAssertFalse(app.buttons["tuneBack"].exists)
        XCTAssertFalse(app.buttons["tuneToTune"].exists)
        keep(XCUIScreen.main.screenshot(), "en-tune-1-failure")
        app.buttons["tuneFailExit"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")
        XCTAssertEqual(label(app, "stock0"), "In stock: 0")
        app.buttons["dyno"].tap()
        XCTAssertTrue(app.buttons["dynoGas"].exists)
        XCTAssertFalse(app.staticTexts["dynoFactory"].exists)
    }

    func testEnglishEarlyPressThenAMapWithKnockIsWeakAndCancelKeepsTheFactoryMap() throws {
        let app = enter(language: "en", locale: "en_US")
        app.buttons["tuneSkip"].tap()
        app.buttons["tuneRollback"].tap()
        XCTAssertTrue(app.buttons["tuneToTune"].waitForExistence(timeout: 3))
        XCTAssertTrue(label(app, "tunePress").hasPrefix("Your ROLLBACK: "), label(app, "tunePress"))
        XCTAssertEqual(label(app, "tunePressNote"), "The record is quiet before your press: the limit is above this point.")
        keep(XCUIScreen.main.screenshot(), "en-tune-2-early")
        app.buttons["tuneToTune"].tap()
        XCTAssertEqual(texts(app, "tuneFuel"), ["12.5", "12.5", "12.5"])

        app.buttons["tuneFuelPlus2"].press(forDuration: 3)
        XCTAssertEqual(label(app, "tuneFuel2"), "10.4")
        app.buttons["tuneReset"].tap()
        XCTAssertEqual(texts(app, "tuneFuel"), ["12.5", "12.5", "12.5"])
        app.buttons["tuneIgnPlus1"].press(forDuration: 7)
        XCTAssertEqual(texts(app, "tuneIgn"), ["0.0", "+8.0", "0.0"])
        app.buttons["tuneFuelMinus0"].press(forDuration: 3)
        XCTAssertEqual(texts(app, "tuneFuel"), ["15.6", "12.5", "12.5"])
        keep(XCUIScreen.main.screenshot(), "en-tune-3-over")

        app.buttons["tuneRun2"].tap()
        XCTAssertEqual(label(app, "tuneCheckRun"), "The stand runs your map")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["tunePaused"].waitForExistence(timeout: 5))
        XCTAssertEqual(label(app, "tunePaused"), "PAUSED. Tap to continue.")
        XCTAssertFalse(app.staticTexts["tuneResultTitle"].exists)
        keep(XCUIScreen.main.screenshot(), "en-tune-4-paused")
        app.buttons["tuneResume"].tap()
        XCTAssertFalse(app.staticTexts["tunePaused"].exists)

        XCTAssertTrue(app.staticTexts["tuneResultTitle"].waitForExistence(timeout: 25))
        XCTAssertEqual(label(app, "tuneCheckKnock0"), "KNOCK")
        XCTAssertEqual(label(app, "tuneCheckKnock1"), "KNOCK")
        XCTAssertFalse(app.staticTexts["tuneCheckKnock2"].exists)
        XCTAssertEqual(label(app, "tuneResultTorque"), "289 Nm at 6130 rpm")
        XCTAssertEqual(label(app, "tuneResultPower"), "186 kW (249 hp) at 6130 rpm")
        XCTAssertEqual(label(app, "tuneResultGain"), "-50.0 %")
        XCTAssertEqual(label(app, "tuneResultRating"), "Weak")
        XCTAssertEqual(texts(app, "tuneResultZone"), ["KNOCK", "KNOCK", "margin 1.6 deg"])
        XCTAssertEqual(label(app, "tuneResultWarn"), "Knock: in a race torque is cut and the engine wears.")
        XCTAssertEqual(app.buttons["tuneFlash"].label, "FLASH")
        keep(XCUIScreen.main.screenshot(), "en-tune-5-knock-result")
        app.buttons["tuneCancel"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 0")
        app.buttons["dyno"].tap()
        XCTAssertFalse(app.staticTexts["dynoFactory"].exists)
    }
}
