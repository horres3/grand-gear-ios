@testable import GrandGear
import GrandGearSim
import XCTest

final class AchievementsTests: XCTestCase {
    private static let excellent = 0.85

    private func text() throws -> String {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil)).appendingPathComponent("achievements/achievements.json")
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func rules() throws -> AchievementRules {
        AchievementRules(config: try AchievementLoader.fromJson(try text(), masterShare: AchievementsTests.excellent))
    }

    private func race(
        car: String = "kaze_sx2", owned: Bool = true, distance: Double = Sim.halfMileM, time: Double? = 22.0, lesson: Bool = false, manual: Int = 4, lamps: Int = 4,
        auto: Bool = false
    ) -> RaceFacts {
        RaceFacts(carId: car, owned: owned, distanceM: distance, timeS: time, lesson: lesson, manualUps: manual, lampUps: lamps, autoUsed: auto)
    }

    private func kaze(_ ecu: Int, _ gear: Int, _ suspension: Int, owned: Bool = true) -> CarProgress {
        CarProgress(carId: "kaze_sx2", owned: owned, ecuPercent: ecu, gearPercent: gear, suspensionPercent: suspension)
    }

    private func facts(_ won: [String] = [], _ cars: [CarProgress] = [], _ epic: Int = 0) -> ProgressFacts {
        ProgressFacts(kingsWon: won, cars: cars, epicParts: epic)
    }

    func testTheFileHoldsTheApprovedSet() throws {
        let config = try rules().config
        XCTAssertEqual(Achievement.allCases.count, 18)
        XCTAssertEqual(
            config.kings,
            ["yard": .rematch, "docks": .docks, "ring": .ring, "boss": .boss, "port_boss": .portBoss, "airfield_boss": .airfieldBoss, "salt_boss": .saltBoss]
        )
        XCTAssertEqual(config.steps, [.purpleTouch: 25, .lights100: 100])
        XCTAssertEqual(config.masterPercent, 85)
        XCTAssertEqual(config.deadOnPercent, 95)
        XCTAssertEqual(config.cleanRunShifts, 3)
        XCTAssertEqual(
            config.records,
            [
                RecordGoal(achievement: .kazeHalf, carId: "kaze_sx2", distanceM: Sim.halfMileM, underS: 21.5),
                RecordGoal(achievement: .horizonMile, carId: "horizon_gtx", distanceM: Sim.mileM, underS: 33.0),
                RecordGoal(achievement: .kazeLimit, carId: "kaze_sx2", distanceM: Sim.mileM, underS: 33.5),
            ]
        )
        XCTAssertEqual(try GameData.load(preferredLanguages: ["en"]).achievements, config)
    }

    func testABrokenFileIsRefused() throws {
        let text = try text()
        let broken = [
            (", \"lights_100\": 100", ""), ("\"purple_touch\": 25", "\"purple_touch\": 0"), ("\"id\": \"kaze_half\"", "\"id\": \"all_purple\""),
            ("\"boss\": \"boss\"", "\"boss\": \"rematch\""), ("\"distance\": \"half\"", "\"distance\": \"quarter\""), ("\"rematch\"", "\"nobody\""),
        ]
        for (from, to) in broken {
            XCTAssertTrue(text.contains(from), from)
            XCTAssertThrowsError(try AchievementLoader.fromJson(text.replacingOccurrences(of: from, with: to), masterShare: AchievementsTests.excellent), from)
        }
    }

    func testACleanRunNeedsEveryUpshiftOnSteadyLightsAndNoAutomatic() throws {
        let rules = try rules()
        XCTAssertTrue(rules.race(.empty, race()).done.contains(.cleanRun))
        XCTAssertFalse(rules.race(.empty, race(lamps: 3)).done.contains(.cleanRun))
        XCTAssertFalse(rules.race(.empty, race(auto: true)).done.contains(.cleanRun))
        XCTAssertFalse(rules.race(.empty, race(manual: 2, lamps: 2)).done.contains(.cleanRun))
        XCTAssertTrue(rules.race(.empty, race(manual: 3, lamps: 3)).done.contains(.cleanRun))
    }

    func testShiftsOnTheLightsAddUpOverRaces() throws {
        let rules = try rules()
        XCTAssertEqual(rules.race(rules.race(.empty, race(lamps: 3)), race(lamps: 4)).count(.lights), 7)
    }

    func testALessonOrAnUnfinishedRaceCountsNothing() throws {
        let rules = try rules()
        XCTAssertEqual(rules.race(.empty, race(time: 20.0, lesson: true)), .empty)
        XCTAssertEqual(rules.race(.empty, race(time: nil)), .empty)
    }

    func testARecordNeedsTheNamedOwnCarTheDistanceAndAStrictlyFasterTime() throws {
        let rules = try rules()
        XCTAssertTrue(rules.race(.empty, race(time: 21.499)).done.contains(.kazeHalf))
        XCTAssertFalse(rules.race(.empty, race(time: 21.5)).done.contains(.kazeHalf))
        XCTAssertFalse(rules.race(.empty, race(car: "vanguard_v8", time: 20.8)).done.contains(.kazeHalf))
        XCTAssertFalse(rules.race(.empty, race(distance: Sim.mileM, time: 21.0)).done.contains(.kazeHalf))
        XCTAssertTrue(rules.race(.empty, race(car: "horizon_gtx", distance: Sim.mileM, time: 32.9)).done.contains(.horizonMile))
        XCTAssertFalse(rules.race(.empty, race(car: "horizon_gtx", owned: false, distance: Sim.mileM, time: 32.9)).done.contains(.horizonMile))
        let limit = rules.race(.empty, race(distance: Sim.mileM, time: 33.49))
        XCTAssertTrue(limit.done.contains(.kazeLimit))
        XCTAssertFalse(limit.done.contains(.kazeHalf))
    }

    func testTheGearboxCountsPurpleShiftsAndAFlawlessRun() throws {
        let rules = try rules()
        let flawless = rules.gearbox(.empty, hits: [.purple, .purple, .purple, .purple], shifts: 4)
        XCTAssertTrue(flawless.done.contains(.flawlessRunIn))
        XCTAssertEqual(flawless.count(.purple), 4)
        let oneBlue = rules.gearbox(.empty, hits: [.purple, .blue, .purple, .purple], shifts: 4)
        XCTAssertFalse(oneBlue.done.contains(.flawlessRunIn))
        XCTAssertEqual(oneBlue.count(.purple), 3)
        let burned = rules.gearbox(.empty, hits: [.purple, .purple], shifts: 4)
        XCTAssertFalse(burned.done.contains(.flawlessRunIn))
        XCTAssertEqual(burned.count(.purple), 2)
    }

    func testTheFlashAndTheMergeAddPurpleHits() throws {
        let rules = try rules()
        var s = rules.flash(.empty, .purple)
        s = rules.flash(s, .blue)
        s = rules.merge(s, .purple, .rare)
        s = rules.merge(s, .green, .rare)
        XCTAssertEqual(s.count(.purple), 2)
        XCTAssertFalse(s.done.contains(.epicPart))
        XCTAssertTrue(rules.merge(s, .miss, .epic).done.contains(.epicPart))
    }

    func testProgressSeenInTheSaveIsEarnedWithTheSamePercentsThePlayerSees() throws {
        let rules = try rules()
        XCTAssertEqual(rules.derived(facts(["yard", "docks"])), [.rematch, .docks])
        XCTAssertEqual(rules.derived(facts(["port_pier", "port_terminal", "port_overpass", "port_boss"])), [.portBoss])
        XCTAssertEqual(rules.derived(facts(["port_pier", "airfield_runway", "salt_mirage"])), [])
        XCTAssertEqual(rules.derived(facts(["airfield_boss", "salt_boss"])), [.airfieldBoss, .saltBoss])
        let purple = ShareBands.percent(0.4999)
        XCTAssertEqual(rules.derived(facts([], [kaze(purple, purple, purple)])), [.allPurple])
        XCTAssertEqual(rules.derived(facts([], [kaze(purple, purple, ShareBands.percent(0.494))])), [])
        XCTAssertEqual(rules.derived(facts([], [kaze(85, 0, 0)])), [.masterFlash])
        XCTAssertEqual(rules.derived(facts([], [kaze(84, 0, 0)])), [])
        XCTAssertEqual(rules.derived(facts([], [kaze(0, 0, 95)])), [.deadOn])
        XCTAssertEqual(rules.derived(facts([], [kaze(100, 50, 100, owned: false)])), [])
        XCTAssertEqual(rules.derived(facts([], [], 1)), [.epicPart])
    }

    func testIncrementalProgressStopsAtItsStepsAndUnlocksThere() throws {
        let rules = try rules()
        let s = AchievementState(counts: [.purple: 24, .lights: 130], done: [.cleanRun])
        let byId = Dictionary(uniqueKeysWithValues: rules.progress(s, facts(["yard"])).map { ($0.achievement, $0) })
        XCTAssertEqual(byId[.purpleTouch], AchievementProgress(achievement: .purpleTouch, steps: 24, unlocked: false))
        XCTAssertEqual(byId[.lights100], AchievementProgress(achievement: .lights100, steps: 100, unlocked: true))
        XCTAssertEqual(byId[.cleanRun]?.unlocked, true)
        XCTAssertEqual(byId[.rematch]?.unlocked, true)
        XCTAssertEqual(byId[.boss]?.unlocked, false)
    }

    func testTheSaveKeepsTheBlockLikeAndroidAndSkipsItWhenEmpty() throws {
        let plain = SaveState(opSeq: 3, economy: TestWorld().wallet(try GameData.load(preferredLanguages: ["en"])).economy.snapshot())
        let text = try GameSave.encode(plain)
        XCTAssertFalse(text.contains("achievements"))
        var empty = plain
        empty.achievements = .empty
        XCTAssertEqual(try GameSave.encode(empty), text)
        XCTAssertEqual(try GameSave.encode(try GameSave.decode(text)), text)
        var withBlock = plain
        withBlock.achievements = AchievementState(counts: [.lights: 64, .purple: 12], done: [.rematch, .cleanRun])
        let saved = try GameSave.encode(withBlock)
        XCTAssertTrue(saved.hasSuffix(",\"achievements\":{\"counts\":{\"purple\":12,\"lights\":64},\"done\":[\"rematch\",\"clean_run\"]}}"), saved)
        XCTAssertEqual(try GameSave.decode(saved), withBlock)
    }

    func testASaveFromANewerGameKeepsWhatThisOneKnows() throws {
        let map = try XCTUnwrap(try Json.parse("{\"counts\":{\"purple\":2,\"drift\":{\"best\":5}},\"done\":[\"boss\",\"future_one\"]}").object)
        XCTAssertEqual(try AchievementSave.fromMap(map), AchievementState(counts: [.purple: 2], done: [.boss]))
        XCTAssertEqual(try AchievementSave.fromMap([:]), .empty)
        XCTAssertEqual(try GameSave.decode(try GameSave.encode(SaveState(opSeq: 1, economy: TestWorld().wallet(try GameData.load(preferredLanguages: ["en"])).economy.snapshot())).replacingOccurrences(of: "}}$", with: "},\"achievements\":{}}", options: .regularExpression)).achievements, nil)
        let bad = try XCTUnwrap(try Json.parse("{\"counts\":{\"purple\":1.5},\"done\":[]}").object)
        XCTAssertThrowsError(try AchievementSave.fromMap(bad))
    }

    func testTheTallyCountsManualUpshiftsOnSteadyLightsAndMarksTheAutomatic() {
        var tally = ShiftTally()
        tally.stepped(gearBefore: 1, gearAfter: 2, requested: 1, steadyBefore: true)
        tally.stepped(gearBefore: 2, gearAfter: 3, requested: 1, steadyBefore: false)
        tally.stepped(gearBefore: 3, gearAfter: 3, requested: 1, steadyBefore: true)
        tally.stepped(gearBefore: 3, gearAfter: 2, requested: -1, steadyBefore: true)
        XCTAssertEqual(tally.manual, 2)
        XCTAssertEqual(tally.onLights, 1)
        XCTAssertFalse(tally.auto)
        tally.stepped(gearBefore: 3, gearAfter: 4, requested: 0, steadyBefore: true)
        XCTAssertTrue(tally.auto)
        XCTAssertEqual(tally.manual, 2)
    }

    func testTheLightsAreSteadyFromTheShiftLightUpToTheBlink() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let car = data.car
        let blink = Swift.min(car.shiftLightRpm + data.shiftLights.blinkAbove * car.engine.redlineRpm, car.engine.redlineRpm)
        XCTAssertFalse(data.shiftLights.steady(car: car, rpm: car.shiftLightRpm - 1))
        XCTAssertTrue(data.shiftLights.steady(car: car, rpm: car.shiftLightRpm))
        XCTAssertTrue(data.shiftLights.steady(car: car, rpm: blink - 1))
        XCTAssertFalse(data.shiftLights.steady(car: car, rpm: blink))
    }

    func testARaceOnTheLightsIsCountedSavedAndReadBack() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let world = TestWorld()
        let wallet = world.wallet(data)
        let runner = try RaceRunner(car: data.car, distanceM: Sim.halfMileM, autoShift: false, suspension: data.suspension, lights: data.shiftLights)
        while !runner.race.finished {
            if data.shiftLights.steady(car: data.car, rpm: runner.race.rpm), !runner.race.shifting, runner.race.gear < runner.race.gearCount - 1 { runner.shift(1) }
            runner.advance(delta: 1.0 / 60, gas: true)
        }
        XCTAssertGreaterThanOrEqual(runner.shifts.manual, 3)
        XCTAssertEqual(runner.shifts.onLights, runner.shifts.manual)
        XCTAssertFalse(runner.shifts.auto)
        let game = try RaceGame(data: data, wallet: wallet, distanceM: Sim.halfMileM)
        game.finish(runner.race.result(), frames: "", log: runner.runLog, shifts: runner.shifts)
        XCTAssertEqual(wallet.achievements.count(.lights), runner.shifts.onLights)
        XCTAssertTrue(wallet.achievements.done.contains(.cleanRun))
        let again = world.wallet(data)
        XCTAssertEqual(again.achievements, wallet.achievements)
        XCTAssertTrue(try XCTUnwrap(world.store.string(forKey: Wallet.saveKey)).contains("\"achievements\":{\"counts\":{\"lights\":\(runner.shifts.onLights)},\"done\":[\"clean_run\"]}"))
    }

    func testTheWalletEarnsWhatTheGarageAndTheCampaignShow() throws {
        var data = try GameData.load(preferredLanguages: ["en"])
        let wallet = TestWorld().wallet(data)
        wallet.flashEnded(.purple)
        wallet.gearboxEnded([.purple, .purple], shifts: 2)
        XCTAssertEqual(wallet.achievements.count(.purple), 3)
        XCTAssertTrue(wallet.achievements.done.contains(.flawlessRunIn))
        XCTAssertFalse(wallet.achievements.done.contains(.masterFlash))
        data.flashShare["kaze_sx2"] = 0.9
        wallet.carsChanged(data)
        XCTAssertTrue(wallet.achievements.done.contains(.masterFlash))
        XCTAssertEqual(wallet.achievementProgress.first { $0.achievement == .purpleTouch }?.steps, 3)
    }
}
