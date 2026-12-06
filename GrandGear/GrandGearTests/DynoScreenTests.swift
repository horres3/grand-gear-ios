@testable import GrandGear
import GrandGearSim
import XCTest

final class DynoScreenTests: XCTestCase {
    private func game(_ language: String, car id: String = "kaze_sx2") throws -> DynoGame {
        let data = try GameData.load(preferredLanguages: [language])
        return DynoGame(car: try XCTUnwrap(data.cars.first { $0.config.id == id }).config, texts: data.texts)
    }

    private func pull(_ game: DynoGame, frames: Int = 90 * 60 + 1, shiftAt rpm: Double? = nil) {
        var left = frames
        while !game.run.finished && left > 0 {
            if let rpm, game.run.rpm >= rpm { game.up() }
            game.advance(Sim.dt * 2)
            left -= 1
        }
    }

    func testAnAutoPullEndsWithPeaksInBothPowerUnitsAndFourShifts() throws {
        let game = try game("ru")
        XCTAssertEqual(game.readouts, ["1", "1500", "13", "-", "-"])
        game.toggleAuto()
        game.gas(true)
        pull(game)
        XCTAssertTrue(game.run.finished)
        XCTAssertFalse(game.run.aborted)
        XCTAssertFalse(game.gasHeld)
        XCTAssertEqual(game.words.resultTorque(game.peakTorque), "352 Нм при 4020 об/мин")
        XCTAssertEqual(game.words.resultPower(game.peakPower), "179 кВт (240 л.с.) при 5851 об/мин")
        XCTAssertEqual(game.words.chartTorque(game.peakTorque), "352 Нм / 4020")
        XCTAssertEqual(game.words.chartPower(game.peakPower), "179 кВт / 240 л.с. / 5851")
        XCTAssertEqual(game.rows.map(\.shift), ["1 > 2", "2 > 3", "3 > 4", "4 > 5"])
        XCTAssertEqual(game.rows.map(\.yours), ["6998", "6991", "6988", "6985"])
        XCTAssertEqual(game.rows.map(\.best), ["7200 (отсечка)", "7120", "6760", "6780"])
        XCTAssertEqual(game.rows.map(\.diff), ["-202", "-129", "+228", "+205"])
        XCTAssertEqual(game.rows.map(\.close), [false, true, false, false])
        XCTAssertEqual(game.readouts, ["5", "7200", "263", "225", "170 / 227"])
        XCTAssertTrue(game.onLimiter)
        XCTAssertEqual(game.status.line, "Прогон завершён")
    }

    func testAManualPullInEnglishShiftsWhereUpIsPressed() throws {
        let game = try game("en")
        game.gas(true)
        pull(game, shiftAt: 6000)
        XCTAssertTrue(game.run.finished)
        XCTAssertEqual(game.words.resultTorque(game.peakTorque), "352 Nm at 4015 rpm")
        XCTAssertEqual(game.words.resultPower(game.peakPower), "179 kW (240 hp) at 5850 rpm")
        XCTAssertEqual(game.rows.map(\.yours), ["6037", "6019", "6009", "6002"])
        XCTAssertEqual(game.rows.map(\.best), ["7200 (limiter)", "7120", "6760", "6780"])
        XCTAssertEqual(game.rows.map(\.diff), ["-1163", "-1101", "-751", "-778"])
        XCTAssertEqual(game.status.line, "Pull finished")
    }

    func testUpAndAutoFollowTheRulesOfTheStand() throws {
        let game = try game("ru")
        XCTAssertFalse(game.upEnabled)
        XCTAssertEqual(game.status.line, "Держите ГАЗ")
        XCTAssertEqual(game.status.hint, "ВВЕРХ переключает")
        game.up()
        game.advance(Sim.dt * 2)
        XCTAssertEqual(game.run.gear, 0)
        XCTAssertEqual(game.run.time, 0)
        game.toggleAuto()
        XCTAssertTrue(game.run.auto)
        XCTAssertEqual(game.status.hint, "Коробка автомат")
        game.toggleAuto()
        XCTAssertFalse(game.run.auto)

        game.gas(true)
        XCTAssertTrue(game.started)
        XCTAssertTrue(game.upEnabled)
        XCTAssertEqual(game.status.line, "Прогон идёт")
        XCTAssertEqual(game.status.hint, "")
        game.toggleAuto()
        XCTAssertFalse(game.run.auto)
        game.advance(Sim.dt * 2)
        XCTAssertNotEqual(game.readouts[3], "-")
        XCTAssertTrue(game.readouts[4].contains(" / "))
        game.gas(false)
        XCTAssertEqual(game.readouts[3], "-")
        XCTAssertEqual(game.readouts[4], "-")
        for gear in 1..<game.run.gearCount {
            game.up()
            game.advance(0.5)
            game.advance(0.5)
            XCTAssertEqual(game.run.gear, gear)
        }
        XCTAssertFalse(game.upEnabled)
        XCTAssertEqual(game.run.shifts.count, 4)
        XCTAssertTrue(game.run.points.count <= 1)
    }

    func testAgainClearsThePullAndKeepsAuto() throws {
        let game = try game("ru")
        game.toggleAuto()
        game.gas(true)
        pull(game)
        XCTAssertFalse(game.rows.isEmpty)
        game.again()
        XCTAssertTrue(game.run.auto)
        XCTAssertFalse(game.started)
        XCTAssertFalse(game.run.finished)
        XCTAssertTrue(game.run.points.isEmpty)
        XCTAssertTrue(game.run.shifts.isEmpty)
        XCTAssertTrue(game.rows.isEmpty)
        XCTAssertEqual(game.peakTorque, DynoPeak(value: 0, rpm: 0))
        XCTAssertEqual(game.peakPower, DynoPeak(value: 0, rpm: 0))
        XCTAssertEqual(game.readouts, ["1", "1500", "13", "-", "-"])
        XCTAssertEqual(game.status.line, "Держите ГАЗ")
        game.gas(true)
        pull(game)
        XCTAssertEqual(game.rows.map(\.yours), ["6998", "6991", "6988", "6985"])
    }

    func testAPullWithoutShiftsIsCutOffAfterNinetySeconds() throws {
        let game = try game("ru")
        game.gas(true)
        pull(game, frames: 90 * 60 - 1)
        XCTAssertFalse(game.run.finished)
        XCTAssertTrue(game.onLimiter)
        pull(game)
        XCTAssertTrue(game.run.aborted)
        XCTAssertTrue(game.rows.isEmpty)
        XCTAssertEqual(game.status.line, "Прогон прерван")
    }

    func testLeavingTheAppReleasesTheGasAndHoldsThePull() throws {
        let game = try game("ru")
        game.gas(true)
        game.advance(Sim.dt * 2)
        let time = game.run.time
        game.setActive(false)
        XCTAssertFalse(game.gasHeld)
        XCTAssertTrue(game.paused)
        game.frame(Date(timeIntervalSince1970: 10))
        game.frame(Date(timeIntervalSince1970: 11))
        XCTAssertEqual(game.run.time, time)
        game.gas(true)
        XCTAssertFalse(game.gasHeld)
        game.setActive(true)
        game.frame(Date(timeIntervalSince1970: 20))
        XCTAssertEqual(game.run.time, time)
        game.frame(Date(timeIntervalSince1970: 20.051))
        XCTAssertEqual(game.run.time, time + Sim.dt * 6, accuracy: 1e-9)
    }

    func testTheAxesAreRoundedUpToEvenSteps() throws {
        let kaze = try game("ru").scales
        XCTAssertEqual([kaze.axisRpm, kaze.torqueMax, kaze.powerMax, kaze.speedMax, kaze.forceMax], [7200, 400, 200, 300, 16])
        XCTAssertEqual(kaze.rpmTicks, 7)
        XCTAssertEqual(kaze.gearCurves.count, 5)
        XCTAssertEqual(kaze.gearCurves[0].count, 32)
        let apex = try game("en", car: "apex_ultra").scales
        XCTAssertEqual([apex.torqueMax, apex.powerMax, apex.speedMax, apex.forceMax], [500, 300, 350, 16])
        XCTAssertEqual(apex.gearCurves.count, 6)
        XCTAssertEqual(DynoScales.ticks(450), [0, 112.5, 225, 337.5, 450])
        XCTAssertEqual(DynoScales.niceCeil(387.2, 50), 400)
        XCTAssertEqual(DynoScales.niceCeil(400, 50), 400)
        let words = try game("ru").words
        XCTAssertEqual(DynoScales.ticks(450).map(words.whole), ["0", "113", "225", "338", "450"])
        XCTAssertEqual(words.power(179.4), "179 / 241")
    }
}
