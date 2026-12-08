@testable import GrandGear
import GrandGearSim
import XCTest

final class PrologueTests: XCTestCase {
    private func walk(_ events: PrologueEvent...) -> Onboarding {
        events.reduce(Onboarding.start) { $0.on($1) }
    }

    func testANewPlayerWalksThePrologueInOrder() {
        let path: [(PrologueEvent, PrologueStep)] = [
            (.sceneDone, .race), (.raceLost, .plan), (.sceneDone, .buy), (.connectorReady, .flash), (.flashDone, .dyno), (.dynoDone, .rematch), (.raceWon, .done),
        ]
        var state = Onboarding.start
        XCTAssertTrue(state.inPrologue)
        for (event, step) in path {
            state = state.on(event)
            XCTAssertEqual(state.step, step, "\(event)")
        }
        XCTAssertFalse(state.inPrologue)
    }

    func testAnEventForAnotherStepChangesNothing() {
        for step in PrologueStep.allCases {
            let state = Onboarding(step: step)
            let moving = Set(PrologueEvent.allCases.filter { state.on($0).step != step })
            let expected: Set<PrologueEvent>
            switch step {
            case .keys, .plan: expected = [.sceneDone, .skip]
            case .race: expected = [.raceLost, .raceWon, .skip]
            case .buy: expected = [.connectorReady, .skip]
            case .flash: expected = [.flashDone, .skip]
            case .dyno: expected = [.dynoDone, .skip]
            case .rematch: expected = [.raceWon, .skip]
            case .done: expected = []
            }
            XCTAssertEqual(moving, expected, "\(step)")
        }
    }

    func testALostRematchIsTriedAgainAndAWonFirstRaceEndsThePrologue() {
        let rematch = walk(.sceneDone, .raceLost, .sceneDone, .connectorReady, .flashDone, .dynoDone)
        XCTAssertEqual(rematch.on(.raceLost).step, .rematch)
        XCTAssertEqual(walk(.sceneDone, .raceWon).step, .done)
    }

    func testSkippingEndsThePrologueButKeepsTheMarks() {
        let skipped = walk(.sceneDone, .raceLost).mark(.boxLine).on(.skip)
        XCTAssertEqual(skipped.step, .done)
        XCTAssertTrue(skipped.seen(.boxLine))
        XCTAssertFalse(skipped.seen(.gearGift))
    }

    func testTheProloguePartsGrowFromOneToFive() {
        let parts = PrologueStep.allCases.map(PrologueGuide.part)
        XCTAssertEqual(parts.first, 1)
        XCTAssertEqual(parts.last, PrologueGuide.parts)
        XCTAssertEqual(parts, parts.sorted())
    }

    func testEveryStepAfterTheKeysPointsTheHubSomewhere() {
        for step in PrologueStep.allCases {
            XCTAssertEqual(PrologueGuide.hub(step) == nil, step == .keys || step == .done, "\(step)")
        }
        XCTAssertEqual(PrologueGuide.hub(.race)?.target, .track)
        XCTAssertEqual(PrologueGuide.hub(.rematch)?.target, .track)
        for step in [PrologueStep.plan, .buy, .flash, .dyno] { XCTAssertEqual(PrologueGuide.hub(step)?.target, .garage, "\(step)") }
    }

    func testTheGarageLeadsFromTheConnectorToTheRematch() {
        XCTAssertEqual(PrologueGuide.garageScene(.plan), .plan)
        XCTAssertNil(PrologueGuide.garageScene(.buy))
        XCTAssertEqual(PrologueGuide.garage(.buy, .street, haveConnector: false)?.target, .connector)
        XCTAssertEqual(PrologueGuide.garage(.buy, .buyDialog, haveConnector: false)?.target, .dialog)
        XCTAssertEqual(PrologueGuide.garage(.flash, .street, haveConnector: true)?.target, .connector)
        XCTAssertEqual(PrologueGuide.garage(.flash, .street, haveConnector: true)?.line, "flash_card")
        XCTAssertEqual(PrologueGuide.garage(.flash, .street, haveConnector: false)?.line, "buy")
        XCTAssertEqual(PrologueGuide.garage(.flash, .ecuDialog, haveConnector: true)?.target, .novice)
        XCTAssertEqual(PrologueGuide.garage(.dyno, .street, haveConnector: false)?.target, .dyno)
        XCTAssertEqual(PrologueGuide.garage(.rematch, .street, haveConnector: false)?.target, .back)
        for step in PrologueStep.allCases { XCTAssertNil(PrologueGuide.garage(step, .otherDialog, haveConnector: true), "\(step)") }
        XCTAssertNil(PrologueGuide.garage(.done, .street, haveConnector: true))
    }

    func testAConnectorLostBeforeTheFlashMovesTheStepOnOnlyWhenNoneCanBeBought() {
        XCTAssertTrue(PrologueGuide.connectorLost(.flash, haveConnector: false, canAfford: false))
        XCTAssertFalse(PrologueGuide.connectorLost(.flash, haveConnector: false, canAfford: true))
        XCTAssertFalse(PrologueGuide.connectorLost(.flash, haveConnector: true, canAfford: false))
        XCTAssertFalse(PrologueGuide.connectorLost(.buy, haveConnector: false, canAfford: false))
        XCTAssertFalse(PrologueGuide.connectorLost(.dyno, haveConnector: false, canAfford: false))
    }

    func testOnlyTheRaceAndTheRematchAreLessonRaces() {
        XCTAssertEqual(PrologueStep.allCases.filter(PrologueGuide.lessonRace), [.race, .rematch])
    }

    func testTheRematchStopsOnceOnTheFirstGearAtTheShiftLight() {
        let light = 6600.0
        XCTAssertTrue(PrologueGuide.pauseForShift(.rematch, alreadyPaused: false, gear: 0, rpm: light, shiftLightRpm: light))
        XCTAssertFalse(PrologueGuide.pauseForShift(.rematch, alreadyPaused: false, gear: 0, rpm: light - 1, shiftLightRpm: light))
        XCTAssertFalse(PrologueGuide.pauseForShift(.rematch, alreadyPaused: true, gear: 0, rpm: light, shiftLightRpm: light))
        XCTAssertFalse(PrologueGuide.pauseForShift(.rematch, alreadyPaused: false, gear: 1, rpm: light, shiftLightRpm: light))
        XCTAssertFalse(PrologueGuide.pauseForShift(.race, alreadyPaused: false, gear: 0, rpm: light, shiftLightRpm: light))
        XCTAssertFalse(PrologueGuide.pauseForShift(nil, alreadyPaused: false, gear: 0, rpm: light, shiftLightRpm: light))
    }

    func testTheGapIsTheTimeDifferenceAtTheFinishSpeed() {
        XCTAssertEqual(PrologueGuide.gapMeters(playerTime: 22.32, opponentTime: 22.24, finishSpeedMs: 56.25), 4.5, accuracy: 1e-9)
        XCTAssertEqual(PrologueGuide.gapMeters(playerTime: 22.24, opponentTime: 22.32, finishSpeedMs: 56.25), 4.5, accuracy: 1e-9)
    }

    func testNoSceneHasMoreThanTwoLinesOfOneSpeakerInARow() {
        for scene in CoachScene.allCases {
            XCTAssertFalse(scene.lines.isEmpty, "\(scene)")
            var run = 0
            var last: CoachSpeaker?
            for say in scene.lines {
                run = say.speaker == last ? run + 1 : 1
                last = say.speaker
                XCTAssertLessThanOrEqual(run, 2, "\(scene)")
            }
        }
    }

    func testEveryPrologueLineHasItsText() throws {
        let texts = try GameData.load(preferredLanguages: ["en"]).texts
        let lines = ["hub_track", "hub_garage", "hub_back", "hub_rematch", "buy", "flash_novice", "flash_card", "garage_dyno", "garage_rematch", "race_start", "rematch_start", "rematch_pause", "race_lost", "rematch_lost", "practice", "practice_blue", "practice_purple", "flash_gain", "flash_nothing", "flash_burned", "dyno_run", "dyno_gain", "dyno_flat", "says", "prologue"]
        for line in lines { XCTAssertNotEqual(texts.get("grand_gear_coach_\(line)"), "grand_gear_coach_\(line)", line) }
    }

    func testANewGameStartsTheKeysAndTheFirstRaceMovesThePrologue() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let world = TestWorld()
        let wallet = world.wallet(data, newGame: .start)
        XCTAssertEqual(wallet.prologueStep, .keys)
        wallet.onboardingEvent(.sceneDone)
        XCTAssertEqual(world.wallet(data).prologueStep, .race)
        let time = try data.rivals.time(0)
        _ = try wallet.finishDuel(0, playerTime: time + 0.5, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        XCTAssertEqual(wallet.prologueStep, .plan)
        wallet.onboardingEvent(.skip)
        XCTAssertNil(wallet.prologueStep)
        XCTAssertEqual(world.wallet(data).onboarding?.step, .done)
    }

    private func lessonRace(_ data: GameData, _ wallet: Wallet, carId: String, lesson: PrologueStep) throws -> RaceGame {
        var chosen = data
        chosen.carIndex = try XCTUnwrap(GameData.carIds.firstIndex(of: carId))
        let config = wallet.campaign.config
        let duel = Duel(
            race: 0, opponent: try data.rivals.opponent(0), opponentTime: try data.rivals.time(0), art: data.rivals.arts[0],
            name: CampaignTexts.king(data.texts, config.races[0].id), manualOnly: false
        )
        let game = try RaceGame(data: chosen, wallet: wallet, distanceM: config.races[0].distance.meters, duel: duel, lesson: lesson)
        game.finish(try simulate(chosen.car, RaceInput(), distanceM: config.races[0].distance.meters), frames: "")
        return game
    }

    func testTheFirstLessonRaceIsLostByMetersAndLeadsToTheGarage() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let wallet = TestWorld().wallet(data, newGame: .start)
        wallet.onboardingEvent(.sceneDone)
        let game = try lessonRace(data, wallet, carId: "kaze_sx2", lesson: .race)
        XCTAssertFalse(game.gearsShown)
        XCTAssertFalse(game.autoShown)
        XCTAssertTrue(game.garageNext)
        XCTAssertNil(game.coach)
        XCTAssertTrue(game.hintLine.hasPrefix("RAY"), game.hintLine)
        XCTAssertTrue(game.hintLine.contains(" m"), game.hintLine)
        XCTAssertEqual(wallet.prologueStep, .plan)
    }

    func testALostRematchStaysAndAWonRematchEndsThePrologueWithTheWinScene() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let wallet = TestWorld().wallet(data, newGame: .start)
        for event in [PrologueEvent.sceneDone, .raceLost, .sceneDone, .connectorReady, .flashDone, .dynoDone] { wallet.onboardingEvent(event) }
        XCTAssertEqual(wallet.prologueStep, .rematch)
        XCTAssertFalse(RaceGame.autoShift(duel: nil, lesson: .rematch))
        let lost = try lessonRace(data, wallet, carId: "kaze_sx2", lesson: .rematch)
        XCTAssertTrue(lost.gearsShown)
        XCTAssertFalse(lost.garageNext)
        XCTAssertEqual(lost.hintLine, data.texts.format("grand_gear_coach_says", "RAY", data.texts.get("grand_gear_coach_rematch_lost")))
        XCTAssertEqual(wallet.prologueStep, .rematch)
        let won = try lessonRace(data, wallet, carId: "vanguard_v8", lesson: .rematch)
        XCTAssertEqual(won.coach?.scene, .win)
        XCTAssertEqual(won.coach?.prologuePart, PrologueGuide.parts)
        XCTAssertEqual(won.hintLine, "")
        XCTAssertNil(wallet.prologueStep)
        XCTAssertEqual(wallet.onboarding?.step, .done)
    }

    func testOnlyUpReleasesTheRematchPause() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let runner = try RaceRunner(car: data.car, distanceM: Sim.halfMileM, autoShift: false, suspension: data.suspension, lesson: .rematch)
        var frames = 0
        while !runner.holding, frames < 2000 {
            runner.advance(delta: 1.0 / 60, gas: true)
            frames += 1
        }
        XCTAssertTrue(runner.holding)
        XCTAssertEqual(runner.race.gear, 0)
        runner.shift(-1)
        runner.advance(delta: 1.0 / 60, gas: true)
        XCTAssertTrue(runner.holding)
        runner.shift(1)
        runner.advance(delta: 1.0 / 60, gas: true)
        XCTAssertFalse(runner.holding)
        for _ in 0..<600 { runner.advance(delta: 1.0 / 60, gas: true) }
        XCTAssertFalse(runner.holding)
        XCTAssertGreaterThan(runner.race.gear, 0)
    }
}
