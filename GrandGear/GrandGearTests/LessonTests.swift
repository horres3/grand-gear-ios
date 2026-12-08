@testable import GrandGear
import Combine
import GrandGearSim
import XCTest

final class LessonTests: XCTestCase {
    func testTheGearboxPracticeStopsAfterOnePressAndBuildsNoResult() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let game = try GearboxRunGame(
            car: data.car, cfg: data.gearbox, suspension: data.suspension, texts: data.texts, tier: .common, current: 0, seed: 3, hits: [.blue], practice: true
        )
        XCTAssertEqual(game.point?.target, "gearboxButton")
        XCTAssertEqual(game.point?.mode, .hint)
        XCTAssertEqual(game.point?.skip, false)
        game.press()
        game.press()
        var left = 100_000
        while !game.practiced && left > 0 {
            game.advance(Sim.dt)
            left -= 1
        }
        XCTAssertTrue(game.practiced)
        XCTAssertTrue(game.covered)
        XCTAssertNil(game.point)
        XCTAssertEqual(game.run.lastPress, .blue)
        XCTAssertEqual(game.practiceText, data.texts.get("grand_gear_coach_practice_blue"))
        XCTAssertNil(game.gain)
        XCTAssertEqual(game.outcomeText, "")
        XCTAssertEqual(GearboxRunGame.practiceLine(data.texts, nil), data.texts.get("grand_gear_coach_practice_red"))
        XCTAssertEqual(GearboxRunGame.practiceLine(data.texts, .grey), data.texts.get("grand_gear_coach_practice_grey"))
    }

    func testTheRigPracticeAllowsOneLaunchAndReadsTheHints() throws {
        let data = try GameData.load(preferredLanguages: ["ru"])
        let game = SuspensionRigGame(car: data.car, cfg: data.suspension, rig: data.rig, texts: data.texts, tier: .common, seed: 1, practice: true)
        XCTAssertEqual(game.point?.target, "rigLaunch")
        XCTAssertEqual(game.point?.text(data.texts), data.texts.format("grand_gear_coach_rig_practice", data.texts.get("grand_gear_rig_button_launch")))
        game.launch()
        XCTAssertNil(game.point)
        var left = 100
        while game.animating && left > 0 {
            game.advance(0.1)
            left -= 1
        }
        XCTAssertTrue(game.practiced)
        XCTAssertTrue(game.covered)
        XCTAssertFalse(game.canLaunch)
        XCTAssertEqual(game.practiceText, data.texts.format("grand_gear_coach_rig_reading", game.springWord, game.damperWord))
        XCTAssertNil(game.installed)
    }

    func testTheLessonsAndOneTimeLinesWaitForTheTold() {
        for mark in [OnboardingMark.gearboxLesson, .rigLesson, .boxLine, .stockLine, .mergeLine] {
            XCTAssertTrue(ChapterGuide.lessonDue(.told, mark))
            XCTAssertFalse(ChapterGuide.lessonDue(.told.mark(mark), mark))
            XCTAssertFalse(ChapterGuide.lessonDue(.start, mark))
            XCTAssertFalse(ChapterGuide.lessonDue(nil, mark))
        }
        XCTAssertEqual(CoachScene.box.lines.map(\.key), ["grand_gear_coach_box_first"])
        XCTAssertEqual(CoachScene.stock.lines.map(\.key), ["grand_gear_coach_stock_first"])
        XCTAssertEqual(CoachScene.merge.lines.map(\.key), ["grand_gear_coach_merge_first"])
    }

    func testMarkingALineRedrawsTheScreenThatShowsIt() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let wallet = TestWorld().wallet(data)
        var changes = 0
        let watch = wallet.objectWillChange.sink { changes += 1 }
        wallet.onboardingSeen { $0.mark(.mergeLine) }
        XCTAssertEqual(changes, 1)
        XCTAssertFalse(ChapterGuide.lessonDue(wallet.onboarding, .mergeLine))
        wallet.onboardingSeen { $0.mark(.mergeLine) }
        XCTAssertEqual(changes, 1)
        watch.cancel()
    }

    func testABottomedPracticeLaunchStillEndsThePractice() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let game = SuspensionRigGame(car: data.car, cfg: data.suspension, rig: data.rig, texts: data.texts, tier: .common, seed: 1, practice: true)
        game.set(2, -3)
        game.launch()
        var left = 100
        while game.animating && left > 0 {
            game.advance(0.1)
            left -= 1
        }
        XCTAssertTrue(game.bottomed)
        XCTAssertTrue(game.practiced)
        XCTAssertNil(game.rows)
        XCTAssertFalse(game.canLaunch)
        XCTAssertEqual(game.practiceText, data.texts.format("grand_gear_coach_rig_reading", game.springWord, game.damperWord))
    }
}
