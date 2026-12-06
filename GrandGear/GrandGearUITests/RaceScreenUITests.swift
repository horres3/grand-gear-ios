import XCTest

final class RaceScreenUITests: XCTestCase {
    private static let goldenId = "kaze_sx2.half.auto_suspension"
    private static let midRaceS = 8.0
    private static let holdS = 30.0
    private static let minFps = 58.0

    override func setUp() {
        continueAfterFailure = false
    }

    private func goldenSeconds() throws -> Double {
        let url = try XCTUnwrap(Bundle(for: RaceScreenUITests.self).url(forResource: "races", withExtension: "json"))
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let races = try XCTUnwrap(root["races"] as? [[String: Any]])
        let race = try XCTUnwrap(races.first { $0["id"] as? String == RaceScreenUITests.goldenId })
        let hex = try XCTUnwrap((race["result"] as? [String: Any])?["timeFinish"] as? String)
        return Double(bitPattern: try XCTUnwrap(UInt64(hex, radix: 16)))
    }

    private func keep(_ screenshot: XCUIScreenshot, _ name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func drive(language: String, locale: String, timeFormat: String) throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale, "-frameStats", "YES"]
        app.launch()
        let gas = app.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["failure"].exists)
        XCTAssertFalse(app.staticTexts["problem"].exists, app.staticTexts["problem"].label)
        keep(XCUIScreen.main.screenshot(), "\(language)-1-start")

        let midRace = expectation(description: "mid-race screenshot")
        DispatchQueue.global().asyncAfter(deadline: .now() + RaceScreenUITests.midRaceS) {
            let shot = XCUIScreen.main.screenshot()
            DispatchQueue.main.async {
                self.keep(shot, "\(language)-2-race")
                midRace.fulfill()
            }
        }
        gas.press(forDuration: RaceScreenUITests.holdS)
        wait(for: [midRace], timeout: 5)

        let time = app.staticTexts["resultTime"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        keep(XCUIScreen.main.screenshot(), "\(language)-3-result")
        let seconds = String(format: "%.2f", locale: Locale(identifier: language), try goldenSeconds())
        XCTAssertEqual(time.label, String(format: timeFormat, seconds))
        XCTAssertFalse(app.staticTexts["knock"].exists)

        let frames = app.staticTexts["frameStats"].label
        let note = XCTAttachment(string: frames)
        note.name = "\(language)-frames"
        note.lifetime = .keepAlways
        add(note)
        print("FRAME STATS \(language): \(frames)")
        #if !targetEnvironment(simulator)
        let fps = try XCTUnwrap(Double(frames.dropFirst(4).prefix { $0 != "," }))
        XCTAssertGreaterThanOrEqual(fps, RaceScreenUITests.minFps, frames)
        #endif

        app.buttons["retry"].tap()
        XCTAssertTrue(gas.waitForExistence(timeout: 5))
    }

    func testEnglishRunShowsTheGoldenTime() throws {
        try drive(language: "en", locale: "en_US", timeFormat: "%@ s")
    }

    func testRussianRunShowsTheGoldenTime() throws {
        try drive(language: "ru", locale: "ru_RU", timeFormat: "%@ с")
    }
}
