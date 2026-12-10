import XCTest

final class CoachLessonsUITests: XCTestCase {
    private static let ru = [
        "box": "Сюда приходят боксы: бронзовый за первый заезд дня. Каждый открывается по таймеру, шансы показаны тут же.",
        "stock": "Это склад. Детали из боксов сливай здесь: у редких зона шире.",
        "merge": "Жми СТАРТ, потом СТОП, пока указатель в зелёной зоне. Проход один: промах отложит слияние.",
        "title": "ПРИСТРЕЛКА",
        "gearbox": "Это пристрелка: шестерня цела. Жми, когда стрелка в синей зоне. Красная значит отсечка.",
        "blue": "Синее: по-настоящему это была бы прибавка.",
        "zones": "Синее: по-настоящему это была бы прибавка.|Сиреневое: лучше не бывает.|Красное: по-настоящему деталь бы сгорела.|Серое: мимо, но была бы ещё попытка.",
        "readingStart": "Стенд подсказал: пружина ",
        "gearboxDone": "Это была пристрелка: шестерня цела. Теперь обкатка по-настоящему.",
        "gearboxGo": "ОБКАТЫВАТЬ",
        "gearboxTitle": "ОБКАТКА КОРОБКИ: Kaze SX-2",
        "rig": "Пристрелка: пружина цела. Двигай пружину и амортизатор и жми «ПРОБНЫЙ СТАРТ»: стенд подскажет, куда крутить.",
        "reading": "Стенд подсказал: пружина мягче, амортизатор сильнее.",
        "rigDone": "Крути по подсказкам над ползунками. Теперь по-настоящему, с пружиной.",
        "rigGo": "НАСТРАИВАТЬ",
        "rigTitle": "СТЕНД ПОДВЕСКИ: Kaze SX-2",
        "skip": "ПРОПУСТИТЬ УРОК",
        "ray": "РЭЙ: ",
        "stock1": "В наличии: ",
    ]
    private static let en = [
        "box": "Boxes come here: a bronze one for the first race of the day. Each opens on a timer, the odds are shown right here.",
        "stock": "This is your stock. Merge box parts here: rare ones have a wider zone.",
        "merge": "Press START, then STOP while the pointer is in the green zone. One pass only: a miss puts the merge off.",
        "title": "PRACTICE SHOT",
        "gearbox": "This is a practice shot: the gear is safe. Press when the needle is in the blue zone. Red means the limiter.",
        "blue": "Blue: for real, that would be a gain.",
        "zones": "Blue: for real, that would be a gain.|Purple: it doesn't get better than that.|Red: for real, the part would have burned.|Grey: a miss, but you'd get another try.",
        "readingStart": "The rig says: spring ",
        "gearboxDone": "That was a practice shot: the gear is safe. Now the run-in for real.",
        "gearboxGo": "RUN IT IN",
        "gearboxTitle": "GEARBOX RUN-IN: Kaze SX-2",
        "rig": "Practice: the spring is safe. Move the spring and the damper, then press TEST LAUNCH: the rig shows which way to turn.",
        "reading": "The rig says: spring softer, damper stronger.",
        "rigDone": "Follow the hints above the sliders. Now for real, with the spring.",
        "rigGo": "SET IT UP",
        "rigTitle": "SUSPENSION RIG: Kaze SX-2",
        "skip": "SKIP THE LESSON",
        "ray": "RAY: ",
        "stock1": "In stock: ",
    ]

    private let release = ProcessInfo.processInfo.environment["GG_RELEASE_APP"] == "1"

    override func setUp() {
        continueAfterFailure = false
    }

    private func save(marks: [String] = [], gears: Int = 5) -> String {
        let seen = marks.map { "\"\($0)\"" }.joined(separator: ",")
        return "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":500,\"parts\":{\"final_drive_gear\":[\(gears),0,0],\"suspension_spring\":[2,0,0]},"
            + "\"shards\":{},\"consumables\":{},\"owned\":[\"kaze_sx2\"],\"seed\":\"7\",\"dailyClaims\":5,"
            + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
            + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{},\"onboarding\":{\"step\":\"done\",\"marks\":[\(seen)]}}"
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    private func ray(_ app: XCUIApplication, _ text: String?, _ shot: String) {
        XCTAssertTrue(any(app, "coachText").waitForExistence(timeout: 5))
        XCTAssertEqual(any(app, "coachText").label, text)
        Thread.sleep(forTimeInterval: 0.4)
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["coachNext"].tap()
        XCTAssertFalse(any(app, "coachText").waitForExistence(timeout: 1))
    }

    private func lines(_ app: XCUIApplication, _ t: [String: String], _ language: String) {
        app.buttons["rewards"].tap()
        ray(app, t["box"], "\(language)-lesson-0-box")
        app.buttons["rewardsBack"].tap()
        app.buttons["garage"].tap()
        app.buttons["stock"].tap()
        ray(app, t["stock"], "\(language)-lesson-1-stock")
        app.buttons["chip10"].tap()
        XCTAssertTrue(app.staticTexts["mergeGoal"].waitForExistence(timeout: 5))
        ray(app, t["merge"], "\(language)-lesson-2-merge")
        app.buttons["mergeBack"].tap()
        app.buttons["stockBack"].tap()
        XCTAssertTrue(app.buttons["part1"].waitForExistence(timeout: 5))
    }

    private func enter(_ app: XCUIApplication, _ part: Int, _ title: String) {
        app.buttons["part\(part)"].tap()
        app.buttons["enterConfirm"].tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
    }

    private func practiced(_ app: XCUIApplication, _ text: String?, _ done: String?, _ go: String?, _ shot: String, release allowed: (String) -> Bool) {
        XCTAssertTrue(app.buttons["practiceGo"].waitForExistence(timeout: 10))
        let said = label(app, "practiceText")
        if release { XCTAssertTrue(allowed(said), said) } else { XCTAssertEqual(said, text) }
        XCTAssertEqual(label(app, "practiceDone"), done)
        XCTAssertEqual(app.buttons["practiceGo"].label, go)
        XCTAssertFalse(app.buttons["skipLesson"].exists)
        Thread.sleep(forTimeInterval: 0.4)
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["practiceGo"].tap()
    }

    private func gearboxPractice(_ app: XCUIApplication, _ t: [String: String], _ language: String) {
        enter(app, 1, "gearboxTitle")
        XCTAssertEqual(label(app, "gearboxTitle"), t["title"])
        XCTAssertEqual(any(app, "coachHint").label, t["gearbox"])
        XCTAssertEqual(app.buttons["skipLesson"].label, t["skip"])
        keep(XCUIScreen.main.screenshot(), "\(language)-lesson-3-gearbox-practice")
        app.buttons["gearboxButton"].tap()
        app.buttons["gearboxButton"].tap()
        practiced(app, t["blue"], (t["ray"] ?? "") + (t["gearboxDone"] ?? ""), t["gearboxGo"], "\(language)-lesson-4-gearbox-practiced") {
            (t["zones"] ?? "").components(separatedBy: "|").contains($0)
        }
    }

    private func rigPractice(_ app: XCUIApplication, _ t: [String: String], _ language: String) {
        enter(app, 2, "rigTitle")
        XCTAssertEqual(label(app, "rigTitle"), t["title"])
        XCTAssertEqual(any(app, "coachHint").label, t["rig"])
        XCTAssertFalse(app.buttons["rigInstall"].exists)
        XCTAssertFalse(app.staticTexts["rigLaunches"].exists)
        keep(XCUIScreen.main.screenshot(), "\(language)-lesson-6-rig-practice")
        app.buttons["rigLaunch"].tap()
        practiced(app, t["reading"], (t["ray"] ?? "") + (t["rigDone"] ?? ""), t["rigGo"], "\(language)-lesson-7-rig-practiced") {
            $0.hasPrefix(t["readingStart"] ?? "-")
        }
    }

    private func realGearbox(_ app: XCUIApplication, _ t: [String: String], left: Int, _ shot: String) {
        XCTAssertTrue(app.staticTexts["gearboxTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(label(app, "gearboxTitle"), t["gearboxTitle"])
        XCTAssertFalse(any(app, "coachHint").exists)
        XCTAssertFalse(app.buttons["skipLesson"].exists)
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["gearboxBack"].tap()
        app.buttons["gearboxGo"].tap()
        XCTAssertEqual(label(app, "stock1"), (t["stock1"] ?? "") + String(left))
    }

    private func realRig(_ app: XCUIApplication, _ t: [String: String], left: Int, _ shot: String) {
        XCTAssertTrue(app.staticTexts["rigTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(label(app, "rigTitle"), t["rigTitle"])
        XCTAssertEqual(label(app, "rigLaunches"), "3 / 3")
        XCTAssertTrue(app.buttons["rigInstall"].exists)
        XCTAssertFalse(any(app, "coachHint").exists)
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["rigBack"].tap()
        app.buttons["rigGo"].tap()
        XCTAssertEqual(label(app, "stock2"), (t["stock1"] ?? "") + String(left))
    }

    private func noLessonsAfterRelaunch(_ language: String, _ locale: String, _ t: [String: String]) {
        let app = launch(language: language, locale: locale, save: nil, gearboxHits: "B")
        app.buttons["rewards"].tap()
        XCTAssertTrue(app.buttons["tabBoxes"].waitForExistence(timeout: 5))
        XCTAssertFalse(any(app, "coachText").waitForExistence(timeout: 1))
        app.buttons["rewardsBack"].tap()
        app.buttons["garage"].tap()
        app.buttons["stock"].tap()
        XCTAssertFalse(any(app, "coachText").waitForExistence(timeout: 1))
        app.buttons["stockBack"].tap()
        enter(app, 1, "gearboxTitle")
        realGearbox(app, t, left: 3, "\(language)-lesson-9-relaunch-gearbox")
        enter(app, 2, "rigTitle")
        realRig(app, t, left: 0, "\(language)-lesson-10-relaunch-rig")
    }

    func testRussianLinesShowOnceAndBothPracticesSpendNothingUntilTheRealRun() {
        let t = CoachLessonsUITests.ru
        let app = launch(language: "ru", locale: "ru_RU", save: save(), gearboxHits: "B")
        lines(app, t, "ru")
        XCTAssertEqual(label(app, "stock1"), "В наличии: 5")
        gearboxPractice(app, t, "ru")
        realGearbox(app, t, left: 4, "ru-lesson-5-gearbox-real")
        rigPractice(app, t, "ru")
        realRig(app, t, left: 1, "ru-lesson-8-rig-real")
        noLessonsAfterRelaunch("ru", "ru_RU", t)
    }

    func testEnglishBackReplaysThePracticeAndSkipGoesStraightToTheRealRun() {
        let t = CoachLessonsUITests.en
        let app = launch(language: "en", locale: "en_US", save: save(), gearboxHits: "B")
        lines(app, t, "en")
        gearboxPractice(app, t, "en")
        realGearbox(app, t, left: 4, "en-lesson-5-gearbox-real")

        enter(app, 2, "rigTitle")
        XCTAssertEqual(label(app, "rigTitle"), t["title"])
        app.buttons["rigBack"].tap()
        XCTAssertEqual(label(app, "stock2"), "In stock: 2")
        enter(app, 2, "rigTitle")
        XCTAssertEqual(label(app, "rigTitle"), t["title"])
        app.buttons["skipLesson"].tap()
        realRig(app, t, left: 1, "en-lesson-8-rig-skipped")
        noLessonsAfterRelaunch("en", "en_US", t)
    }

    func testTheSeenMarksKeepAVeteranOutOfEveryLesson() {
        let t = CoachLessonsUITests.en
        let app = launch(language: "en", locale: "en_US", save: save(marks: ["gearbox_lesson", "rig_lesson", "box_line", "stock_line", "merge_line"]), gearboxHits: "B")
        app.buttons["garage"].tap()
        app.buttons["stock"].tap()
        XCTAssertFalse(any(app, "coachText").waitForExistence(timeout: 1))
        app.buttons["stockBack"].tap()
        enter(app, 1, "gearboxTitle")
        realGearbox(app, t, left: 4, "en-lesson-11-veteran-gearbox")
        enter(app, 2, "rigTitle")
        realRig(app, t, left: 1, "en-lesson-12-veteran-rig")
    }

    func testRussianMergeWorksAfterTheLineAndARelaunchMidPracticeKeepsThePartAndTheLesson() {
        let t = CoachLessonsUITests.ru
        var app = launch(language: "ru", locale: "ru_RU", save: save(marks: ["box_line", "stock_line"], gears: 10))
        app.buttons["garage"].tap()
        app.buttons["stock"].tap()
        XCTAssertFalse(any(app, "coachText").waitForExistence(timeout: 1))
        app.buttons["chip10"].tap()
        ray(app, t["merge"], "ru-lesson-13-merge-line")
        app.buttons["mergeAction"].tap()
        Thread.sleep(forTimeInterval: 0.3)
        app.buttons["mergeAction"].tap()
        XCTAssertTrue(app.staticTexts["mergeResult"].waitForExistence(timeout: 5))
        keep(XCUIScreen.main.screenshot(), "ru-lesson-14-merged")
        app.buttons["mergeAction"].tap()
        app.buttons["stockBack"].tap()
        let stock = label(app, "stock1")

        enter(app, 1, "gearboxTitle")
        XCTAssertEqual(label(app, "gearboxTitle"), t["title"])
        app.buttons["gearboxBack"].tap()
        XCTAssertEqual(label(app, "stock1"), stock)
        enter(app, 1, "gearboxTitle")
        XCTAssertEqual(label(app, "gearboxTitle"), t["title"])
        app.buttons["gearboxButton"].tap()
        keep(XCUIScreen.main.screenshot(), "ru-lesson-15-practice-running")
        app.terminate()

        app = launch(language: "ru", locale: "ru_RU", save: nil)
        app.buttons["garage"].tap()
        XCTAssertEqual(label(app, "stock1"), stock)
        enter(app, 1, "gearboxTitle")
        XCTAssertEqual(label(app, "gearboxTitle"), t["title"])
        app.buttons["skipLesson"].tap()
        let left = (Int(stock.components(separatedBy: " ").last ?? "") ?? 0) - 1
        realGearbox(app, t, left: left, "ru-lesson-16-gearbox-skipped")
        app.terminate()

        app = launch(language: "ru", locale: "ru_RU", save: nil)
        app.buttons["garage"].tap()
        enter(app, 1, "gearboxTitle")
        realGearbox(app, t, left: left - 1, "ru-lesson-17-gearbox-after-skip")
    }
}
