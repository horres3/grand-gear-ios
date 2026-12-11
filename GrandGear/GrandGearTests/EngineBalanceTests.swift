@testable import GrandGear
import GrandGearSim
import XCTest

final class EngineBalanceTests: XCTestCase {
    private static let cfg = Result { () throws -> BalanceConfig in
        let url = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil)).appendingPathComponent("tune/balance.json")
        return try BalanceLoader.fromJson(try String(contentsOf: url, encoding: .utf8))
    }

    private var cfg: BalanceConfig { get throws { try EngineBalanceTests.cfg.get() } }

    private final class Stock {
        var left: Int
        var spends = 0

        init(_ left: Int) { self.left = left }

        func spend() -> Bool {
            if left <= 0 { return false }
            left -= 1
            spends += 1
            return true
        }
    }

    private func pick(_ stock: Stock, allowed: Bool = true) -> BalanceTry { BalanceTry(allowed: allowed, stock: { stock.left }, spend: stock.spend) }

    private let order = WorkOrder(number: 1, carId: "kaze_sx2", workId: "crank_balance", kind: .new, tier: .common, kits: 1, fee: 0, notBeforeMs: 0, durationMs: 1)

    private func game(hits: String, stock: Stock, practice: Bool = false, outcomes: @escaping (FitOutcome) -> Void) throws -> BalanceGame {
        try BalanceGame(
            cfg: try cfg, order: order, seed: 7, hits: hits.compactMap { FlashBarGame.letters[$0] }, practice: practice, stock: { stock.left }, spend: stock.spend,
            install: { outcome in
                outcomes(outcome)
                return outcome == .red ? .failed(retryAtMs: 1) : .fitted(Fit(workId: "crank_balance", quality: 0.5), removed: nil)
            }
        )
    }

    private func play(_ game: BalanceGame) {
        for _ in 0..<2000 where !game.concluded {
            game.press()
            game.advance(0.05)
        }
    }

    func testTheMarkIsOnTopTheRedArcAtTheBottomAndTheSpotRunsClockwise() throws {
        XCTAssertEqual(BalanceDial.angle(0), 90)
        XCTAssertLessThan(BalanceDial.angle(0.1), BalanceDial.angle(0))
        XCTAssertGreaterThan(BalanceDial.angle(-0.1), BalanceDial.angle(0))
        let red = BalanceDial.red(try cfg)
        XCTAssertEqual(red.midDeg, -90, accuracy: 0.01)
        XCTAssertEqual(red.sweepDeg, 72, accuracy: 0.01)
        XCTAssertEqual(red.zone, .red)
    }

    func testTheDrawnArcsCoverExactlyTheZonesOfTheModel() throws {
        let cfg = try cfg
        for seed in Int64(0)..<40 {
            for tier in PartTier.allCases {
                let run = try BalanceRun(cfg, seed: seed, tier: tier)
                let blue = BalanceDial.blue(run)
                XCTAssertEqual(blue.midDeg, 90, accuracy: 0.01)
                XCTAssertEqual(blue.sweepDeg, run.blueWidth * 360, accuracy: 0.01)
                for weight in 0..<cfg.weights {
                    let purple = BalanceDial.purple(run, weight)
                    XCTAssertEqual(purple.sweepDeg, run.purpleWidth * 360, accuracy: 0.01)
                    XCTAssertTrue(purple.fromDeg >= blue.fromDeg - 0.01 && purple.fromDeg + purple.sweepDeg <= blue.fromDeg + blue.sweepDeg + 0.01, "seed \(seed) \(tier)")
                    XCTAssertEqual(purple.midDeg, BalanceDial.angle(run.purpleStart(weight) + run.purpleWidth / 2), accuracy: 0.01)
                    let mark = BalanceDial.blueMarkDeg(run, weight)
                    XCTAssertTrue(mark > blue.fromDeg && mark < blue.fromDeg + blue.sweepDeg, "seed \(seed) \(tier)")
                    XCTAssertTrue(mark < purple.fromDeg || mark > purple.fromDeg + purple.sweepDeg, "seed \(seed) \(tier): the blue mark sits on the purple band")
                }
            }
        }
    }

    func testEveryWeightHalvesTheRunout() {
        XCTAssertEqual(BalanceDial.runout(0), 1)
        XCTAssertEqual(BalanceDial.runout(1), 0.5)
        XCTAssertEqual(BalanceDial.runout(3), 0.125)
        XCTAssertEqual(BalanceDial.runout(-1), 1)
    }

    func testAPickedTryIsSpentOnStartAndGivesOneMoreAttempt() {
        let stock = Stock(2)
        let pick = pick(stock)
        XCTAssertTrue(pick.offered)
        XCTAssertTrue(pick.toggle())
        XCTAssertTrue(pick.picked)
        XCTAssertEqual(stock.left, 2)
        XCTAssertEqual(pick.start(), 1)
        XCTAssertEqual(stock.left, 1)
        XCTAssertFalse(pick.offered)
    }

    func testATryPutBackIsNotSpent() {
        let stock = Stock(2)
        let pick = pick(stock)
        pick.toggle()
        pick.toggle()
        XCTAssertFalse(pick.picked)
        XCTAssertEqual(pick.start(), 0)
        XCTAssertEqual(stock.left, 2)
    }

    func testLeavingBeforeTheStartSpendsNothing() {
        let stock = Stock(2)
        pick(stock).toggle()
        XCTAssertEqual(stock.left, 2)
        XCTAssertEqual(stock.spends, 0)
    }

    func testWithAnEmptyStockThereIsNoOffer() {
        let pick = pick(Stock(0))
        XCTAssertFalse(pick.offered)
        XCTAssertFalse(pick.toggle())
        XCTAssertEqual(pick.start(), 0)
    }

    func testTheLessonNeverOffersOrSpendsATry() {
        let stock = Stock(3)
        let pick = pick(stock, allowed: false)
        XCTAssertFalse(pick.offered)
        XCTAssertFalse(pick.toggle())
        XCTAssertEqual(pick.start(), 0)
        XCTAssertEqual(stock.left, 3)
    }

    func testTheStartSpendsOnlyOnceAndThePickIsClosedAfterIt() {
        let stock = Stock(3)
        let pick = pick(stock)
        pick.toggle()
        XCTAssertEqual(pick.start(), 1)
        XCTAssertEqual(pick.start(), 1)
        XCTAssertFalse(pick.toggle())
        XCTAssertEqual(stock.spends, 1)
        XCTAssertEqual(stock.left, 2)
    }

    func testATryThatVanishedBeforeTheStartGivesNothing() {
        let stock = Stock(1)
        let pick = pick(stock)
        pick.toggle()
        stock.left = 0
        XCTAssertEqual(pick.start(), 0)
        XCTAssertEqual(stock.spends, 0)
    }

    func testTheRunWithATakenTryKeepsItsZonesAndGetsThreeAttempts() throws {
        let cfg = try cfg
        for seed in Int64(0)..<40 {
            let plain = try BalanceRun(cfg, seed: seed, tier: .common)
            let spare = try BalanceRun(cfg, seed: seed, tier: .common, extraAttempts: 1)
            XCTAssertEqual(spare.attemptsLeft, cfg.attempts + 1)
            for weight in 0..<cfg.weights {
                XCTAssertEqual(spare.start(weight), plain.start(weight))
                XCTAssertEqual(spare.purpleStart(weight), plain.purpleStart(weight))
            }
        }
    }

    func testTheRowTextsAreShortInBothLanguages() throws {
        for language in ["en", "ru"] {
            let texts = try GameData.load(preferredLanguages: [language]).texts
            XCTAssertLessThanOrEqual(texts.get("grand_gear_stock_extra_try_name").count, 16, language)
            XCTAssertLessThanOrEqual(texts.get("grand_gear_balance_try_text").count, 22, language)
            XCTAssertLessThanOrEqual(texts.get("grand_gear_balance_try_take").count, 14, language)
            XCTAssertLessThanOrEqual(texts.get("grand_gear_balance_try_taken").count, 14, language)
        }
    }

    func testThreePurpleWeightsFitThePartOnceAndTheAssemblyRunsBeforeTheResult() throws {
        var outcomes: [FitOutcome] = []
        let game = try game(hits: "PPP", stock: Stock(0)) { outcomes.append($0) }
        XCTAssertFalse(game.back())
        game.press()
        XCTAssertTrue(game.started)
        play(game)
        XCTAssertEqual(outcomes, [.purple])
        XCTAssertEqual(game.run.hits, [.purple, .purple, .purple])
        XCTAssertTrue(game.fitted)
        XCTAssertFalse(game.resultShown)
        game.advance(0.1)
        game.press()
        for _ in 0..<20 { game.advance(0.1) }
        XCTAssertTrue(game.resultShown)
        XCTAssertEqual(outcomes, [.purple])
    }

    func testTwoGreyPressesEndGreyAndATakenTryLetsTheThirdWeightIn() throws {
        var plain: [FitOutcome] = []
        let grey = try game(hits: "GG", stock: Stock(0)) { plain.append($0) }
        grey.press()
        play(grey)
        XCTAssertEqual(plain, [.grey])

        var spared: [FitOutcome] = []
        let stock = Stock(1)
        let game = try game(hits: "GGBBB", stock: stock) { spared.append($0) }
        game.toggleTry()
        XCTAssertTrue(game.extraTry.picked)
        XCTAssertEqual(stock.left, 1)
        game.press()
        XCTAssertEqual(stock.spends, 1)
        XCTAssertEqual(game.run.attemptsLeft, 3)
        play(game)
        XCTAssertEqual(spared, [.blue])
        XCTAssertEqual(game.run.attemptsLeft, 1)
    }

    func testLeavingAStartedBalanceAsksFirstAndThenFailsTheFitRed() throws {
        var outcomes: [FitOutcome] = []
        let game = try game(hits: "B", stock: Stock(0)) { outcomes.append($0) }
        game.press()
        game.advance(0.05)
        XCTAssertTrue(outcomes.isEmpty)
        XCTAssertTrue(game.back())
        XCTAssertTrue(game.leaving)
        game.stay()
        XCTAssertFalse(game.leaving)
        XCTAssertTrue(game.stopped)
        XCTAssertTrue(game.back())
        game.leave()
        XCTAssertEqual(outcomes, [.red])
        XCTAssertFalse(game.fitted)
        XCTAssertTrue(game.resultShown)
    }

    func testAPressRightAfterAHitIsIgnoredForAQuarterSecond() throws {
        let game = try game(hits: "B", stock: Stock(0)) { _ in }
        game.press()
        for _ in 0..<400 where game.run.hits.isEmpty {
            game.press()
            game.advance(0.01)
        }
        XCTAssertEqual(game.run.hits, [.blue])
        XCTAssertGreaterThan(game.lockT, 0)
        game.press()
        while game.lockT > 0 { game.advance(0.01) }
        XCTAssertEqual(game.run.hits, [.blue])
        XCTAssertEqual(game.run.attemptsLeft, 2)
        XCTAssertNil(game.run.outcome)
        game.press()
        game.advance(0.01)
        XCTAssertTrue(game.run.hits.count == 2 || game.run.attemptsLeft == 1 || game.run.outcome == .red)
    }

    func testThePracticeShotEndsAfterOnePressFitsNothingAndSpendsNoTry() throws {
        var outcomes: [FitOutcome] = []
        let stock = Stock(2)
        let game = try game(hits: "R", stock: stock, practice: true) { outcomes.append($0) }
        XCTAssertFalse(game.extraTry.offered)
        game.toggleTry()
        XCTAssertNotNil(game.point)
        XCTAssertFalse(game.back())
        game.press()
        XCTAssertTrue(game.started)
        XCTAssertNil(game.point)
        for _ in 0..<200 where !game.practiced {
            game.press()
            game.advance(0.05)
        }
        XCTAssertTrue(game.practiced)
        XCTAssertTrue(game.covered)
        XCTAssertEqual(game.run.lastPress, .red)
        XCTAssertFalse(game.concluded)
        XCTAssertTrue(outcomes.isEmpty)
        XCTAssertEqual(stock.spends, 0)
        game.setActive(false)
        XCTAssertFalse(game.stopped)
    }

    func testThePauseStopsTheSpotAndAPressOnlyResumes() throws {
        let game = try game(hits: "", stock: Stock(0)) { _ in }
        game.press()
        game.advance(0.05)
        let before = game.spotDeg
        game.setActive(false)
        game.setActive(true)
        XCTAssertTrue(game.stopped)
        game.advance(0.1)
        XCTAssertEqual(game.spotDeg, before)
        game.press()
        XCTAssertFalse(game.stopped)
        XCTAssertTrue(game.run.hits.isEmpty)
        XCTAssertEqual(game.run.attemptsLeft, 2)
    }

    func testAnEndlessTurnTimeIsADataErrorAndNotACrash() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil)).appendingPathComponent("tune/balance.json")
        let text = try String(contentsOf: url, encoding: .utf8)
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        for turnS in [1e30, 1e9] {
            var broken = root
            broken["turnS"] = turnS
            let json = String(decoding: try JSONSerialization.data(withJSONObject: broken), as: UTF8.self)
            XCTAssertThrowsError(try BalanceLoader.fromJson(json), "\(turnS)")
        }
    }

    func testCompareRowsSaturateInsteadOfCrashing() {
        XCTAssertTrue(CompareRow(kind: .redline, was: 7000, now: .infinity).changed)
        XCTAssertFalse(CompareRow(kind: .redline, was: .nan, now: .nan).changed)
        XCTAssertTrue(CompareRow(kind: .redline, was: -1e300, now: 7000).changed)
    }

    func testANotANumberWhereKotlinRoundsItIsADataError() throws {
        XCTAssertThrowsError(try CompareRow(kind: .topPower, was: 200, now: .nan).checkedChanged())
        XCTAssertThrowsError(try CompareRow(kind: .spinUp, was: .nan, now: 2).checkedChanged())
        XCTAssertTrue(try CompareRow(kind: .redline, was: 7000, now: .infinity).checkedChanged())
        XCTAssertFalse(try CompareRow(kind: .topPower, was: 0, now: .nan).checkedChanged())
    }
}
