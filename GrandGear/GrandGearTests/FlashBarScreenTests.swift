@testable import GrandGear
import GrandGearSim
import XCTest

final class FlashBarScreenTests: XCTestCase {
    private func game(
        _ language: String, car id: String = "kaze_sx2", seed: Int64 = 1, tier: PartTier = .common, current: Double = 0.0, hits: [FlashZone] = []
    ) throws -> FlashBarGame {
        let data = try GameData.load(preferredLanguages: [language])
        let car = try XCTUnwrap(data.cars.first { $0.config.id == id }).config
        return try FlashBarGame(
            car: car, bar: data.flashBar, tune: data.tune, suspension: data.suspension, texts: data.texts, tier: tier, current: current, seed: seed, hits: hits
        )
    }

    private func step(_ game: FlashBarGame, _ count: Int = 1) {
        for _ in 0..<count { game.advance(Sim.dt) }
    }

    private func hit(_ game: FlashBarGame, _ zone: FlashZone) {
        var left = 100_000
        while game.run.zone != zone && left > 0 {
            step(game)
            left -= 1
        }
        game.press()
        step(game)
    }

    func testRussianBlueHitFlashesThirtyPercentAndShowsTheGainOfTheKotlinModel() throws {
        let game = try game("ru")
        XCTAssertEqual(game.texts.get("grand_gear_flash_title"), "Прошивка ЭБУ: Новичок")
        XCTAssertEqual(game.texts.get("grand_gear_flash_hint"), "Нажмите ПРОШИТЬ, когда указатель в синем или сиреневом секторе.")
        XCTAssertEqual(game.legend, ["КРАСНЫЙ: коннектор сгорит", "СЕРЫЙ: минус попытка", "СИНИЙ: 30 %", "СИРЕНЕВЫЙ: 50 %"])
        XCTAssertEqual(game.attemptsText, "Осталось попыток: 2")
        XCTAssertEqual(game.moveText, "Сиреневый сектор меняет место раз в 3 пробега.")
        XCTAssertEqual([game.blueTick, game.purpleTick], ["30 %", "50 %"])
        XCTAssertEqual(game.cursorText, "1 / 24")
        XCTAssertFalse(game.covered)
        XCTAssertFalse(game.greyHit)
        hit(game, .blue)
        XCTAssertEqual(game.run.steps, 27)
        XCTAssertEqual(game.run.outcome, .blue)
        XCTAssertTrue(game.covered)
        XCTAssertEqual(game.outcomeText, "Синий сектор: прошивка на 30 % потенциала.")
        XCTAssertFalse(game.kept)
        XCTAssertNil(game.problem)
        let rows = try XCTUnwrap(game.rows)
        XCTAssertEqual(rows.torque, "352 > 361 Нм (+9)")
        XCTAssertEqual(rows.power, "240 > 247 л.с. (+7)")
        XCTAssertEqual(rows.half, "22,32 > 22,20 с (-0,12)")
        let gain = try XCTUnwrap(game.gain)
        XCTAssertEqual(gain.share, 0.3)
        let data = try GameData.load(preferredLanguages: ["ru"])
        XCTAssertEqual(gain.maps, try TuneCheck.withTune(game.car, data.tune, try TuneCheck.shareTune(game.car, data.tune, share: 0.3)).ecu)
        XCTAssertNotEqual(gain.maps, .neutral)
    }

    func testEnglishPurpleHitFlashesHalfAndTheCurveLiesAboveTheFactoryOne() throws {
        let game = try game("en", seed: 5)
        XCTAssertEqual(game.legend, ["RED: connector burns", "GREY: lose an attempt", "BLUE: 30 %", "PURPLE: 50 %"])
        XCTAssertEqual(game.attemptsText, "Attempts left: 2")
        XCTAssertEqual(game.moveText, "The purple sector moves every 3 passes.")
        hit(game, .purple)
        XCTAssertEqual(game.run.steps, 71)
        XCTAssertEqual(game.run.outcome, .purple)
        XCTAssertEqual(game.outcomeText, "Purple sector: flashed at 50 % of the potential.")
        let rows = try XCTUnwrap(game.rows)
        XCTAssertEqual(rows.torque, "352 > 368 Nm (+16)")
        XCTAssertEqual(rows.power, "240 > 252 hp (+12)")
        XCTAssertEqual(rows.half, "22.32 > 22.12 s (-0.20)")
        XCTAssertEqual(game.gain?.share, 0.5)
        XCTAssertEqual(game.curve.count, 64)
        XCTAssertEqual(game.curve.last?.x, 1.0)
        XCTAssertTrue(game.curve.allSatisfy { $0.was > 0 && $0.was <= $0.now && $0.now < 1 })
        XCTAssertTrue(game.curve.contains { $0.now > $0.was })
        XCTAssertEqual(game.lit, game.run.sector)
        for _ in 0..<6 { game.advance(0.1) }
        XCTAssertNil(game.lit)
    }

    func testARedHitBurnsTheConnectorAndLeavesNothingToFlash() throws {
        let game = try game("ru", seed: 9)
        game.press()
        step(game)
        XCTAssertEqual(game.run.outcome, .burned)
        XCTAssertEqual(game.outcomeText, "Красный сектор: коннектор сгорел. Карта ЭБУ не изменилась.")
        XCTAssertNil(game.gain)
        XCTAssertNil(game.rows)
        XCTAssertTrue(game.curve.isEmpty)
        XCTAssertEqual(game.run.lastPress, .red)
    }

    func testTwoGreyHitsSpendBothAttemptsAndChangeNothing() throws {
        let game = try game("en", seed: 3)
        hit(game, .grey)
        XCTAssertFalse(game.run.finished)
        XCTAssertFalse(game.covered)
        XCTAssertTrue(game.greyHit)
        XCTAssertEqual(game.attemptsText, "Attempts left: 1")
        XCTAssertEqual(game.texts.get("grand_gear_flash_grey_hit"), "Grey sector: an attempt is spent.")
        hit(game, .grey)
        XCTAssertEqual(game.run.outcome, .nothing)
        XCTAssertEqual(game.outcomeText, "No attempts left: nothing changed. The connector is spent.")
        XCTAssertFalse(game.greyHit)
        XCTAssertNil(game.gain)
    }

    func testAWeakerOrEqualFlashKeepsTheMapOnTheCarAndABetterOneReplacesIt() throws {
        let weaker = try game("ru", current: 0.5)
        hit(weaker, .blue)
        XCTAssertTrue(weaker.kept)
        XCTAssertNil(weaker.gain)
        XCTAssertNil(weaker.rows)
        XCTAssertEqual(weaker.texts.get("grand_gear_flash_result_kept"), "На машине уже стоит карта лучше: она осталась.")
        let equal = try game("ru", current: 0.3)
        hit(equal, .blue)
        XCTAssertTrue(equal.kept)
        XCTAssertNil(equal.gain)
        let better = try game("ru", current: 0.3)
        hit(better, .purple)
        XCTAssertFalse(better.kept)
        XCTAssertEqual(better.gain?.share, 0.5)
    }

    func testThePressTakesTheSectorUnderThePointerOnThatStepLikeAReplayOfTheModel() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        for (seed, at) in [(1, 0), (1, 50), (2, 131), (3, 132), (5, 400), (77, 1000), (-1, 263)] as [(Int64, Int)] {
            let game = try game("en", seed: seed)
            step(game, at)
            XCTAssertEqual(game.run.steps, at)
            game.press()
            step(game, 3)
            let replay = try FlashBarRun.replay(data.flashBar, seed: seed, presses: [at], maxSteps: at + 3)
            XCTAssertEqual(game.run.outcome, replay.outcome, "seed \(seed) step \(at)")
            XCTAssertEqual(game.run.lastPress, replay.lastPress, "seed \(seed) step \(at)")
            XCTAssertEqual(game.run.steps, replay.steps, "seed \(seed) step \(at)")
            XCTAssertEqual(game.run.attemptsLeft, replay.attemptsLeft, "seed \(seed) step \(at)")
        }
    }

    func testThePointerStandsWhileTheAppIsAwayUntilATouchAndWhileTheLeaveQuestionIsOpen() throws {
        let game = try game("ru")
        step(game, 10)
        game.setActive(false)
        XCTAssertTrue(game.frozen)
        XCTAssertTrue(game.paused)
        XCTAssertTrue(game.covered)
        game.setActive(true)
        XCTAssertTrue(game.frozen)
        game.press()
        step(game, 30)
        XCTAssertEqual(game.run.steps, 10)
        game.touch()
        XCTAssertFalse(game.frozen)
        step(game, 5)
        XCTAssertEqual(game.run.steps, 15)
        XCTAssertNil(game.run.lastPress)

        game.back()
        XCTAssertTrue(game.leaving)
        XCTAssertEqual(game.texts.get("grand_gear_flash_leave_text"), "Коннектор уже потрачен: карта ЭБУ не изменится.")
        game.press()
        step(game, 30)
        XCTAssertEqual(game.run.steps, 15)
        game.setActive(false)
        XCTAssertFalse(game.frozen)
        game.setActive(true)
        game.stay()
        step(game, 5)
        XCTAssertEqual(game.run.steps, 20)
        XCTAssertNil(game.run.lastPress)

        game.press()
        game.setActive(false)
        game.setActive(true)
        game.touch()
        step(game, 5)
        XCTAssertNil(game.run.lastPress)

        hit(game, .red)
        XCTAssertTrue(game.run.finished)
        game.setActive(false)
        XCTAssertFalse(game.frozen)
        game.back()
        XCTAssertFalse(game.leaving)
    }

    func testALongFrameIsCutToATenthOfASecond() throws {
        let game = try game("en")
        game.advance(5.0)
        XCTAssertEqual(game.run.steps, 12)
        game.advance(-1.0)
        XCTAssertEqual(game.run.steps, 12)
    }

    func testARarePartRunsTheWiderBarAndAnEpicOneShowsTwoPurpleSectors() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let rare = try game("en", seed: 4, tier: .rare)
        XCTAssertEqual(rare.run.tier, .rare)
        XCTAssertEqual((0..<24).filter { rare.run.zoneAt($0) == .blue }.count, 8 - (data.flashBar.rareLayout[rare.run.purpleSector] == .blue ? 1 : 0))
        let epic = try game("en", seed: 4, tier: .epic)
        XCTAssertEqual((0..<24).filter { epic.run.zoneAt($0) == .purple }.count, 2)
    }

    func testAScriptedPressWaitsForTheNamedZoneSoThatScreenPassesAreRepeatable() throws {
        XCTAssertEqual("GBxP".compactMap { FlashBarGame.letters[$0] }, [.grey, .blue, .purple])
        let game = try game("en", seed: 77, hits: [.grey, .purple])
        game.press()
        step(game, 1)
        XCTAssertNil(game.run.lastPress)
        var left = 10_000
        while game.run.lastPress == nil && left > 0 {
            step(game)
            left -= 1
        }
        XCTAssertEqual(game.run.lastPress, .grey)
        XCTAssertEqual(game.run.attemptsLeft, 1)
        let after = game.run.steps
        step(game, 300)
        XCTAssertEqual(game.run.steps, after + 300)
        XCTAssertEqual(game.run.lastPress, .grey)
        game.press()
        while !game.run.finished && left > 0 {
            step(game)
            left -= 1
        }
        XCTAssertEqual(game.run.outcome, .purple)
    }

    func testEveryCarGetsAMapThatDoesNotKnockAndABetterHalfMile() throws {
        for id in GameData.carIds {
            let game = try game("en", car: id, seed: 5)
            hit(game, .purple)
            let gain = try XCTUnwrap(game.gain, id)
            var tuned = game.car
            tuned.ecu = gain.maps
            let data = try GameData.load(preferredLanguages: ["en"])
            let was = try XCTUnwrap(try simulate(game.car, RaceInput(), distanceM: Sim.halfMileM, suspension: data.suspension).timeFinish)
            let now = try simulate(tuned, RaceInput(), distanceM: Sim.halfMileM, suspension: data.suspension)
            XCTAssertFalse(now.detonation, id)
            XCTAssertLessThan(try XCTUnwrap(now.timeFinish), was, id)
        }
    }

    func testNoviceIsClosedOnceTheShownShareRoundsToThePurpleShare() {
        XCTAssertTrue(FlashBarGame.noviceUseful(current: 0.0, purple: 0.5))
        XCTAssertTrue(FlashBarGame.noviceUseful(current: 0.494, purple: 0.5))
        XCTAssertFalse(FlashBarGame.noviceUseful(current: 0.4999, purple: 0.5))
        XCTAssertFalse(FlashBarGame.noviceUseful(current: 0.5, purple: 0.5))
        XCTAssertFalse(FlashBarGame.noviceUseful(current: 0.8, purple: 0.5))
    }

    func testTheWalletSpendsTheLowestTierItNamedBeforeTheGameWasBuilt() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let world = TestWorld()
        let wallet = world.wallet(data)
        let car = try XCTUnwrap(wallet.economy.snapshot().owned.first)
        XCTAssertNil(wallet.lowestTier("ecu_connector"))
        XCTAssertTrue(wallet.economy.addPart("t-rare", "ecu_connector", .rare))
        XCTAssertTrue(wallet.economy.addPart("t-epic", "ecu_connector", .epic))
        XCTAssertEqual(wallet.lowestTier("ecu_connector"), .rare)
        guard case .spent(let left, let tier) = wallet.spend(carId: car, partId: "ecu_connector", tier: .rare) else { return XCTFail() }
        XCTAssertEqual(left, 1)
        XCTAssertEqual(tier, .rare)
        XCTAssertEqual(wallet.lowestTier("ecu_connector"), .epic)
    }
}
