import GrandGearSim
import XCTest

final class EconomyKotlinTranscriptTests: XCTestCase {
    private let dayMs = EconomyData.dayMs
    private let hourMs = EconomyData.hourMs
    private let now = EconomyData.nowMs

    private func gifts(_ parts: [DailyGift]) -> String {
        parts.map { "\($0.partId):\($0.tier.rawValue)" }.joined(separator: ",")
    }

    private func show(_ c: BoxContents) -> String {
        "\(c.credits)|\(c.shards.joined(separator: ","))|\(c.consumables.map { $0.rawValue }.joined(separator: ","))|\(gifts(c.parts))"
    }

    private func show(_ grant: BoxGrant) -> String {
        switch grant {
        case .placed(let slot): return "placed \(slot)"
        case .queued: return "queued"
        case .noSlot: return "noslot"
        case .alreadyToday: return "today"
        case .alreadyDone: return "done"
        }
    }

    private func show(_ result: DailyResult) -> String {
        switch result {
        case .shard(let partId): return "shard \(partId)"
        case .parts(let parts, let credits): return "parts \(gifts(parts)) credits \(credits)"
        case .box(let grant): return "box \(show(grant))"
        case .alreadyToday: return "today"
        case .alreadyDone: return "done"
        }
    }

    private func show(_ result: BoxOpenResult) -> String {
        switch result {
        case .opened(let kind, let given, let stockCredits): return "opened \(kind.rawValue) \(show(given)) stock \(stockCredits)"
        case .notReady: return "notready"
        case .empty: return "empty"
        case .alreadyDone: return "done"
        }
    }

    private func show(_ result: BuyResult) -> String {
        switch result {
        case .bought(let partId, let price): return "Bought(partId=\(partId), price=\(price))"
        case .stockFull: return "StockFull"
        default: return "\(result)"
        }
    }

    private func show(_ result: MergeResult) -> String {
        if case .notEnough(let have) = result { return "NotEnough(have=\(have))" }
        return "\(result)"
    }

    private func zoneNumber(_ zone: MergeZone) -> Int {
        switch zone {
        case .miss: return 0
        case .green: return 1
        case .blue: return 2
        case .purple: return 3
        }
    }

    private func hex(_ value: Double) -> String {
        String(value.bitPattern, radix: 16)
    }

    private func transcript() throws -> [String] {
        let config = try EconomyData.config()
        var lines: [String] = []
        for seed in [0, 7, -9, Int64.max, Int64.min] {
            var shardsOnly = config
            shardsOnly.daily = [.shard]
            let e = Economy(shardsOnly, seed: seed)
            let run = (1...18).map { day -> String in
                if case .shard(let partId) = e.claimDaily("s\(day)", Int64(day), Int64(day) * dayMs) { return partId }
                return "?"
            }
            lines.append("shards \(seed): \(run.joined(separator: ","))")
        }
        for kind in BoxKind.allCases {
            for seed in [0, 1, 2, 3, 12345, -77, Int64.min] {
                lines.append("box \(kind.rawValue) \(seed): \(show(BoxRoll.contents(config.boxes.of(kind), config.dropParts, seed: seed)))")
            }
        }
        lines.append("sweepSteps \(config.merge.sweepSteps)")
        for seed in [Int64(0), 1, 42, -5] {
            let run = MergeRun(config.merge, seed: seed)
            lines.append("merge \(seed): \(hex(run.greenStart)) \(hex(run.blueStart)) \(hex(run.purpleStart))")
            let zones = stride(from: 0, through: config.merge.sweepSteps, by: 6).map {
                String(zoneNumber(MergeRun.replay(config.merge, seed: seed, pressAt: $0)))
            }
            lines.append("replay \(seed): \(zones.joined(separator: ","))")
        }
        for seed in [Int64(77), -3] {
            var small = config
            small.maxStock = 2
            let e = Economy(small, seed: seed)
            let day = now / dayMs
            for i in 1...16 {
                lines.append("daily \(seed) \(i): \(show(e.claimDaily("d\(i)", day + Int64(i), now + Int64(i) * dayMs)))")
            }
            let t = now + 16 * dayMs
            lines.append("racebox: \(show(e.grantRaceBox("rb", day + 16, t)))")
            lines.append("gold: \(show(e.grantBox("g1", .gold, t + 1000)))")
            lines.append("silver: \(show(e.grantBox("g2", .silver, t + 2000)))")
            lines.append("bronze: \(show(e.grantBox("g3", .bronze, t + 3000)))")
            lines.append("gold2: \(show(e.grantBox("g4", .gold, t + 4000)))")
            let races = (1...7).map { String(e.rewardRace("r\($0)", config.freeRaceReward, day + 16)) }
            lines.append("races: \(races.joined(separator: ","))")
            lines.append("win: \(e.rewardFirstWin("w"))")
            let first = show(e.buy("b1", "kaze_sx2", "ecu_connector"))
            let second = show(e.buy("b2", "kaze_sx2", "crank_kit"))
            lines.append("buy: \(first) \(second)")
            lines.append("left: \((0...3).map { String(e.boxLeftMs($0, t + 5000)) }.joined(separator: ","))")
            let later = t + 40 * hourMs
            for slot in 0...3 { lines.append("open \(slot): \(show(e.openBox("o\(slot)", slot, later)))") }
            lines.append("open again: \(show(e.openBox("oo", 0, later + 30 * hourMs)))")
            let started = show(e.startMerge("ms", "ecu_connector", .common, later))
            let merged = show(e.merge("mm", "ecu_connector", .common, .miss, later))
            lines.append("merge: \(started) \(merged)")
            lines.append("save \(seed): \(try EconomySave.toJson(e.snapshot()))")
        }
        return lines
    }

    func testEveryNumberMatchesTheTranscriptOfTheKotlinModel() throws {
        let expected = kotlinTranscript.split(separator: "\n").map(String.init)
        let actual = try transcript()
        XCTAssertEqual(actual.count, expected.count)
        for (ours, theirs) in zip(actual, expected) { XCTAssertEqual(ours, theirs) }
    }
}

private let kotlinTranscript = """
shards 0: ecu_connector,ecu_connector,suspension_spring,final_drive_gear,suspension_spring,final_drive_gear,final_drive_gear,suspension_spring,ecu_connector,ecu_connector,ecu_connector,suspension_spring,final_drive_gear,suspension_spring,final_drive_gear,final_drive_gear,suspension_spring,ecu_connector
shards 7: ecu_connector,suspension_spring,final_drive_gear,final_drive_gear,suspension_spring,suspension_spring,ecu_connector,ecu_connector,final_drive_gear,ecu_connector,suspension_spring,final_drive_gear,final_drive_gear,suspension_spring,suspension_spring,ecu_connector,ecu_connector,final_drive_gear
shards -9: suspension_spring,ecu_connector,final_drive_gear,final_drive_gear,ecu_connector,ecu_connector,suspension_spring,suspension_spring,final_drive_gear,suspension_spring,ecu_connector,final_drive_gear,final_drive_gear,ecu_connector,ecu_connector,suspension_spring,suspension_spring,final_drive_gear
shards 9223372036854775807: ecu_connector,suspension_spring,final_drive_gear,final_drive_gear,suspension_spring,suspension_spring,ecu_connector,ecu_connector,final_drive_gear,ecu_connector,suspension_spring,final_drive_gear,final_drive_gear,suspension_spring,suspension_spring,ecu_connector,ecu_connector,final_drive_gear
shards -9223372036854775808: suspension_spring,suspension_spring,suspension_spring,ecu_connector,final_drive_gear,ecu_connector,final_drive_gear,final_drive_gear,ecu_connector,suspension_spring,suspension_spring,suspension_spring,ecu_connector,final_drive_gear,ecu_connector,final_drive_gear,final_drive_gear,ecu_connector
box BRONZE 0: 133|ecu_connector||
box BRONZE 1: 107|ecu_connector||
box BRONZE 2: 172|final_drive_gear||
box BRONZE 3: 175|final_drive_gear||
box BRONZE 12345: 170|final_drive_gear||
box BRONZE -77: 152|suspension_spring||
box BRONZE -9223372036854775808: 177|final_drive_gear||
box SILVER 0: 0|ecu_connector,ecu_connector|EXTRA_TRY|
box SILVER 1: 0|suspension_spring,ecu_connector|EXTRA_TRY|final_drive_gear:0
box SILVER 2: 0|suspension_spring,final_drive_gear|EXTRA_TRY|ecu_connector:0
box SILVER 3: 0|final_drive_gear,final_drive_gear|INSURANCE|
box SILVER 12345: 0|final_drive_gear,final_drive_gear|INSURANCE|
box SILVER -77: 0|suspension_spring,suspension_spring|EXTRA_TRY|
box SILVER -9223372036854775808: 0|ecu_connector,final_drive_gear|INSURANCE|
box GOLD 0: 0||EXTRA_TRY|ecu_connector:0
box GOLD 1: 0||INSURANCE|ecu_connector:0
box GOLD 2: 0||EXTRA_TRY|final_drive_gear:0
box GOLD 3: 0||INSURANCE|final_drive_gear:0
box GOLD 12345: 0||INSURANCE|final_drive_gear:0,ecu_connector:1
box GOLD -77: 0||EXTRA_TRY|suspension_spring:0
box GOLD -9223372036854775808: 0||EXTRA_TRY|final_drive_gear:0,ecu_connector:1
sweepSteps 216
merge 0: 3fdfd70a3d70a3d8 3fe36191148fd9fe 3fe5da272862f59a
replay 0: 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,3,3,1,1,0,0,0,0,0,0,0,0
merge 1: 3fe0ed916872b021 3fe4a2877ee4e26d 3fe58db8bac710cb
replay 1: 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,2,3,2,2,2,1,0,0,0,0,0,0,0
merge 42: 3fe04b5dcc63f141 3fe117d6b65a9a80 3fe3ea5f84cad57c
replay 42: 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,2,2,2,3,3,1,1,1,1,1,0,0,0,0,0,0,0
merge -5: 3fe0db22d0e56042 3fe1209aaa3ad18e 3fe3f78feef5ec82
replay -5: 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,2,2,2,3,3,1,1,1,1,1,0,0,0,0,0,0,0
daily 77 1: shard suspension_spring
daily 77 2: shard final_drive_gear
daily 77 3: shard ecu_connector
daily 77 4: shard final_drive_gear
daily 77 5: parts final_drive_gear:0 credits 0
daily 77 6: box placed 0
daily 77 7: parts ecu_connector:0,ecu_connector:0 credits 0
daily 77 8: shard ecu_connector
daily 77 9: shard suspension_spring
daily 77 10: shard ecu_connector
daily 77 11: shard suspension_spring
daily 77 12: parts final_drive_gear:0 credits 0
daily 77 13: box placed 1
daily 77 14: parts  credits 1100
daily 77 15: shard final_drive_gear
daily 77 16: shard suspension_spring
racebox: placed 2
gold: placed 3
silver: queued
bronze: noslot
gold2: queued
races: 100,100,100,100,100,0,0
win: 450
buy: StockFull Bought(partId=crank_kit, price=1300)
left: 0,0,3595000,28800000
open 0: opened SILVER 0|final_drive_gear,suspension_spring|INSURANCE| stock 0
open 1: opened SILVER 0|suspension_spring,suspension_spring|EXTRA_TRY| stock 0
open 2: opened BRONZE 107|final_drive_gear|| stock 0
open 3: opened GOLD 0||INSURANCE| stock 2200
open again: opened SILVER 0|ecu_connector,ecu_connector|INSURANCE| stock 0
merge: NotEnough(have=2) NotEnough(have=2)
save 77: {"balance":4057,"parts":{"crank_kit":[1,0,0],"ecu_connector":[2,0,0],"final_drive_gear":[2,0,0]},"shards":{"ecu_connector":5,"final_drive_gear":5,"suspension_spring":7},"consumables":{"EXTRA_TRY":1,"INSURANCE":3},"owned":["kaze_sx2"],"seed":"77","dailyClaims":16,"claimedDay":20779,"shardsGiven":10,"raceDay":20779,"racesToday":7,"mergeReadyAtMs":0,"boxes":[null,{"kind":"GOLD","seed":"-2331814127291519237","grantedAt":1795526400000,"readyAt":1795566000000},null,null],"boxQueue":[],"boxesGranted":6,"bronzeDay":20779}
daily -3 1: shard final_drive_gear
daily -3 2: shard suspension_spring
daily -3 3: shard suspension_spring
daily -3 4: shard ecu_connector
daily -3 5: parts suspension_spring:0 credits 0
daily -3 6: box placed 0
daily -3 7: parts final_drive_gear:0,ecu_connector:0 credits 0
daily -3 8: shard ecu_connector
daily -3 9: shard final_drive_gear
daily -3 10: shard final_drive_gear
daily -3 11: shard suspension_spring
daily -3 12: parts ecu_connector:0 credits 0
daily -3 13: box placed 1
daily -3 14: parts final_drive_gear:1 credits 0
daily -3 15: shard ecu_connector
daily -3 16: shard final_drive_gear
racebox: placed 2
gold: placed 3
silver: queued
bronze: noslot
gold2: queued
races: 100,100,100,100,100,0,0
win: 450
buy: StockFull Bought(partId=crank_kit, price=1300)
left: 0,0,3595000,28800000
open 0: opened SILVER 0|ecu_connector,final_drive_gear|INSURANCE| stock 0
open 1: opened SILVER 0|suspension_spring,suspension_spring|EXTRA_TRY| stock 0
open 2: opened BRONZE 105|ecu_connector|| stock 0
open 3: opened GOLD 0||EXTRA_TRY|suspension_spring:0 stock 0
open again: opened SILVER 0|ecu_connector,final_drive_gear|EXTRA_TRY| stock 0
merge: NotEnough(have=2) NotEnough(have=2)
save -3: {"balance":755,"parts":{"crank_kit":[1,0,0],"ecu_connector":[2,0,0],"final_drive_gear":[1,1,0],"suspension_spring":[2,0,0]},"shards":{"ecu_connector":6,"final_drive_gear":6,"suspension_spring":5},"consumables":{"EXTRA_TRY":3,"INSURANCE":1},"owned":["kaze_sx2"],"seed":"-3","dailyClaims":16,"claimedDay":20779,"shardsGiven":10,"raceDay":20779,"racesToday":7,"mergeReadyAtMs":0,"boxes":[null,{"kind":"GOLD","seed":"-2331814127291519317","grantedAt":1795526400000,"readyAt":1795566000000},null,null],"boxQueue":[],"boxesGranted":6,"bronzeDay":20779}
"""
