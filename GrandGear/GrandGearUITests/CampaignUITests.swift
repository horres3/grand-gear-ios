import XCTest

final class CampaignUITests: XCTestCase {
    private static let yardHoldS = 22.33 + 4
    private static let docksHoldS = 33.52 + 4
    private static let clubHoldS = 35.15 + 4

    override func setUp() {
        continueAfterFailure = false
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func shot(_ name: String, after seconds: Double) {
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
            let image = XCUIScreen.main.screenshot()
            DispatchQueue.main.async {
                let attachment = XCTAttachment(screenshot: image)
                attachment.name = name
                attachment.lifetime = .keepAlways
                self.add(attachment)
            }
        }
    }

    @discardableResult
    private func passCoach(_ app: XCUIApplication) -> [String] {
        var names: [String] = []
        while names.count < 6, app.buttons["coachNext"].waitForExistence(timeout: 1.5) {
            names.append(any(app, "coachName").label)
            Thread.sleep(forTimeInterval: 0.4)
            app.buttons["coachNext"].tap()
        }
        return names
    }

    func testRussianRaysTaskBoardOpensClosesAndShowsTheGarageOrTheMap() {
        var app = launch(language: "ru", locale: "ru_RU")
        XCTAssertEqual(label(app, "taskTitle"), "Обгони Короля двора")
        app.buttons["taskPlaque"].tap()
        XCTAssertTrue(app.buttons["taskShow"].waitForExistence(timeout: 5))
        XCTAssertEqual(label(app, "taskHead"), "Задания Рэя")
        shot("ru-tasks-0-open")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.6)).tap()
        XCTAssertFalse(app.buttons["taskShow"].waitForExistence(timeout: 1.5))
        app.buttons["taskPlaque"].tap()
        XCTAssertTrue(app.buttons["taskShow"].waitForExistence(timeout: 5))
        app.buttons["taskShow"].tap()
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 10))
        app.terminate()

        app = launch(language: "ru", locale: "ru_RU", save: apexSave(won: ["yard"], carStop: 1, onboarding: ",\"onboarding\":{\"step\":\"done\",\"marks\":[\"docks_scene\",\"gear_gift\"]}"))
        XCTAssertEqual(label(app, "taskTitle"), "Обкатай коробку")
        app.buttons["taskPlaque"].tap()
        XCTAssertTrue(app.buttons["taskShow"].waitForExistence(timeout: 5))
        shot("ru-tasks-1-gearbox")
        app.buttons["taskShow"].tap()
        XCTAssertTrue(app.buttons["garageBack"].waitForExistence(timeout: 10))
        if app.buttons["coachNext"].waitForExistence(timeout: 1.5) { app.buttons["coachNext"].tap() }
        app.buttons["garageBack"].tap()
        XCTAssertTrue(atHub(app, 5))
        XCTAssertFalse(app.buttons["taskShow"].exists)
    }

    private func apexSave(won: [String], carStop: Int, onboarding: String = "") -> String {
        let races = won.map { "\"\($0)\"" }.joined(separator: ",")
        return "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{},"
            + "\"shards\":{},\"consumables\":{},\"owned\":[\"kaze_sx2\",\"apex_ultra\"],\"seed\":\"7\",\"dailyClaims\":5,"
            + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
            + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{},"
            + "\"campaign\":{\"won\":[\(races)],\"best\":{},\"carStop\":\(carStop),\"heat\":{}}\(onboarding)}"
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    private func openMap(_ app: XCUIApplication) {
        openSpot(app, "track")
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 10) || app.staticTexts["lockedText"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists)
    }

    private func race(_ app: XCUIApplication, holdS: Double) {
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["problem"].exists)
        gas.press(forDuration: holdS)
        XCTAssertTrue(app.staticTexts["resultTime"].waitForExistence(timeout: 5))
    }

    func testRussianANewGameLosesTheYardByEightHundredthsAndComesBackToTheMap() {
        let app = launch(language: "ru", locale: "ru_RU")
        openMap(app)
        XCTAssertEqual(app.staticTexts["mapName"].label, "ГОРОД")
        XCTAssertEqual(app.staticTexts["cardKing"].label, "Король двора")
        XCTAssertTrue(app.buttons["stop0"].isSelected)
        XCTAssertEqual(app.staticTexts["yourCar"].label, "ВАША KAZE SX-2")
        XCTAssertFalse(app.staticTexts["swapHint"].exists)
        XCTAssertEqual(any(app, "stripChip").label, "ЗАДАНИЕ")
        XCTAssertEqual(any(app, "stripHead").label, "Обгони Короля двора")
        XCTAssertEqual(any(app, "stripLabel1").label, "Сейчас, по лампам")
        XCTAssertEqual(any(app, "stripLabel2").label, "ЭБУ 30 %, по лампам")
        XCTAssertTrue(any(app, "stripValue1").label.hasPrefix("впереди"), any(app, "stripValue1").label)
        XCTAssertTrue(any(app, "stripValue0").label.hasPrefix("позади"), any(app, "stripValue0").label)
        shot("ru-1-map")
        app.buttons["stop2"].tap()
        XCTAssertTrue(app.staticTexts["lockedText"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["campaignStart"].exists)
        shot("ru-2-locked")
        app.buttons["mapNext"].tap()
        XCTAssertEqual(app.staticTexts["mapName"].label, "КЛУБ KAZE")
        XCTAssertEqual(any(app, "prizeTitle").label, "МОНОГОНКА")
        XCTAssertEqual(any(app, "prizeName").label, "только Kaze SX-2")
        XCTAssertEqual(any(app, "cardEngine").label, "Мотор с работами: маховик, поршни, вал")
        XCTAssertTrue(app.staticTexts["lockedText"].exists)
        XCTAssertFalse(app.buttons["campaignStart"].exists)
        shot("ru-3-club-locked")
        app.buttons["mapNext"].tap()
        XCTAssertEqual(app.staticTexts["mapName"].label, "ПОРТ")
        app.buttons["mapPrev"].tap()
        app.buttons["mapPrev"].tap()
        app.buttons["stop0"].tap()
        app.buttons["campaignStart"].tap()
        XCTAssertTrue(app.buttons["gas"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["auto"].exists)
        shot("ru-4-duel", after: 9)
        race(app, holdS: CampaignUITests.yardHoldS)
        XCTAssertTrue(any(app, "resultTitle").label.contains("ПОРАЖЕНИЕ"), any(app, "resultTitle").label)
        XCTAssertEqual(app.staticTexts["resultGap"].label, "медленнее на 0,08 с")
        XCTAssertTrue(app.staticTexts["resultOpponent"].label.contains("22,24"), app.staticTexts["resultOpponent"].label)
        XCTAssertEqual(app.staticTexts["resultReward"].label, "За поражение награды нет")
        shot("ru-5-lost")
        app.buttons["retry"].tap()
        XCTAssertTrue(app.buttons["view"].waitForExistence(timeout: 10))
        app.buttons["view"].tap()
        app.buttons["gas"].press(forDuration: 4)
        shot("ru-5a-duel-cabin")
        app.buttons["view"].tap()
        XCTAssertFalse(app.buttons["view"].isSelected)
        app.buttons["back"].tap()
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["stop0"].isSelected)
        XCTAssertEqual(app.staticTexts["cardRow1"].label, "-")
        XCTAssertEqual(any(app, "freeRace").label, "СВОБОДНЫЙ ЗАЕЗД")
        any(app, "freeRace").tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 5))
    }

    func testEnglishApexWinsTheDocksHeatsTheEngineAndTheMapDrivesOn() {
        let app = launch(language: "en", locale: "en_US", save: apexSave(won: ["yard"], carStop: 1))
        turnCar(app, 1)
        openMap(app)
        XCTAssertTrue(app.buttons["stop1"].isSelected)
        XCTAssertEqual(app.staticTexts["cardKing"].label, "Docks King")
        XCTAssertEqual(app.staticTexts["yourCar"].label, "YOUR APEX ULTRA")
        XCTAssertTrue(app.staticTexts["swapHint"].exists)
        shot("en-1-map")
        app.buttons["campaignStart"].tap()
        XCTAssertTrue(app.buttons["view"].waitForExistence(timeout: 10))
        app.buttons["view"].tap()
        XCTAssertTrue(app.buttons["view"].isSelected)
        shot("en-2a-docks-cabin", after: 14)
        race(app, holdS: CampaignUITests.docksHoldS)
        XCTAssertTrue(any(app, "resultTitle").label.contains("VICTORY"), any(app, "resultTitle").label)
        XCTAssertEqual(app.staticTexts["resultGap"].label, "faster by 1.23 s")
        XCTAssertTrue(app.staticTexts["resultBonus"].exists)
        shot("en-2-won")
        app.buttons["retry"].tap()
        XCTAssertTrue(app.buttons["view"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["view"].isSelected)
        shot("en-2b-retry-cabin")
        app.buttons["view"].tap()
        XCTAssertFalse(app.buttons["view"].isSelected)
        race(app, holdS: CampaignUITests.docksHoldS)
        XCTAssertTrue(any(app, "resultTitle").label.contains("VICTORY"))
        XCTAssertFalse(app.staticTexts["resultBonus"].exists)
        app.buttons["retry"].tap()
        XCTAssertTrue(app.staticTexts["heatTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["heatTitle"].label, "Engine is hot")
        shot("en-3-hot")
        app.buttons["heatRace"].tap()
        race(app, holdS: CampaignUITests.docksHoldS)
        XCTAssertTrue(app.staticTexts["coolingClock"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["coolingCaption"].exists)
        shot("en-4-cooling")
        app.buttons["toMenu"].tap()
        XCTAssertTrue(app.buttons["skipDrive"].waitForExistence(timeout: 5))
        shot("en-5-drive")
        app.buttons["skipDrive"].tap()
        XCTAssertTrue(app.buttons["stop2"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["stop2"].isSelected)
        app.buttons["stop1"].tap()
        XCTAssertTrue(app.staticTexts["coolingCaption"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["cardLabel2"].label.hasPrefix("Repeat"), app.staticTexts["cardLabel2"].label)
        shot("en-6-map-cooling")
        app.terminate()
        app.launchArguments = app.launchArguments.filter { !$0.hasPrefix("-save") && !$0.hasPrefix("\"{") }
        app.launch()
        XCTAssertTrue(atHub(app, 10))
        turnCar(app, 1)
        openMap(app)
        XCTAssertTrue(app.buttons["stop2"].isSelected)
        XCTAssertEqual(app.staticTexts["cardKing"].label, "Ring Road King")
    }

    func testRussianRayGivesTheGearboxWithTheDocksSceneOnce() {
        let save = apexSave(won: ["yard"], carStop: 1, onboarding: ",\"onboarding\":{\"step\":\"done\",\"marks\":[]}")
        let app = launch(language: "ru", locale: "ru_RU", save: save)
        openSpot(app, "track")
        XCTAssertTrue(app.buttons["coachNext"].waitForExistence(timeout: 10))
        XCTAssertEqual(any(app, "coachName").label, "Король промзоны")
        XCTAssertEqual(any(app, "coachPart").label, "ГЛАВА 1 ИЗ 3")
        XCTAssertFalse(any(app, "coachGiftNote").exists)
        shot("ru-6-docks-scene")
        Thread.sleep(forTimeInterval: 0.4)
        app.buttons["coachNext"].tap()
        XCTAssertEqual(any(app, "coachName").label, "РЭЙ")
        XCTAssertEqual(any(app, "coachGiftTitle").label, "Шестерня главной пары: +1 от Рэя")
        XCTAssertEqual(any(app, "coachGiftNote").label, "Лежит на складе")
        shot("ru-7-ray-gift")
        Thread.sleep(forTimeInterval: 0.4)
        app.buttons["coachNext"].tap()
        XCTAssertFalse(app.buttons["coachNext"].waitForExistence(timeout: 1))
        XCTAssertTrue(app.buttons["campaignStart"].exists)
        app.buttons["back"].tap()
        XCTAssertTrue(atHub(app, 5))
        openSpot(app, "track")
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["coachNext"].waitForExistence(timeout: 1.5))
    }

    func testEnglishRayTalksOverTheDocksWinAndTheFirstHeatOnceAndTheRelaunchOpensChapterTwo() {
        let save = apexSave(won: ["yard"], carStop: 1, onboarding: ",\"onboarding\":{\"step\":\"done\",\"marks\":[\"docks_scene\",\"gear_gift\"]}")
        let app = launch(language: "en", locale: "en_US", save: save)
        turnCar(app, 1)
        openMap(app)
        XCTAssertFalse(app.buttons["coachNext"].waitForExistence(timeout: 1.5))
        app.buttons["campaignStart"].tap()
        race(app, holdS: CampaignUITests.docksHoldS)
        XCTAssertTrue(app.buttons["coachNext"].waitForExistence(timeout: 3))
        XCTAssertEqual(any(app, "coachName").label, "RAY")
        XCTAssertTrue(any(app, "resultTitle").label.contains("VICTORY"))
        XCTAssertTrue(app.staticTexts["resultBonus"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists)
        shot("en-12-docks-won-ray")
        XCTAssertEqual(passCoach(app), ["RAY"])
        app.buttons["retry"].tap()
        race(app, holdS: CampaignUITests.docksHoldS)
        XCTAssertFalse(app.buttons["coachNext"].waitForExistence(timeout: 1.5))
        app.buttons["retry"].tap()
        XCTAssertTrue(app.buttons["coachNext"].waitForExistence(timeout: 5))
        XCTAssertEqual(any(app, "coachName").label, "RAY")
        XCTAssertTrue(app.staticTexts["heatTitle"].exists)
        shot("en-13-first-heat-ray")
        XCTAssertEqual(passCoach(app), ["RAY"])
        XCTAssertTrue(app.staticTexts["heatTitle"].exists)
        app.buttons["heatWaitButton"].tap()
        XCTAssertFalse(app.buttons["coachNext"].waitForExistence(timeout: 1.5))
        app.terminate()
        app.launchArguments = app.launchArguments.filter { !$0.hasPrefix("-save") && !$0.hasPrefix("\"{") }
        app.launch()
        XCTAssertTrue(atHub(app, 10))
        turnCar(app, 1)
        openMap(app)
        XCTAssertTrue(app.buttons["coachNext"].waitForExistence(timeout: 3))
        XCTAssertEqual(any(app, "coachPart").label, "CHAPTER 2 OF 3")
        shot("en-14-chapter2")
        XCTAssertEqual(passCoach(app), ["Ring Road King", "RAY"])
        app.buttons["stop1"].tap()
        app.buttons["campaignStart"].tap()
        XCTAssertTrue(app.staticTexts["heatTitle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["coachNext"].waitForExistence(timeout: 1.5))
    }

    func testEnglishTheBossIsManualOnlyAndLeavingMidRaceReturnsToTheSameStopUnpaid() {
        let app = launch(language: "en", locale: "en_US", save: apexSave(won: ["yard", "docks", "ring"], carStop: 3))
        openMap(app)
        XCTAssertTrue(app.buttons["stop3"].isSelected)
        XCTAssertEqual(app.staticTexts["cardKing"].label, "City Boss")
        XCTAssertEqual(app.staticTexts["balance"].label, "500")
        XCTAssertEqual(any(app, "stripLabel0").label, "Automatic: not allowed, manual only")
        app.buttons["campaignStart"].tap()
        XCTAssertTrue(app.buttons["gas"].waitForExistence(timeout: 10))
        XCTAssertTrue(any(app, "manual").exists)
        XCTAssertEqual(any(app, "manual").label, "MANUAL")
        XCTAssertFalse(app.buttons["auto"].exists)
        app.buttons["view"].tap()
        XCTAssertTrue(app.buttons["view"].isSelected)
        XCTAssertTrue(any(app, "manual").exists)
        shot("en-7-boss-cockpit")
        app.buttons["gas"].press(forDuration: 3)
        shot("en-7-boss-cockpit-gap")
        app.buttons["view"].tap()
        shot("en-7a-boss-side-gap")
        Thread.sleep(forTimeInterval: 5)
        shot("en-7b-boss-side-far")
        app.buttons["back"].tap()
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["stop3"].isSelected)
        XCTAssertEqual(app.staticTexts["balance"].label, "500")
        XCTAssertEqual(app.staticTexts["cardRow1"].label, "-")
        shot("en-8-boss-left")
    }

    func testEnglishTheKazeClubSeatsTheKazeAgainstABuiltEngineAndALossStaysOnTheClub() {
        let app = launch(language: "en", locale: "en_US", save: apexSave(won: ["yard", "docks", "ring", "boss"], carStop: 4))
        turnCar(app, 1)
        openSpot(app, "track")
        XCTAssertTrue(app.buttons["coachNext"].waitForExistence(timeout: 10))
        XCTAssertEqual(any(app, "coachName").label, "Port Boss")
        XCTAssertFalse(any(app, "coachAbout").exists)
        shot("en-9a-port-story")
        XCTAssertEqual(passCoach(app), ["Port Boss", "RAY", "RAY"])
        XCTAssertFalse(app.buttons["coachNext"].exists)
        XCTAssertEqual(app.staticTexts["mapName"].label, "PORT")
        XCTAssertFalse(any(app, "garageNote").exists)
        app.buttons["mapPrev"].tap()
        XCTAssertEqual(app.staticTexts["mapName"].label, "KAZE CLUB")
        XCTAssertTrue(app.buttons["stop0"].isSelected)
        XCTAssertEqual(app.staticTexts["cardKing"].label, "King of the Dyno")
        XCTAssertEqual(any(app, "prizeTitle").label, "ONE-MAKE")
        XCTAssertEqual(any(app, "prizeName").label, "Kaze SX-2 only")
        XCTAssertEqual(any(app, "cardEngine").label, "Built engine: flywheel, pistons, crank")
        XCTAssertEqual(any(app, "garageNote").label, "Apex Ultra is picked in the garage. The Kaze SX-2 runs here.")
        XCTAssertEqual(app.staticTexts["yourCar"].label, "YOUR KAZE SX-2")
        XCTAssertEqual(app.staticTexts["swapHint"].label, "ONE-MAKE")
        XCTAssertTrue(app.staticTexts["cardRow0"].label.contains("33.83"), app.staticTexts["cardRow0"].label)
        shot("en-9-club")
        app.buttons["stop1"].tap()
        XCTAssertTrue(app.staticTexts["lockedText"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["cardRow0"].label.contains("33.68"), app.staticTexts["cardRow0"].label)
        app.buttons["stop0"].tap()
        app.buttons["campaignStart"].tap()
        XCTAssertTrue(app.buttons["auto"].waitForExistence(timeout: 10))
        race(app, holdS: CampaignUITests.clubHoldS)
        XCTAssertTrue(any(app, "resultTitle").label.contains("DEFEAT"), any(app, "resultTitle").label)
        XCTAssertEqual(app.staticTexts["resultGap"].label, "slower by 1.33 s")
        XCTAssertTrue(app.staticTexts["resultOpponent"].label.contains("33.83"), app.staticTexts["resultOpponent"].label)
        XCTAssertTrue(app.buttons["coachNext"].waitForExistence(timeout: 3))
        shot("en-10a-club-lost-ray")
        XCTAssertEqual(passCoach(app), ["RAY"])
        shot("en-10-club-lost")
        app.buttons["toMenu"].tap()
        XCTAssertTrue(app.buttons["campaignStart"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["mapName"].label, "KAZE CLUB")
        XCTAssertTrue(app.buttons["stop0"].isSelected)
        XCTAssertEqual(app.staticTexts["balance"].label, "500")
        shot("en-11-club-again")
    }
}
