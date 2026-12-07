import XCTest

final class FlashUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func save(common: Int, rare: Int, epic: Int) -> String {
        "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{\"ecu_connector\":[\(common),\(rare),\(epic)]},"
            + "\"shards\":{},\"consumables\":{},\"owned\":[\"kaze_sx2\"],\"seed\":\"7\",\"dailyClaims\":5,"
            + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
            + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{}}"
    }

    private func novice(_ app: XCUIApplication) {
        app.buttons["part0"].tap()
        app.buttons["enterNovice"].tap()
        XCTAssertTrue(app.staticTexts["flashTitle"].waitForExistence(timeout: 5))
    }

    private func stands(_ app: XCUIApplication) -> Bool {
        var seen = Set<String>()
        for _ in 0..<3 {
            seen.insert(label(app, "flashCursor"))
            Thread.sleep(forTimeInterval: 0.4)
        }
        return seen.count == 1
    }

    func testRussianNoviceLosesAnAttemptOnGreyFlashesThirtyPercentOnBlueAndASecondBlueKeepsTheMap() throws {
        let app = launch(language: "ru", locale: "ru_RU", save: save(common: 2, rare: 0, epic: 0), flashHits: "GB")
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock0"), "В наличии: 2")
        app.buttons["part0"].tap()
        XCTAssertEqual(label(app, "enterStock"), "2 > 1")
        XCTAssertEqual(label(app, "enterNoviceNote"), "до 50 %")
        XCTAssertEqual(label(app, "enterMasterNote"), "до 100 %")
        keep(XCUIScreen.main.screenshot(), "ru-flash-0-levels")
        app.buttons["enterNovice"].tap()

        XCTAssertEqual(label(app, "flashTitle"), "Прошивка ЭБУ: Новичок")
        XCTAssertEqual(label(app, "flashHint"), "Нажмите ПРОШИТЬ, когда указатель в синем или сиреневом секторе.")
        XCTAssertEqual((0..<4).map { label(app, "flashLegend\($0)") }, ["КРАСНЫЙ: коннектор сгорит", "СЕРЫЙ: минус попытка", "СИНИЙ: 30 %", "СИРЕНЕВЫЙ: 50 %"])
        XCTAssertEqual(label(app, "flashAttempts"), "Осталось попыток: 2")
        XCTAssertEqual(label(app, "flashMove"), "Сиреневый сектор меняет место раз в 3 пробега.")
        XCTAssertEqual(app.buttons["flashButton"].label, "ПРОШИТЬ")
        XCTAssertFalse(app.staticTexts["flashGreyHit"].exists)
        XCTAssertFalse(stands(app))
        keep(XCUIScreen.main.screenshot(), "ru-flash-1-bar")

        app.buttons["flashBack"].tap()
        XCTAssertEqual(label(app, "flashLeaveTitle"), "Выйти в гараж?")
        XCTAssertEqual(label(app, "flashLeaveText"), "Коннектор уже потрачен: карта ЭБУ не изменится.")
        XCTAssertTrue(stands(app))
        keep(XCUIScreen.main.screenshot(), "ru-flash-2-leave")
        app.buttons["flashStay"].tap()
        XCTAssertFalse(app.staticTexts["flashLeaveTitle"].exists)

        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertEqual(label(app, "flashPaused"), "ПАУЗА. Коснитесь, чтобы продолжить.")
        XCTAssertTrue(stands(app))
        keep(XCUIScreen.main.screenshot(), "ru-flash-2-paused")
        app.buttons["flashResume"].tap()
        XCTAssertFalse(app.staticTexts["flashPaused"].exists)
        XCTAssertFalse(stands(app))
        XCTAssertEqual(label(app, "flashAttempts"), "Осталось попыток: 2")

        app.buttons["flashButton"].tap()
        XCTAssertEqual(label(app, "flashGreyHit"), "Серый сектор: попытка потрачена.")
        XCTAssertEqual(label(app, "flashAttempts"), "Осталось попыток: 1")
        keep(XCUIScreen.main.screenshot(), "ru-flash-3-grey")

        app.buttons["flashButton"].tap()
        XCTAssertEqual(label(app, "flashResultTitle"), "Итог")
        XCTAssertEqual(label(app, "flashOutcome"), "Синий сектор: прошивка на 30 % потенциала.")
        XCTAssertEqual(label(app, "flashPotential"), "Потенциал прошивки")
        XCTAssertEqual(label(app, "flashBlueTick"), "30 %")
        XCTAssertEqual(label(app, "flashPurpleTick"), "50 %")
        XCTAssertEqual(label(app, "flashMasterMark"), "МАСТЕР 100 %")
        XCTAssertEqual(label(app, "flashTorque"), "352 > 361 Нм (+9)")
        XCTAssertEqual(label(app, "flashPower"), "240 > 247 л.с. (+7)")
        XCTAssertEqual(label(app, "flashHalf"), "22,32 > 22,20 с (-0,12)")
        XCTAssertFalse(app.staticTexts["flashKept"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-flash-4-result")
        app.buttons["flashExit"].tap()

        XCTAssertEqual(label(app, "stock0"), "В наличии: 1")
        XCTAssertEqual(label(app, "balance"), "500")
        app.buttons["dyno"].tap()
        XCTAssertEqual(label(app, "dynoFactory"), "заводская карта (пунктир)")
        keep(XCUIScreen.main.screenshot(), "ru-flash-5-dyno")
        app.buttons["dynoBack"].tap()

        novice(app)
        app.buttons["flashButton"].tap()
        XCTAssertEqual(label(app, "flashGreyHit"), "Серый сектор: попытка потрачена.")
        app.buttons["flashButton"].tap()
        XCTAssertEqual(label(app, "flashOutcome"), "Синий сектор: прошивка на 30 % потенциала.")
        XCTAssertEqual(label(app, "flashKept"), "На машине уже стоит карта лучше: она осталась.")
        XCTAssertFalse(app.staticTexts["flashTorque"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-flash-6-kept")
        app.buttons["flashExit"].tap()
        XCTAssertEqual(label(app, "stock0"), "В наличии: 0")
    }

    func testEnglishRareConnectorHitsPurpleForHalfAndThenOnlyMasterCanAddMore() throws {
        let app = launch(language: "en", locale: "en_US", save: save(common: 0, rare: 1, epic: 1), tuneRuns: 3, flashHits: "P")
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 2")
        app.buttons["part0"].tap()
        XCTAssertEqual(app.buttons["enterNovice"].label, "NOVICE")
        XCTAssertEqual(app.buttons["enterMaster"].label, "MASTER")
        XCTAssertEqual(label(app, "enterNoviceNote"), "up to 50 %")
        XCTAssertEqual(label(app, "enterMasterNote"), "up to 100 %")
        keep(XCUIScreen.main.screenshot(), "en-flash-0-levels")
        app.buttons["buyCancel"].tap()
        XCTAssertFalse(app.staticTexts["enterText"].exists)
        XCTAssertEqual(label(app, "stock0"), "In stock: 2")

        novice(app)
        XCTAssertEqual(label(app, "flashTitle"), "ECU flash: Novice")
        XCTAssertEqual(label(app, "flashHint"), "Press FLASH when the pointer is on a blue or purple sector.")
        XCTAssertEqual((0..<4).map { label(app, "flashLegend\($0)") }, ["RED: connector burns", "GREY: lose an attempt", "BLUE: 30 %", "PURPLE: 50 %"])
        XCTAssertEqual(label(app, "flashAttempts"), "Attempts left: 2")
        XCTAssertEqual(label(app, "flashMove"), "The purple sector moves every 3 passes.")
        XCTAssertEqual(app.buttons["flashButton"].label, "FLASH")
        keep(XCUIScreen.main.screenshot(), "en-flash-1-rare-bar")
        app.buttons["flashButton"].tap()
        XCTAssertEqual(label(app, "flashResultTitle"), "Result")
        XCTAssertEqual(label(app, "flashOutcome"), "Purple sector: flashed at 50 % of the potential.")
        XCTAssertEqual(label(app, "flashTorque"), "352 > 368 Nm (+16)")
        XCTAssertEqual(label(app, "flashPower"), "240 > 252 hp (+12)")
        XCTAssertEqual(label(app, "flashHalf"), "22.32 > 22.12 s (-0.20)")
        XCTAssertEqual(label(app, "flashMasterMark"), "MASTER 100 %")
        keep(XCUIScreen.main.screenshot(), "en-flash-2-result")
        app.buttons["flashExit"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 1")

        app.buttons["part0"].tap()
        XCTAssertEqual(label(app, "enterNoviceNote"), "map is already better")
        XCTAssertFalse(app.buttons["enterNovice"].isSelected)
        keep(XCUIScreen.main.screenshot(), "en-flash-3-no-gain")
        app.buttons["enterNovice"].tap()
        XCTAssertEqual(label(app, "enterText"), "Spend 1 part to enter?")
        XCTAssertFalse(app.staticTexts["flashTitle"].exists)
        app.buttons["enterMaster"].tap()
        XCTAssertEqual(label(app, "tuneTitle"), "Stage 1: ECU tune")
        app.buttons["tuneBack"].tap()
        app.buttons["tuneGo"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 0")
    }

    func testEnglishEpicConnectorBurnsOnRedAndTwoGreyHitsChangeNothing() throws {
        var app = launch(language: "en", locale: "en_US", save: save(common: 0, rare: 0, epic: 2), flashHits: "R")
        app.buttons["garage"].tap()
        novice(app)
        keep(XCUIScreen.main.screenshot(), "en-flash-4-epic-bar")
        app.buttons["flashButton"].tap()
        XCTAssertEqual(label(app, "flashOutcome"), "Red sector: the connector burned. The ECU map did not change.")
        XCTAssertFalse(app.staticTexts["flashTorque"].exists)
        XCTAssertFalse(app.staticTexts["flashKept"].exists)
        keep(XCUIScreen.main.screenshot(), "en-flash-5-burned")
        app.buttons["flashExit"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 1")
        app.buttons["dyno"].tap()
        XCTAssertTrue(app.buttons["dynoBack"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["dynoFactory"].exists)
        app.terminate()

        app = launch(language: "en", locale: "en_US", save: nil, flashHits: "GG")
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 1")
        novice(app)
        app.buttons["flashButton"].tap()
        XCTAssertEqual(label(app, "flashGreyHit"), "Grey sector: an attempt is spent.")
        XCTAssertEqual(label(app, "flashAttempts"), "Attempts left: 1")
        app.buttons["flashBack"].tap()
        XCTAssertEqual(label(app, "flashLeaveText"), "The connector is already spent: the ECU map will not change.")
        app.buttons["flashStay"].tap()
        app.buttons["flashButton"].tap()
        XCTAssertEqual(label(app, "flashOutcome"), "No attempts left: nothing changed. The connector is spent.")
        keep(XCUIScreen.main.screenshot(), "en-flash-6-nothing")
        app.buttons["flashExit"].tap()
        XCTAssertEqual(label(app, "stock0"), "In stock: 0")
        XCTAssertEqual(label(app, "balance"), "500")
    }
}
