import XCTest

final class EngineUITests: XCTestCase {
    private static let workshop = "\"workshop\":{\"cars\":{\"kaze_sx2\":{\"fitted\":{\"flywheel_superlight\":0.7},\"shelf\":{\"flywheel_light\":0.55}}},"
        + "\"orders\":[{\"n\":1,\"car\":\"kaze_sx2\",\"work\":\"flywheel_light\",\"kind\":\"SWAP\",\"tier\":\"COMMON\",\"kits\":0,\"fee\":0,\"notBefore\":0,\"duration\":600000,\"cut\":0,\"retryAt\":0}],"
        + "\"placed\":1,\"stripped\":[]}"

    override func setUp() {
        continueAfterFailure = false
    }

    private func save(won: [String], balance: Int = 5000, kits: Int = 2, owned: String = "\"kaze_sx2\"", workshop: String = EngineUITests.workshop) -> String {
        let races = won.map { "\"\($0)\"" }.joined(separator: ",")
        return "{\"version\":1,\"opSeq\":40,\"economy\":{\"balance\":\(balance),\"parts\":{\"crank_kit\":[\(kits),0,0]},"
            + "\"shards\":{},\"consumables\":{},\"owned\":[\(owned)],\"seed\":\"7\",\"dailyClaims\":5,"
            + "\"claimedDay\":-1,\"shardsGiven\":4,\"raceDay\":-1,\"racesToday\":0,\"mergeReadyAtMs\":0,\"boxes\":[null,null,null,null],"
            + "\"boxQueue\":[],\"boxesGranted\":0,\"bronzeDay\":-1},\"cars\":{},"
            + "\"campaign\":{\"won\":[\(races)],\"best\":{},\"carStop\":0,\"heat\":{}},\(workshop)}"
    }

    private func text(_ app: XCUIApplication, _ id: String, _ expected: String) {
        let element = app.staticTexts[id]
        XCTAssertTrue(element.waitForExistence(timeout: 5), id)
        XCTAssertEqual(element.label, expected, id)
    }

    private func openEngine(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["engine"].waitForExistence(timeout: 5))
        app.buttons["engine"].tap()
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["failure"].exists)
    }

    private func engineWorks(_ w: Words, _ prefix: String) {
        let locked = launch(language: w.language, locale: w.locale, save: save(won: ["yard", "docks", "ring"]))
        locked.buttons["garage"].tap()
        text(locked, "engineNote", w.locked)
        locked.buttons["engine"].tap()
        XCTAssertFalse(locked.buttons["engineShop"].waitForExistence(timeout: 1))
        keep(XCUIScreen.main.screenshot(), "\(prefix)-engine-0-locked")
        locked.terminate()

        let app = launch(language: w.language, locale: w.locale, save: save(won: ["yard", "docks", "ring", "boss"]))
        app.buttons["garage"].tap()
        text(app, "engineNote", w.ready)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-engine-1-garage-ready")
        openEngine(app)
        text(app, "engineSubtitle", w.subtitle)
        text(app, "engineStatus0", w.flywheelReady)
        text(app, "engineStatus1", w.factory)
        let half = app.staticTexts["engineHalf"]
        XCTAssertTrue(half.wait(until: { $0.label.contains(">") }, timeout: 60), half.label)
        let superlight = half.label
        keep(XCUIScreen.main.screenshot(), "\(prefix)-engine-2-screen")

        app.buttons["engineAction0"].tap()
        text(app, "engineNote", w.swapped)
        text(app, "engineStatus0", w.flywheelLight)
        XCTAssertTrue(half.wait(until: { $0.label != superlight && $0.label.contains(">") }, timeout: 60), half.label)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-engine-3-swapped")

        app.buttons["engineSpot1"].tap()
        XCTAssertTrue(app.buttons["engineSpot1"].isSelected)
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["orderGo"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["orderCard2"].exists)
        text(app, "orderRow00", w.redline)
        text(app, "orderPrice", w.price)
        text(app, "orderTime", w.time)
        text(app, "orderCount0", "x2")
        let gain = app.staticTexts["orderHalf0"]
        XCTAssertTrue(gain.wait(until: { $0.label != w.counting }, timeout: 120), gain.label)
        XCTAssertTrue(gain.label.contains("-0"), gain.label)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-engine-4-order")
        app.buttons["orderTier1"].tap()
        text(app, "orderReason", w.noKit)
        app.buttons["orderTier0"].tap()
        app.buttons["orderGo"].tap()
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))
        let shopStatus = app.staticTexts["engineStatus1"]
        XCTAssertTrue(shopStatus.label.hasPrefix(w.lightInShop), shopStatus.label)
        text(app, "engineBalance", w.balanceAfter)

        app.buttons["engineNode2"].tap()
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["orderGo"].waitForExistence(timeout: 5))
        app.buttons["orderGo"].tap()
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))
        text(app, "engineStatus2", w.crankQueue)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-engine-5-queue")
        app.buttons["engineShop"].tap()
        XCTAssertTrue(app.buttons["shopBack"].waitForExistence(timeout: 5))
        text(app, "shopWorking", w.working)
        text(app, "shopQueue0", w.queued)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-engine-6-shop")
        app.buttons["shopCancel0"].tap()
        text(app, "shopNote", w.cancelled)
        text(app, "shopShelf", w.shelfNone)
        app.buttons["shopBack"].tap()
        text(app, "engineStatus2", w.factory)
        text(app, "engineBalance", w.balanceAfter)
        app.terminate()

        let again = launch(language: w.language, locale: w.locale, save: nil)
        again.buttons["garage"].tap()
        let clock = again.staticTexts["engineNote"]
        XCTAssertTrue(clock.waitForExistence(timeout: 5))
        XCTAssertTrue(clock.label.hasPrefix("1:59") || clock.label.hasPrefix("2:00"), clock.label)
        openEngine(again)
        text(again, "engineStatus0", w.flywheelLight)
        XCTAssertTrue(again.staticTexts["engineStatus1"].label.hasPrefix(w.lightInShop))
        keep(XCUIScreen.main.screenshot(), "\(prefix)-engine-7-relaunch")
    }

    private func factoryKit(_ w: Words, _ prefix: String) {
        let city = ["yard", "docks", "ring", "boss"]
        let empty = "\"workshop\":{\"cars\":{},\"orders\":[],\"placed\":0,\"stripped\":[]}"
        let app = launch(language: w.language, locale: w.locale, save: save(won: city, balance: 2500, kits: 0, owned: "\"kaze_sx2\",\"apex_ultra\"", workshop: empty))
        app.buttons["garage"].tap()
        app.buttons["garageNext"].tap()
        openEngine(app)
        text(app, "engineSubtitle", w.apexSubtitle)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-kit-0-apex")
        app.buttons["engineBack"].tap()
        app.buttons["garageNext"].tap()
        app.buttons["engine"].tap()
        XCTAssertFalse(app.buttons["engineShop"].waitForExistence(timeout: 1))
        keep(XCUIScreen.main.screenshot(), "\(prefix)-kit-1-not-owned")
        app.buttons["garagePrev"].tap()
        app.buttons["garagePrev"].tap()
        openEngine(app)

        app.buttons["engineSpot2"].tap()
        XCTAssertTrue(app.buttons["engineSpot2"].isSelected)
        app.buttons["engineTab1"].tap()
        text(app, "engineNote", w.soon)
        XCTAssertTrue(app.buttons["engineSpot2"].isSelected)
        app.buttons["engineNode1"].tap()
        XCTAssertTrue(app.buttons["engineSpot1"].isSelected)
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["orderGo"].waitForExistence(timeout: 5))
        app.buttons["orderBack"].tap()
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["orderGo"].waitForExistence(timeout: 5))
        let half = app.staticTexts["orderHalf0"]
        XCTAssertTrue(half.wait(until: { $0.label != w.counting }, timeout: 120), half.label)
        text(app, "orderHalf0", w.halfGain)
        text(app, "orderMile0", w.mileGain)
        text(app, "orderReason", w.noKits)
        XCTAssertEqual(app.buttons["orderGo"].label, w.buyKit)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-kit-2-no-kit")
        app.buttons["orderGo"].tap()
        text(app, "orderCount0", "x1")
        XCTAssertEqual(app.buttons["orderGo"].label, w.order)
        app.buttons["orderGo"].tap()
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))
        text(app, "engineBalance", "400")
        app.terminate()

        let later = launch(language: w.language, locale: w.locale, save: nil, clockOffsetMs: 121 * 60_000)
        later.buttons["garage"].tap()
        text(later, "engineNote", w.ready)
        openEngine(later)
        later.buttons["engineSpot1"].tap()
        text(later, "engineStatus1", w.lightReady)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-kit-3-ready")
        later.buttons["engineAction0"].tap()
        XCTAssertTrue(later.buttons["stripBack"].waitForExistence(timeout: 5))
        text(later, "stripSubtitle", w.stripKaze)
        later.buttons["stripBack"].tap()
        text(later, "engineStatus1", w.lightReady)
        later.buttons["engineShop"].tap()
        later.buttons["shopInstall0"].tap()
        XCTAssertTrue(later.buttons["stripBack"].waitForExistence(timeout: 5))
        later.buttons["stripBack"].tap()
        XCTAssertTrue(later.buttons["shopBack"].waitForExistence(timeout: 5))
        keep(XCUIScreen.main.screenshot(), "\(prefix)-kit-4-shop-ready")
    }

    private func tapTarget(_ app: XCUIApplication, _ step: Int, _ index: Int) {
        let target = app.buttons["stripTarget\(step)_\(index)"]
        XCTAssertTrue(target.waitForExistence(timeout: 5), "stripTarget\(step)_\(index)")
        target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func stripByHand(_ w: Words, _ prefix: String) {
        let ready = "\"workshop\":{\"cars\":{},\"orders\":[{\"n\":1,\"car\":\"kaze_sx2\",\"work\":\"pistons_light\",\"kind\":\"NEW\",\"tier\":\"COMMON\","
            + "\"kits\":1,\"fee\":800,\"notBefore\":0,\"duration\":600000,\"cut\":0,\"retryAt\":0}],\"placed\":1,\"stripped\":[]}"
        let app = launch(language: w.language, locale: w.locale, save: save(won: ["yard", "docks", "ring", "boss"], workshop: ready))
        app.buttons["garage"].tap()
        openEngine(app)
        app.buttons["engineSpot1"].tap()
        text(app, "engineStatus1", w.lightReady)
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["stripBack"].waitForExistence(timeout: 5))
        text(app, "stripSubtitle", w.stripKaze)
        text(app, "stripStep", w.stepOne)
        text(app, "stripBand", w.guide)
        text(app, "stripState0", w.zeroOfFour)
        text(app, "stripState1", w.waits)
        XCTAssertTrue(app.staticTexts["stripPress"].exists)
        XCTAssertTrue(app.staticTexts["stripWrong"].exists)
        XCTAssertFalse(app.buttons["stripAuto"].exists)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-strip-0-start")

        tapTarget(app, 1, 0)
        text(app, "stripBand", w.firstPan)
        text(app, "stripState1", w.waits)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-strip-1-held")
        tapTarget(app, 0, 0)
        tapTarget(app, 0, 1)
        text(app, "stripState0", w.twoOfFour)
        text(app, "stripBand", w.guide)
        XCUIDevice.shared.press(.home)
        app.activate()
        text(app, "stripState0", w.zeroOfFour)

        for step in 0..<5 {
            for index in 0..<4 { tapTarget(app, step, index) }
            if step == 2 { keep(XCUIScreen.main.screenshot(), "\(prefix)-strip-2-half") }
        }
        text(app, "stripStep", w.stripped)
        text(app, "stripBand", w.finished)
        text(app, "stripGameNote", w.gameReady)
        XCTAssertFalse(app.staticTexts["stripPress"].exists)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-strip-3-done")
        app.buttons["stripToGame"].tap()
        XCTAssertTrue(app.buttons["balanceBack"].waitForExistence(timeout: 5))
        app.buttons["balanceBack"].tap()
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))
        text(app, "engineStatus1", w.lightReady)

        app.buttons["engineShop"].tap()
        app.buttons["shopInstall0"].tap()
        XCTAssertTrue(app.buttons["stripAuto"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["stripPress"].exists)
        XCTAssertFalse(app.staticTexts["stripWrong"].exists)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-strip-4-auto")
        app.buttons["stripAuto"].tap()
        let step = app.staticTexts["stripStep"]
        XCTAssertTrue(step.wait(until: { $0.label == w.stripped }, timeout: 10), step.label)
        XCTAssertTrue(app.buttons["stripToGame"].exists)
        app.buttons["stripBack"].tap()
        XCTAssertTrue(app.buttons["shopBack"].waitForExistence(timeout: 5))
        app.terminate()

        let again = launch(language: w.language, locale: w.locale, save: nil)
        again.buttons["garage"].tap()
        openEngine(again)
        again.buttons["engineSpot1"].tap()
        again.buttons["engineAction0"].tap()
        XCTAssertTrue(again.buttons["stripAuto"].waitForExistence(timeout: 5))
        text(again, "stripStep", w.stepOne)
    }

    private func count(_ w: Words, _ done: Int, _ total: Int) -> String {
        done == total ? w.done : "\(done) \(w.of) \(total)"
    }

    private func stripSix(_ w: Words, _ prefix: String) {
        let order = { (n: Int, work: String) in
            "{\"n\":\(n),\"car\":\"apex_ultra\",\"work\":\"\(work)\",\"kind\":\"NEW\",\"tier\":\"COMMON\",\"kits\":1,\"fee\":800,\"notBefore\":0,\"duration\":600000,\"cut\":0,\"retryAt\":0}"
        }
        let ready = "\"workshop\":{\"cars\":{},\"orders\":[\(order(1, "pistons_light")),\(order(2, "flywheel_light"))],\"placed\":2,\"stripped\":[]}"
        let app = launch(language: w.language, locale: w.locale, save: save(won: ["yard", "docks", "ring", "boss"], owned: "\"kaze_sx2\",\"apex_ultra\"", workshop: ready))
        app.buttons["garage"].tap()
        app.buttons["garageNext"].tap()
        openEngine(app)
        app.buttons["engineSpot1"].tap()
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["stripBack"].waitForExistence(timeout: 5))
        text(app, "stripState0", count(w, 0, 4))
        app.descendants(matching: .any)["stripArt"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)).tap()
        text(app, "stripState0", count(w, 0, 4))
        text(app, "stripState2", w.waits)
        text(app, "stripBand", w.guide)
        tapTarget(app, 0, 0)
        text(app, "stripState0", count(w, 1, 4))
        app.buttons["stripBack"].tap()
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["stripBack"].waitForExistence(timeout: 5))
        text(app, "stripState0", count(w, 0, 4))

        let taps = [4, 6, 4, 6, 6]
        for (step, total) in taps.enumerated() {
            for index in 0..<total {
                tapTarget(app, step, index)
                text(app, "stripState\(step)", count(w, index + 1, total))
            }
            if step == 1 { keep(XCUIScreen.main.screenshot(), "\(prefix)-six-0-rods") }
        }
        text(app, "stripStep", w.stripped)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-six-1-done")
        app.buttons["stripBack"].tap()
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))

        app.buttons["engineSpot0"].tap()
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["stripBack"].waitForExistence(timeout: 5))
        tapTarget(app, 2, 0)
        text(app, "stripBand", w.firstClutch)
        text(app, "stripState2", w.waits)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-six-2-flywheel-held")
        tapTarget(app, 0, 0)
        text(app, "stripState0", count(w, 1, 4))
        app.terminate()

        let again = launch(language: w.language, locale: w.locale, save: nil)
        again.buttons["garage"].tap()
        again.buttons["garageNext"].tap()
        openEngine(again)
        again.buttons["engineSpot0"].tap()
        again.buttons["engineAction0"].tap()
        XCTAssertTrue(again.buttons["stripBack"].waitForExistence(timeout: 5))
        XCTAssertFalse(again.buttons["stripAuto"].exists)
        text(again, "stripState0", count(w, 0, 4))
        again.buttons["stripBack"].tap()
        again.buttons["engineSpot1"].tap()
        again.buttons["engineAction0"].tap()
        XCTAssertTrue(again.buttons["stripAuto"].waitForExistence(timeout: 5))
        again.buttons["stripAuto"].tap()
        let art = again.descendants(matching: .any)["stripArt"].firstMatch
        for _ in 0..<4 { art.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        let step = again.staticTexts["stripStep"]
        XCTAssertTrue(step.wait(until: { $0.label == w.stripped }, timeout: 10), step.label)
        for (i, total) in taps.enumerated() { text(again, "stripState\(i)", count(w, total, total)) }
    }

    func testRussianASixCylinderStripTakesEachCapAndPistonWithOneTapStartsOverAfterBackAndKillAndIgnoresTapsWhileStrippingByItself() {
        stripSix(.russian, "ru")
    }

    func testEnglishASixCylinderStripTakesEachCapAndPistonWithOneTapStartsOverAfterBackAndKillAndIgnoresTapsWhileStrippingByItself() {
        stripSix(.english, "en")
    }

    private func pressUntil(_ app: XCUIApplication, _ done: () -> Bool) {
        let press = app.buttons["balancePress"]
        let end = Date().addingTimeInterval(60)
        while !done() && Date() < end {
            if press.exists && press.isHittable { press.tap() } else { Thread.sleep(forTimeInterval: 0.2) }
        }
        XCTAssertTrue(done())
    }

    private func balance(_ w: Words, _ prefix: String) {
        let ready = "\"workshop\":{\"cars\":{},\"orders\":[{\"n\":1,\"car\":\"kaze_sx2\",\"work\":\"pistons_light\",\"kind\":\"NEW\",\"tier\":\"COMMON\","
            + "\"kits\":1,\"fee\":800,\"notBefore\":0,\"duration\":600000,\"cut\":0,\"retryAt\":0}],\"placed\":1,\"stripped\":[\"pistons\"]}"
        let state = save(won: ["yard", "docks", "ring", "boss"], workshop: ready).replacingOccurrences(of: "\"consumables\":{}", with: "\"consumables\":{\"EXTRA_TRY\":1}")
        let app = launch(language: w.language, locale: w.locale, save: state, balanceHits: "GPPP")
        app.buttons["garage"].tap()
        openEngine(app)
        app.buttons["engineSpot1"].tap()
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["stripAuto"].waitForExistence(timeout: 5))
        app.buttons["stripAuto"].tap()
        let step = app.staticTexts["stripStep"]
        XCTAssertTrue(step.wait(until: { $0.label == w.stripped }, timeout: 10), step.label)
        app.buttons["stripToGame"].tap()

        XCTAssertTrue(app.buttons["balanceBack"].waitForExistence(timeout: 5))
        text(app, "balanceSubtitle", w.balanceKaze)
        text(app, "balanceWeight", w.weightOne)
        text(app, "balanceAttempts", w.tries(2))
        text(app, "balanceTryState", w.tryTake)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-balance-0-start")
        app.buttons["balanceTry"].tap()
        text(app, "balanceAttempts", w.tries(3))
        text(app, "balanceTryState", w.tryTaken)

        app.buttons["balancePress"].tap()
        XCTAssertFalse(app.buttons["balanceTry"].waitForExistence(timeout: 1))
        pressUntil(app) { app.staticTexts["balanceGrey"].exists }
        text(app, "balanceAttempts", w.tries(2))
        keep(XCUIScreen.main.screenshot(), "\(prefix)-balance-1-grey")
        pressUntil(app) { app.staticTexts["balanceAssembling"].exists || app.staticTexts["balanceOutcome"].exists }
        XCTAssertTrue(app.staticTexts["balanceOutcome"].waitForExistence(timeout: 5))
        text(app, "balanceOutcome", w.purpleFit)
        text(app, "balanceQuality", w.qualityChange)
        XCTAssertEqual(compareLines(app, w).first, w.compareRedline)
        XCTAssertEqual(app.staticTexts["balanceCompare0"].label, "7200 > 7480 (+280)")
        keep(XCUIScreen.main.screenshot(), "\(prefix)-balance-2-result")
        app.buttons["balanceToDyno"].tap()
        text(app, "dynoCompareTitle", w.compareTitle)
        text(app, "dynoCompareLabel0", w.compareRedline)
        text(app, "dynoCompare0", "7200 > 7480 (+280)")
        text(app, "dynoCompareLegend", w.compareBefore)
        text(app, "dynoRedline", w.compareLimiter)
        XCTAssertFalse(app.staticTexts["dynoStock"].exists)
        XCTAssertFalse(app.staticTexts["dynoFactory"].exists)
        XCTAssertTrue(app.buttons["dynoPlain"].exists)
        XCTAssertTrue(app.buttons["dynoCompareDone"].exists)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-balance-3-dyno")
        app.buttons["dynoAuto"].tap()
        app.buttons["dynoGas"].press(forDuration: 6)
        XCTAssertFalse(app.buttons["dynoPlain"].exists)
        XCTAssertFalse(app.buttons["dynoCompareDone"].exists)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-balance-4-pull")
        app.buttons["dynoGas"].press(forDuration: 30)
        XCTAssertTrue(app.staticTexts["dynoResultTitle"].waitForExistence(timeout: 5))
        app.buttons["dynoAgain"].tap()
        text(app, "dynoCompareTitle", w.compareTitle)
        XCTAssertTrue(app.buttons["dynoPlain"].waitForExistence(timeout: 5))
        app.buttons["dynoPlain"].tap()
        text(app, "dynoStock", w.stockLegend)
        text(app, "dynoRedline", w.compareLimiter)
        XCTAssertFalse(app.staticTexts["dynoCompareTitle"].exists)
        XCTAssertFalse(app.buttons["dynoPlain"].exists)
        XCTAssertTrue(app.buttons["dynoAuto"].isSelected)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-balance-5-plain")
        app.buttons["dynoBack"].tap()
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))
        text(app, "engineStatus1", w.lightPurple)
        app.terminate()

        let again = launch(language: w.language, locale: w.locale, save: nil)
        again.buttons["garage"].tap()
        openEngine(again)
        again.buttons["engineSpot1"].tap()
        text(again, "engineStatus1", w.lightPurple)
        again.buttons["engineBack"].tap()
        again.buttons["garageBack"].tap()
        XCTAssertTrue(again.buttons["start"].waitForExistence(timeout: 5))
        again.buttons["start"].tap()
        let gas = again.buttons["gas"]
        XCTAssertTrue(gas.waitForExistence(timeout: 10))
        gas.press(forDuration: 20)
        let time = again.staticTexts["resultTime"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertFalse(again.staticTexts["problem"].exists)
        let factory = String(format: "%.2f", locale: Locale(identifier: w.language), factoryHalfMile())
        XCTAssertFalse(time.label.contains(factory), time.label)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-balance-6-race")
    }

    private func stockDyno(_ w: Words, _ prefix: String) {
        let fitted = "\"workshop\":{\"cars\":{\"kaze_sx2\":{\"fitted\":{\"pistons_light\":0.55},\"shelf\":{}}},\"orders\":[],\"placed\":0,\"stripped\":[]}"
        let app = launch(language: w.language, locale: w.locale, save: save(won: ["yard", "docks", "ring", "boss"], workshop: fitted))
        app.buttons["garage"].tap()
        app.buttons["dyno"].tap()
        XCTAssertTrue(app.staticTexts["dynoTitle"].waitForExistence(timeout: 5))
        keep(XCUIScreen.main.screenshot(), "\(prefix)-stock-0-open")
        text(app, "dynoStock", w.stockLegend)
        text(app, "dynoRedline", w.stockRedline)
        XCTAssertFalse(app.staticTexts["dynoFactory"].exists)
        app.buttons["dynoAuto"].tap()
        app.buttons["dynoGas"].press(forDuration: 8)
        text(app, "dynoStock", w.stockLegend)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-stock-1-pull")
        app.buttons["dynoGas"].press(forDuration: 30)
        XCTAssertTrue(app.staticTexts["dynoResultTitle"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["dynoBest0"].label, w.stockBest)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-stock-2-result")
        app.buttons["dynoAgain"].tap()
        text(app, "dynoStock", w.stockLegend)
        text(app, "dynoRedline", w.stockRedline)
        app.buttons["dynoBack"].tap()
        XCTAssertTrue(app.buttons["dyno"].waitForExistence(timeout: 5))
        app.terminate()

        let plain = launch(language: w.language, locale: w.locale, save: save(won: ["yard", "docks", "ring", "boss"], workshop: "\"workshop\":{\"cars\":{},\"orders\":[],\"placed\":0,\"stripped\":[]}"))
        plain.buttons["garage"].tap()
        plain.buttons["dyno"].tap()
        XCTAssertTrue(plain.staticTexts["dynoTitle"].waitForExistence(timeout: 5))
        XCTAssertFalse(plain.staticTexts["dynoStock"].exists)
        XCTAssertFalse(plain.staticTexts["dynoRedline"].exists)
    }

    private func compareLines(_ app: XCUIApplication, _ w: Words) -> [String] {
        XCTAssertTrue(app.staticTexts["balanceCompareLabel0"].waitForExistence(timeout: 5))
        var labels: [String] = []
        while app.staticTexts["balanceCompareLabel\(labels.count)"].exists {
            XCTAssertFalse(app.staticTexts["balanceCompare\(labels.count)"].label.isEmpty)
            labels.append(app.staticTexts["balanceCompareLabel\(labels.count)"].label)
        }
        XCTAssertEqual(labels.last, w.compareMile)
        return labels
    }

    private func factoryHalfMile() -> Double {
        guard let url = Bundle(for: EngineUITests.self).url(forResource: "races", withExtension: "json"), let data = try? Data(contentsOf: url),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let races = root["races"] as? [[String: Any]],
            let race = races.first(where: { $0["id"] as? String == "kaze_sx2.half.auto_suspension" }),
            let hex = (race["result"] as? [String: Any])?["timeFinish"] as? String, let bits = UInt64(hex, radix: 16)
        else { return 0 }
        return Double(bitPattern: bits)
    }

    private func balanceEdges(_ w: Words, _ prefix: String) {
        let order = { (n: Int, work: String) in
            "{\"n\":\(n),\"car\":\"kaze_sx2\",\"work\":\"\(work)\",\"kind\":\"NEW\",\"tier\":\"COMMON\",\"kits\":1,\"fee\":800,\"notBefore\":0,\"duration\":600000,\"cut\":0,\"retryAt\":0}"
        }
        let ready = "\"workshop\":{\"cars\":{},\"orders\":[\(order(1, "pistons_light")),\(order(2, "flywheel_light"))],\"placed\":2,\"stripped\":[\"pistons\",\"flywheel\"]}"
        let state = save(won: ["yard", "docks", "ring", "boss"], workshop: ready).replacingOccurrences(of: "\"consumables\":{}", with: "\"consumables\":{\"EXTRA_TRY\":1}")
        let app = launch(language: w.language, locale: w.locale, save: state, balanceHits: "GG")
        let toBalance = { (install: String) in
            app.buttons[install].tap()
            XCTAssertTrue(app.buttons["stripAuto"].waitForExistence(timeout: 5))
            app.buttons["stripAuto"].tap()
            let step = app.staticTexts["stripStep"]
            XCTAssertTrue(step.wait(until: { $0.label == w.stripped }, timeout: 10), step.label)
            app.buttons["stripToGame"].tap()
        }
        app.buttons["garage"].tap()
        openEngine(app)
        app.buttons["engineShop"].tap()
        toBalance("shopInstall0")
        XCTAssertTrue(app.buttons["balanceTry"].waitForExistence(timeout: 5))
        app.buttons["balanceTry"].tap()
        text(app, "balanceTryState", w.tryTaken)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertFalse(app.buttons["balanceResume"].waitForExistence(timeout: 1))
        text(app, "balanceTryState", w.tryTaken)
        app.buttons["balanceBack"].tap()
        XCTAssertTrue(app.buttons["shopBack"].waitForExistence(timeout: 5))

        toBalance("shopInstall0")
        text(app, "balanceTryState", w.tryTake)
        text(app, "balanceAttempts", w.tries(2))
        app.buttons["balancePress"].tap()
        XCTAssertFalse(app.buttons["balanceTry"].waitForExistence(timeout: 1))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["balanceResume"].waitForExistence(timeout: 5))
        let dial = app.descendants(matching: .any)["balanceDial"].firstMatch
        let spot = dial.value as? String
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(dial.value as? String, spot)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-edges-0-paused")
        app.buttons["balanceResume"].tap()
        XCTAssertFalse(app.buttons["balanceResume"].waitForExistence(timeout: 1))
        text(app, "balanceAttempts", w.tries(2))
        app.buttons["balanceBack"].tap()
        text(app, "balanceLeaveTitle", w.leaveTitle)
        XCUIDevice.shared.press(.home)
        app.activate()
        text(app, "balanceLeaveTitle", w.leaveTitle)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-edges-1-leave")
        app.buttons["balanceStay"].tap()
        XCTAssertFalse(app.staticTexts["balanceLeaveTitle"].waitForExistence(timeout: 1))
        XCTAssertTrue(app.buttons["balanceResume"].waitForExistence(timeout: 5))
        app.buttons["balanceResume"].tap()
        app.buttons["balanceBack"].tap()
        app.buttons["balanceGo"].tap()
        text(app, "balanceOutcome", w.redFit)
        XCTAssertFalse(app.staticTexts["balanceQuality"].exists)
        XCTAssertFalse(app.staticTexts["balanceCompareLabel0"].waitForExistence(timeout: 2))
        keep(XCUIScreen.main.screenshot(), "\(prefix)-edges-2-red")
        app.buttons["balanceDone"].tap()
        XCTAssertTrue(app.buttons["shopBack"].waitForExistence(timeout: 5))

        app.buttons["shopInstall0"].tap()
        text(app, "shopNote", w.retryWait)
        XCTAssertFalse(app.buttons["stripBack"].exists)

        toBalance("shopInstall1")
        XCTAssertTrue(app.buttons["balancePress"].waitForExistence(timeout: 5))
        app.buttons["balancePress"].tap()
        pressUntil(app) { app.staticTexts["balanceAssembling"].exists || app.staticTexts["balanceOutcome"].exists }
        XCTAssertTrue(app.staticTexts["balanceOutcome"].waitForExistence(timeout: 5))
        text(app, "balanceOutcome", w.greyFit)
        text(app, "balanceQuality", w.greyChange)
        let grey = compareLines(app, w)
        XCTAssertFalse(grey.contains(w.compareRedline))
        keep(XCUIScreen.main.screenshot(), "\(prefix)-edges-3-grey")
        XCUIDevice.shared.press(.home)
        app.activate()
        text(app, "balanceQuality", w.greyChange)
        XCTAssertEqual(compareLines(app, w), grey)
        app.buttons["balanceToDyno"].tap()
        text(app, "dynoCompareLegend", w.sameCurve)
        XCTAssertEqual(app.staticTexts["dynoCompareLabel0"].label, grey[0])
        XCTAssertFalse(app.staticTexts["dynoRedline"].exists)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-edges-4-dyno")
        app.buttons["dynoCompareDone"].tap()
        XCTAssertTrue(app.buttons["shopBack"].waitForExistence(timeout: 5))
        app.buttons["shopBack"].tap()
        app.buttons["engineSpot0"].tap()
        text(app, "engineStatus0", w.flywheelGrey)
        app.terminate()

        let again = launch(language: w.language, locale: w.locale, save: nil)
        again.buttons["garage"].tap()
        openEngine(again)
        again.buttons["engineSpot0"].tap()
        text(again, "engineStatus0", w.flywheelGrey)
        again.buttons["engineShop"].tap()
        again.buttons["shopInstall0"].tap()
        text(again, "shopNote", w.retryWait)
    }

    func testRussianABalanceKeepsThePickOnPauseLeavesRedWithARetryAndFitsGrey() {
        balanceEdges(.russian, "ru")
    }

    func testEnglishABalanceKeepsThePickOnPauseLeavesRedWithARetryAndFitsGrey() {
        balanceEdges(.english, "en")
    }

    func testRussianAStrippedPartIsBalancedWithASecondTryAndFittedPurple() {
        balance(.russian, "ru")
    }

    func testRussianTheDynoShowsTheFactoryEngineAsDotsAndTheNewLimiter() {
        stockDyno(.russian, "ru")
    }

    func testEnglishTheDynoShowsTheFactoryEngineAsDotsAndTheNewLimiter() {
        stockDyno(.english, "en")
    }

    func testEnglishAStrippedPartIsBalancedWithASecondTryAndFittedPurple() {
        balance(.english, "en")
    }

    private static let rayRu = [
        "iron": "Хозяина ты взял настройкой. Дальше её мало: пора лезть в сам мотор.",
        "parts": "Маховик, поршни, коленвал. Деталь готовят в цехе, ставишь ты сам.", "go": "Жми МОТОР.",
        "order": "Заказ в цехе, машина свободна. Каждый заезд снимает с работы 2 мин.",
        "strip": "Сначала разбираем. Снимай по порядку: жми то, что подсвечено.",
        "practice": "Это пристрелка: деталь цела. Жми, когда тяжёлое место под меткой. Красная зона напротив.", "practiceTitle": "ПРИСТРЕЛКА",
        "practiceBlue": "Синее: по-настоящему это была бы прибавка.", "title": "БАЛАНСИРОВКА",
        "fitted": "Стоит. Качество зависит от рук: доводка поднимет его ещё.",
        "short": "Короткий комплект без прошивки только отнимает. Сначала ЭБУ, потом он.",
        "red": "В красную. Деталь цела: подожди и попробуй снова.",
    ]

    private static let rayEn = [
        "iron": "You beat the City Boss on tuning. From here it isn't enough: time to open up the engine.",
        "parts": "Flywheel, pistons, crankshaft. The shop preps the part, you fit it yourself.", "go": "Tap ENGINE.",
        "order": "The order is in the shop, the car is free. Every race takes 2 min off the job.",
        "strip": "First we strip it down. Take the parts off in order: tap what is lit.",
        "practice": "This is a practice shot: the part is safe. Tap when the heavy spot is under the mark. The red zone is opposite.", "practiceTitle": "PRACTICE SHOT",
        "practiceBlue": "Blue: for real, that would be a gain.", "title": "BALANCING",
        "fitted": "It's in. Quality is down to your hands: a refit will raise it further.",
        "short": "A short kit without a flash only costs you power. ECU first, then this.",
        "red": "Into the red. The part is fine: wait and try again.",
    ]

    private func ray(_ app: XCUIApplication, _ line: String?, _ shot: String) {
        let text = app.descendants(matching: .any)["coachText"]
        XCTAssertTrue(text.waitForExistence(timeout: 5), shot)
        XCTAssertEqual(text.label, line, shot)
        Thread.sleep(forTimeInterval: 0.4)
        keep(XCUIScreen.main.screenshot(), shot)
        app.buttons["coachNext"].tap()
    }

    private func noRay(_ app: XCUIApplication) {
        XCTAssertFalse(app.descendants(matching: .any)["coachText"].waitForExistence(timeout: 1))
    }

    private func rayScenes(_ w: Words, _ prefix: String, _ t: [String: String]) {
        let ready = "\"workshop\":{\"cars\":{},\"orders\":[{\"n\":1,\"car\":\"kaze_sx2\",\"work\":\"pistons_light\",\"kind\":\"NEW\",\"tier\":\"COMMON\","
            + "\"kits\":1,\"fee\":800,\"notBefore\":0,\"duration\":600000,\"cut\":0,\"retryAt\":0}],\"placed\":1,\"stripped\":[\"pistons\"]}"
        let state = save(won: ["yard", "docks", "ring", "boss"], workshop: ready).dropLast() + ",\"onboarding\":{\"step\":\"done\",\"marks\":[]}}"
        let app = launch(language: w.language, locale: w.locale, save: String(state), balanceHits: "BPPP")
        app.buttons["garage"].tap()
        ray(app, t["iron"], "\(prefix)-ray-0-iron")
        ray(app, t["parts"], "\(prefix)-ray-1-parts")
        let hint = app.descendants(matching: .any)["coachHint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertEqual(hint.label, t["go"])
        keep(XCUIScreen.main.screenshot(), "\(prefix)-ray-2-go")
        app.buttons["garageNext"].tap()
        XCTAssertFalse(hint.waitForExistence(timeout: 1))
        app.buttons["garagePrev"].tap()
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        app.buttons["engine"].tap()
        ray(app, t["order"], "\(prefix)-ray-3-order")
        noRay(app)
        app.buttons["engineSpot1"].tap()
        app.buttons["engineAction0"].tap()
        ray(app, t["strip"], "\(prefix)-ray-4-strip")
        app.buttons["stripAuto"].tap()
        let step = app.staticTexts["stripStep"]
        XCTAssertTrue(step.wait(until: { $0.label == w.stripped }, timeout: 10), step.label)
        app.buttons["stripToGame"].tap()

        text(app, "balanceTitle", t["practiceTitle"] ?? "")
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertEqual(hint.label, t["practice"])
        XCTAssertTrue(app.buttons["skipLesson"].exists)
        XCTAssertFalse(app.buttons["balanceTry"].exists)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-ray-5-practice")
        app.buttons["balancePress"].tap()
        pressUntil(app) { app.staticTexts["practiceText"].exists }
        text(app, "practiceText", t["practiceBlue"] ?? "")
        keep(XCUIScreen.main.screenshot(), "\(prefix)-ray-6-practiced")
        XCUIDevice.shared.press(.home)
        app.activate()
        text(app, "practiceText", t["practiceBlue"] ?? "")
        XCTAssertFalse(app.buttons["balanceResume"].exists)
        app.buttons["practiceGo"].tap()
        text(app, "balanceTitle", t["title"] ?? "")
        XCTAssertFalse(app.buttons["skipLesson"].exists)
        app.buttons["balancePress"].tap()
        pressUntil(app) { app.staticTexts["balanceAssembling"].exists || app.staticTexts["balanceOutcome"].exists }
        ray(app, t["fitted"], "\(prefix)-ray-7-fitted")
        app.buttons["balanceDone"].tap()
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))
        noRay(app)
        app.buttons["engineSpot1"].tap()
        app.buttons["engineAction0"].tap()
        ray(app, t["short"], "\(prefix)-ray-8-short")
        app.terminate()

        let again = launch(language: w.language, locale: w.locale, save: nil)
        again.buttons["garage"].tap()
        noRay(again)
        XCTAssertFalse(again.descendants(matching: .any)["coachHint"].exists)
    }

    private func rayRed(_ w: Words, _ prefix: String, _ t: [String: String]) {
        let ready = "\"workshop\":{\"cars\":{},\"orders\":[{\"n\":1,\"car\":\"kaze_sx2\",\"work\":\"pistons_light\",\"kind\":\"NEW\",\"tier\":\"COMMON\","
            + "\"kits\":1,\"fee\":800,\"notBefore\":0,\"duration\":600000,\"cut\":0,\"retryAt\":0}],\"placed\":1,\"stripped\":[\"pistons\"]}"
        let marks = ["engine_scene", "engine_order_line", "engine_strip_line", "engine_lesson", "engine_fit_line"].map { "\"\($0)\"" }.joined(separator: ",")
        let state = save(won: ["yard", "docks", "ring", "boss"], workshop: ready).dropLast() + ",\"onboarding\":{\"step\":\"done\",\"marks\":[\(marks)]}}"
        let app = launch(language: w.language, locale: w.locale, save: String(state))
        app.buttons["garage"].tap()
        noRay(app)
        openEngine(app)
        noRay(app)
        app.buttons["engineSpot1"].tap()
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["stripAuto"].waitForExistence(timeout: 5))
        noRay(app)
        app.buttons["stripAuto"].tap()
        let step = app.staticTexts["stripStep"]
        XCTAssertTrue(step.wait(until: { $0.label == w.stripped }, timeout: 10), step.label)
        app.buttons["stripToGame"].tap()
        text(app, "balanceTitle", t["title"] ?? "")
        app.buttons["balancePress"].tap()
        app.buttons["balanceBack"].tap()
        app.buttons["balanceGo"].tap()
        text(app, "balanceOutcome", w.redFit)
        ray(app, t["red"], "\(prefix)-ray-9-red")
        noRay(app)
        app.buttons["balanceDone"].tap()
    }

    private func rayPractice(_ w: Words, _ t: [String: String]) {
        let ready = "\"workshop\":{\"cars\":{},\"orders\":[{\"n\":1,\"car\":\"kaze_sx2\",\"work\":\"pistons_light\",\"kind\":\"NEW\",\"tier\":\"COMMON\","
            + "\"kits\":1,\"fee\":800,\"notBefore\":0,\"duration\":600000,\"cut\":0,\"retryAt\":0}],\"placed\":1,\"stripped\":[\"pistons\"]}"
        let marks = ["engine_scene", "engine_order_line", "engine_strip_line", "engine_fit_line", "engine_red_line"].map { "\"\($0)\"" }.joined(separator: ",")
        let state = save(won: ["yard", "docks", "ring", "boss"], workshop: ready).dropLast() + ",\"onboarding\":{\"step\":\"done\",\"marks\":[\(marks)]}}"
        let app = launch(language: w.language, locale: w.locale, save: String(state))
        let toBalance = {
            app.buttons["engineSpot1"].tap()
            app.buttons["engineAction0"].tap()
            XCTAssertTrue(app.buttons["stripAuto"].waitForExistence(timeout: 5))
            app.buttons["stripAuto"].tap()
            let step = app.staticTexts["stripStep"]
            XCTAssertTrue(step.wait(until: { $0.label == w.stripped }, timeout: 10), step.label)
            app.buttons["stripToGame"].tap()
        }
        app.buttons["garage"].tap()
        openEngine(app)
        toBalance()
        text(app, "balanceTitle", t["practiceTitle"] ?? "")
        app.buttons["balanceBack"].tap()
        XCTAssertFalse(app.staticTexts["balanceLeaveTitle"].waitForExistence(timeout: 1))
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))
        toBalance()
        text(app, "balanceTitle", t["practiceTitle"] ?? "")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertFalse(app.buttons["balanceResume"].waitForExistence(timeout: 1))
        app.buttons["balancePress"].tap()
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["balanceResume"].waitForExistence(timeout: 5))
        app.buttons["balanceResume"].tap()
        XCTAssertTrue(app.buttons["skipLesson"].waitForExistence(timeout: 5))
        app.buttons["skipLesson"].tap()
        text(app, "balanceTitle", t["title"] ?? "")
        XCTAssertFalse(app.buttons["skipLesson"].exists)
        app.buttons["balanceBack"].tap()
        XCTAssertTrue(app.buttons["engineShop"].waitForExistence(timeout: 5))
        app.terminate()

        let again = launch(language: w.language, locale: w.locale, save: nil)
        again.buttons["garage"].tap()
        openEngine(again)
        again.buttons["engineSpot1"].tap()
        again.buttons["engineAction0"].tap()
        XCTAssertTrue(again.buttons["stripAuto"].waitForExistence(timeout: 5))
        again.buttons["stripAuto"].tap()
        let step = again.staticTexts["stripStep"]
        XCTAssertTrue(step.wait(until: { $0.label == w.stripped }, timeout: 10), step.label)
        again.buttons["stripToGame"].tap()
        text(again, "balanceTitle", t["title"] ?? "")
    }

    private func aspiratedPistons(_ w: Words, _ prefix: String) {
        let shop = "\"workshop\":{\"cars\":{\"zephyr_37\":{\"fitted\":{\"pistons_light\":0.55},\"shelf\":{\"pistons_tall\":0.7}}},"
            + "\"orders\":[],\"placed\":0,\"stripped\":[]}"
        let city = ["yard", "docks", "ring", "boss"]
        let app = launch(language: w.language, locale: w.locale, save: save(won: city, kits: 0, owned: "\"kaze_sx2\",\"zephyr_37\"", workshop: shop))
        app.buttons["garage"].tap()
        app.buttons["garageNext"].tap()
        app.buttons["garageNext"].tap()
        openEngine(app)
        app.buttons["engineSpot1"].tap()
        XCTAssertTrue(app.buttons["engineSpot1"].isSelected)
        XCTAssertTrue(app.buttons["engineAction1"].exists)
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["orderGo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["orderCard2"].exists)
        XCTAssertTrue(app.buttons["orderCard0"].isSelected)
        text(app, "orderPrice", w.language == "ru" ? "400 кр., комплект не нужен" : "400 cr., no kit needed")
        XCTAssertFalse(app.buttons["orderTier0"].exists)
        XCTAssertTrue(app.buttons["orderGo"].isEnabled)
        let gain = app.staticTexts["orderMile2"]
        XCTAssertTrue(gain.wait(until: { $0.label != w.counting }, timeout: 120), gain.label)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-tall-0-refine-three-pistons")
        app.buttons["orderBack"].tap()
        app.buttons["engineAction1"].tap()
        XCTAssertTrue(app.buttons["orderGo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["orderCard2"].isSelected)
        text(app, "orderPrice", w.language == "ru" ? "без комплекта и платы" : "no kit, no fee")
        XCTAssertFalse(app.buttons["orderTier0"].exists)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-tall-1-swap-from-shelf")
        app.buttons["orderBack"].tap()
        app.buttons["engineSpot2"].tap()
        XCTAssertTrue(app.buttons["engineSpot2"].isSelected)
        app.buttons["engineAction0"].tap()
        XCTAssertTrue(app.buttons["orderGo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["orderCard1"].exists)
        XCTAssertFalse(app.buttons["orderCard2"].exists)
        app.buttons["orderCard1"].tap()
        XCTAssertTrue(app.buttons["orderTier0"].exists)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-tall-2-stroker-crank")
    }

    func testRussianAnAspiratedCarGetsThreePistonsAndRefinesWithoutAKit() {
        aspiratedPistons(.russian, "ru")
    }

    func testEnglishAnAspiratedCarGetsThreePistonsAndRefinesWithoutAKit() {
        aspiratedPistons(.english, "en")
    }

    func testRussianThePracticeShotRepeatsAfterBackPausesAndIsSkippedOnce() {
        rayPractice(.russian, EngineUITests.rayRu)
    }

    func testEnglishThePracticeShotRepeatsAfterBackPausesAndIsSkippedOnce() {
        rayPractice(.english, EngineUITests.rayEn)
    }

    func testRussianRayLeadsTheWayIntoTheEngineWithAPracticeShotBeforeTheFirstBalance() {
        rayScenes(.russian, "ru", EngineUITests.rayRu)
    }

    func testEnglishRayLeadsTheWayIntoTheEngineWithAPracticeShotBeforeTheFirstBalance() {
        rayScenes(.english, "en", EngineUITests.rayEn)
    }

    func testRussianRaySpeaksOnceAfterARedBalance() {
        rayRed(.russian, "ru", EngineUITests.rayRu)
    }

    func testEnglishRaySpeaksOnceAfterARedBalance() {
        rayRed(.english, "en", EngineUITests.rayEn)
    }

    func testRussianAPartIsFittedThroughAStripByHandThenByItselfAndTheStripIsRemembered() {
        stripByHand(.russian, "ru")
    }

    func testEnglishAPartIsFittedThroughAStripByHandThenByItselfAndTheStripIsRemembered() {
        stripByHand(.english, "en")
    }

    func testRussianAKitIsBoughtTheFactoryGainShowsAndAReadyPartOpensTheStrip() {
        factoryKit(.russian, "ru")
    }

    func testEnglishAKitIsBoughtTheFactoryGainShowsAndAReadyPartOpensTheStrip() {
        factoryKit(.english, "en")
    }

    func testRussianTheEngineOpensAfterTheBossTakesAShelfPartOrdersWorksAndKeepsThemAfterARelaunch() {
        engineWorks(.russian, "ru")
    }

    func testEnglishTheEngineOpensAfterTheBossTakesAShelfPartOrdersWorksAndKeepsThemAfterARelaunch() {
        engineWorks(.english, "en")
    }
}

private struct Words {
    let language: String
    let locale: String
    let locked: String
    let ready: String
    let subtitle: String
    let flywheelReady: String
    let factory: String
    let swapped: String
    let flywheelLight: String
    let redline: String
    let price: String
    let time: String
    let counting: String
    let noKit: String
    let lightInShop: String
    let balanceAfter: String
    let crankQueue: String
    let working: String
    let queued: String
    let cancelled: String
    let shelfNone: String
    let apexSubtitle: String
    let soon: String
    let halfGain: String
    let mileGain: String
    let noKits: String
    let buyKit: String
    let order: String
    let lightReady: String
    let stripKaze: String
    let stepOne: String
    let guide: String
    let zeroOfFour: String
    let twoOfFour: String
    let waits: String
    let firstPan: String
    let stripped: String
    let finished: String
    let gameReady: String
    let firstClutch: String
    let of: String
    let done: String
    let balanceKaze: String
    let weightOne: String
    let triesWord: String
    let tryTake: String
    let tryTaken: String
    let purpleFit: String
    let qualityChange: String
    let lightPurple: String
    let leaveTitle: String
    let redFit: String
    let retryWait: String
    let greyFit: String
    let greyChange: String
    let flywheelGrey: String
    let stockLegend: String
    let stockRedline: String
    let stockBest: String
    let compareRedline: String
    let compareTitle: String
    let compareBefore: String
    let compareLimiter: String
    let sameCurve: String
    let compareMile: String

    func tries(_ n: Int) -> String { "\(triesWord): \(n)" }

    static let english = Words(
        language: "en", locale: "en_US", locked: "after the boss", ready: "ready", subtitle: "Kaze SX-2 · KX20T · 2.0 L, inline four, turbo",
        flywheelReady: "Light flywheel · READY", factory: "Factory part", swapped: "The part from the shelf is fitted", flywheelLight: "Light flywheel · blue, 55%",
        redline: "+400 rpm", price: "1 kit + 800 cr.", time: "In the shop: 2 h 00 min", counting: "counting", noKit: "No kit of this rarity",
        lightInShop: "Light set · in the shop 1:59:", balanceAfter: "4,200", crankQueue: "Balancing · in the queue",
        working: "Kaze SX-2 · Pistons and rods · Light set", queued: "Kaze SX-2 · Crankshaft · Balancing", cancelled: "Order cancelled: the kit and the fee are back",
        shelfNone: "SHELF · READY: 0", apexSubtitle: "Apex Ultra · J30TT · 3.0 L, inline six, twin turbo", soon: "SOON", halfGain: "half mile -0.15 s", mileGain: "mile -0.27 s",
        noKits: "No crank kits: buy one", buyKit: "BUY A KIT 1,300", order: "ORDER", lightReady: "Light set · READY",
        stripKaze: "Kaze SX-2 · fitting: Light set", stepOne: "STEP 1 of 5", guide: "Tap the fasteners and the parts", zeroOfFour: "0 of 4", twoOfFour: "2 of 4", waits: "waits",
        firstPan: "First: oil pan", stripped: "STRIPPED", finished: "The engine is stripped, the new part is in", gameReady: "Engine stripped. Fitting is next",
        firstClutch: "First: clutch cover", of: "of", done: "done",
        balanceKaze: "Kaze SX-2 · fitting: Light set · part: grey", weightOne: "WEIGHT 1 of 3", triesWord: "tries", tryTake: "x1 · take", tryTaken: "x1 · taken",
        purpleFit: "A purple fit: right in the diamond", qualityChange: "0 > 70 %", lightPurple: "Light set · purple, 70%",
        leaveTitle: "Drop the fit?", redFit: "Red zone. The part is fine, try again in 15 min", retryWait: "Fit again in 15 min", greyFit: "Out of tries: a grey fit", greyChange: "0 > 40 %", flywheelGrey: "Light flywheel · grey, 40%",
        stockLegend: "factory engine (dots)", stockRedline: "limiter 7420 (+220)", stockBest: "7420 (limiter)",
        compareRedline: "Rev limit, rpm", compareTitle: "WHAT THE PART GAVE", compareBefore: "before the part (thin grey)",
        compareLimiter: "limiter 7480 (+280)", sameCurve: "Same curve: the part changes spin-up, not torque", compareMile: "Mile, on the lights"
    )

    static let russian = Words(
        language: "ru", locale: "ru_RU", locked: "после босса", ready: "готово", subtitle: "Kaze SX-2 · KX20T · 2,0 л, рядная четвёрка, турбо",
        flywheelReady: "Лёгкий маховик · ГОТОВО", factory: "Заводская деталь", swapped: "Деталь с полки поставлена", flywheelLight: "Лёгкий маховик · синяя, 55 %",
        redline: "+400 об/мин", price: "1 компл. + 800 кр.", time: "В цехе: 2 ч 00 мин", counting: "считаем", noKit: "Нет комплекта этой редкости",
        lightInShop: "Лёгкий комплект · в цехе 1:59:", balanceAfter: "4 200", crankQueue: "Балансировка · в очереди",
        working: "Kaze SX-2 · Поршни и шатуны · Лёгкий комплект", queued: "Kaze SX-2 · Коленвал · Балансировка", cancelled: "Заказ отменён: комплект и плата возвращены",
        shelfNone: "ПОЛКА · ГОТОВО: 0", apexSubtitle: "Apex Ultra · J30TT · 3,0 л, рядная шестёрка, две турбины", soon: "СКОРО", halfGain: "полмили -0,15 с", mileGain: "миля -0,27 с",
        noKits: "Комплектов КШМ нет: купите", buyKit: "КУПИТЬ КОМПЛЕКТ 1 300", order: "ЗАКАЗАТЬ", lightReady: "Лёгкий комплект · ГОТОВО",
        stripKaze: "Kaze SX-2 · ставим: Лёгкий комплект", stepOne: "ШАГ 1 из 5", guide: "Нажимайте на крепёж и детали", zeroOfFour: "0 из 4", twoOfFour: "2 из 4", waits: "ждёт",
        firstPan: "Сначала: поддон", stripped: "РАЗОБРАНО", finished: "Мотор разобран, новая деталь на месте", gameReady: "Мотор разобран. Дальше установка",
        firstClutch: "Сначала: корзина сцепления", of: "из", done: "готово",
        balanceKaze: "Kaze SX-2 · ставим: Лёгкий комплект · деталь: серая", weightOne: "ГРУЗ 1 из 3", triesWord: "попыток", tryTake: "x1 · взять", tryTaken: "x1 · взята",
        purpleFit: "Сиреневая установка: точно в ромб", qualityChange: "0 > 70 %", lightPurple: "Лёгкий комплект · сиреневая, 70 %",
        leaveTitle: "Бросить установку?", redFit: "Красная зона. Деталь цела, повтор через 15 мин", retryWait: "Повтор установки через 15 мин",
        greyFit: "Попытки кончились: серая установка", greyChange: "0 > 40 %", flywheelGrey: "Лёгкий маховик · серая, 40 %",
        stockLegend: "заводской мотор (точки)", stockRedline: "отсечка 7420 (+220)", stockBest: "7420 (отсечка)",
        compareRedline: "Отсечка, об/мин", compareTitle: "ЧТО ДАЛА ДЕТАЛЬ", compareBefore: "до детали (тонкая серая)",
        compareLimiter: "отсечка 7480 (+280)", sameCurve: "Кривая та же: деталь меняет раскрутку, а не момент", compareMile: "Миля, по лампам"
    )
}

private extension XCUIElement {
    func wait(until check: @escaping (XCUIElement) -> Bool, timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if exists, check(self) { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return exists && check(self)
    }
}
