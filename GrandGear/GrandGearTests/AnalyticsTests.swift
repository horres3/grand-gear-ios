@testable import GrandGear
import GrandGearSim
import XCTest

private final class RecordingSink: GameAnalytics {
    var events: [(String, [String: AnalyticsValue])] = []
    var enabled: [Bool] = []

    func setEnabled(_ enabled: Bool) { self.enabled.append(enabled) }

    func event(_ name: String, _ params: AnalyticsParams) {
        events.append((name, dictionary(params)))
    }
}

private func dictionary(_ params: AnalyticsParams) -> [String: AnalyticsValue] {
    Dictionary(params.map { ($0.key, $0.value) }) { first, _ in first }
}

final class AnalyticsTests: XCTestCase {
    func testCellsCountColumnsFromTheLeftAndRowsFromTheTop() {
        XCTAssertEqual(AnalyticsEvents.cell(x: 1, top: 1), "x00y00")
        XCTAssertEqual(AnalyticsEvents.cell(x: 1279, top: 719), "x15y08")
        XCTAssertEqual(AnalyticsEvents.cell(x: 7.5 * 80, top: 3.5 * 80), "x07y03")
        XCTAssertEqual(AnalyticsEvents.cell(x: -1, top: 300), AnalyticsEvents.out)
        XCTAssertEqual(AnalyticsEvents.cell(x: 1281, top: 300), AnalyticsEvents.out)
        XCTAssertEqual(AnalyticsEvents.cell(x: 300, top: 721), AnalyticsEvents.out)
    }

    func testNothingIsSentBeforeThePlayerAgreesOrAfterANo() {
        let sink = RecordingSink()
        let tracker = Tracker(sink)
        tracker.restore(.unasked)
        tracker.track(AnalyticsEvents.uiTap, AnalyticsEvents.tap(screen: "menu", cell: "x01y01", hit: true))
        tracker.answer(false)
        tracker.track(AnalyticsEvents.uiTap, AnalyticsEvents.tap(screen: "menu", cell: "x01y01", hit: true))
        XCTAssertTrue(sink.events.isEmpty)
        XCTAssertEqual(sink.enabled, [false, false])
        tracker.answer(true)
        tracker.track(AnalyticsEvents.uiTap, AnalyticsEvents.tap(screen: "menu", cell: "x01y01", hit: false))
        XCTAssertEqual(sink.events.map(\.0), [AnalyticsEvents.uiTap])
        XCTAssertEqual(sink.events[0].1, ["screen": .text("menu"), "cell": .text("x01y01"), "hit": .number(0)])
        XCTAssertEqual(sink.enabled.last, true)
        XCTAssertEqual(tracker.consent, .granted)
    }

    func testTheConsentSurvivesARestartInTheAndroidSpelling() {
        for c in AnalyticsConsent.allCases { XCTAssertEqual(AnalyticsConsent.parse(c.rawValue), c) }
        XCTAssertEqual(AnalyticsConsent.allCases.map(\.rawValue), ["", "yes", "no"])
        XCTAssertEqual(AnalyticsConsent.parse("something else"), .unasked)
    }

    func testFlashBarEventsFollowTheModelRun() throws {
        let cfg = try FlashBarLoader.fromJson(try SharedData.text("assets/tune/flashbar.json"))
        for seed in Int64(1)...40 {
            let run = try FlashBarRun(cfg, seed: seed, tier: .rare)
            var events: [(String, [String: AnalyticsValue])] = []
            let stats = MiniGameTracker(.flash, tier: .rare, car: "kaze_sx2") { events.append(($0, dictionary($1))) }
            var zones: [FlashZone] = []
            var step = 0
            while !run.finished {
                let press = step % 37 == 36
                run.step(press: press)
                if press {
                    zones.append(try XCTUnwrap(run.lastPress))
                    stats.pressed(run.lastPress)
                }
                step += 1
            }
            stats.ended(run.outcome)
            stats.ended(run.outcome)
            let presses = events.filter { $0.0 == AnalyticsEvents.minigamePress }
            XCTAssertEqual(presses.map { $0.1["zone"] }, zones.map { .text(AnalyticsEvents.name($0)) })
            XCTAssertTrue(presses.allSatisfy { $0.1["game"] == .text("flash") && $0.1["tier"] == .text("rare") && $0.1["car"] == .text("kaze_sx2") })
            let ends = events.filter { $0.0 == AnalyticsEvents.minigameEnd }
            XCTAssertEqual(ends.count, 1)
            XCTAssertEqual(ends[0].1["outcome"], .text(AnalyticsEvents.name(run.outcome)))
            XCTAssertEqual(ends[0].1["presses"], .number(Int64(zones.count)))
        }
    }

    func testTheOutcomeNamesAreAndroidsLowercaseNames() {
        XCTAssertEqual([FlashOutcome.running, .burned, .nothing, .blue, .purple].map(AnalyticsEvents.name), ["left", "burned", "nothing", "blue", "purple"])
        XCTAssertEqual(FlashZone.allCases.map(AnalyticsEvents.name), ["red", "grey", "blue", "purple"])
        XCTAssertEqual(FitOutcome.allCases.map(AnalyticsEvents.name), ["red", "grey", "blue", "purple"])
        XCTAssertEqual(PartTier.allCases.map(AnalyticsEvents.name), ["common", "rare", "epic"])
    }

    func testLeavingAMiniGameBeforeTheEndCountsAsLeft() throws {
        var events: [(String, [String: AnalyticsValue])] = []
        let stats = MiniGameTracker(.gearbox, tier: .common, car: "zephyr_37") { events.append(($0, dictionary($1))) }
        let cfg = try GearboxLoader.fromJson(try SharedData.text("assets/tune/gearbox.json"))
        let run = try GearboxRun(cfg, seed: 7, shifts: 4, tier: .common)
        for _ in 0..<10 { run.step(press: false) }
        XCTAssertFalse(run.finished)
        stats.ended(run.outcome)
        XCTAssertEqual(events.map { $0.1["outcome"] }, [.text(AnalyticsEvents.left)])
        stats.pressed(.purple)
        XCTAssertEqual(events.count, 1)
    }

    func testACampaignRaceReportsTheRaceTheResultTheCarTheGearboxAndHowCloseItWas() {
        let first = CampaignOutcome.won(CampaignWin(firstWin: true, bonus: 2000, prizeCar: "apex_ultra", marginS: 0.11))
        XCTAssertEqual(
            dictionary(AnalyticsEvents.campaignRace("port_boss", outcome: first, car: "horizon_gtx", automatic: false, marginS: 0.11)),
            ["race": .text("port_boss"), "result": .text("first_win"), "car": .text("horizon_gtx"), "gearbox": .text("manual"), "gap": .text("lt_03")]
        )
        let again = CampaignOutcome.won(CampaignWin(firstWin: false, bonus: 0, prizeCar: nil, marginS: 0.04))
        XCTAssertEqual(
            dictionary(AnalyticsEvents.campaignRace("yard", outcome: again, car: "kaze_sx2", automatic: true, marginS: 0.04)),
            ["race": .text("yard"), "result": .text("repeat_win"), "car": .text("kaze_sx2"), "gearbox": .text("auto"), "gap": .text("lt_01")]
        )
        XCTAssertEqual(AnalyticsEvents.raceResult(.lost(marginS: -0.5)), "loss")
        XCTAssertEqual(AnalyticsEvents.raceResult(.lost(marginS: 0)), "loss")
        XCTAssertEqual(AnalyticsEvents.campaignRace("yard", outcome: again, car: "kaze_sx2", automatic: true, marginS: 0.04).count, 5)
    }

    func testAMarginOrATapThatIsNotANumberDoesNotStopTheGame() {
        XCTAssertEqual(AnalyticsEvents.gap(.nan), "ge_10")
        XCTAssertEqual(AnalyticsEvents.gap(-.infinity), "ge_10")
        XCTAssertEqual(AnalyticsEvents.gap(1e300), "ge_10")
        XCTAssertEqual(AnalyticsEvents.cell(x: .nan, top: 10), AnalyticsEvents.out)
        XCTAssertEqual(AnalyticsEvents.cell(x: 10, top: .infinity), AnalyticsEvents.out)
        XCTAssertEqual(AnalyticsEvents.cell(x: 1e300, top: 10), AnalyticsEvents.out)
    }

    func testTheGapBucketFollowsTheTwoDigitsShownOnTheResult() {
        let cases: [(Double, String)] = [
            (0, "lt_01"), (0.05, "lt_01"), (-0.094, "lt_01"), (0.096, "lt_03"), (-0.2, "lt_03"), (0.294, "lt_03"),
            (0.296, "lt_10"), (-0.7, "lt_10"), (0.994, "lt_10"), (0.996, "ge_10"), (-1.5, "ge_10"),
        ]
        for (margin, bucket) in cases { XCTAssertEqual(AnalyticsEvents.gap(margin), bucket, "\(margin)") }
    }

    func testACampaignRaceIsNotSentWithoutTheConsent() {
        let sink = RecordingSink()
        let tracker = Tracker(sink)
        let params = AnalyticsEvents.campaignRace("port_pier", outcome: .lost(marginS: -0.2), car: "kaze_sx2", automatic: true, marginS: -0.2)
        tracker.track(AnalyticsEvents.campaignRaceEvent, params)
        tracker.answer(false)
        tracker.track(AnalyticsEvents.campaignRaceEvent, params)
        XCTAssertTrue(sink.events.isEmpty)
        tracker.answer(true)
        tracker.track(AnalyticsEvents.campaignRaceEvent, params)
        XCTAssertEqual(sink.events.map(\.0), ["campaign_race"])
    }

    private func engineOrder(_ kind: OrderKind, work: String = "flywheel_superlight") -> WorkOrder {
        WorkOrder(number: 3, carId: "horizon_gtx", workId: work, kind: kind, tier: .rare, kits: 1, fee: 200, notBeforeMs: 0, durationMs: 60_000)
    }

    func testEventsFitTheFirebaseLimits() {
        let samples: [(String, AnalyticsParams)] = [
            (AnalyticsEvents.screenView, AnalyticsEvents.screenView("suspensionrig")),
            (AnalyticsEvents.uiTap, AnalyticsEvents.tap(screen: "suspensionrig", cell: "x15y08", hit: true)),
            (AnalyticsEvents.minigamePress, AnalyticsEvents.press(.gearbox, zone: .purple, tier: .common, car: "horizon_gtx")),
            (AnalyticsEvents.minigameEnd, AnalyticsEvents.end(.gearbox, outcome: .nothing, tier: .epic, car: "horizon_gtx", presses: 12)),
            (AnalyticsEvents.campaignRaceEvent, AnalyticsEvents.campaignRace("airfield_taxiway", outcome: .lost(marginS: -1.5), car: "horizon_gtx", automatic: false, marginS: -1.5)),
            (AnalyticsEvents.minigameEnd, AnalyticsEvents.fitEnd(.purple, tier: .epic, car: "horizon_gtx", presses: 5)),
            (AnalyticsEvents.engineWorkEvent, EngineEvents.fitted(engineOrder(.refine), autoStrip: false)),
            (AnalyticsEvents.cloudRestore, []),
            (AnalyticsEvents.cloudConflict, AnalyticsEvents.cloudChoice(keepCloud: true)),
        ]
        let name = try! NSRegularExpression(pattern: "^[a-z][a-z0-9_]{0,39}$")
        func valid(_ text: String) -> Bool { name.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil }
        for (event, params) in samples {
            XCTAssertTrue(valid(event), event)
            XCTAssertLessThanOrEqual(params.count, 25)
            for (key, value) in params {
                XCTAssertTrue(valid(key) && !key.hasPrefix("firebase_") && !key.hasPrefix("google_") && !key.hasPrefix("ga_"), key)
                if case let .text(text) = value { XCTAssertLessThanOrEqual(text.count, 100, key) }
            }
        }
    }

    func testEngineWorkEventsNameTheActionAndSayHowTheEngineWasStrippedOnlyForAFit() throws {
        XCTAssertEqual(
            dictionary(try XCTUnwrap(EngineEvents.ordered(engineOrder(.new)))),
            ["action": .text("order"), "work": .text("flywheel_superlight"), "car": .text("horizon_gtx"), "tier": .text("rare")]
        )
        XCTAssertEqual(dictionary(try XCTUnwrap(EngineEvents.ordered(engineOrder(.refine))))["action"], .text("order"))
        XCTAssertNil(EngineEvents.ordered(engineOrder(.swap)))
        XCTAssertEqual(dictionary(try XCTUnwrap(EngineEvents.cancelled(engineOrder(.new))))["action"], .text("cancel"))
        XCTAssertNil(EngineEvents.cancelled(engineOrder(.swap)))
        XCTAssertEqual(
            dictionary(EngineEvents.fitted(engineOrder(.new, work: "pistons_short"), autoStrip: false)),
            ["action": .text("install"), "work": .text("pistons_short"), "car": .text("horizon_gtx"), "tier": .text("rare"), "strip": .text("manual")]
        )
        let refine = dictionary(EngineEvents.fitted(engineOrder(.refine), autoStrip: true))
        XCTAssertEqual(refine["action"], .text("refine"))
        XCTAssertEqual(refine["strip"], .text("auto"))
        XCTAssertEqual(
            dictionary(EngineEvents.swapped(engineOrder(.swap))),
            ["action": .text("swap"), "work": .text("flywheel_superlight"), "car": .text("horizon_gtx"), "tier": .text("rare")]
        )
    }

    func testBalanceEventsFollowTheModelRun() throws {
        let cfg = try BalanceLoader.fromJson(try SharedData.text("assets/tune/balance.json"))
        var seen = Set<String>()
        for seed in Int64(1)...60 {
            let run = try BalanceRun(cfg, seed: seed, tier: .rare)
            var events: [(String, [String: AnalyticsValue])] = []
            let stats = MiniGameTracker(.balance, tier: .rare, car: "kaze_sx2") { events.append(($0, dictionary($1))) }
            var zones: [FlashZone] = []
            var step = 0
            while !run.finished {
                let press = step % (31 + Int(seed) % 17) == 30
                run.step(press: press)
                if press {
                    zones.append(try XCTUnwrap(run.lastPress))
                    stats.pressed(run.lastPress)
                }
                step += 1
            }
            stats.fitted(run.outcome)
            stats.fitted(run.outcome)
            let presses = events.filter { $0.0 == AnalyticsEvents.minigamePress }
            XCTAssertEqual(presses.map { $0.1["zone"] }, zones.map { .text(AnalyticsEvents.name($0)) })
            let ends = events.filter { $0.0 == AnalyticsEvents.minigameEnd }
            XCTAssertEqual(ends.count, 1)
            let outcome = AnalyticsEvents.name(try XCTUnwrap(run.outcome))
            XCTAssertEqual(ends[0].1["outcome"], .text(outcome))
            XCTAssertEqual(ends[0].1["presses"], .number(Int64(zones.count)))
            seen.insert(outcome)
        }
        XCTAssertTrue(seen.contains("grey") && seen.isSubset(of: ["grey", "blue", "purple", "red"]), "\(seen)")
    }

    func testLeavingTheBalanceGameCountsAsLeft() {
        var events: [(String, [String: AnalyticsValue])] = []
        let stats = MiniGameTracker(.balance, tier: .common, car: "zephyr_37") { events.append(($0, dictionary($1))) }
        stats.pressed(.grey)
        stats.fitted(nil)
        XCTAssertEqual(events.last?.1["outcome"], .text(AnalyticsEvents.left))
        XCTAssertEqual(events.last?.1["presses"], .number(1))
        XCTAssertEqual(events.count, 2)
    }
}
