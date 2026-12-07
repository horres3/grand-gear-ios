import XCTest

final class SuspensionRigUITests: XCTestCase {
    private static let raceHoldS = 27.0
    private static let trackPad = 26.0
    private static let sliderW = 290.0

    override func setUp() {
        continueAfterFailure = false
    }

    private func save(springs: [Int], connectors: Int = 0, owned: [String] = ["kaze_sx2"]) -> String {
        let cars = owned.map { "\"\($0)\"" }.joined(separator: ",")
        return "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{\"suspension_spring\":[\(springs.map(String.init).joined(separator: ","))],\"ecu_connector\":[\(connectors),0,0]},"
            + "\"shards\":{},\"consumables\":{},\"owned\":[\(cars)],\"seed\":\"7\",\"dailyClaims\":5,"
            + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
            + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{}}"
    }

    private func enter(_ app: XCUIApplication) {
        app.buttons["part2"].tap()
        app.buttons["enterConfirm"].tap()
        XCTAssertTrue(app.staticTexts["rigTitle"].waitForExistence(timeout: 5))
    }

    private func slide(_ app: XCUIApplication, _ slider: Int, to value: Double) {
        let x = (SuspensionRigUITests.trackPad + (SuspensionRigUITests.sliderW - 2 * SuspensionRigUITests.trackPad) * value) / SuspensionRigUITests.sliderW
        app.otherElements["rigSlider\(slider)"].coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap()
    }

    private func launchAndRead(_ app: XCUIApplication) {
        app.buttons["rigLaunch"].tap()
        XCTAssertTrue(app.staticTexts["rigSpring"].waitForExistence(timeout: 5))
    }

    private func raceTime(_ app: XCUIApplication) -> String {
        app.buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["problem"].exists)
        gas.press(forDuration: SuspensionRigUITests.raceHoldS)
        let time = label(app, "resultTime")
        keep(XCUIScreen.main.screenshot(), "ru-rig-8-race")
        app.buttons["retry"].tap()
        XCTAssertTrue(gas.waitForExistence(timeout: 5))
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        return time
    }

    func testRussianHintsBottomingPauseLeaveAndTheInstalledSetupDrivesTheRace() throws {
        let app = launch(language: "ru", locale: "ru_RU", save: save(springs: [2, 0, 0], connectors: 1), flashHits: "B")
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock2"), "В наличии: 2")
        enter(app)
        XCTAssertEqual(label(app, "rigTitle"), "СТЕНД ПОДВЕСКИ: Kaze SX-2")
        XCTAssertEqual(label(app, "rigLaunchesLabel"), "ПРОБНЫЕ СТАРТЫ")
        XCTAssertEqual(label(app, "rigLaunches"), "3 / 3")
        XCTAssertEqual(label(app, "rigMessage"), "Поставьте ползунки и нажмите ПРОБНЫЙ СТАРТ")
        XCTAssertEqual(label(app, "rigReadTitle"), "ЧТО ПОКАЗАЛ СТАРТ")
        XCTAssertEqual((0..<3).map { label(app, "rigNoData\($0)") }, ["нет данных", "нет данных", "нет данных"])
        XCTAssertEqual((0..<3).map { label(app, "rigSliderName\($0)") }, ["ПРУЖИНА", "ДЕМПФЕР", "КЛИРЕНС"])
        XCTAssertEqual((0..<3).map { label(app, "rigLow\($0)") }, ["мягче", "слабее", "ниже: миля"])
        XCTAssertEqual((0..<3).map { label(app, "rigHigh\($0)") }, ["жёстче", "сильнее", "выше: старт"])
        XCTAssertEqual(label(app, "rigClearance"), "12 см")
        XCTAssertEqual(label(app, "rigTravel"), "ХОД")
        XCTAssertEqual(label(app, "rigStopMark"), "ОТБОЙНИК")
        XCTAssertEqual(label(app, "rigBlueTick"), "30 %")
        XCTAssertEqual(label(app, "rigPurpleTick"), "50 %")
        XCTAssertEqual(app.buttons["rigLaunch"].label, "ПРОБНЫЙ СТАРТ")
        XCTAssertTrue(app.buttons["rigLaunch"].isSelected)
        XCTAssertEqual(app.buttons["rigInstall"].label, "УСТАНОВИТЬ")
        XCTAssertFalse(app.buttons["rigInstall"].isSelected)
        XCTAssertEqual(app.otherElements["rigSlider0"].value as? String, "50")
        keep(XCUIScreen.main.screenshot(), "ru-rig-0-start")

        launchAndRead(app)
        XCTAssertEqual(label(app, "rigLaunches"), "2 / 3")
        XCTAssertEqual(label(app, "rigSpring"), "мягче")
        XCTAssertEqual(label(app, "rigDamper"), "сильнее")
        XCTAssertEqual(label(app, "rigStop"), "запас есть")
        XCTAssertEqual(label(app, "rigShare"), "16 %")
        XCTAssertEqual(label(app, "rigTimes"), "Полмили 22,23 с / миля 35,06 с")
        XCTAssertEqual(label(app, "rigMessage"), "Поправьте ползунки по подсказкам")
        keep(XCUIScreen.main.screenshot(), "ru-rig-1-reading")

        slide(app, 2, to: 0)
        XCTAssertEqual(label(app, "rigClearance"), "8 см")
        XCTAssertEqual(app.otherElements["rigSlider2"].value as? String, "0")
        launchAndRead(app)
        XCTAssertEqual(label(app, "rigStop"), "пробой")
        XCTAssertEqual(label(app, "rigMessage"), "Пробой: поднимите машину или возьмите пружину жёстче")
        XCTAssertEqual(label(app, "rigLaunches"), "1 / 3")
        keep(XCUIScreen.main.screenshot(), "ru-rig-2-bottom")

        slide(app, 2, to: 0.4)
        XCTAssertEqual(label(app, "rigClearance"), "12 см")
        app.buttons["rigBack"].tap()
        XCTAssertEqual(label(app, "rigLeaveTitle"), "Выйти в гараж?")
        XCTAssertEqual(label(app, "rigLeaveText"), "Пружина уже потрачена: подвеска останется прежней.")
        keep(XCUIScreen.main.screenshot(), "ru-rig-3-leave")
        app.buttons["rigStay"].tap()
        XCTAssertFalse(app.staticTexts["rigLeaveTitle"].exists)

        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertEqual(label(app, "rigPaused"), "ПАУЗА. Коснитесь, чтобы продолжить.")
        keep(XCUIScreen.main.screenshot(), "ru-rig-4-paused")
        app.buttons["rigResume"].tap()
        XCTAssertFalse(app.staticTexts["rigPaused"].exists)

        launchAndRead(app)
        XCTAssertEqual(label(app, "rigLaunches"), "0 / 3")
        XCTAssertEqual(label(app, "rigStop"), "запас есть")
        XCTAssertEqual(label(app, "rigMessage"), "Стартов нет: последняя правка вслепую и УСТАНОВИТЬ")
        XCTAssertFalse(app.buttons["rigLaunch"].isSelected)
        XCTAssertTrue(app.buttons["rigInstall"].isSelected)
        app.buttons["rigLaunch"].tap()
        XCTAssertEqual(label(app, "rigLaunches"), "0 / 3")
        keep(XCUIScreen.main.screenshot(), "ru-rig-5-blind")

        app.buttons["rigInstall"].tap()
        XCTAssertEqual(label(app, "rigResultTitle"), "ИТОГ СТЕНДА")
        XCTAssertEqual(label(app, "rigResultPotential"), "Потенциал подвески")
        XCTAssertEqual(label(app, "rigResultShare"), "16 %")
        XCTAssertTrue(label(app, "rigResultLine").hasPrefix("Установлено: +"), label(app, "rigResultLine"))
        XCTAssertEqual(label(app, "rig60Label"), "60 футов")
        XCTAssertEqual(label(app, "rigHalfLabel"), "Полмили")
        XCTAssertEqual(label(app, "rigMileLabel"), "Миля")
        XCTAssertTrue(label(app, "rigHalf").hasPrefix("22,32 > "), label(app, "rigHalf"))
        XCTAssertTrue(label(app, "rigMile").hasPrefix("35,15 > "), label(app, "rigMile"))
        XCTAssertFalse(app.staticTexts["rigAwd"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists)
        let half = label(app, "rigHalf")
        keep(XCUIScreen.main.screenshot(), "ru-rig-6-result")
        app.buttons["rigExit"].tap()
        XCTAssertEqual(label(app, "stock2"), "В наличии: 1")

        enter(app)
        XCTAssertEqual(label(app, "rigLaunches"), "3 / 3")
        slide(app, 2, to: 0)
        app.buttons["rigInstall"].tap()
        XCTAssertEqual(label(app, "rigResultLine"), "Прежняя настройка не хуже. Она сохранена.")
        keep(XCUIScreen.main.screenshot(), "ru-rig-7-kept")
        app.buttons["rigExit"].tap()
        XCTAssertEqual(label(app, "stock2"), "В наличии: 0")

        app.buttons["garageBack"].tap()
        let now = try XCTUnwrap(half.components(separatedBy: " > ").last)
        XCTAssertEqual(raceTime(app), now)

        app.buttons["garage"].tap()
        app.buttons["part0"].tap()
        app.buttons["enterNovice"].tap()
        XCTAssertTrue(app.staticTexts["flashTitle"].waitForExistence(timeout: 5))
        app.buttons["flashButton"].tap()
        let flashHalf = label(app, "flashHalf")
        XCTAssertTrue(flashHalf.hasPrefix(now.replacingOccurrences(of: " с", with: " > ")), flashHalf)
        keep(XCUIScreen.main.screenshot(), "ru-rig-9-flash")
    }

    func testEnglishAllWheelDriveRigKeepsTheBetterFactorySetupAndLeaveSpendsTheSpring() throws {
        let app = launch(language: "en", locale: "en_US", save: save(springs: [0, 1, 1], owned: ["kaze_sx2", "horizon_gtx"]))
        for _ in 0..<3 { app.buttons["carNext"].tap() }
        XCTAssertEqual(label(app, "carName"), "Horizon GT-X")
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock2"), "In stock: 2")
        enter(app)
        XCTAssertEqual(label(app, "rigTitle"), "SUSPENSION RIG: Horizon GT-X")
        XCTAssertEqual(label(app, "rigLaunchesLabel"), "TEST LAUNCHES")
        XCTAssertEqual(label(app, "rigLaunches"), "5 / 5")
        XCTAssertEqual(label(app, "rigMessage"), "Set the sliders and press TEST LAUNCH")
        XCTAssertEqual((0..<3).map { label(app, "rigSliderName\($0)") }, ["SPRING", "DAMPER", "HEIGHT"])
        XCTAssertEqual((0..<3).map { label(app, "rigLow\($0)") }, ["softer", "weaker", "lower: mile"])
        XCTAssertEqual((0..<3).map { label(app, "rigHigh\($0)") }, ["stiffer", "stronger", "higher: launch"])
        XCTAssertEqual(label(app, "rigClearance"), "12 cm")
        keep(XCUIScreen.main.screenshot(), "en-rig-0-start")
        let spring = app.otherElements["rigSlider0"]
        spring.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.2, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.98)))
        XCTAssertEqual(spring.value as? String, "100")
        spring.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.2, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.98)))
        XCTAssertEqual(spring.value as? String, "0")

        slide(app, 0, to: 0)
        slide(app, 1, to: 1)
        XCTAssertEqual(app.otherElements["rigSlider0"].value as? String, "0")
        XCTAssertEqual(app.otherElements["rigSlider1"].value as? String, "100")
        launchAndRead(app)
        XCTAssertEqual(label(app, "rigSpring"), "stiffer")
        XCTAssertEqual(label(app, "rigDamper"), "weaker")
        XCTAssertTrue(label(app, "rigTimes").hasPrefix("Half mile 21."), label(app, "rigTimes"))
        XCTAssertEqual(label(app, "rigLaunches"), "4 / 5")
        XCTAssertEqual(label(app, "rigMessage"), "Adjust the sliders by the hints")
        keep(XCUIScreen.main.screenshot(), "en-rig-1-reading")

        slide(app, 0, to: 0.5)
        slide(app, 1, to: 0.5)
        app.buttons["rigInstall"].tap()
        XCTAssertEqual(label(app, "rigResultTitle"), "RIG RESULT")
        XCTAssertEqual(label(app, "rigResultLine"), "The previous setup is not worse. It is kept.")
        XCTAssertEqual(label(app, "rigAwd"), "All-wheel drive: the spring barely changes the launch, ride height does")
        XCTAssertTrue(label(app, "rigHalf").hasPrefix("21.15 > "), label(app, "rigHalf"))
        keep(XCUIScreen.main.screenshot(), "en-rig-2-kept")
        app.buttons["rigExit"].tap()
        XCTAssertEqual(label(app, "stock2"), "In stock: 1")

        enter(app)
        XCTAssertEqual(label(app, "rigLaunches"), "7 / 7")
        app.buttons["rigBack"].tap()
        XCTAssertEqual(label(app, "rigLeaveTitle"), "Leave to the garage?")
        XCTAssertEqual(label(app, "rigLeaveText"), "The spring is already spent: the suspension stays as it was.")
        XCTAssertEqual(app.buttons["rigGo"].label, "LEAVE")
        keep(XCUIScreen.main.screenshot(), "en-rig-3-leave")
        app.buttons["rigGo"].tap()
        XCTAssertEqual(label(app, "stock2"), "In stock: 0")
    }

    func testWithoutASpringTheSlotOffersToBuyOneAndNothingIsSpent() {
        let app = launch(language: "ru", locale: "ru_RU", save: save(springs: [0, 0, 0]))
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock2"), "В наличии: 0")
        app.buttons["part2"].tap()
        if app.buttons["enterConfirm"].exists { app.buttons["enterConfirm"].tap() }
        XCTAssertTrue(app.staticTexts["offerName"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["rigTitle"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-rig-10-no-spring")
        app.buttons["buyCancel"].tap()
        XCTAssertEqual(label(app, "stock2"), "В наличии: 0")
        XCTAssertEqual(label(app, "balance"), "500")
    }
}
