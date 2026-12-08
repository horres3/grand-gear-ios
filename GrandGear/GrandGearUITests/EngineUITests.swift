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
        later.buttons["engineAction0"].tap()
        text(later, "engineNote", w.soon)
        text(later, "engineStatus1", w.lightReady)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-kit-3-ready-soon")
        later.buttons["engineShop"].tap()
        later.buttons["shopInstall0"].tap()
        text(later, "shopNote", w.soon)
        keep(XCUIScreen.main.screenshot(), "\(prefix)-kit-4-shop-ready")
    }

    func testRussianAKitIsBoughtTheFactoryGainShowsAndAReadyPartWaitsForTheStrip() {
        factoryKit(.russian, "ru")
    }

    func testEnglishAKitIsBoughtTheFactoryGainShowsAndAReadyPartWaitsForTheStrip() {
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

    static let english = Words(
        language: "en", locale: "en_US", locked: "after the boss", ready: "ready", subtitle: "Kaze SX-2 · KX20T · 2.0 L, inline four, turbo",
        flywheelReady: "Light flywheel · READY", factory: "Factory part", swapped: "The part from the shelf is fitted", flywheelLight: "Light flywheel · blue, 55%",
        redline: "+400 rpm", price: "1 kit + 800 cr.", time: "In the shop: 2 h 00 min", counting: "counting", noKit: "No kit of this rarity",
        lightInShop: "Light set · in the shop 1:59:", balanceAfter: "4,200", crankQueue: "Balancing · in the queue",
        working: "Kaze SX-2 · Pistons and rods · Light set", queued: "Kaze SX-2 · Crankshaft · Balancing", cancelled: "Order cancelled: the kit and the fee are back",
        shelfNone: "SHELF · READY: 0", apexSubtitle: "Apex Ultra · J30TT · 3.0 L, inline six, twin turbo", soon: "SOON", halfGain: "half mile -0.09 s", mileGain: "mile -0.16 s",
        noKits: "No crank kits: buy one", buyKit: "BUY A KIT 1,300", order: "ORDER", lightReady: "Light set · READY"
    )

    static let russian = Words(
        language: "ru", locale: "ru_RU", locked: "после босса", ready: "готово", subtitle: "Kaze SX-2 · KX20T · 2,0 л, рядная четвёрка, турбо",
        flywheelReady: "Лёгкий маховик · ГОТОВО", factory: "Заводская деталь", swapped: "Деталь с полки поставлена", flywheelLight: "Лёгкий маховик · синяя, 55 %",
        redline: "+400 об/мин", price: "1 компл. + 800 кр.", time: "В цехе: 2 ч 00 мин", counting: "считаем", noKit: "Нет комплекта этой редкости",
        lightInShop: "Лёгкий комплект · в цехе 1:59:", balanceAfter: "4 200", crankQueue: "Балансировка · в очереди",
        working: "Kaze SX-2 · Поршни и шатуны · Лёгкий комплект", queued: "Kaze SX-2 · Коленвал · Балансировка", cancelled: "Заказ отменён: комплект и плата возвращены",
        shelfNone: "ПОЛКА · ГОТОВО: 0", apexSubtitle: "Apex Ultra · J30TT · 3,0 л, рядная шестёрка, две турбины", soon: "СКОРО", halfGain: "полмили -0,09 с", mileGain: "миля -0,16 с",
        noKits: "Комплектов КШМ нет: купите", buyKit: "КУПИТЬ КОМПЛЕКТ 1 300", order: "ЗАКАЗАТЬ", lightReady: "Лёгкий комплект · ГОТОВО"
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
