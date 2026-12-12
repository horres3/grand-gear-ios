import XCTest

final class RaceScreenUITests: XCTestCase {
    private static let midRaceS = 8.0
    private static let holdMarginS = 4.0
    private static let minFps = 58.0

    override func setUp() {
        continueAfterFailure = false
    }

    private func goldenSeconds(_ id: String) throws -> Double {
        let url = try XCTUnwrap(Bundle(for: RaceScreenUITests.self).url(forResource: "races", withExtension: "json"))
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let races = try XCTUnwrap(root["races"] as? [[String: Any]])
        let race = try XCTUnwrap(races.first { $0["id"] as? String == id })
        let hex = try XCTUnwrap((race["result"] as? [String: Any])?["timeFinish"] as? String)
        return Double(bitPattern: try XCTUnwrap(UInt64(hex, radix: 16)))
    }

    private func setView(_ app: XCUIApplication, cabin: Bool) {
        let view = app.buttons["view"]
        XCTAssertTrue(view.waitForExistence(timeout: 5))
        if view.isSelected != cabin { view.tap() }
        XCTAssertEqual(view.isSelected, cabin)
    }

    private func drive(language: String, locale: String, timeFormat: String, carSteps: Int, carName: String, mile: Bool, goldenId: String, cabin: Bool = false) throws {
        let shots = cabin ? "\(language)-cockpit" : language
        let golden = try goldenSeconds(goldenId)
        let app = launch(language: language, locale: locale)
        for _ in 0..<carSteps { menu(app).buttons["carNext"].tap() }
        if mile { menu(app).buttons["distanceMile"].tap() }
        XCTAssertEqual(menu(app).staticTexts["carName"].label, carName)
        XCTAssertTrue(app.buttons[mile ? "distanceMile" : "distanceHalf"].isSelected)
        keep(XCUIScreen.main.screenshot(), "\(language)-0-menu")
        menu(app).buttons["start"].tap()

        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["problem"].exists, app.staticTexts["problem"].label)
        setView(app, cabin: cabin)
        keep(XCUIScreen.main.screenshot(), "\(shots)-1-start")

        let midRace = expectation(description: "mid-race screenshot")
        DispatchQueue.global().asyncAfter(deadline: .now() + RaceScreenUITests.midRaceS) {
            let shot = XCUIScreen.main.screenshot()
            DispatchQueue.main.async {
                self.keep(shot, "\(shots)-2-race")
                midRace.fulfill()
            }
        }
        gas.press(forDuration: golden + RaceScreenUITests.holdMarginS)
        wait(for: [midRace], timeout: 5)

        let time = app.staticTexts["resultTime"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        keep(XCUIScreen.main.screenshot(), "\(shots)-3-result")
        let seconds = String(format: "%.2f", locale: Locale(identifier: language), golden)
        XCTAssertEqual(time.label, String(format: timeFormat, seconds))
        XCTAssertFalse(app.staticTexts["knock"].exists)

        let frames = app.staticTexts["frameStats"].label
        let note = XCTAttachment(string: frames)
        note.name = "\(shots)-frames"
        note.lifetime = .keepAlways
        add(note)
        print("FRAME STATS \(shots): \(frames)")
        #if !targetEnvironment(simulator)
        let fps = try XCTUnwrap(Double(frames.dropFirst(4).prefix { $0 != "," }))
        XCTAssertGreaterThanOrEqual(fps, RaceScreenUITests.minFps, frames)
        #endif

        app.buttons["retry"].tap()
        XCTAssertTrue(gas.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["view"].isSelected, cabin)
        setView(app, cabin: false)
        app.buttons["back"].tap()
        XCTAssertTrue(atHub(app, 5))
        XCTAssertEqual(menu(app).staticTexts["carName"].label, carName)
    }

    func testEnglishHalfMileOnKazeShowsTheGoldenTime() throws {
        try drive(language: "en", locale: "en_US", timeFormat: "%@ s", carSteps: 0, carName: "Kaze SX-2", mile: false, goldenId: "kaze_sx2.half.auto_suspension")
    }

    func testRussianMileOnHorizonShowsTheGoldenTime() throws {
        try drive(language: "ru", locale: "ru_RU", timeFormat: "%@ с", carSteps: 3, carName: "Horizon GT-X", mile: true, goldenId: "horizon_gtx.mile.auto_suspension")
    }

    func testRussianHalfMileOnApexInTheCockpitShowsTheGoldenTime() throws {
        try drive(language: "ru", locale: "ru_RU", timeFormat: "%@ с", carSteps: 1, carName: "Apex Ultra", mile: false, goldenId: "apex_ultra.half.auto_suspension", cabin: true)
    }

    func testEveryCarDrivesTheRoadBehindTheWindshieldAndKeepsItAfterTheBackground() throws {
        for step in 0..<5 {
            let app = launch(language: "ru", locale: "ru_RU")
            for _ in 0..<step { menu(app).buttons["carNext"].tap() }
            menu(app).buttons["start"].tap()
            setView(app, cabin: true)
            app.buttons["gas"].press(forDuration: 5)
            keep(XCUIScreen.main.screenshot(), "ru-cockpit-car-\(step)-road")
            if step == 0 {
                XCUIDevice.shared.press(.home)
                app.activate()
                XCTAssertTrue(app.buttons["gas"].waitForExistence(timeout: 5))
                XCTAssertTrue(app.buttons["view"].isSelected)
                keep(XCUIScreen.main.screenshot(), "ru-cockpit-car-0-back-from-home")
            }
            app.buttons["gas"].press(forDuration: 30)
            XCTAssertTrue(app.staticTexts["resultTime"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts["problem"].exists)
            keep(XCUIScreen.main.screenshot(), "ru-cockpit-car-\(step)-result")
            app.terminate()
        }
    }

    func testCockpitViewIsKeptBetweenRacesAndLaunches() throws {
        var app = launch(language: "en", locale: "en_US")
        menu(app).buttons["carPrev"].tap()
        menu(app).buttons["start"].tap()
        setView(app, cabin: true)
        keep(XCUIScreen.main.screenshot(), "en-cockpit-1-start")
        app.buttons["gas"].press(forDuration: 6)
        keep(XCUIScreen.main.screenshot(), "en-cockpit-2-race")
        app.buttons["back"].tap()
        app.buttons["back"].tap()
        XCTAssertTrue(atHub(app, 5))
        menu(app).buttons["start"].tap()
        XCTAssertTrue(app.buttons["view"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["view"].isSelected)
        app.terminate()
        app = launch(language: "en", locale: "en_US")
        menu(app).buttons["start"].tap()
        XCTAssertTrue(app.buttons["view"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["view"].isSelected)
        setView(app, cabin: false)
    }

    func testLeavingARunningRaceAsksOnce() throws {
        let app = launch(language: "en", locale: "en_US")
        menu(app).buttons["carPrev"].tap()
        XCTAssertEqual(menu(app).staticTexts["carName"].label, "Vanguard V8")
        menu(app).buttons["start"].tap()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: 1.5)
        let back = app.buttons["back"]
        back.tap()
        XCTAssertTrue(back.isSelected)
        XCTAssertFalse(app.buttons["start"].exists)
        keep(XCUIScreen.main.screenshot(), "en-4-leave")
        back.tap()
        XCTAssertTrue(atHub(app, 5))
    }
}

extension XCTestCase {
    func keep(_ screenshot: XCUIScreenshot, _ name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func passRay(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["coachNext"].waitForExistence(timeout: 5))
        app.buttons["coachNext"].tap()
        XCTAssertFalse(app.buttons["coachNext"].waitForExistence(timeout: 1))
    }

    func label(_ app: XCUIApplication, _ id: String) -> String {
        let text = app.staticTexts[id]
        XCTAssertTrue(text.waitForExistence(timeout: 5), id)
        return text.label
    }

    func launch(language: String, locale: String, save: String? = "", clockOffsetMs: Int = 0, tuneRuns: Int? = 0, flashHits: String = "", rigSeed: Int64 = 1, gearboxHits: String = "", gearboxSeed: Int64 = 1, balanceHits: String = "", balanceSeed: Int64 = 1, prologue: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale, "-frameStats", "YES", "-clockOffsetMs", String(clockOffsetMs), "-flashHits", flashHits, "-rigSeed", String(rigSeed), "-gearboxHits", gearboxHits, "-gearboxSeed", String(gearboxSeed), "-balanceHits", balanceHits, "-balanceSeed", String(balanceSeed), "-skipPrologue", prologue ? "NO" : "YES"]
        if let tuneRuns { app.launchArguments += ["-tuneRuns", String(tuneRuns)] }
        if let save {
            let escaped = save.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            app.launchArguments += ["-save", "\"\(escaped)\""]
        }
        app.launch()
        XCTAssertTrue(atHub(app, 10))
        XCTAssertFalse(app.staticTexts["failure"].exists)
        return app
    }

    func atHub(_ app: XCUIApplication, _ timeout: TimeInterval) -> Bool {
        app.buttons["garage"].waitForExistence(timeout: timeout)
    }

    func openSpot(_ app: XCUIApplication, _ id: String) {
        let spot = app.buttons[id]
        XCTAssertTrue(spot.waitForExistence(timeout: 10), id)
        let screen = app.windows.firstMatch.frame
        for _ in 0..<10 where id != "settings" && !screen.insetBy(dx: screen.width * 0.15, dy: 0).contains(CGPoint(x: spot.frame.midX, y: screen.midY)) {
            let shift = spot.frame.midX > screen.midX ? -0.3 : 0.3
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + shift, dy: 0.6)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        spot.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func menuText(_ app: XCUIApplication, _ id: String) -> String {
        if app.buttons["start"].exists { return label(app, id) }
        let text = label(menu(app), id)
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["freeRace"].waitForExistence(timeout: 5))
        app.buttons["back"].tap()
        XCTAssertTrue(atHub(app, 5))
        return text
    }

    func turnCar(_ app: XCUIApplication, _ step: Int) {
        openSpot(app, "garage")
        XCTAssertTrue(app.buttons["garageBack"].waitForExistence(timeout: 5))
        if app.buttons["coachNext"].waitForExistence(timeout: 1.5) { app.buttons["coachNext"].tap() }
        for _ in 0..<abs(step) { app.buttons[step > 0 ? "garageNext" : "garagePrev"].tap() }
        app.buttons["garageBack"].tap()
        XCTAssertTrue(atHub(app, 5))
    }

    @discardableResult
    func menu(_ app: XCUIApplication) -> XCUIApplication {
        if app.buttons["start"].exists { return app }
        openSpot(app, "track")
        let free = app.buttons["freeRace"]
        XCTAssertTrue(free.waitForExistence(timeout: 10))
        while app.buttons["coachNext"].waitForExistence(timeout: 3) {
            Thread.sleep(forTimeInterval: 0.4)
            app.buttons["coachNext"].tap()
        }
        free.tap()
        XCTAssertTrue(app.buttons["start"].waitForExistence(timeout: 5))
        return app
    }
}
