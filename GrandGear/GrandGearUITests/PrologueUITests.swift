import XCTest

final class PrologueUITests: XCTestCase {
    private static let yardHoldS = 22.33 + 4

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

    private func passCoach(_ app: XCUIApplication) -> [String] {
        var names: [String] = []
        while names.count < 6, app.buttons["coachNext"].waitForExistence(timeout: 1.5) {
            names.append(any(app, "coachName").label)
            Thread.sleep(forTimeInterval: 0.4)
            app.buttons["coachNext"].tap()
        }
        return names
    }

    private func walk(_ language: String, _ locale: String, _ lines: [String: String]) {
        let app = launch(language: language, locale: locale, flashHits: "B", prologue: true)
        XCTAssertTrue(any(app, "coachPart").waitForExistence(timeout: 5))
        XCTAssertEqual(any(app, "coachPart").label, lines["part1"])
        shot("\(language)-1-keys")
        XCTAssertEqual(passCoach(app).count, 3)
        XCTAssertEqual(hint(app), lines["hubTrack"])
        shot("\(language)-2-hub-track")
        app.buttons["track"].tap()
        XCTAssertTrue(app.buttons["gas"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["auto"].exists)
        XCTAssertFalse(app.buttons["shiftUp"].exists)
        XCTAssertFalse(app.buttons["coachSkip"].exists)
        Thread.sleep(forTimeInterval: 1)
        shot("\(language)-3-race-start")
        app.buttons["gas"].press(forDuration: PrologueUITests.yardHoldS)
        XCTAssertTrue(app.staticTexts["resultTime"].waitForExistence(timeout: 5))
        XCTAssertTrue(any(app, "hintLine").label.hasPrefix(lines["ray"] ?? "-"), any(app, "hintLine").label)
        XCTAssertFalse(app.buttons["retry"].exists)
        shot("\(language)-4-race-lost")
        app.buttons["toGarage"].tap()
        XCTAssertTrue(any(app, "planTitle").waitForExistence(timeout: 5))
        shot("\(language)-5-plan")
        XCTAssertEqual(passCoach(app).count, 1)
        XCTAssertTrue(hint(app).contains("750"))
        shot("\(language)-6-buy")
        app.buttons["part0"].tap()
        XCTAssertTrue(app.buttons["buyConfirm"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        shot("\(language)-7-buy-dialog")
        app.buttons["buyConfirm"].tap()
        XCTAssertEqual(hint(app), lines["flashCard"])
        app.buttons["part0"].tap()
        XCTAssertTrue(app.buttons["enterNovice"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(hint(app), lines["novice"])
        shot("\(language)-8-novice")
        app.buttons["enterNovice"].tap()
        XCTAssertEqual(hint(app), lines["practice"])
        shot("\(language)-9-practice")
        app.buttons["flashButton"].tap()
        XCTAssertTrue(app.buttons["practiceGo"].waitForExistence(timeout: 5))
        shot("\(language)-10-practiced")
        app.buttons["practiceGo"].tap()
        XCTAssertTrue(app.buttons["flashButton"].waitForExistence(timeout: 5))
        XCTAssertFalse(any(app, "coachHint").exists)
        app.buttons["flashButton"].tap()
        XCTAssertTrue(any(app, "flashRay").waitForExistence(timeout: 5))
        shot("\(language)-11-flash-ray")
        app.buttons["flashExit"].tap()
        XCTAssertEqual(hint(app), lines["garageDyno"])
        app.buttons["dyno"].tap()
        XCTAssertTrue(app.buttons["dynoAuto"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["dynoAuto"].isSelected)
        XCTAssertEqual(hint(app), lines["dynoRun"])
        shot("\(language)-12-dyno")
        app.buttons["dynoGas"].press(forDuration: 30)
        XCTAssertTrue(any(app, "dynoNote").waitForExistence(timeout: 5))
        XCTAssertEqual(any(app, "dynoNote").label, lines["dynoGain"])
        shot("\(language)-13-dyno-ray")
        app.buttons["dynoClose"].tap()
        XCTAssertEqual(hint(app), lines["garageRematch"])
        app.buttons["garageBack"].tap()
        XCTAssertEqual(hint(app), lines["hubRematch"])
        shot("\(language)-14-hub-rematch")
        app.buttons["track"].tap()
        XCTAssertTrue(app.buttons["shiftUp"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["auto"].exists)
        app.buttons["gas"].press(forDuration: 5)
        XCTAssertEqual(hint(app), lines["pause"])
        shot("\(language)-15-pause")
        app.buttons["shiftUp"].tap()
        XCTAssertFalse(any(app, "coachHint").waitForExistence(timeout: 1))
        while !app.staticTexts["resultTime"].exists {
            if app.buttons["gas"].isHittable { app.buttons["gas"].press(forDuration: 3) }
            if app.staticTexts["resultTime"].waitForExistence(timeout: 3) { break }
            if app.buttons["shiftUp"].isHittable { app.buttons["shiftUp"].tap() }
        }
        XCTAssertEqual(any(app, "hintLine").label, lines["rematchLost"])
        shot("\(language)-16-rematch-lost")
        app.buttons["toMenu"].tap()
        XCTAssertEqual(hint(app), lines["hubRematch"])
        Thread.sleep(forTimeInterval: 0.5)
        app.buttons["coachSkip"].tap()
        XCTAssertTrue(any(app, "skipTitle").waitForExistence(timeout: 5))
        shot("\(language)-17-skip")
        app.buttons["skipYes"].tap()
        XCTAssertFalse(any(app, "coachHint").waitForExistence(timeout: 1.5))
        app.terminate()
        let again = launch(language: language, locale: locale, save: nil, prologue: true)
        XCTAssertFalse(any(again, "coachHint").waitForExistence(timeout: 1.5))
        XCTAssertFalse(again.buttons["coachNext"].exists)
    }

    func testRussianANewPlayerWalksThePrologueFromTheKeysToTheSkip() {
        walk("ru", "ru_RU", [
            "part1": "ПРОЛОГ 1 / 5",
            "ray": "РЭЙ",
            "hubTrack": "Король двора ждёт на трассе. Полмили, без форы.",
            "flashCard": "Коннектор на складе. Жми на карточку и выбирай «НОВИЧОК».",
            "novice": "«НОВИЧОК» прошивает полоской, без ручной карты. Для начала то, что надо.",
            "practice": "Синее: прибавка. Красное: деталь сгорит. Серое: мимо. Сначала пристреляйся.",
            "garageDyno": "Глянем на стенде, что дала прошивка.",
            "dynoRun": "Жми и держи ГАЗ: стенд снимет кривую.",
            "dynoGain": "РЭЙ: Кривая выше: это твоя прибавка.",
            "garageRematch": "Теперь реванш. Трасса на улице.",
            "hubRematch": "Реванш с Королём двора. Передачи теперь твои.",
            "pause": "Три лампы горят. Жми ВВЕРХ!",
            "rematchLost": "РЭЙ: Жми ВВЕРХ на третьей лампе: не раньше и не позже. Ещё раз!",
        ])
    }

    func testEnglishANewPlayerWalksThePrologueFromTheKeysToTheSkip() {
        walk("en", "en_US", [
            "part1": "PROLOGUE 1 / 5",
            "ray": "RAY",
            "hubTrack": "The Yard King waits at the track. Half a mile, no head start.",
            "flashCard": "The connector is in stock. Tap its card and pick NOVICE.",
            "novice": "NOVICE flashes with the bar, no hand-made map. Just right to begin with.",
            "practice": "Blue: more power. Red: the part burns. Grey: a miss. Take a practice shot first.",
            "garageDyno": "Let's see on the dyno what the flash gave us.",
            "dynoRun": "Press and hold GAS: the dyno draws the curve.",
            "dynoGain": "RAY: The higher curve is your gain.",
            "garageRematch": "Now the rematch. The track is out on the street.",
            "hubRematch": "Rematch with the Yard King. The gears are yours now.",
            "pause": "Three lights on. Hit UP!",
            "rematchLost": "RAY: Hit UP on the third light: not earlier, not later. Once more!",
        ])
    }
}
