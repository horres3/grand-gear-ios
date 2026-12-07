import GrandGearSim
import XCTest

final class MergeTests: XCTestCase {
    private let halfHourMs: Int64 = 1_800_000
    private let nowMs = EconomyData.nowMs
    private let gear = "final_drive_gear"
    private let ecu = "ecu_connector"

    private func withParts(_ howMany: Int, _ tier: PartTier = .common) throws -> Economy {
        let e = Economy(try EconomyData.config())
        for i in 1...howMany { _ = e.addPart("add\(i)", gear, tier) }
        return e
    }

    private func stepIn(_ merge: MergeConfig, _ zone: MergeZone, _ seed: Int64) -> Int {
        let run = MergeRun(merge, seed: seed)
        while run.zone != zone && !run.finished { run.step(press: false) }
        return run.steps
    }

    private func isMerged(_ result: MergeResult) -> Bool {
        if case .merged = result { return true }
        return false
    }

    func testTheFileHoldsTheAgreedMergeNumbers() throws {
        let merge = try EconomyData.config().merge
        XCTAssertEqual(merge.partsNeeded, 5)
        XCTAssertEqual(merge.cooldownMs, halfHourMs)
        XCTAssertEqual(merge.refund(.green), 0)
        XCTAssertEqual(merge.refund(.blue), 1)
        XCTAssertEqual(merge.refund(.purple), 2)
    }

    func testTheZonesNestAndFitTheScaleForAnySeed() throws {
        let merge = try EconomyData.config().merge
        let slack = 1e-9
        for seed in Int64(0)...300 {
            let run = MergeRun(merge, seed: seed)
            XCTAssertTrue(run.greenStart >= merge.greenFrom - slack && run.greenStart + merge.greenWidth <= 1 + slack)
            XCTAssertTrue(run.blueStart >= run.greenStart - slack && run.blueStart + merge.blueWidth <= run.greenStart + merge.greenWidth + slack)
            XCTAssertTrue(run.purpleStart >= run.blueStart - slack && run.purpleStart + merge.purpleWidth <= run.blueStart + merge.blueWidth + slack)
            XCTAssertEqual(run.zoneAt(0.0), .miss)
            XCTAssertEqual(run.zoneAt(run.purpleStart + merge.purpleWidth / 2), .purple)
        }
        XCTAssertGreaterThan(Set((Int64(0)...50).map { MergeRun(merge, seed: $0).greenStart }).count, 20)
    }

    func testOnePressDecidesAndNoPressIsAMiss() throws {
        let merge = try EconomyData.config().merge
        for seed in Int64(1)...30 {
            for zone in [MergeZone.green, .blue, .purple] {
                XCTAssertEqual(MergeRun.replay(merge, seed: seed, pressAt: stepIn(merge, zone, seed)), zone)
            }
            XCTAssertEqual(MergeRun.replay(merge, seed: seed, pressAt: 0), .miss)
            XCTAssertEqual(MergeRun.replay(merge, seed: seed, pressAt: nil), .miss)
            XCTAssertEqual(MergeRun.replay(merge, seed: seed, pressAt: 77), MergeRun.replay(merge, seed: seed, pressAt: 77))
        }
        let run = MergeRun(merge, seed: 4)
        run.step(press: true)
        let first = run.pressed
        for _ in 0..<500 { run.step(press: true) }
        XCTAssertEqual(run.pressed, first)
    }

    func testAGreenStopTurnsFivePartsIntoOneOfTheNextTier() throws {
        let e = try withParts(5)
        XCTAssertTrue(e.canMerge(gear, .common, nowMs))
        XCTAssertEqual(e.merge("m", gear, .common, .green, nowMs), .merged(partId: gear, tier: .rare, refunded: 0))
        XCTAssertEqual(e.count(gear, .common), 0)
        XCTAssertEqual(e.count(gear, .rare), 1)
        XCTAssertEqual(e.merge("m", gear, .common, .green, nowMs), .alreadyDone)
        XCTAssertEqual(e.count(gear, .rare), 1)
        XCTAssertEqual(e.mergeCooldownLeftMs(nowMs), 0)
    }

    func testABlueStopReturnsOnePartAndAPurpleStopTwo() throws {
        let blue = try withParts(5)
        XCTAssertEqual(blue.merge("m", gear, .common, .blue, nowMs), .merged(partId: gear, tier: .rare, refunded: 1))
        XCTAssertEqual(blue.count(gear, .common), 1)
        let purple = try withParts(6, .rare)
        XCTAssertEqual(purple.merge("m", gear, .rare, .purple, nowMs), .merged(partId: gear, tier: .epic, refunded: 2))
        XCTAssertEqual(purple.count(gear, .rare), 3)
        XCTAssertEqual(purple.count(gear, .epic), 1)
    }

    func testAMissKeepsThePartsAndStartsTheCooldown() throws {
        let e = try withParts(5)
        let before = e.snapshot()
        XCTAssertEqual(e.merge("m1", gear, .common, .miss, nowMs), .missed(readyAtMs: nowMs + halfHourMs))
        XCTAssertEqual(e.snapshot().parts, before.parts)
        XCTAssertEqual(e.mergeCooldownLeftMs(nowMs), halfHourMs)
        XCTAssertFalse(e.canMerge(gear, .common, nowMs + halfHourMs - 1))
        XCTAssertEqual(e.merge("m2", gear, .common, .purple, nowMs + halfHourMs - 1), .onCooldown(leftMs: 1))
        XCTAssertEqual(e.count(gear, .common), 5)
        XCTAssertTrue(e.canMerge(gear, .common, nowMs + halfHourMs))
        XCTAssertTrue(isMerged(e.merge("m3", gear, .common, .green, nowMs + halfHourMs)))
    }

    func testTheCooldownIsSharedByAllPartsAndNeverLastsLongerThanItsLength() throws {
        let e = try withParts(5)
        for i in 1...5 { _ = e.addPart("ecu\(i)", ecu, .common) }
        _ = e.merge("m1", gear, .common, .miss, nowMs)
        XCTAssertFalse(e.canMerge(ecu, .common, nowMs + 1000))
        let earlier = nowMs - 10 * halfHourMs
        XCTAssertEqual(e.mergeCooldownLeftMs(earlier), halfHourMs)
        XCTAssertEqual(e.mergeCooldownLeftMs(earlier + halfHourMs), halfHourMs)
        e.tick(earlier)
        XCTAssertFalse(e.canMerge(ecu, .common, earlier + halfHourMs - 1))
        XCTAssertTrue(e.canMerge(ecu, .common, earlier + halfHourMs))
    }

    func testAStartedMergeCostsTheCooldownUnlessItEndsInAZone() throws {
        let left = try withParts(5)
        XCTAssertEqual(left.startMerge("s", gear, .common, nowMs), .started)
        XCTAssertEqual(left.startMerge("s", gear, .common, nowMs), .alreadyDone)
        XCTAssertEqual(left.mergeCooldownLeftMs(nowMs), halfHourMs)
        let reopened = Economy(try EconomyData.config())
        try reopened.restore(try EconomyData.resaved(left))
        XCTAssertEqual(reopened.count(gear, .common), 5)
        XCTAssertEqual(reopened.merge("m", gear, .common, .purple, nowMs + 2000), .onCooldown(leftMs: halfHourMs - 2000))
        XCTAssertEqual(reopened.startMerge("s2", gear, .common, nowMs + 2000), .onCooldown(leftMs: halfHourMs - 2000))

        let hit = try withParts(5)
        _ = hit.startMerge("s", gear, .common, nowMs)
        XCTAssertEqual(hit.merge("m", gear, .common, .green, nowMs + 1500), .merged(partId: gear, tier: .rare, refunded: 0))
        XCTAssertEqual(hit.mergeCooldownLeftMs(nowMs + 1500), 0)

        let miss = try withParts(5)
        _ = miss.startMerge("s", gear, .common, nowMs)
        XCTAssertEqual(miss.merge("m", gear, .common, .miss, nowMs + 1800), .missed(readyAtMs: nowMs + 1800 + halfHourMs))
        XCTAssertEqual(miss.count(gear, .common), 5)

        let four = try withParts(4)
        XCTAssertEqual(four.startMerge("s", gear, .common, nowMs), .notEnough(have: 4))
        XCTAssertEqual(four.mergeCooldownLeftMs(nowMs), 0)
    }

    func testFourPartsOrTheTopTierCannotBeMerged() throws {
        let four = try withParts(4)
        XCTAssertFalse(four.canMerge(gear, .common, nowMs))
        XCTAssertEqual(four.merge("m", gear, .common, .purple, nowMs), .notEnough(have: 4))
        let top = try withParts(9, .epic)
        XCTAssertFalse(top.canMerge(gear, .epic, nowMs))
        XCTAssertEqual(top.merge("m", gear, .epic, .green, nowMs), .topTier)
        XCTAssertEqual(top.merge("m2", "turbo", .common, .green, nowMs), .unknownPart)
        XCTAssertEqual(top.count(gear, .epic), 9)
    }

    func testTheCooldownSurvivesASaveAndAnOldSaveHasNone() throws {
        let e = try withParts(5)
        _ = e.merge("m", gear, .common, .miss, nowMs)
        let back = try EconomyData.resaved(e)
        XCTAssertEqual(back, e.snapshot())
        let other = Economy(try EconomyData.config())
        try other.restore(back)
        XCTAssertEqual(other.mergeCooldownLeftMs(nowMs + 60_000), halfHourMs - 60_000)
        XCTAssertEqual(try EconomyData.saved("{\"balance\":1,\"parts\":{},\"shards\":{},\"consumables\":{},\"owned\":[]}").mergeReadyAtMs, 0)
    }

    func testBadMergeNumbersAreRefused() throws {
        let text = try EconomyData.economyText()
        let parts = try EconomyData.partsText()
        let broken = [
            text.replacingOccurrences(of: "\"purpleWidth\": 0.05", with: "\"purpleWidth\": 0.20"),
            text.replacingOccurrences(of: "\"purpleRefund\": 2", with: "\"purpleRefund\": 5"),
            text.replacingOccurrences(of: "\"greenFrom\": 0.25", with: "\"greenFrom\": 0.90"),
            text.replacingOccurrences(of: "\"partsNeeded\": 5", with: "\"partsNeeded\": 1"),
            text.replacingOccurrences(of: "\"cooldownMinutes\": 30", with: "\"cooldown\": 30")
        ]
        for bad in broken {
            XCTAssertNotEqual(bad, text)
            XCTAssertThrowsError(try EconomyLoader.fromJson(bad, parts))
        }
    }
}
