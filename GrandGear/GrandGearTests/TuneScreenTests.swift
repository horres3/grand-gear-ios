@testable import GrandGear
import GrandGearSim
import XCTest

final class TuneScreenTests: XCTestCase {
    private var pulses: [(time: Double, amplitude: Int)] = []
    private var clock = 0.0

    private func game(_ language: String, car id: String = "kaze_sx2", cfg: TuneConfig? = nil) throws -> TuneGame {
        let data = try GameData.load(preferredLanguages: [language])
        let car = try XCTUnwrap(data.cars.first { $0.config.id == id }).config
        return try TuneGame(car: car, cfg: cfg ?? data.tune, texts: data.texts) { [unowned self] in pulses.append((clock, $0)) }
    }

    private func tick(_ game: TuneGame, _ seconds: Double = 0.001) {
        clock += seconds
        game.advance(seconds)
    }

    private func probe(_ game: TuneGame, rollbackAt step: Int?) {
        game.start()
        if let step {
            while game.probe.steps < step { tick(game) }
            game.rollback()
        }
        var left = 100_000
        while game.phase == .probe && left > 0 {
            tick(game)
            left -= 1
        }
    }

    private func press(_ game: TuneGame, zone: Int, fuel: Bool, up: Bool = true, times: Int) {
        for _ in 0..<times {
            game.hold(TuneGame.Step(zone: zone, fuel: fuel, up: up))
            game.hold(nil)
        }
    }

    private func finish(_ game: TuneGame) {
        var left = 100_000
        while !game.checked && left > 0 {
            tick(game, 0.05)
            left -= 1
        }
    }

    func testTheWholePathInRussianEndsWithAMapToFlash() throws {
        let game = try game("ru")
        XCTAssertEqual(game.phase, .intro)
        XCTAssertEqual(game.counter, "1 / 3")
        XCTAssertEqual(game.cardTexts.title, "Угол зажигания")
        game.rollback()
        game.toTune()
        game.check()
        XCTAssertEqual(game.phase, .intro)
        game.next()
        XCTAssertEqual(game.cardTexts.title, "Детонация")
        game.next()
        game.next()
        XCTAssertEqual(game.counter, "3 / 3")
        XCTAssertEqual(game.cardTexts.title, "Ваша задача")
        XCTAssertTrue(game.backShown)
        XCTAssertFalse(game.covered)

        let onset = try XCTUnwrap(try ProbeRun.replay(game.car, game.cfg, rollbackStep: nil).onsetStep)
        game.start()
        XCTAssertEqual(game.phase, .probe)
        XCTAssertEqual(game.rpmText, "1500")
        XCTAssertEqual(game.liveIgnition, "0,0 град")
        XCTAssertFalse(game.knocking)
        while game.probe.steps < onset + 30 { tick(game) }
        XCTAssertTrue(game.knocking)
        XCTAssertFalse(pulses.isEmpty)
        game.rollback()
        while game.phase == .probe { tick(game) }
        XCTAssertEqual(game.phase, .probeDone)
        XCTAssertFalse(game.knocking)
        XCTAssertEqual(game.probe.rollbackStep, onset + 30)
        XCTAssertEqual(game.probeLines, ["Ваш ОТКАТ: 4212 об/мин, опережение +1,7 град", "В записи есть шум до вашего нажатия: вы нажали с опозданием."])
        XCTAssertEqual(game.liveIgnition, "0,0 град")
        let quiet = pulses.count
        tick(game, 0.1)
        XCTAssertEqual(pulses.count, quiet)

        game.toTune()
        XCTAssertEqual(game.phase, .tune)
        XCTAssertEqual((0..<3).map(game.zoneName), ["2700-3600 об/мин", "4500-5400 об/мин", "6300-7200 об/мин"])
        XCTAssertEqual((0..<3).map(game.fuelText), ["12,5", "12,5", "12,5"])
        XCTAssertEqual((0..<3).map(game.ignitionText), ["0,0", "0,0", "0,0"])
        for zone in 0..<3 { press(game, zone: zone, fuel: true, times: 8) }
        press(game, zone: 0, fuel: false, times: 16)
        press(game, zone: 1, fuel: false, times: 20)
        press(game, zone: 2, fuel: false, times: 24)
        XCTAssertEqual(game.fuel, [1.08, 1.08, 1.08])
        XCTAssertEqual(game.ignition, [1.04, 1.05, 1.06])
        XCTAssertEqual((0..<3).map(game.fuelText), ["11,6", "11,6", "11,6"])
        XCTAssertEqual((0..<3).map(game.ignitionText), ["+1,6", "+2,0", "+2,4"])
        XCTAssertNil(game.maps())

        game.check()
        XCTAssertEqual(game.phase, .check)
        XCTAssertFalse(game.checked)
        XCTAssertTrue(game.backShown)
        finish(game)
        XCTAssertTrue(game.checked)
        XCTAssertTrue(game.covered)
        XCTAssertFalse(game.backShown)
        let rows = game.resultRows
        XCTAssertEqual(rows.torque, "379 Нм при 4000 об/мин")
        XCTAssertEqual(rows.power, "195 кВт (262 л.с.) при 6030 об/мин")
        XCTAssertEqual(rows.gain, "+8,3 %")
        XCTAssertEqual(rows.rating, "Отличная")
        XCTAssertEqual((0..<3).map(game.marginText), ["запас 0,3 град", "запас 0,4 град", "запас 0,5 град"])
        XCTAssertEqual(game.maps(), try game.cfg.maps(try Tune(fuel: [1.08, 1.08, 1.08], ignition: [1.04, 1.05, 1.06])))
        XCTAssertNil(game.problem)
    }

    func testKnockLeftAloneFailsTheProbeAndThePulsesGetFasterAndStronger() throws {
        let game = try game("en")
        probe(game, rollbackAt: nil)
        XCTAssertEqual(game.phase, .fail)
        XCTAssertTrue(game.covered)
        XCTAssertFalse(game.backShown)
        game.back()
        XCTAssertFalse(game.leaving)
        XCTAssertNil(game.maps())
        XCTAssertGreaterThan(pulses.count, 10)
        XCTAssertLessThanOrEqual(try XCTUnwrap(pulses.first).amplitude, 62)
        XCTAssertGreaterThan(try XCTUnwrap(pulses.last).amplitude, 240)
        XCTAssertEqual(pulses.map(\.amplitude), pulses.map(\.amplitude).sorted())
        let gaps = zip(pulses, pulses.dropFirst()).map { $1.time - $0.time }
        XCTAssertTrue((0.3...0.41).contains(try XCTUnwrap(gaps.first)), "\(gaps)")
        XCTAssertLessThan(try XCTUnwrap(gaps.last), 0.12)
        for (earlier, later) in zip(gaps, gaps.dropFirst()) { XCTAssertLessThanOrEqual(later, earlier + 0.002) }
        let quiet = pulses.count
        tick(game, 0.1)
        XCTAssertEqual(pulses.count, quiet)
    }

    func testAPressBeforeTheKnockAndAnEngineThatNeverKnocksAreNamedHonestly() throws {
        let early = try game("en")
        probe(early, rollbackAt: 10)
        XCTAssertEqual(early.phase, .probeDone)
        XCTAssertEqual(
            early.probeLines,
            ["Your ROLLBACK: 1620 rpm, 0.0 deg of advance", "The record is quiet before your press: the limit is above this point."]
        )
        XCTAssertTrue(pulses.isEmpty)

        let assets = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil))
        let source = try String(contentsOf: assets.appendingPathComponent("tune/stage1.json"), encoding: .utf8)
        let weak = try TuneLoader.fromJson(source.replacingOccurrences(of: "\"ramp\": 0.12", with: "\"ramp\": 0.01"))
        let calm = try game("ru", car: "vanguard_v8", cfg: weak)
        probe(calm, rollbackAt: nil)
        XCTAssertEqual(calm.phase, .probeDone)
        XCTAssertEqual(calm.probeLines, ["Запись тихая до самой отсечки: у этого мотора большой запас."])
        XCTAssertTrue(pulses.isEmpty)
    }

    func testAHeldStepRepeatsStopsAtTheEcuWindowAndResetReturnsTheFactoryValues() throws {
        let game = try game("en")
        probe(game, rollbackAt: 10)
        game.hold(TuneGame.Step(zone: 1, fuel: false, up: true))
        XCTAssertEqual(game.ignitionText(1), "0.0")
        game.toTune()
        game.hold(TuneGame.Step(zone: 1, fuel: false, up: true))
        XCTAssertEqual(game.ignitionText(1), "+0.1")
        for _ in 0..<3 { tick(game, 0.1) }
        XCTAssertEqual(game.ignitionText(1), "+0.1")
        for _ in 0..<7 { tick(game, 0.1) }
        XCTAssertGreaterThan(game.ignition[1], 1.01)
        for _ in 0..<60 { tick(game, 0.1) }
        XCTAssertEqual(game.ignition[1], 1.2)
        XCTAssertEqual(game.ignitionText(1), "+8.0")
        game.hold(nil)
        game.hold(TuneGame.Step(zone: 1, fuel: false, up: false))
        game.hold(nil)
        XCTAssertEqual(game.ignition[1], 1.1975)
        tick(game, 0.1)
        tick(game, 0.1)
        XCTAssertEqual(game.ignition[1], 1.1975)

        game.hold(TuneGame.Step(zone: 0, fuel: true, up: false))
        for _ in 0..<40 { tick(game, 0.1) }
        game.hold(nil)
        XCTAssertEqual(game.fuel[0], 0.8)
        XCTAssertEqual(game.fuelText(0), "15.6")
        game.hold(TuneGame.Step(zone: 2, fuel: true, up: true))
        for _ in 0..<40 { tick(game, 0.1) }
        game.hold(nil)
        XCTAssertEqual(game.fuelText(2), "10.4")
        game.hold(TuneGame.Step(zone: 2, fuel: false, up: false))
        for _ in 0..<70 { tick(game, 0.1) }
        game.hold(nil)
        XCTAssertEqual(game.ignitionText(2), "-8.0")

        game.reset()
        XCTAssertEqual(game.fuel, [1.0, 1.0, 1.0])
        XCTAssertEqual(game.ignition, [1.0, 1.0, 1.0])
        XCTAssertEqual(game.ignitionText(1), "0.0")
    }

    func testAMapWithKnockIsWeakNamesTheZoneAndCanStillBeFlashed() throws {
        let game = try game("en")
        probe(game, rollbackAt: 10)
        game.toTune()
        game.hold(TuneGame.Step(zone: 1, fuel: false, up: true))
        for _ in 0..<70 { tick(game, 0.1) }
        game.hold(nil)
        game.check()
        finish(game)
        let rows = game.resultRows
        XCTAssertEqual(rows.torque, "352 Nm at 3700 rpm")
        XCTAssertEqual(rows.power, "186 kW (249 hp) at 6130 rpm")
        XCTAssertEqual(rows.gain, "-25.8 %")
        XCTAssertEqual(rows.rating, "Weak")
        XCTAssertEqual((0..<3).map(game.knock), [false, true, false])
        XCTAssertEqual((0..<3).map(game.marginText), ["margin 0.7 deg", "KNOCK", "margin 1.6 deg"])
        XCTAssertEqual(game.result?.knock, true)
        XCTAssertNotNil(game.maps())
    }

    func testAPauseFreezesARunUntilATouchAndTheLeaveQuestionHoldsItToo() throws {
        let game = try game("ru")
        game.setActive(false)
        game.setActive(true)
        XCTAssertFalse(game.frozen)
        game.start()
        while game.probe.steps < 20 { tick(game) }
        game.setActive(false)
        XCTAssertTrue(game.paused)
        game.setActive(true)
        XCTAssertTrue(game.frozen)
        XCTAssertTrue(game.covered)
        game.rollback()
        game.back()
        tick(game, 0.1)
        XCTAssertEqual(game.probe.steps, 20)
        XCTAssertFalse(game.leaving)
        game.touch()
        XCTAssertFalse(game.frozen)
        tick(game, 0.1)
        XCTAssertGreaterThan(game.probe.steps, 20)
        XCTAssertEqual(game.phase, .probe)

        game.back()
        XCTAssertTrue(game.leaving)
        XCTAssertTrue(game.covered)
        let held = game.probe.steps
        game.setActive(false)
        game.setActive(true)
        XCTAssertFalse(game.frozen)
        tick(game, 0.1)
        XCTAssertEqual(game.probe.steps, held)
        game.stay()
        tick(game, 0.1)
        XCTAssertGreaterThan(game.probe.steps, held)

        game.rollback()
        while game.phase == .probe { tick(game) }
        game.toTune()
        game.setActive(false)
        game.setActive(true)
        XCTAssertFalse(game.frozen)
        game.check()
        tick(game, 0.1)
        game.setActive(false)
        game.setActive(true)
        XCTAssertTrue(game.frozen)
        let points = game.run?.points.count
        tick(game, 0.1)
        XCTAssertEqual(game.run?.points.count, points)
        game.touch()
        finish(game)
        XCTAssertTrue(game.checked)
        game.setActive(false)
        game.setActive(true)
        XCTAssertFalse(game.frozen)
    }

    func testTheVibrationGetsFasterAndStrongerWithSeverity() throws {
        let haptics = KnockHaptics(spec: try GameData.load(preferredLanguages: ["en"]).tune.haptics)
        XCTAssertEqual(haptics.intervalMs(0), 400)
        XCTAssertEqual(haptics.intervalMs(1), 80)
        XCTAssertEqual(haptics.intervalMs(7), 80)
        XCTAssertEqual(haptics.amplitude(0), 60)
        XCTAssertEqual(haptics.amplitude(-1), 60)
        XCTAssertEqual(haptics.amplitude(1), 255)
        var last = (interval: Double.infinity, amplitude: 0)
        for part in 0...100 {
            let severity = Double(part) / 100
            XCTAssertLessThan(haptics.intervalMs(severity), last.interval)
            XCTAssertGreaterThanOrEqual(haptics.amplitude(severity), last.amplitude)
            last = (haptics.intervalMs(severity), haptics.amplitude(severity))
        }
        var timer = PulseTimer(haptics)
        XCTAssertEqual(timer.tick(16, 0), 0)
        XCTAssertEqual(timer.tick(16, 0.001), 60)
        XCTAssertEqual(timer.tick(16, 0.001), 0)
        XCTAssertEqual(timer.tick(400, 0.001), 60)
        timer.reset()
        XCTAssertEqual(timer.tick(16, 1), 255)
        XCTAssertEqual(timer.tick(79, 1), 0)
        XCTAssertEqual(timer.tick(1, 1), 255)
        XCTAssertEqual(timer.tick(16, 0), 0)
        XCTAssertEqual(timer.tick(16, 0.5), haptics.amplitude(0.5))
    }

    func testAFlashedMapReachesTheRaceAndTheStandKeepsTheFactoryCurveForComparison() throws {
        var data = try GameData.load(preferredLanguages: ["ru"])
        let stock = data.car
        XCTAssertEqual(stock.ecu, .neutral)
        XCTAssertTrue(DynoScales(stock).factory.isEmpty)
        let maps = try data.tune.maps(try Tune(fuel: [1.08, 1.08, 1.08], ignition: [1.04, 1.05, 1.06]))
        data.flashed[stock.id] = maps
        XCTAssertEqual(data.car.ecu, maps)
        XCTAssertEqual(data.factoryCar.ecu, .neutral)
        data.carIndex = 1
        XCTAssertEqual(data.car.ecu, .neutral)
        data.carIndex = 0

        let scales = DynoScales(data.car)
        XCTAssertEqual(scales.factory.count, 32)
        XCTAssertEqual(scales.factory.first?.rpm, 900)
        XCTAssertEqual(scales.factory.last?.rpm, 7100)
        XCTAssertEqual(scales.factory.first?.torque, Dyno.torqueNm(stock, rpm: 900))
        XCTAssertEqual(scales.torqueMax, 450)
        XCTAssertEqual(DynoScales(stock).torqueMax, 400)

        func halfMile(_ car: CarConfig) throws -> Double {
            let runner = try RaceRunner(car: car, distanceM: Sim.halfMileM, autoShift: true, suspension: data.suspension)
            var left = 100_000
            while !runner.race.finished && left > 0 {
                runner.advance(delta: Sim.dt, gas: true)
                left -= 1
            }
            return runner.race.time
        }
        XCTAssertLessThan(try halfMile(data.car), try halfMile(stock) - 0.25)
    }

    func testTheChartScalesLeaveRoomAboveTheFactoryPeaks() throws {
        let game = try game("ru")
        XCTAssertEqual(game.scales.torqueMax, 450)
        XCTAssertEqual(game.scales.powerMax, 250)
        XCTAssertEqual(game.scales.rpmTicks, 7)
        XCTAssertEqual(game.scales.factory.count, 64)
        XCTAssertEqual(game.scales.factory.last?.rpm, 7200)
        XCTAssertEqual(game.scales.zoneMid(1), 4950.0 / 7200.0, accuracy: 1e-12)
        XCTAssertEqual(game.tickTexts(game.scales.torqueMax), ["0", "113", "225", "338", "450"])
    }
}
