@testable import GrandGear
import GrandGearSim
import XCTest

final class GearboxRunScreenTests: XCTestCase {
    private func game(_ language: String, car id: String = "kaze_sx2", current: Double = 0, hits: String = "") throws -> (GearboxRunGame, GameData) {
        let data = try GameData.load(preferredLanguages: [language])
        let car = try XCTUnwrap(data.cars.first { $0.config.id == id }).config
        let game = try GearboxRunGame(
            car: car, cfg: data.gearbox, suspension: data.suspension, texts: data.texts, tier: .common, current: current, seed: 3,
            hits: hits.compactMap { FlashBarGame.letters[$0] }
        )
        return (game, data)
    }

    private func drive(_ game: GearboxRunGame) {
        if !game.started { game.press() }
        var left = 100_000
        while !game.run.finished && left > 0 {
            game.press()
            game.advance(Sim.dt)
            left -= 1
        }
    }

    private func time(_ car: CarConfig, _ data: GameData, _ distance: Double) throws -> Double {
        try XCTUnwrap(try simulate(car, RaceInput(), distanceM: distance, suspension: data.suspension).timeFinish)
    }

    func testRussianPurpleRunShowsTheGainAndInstallsHalfTheWayToTheBestGears() throws {
        let probe = try game("ru").0
        let (game, data) = try game("ru", hits: String(repeating: "P", count: probe.shifts - 1) + "B")
        XCTAssertEqual(game.texts.get("grand_gear_gearbox_button_start"), "СТАРТ")
        XCTAssertEqual(game.attemptsText, data.texts.format("grand_gear_flash_attempts", "2"))
        XCTAssertEqual(game.gearText, "ПЕРЕДАЧА 1 > 2")
        XCTAssertEqual(game.ruleText, "Все переключения в зоне: 30 %. Точные все, кроме 1: 50 %.")
        game.advance(1)
        XCTAssertEqual(game.run.totalSteps, 0)
        XCTAssertEqual(game.needle, 0)
        drive(game)
        XCTAssertEqual(game.run.outcome, .purple)
        XCTAssertEqual(game.outcomeText, "Точная обкатка: коробка на 50 % потенциала.")
        XCTAssertEqual(game.gain, 0.5)
        XCTAssertFalse(game.kept)
        XCTAssertNil(game.problem)
        let car = game.car
        let tuned = try GearboxCheck.withShare(car, share: 0.5)
        XCTAssertEqual(game.gears, tuned.transmission)
        let rows = try XCTUnwrap(game.rows)
        let half = (try time(car, data, Sim.halfMileM), try time(tuned, data, Sim.halfMileM))
        let mile = (try time(car, data, Sim.mileM), try time(tuned, data, Sim.mileM))
        XCTAssertLessThan(half.1, half.0)
        XCTAssertLessThan(mile.1, mile.0)
        XCTAssertEqual(rows.half, "\(data.texts.number(half.0)) > \(data.texts.number(half.1)) с")
        XCTAssertEqual(rows.mile, "\(data.texts.number(mile.0)) > \(data.texts.number(mile.1)) с")
        XCTAssertTrue(rows.half.contains(","))
    }

    func testABlueRunBelowTheInstalledShareKeepsTheGears() throws {
        let probe = try game("en").0
        let (game, _) = try game("en", current: 0.5, hits: String(repeating: "B", count: probe.shifts))
        drive(game)
        XCTAssertEqual(game.run.outcome, .blue)
        XCTAssertEqual(game.outcomeText, "A good run-in: the gearbox at 30 % of its potential.")
        XCTAssertTrue(game.kept)
        XCTAssertNil(game.gain)
        XCTAssertNil(game.gears)
        XCTAssertNil(game.rows)
    }

    func testTwoEarlyShiftsSpendTheAttemptsAndALateOneBurnsThePart() throws {
        let (early, _) = try game("en", hits: "G")
        early.press()
        early.press()
        early.advance(Sim.dt)
        XCTAssertEqual(early.run.attemptsLeft, 1)
        XCTAssertTrue(early.greyNote)
        XCTAssertEqual(early.needleZone, .grey)
        XCTAssertEqual(early.run.shift, 0)
        let (nothing, _) = try game("en", hits: "GG")
        drive(nothing)
        XCTAssertEqual(nothing.run.outcome, .nothing)
        XCTAssertNil(nothing.gain)
        XCTAssertFalse(nothing.kept)

        let (late, _) = try game("en", hits: "R")
        drive(late)
        XCTAssertEqual(late.run.outcome, .burned)
        XCTAssertEqual(late.outcomeText, late.texts.get("grand_gear_gearbox_result_burned"))
        XCTAssertNil(late.rows)
    }

    func testPauseFreezesOnlyAStartedRunAndTheTicksSpanIdleToRedline() throws {
        let (game, data) = try game("en")
        game.setActive(false)
        game.setActive(true)
        XCTAssertFalse(game.frozen)
        game.press()
        game.advance(0.05)
        let steps = game.run.totalSteps
        XCTAssertGreaterThan(steps, 0)
        XCTAssertGreaterThan(game.needle, 0)
        game.setActive(false)
        game.setActive(true)
        XCTAssertTrue(game.frozen)
        game.press()
        game.advance(0.05)
        XCTAssertEqual(game.run.totalSteps, steps)
        game.touch()
        game.advance(0.05)
        XCTAssertGreaterThan(game.run.totalSteps, steps)
        game.back()
        XCTAssertTrue(game.leaving)
        game.stay()
        XCTAssertFalse(game.covered)
        let engine = game.car.engine
        XCTAssertEqual(game.tickTexts.first, data.texts.integer(Int(engine.idleRpm.rounded())))
        XCTAssertEqual(game.tickTexts.last, data.texts.integer(Int(engine.redlineRpm.rounded())))
        XCTAssertEqual(game.tickTexts.count, 5)
    }

    func testAllWheelDriveShowsTheNoteAndDataCarTakesTheInstalledGears() throws {
        var (game, data) = try game("en", car: "horizon_gtx")
        XCTAssertTrue(game.awd)
        let index = try XCTUnwrap(data.cars.firstIndex { $0.config.id == "horizon_gtx" })
        data.carIndex = index
        let gears = try GearboxCheck.shareGears(data.car, share: 0.3)
        try data.setGears("horizon_gtx", gears)
        XCTAssertEqual(data.car.transmission, gears)
        XCTAssertEqual(data.car.factoryTransmission, data.factoryCar.transmission)
        game = try GearboxRunGame(car: data.car, cfg: data.gearbox, suspension: data.suspension, texts: data.texts, tier: .rare, current: 0.3, seed: 1)
        XCTAssertEqual(game.run.blueStart, data.gearbox.blueStartFor(.rare))
    }

    func testTheGearsJoinTheFlashAndTheSuspensionAndTheDynoTakesThemAll() throws {
        var data = try GameData.load(preferredLanguages: ["en"])
        let factory = data.car
        let maps = EcuMaps(fuel: try EcuMap(cells: factory.ecu.fuel.cells.map { $0 + 0.01 }), ignition: factory.ecu.ignition)
        let suspension = try Suspension(
            stiffnessNPerM: factory.suspension.stiffnessNPerM, dampingNsPerM: factory.suspension.dampingNsPerM, clearanceM: factory.suspension.clearanceM - 0.01
        )
        let gears = try GearboxCheck.shareGears(factory, share: 0.5)
        try data.flashMaps(factory.id, maps)
        try data.setSuspension(factory.id, suspension)
        try data.setGears(factory.id, gears)
        let car = data.car
        XCTAssertEqual(car.ecu, maps)
        XCTAssertEqual(car.suspension, suspension)
        XCTAssertEqual(car.transmission, gears)
        XCTAssertEqual(DynoGame(data: data).car.transmission, gears)
    }

    func testPressesUnderTheLeaveQuestionDoNothing() throws {
        let (game, _) = try game("en")
        game.press()
        game.back()
        game.press()
        game.advance(1)
        XCTAssertEqual(game.run.totalSteps, 0)
        game.stay()
        game.advance(0.05)
        XCTAssertEqual(game.run.attemptsLeft, 2)
        XCTAssertGreaterThan(game.run.totalSteps, 0)
    }
}
