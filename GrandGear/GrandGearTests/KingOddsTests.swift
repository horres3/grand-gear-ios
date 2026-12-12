@testable import GrandGear
import GrandGearSim
import XCTest

final class KingOddsTests: XCTestCase {
    private var data: GameData!
    private var kaze: CarConfig!

    override func setUpWithError() throws {
        data = try GameData.load(preferredLanguages: ["en"])
        kaze = data.cars[0].config
    }

    private func race(_ id: String) throws -> Int {
        try XCTUnwrap(data.campaign.races.firstIndex { $0.id == id })
    }

    private func odds(_ id: String, _ car: CarConfig, _ now: Shares, _ next: Shares?) throws -> KingOdds {
        let i = try race(id)
        let book = try KingOddsBook(car, now: now, next: next, tune: data.tune, suspension: data.suspension)
        return try book.odds(distance: data.campaign.races[i].distance.meters, opponentTime: try data.rivals.time(i))
    }

    private func share(_ ecu: Double, _ gearbox: Double, _ suspension: Double) throws -> CarConfig {
        try ShareBuild.car(kaze, ecuShare: ecu, gearboxShare: gearbox, suspensionShare: suspension, tune: data.tune, suspension: data.suspension)
    }

    func testTheYardKingFiguresMatchThePrd() throws {
        let none = Shares(ecu: 0, gearbox: 0, suspension: 0)
        let o = try odds("yard", kaze, none, KingOddsCalc.nextShares(.yard, none, purple: 0.5))
        XCTAssertEqual(o.auto, -4.5, accuracy: 0.5)
        XCTAssertEqual(o.lights, 10.5, accuracy: 1.0)
        XCTAssertEqual(try XCTUnwrap(o.next), 18.0, accuracy: 2.0)
    }

    func testTheDocksKingFiguresMatchTheChapterTable() throws {
        let blue = Shares(ecu: 0.3, gearbox: 0, suspension: 0)
        let o = try odds("docks", try share(0.3, 0, 0), blue, KingOddsCalc.nextShares(.gearbox, blue, purple: 0.5))
        XCTAssertEqual(o.auto, -11.0, accuracy: 1.5)
        XCTAssertEqual(o.lights, 13.0, accuracy: 1.5)
        XCTAssertEqual(try XCTUnwrap(o.next), 19.0, accuracy: 1.5)
    }

    func testARaceTaskOrADoneTuneHasNoNextRow() throws {
        XCTAssertNil(KingOddsCalc.nextShares(.docks, Shares(ecu: 0.3, gearbox: 0.3, suspension: 0), purple: 0.5))
        XCTAssertNil(KingOddsCalc.nextShares(.yard, Shares(ecu: 0.3, gearbox: 0, suspension: 0), purple: 0.5))
        XCTAssertNil(KingOddsCalc.nextShares(nil, Shares(ecu: 0, gearbox: 0, suspension: 0), purple: 0.5))
        XCTAssertEqual(KingOddsCalc.nextShares(.purple, Shares(ecu: 0.5, gearbox: 0.3, suspension: 0.6), purple: 0.5), Shares(ecu: 0.5, gearbox: 0.5, suspension: 0.6))
    }

    func testTheNextTuneOnlyAddsTheMissingPartToTheRealCar() throws {
        let blueEcu = try share(0.3, 0, 0)
        let withGear = try KingOddsCalc.upgrade(
            blueEcu, Shares(ecu: 0.3, gearbox: 0, suspension: 0), Shares(ecu: 0.3, gearbox: 0.3, suspension: 0), tune: data.tune, suspension: data.suspension
        )
        XCTAssertEqual(withGear.ecu, blueEcu.ecu)
        XCTAssertEqual(withGear.suspension, blueEcu.suspension)
        XCTAssertEqual(withGear.transmission, try share(0.3, 0.3, 0).transmission)
        let book = try KingOddsBook(
            blueEcu, now: Shares(ecu: 0.3, gearbox: 0, suspension: 0), next: Shares(ecu: 0.3, gearbox: 0.3, suspension: 0), tune: data.tune, suspension: data.suspension
        )
        let distance = data.campaign.races[try race("docks")].distance.meters
        let first = try book.odds(distance: distance, opponentTime: 34.74)
        XCTAssertEqual(try book.odds(distance: distance, opponentTime: 34.74), first)
    }

    func testEachChapterAsksForItsTuneFirstAndThenForItsKing() {
        let p = 0.5
        XCTAssertEqual(RayTasks.current(wins: 0, ecu: 0, gearbox: 0, suspension: 0, purple: p), .yard)
        XCTAssertEqual(RayTasks.current(wins: 1, ecu: 0.3, gearbox: 0, suspension: 0, purple: p), .gearbox)
        XCTAssertEqual(RayTasks.current(wins: 1, ecu: 0.3, gearbox: 0.3, suspension: 0, purple: p), .docks)
        XCTAssertEqual(RayTasks.current(wins: 2, ecu: 0.3, gearbox: 0.3, suspension: 0, purple: p), .suspension)
        XCTAssertEqual(RayTasks.current(wins: 2, ecu: 0.3, gearbox: 0.3, suspension: 0.3, purple: p), .ring)
        XCTAssertEqual(RayTasks.current(wins: 3, ecu: 0.5, gearbox: 0.5, suspension: 0.3, purple: p), .purple)
        XCTAssertEqual(RayTasks.current(wins: 3, ecu: 0.5, gearbox: 0.5, suspension: 0.5, purple: p), .boss)
        XCTAssertNil(RayTasks.current(wins: 4, ecu: 0.5, gearbox: 0.5, suspension: 0.5, purple: p))
        XCTAssertEqual(RayTasks.state(.yard, now: .suspension), .done)
        XCTAssertEqual(RayTasks.state(.docks, now: .suspension), .done)
        XCTAssertEqual(RayTasks.state(.suspension, now: .suspension), .now)
        XCTAssertEqual(RayTasks.state(.boss, now: .suspension), .later)
        for task in RayTask.allCases { XCTAssertEqual(RayTasks.state(task, now: nil), .done) }
        XCTAssertTrue(RayTasks.shown(nil))
        XCTAssertTrue(RayTasks.shown(Onboarding(step: .done)))
        XCTAssertFalse(RayTasks.shown(Onboarding.start))
        XCTAssertFalse(RayTasks.shown(Onboarding(step: .rematch)))
        XCTAssertEqual(RayTask.allCases.filter(\.inGarage), [.gearbox, .suspension, .purple])
        let chapters = RayTask.allCases.map(\.chapter)
        XCTAssertEqual(chapters, chapters.sorted())
        for task in RayTask.allCases { XCTAssertNotEqual(data.texts.get(task.titleKey), task.titleKey) }
    }

    func testTheStripOfANewGameAsksForTheFlashAndCountsTheMetres() throws {
        let wallet = TestWorld().wallet(data)
        let game = try CampaignGame(data: data, wallet: wallet, carIndex: 0)
        let strip = game.sheet.strip
        let texts = data.texts
        XCTAssertTrue(strip.task)
        XCTAssertEqual(strip.head, texts.get("grand_gear_task_yard"))
        XCTAssertEqual(strip.labels, [texts.get("grand_gear_strip_auto"), texts.get("grand_gear_strip_lights"), texts.format("grand_gear_strip_next_ecu", "30")])
        let none = Shares(ecu: 0, gearbox: 0, suspension: 0)
        let o = try odds("yard", data.built(0), none, KingOddsCalc.nextShares(.yard, none, purple: 0.5))
        XCTAssertEqual(strip.gaps, [o.auto, o.lights, try XCTUnwrap(o.next)])
        XCTAssertEqual(strip.values[0], texts.format("grand_gear_strip_behind", texts.number(-o.auto, digits: 0)))
        XCTAssertEqual(strip.values[1], texts.format("grand_gear_strip_ahead", texts.number(o.lights, digits: 0)))
        XCTAssertEqual(KingStrip.words(texts, 0.49), texts.get("grand_gear_strip_level"))
        XCTAssertEqual(KingStrip.words(texts, -0.49), texts.get("grand_gear_strip_level"))
        try game.select(3)
        XCTAssertTrue(game.sheet.strip.noAuto)
        XCTAssertEqual(game.sheet.strip.values[0], "")
        XCTAssertEqual(game.sheet.strip.labels[0], texts.get("grand_gear_strip_manual_only"))
    }

    func testAfterTheCityTheStripNamesTheCarAndHasTwoRows() throws {
        let wallet = TestWorld().wallet(data)
        for i in 0..<4 {
            let time = try data.rivals.time(i)
            _ = try wallet.finishDuel(i, playerTime: time - 0.1, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        }
        let game = try CampaignGame(data: data, wallet: wallet, carIndex: 0)
        try game.arrive()
        let strip = game.sheet.strip
        XCTAssertFalse(strip.task)
        XCTAssertEqual(strip.head, data.texts.format("grand_gear_strip_car", "KAZE SX-2"))
        XCTAssertEqual(strip.gaps.count, 2)
        XCTAssertFalse(strip.noAuto)
    }
}
