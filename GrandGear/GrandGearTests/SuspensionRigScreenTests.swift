@testable import GrandGear
import GrandGearSim
import XCTest

final class SuspensionRigScreenTests: XCTestCase {
    private func game(_ language: String, car id: String = "kaze_sx2", seed: Int64 = 1, tier: PartTier = .common) throws -> SuspensionRigGame {
        let data = try GameData.load(preferredLanguages: [language])
        let car = try XCTUnwrap(data.cars.first { $0.config.id == id }).config
        return SuspensionRigGame(car: car, cfg: data.suspension, rig: data.rig, texts: data.texts, tier: tier, seed: seed)
    }

    private func settle(_ game: SuspensionRigGame) {
        var left = 100
        while game.animating && left > 0 {
            game.advance(0.1)
            left -= 1
        }
    }

    private func launch(_ game: SuspensionRigGame) {
        game.launch()
        settle(game)
    }

    private func peak(_ run: SuspensionRigRun, damper: Double? = nil, spring: Double? = nil) throws -> Double {
        var low = 0.0
        var high = 1.0
        for _ in 0..<200 {
            let a = low + (high - low) / 3
            let b = high - (high - low) / 3
            let sa = try run.share(spring: spring ?? a, damper: damper ?? a)
            let sb = try run.share(spring: spring ?? b, damper: damper ?? b)
            if sa < sb { low = a } else { high = b }
        }
        return (low + high) / 2
    }

    func testRussianLaunchShowsHintsThenLowestHeightBottomsOutAndTheLastLaunchLeavesOneBlindAdjustment() throws {
        let game = try game("ru")
        XCTAssertEqual(game.launchesText, "3 / 3")
        XCTAssertEqual(game.message, "Поставьте ползунки и нажмите ПРОБНЫЙ СТАРТ")
        XCTAssertEqual(game.clearanceText, "12 см")
        XCTAssertEqual(game.values[0], 0.5)
        XCTAssertEqual(game.values[1], 0.5)
        XCTAssertEqual(game.values[2], 0.4, accuracy: 1e-12)
        XCTAssertTrue(game.canLaunch)
        XCTAssertFalse(game.installMain)
        XCTAssertFalse(game.hasReading)
        XCTAssertEqual(game.pitch, 0)

        game.launch()
        XCTAssertTrue(game.animating)
        XCTAssertFalse(game.canLaunch)
        XCTAssertFalse(game.hasReading)
        XCTAssertEqual(game.message, "")
        game.set(0, 0.1)
        XCTAssertEqual(game.values[0], 0.5)
        game.advance(0.3)
        XCTAssertGreaterThan(game.pitch, 0)
        settle(game)
        XCTAssertTrue(game.hasReading)
        XCTAssertEqual(game.launchesText, "2 / 3")
        XCTAssertEqual(game.springWord, "мягче")
        XCTAssertEqual(game.damperWord, "сильнее")
        XCTAssertEqual(game.springHint, RigHint(size: .far, direction: -1))
        XCTAssertEqual(game.damperHint, RigHint(size: .far, direction: 1))
        XCTAssertFalse(game.bottomed)
        XCTAssertEqual(game.shareText, "16 %")
        XCTAssertEqual(game.timesText, "Полмили 22,23 с / миля 35,06 с")
        XCTAssertEqual(game.message, "Поправьте ползунки по подсказкам")
        XCTAssertEqual(game.swings, 4)
        XCTAssertLessThan(game.travel, 1)

        game.set(2, -3)
        XCTAssertEqual(game.clearanceText, "8 см")
        launch(game)
        XCTAssertTrue(game.bottomed)
        XCTAssertEqual(game.travel, SuspensionRigGame.restPart)
        XCTAssertEqual(game.message, "Пробой: поднимите машину или возьмите пружину жёстче")
        XCTAssertEqual(game.launchesText, "1 / 3")

        game.set(2, 0.4)
        launch(game)
        XCTAssertFalse(game.bottomed)
        XCTAssertEqual(game.launchesText, "0 / 3")
        XCTAssertEqual(game.message, "Стартов нет: последняя правка вслепую и УСТАНОВИТЬ")
        XCTAssertFalse(game.canLaunch)
        XCTAssertTrue(game.installMain)
        game.launch()
        XCTAssertFalse(game.animating)
        XCTAssertEqual(game.run.launches.count, 3)

        game.install()
        XCTAssertTrue(game.done)
        XCTAssertTrue(game.covered)
        XCTAssertFalse(game.kept)
        XCTAssertNil(game.problem)
        let installed = try XCTUnwrap(game.installed)
        XCTAssertEqual(installed.clearanceM, 0.12, accuracy: 1e-12)
        let rows = try XCTUnwrap(game.rows)
        XCTAssertEqual(rows.line, "Установлено: +1,6 % сцепления на старте")
        XCTAssertEqual(rows.sixty, "2,73 > 2,71 с")
        XCTAssertEqual(rows.half, "22,32 > 22,23 с")
        XCTAssertEqual(rows.mile, "35,15 > 35,06 с")
    }

    func testEnglishLaunchOnTheTargetIsOnPointAndAnInstallThatBottomsOutKeepsTheOldSetup() throws {
        let game = try game("en", tier: .rare)
        XCTAssertEqual(game.launchesText, "5 / 5")
        XCTAssertEqual(game.clearanceText, "12 cm")
        let probe = SuspensionRigRun(try GameData.load(preferredLanguages: ["en"]).rig, seed: 1, tier: .rare)
        let spring = try peak(probe, damper: 0.5)
        let damper = try peak(probe, spring: spring)
        game.set(0, spring)
        game.set(1, damper)
        launch(game)
        XCTAssertEqual(game.springWord, "on point")
        XCTAssertEqual(game.damperWord, "on point")
        XCTAssertEqual(game.swings, 2)
        XCTAssertEqual(game.shareText, "100 %")
        XCTAssertEqual(game.timesText, "Half mile 21.83 s / mile 34.65 s")
        XCTAssertEqual(game.message, "Adjust the sliders by the hints")

        game.set(0, 1)
        game.set(1, 0)
        launch(game)
        XCTAssertEqual(game.springWord, "softer")
        XCTAssertEqual(game.damperWord, "stronger")
        XCTAssertEqual(game.swings, 4)
        game.set(1, 1)
        launch(game)
        XCTAssertEqual(game.damperWord, "weaker")
        XCTAssertEqual(game.swings, 1)

        game.set(0, spring)
        game.set(1, damper)
        game.set(2, 0)
        game.install()
        XCTAssertTrue(game.kept)
        XCTAssertNil(game.installed)
        XCTAssertTrue(game.bottomed)
        XCTAssertEqual(game.shareText, "100 %")
        let rows = try XCTUnwrap(game.rows)
        XCTAssertEqual(rows.line, "Installed with bottoming out: grip drops off the line")
        XCTAssertEqual(rows.half, "22.32 > 22.75 s")
    }

    func testBackAsksFirstAndAPauseHoldsTheLaunchUntilTouched() throws {
        let game = try game("ru", car: "horizon_gtx")
        XCTAssertTrue(game.awd)
        game.back()
        XCTAssertTrue(game.leaving)
        XCTAssertTrue(game.covered)
        game.launch()
        XCTAssertFalse(game.animating)
        game.stay()
        XCTAssertFalse(game.covered)

        game.launch()
        let start = Date()
        game.frame(start)
        game.frame(start.addingTimeInterval(0.2))
        let pitch = game.pitch
        game.setActive(false)
        XCTAssertTrue(game.frozen)
        XCTAssertTrue(game.covered)
        game.frame(start.addingTimeInterval(0.4))
        XCTAssertEqual(game.pitch, pitch)
        game.setActive(true)
        game.touch()
        XCTAssertFalse(game.covered)
        game.frame(start.addingTimeInterval(0.5))
        game.frame(start.addingTimeInterval(0.6))
        XCTAssertNotEqual(game.pitch, pitch)
        settle(game)
        game.install()
        XCTAssertNotNil(game.rows)
        game.setActive(false)
        XCTAssertFalse(game.frozen)
    }

    func testTheShareColourFollowsTheRoundedPercentAndTheHintColourItsSize() {
        XCTAssertEqual(SuspensionRigGame.shareColor(0.294), Theme.tierCommon)
        XCTAssertEqual(SuspensionRigGame.shareColor(0.295), Theme.tierRare)
        XCTAssertEqual(SuspensionRigGame.shareColor(0.4949), Theme.tierRare)
        XCTAssertEqual(SuspensionRigGame.shareColor(0.495), Theme.tierEpic)
        XCTAssertEqual(SuspensionRigGame.hintColor(RigHint(size: .onPoint, direction: 0)), Theme.accent)
        XCTAssertEqual(SuspensionRigGame.hintColor(RigHint(size: .near, direction: 1)), Theme.stateEdge)
        XCTAssertEqual(SuspensionRigGame.hintColor(RigHint(size: .far, direction: -1)), Theme.accent2)
    }
}
