import XCTest

final class GarageEntryUITests: XCTestCase {
    private static let soonGoneS = 1.5
    private static let stocked = "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{\"ecu_connector\":[12,0,0],\"suspension_spring\":[999,0,0]},"
        + "\"shards\":{},\"consumables\":{},\"owned\":[\"kaze_sx2\"],\"seed\":\"7\",\"dailyClaims\":0,\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,"
        + "\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{}}"
    private static let specs: [(car: String, values: [String])] = [
        ("Kaze SX-2", ["1240", "RWD", "5", "7200", "352"]),
        ("Apex Ultra", ["1500", "RWD", "6", "6800", "441"]),
        ("Zephyr 3.7", ["1520", "RWD", "6", "7500", "363"]),
        ("Horizon GT-X", ["1540", "AWD", "6", "8000", "353"]),
        ("Vanguard V8", ["1795", "RWD", "6", "7000", "500"]),
    ]

    override func setUp() {
        continueAfterFailure = false
    }

    private func everyCarShowsItsSpecs(_ app: XCUIApplication, _ language: String, units: [String]) {
        for (index, car) in GarageEntryUITests.specs.enumerated() {
            XCTAssertEqual(label(app, "garageCar"), car.car)
            let expected = zip(car.values, units).map { $0.1.isEmpty ? $0.0 : "\($0.0) \($0.1)" }
            XCTAssertEqual((0..<5).map { label(app, "spec\($0)") }, expected, car.car)
            keep(XCUIScreen.main.screenshot(), "\(language)-entry-specs-\(index)")
            app.buttons["garageNext"].tap()
        }
        XCTAssertEqual(label(app, "garageCar"), GarageEntryUITests.specs[0].car)
    }

    func testRussianEnterCountsDownHoldsTheArrowsAndTheSoonNoteGoes() {
        let app = launch(language: "ru", locale: "ru_RU", save: GarageEntryUITests.stocked)
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock0"), "В наличии: 12")
        app.buttons["part0"].tap()
        XCTAssertEqual(label(app, "enterStock"), "12 > 11")
        app.buttons["garagePrev"].tap()
        XCTAssertEqual(label(app, "garageCar"), "Kaze SX-2")
        XCTAssertTrue(app.staticTexts["enterText"].exists)
        keep(XCUIScreen.main.screenshot(), "ru-entry-0-twelve")

        let soon = app.staticTexts["СКОРО"]
        app.buttons["enterConfirm"].tap()
        XCTAssertTrue(soon.exists)
        app.buttons["part0"].tap()
        app.buttons["enterConfirm"].tap()
        app.buttons["dyno"].tap()
        XCTAssertTrue(soon.exists)
        keep(XCUIScreen.main.screenshot(), "ru-entry-1-soon")
        Thread.sleep(forTimeInterval: GarageEntryUITests.soonGoneS)
        XCTAssertFalse(soon.exists)
        XCTAssertEqual(label(app, "stock0"), "В наличии: 12")
        XCTAssertEqual(label(app, "balance"), "500")

        XCTAssertTrue(app.staticTexts["ПОЛОН"].exists)
        app.buttons["buy2"].tap()
        XCTAssertFalse(app.staticTexts["offerName"].exists)
        app.buttons["part2"].tap()
        XCTAssertEqual(label(app, "enterStock"), "999 > 998")
        keep(XCUIScreen.main.screenshot(), "ru-entry-2-full")
        app.buttons["buyCancel"].tap()
        XCTAssertFalse(app.staticTexts["enterText"].exists)

        app.buttons["stock"].tap()
        XCTAssertEqual(label(app, "count00"), "x12")
        XCTAssertEqual(label(app, "count20"), "x999")
        app.buttons["stockBack"].tap()
        everyCarShowsItsSpecs(app, "ru", units: ["кг", "", "", "об/мин", "Нм"])
    }

    func testEnglishEveryCarShowsItsSpecs() {
        let app = launch(language: "en", locale: "en_US", save: GarageEntryUITests.stocked)
        app.buttons["garage"].tap()
        everyCarShowsItsSpecs(app, "en", units: ["kg", "", "", "rpm", "Nm"])
    }
}
