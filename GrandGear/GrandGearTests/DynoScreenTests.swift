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

    func testTheScreenStopsRedrawingOnceThePullIsOverAndTheEngineIdles() throws {
        let game = try game("ru")
        game.toggleAuto()
        game.gas(true)
        XCTAssertFalse(game.still)
        pull(game)
        XCTAssertTrue(game.run.finished)
        for _ in 0..<200 where !game.still { game.advance(1.0 / 60) }
        XCTAssertTrue(game.still)
        game.again()
        XCTAssertFalse(game.still)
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

    func testAFactoryEngineHasNoStockLine() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let kaze = data.cars[0].config
        let plain = DynoStock(kaze, stepRpm: 200)
        XCTAssertFalse(plain.worked)
        XCTAssertEqual(plain.redlineMove, 0)
        XCTAssertEqual(plain.axisRpm, kaze.engine.redlineRpm)
        let flashed = try TuneCheck.withTune(kaze, data.tune, try TuneCheck.shareTune(kaze, data.tune, share: 0.5))
        XCTAssertFalse(DynoStock(flashed, stepRpm: 200).worked)
        XCTAssertEqual(DynoWords(texts: data.texts).redline(kaze.engine.redlineRpm, moved: 0), "")
    }

    func testTheStockLineIsTheFactoryEngineWithTheFactoryMap() throws {
        let data = try GameData.load(preferredLanguages: ["ru"])
        let kaze = data.cars[0].config
        let flashed = try TuneCheck.withTune(kaze, data.tune, try TuneCheck.shareTune(kaze, data.tune, share: 0.5))
        let built = try EngineFit.built(flashed, data.works, try EngineSetup(quality: ["pistons_light": 0.55]), data.tune, 0.5)
        let stock = DynoStock(built, stepRpm: 200)
        XCTAssertTrue(stock.worked)
        XCTAssertEqual(stock.redlineMove, 220, accuracy: 1e-9)
        XCTAssertEqual(stock.axisRpm, built.engine.redlineRpm)
        XCTAssertEqual(stock.curve.first?.rpm, kaze.engine.idleRpm)
        XCTAssertEqual(stock.curve.last?.rpm, kaze.engine.redlineRpm)
        for p in stock.curve {
            XCTAssertEqual(p.torque, Dyno.torqueNm(kaze, rpm: p.rpm))
            XCTAssertEqual(p.power, Dyno.powerKw(kaze, rpm: p.rpm))
        }
        XCTAssertEqual(stock.peakTorque, Dyno.peakTorque(kaze).value)
        XCTAssertEqual(stock.peakPower, Dyno.peakPower(kaze).value)
        let scales = DynoScales(built)
        var unflashed = built
        unflashed.ecu = .neutral
        XCTAssertFalse(scales.factory.isEmpty)
        XCTAssertEqual(scales.factory.first?.torque, Dyno.torqueNm(unflashed, rpm: built.engine.idleRpm))
        XCTAssertEqual(scales.axisRpm, built.engine.redlineRpm)
        XCTAssertEqual(scales.redlineFrom, kaze.engine.redlineRpm)
        XCTAssertEqual(DynoWords(texts: data.texts).redline(built.engine.redlineRpm, moved: stock.redlineMove), "отсечка 7420 (+220)")
    }

    func testAWorkThatKeepsTheRedlineStillShowsTheStockLine() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let kaze = data.cars[0].config
        let built = try EngineFit.built(kaze, data.works, try EngineSetup(quality: ["flywheel_light": 1.0]), data.tune, 0)
        let stock = DynoStock(built, stepRpm: 200)
        XCTAssertTrue(stock.worked)
        XCTAssertEqual(stock.redlineMove, 0)
        XCTAssertEqual(stock.axisRpm, kaze.engine.redlineRpm)
    }

    func testTheAxisCoversTheHigherOfTheTwoRedlines() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let kaze = data.cars[0].config
        let built = try EngineFit.built(kaze, data.works, try EngineSetup(quality: ["crank_balance": 1.0]), data.tune, 0)
        let lowered = try CarConfig(
            id: kaze.id, name: kaze.name, body: kaze.body, engine: built.engine, transmission: kaze.transmission, shiftLightRpm: built.shiftLightRpm
        ).withEngine(kaze.engine, shiftLightRpm: kaze.shiftLightRpm, shiftRpm: kaze.shiftRpm)
        let stock = DynoStock(lowered, stepRpm: 200)
        XCTAssertEqual(stock.redlineMove, -200, accuracy: 1e-9)
        XCTAssertEqual(stock.axisRpm, built.engine.redlineRpm)
        XCTAssertEqual(DynoWords(texts: data.texts).redline(kaze.engine.redlineRpm, moved: stock.redlineMove), "limiter 7200 (-200)")
        XCTAssertEqual(DynoScales(lowered).rpmTicks, Int(built.engine.redlineRpm / 1000))
    }

    func testTheCompareStandDrawsBeforeAndNowAndHidesTheFactoryLines() throws {
        let data = try GameData.load(preferredLanguages: ["ru"])
        let kaze = data.cars[0].config
        let built = try EngineFit.built(kaze, data.works, try EngineSetup(quality: ["pistons_light": 0.55]), data.tune, 0)
        let lines = [CompareLine(label: "a", value: "b", trend: .better)]
        let game = DynoGame(car: built, texts: data.texts, compare: DynoCompare(before: kaze, lines: lines))
        let scales = game.scales
        XCTAssertTrue(scales.compared)
        XCTAssertFalse(scales.stockShown)
        XCTAssertFalse(scales.factoryShown)
        XCTAssertFalse(game.sameCurve)
        XCTAssertEqual(scales.before.map(\.rpm), DynoStock.samples(kaze, 200))
        XCTAssertEqual(scales.before.map(\.torque), DynoStock.samples(kaze, 200).map { Dyno.torqueNm(kaze, rpm: $0) })
        XCTAssertEqual(scales.now.map(\.power), DynoStock.samples(built, 200).map { Dyno.powerKw(built, rpm: $0) })
        XCTAssertEqual(scales.now.last?.rpm, built.engine.redlineRpm)
        XCTAssertEqual(scales.axisRpm, built.engine.redlineRpm)
        XCTAssertEqual(scales.redlineMove, 220, accuracy: 1e-9)
        XCTAssertEqual(scales.redlineFrom, kaze.engine.redlineRpm)
        XCTAssertGreaterThanOrEqual(scales.torqueMax, Dyno.peakTorque(kaze).value * 1.1)
        XCTAssertEqual(game.words.redline(built.engine.redlineRpm, moved: scales.redlineMove), "отсечка 7420 (+220)")
        XCTAssertEqual(game.compare?.lines, lines)
        XCTAssertFalse(game.run.auto)
        game.again()
        XCTAssertTrue(game.scales.compared)

        let lowered = DynoGame(car: kaze, texts: data.texts, auto: true, compare: DynoCompare(before: built, lines: []))
        XCTAssertTrue(lowered.run.auto)
        XCTAssertEqual(lowered.scales.axisRpm, built.engine.redlineRpm)
        XCTAssertEqual(lowered.scales.redlineMove, -220, accuracy: 1e-9)
        XCTAssertEqual(lowered.words.redline(kaze.engine.redlineRpm, moved: lowered.scales.redlineMove), "отсечка 7200 (-220)")

        let flywheel = try EngineFit.built(kaze, data.works, try EngineSetup(quality: ["flywheel_light": 0.55]), data.tune, 0)
        let same = DynoGame(car: flywheel, texts: data.texts, compare: DynoCompare(before: kaze, lines: []))
        XCTAssertTrue(same.sameCurve)
        XCTAssertEqual(same.scales.redlineMove, 0)
        XCTAssertNil(same.problem)
        XCTAssertFalse(DynoScales(flywheel).compared)
        XCTAssertTrue(DynoScales(flywheel).stockShown)
        XCTAssertLessThanOrEqual(data.texts.get("grand_gear_compare_to_dyno").count, 12)
    }
}
