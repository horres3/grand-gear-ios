import GrandGearSim
import XCTest

final class GearboxKotlinTranscriptTests: XCTestCase {
    private let ids = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]

    private func hex(_ value: Double) -> String {
        String(value.bitPattern, radix: 16)
    }

    private func hex(_ hash: Int64) -> String {
        String(UInt64(bitPattern: hash), radix: 16)
    }

    private func list(_ values: [Double]) -> String {
        values.map(hex).joined(separator: ",")
    }

    private func play(_ cfg: GearboxConfig, _ seed: Int64, _ shifts: Int, _ tier: PartTier, _ extra: Int, _ plan: String) throws -> GearboxRun {
        let run = try GearboxRun(cfg, seed: seed, shifts: shifts, tier: tier, extraAttempts: extra)
        let wants = Array(plan)
        var i = 0
        while !run.finished && run.totalSteps < 100_000 {
            let want: Character = i < wants.count ? wants[i] : "N"
            let press: Bool
            switch want {
            case "R": press = run.zone == .red
            case "G": press = run.zone == .grey
            case "B": press = run.zone == .blue
            case "P": press = run.zone == .purple
            default: press = false
            }
            if press { i += 1 }
            run.step(press: press)
        }
        return run
    }

    private func show(_ tag: String, _ r: GearboxRun) -> String {
        "\(tag): outcome \(r.outcome.rawValue) hits \(r.hits.map { String($0.rawValue) }.joined(separator: ",")) shift \(r.shift) steps \(r.steps) "
            + "total \(r.totalSteps) left \(r.attemptsLeft) last \(r.lastPress?.rawValue ?? -1) share \(hex(r.share)) pos \(hex(r.position))"
    }

    private func transcript() throws -> [String] {
        let cfg = try GearboxLoader.fromJson(try SharedData.text("assets/tune/gearbox.json"))
        let suspension = try SharedData.suspension()
        var lines = ["redStart \(hex(cfg.redStart)) sweeps " + (0...6).map { String(cfg.sweepSteps($0)) }.joined(separator: ",")]
        for tier in PartTier.allCases {
            lines.append(
                "tier \(tier.rawValue): blue \(hex(cfg.blueWidthFor(tier))) purple \(hex(cfg.purpleWidthFor(tier))) start \(hex(cfg.blueStartFor(tier)))"
            )
        }
        let seeds: [Int64] = [1, 2, 3, 9, 77, -1, .min, .max, 123_456_789_012_345]
        let plans = ["", "R", "G", "GG", "GB", "BBBB", "PPPP", "PPPB", "PPBB", "BPPP", "GPPPB", "PPR", "BBBBB", "PPPPB", "PGGPP"]
        for seed in seeds {
            for tier in PartTier.allCases {
                for shifts in [1, 4, 5] {
                    let tag = "seed \(seed) tier \(tier.rawValue) shifts \(shifts)"
                    let run = try GearboxRun(cfg, seed: seed, shifts: shifts, tier: tier)
                    lines.append("\(tag) purples " + list((0..<shifts).map { run.purpleStart($0) }))
                    var h: Int64 = 0
                    while !run.finished {
                        run.step(press: false)
                        h = h &* 31 &+ Int64(run.zone.rawValue)
                        h = h &* 31 &+ Int64(bitPattern: run.position.bitPattern)
                    }
                    lines.append("\(tag) idle hash \(hex(h)) total \(run.totalSteps)")
                    for plan in plans { lines.append(show("\(tag) plan \(plan)", try play(cfg, seed, shifts, tier, 0, plan))) }
                    lines.append(show("\(tag) extra GG", try play(cfg, seed, shifts, tier, 1, "GG")))
                    lines.append(show("\(tag) extra GGG", try play(cfg, seed, shifts, tier, 1, "GGG")))
                }
            }
        }
        for id in ids {
            let car = try SharedData.car(id)
            try cfg.check(car)
            for share in [0.0, cfg.blueShare, cfg.purpleShare, 0.7, 1.0] {
                let t = try GearboxCheck.shareGears(car, share: share)
                let tuned = try GearboxCheck.withShare(car, share: share)
                let half = try simulate(tuned, RaceInput(), distanceM: Sim.halfMileM, suspension: suspension)
                let mile = try simulate(tuned, RaceInput(), distanceM: Sim.mileM, suspension: suspension)
                lines.append(
                    "\(id) share \(hex(share)): \(list(t.gearRatios)) / \(hex(t.finalDrive)) half \(hex(try XCTUnwrap(half.timeFinish))) "
                        + "mile \(hex(try XCTUnwrap(mile.timeFinish))) sixty \(hex(try XCTUnwrap(half.time60ft))) speed \(hex(half.finishSpeedMs))"
                )
            }
        }
        return lines
    }

    func testEveryNumberMatchesTheTranscriptOfTheKotlinModel() throws {
        let expected = kotlinTranscript.split(separator: "\n").map(String.init)
        let actual = try transcript()
        XCTAssertEqual(actual.count, expected.count)
        for (ours, theirs) in zip(actual, expected) { XCTAssertEqual(ours, theirs) }
    }

    private let kotlinTranscript = """
redStart 3fed70a3d70a3d71 sweeps 288,245,208,177,150,128,109
tier 0: blue 3fcc28f5c28f5c29 purple 3faeb851eb851eb8 start 3fe6666666666667
tier 1: blue 3fd3333333333333 purple 3faeb851eb851eb8 start 3fe3d70a3d70a3d8
tier 2: blue 3fcc28f5c28f5c29 purple 3fb999999999999a start 3fe6666666666667
seed 1 tier 0 shifts 1 purples 3fea7f3cf70153be
seed 1 tier 0 shifts 1 idle hash 3e9ab55e83f0e55d total 288
seed 1 tier 0 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 0 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 1 tier 0 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 0 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 239 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 239 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 239 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 240 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 239 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 239 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 239 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 0 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 4 purples 3fea7f3cf70153be,3feb09c7ffde7212,3fe7b84db9c7368b,3fe8d0aaa7ded6bb
seed 1 tier 0 shifts 4 idle hash 3e9ab55e83f0e55d total 288
seed 1 tier 0 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 0 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 1 tier 0 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 0 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 1 tier 0 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 1 tier 0 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 740 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 0 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 727 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 0 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 719 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 1 tier 0 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 704 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 0 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 728 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 0 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 639 left 2 last 0 share 0 pos 3fed762762762762
seed 1 tier 0 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 1 tier 0 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 740 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 0 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 241 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 1 tier 0 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 0 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 5 purples 3fea7f3cf70153be,3feb09c7ffde7212,3fe7b84db9c7368b,3fe8d0aaa7ded6bb,3fe9fd1569f49061
seed 1 tier 0 shifts 5 idle hash 3e9ab55e83f0e55d total 288
seed 1 tier 0 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 0 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 1 tier 0 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 0 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 0 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 1 tier 0 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 0 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 890 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 0 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 877 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 0 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 869 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 0 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 854 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 0 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 878 left 1 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 0 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 639 left 2 last 0 share 0 pos 3fed762762762762
seed 1 tier 0 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 1 tier 0 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 846 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 1 tier 0 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 241 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 1 tier 0 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 0 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 purples 3fe9fc4c165907da
seed 1 tier 1 shifts 1 idle hash b8aa9674c41c6847 total 288
seed 1 tier 1 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 1 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 1 tier 1 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 1 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 181 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 236 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 1 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 4 purples 3fe9fc4c165907da,3feacc1ca3a4b558,3fe5d1e53a81dc0f,3fe776709fa54c56
seed 1 tier 1 shifts 4 idle hash b8aa9674c41c6847 total 288
seed 1 tier 1 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 1 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 1 tier 1 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 1 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 1 tier 1 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 1 tier 1 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 715 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 1 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 695 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 1 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 682 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 1 tier 1 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 660 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 1 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 696 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 1 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 633 left 2 last 0 share 0 pos 3fed762762762762
seed 1 tier 1 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 1 tier 1 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 715 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 1 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 237 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 1 tier 1 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 1 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 5 purples 3fe9fc4c165907da,3feacc1ca3a4b558,3fe5d1e53a81dc0f,3fe776709fa54c56,3fe93910c2c5e2ce
seed 1 tier 1 shifts 5 idle hash b8aa9674c41c6847 total 288
seed 1 tier 1 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 1 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 1 tier 1 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 1 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 1 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 1 tier 1 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 724 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 1 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 865 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 1 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 845 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 1 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 832 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 1 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 810 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 1 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 846 left 1 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 1 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 633 left 2 last 0 share 0 pos 3fed762762762762
seed 1 tier 1 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 668 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 1 tier 1 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 809 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 1 tier 1 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 237 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 1 tier 1 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 1 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 purples 3fe9790752da9868
seed 1 tier 2 shifts 1 idle hash 387513a4f1550a32 total 288
seed 1 tier 2 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 2 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 1 tier 2 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 2 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 230 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 230 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 230 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 231 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 230 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 230 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 230 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 2 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 4 purples 3fe9790752da9868,3fe9e0ef99806f27,3fe763d3e4ef0282,3fe836199780baa6
seed 1 tier 2 shifts 4 idle hash 387513a4f1550a32 total 288
seed 1 tier 2 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 2 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 1 tier 2 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 2 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 1 tier 2 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 1 tier 2 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 717 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 2 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 707 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 2 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 701 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 1 tier 2 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 690 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 2 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 708 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 2 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 621 left 2 last 0 share 0 pos 3fed762762762762
seed 1 tier 2 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 1 tier 2 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 717 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 1 tier 2 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 232 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 1 tier 2 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 2 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 5 purples 3fe9790752da9868,3fe9e0ef99806f27,3fe763d3e4ef0282,3fe836199780baa6,3fe91769a91105e2
seed 1 tier 2 shifts 5 idle hash 387513a4f1550a32 total 288
seed 1 tier 2 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 2 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 1 tier 2 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 2 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 1 tier 2 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 1 tier 2 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 2 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 867 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 2 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 857 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 2 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 851 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 2 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 840 left 2 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 2 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 858 left 1 last 0 share 0 pos 3ff00da740da740e
seed 1 tier 2 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 621 left 2 last 0 share 0 pos 3fed762762762762
seed 1 tier 2 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 1 tier 2 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 823 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 1 tier 2 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 232 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 1 tier 2 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 1 tier 2 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 purples 3fe7c19c17225b75
seed 2 tier 0 shifts 1 idle hash 73c17a0f68d7eefe total 288
seed 2 tier 0 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 0 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 2 tier 0 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 0 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 215 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 215 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 215 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 216 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 215 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 215 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 215 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 0 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 4 purples 3fe7c19c17225b75,3fea41a261bf37ba,3fe866e43aa79bbc,3feb24c8366516dc
seed 2 tier 0 shifts 4 idle hash 73c17a0f68d7eefe total 288
seed 2 tier 0 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 0 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 2 tier 0 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 0 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 2 tier 0 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 2 tier 0 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 728 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 0 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 702 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 0 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 689 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 2 tier 0 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 716 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 0 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 703 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 0 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 609 left 2 last 0 share 0 pos 3fed762762762762
seed 2 tier 0 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 2 tier 0 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 728 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 0 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 217 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 2 tier 0 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 0 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 5 purples 3fe7c19c17225b75,3fea41a261bf37ba,3fe866e43aa79bbc,3feb24c8366516dc,3fe86573215fcc19
seed 2 tier 0 shifts 5 idle hash 73c17a0f68d7eefe total 288
seed 2 tier 0 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 0 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 2 tier 0 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 0 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 0 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 2 tier 0 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 0 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 878 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 0 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 852 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 0 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 839 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 0 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 866 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 0 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 853 left 1 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 0 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 609 left 2 last 0 share 0 pos 3fed762762762762
seed 2 tier 0 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 2 tier 0 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 834 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 2 tier 0 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 217 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 2 tier 0 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 0 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 purples 3fe5dfdac68a936d
seed 2 tier 1 shifts 1 idle hash d0c2021721ca0987 total 288
seed 2 tier 1 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 1 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 2 tier 1 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 1 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 181 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 198 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 198 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 198 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 199 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 198 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 198 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 198 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 1 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 4 purples 3fe5dfdac68a936d,3fe99fe43675ddd4,3fe6d7c6fbd273d7,3feaf49cf56eac87
seed 2 tier 1 shifts 4 idle hash d0c2021721ca0987 total 288
seed 2 tier 1 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 1 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 2 tier 1 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 1 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 2 tier 1 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 2 tier 1 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 694 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 1 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 655 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 1 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 636 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 2 tier 1 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 676 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 1 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 656 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 1 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 587 left 2 last 0 share 0 pos 3fed762762762762
seed 2 tier 1 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 2 tier 1 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 694 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 1 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 200 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 2 tier 1 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 1 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 5 purples 3fe5dfdac68a936d,3fe99fe43675ddd4,3fe6d7c6fbd273d7,3feaf49cf56eac87,3fe6d59d55e6bc63
seed 2 tier 1 shifts 5 idle hash d0c2021721ca0987 total 288
seed 2 tier 1 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 1 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 2 tier 1 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 1 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 1 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 2 tier 1 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 724 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 1 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 844 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 1 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 805 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 1 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 786 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 1 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 826 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 1 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 806 left 1 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 1 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 587 left 2 last 0 share 0 pos 3fed762762762762
seed 2 tier 1 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 668 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 2 tier 1 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 788 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 2 tier 1 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 200 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 2 tier 1 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 1 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 purples 3fe76aceaaf35e32
seed 2 tier 2 shifts 1 idle hash a753007e8988a4b2 total 288
seed 2 tier 2 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 2 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 2 tier 2 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 2 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 212 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 212 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 212 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 213 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 212 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 212 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 212 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 2 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 4 purples 3fe76aceaaf35e32,3fe94ad362e90365,3fe7e6c4c5974e66,3fe9f52fc2656abe
seed 2 tier 2 shifts 4 idle hash a753007e8988a4b2 total 288
seed 2 tier 2 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 2 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 2 tier 2 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 2 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 2 tier 2 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 2 tier 2 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 708 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 2 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 688 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 2 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 679 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 2 tier 2 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 699 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 2 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 689 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 2 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 599 left 2 last 0 share 0 pos 3fed762762762762
seed 2 tier 2 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 2 tier 2 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 708 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 2 tier 2 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 214 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 2 tier 2 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 2 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 5 purples 3fe76aceaaf35e32,3fe94ad362e90365,3fe7e6c4c5974e66,3fe9f52fc2656abe,3fe7e5aff2a172ac
seed 2 tier 2 shifts 5 idle hash a753007e8988a4b2 total 288
seed 2 tier 2 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 2 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 2 tier 2 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 2 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 2 tier 2 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 2 tier 2 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 2 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 858 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 2 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 838 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 2 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 829 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 2 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 849 left 2 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 2 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 839 left 1 last 0 share 0 pos 3ff00da740da740e
seed 2 tier 2 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 599 left 2 last 0 share 0 pos 3fed762762762762
seed 2 tier 2 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 2 tier 2 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 814 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 2 tier 2 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 214 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 2 tier 2 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 2 tier 2 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 purples 3fe68123810e885a
seed 3 tier 0 shifts 1 idle hash 54a26552335b09be total 288
seed 3 tier 0 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 0 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 3 tier 0 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 0 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 205 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 0 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 4 purples 3fe68123810e885a,3fea0a958537e2c6,3fe6fd651b0ccbc1,3fe9183b60285ec4
seed 3 tier 0 shifts 4 idle hash 54a26552335b09be total 288
seed 3 tier 0 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 0 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 3 tier 0 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 0 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 3 tier 0 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 3 tier 0 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 694 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 0 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 679 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 0 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 676 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 3 tier 0 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 693 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 0 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 680 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 0 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 596 left 2 last 0 share 0 pos 3fed762762762762
seed 3 tier 0 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 3 tier 0 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 694 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 0 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 206 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 3 tier 0 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 0 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 5 purples 3fe68123810e885a,3fea0a958537e2c6,3fe6fd651b0ccbc1,3fe9183b60285ec4,3fe8008637bd05b0
seed 3 tier 0 shifts 5 idle hash 54a26552335b09be total 288
seed 3 tier 0 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 0 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 3 tier 0 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 0 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 0 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 3 tier 0 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 0 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 844 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 0 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 829 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 0 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 826 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 0 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 843 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 0 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 830 left 1 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 0 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 596 left 2 last 0 share 0 pos 3fed762762762762
seed 3 tier 0 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 3 tier 0 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 800 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 3 tier 0 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 206 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 3 tier 0 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 0 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 purples 3fe3ff25e56cd6c4
seed 3 tier 1 shifts 1 idle hash 3c5c43c4847995c7 total 288
seed 3 tier 1 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 1 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 3 tier 1 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 1 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 181 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 181 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 181 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 181 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 182 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 181 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 181 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 181 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 1 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 4 purples 3fe3ff25e56cd6c4,3fe94d50ebaade66,3fe4b9884c6a3bdf,3fe7e1c9b4139864
seed 3 tier 1 shifts 4 idle hash 3c5c43c4847995c7 total 288
seed 3 tier 1 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 1 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 3 tier 1 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 1 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 3 tier 1 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 3 tier 1 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 645 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 1 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 623 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 1 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 617 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 3 tier 1 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 644 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 1 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 624 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 1 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 568 left 2 last 0 share 0 pos 3fed762762762762
seed 3 tier 1 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 3 tier 1 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 645 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 1 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 183 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 3 tier 1 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 1 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 5 purples 3fe3ff25e56cd6c4,3fe94d50ebaade66,3fe4b9884c6a3bdf,3fe7e1c9b4139864,3fe63e39f77292c6
seed 3 tier 1 shifts 5 idle hash 3c5c43c4847995c7 total 288
seed 3 tier 1 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 1 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 3 tier 1 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 1 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 1 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 3 tier 1 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 724 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 1 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 795 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 1 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 773 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 1 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 767 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 1 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 794 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 1 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 774 left 1 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 1 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 568 left 2 last 0 share 0 pos 3fed762762762762
seed 3 tier 1 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 668 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 3 tier 1 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 739 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 3 tier 1 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 183 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 3 tier 1 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 1 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 purples 3fe67a743a647fdd
seed 3 tier 2 shifts 1 idle hash aace0032bd5639f2 total 288
seed 3 tier 2 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 2 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 3 tier 2 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 2 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 233 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 232 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 203 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 203 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 203 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 232 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 204 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 203 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 232 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 203 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 203 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 2 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 4 purples 3fe67a743a647fdd,3fe92189bd8383ae,3fe6d7a56de3326a,3fe86bc621b7e0ad
seed 3 tier 2 shifts 4 idle hash aace0032bd5639f2 total 288
seed 3 tier 2 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 2 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 3 tier 2 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 2 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 478 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 3 tier 2 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 677 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 3 tier 2 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 681 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 2 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 670 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 2 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 668 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 3 tier 2 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 710 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 2 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 671 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 2 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 588 left 2 last 0 share 0 pos 3fed762762762762
seed 3 tier 2 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 677 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 3 tier 2 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 681 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 3 tier 2 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 205 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 3 tier 2 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 2 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 5 purples 3fe67a743a647fdd,3fe92189bd8383ae,3fe6d7a56de3326a,3fe86bc621b7e0ad,3fe799fe43675dde
seed 3 tier 2 shifts 5 idle hash aace0032bd5639f2 total 288
seed 3 tier 2 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 2 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 3 tier 2 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 2 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 3 tier 2 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 478 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 3 tier 2 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 827 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 2 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 831 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 2 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 820 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 2 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 818 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 2 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 860 left 2 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 2 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 821 left 1 last 0 share 0 pos 3ff00da740da740e
seed 3 tier 2 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 588 left 2 last 0 share 0 pos 3fed762762762762
seed 3 tier 2 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 783 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 3 tier 2 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 787 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 3 tier 2 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 205 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 3 tier 2 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 3 tier 2 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 purples 3fea01cd5f99c38c
seed 9 tier 0 shifts 1 idle hash 236291806c50e9fe total 288
seed 9 tier 0 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 0 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9 tier 0 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 0 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 236 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 235 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 0 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 4 purples 3fea01cd5f99c38c,3fe8fadf2ecf2065,3fe72239e6ab9b24,3fe88dd1e53a81dd
seed 9 tier 0 shifts 4 idle hash 236291806c50e9fe total 288
seed 9 tier 0 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 0 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9 tier 0 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 0 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9 tier 0 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9 tier 0 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 715 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 0 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 703 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 0 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 699 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9 tier 0 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 683 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 0 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 704 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 0 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 619 left 2 last 0 share 0 pos 3fed762762762762
seed 9 tier 0 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9 tier 0 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 715 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 0 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 237 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9 tier 0 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 0 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 5 purples 3fea01cd5f99c38c,3fe8fadf2ecf2065,3fe72239e6ab9b24,3fe88dd1e53a81dd,3fea428d434a01ac
seed 9 tier 0 shifts 5 idle hash 236291806c50e9fe total 288
seed 9 tier 0 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 0 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9 tier 0 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 0 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 0 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9 tier 0 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 0 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 865 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 0 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 853 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 0 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 849 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 0 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 833 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 0 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 854 left 1 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 0 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 619 left 2 last 0 share 0 pos 3fed762762762762
seed 9 tier 0 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 9 tier 0 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 821 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 9 tier 0 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 237 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9 tier 0 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 0 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 purples 3fe94024b33daf8f
seed 9 tier 1 shifts 1 idle hash cd64a35bf5eadd26 total 288
seed 9 tier 1 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 1 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9 tier 1 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 1 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 181 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 228 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 228 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 228 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 229 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 228 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 228 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 228 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 1 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 4 purples 3fe94024b33daf8f,3fe7b5bf6a0dbad4,3fe4f0c77dd872f4,3fe7122b7baecd08
seed 9 tier 1 shifts 4 idle hash cd64a35bf5eadd26 total 288
seed 9 tier 1 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 1 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9 tier 1 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 1 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9 tier 1 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9 tier 1 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 677 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 1 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 659 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 1 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 652 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9 tier 1 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 629 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 1 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 660 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 1 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 603 left 2 last 0 share 0 pos 3fed762762762762
seed 9 tier 1 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9 tier 1 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 677 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 1 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 230 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9 tier 1 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 1 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 5 purples 3fe94024b33daf8f,3fe7b5bf6a0dbad4,3fe4f0c77dd872f4,3fe7122b7baecd08,3fe9a14488c60cc0
seed 9 tier 1 shifts 5 idle hash cd64a35bf5eadd26 total 288
seed 9 tier 1 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 1 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9 tier 1 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 1 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 1 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9 tier 1 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 724 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 1 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 827 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 1 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 809 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 1 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 802 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 1 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 779 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 1 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 810 left 1 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 1 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 603 left 2 last 0 share 0 pos 3fed762762762762
seed 9 tier 1 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 668 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 9 tier 1 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 771 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 9 tier 1 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 230 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9 tier 1 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 1 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 purples 3fe91af3a14cec42
seed 9 tier 2 shifts 1 idle hash 9f0c8dc4bea66bf2 total 288
seed 9 tier 2 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 2 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9 tier 2 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 2 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 227 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 227 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 227 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 228 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 227 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 227 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 227 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 2 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 4 purples 3fe91af3a14cec42,3fe855c0fcb4f1e5,3fe6f345069a4df5,3fe803f705857aff
seed 9 tier 2 shifts 4 idle hash 9f0c8dc4bea66bf2 total 288
seed 9 tier 2 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 2 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9 tier 2 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 2 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9 tier 2 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9 tier 2 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 698 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 2 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 689 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 2 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 686 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9 tier 2 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 674 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 2 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 690 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 2 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 606 left 2 last 0 share 0 pos 3fed762762762762
seed 9 tier 2 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9 tier 2 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 698 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9 tier 2 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 229 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9 tier 2 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 2 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 5 purples 3fe91af3a14cec42,3fe855c0fcb4f1e5,3fe6f345069a4df5,3fe803f705857aff,3fe94b838c111adb
seed 9 tier 2 shifts 5 idle hash 9f0c8dc4bea66bf2 total 288
seed 9 tier 2 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 2 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9 tier 2 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 2 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9 tier 2 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9 tier 2 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 2 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 848 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 2 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 839 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 2 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 836 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 2 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 824 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 2 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 840 left 1 last 0 share 0 pos 3ff00da740da740e
seed 9 tier 2 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 606 left 2 last 0 share 0 pos 3fed762762762762
seed 9 tier 2 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 9 tier 2 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 804 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 9 tier 2 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 229 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9 tier 2 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9 tier 2 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 purples 3fe75ff609dcf895
seed 77 tier 0 shifts 1 idle hash c33c9c6d7f79435d total 288
seed 77 tier 0 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 0 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 77 tier 0 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 0 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 212 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 0 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 4 purples 3fe75ff609dcf895,3fe74fb549f94856,3feb1572580c3090,3feb063e07a28bb1
seed 77 tier 0 shifts 4 idle hash c33c9c6d7f79435d total 288
seed 77 tier 0 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 0 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 77 tier 0 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 0 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 77 tier 0 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 77 tier 0 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 717 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 0 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 692 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 0 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 662 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 77 tier 0 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 709 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 0 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 693 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 0 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 582 left 2 last 0 share 0 pos 3fed762762762762
seed 77 tier 0 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 77 tier 0 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 717 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 0 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 213 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 77 tier 0 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 0 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 5 purples 3fe75ff609dcf895,3fe74fb549f94856,3feb1572580c3090,3feb063e07a28bb1,3fe98a86d71f3627
seed 77 tier 0 shifts 5 idle hash c33c9c6d7f79435d total 288
seed 77 tier 0 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 0 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 77 tier 0 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 0 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 0 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 77 tier 0 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 0 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 867 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 0 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 842 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 0 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 812 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 0 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 859 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 0 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 843 left 1 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 0 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 582 left 2 last 0 share 0 pos 3fed762762762762
seed 77 tier 0 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 77 tier 0 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 823 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 77 tier 0 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 213 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 77 tier 0 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 0 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 purples 3fe54d61b2a27f1c
seed 77 tier 1 shifts 1 idle hash cc21e0d7f02d12c7 total 288
seed 77 tier 1 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 1 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 77 tier 1 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 1 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 181 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 193 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 193 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 193 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 194 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 193 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 193 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 193 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 1 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 4 purples 3fe54d61b2a27f1c,3fe5350092ccf6bf,3feadd9c27e95316,3feac6cdaf4adbc7
seed 77 tier 1 shifts 4 idle hash cc21e0d7f02d12c7 total 288
seed 77 tier 1 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 1 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 77 tier 1 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 1 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 77 tier 1 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 77 tier 1 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 681 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 1 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 643 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 1 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 597 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 77 tier 1 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 668 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 1 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 644 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 1 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 548 left 2 last 0 share 0 pos 3fed762762762762
seed 77 tier 1 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 77 tier 1 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 681 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 1 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 195 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 77 tier 1 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 1 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 5 purples 3fe54d61b2a27f1c,3fe5350092ccf6bf,3feadd9c27e95316,3feac6cdaf4adbc7,3fe88d3ae685db78
seed 77 tier 1 shifts 5 idle hash cc21e0d7f02d12c7 total 288
seed 77 tier 1 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 1 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 77 tier 1 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 1 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 1 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 77 tier 1 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 724 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 1 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 831 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 1 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 793 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 1 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 747 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 1 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 818 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 1 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 794 left 1 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 1 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 548 left 2 last 0 share 0 pos 3fed762762762762
seed 77 tier 1 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 668 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 77 tier 1 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 775 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 77 tier 1 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 195 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 77 tier 1 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 1 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 purples 3fe7219220ff5409
seed 77 tier 2 shifts 1 idle hash e96510d7175c2672 total 288
seed 77 tier 2 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 2 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 77 tier 2 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 2 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 209 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 209 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 209 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 210 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 209 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 209 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 209 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 2 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 4 purples 3fe7219220ff5409,3fe7156191148fdb,3fe9e9af5ba2be06,3fe9de481f53825f
seed 77 tier 2 shifts 4 idle hash e96510d7175c2672 total 288
seed 77 tier 2 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 2 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 77 tier 2 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 2 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 77 tier 2 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 77 tier 2 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 700 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 2 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 681 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 2 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 659 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 77 tier 2 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 694 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 2 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 682 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 2 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 579 left 2 last 0 share 0 pos 3fed762762762762
seed 77 tier 2 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 77 tier 2 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 700 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 77 tier 2 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 211 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 77 tier 2 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 2 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 5 purples 3fe7219220ff5409,3fe7156191148fdb,3fe9e9af5ba2be06,3fe9de481f53825f,3fe8c17ebaf10237
seed 77 tier 2 shifts 5 idle hash e96510d7175c2672 total 288
seed 77 tier 2 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 2 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 77 tier 2 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 2 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 77 tier 2 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 77 tier 2 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 2 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 850 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 2 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 831 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 2 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 809 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 2 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 844 left 2 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 2 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 832 left 1 last 0 share 0 pos 3ff00da740da740e
seed 77 tier 2 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 579 left 2 last 0 share 0 pos 3fed762762762762
seed 77 tier 2 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 77 tier 2 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 806 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 77 tier 2 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 211 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 77 tier 2 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 77 tier 2 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 purples 3fe6acc92146a1a6
seed -1 tier 0 shifts 1 idle hash 5d90434f9c7c117e total 288
seed -1 tier 0 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 0 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -1 tier 0 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 0 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 205 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 205 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 205 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 206 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 205 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 205 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 205 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 0 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 4 purples 3fe6acc92146a1a6,3feaf42784a9478d,3fe9873ffac1d29e,3fe7166e008e9b39
seed -1 tier 0 shifts 4 idle hash 5d90434f9c7c117e total 288
seed -1 tier 0 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 0 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -1 tier 0 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 0 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -1 tier 0 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -1 tier 0 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 708 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 0 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 704 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 0 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 684 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -1 tier 0 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 706 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 0 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 705 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 0 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 604 left 2 last 0 share 0 pos 3fed762762762762
seed -1 tier 0 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -1 tier 0 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 708 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 0 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 207 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -1 tier 0 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 0 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 5 purples 3fe6acc92146a1a6,3feaf42784a9478d,3fe9873ffac1d29e,3fe7166e008e9b39,3fe7f0cbaf965b21
seed -1 tier 0 shifts 5 idle hash 5d90434f9c7c117e total 288
seed -1 tier 0 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 0 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -1 tier 0 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 0 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 0 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -1 tier 0 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 0 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 858 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 0 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 854 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 0 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 834 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 0 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 856 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 0 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 855 left 1 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 0 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 604 left 2 last 0 share 0 pos 3fed762762762762
seed -1 tier 0 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed -1 tier 0 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 814 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed -1 tier 0 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 207 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -1 tier 0 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 0 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 purples 3fe4409e55c0fcb6
seed -1 tier 1 shifts 1 idle hash f9a9b7b4f61b1fa6 total 288
seed -1 tier 1 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 1 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -1 tier 1 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 1 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 181 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 183 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 183 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 183 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 184 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 183 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 183 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 183 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 1 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 4 purples 3fe4409e55c0fcb6,3feaababead4f591,3fe888509bf9c62b,3fe4df15a4acf314
seed -1 tier 1 shifts 4 idle hash f9a9b7b4f61b1fa6 total 288
seed -1 tier 1 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 1 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -1 tier 1 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 1 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -1 tier 1 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -1 tier 1 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 664 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 1 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 659 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 1 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 629 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -1 tier 1 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 661 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 1 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 660 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 1 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 580 left 2 last 0 share 0 pos 3fed762762762762
seed -1 tier 1 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -1 tier 1 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 664 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 1 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 185 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -1 tier 1 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 1 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 5 purples 3fe4409e55c0fcb6,3feaababead4f591,3fe888509bf9c62b,3fe4df15a4acf314,3fe626a22b3892f0
seed -1 tier 1 shifts 5 idle hash f9a9b7b4f61b1fa6 total 288
seed -1 tier 1 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 1 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -1 tier 1 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 1 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 1 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -1 tier 1 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 724 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 1 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 814 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 1 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 809 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 1 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 779 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 1 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 811 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 1 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 810 left 1 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 1 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 580 left 2 last 0 share 0 pos 3fed762762762762
seed -1 tier 1 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 668 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed -1 tier 1 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 758 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed -1 tier 1 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 185 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -1 tier 1 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 1 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 purples 3fe69b30728e92d6
seed -1 tier 2 shifts 1 idle hash 6e6f8add4c2dbeb2 total 288
seed -1 tier 2 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 2 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -1 tier 2 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 2 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 205 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 204 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 2 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 4 purples 3fe69b30728e92d6,3fe9d0b73d188f44,3fe8bf0995aaf790,3fe6ea6c1a048e05
seed -1 tier 2 shifts 4 idle hash 6e6f8add4c2dbeb2 total 288
seed -1 tier 2 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 2 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -1 tier 2 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 2 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -1 tier 2 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -1 tier 2 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 693 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 2 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 690 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 2 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 675 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -1 tier 2 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 692 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 2 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 691 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 2 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 595 left 2 last 0 share 0 pos 3fed762762762762
seed -1 tier 2 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -1 tier 2 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 693 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -1 tier 2 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 206 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -1 tier 2 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 2 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 5 purples 3fe69b30728e92d6,3fe9d0b73d188f44,3fe8bf0995aaf790,3fe6ea6c1a048e05,3fe78e325d4a5df3
seed -1 tier 2 shifts 5 idle hash 6e6f8add4c2dbeb2 total 288
seed -1 tier 2 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 2 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -1 tier 2 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 2 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -1 tier 2 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -1 tier 2 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 2 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 843 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 2 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 840 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 2 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 825 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 2 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 842 left 2 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 2 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 841 left 1 last 0 share 0 pos 3ff00da740da740e
seed -1 tier 2 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 595 left 2 last 0 share 0 pos 3fed762762762762
seed -1 tier 2 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed -1 tier 2 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 799 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed -1 tier 2 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 206 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -1 tier 2 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -1 tier 2 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 purples 3fe8dbf0563ed0f7
seed -9223372036854775808 tier 0 shifts 1 idle hash a27d8d2e2ca98c7e total 288
seed -9223372036854775808 tier 0 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 0 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -9223372036854775808 tier 0 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 0 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 225 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 225 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 225 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 226 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 225 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 225 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 225 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 0 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 4 purples 3fe8dbf0563ed0f7,3fe7cc1871e6cd2a,3fe9ffb480a5acce,3feacd39da16616c
seed -9223372036854775808 tier 0 shifts 4 idle hash a27d8d2e2ca98c7e total 288
seed -9223372036854775808 tier 0 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 0 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -9223372036854775808 tier 0 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 0 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -9223372036854775808 tier 0 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -9223372036854775808 tier 0 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 727 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 0 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 703 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 0 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 680 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -9223372036854775808 tier 0 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 705 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 0 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 704 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 0 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 600 left 2 last 0 share 0 pos 3fed762762762762
seed -9223372036854775808 tier 0 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -9223372036854775808 tier 0 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 727 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 0 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 227 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -9223372036854775808 tier 0 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 0 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 5 purples 3fe8dbf0563ed0f7,3fe7cc1871e6cd2a,3fe9ffb480a5acce,3feacd39da16616c,3fe8cac4b4d056c6
seed -9223372036854775808 tier 0 shifts 5 idle hash a27d8d2e2ca98c7e total 288
seed -9223372036854775808 tier 0 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 0 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -9223372036854775808 tier 0 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 0 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 0 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -9223372036854775808 tier 0 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 0 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 877 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 0 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 853 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 0 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 830 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 0 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 855 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 0 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 854 left 1 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 0 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 600 left 2 last 0 share 0 pos 3fed762762762762
seed -9223372036854775808 tier 0 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed -9223372036854775808 tier 0 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 833 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed -9223372036854775808 tier 0 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 227 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -9223372036854775808 tier 0 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 0 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 purples 3fe78759253543b0
seed -9223372036854775808 tier 1 shifts 1 idle hash fe3115073e598dc7 total 288
seed -9223372036854775808 tier 1 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 1 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -9223372036854775808 tier 1 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 1 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 181 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 213 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 213 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 213 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 214 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 213 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 213 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 213 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 1 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 4 purples 3fe78759253543b0,3fe5ef954eb13dfc,3fe93cff64cf8d72,3fea71476af89c5f
seed -9223372036854775808 tier 1 shifts 4 idle hash fe3115073e598dc7 total 288
seed -9223372036854775808 tier 1 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 1 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -9223372036854775808 tier 1 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 1 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -9223372036854775808 tier 1 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -9223372036854775808 tier 1 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 694 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 1 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 658 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 1 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 623 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -9223372036854775808 tier 1 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 661 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 1 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 659 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 1 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 574 left 2 last 0 share 0 pos 3fed762762762762
seed -9223372036854775808 tier 1 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -9223372036854775808 tier 1 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 694 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 1 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 215 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -9223372036854775808 tier 1 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 1 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 5 purples 3fe78759253543b0,3fe5ef954eb13dfc,3fe93cff64cf8d72,3fea71476af89c5f,3fe76d97b30f8c66
seed -9223372036854775808 tier 1 shifts 5 idle hash fe3115073e598dc7 total 288
seed -9223372036854775808 tier 1 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 1 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -9223372036854775808 tier 1 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 1 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 1 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -9223372036854775808 tier 1 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 724 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 1 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 844 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 1 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 808 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 1 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 773 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 1 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 811 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 1 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 809 left 1 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 1 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 574 left 2 last 0 share 0 pos 3fed762762762762
seed -9223372036854775808 tier 1 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 668 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed -9223372036854775808 tier 1 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 788 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed -9223372036854775808 tier 1 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 215 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -9223372036854775808 tier 1 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 1 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 purples 3fe83e8dda48b653
seed -9223372036854775808 tier 2 shifts 1 idle hash f945b51fdd5505f2 total 288
seed -9223372036854775808 tier 2 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 2 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -9223372036854775808 tier 2 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 2 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 219 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 219 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 219 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 220 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 219 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 219 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 219 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 2 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 4 purples 3fe83e8dda48b653,3fe772abef06b379,3fe91960fa15db34,3fe9b384fd2a62ab
seed -9223372036854775808 tier 2 shifts 4 idle hash f945b51fdd5505f2 total 288
seed -9223372036854775808 tier 2 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 2 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -9223372036854775808 tier 2 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 2 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -9223372036854775808 tier 2 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -9223372036854775808 tier 2 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 707 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 2 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 689 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 2 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 672 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -9223372036854775808 tier 2 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 691 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 2 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 690 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 2 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 592 left 2 last 0 share 0 pos 3fed762762762762
seed -9223372036854775808 tier 2 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed -9223372036854775808 tier 2 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 707 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed -9223372036854775808 tier 2 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 221 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -9223372036854775808 tier 2 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 2 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 5 purples 3fe83e8dda48b653,3fe772abef06b379,3fe91960fa15db34,3fe9b384fd2a62ab,3fe831ad2135daae
seed -9223372036854775808 tier 2 shifts 5 idle hash f945b51fdd5505f2 total 288
seed -9223372036854775808 tier 2 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 2 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed -9223372036854775808 tier 2 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 2 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed -9223372036854775808 tier 2 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed -9223372036854775808 tier 2 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 2 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 857 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 2 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 839 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 2 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 822 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 2 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 841 left 2 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 2 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 840 left 1 last 0 share 0 pos 3ff00da740da740e
seed -9223372036854775808 tier 2 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 592 left 2 last 0 share 0 pos 3fed762762762762
seed -9223372036854775808 tier 2 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed -9223372036854775808 tier 2 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 813 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed -9223372036854775808 tier 2 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 221 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed -9223372036854775808 tier 2 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed -9223372036854775808 tier 2 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 purples 3fe8c0ce91c8eac1
seed 9223372036854775807 tier 0 shifts 1 idle hash 1364b1cd6e15c4be total 288
seed 9223372036854775807 tier 0 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 0 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9223372036854775807 tier 0 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 0 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 224 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 224 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 224 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 225 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 224 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 224 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 224 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 0 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 4 purples 3fe8c0ce91c8eac1,3fea1f4b1ee24357,3feab2e1693c03bd,3fe8da1a93293d11
seed 9223372036854775807 tier 0 shifts 4 idle hash 1364b1cd6e15c4be total 288
seed 9223372036854775807 tier 0 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 0 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9223372036854775807 tier 0 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 0 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9223372036854775807 tier 0 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9223372036854775807 tier 0 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 738 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 0 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 725 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 0 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 697 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9223372036854775807 tier 0 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 717 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 0 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 726 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 0 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 617 left 2 last 0 share 0 pos 3fed762762762762
seed 9223372036854775807 tier 0 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9223372036854775807 tier 0 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 738 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 0 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 226 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9223372036854775807 tier 0 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 0 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 5 purples 3fe8c0ce91c8eac1,3fea1f4b1ee24357,3feab2e1693c03bd,3fe8da1a93293d11,3fe8d5e8d5410f95
seed 9223372036854775807 tier 0 shifts 5 idle hash 1364b1cd6e15c4be total 288
seed 9223372036854775807 tier 0 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 0 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9223372036854775807 tier 0 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 0 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 0 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9223372036854775807 tier 0 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 0 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 888 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 0 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 875 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 0 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 847 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 0 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 867 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 0 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 876 left 1 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 0 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 617 left 2 last 0 share 0 pos 3fed762762762762
seed 9223372036854775807 tier 0 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 9223372036854775807 tier 0 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 844 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 9223372036854775807 tier 0 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 226 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9223372036854775807 tier 0 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 0 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 purples 3fe75ea67e846a5e
seed 9223372036854775807 tier 1 shifts 1 idle hash 5884a161d744c1a6 total 288
seed 9223372036854775807 tier 1 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 1 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9223372036854775807 tier 1 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 1 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 181 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 212 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 211 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 1 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 4 purples 3fe75ea67e846a5e,3fe96c61522a6f40,3fea49c2c1b10fd9,3fe784988094e5d7
seed 9223372036854775807 tier 1 shifts 4 idle hash 5884a161d744c1a6 total 288
seed 9223372036854775807 tier 1 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 1 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9223372036854775807 tier 1 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 1 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9223372036854775807 tier 1 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9223372036854775807 tier 1 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 710 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 1 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 690 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 1 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9223372036854775807 tier 1 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 679 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 1 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 691 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 1 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 599 left 2 last 0 share 0 pos 3fed762762762762
seed 9223372036854775807 tier 1 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9223372036854775807 tier 1 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 710 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 1 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 213 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9223372036854775807 tier 1 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 1 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 5 purples 3fe75ea67e846a5e,3fe96c61522a6f40,3fea49c2c1b10fd9,3fe784988094e5d7,3fe77e4de3b8a19e
seed 9223372036854775807 tier 1 shifts 5 idle hash 5884a161d744c1a6 total 288
seed 9223372036854775807 tier 1 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 1 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9223372036854775807 tier 1 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 1 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 1 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9223372036854775807 tier 1 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 724 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 1 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 860 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 1 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 840 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 1 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 1 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 829 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 1 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 841 left 1 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 1 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 599 left 2 last 0 share 0 pos 3fed762762762762
seed 9223372036854775807 tier 1 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 668 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 9223372036854775807 tier 1 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 804 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 9223372036854775807 tier 1 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 213 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9223372036854775807 tier 1 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 1 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 purples 3fe82a3486f049aa
seed 9223372036854775807 tier 2 shifts 1 idle hash d8c2a415a1c8b132 total 288
seed 9223372036854775807 tier 2 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 2 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9223372036854775807 tier 2 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 2 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 218 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 218 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 218 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 219 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 218 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 218 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 218 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 2 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 4 purples 3fe82a3486f049aa,3fe93111f0c34c1b,3fe99fc2a8869c67,3fe83d2d87f88766
seed 9223372036854775807 tier 2 shifts 4 idle hash d8c2a415a1c8b132 total 288
seed 9223372036854775807 tier 2 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 2 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9223372036854775807 tier 2 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 2 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9223372036854775807 tier 2 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9223372036854775807 tier 2 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 715 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 2 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 705 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 2 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 684 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9223372036854775807 tier 2 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 700 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 2 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 706 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 2 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 604 left 2 last 0 share 0 pos 3fed762762762762
seed 9223372036854775807 tier 2 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 9223372036854775807 tier 2 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 715 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 9223372036854775807 tier 2 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 220 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9223372036854775807 tier 2 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 2 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 5 purples 3fe82a3486f049aa,3fe93111f0c34c1b,3fe99fc2a8869c67,3fe83d2d87f88766,3fe83a08398a654a
seed 9223372036854775807 tier 2 shifts 5 idle hash d8c2a415a1c8b132 total 288
seed 9223372036854775807 tier 2 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 2 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 9223372036854775807 tier 2 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 2 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 9223372036854775807 tier 2 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 9223372036854775807 tier 2 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 2 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 865 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 2 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 855 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 2 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 834 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 2 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 850 left 2 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 2 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 856 left 1 last 0 share 0 pos 3ff00da740da740e
seed 9223372036854775807 tier 2 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 604 left 2 last 0 share 0 pos 3fed762762762762
seed 9223372036854775807 tier 2 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 9223372036854775807 tier 2 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 821 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 9223372036854775807 tier 2 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 220 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 9223372036854775807 tier 2 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 9223372036854775807 tier 2 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 purples 3fe6dc1a47a9e2be
seed 123456789012345 tier 0 shifts 1 idle hash 3820a6e4ba16f0fe total 288
seed 123456789012345 tier 0 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 0 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 123456789012345 tier 0 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 0 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 207 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 207 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 207 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 208 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 207 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 207 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 207 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 0 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 4 purples 3fe6dc1a47a9e2be,3fe68b19a415f45f,3fe78e3ac0c62e4e,3fe7ebaf102363b3
seed 123456789012345 tier 0 shifts 4 idle hash 3820a6e4ba16f0fe total 288
seed 123456789012345 tier 0 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 0 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 123456789012345 tier 0 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 0 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 123456789012345 tier 0 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 123456789012345 tier 0 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 668 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 0 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 660 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 0 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 653 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 123456789012345 tier 0 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 664 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 0 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 661 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 0 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 573 left 2 last 0 share 0 pos 3fed762762762762
seed 123456789012345 tier 0 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 648 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 123456789012345 tier 0 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 668 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 0 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 209 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 123456789012345 tier 0 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 0 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 5 purples 3fe6dc1a47a9e2be,3fe68b19a415f45f,3fe78e3ac0c62e4e,3fe7ebaf102363b3,3fe8c4156e264e49
seed 123456789012345 tier 0 shifts 5 idle hash 3820a6e4ba16f0fe total 288
seed 123456789012345 tier 0 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 0 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 123456789012345 tier 0 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 0 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 0 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 123456789012345 tier 0 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 798 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 0 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 818 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 0 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 810 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 0 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 803 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 0 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 814 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 0 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 811 left 1 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 0 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 573 left 2 last 0 share 0 pos 3fed762762762762
seed 123456789012345 tier 0 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 754 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 123456789012345 tier 0 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 774 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 123456789012345 tier 0 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 209 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 123456789012345 tier 0 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 0 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 purples 3fe487980f55de5a
seed 123456789012345 tier 1 shifts 1 idle hash a48caad9304e4c87 total 288
seed 123456789012345 tier 1 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 1 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 123456789012345 tier 1 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 1 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 181 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 186 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 186 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 186 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 187 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 186 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 180 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 186 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 186 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 1 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 4 purples 3fe487980f55de5a,3fe40e1719f7f8cb,3fe592c8c5004fb2,3fe61ef73c0c1fca
seed 123456789012345 tier 1 shifts 4 idle hash a48caad9304e4c87 total 288
seed 123456789012345 tier 1 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 1 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 123456789012345 tier 1 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 1 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 123456789012345 tier 1 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 123456789012345 tier 1 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 605 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 1 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 593 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 1 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 582 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 123456789012345 tier 1 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 599 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 1 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 594 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 1 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 533 left 2 last 0 share 0 pos 3fed762762762762
seed 123456789012345 tier 1 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 574 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 123456789012345 tier 1 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 605 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 1 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 188 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 123456789012345 tier 1 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 1 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 5 purples 3fe487980f55de5a,3fe40e1719f7f8cb,3fe592c8c5004fb2,3fe61ef73c0c1fca,3fe76390c9107fab
seed 123456789012345 tier 1 shifts 5 idle hash a48caad9304e4c87 total 288
seed 123456789012345 tier 1 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 1 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 123456789012345 tier 1 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 1 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 1 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 426 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 123456789012345 tier 1 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 724 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 1 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 755 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 1 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 743 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 1 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 732 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 1 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 749 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 1 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 744 left 1 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 1 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 533 left 2 last 0 share 0 pos 3fed762762762762
seed 123456789012345 tier 1 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 668 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 123456789012345 tier 1 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 699 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 123456789012345 tier 1 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 188 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 123456789012345 tier 1 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 1 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 purples 3fe6bead4f5903a8
seed 123456789012345 tier 2 shifts 1 idle hash 861e02646b775832 total 288
seed 123456789012345 tier 2 shifts 1 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 2 shifts 1 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 123456789012345 tier 2 shifts 1 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 2 shifts 1 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan GB: outcome 4 hits 2 shift 1 steps 0 total 204 left 1 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan BBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan PPPP: outcome 4 hits 3 shift 1 steps 0 total 206 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan PPPB: outcome 4 hits 3 shift 1 steps 0 total 206 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan PPBB: outcome 4 hits 3 shift 1 steps 0 total 206 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan BPPP: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan GPPPB: outcome 4 hits 3 shift 1 steps 0 total 207 left 1 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan PPR: outcome 4 hits 3 shift 1 steps 0 total 206 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan BBBBB: outcome 4 hits 2 shift 1 steps 0 total 203 left 2 last 2 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan PPPPB: outcome 4 hits 3 shift 1 steps 0 total 206 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 plan PGGPP: outcome 4 hits 3 shift 1 steps 0 total 206 left 2 last 3 share 3fe0000000000000 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 1 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 2 shifts 1 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 4 purples 3fe6bead4f5903a8,3fe681ecd4aa10e1,3fe74445aa2e3c54,3fe78a5ce5b42460
seed 123456789012345 tier 2 shifts 4 idle hash 861e02646b775832 total 288
seed 123456789012345 tier 2 shifts 4 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 2 shifts 4 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 123456789012345 tier 2 shifts 4 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 2 shifts 4 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 4 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 123456789012345 tier 2 shifts 4 plan BBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 673 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 123456789012345 tier 2 shifts 4 plan PPPP: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 662 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 2 shifts 4 plan PPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 656 left 2 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 2 shifts 4 plan PPBB: outcome 3 hits 3,3,2,2 shift 4 steps 0 total 651 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 123456789012345 tier 2 shifts 4 plan BPPP: outcome 4 hits 2,3,3,3 shift 4 steps 0 total 659 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 2 shifts 4 plan GPPPB: outcome 4 hits 3,3,3,2 shift 4 steps 0 total 657 left 1 last 2 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 2 shifts 4 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 571 left 2 last 0 share 0 pos 3fed762762762762
seed 123456789012345 tier 2 shifts 4 plan BBBBB: outcome 3 hits 2,2,2,2 shift 4 steps 0 total 673 left 2 last 2 share 3fd3333333333333 pos 3f6724287f46debc
seed 123456789012345 tier 2 shifts 4 plan PPPPB: outcome 4 hits 3,3,3,3 shift 4 steps 0 total 662 left 2 last 3 share 3fe0000000000000 pos 3f6724287f46debc
seed 123456789012345 tier 2 shifts 4 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 208 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 123456789012345 tier 2 shifts 4 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 2 shifts 4 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 5 purples 3fe6bead4f5903a8,3fe681ecd4aa10e1,3fe74445aa2e3c54,3fe78a5ce5b42460,3fe82ca9ac365450
seed 123456789012345 tier 2 shifts 5 idle hash 861e02646b775832 total 288
seed 123456789012345 tier 2 shifts 5 plan : outcome 1 hits  shift 0 steps 288 total 288 left 2 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 2 shifts 5 plan R: outcome 1 hits  shift 0 steps 265 total 266 left 2 last 0 share 0 pos 3fed800000000000
seed 123456789012345 tier 2 shifts 5 plan G: outcome 1 hits  shift 0 steps 288 total 289 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 2 shifts 5 plan GG: outcome 2 hits  shift 0 steps 0 total 2 left 0 last 1 share 0 pos 3f5c71c71c71c71c
seed 123456789012345 tier 2 shifts 5 plan GB: outcome 1 hits 2 shift 1 steps 245 total 449 left 1 last 0 share 0 pos 3ff0085bf37612cf
seed 123456789012345 tier 2 shifts 5 plan BBBB: outcome 1 hits 2,2,2,2 shift 4 steps 150 total 823 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 2 shifts 5 plan PPPP: outcome 1 hits 3,3,3,3 shift 4 steps 150 total 812 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 2 shifts 5 plan PPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 806 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 2 shifts 5 plan PPBB: outcome 1 hits 3,3,2,2 shift 4 steps 150 total 801 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 2 shifts 5 plan BPPP: outcome 1 hits 2,3,3,3 shift 4 steps 150 total 809 left 2 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 2 shifts 5 plan GPPPB: outcome 1 hits 3,3,3,2 shift 4 steps 150 total 807 left 1 last 0 share 0 pos 3ff00da740da740e
seed 123456789012345 tier 2 shifts 5 plan PPR: outcome 1 hits 3,3 shift 2 steps 191 total 571 left 2 last 0 share 0 pos 3fed762762762762
seed 123456789012345 tier 2 shifts 5 plan BBBBB: outcome 3 hits 2,2,2,2,2 shift 5 steps 0 total 779 left 2 last 2 share 3fd3333333333333 pos 3f6b4e81b4e81b4f
seed 123456789012345 tier 2 shifts 5 plan PPPPB: outcome 4 hits 3,3,3,3,2 shift 5 steps 0 total 768 left 2 last 2 share 3fe0000000000000 pos 3f6b4e81b4e81b4f
seed 123456789012345 tier 2 shifts 5 plan PGGPP: outcome 2 hits 3 shift 1 steps 0 total 208 left 0 last 1 share 0 pos 3f60b7e6ec259dc8
seed 123456789012345 tier 2 shifts 5 extra GG: outcome 1 hits  shift 0 steps 288 total 290 left 1 last 0 share 0 pos 3ff0071c71c71c72
seed 123456789012345 tier 2 shifts 5 extra GGG: outcome 2 hits  shift 0 steps 0 total 3 left 0 last 1 share 0 pos 3f5c71c71c71c71c
kaze_sx2 share 0: 400a916872b020c5,3ffe6e978d4fdf3b,3ff4ed916872b021,3ff0000000000000,3fe849ba5e353f7d / 401054fdf3b645a2 half 403652199e8dc2ec mile 4041937ec76c075b sixty 4005d9222949669b speed 404ca5e781c50a33
kaze_sx2 share 3fd3333333333333: 40099c432ca57a79,3ffd851eb851eb85,3ff45c91d14e3bcd,3feef1a9fbe76c8b,3fe849ba5e353f7d / 400f7ced916872b0 half 40362efc21ed8716 mile 4041857f003043e1 sixty 4005bb0321f54198 speed 404ccdbd618b60da
kaze_sx2 share 3fe0000000000000: 4008f8d4fdf3b646,3ffce978d4fdf3b6,3ff3fbe76c8b4396,3fee3d70a3d70a3e,3fe849ba5e353f7d / 400eb4395810624e half 40361dc265bc9d6f mile 40417c3e4c680c64 sixty 4005abb209603d38 speed 404ce3d76355e5aa
kaze_sx2 share 3fe6666666666666: 40085566cf41f213,3ffc4dd2f1a9fbe7,3ff39b3d07c84b5e,3fed89374bc6a7f0,3fe849ba5e353f7d / 400deb851eb851ec half 40360d9de41acc45 mile 40417228f8ea0034 sixty 40059f86bf78b2b1 speed 404ce468d97b13fe
kaze_sx2 share 3ff0000000000000: 4007604189374bc7,3ffb645a1cac0831,3ff30a3d70a3d70a,3fec7ae147ae147b,3fe849ba5e353f7d / 400cbe76c8b43958 half 4035f7f54baff8e3 mile 404161ac4a8a8319 sixty 40059277ccf68b34 speed 404cd3bd52fd769b
apex_ultra share 0: 400e9db22d0e5604,4002e147ae147ae1,3ffaf5c28f5c28f6,3ff4fdf3b645a1cb,3ff0000000000000,3fe9604189374bc7 / 400910624dd2f1aa half 403565910783f578 mile 4040c25ffbe6ed5b sixty 40051c126d0e3ef7 speed 404e1dc9f5257d9a
apex_ultra share 3fd3333333333333: 400d83afb7e90ff9,4002bd07c84b5dcc,3ffb295e9e1b089a,3ff53dd97f62b6af,3ff09374bc6a7efa,3fe9604189374bc7 / 4008295e9e1b089a half 40354d6fc5ce2054 mile 4040b57ec6a38596 sixty 400509872f84a5c6 speed 404e23ddc0c1c969
apex_ultra share 3fe0000000000000: 400cc7ae147ae148,4002a4dd2f1a9fbe,3ffb4bc6a7ef9db2,3ff56872b020c49c,3ff0f5c28f5c28f6,3fe9604189374bc7 / 40078f5c28f5c290 half 40353e6b34d9744b mile 4040ad8083465dee sixty 4004fff640479645 speed 404e24d9bb59b80f
apex_ultra share 3fe6666666666666: 400c0bac710cb296,40028cb295e9e1b1,3ffb6e2eb1c432cb,3ff5930be0ded289,3ff15810624dd2f2,3fe9604189374bc7 / 4006f559b3d07c85 half 403532ed636d9388 mile 4040a79b43a3a9f6 sixty 4004f9442332aeea speed 404e218fb5d5f1ad
apex_ultra share 3ff0000000000000: 400af1a9fbe76c8b,40026872b020c49c,3ffba1cac083126f,3ff5d2f1a9fbe76d,3ff1eb851eb851ec,3fe9604189374bc7 / 40060e5604189375 half 403520ed1ec82e6a mile 40409f4e057ee5bc sixty 4004f2ec47114dbb speed 404e1ab6a6f615a1
zephyr_37 share 0: 400e5a1cac083127,4002978d4fdf3b64,3ff9fbe76c8b4396,3ff45604189374bc,3ff0000000000000,3fe96872b020c49c / 400adb22d0e56042 half 40353461266bf619 mile 4040af6917ae9977 sixty 40047c5d1ca500e5 speed 404e04a0433a4a32
zephyr_37 share 3fd3333333333333: 400d428f5c28f5c3,4002978d4fdf3b64,3ffaa57a786c2268,3ff4f212d77318fc,3ff09374bc6a7efa,3fe96872b020c49c / 4009e3886594af50 half 4035222d917dc0e7 mile 4040a57a6546d774 sixty 40047c4f8c20b6f7 speed 404e0cfcdf6787bd
zephyr_37 share 3fe0000000000000: 400c883126e978d5,4002978d4fdf3b64,3ffb16872b020c4a,3ff55a1cac083126,3ff0f5c28f5c28f6,3fe96872b020c49c / 40093e76c8b43958 half 403514a88576ea87 mile 40409e4121ea9a98 sixty 40047c4f8c20b6f7 speed 404e126bdcaf11c8
zephyr_37 share 3fe6666666666666: 400bcdd2f1a9fbe8,4002978d4fdf3b64,3ffb8793dd97f62c,3ff5c226809d4951,3ff15810624dd2f2,3fe96872b020c49c / 400899652bd3c362 half 403505edd54949d9 mile 4040967361fff4c2 sixty 40047c4f8c20b6f7 speed 404e19cff121b572
zephyr_37 share 3ff0000000000000: 400ab645a1cac083,4002978d4fdf3b64,3ffc3126e978d4fe,3ff65e353f7ced91,3ff1eb851eb851ec,3fe96872b020c49c / 4007a1cac083126f half 4034ec653b43bbf5 mile 404088b4ad853f57 sixty 40047c4f8c20b6f7 speed 404e6cbd20938fd4
horizon_gtx share 0: 400e9db22d0e5604,4002e147ae147ae1,3ffaf5c28f5c28f6,3ff4fdf3b645a1cb,3ff0000000000000,3fe9604189374bc7 / 401071a9fbe76c8b half 4035264b68a4c4ba mile 4041158ad88deace sixty 40002443632039cc speed 404c5f0226fcc638
horizon_gtx share 3fd3333333333333: 400ecd013a92a305,4002c467381d7dbf,3ffa6e978d4fdf3c,3ff43d07c84b5dcd,3feee5604189374c,3fe97dbf487fcb93 / 4010a40b780346dc half 4035225f983d8d08 mile 40411139f08d08d2 sixty 40000f0779b4a4bb speed 404c5b5c8f9ac3d1
horizon_gtx share 3fe0000000000000: 400eec8b43958106,4002b126e978d4fe,3ffa147ae147ae14,3ff3bc6a7ef9db23,3fee28f5c28f5c29,3fe9916872b020c5 / 4010c5a1cac08312 half 40352019f92f0de5 mile 40410db7e7c8a2f5 sixty 400002e46226ef6a speed 404c5715ff7382b5
horizon_gtx share 3fe6666666666666: 400f0c154c985f07,40029de69ad42c3d,3ff9ba5e353f7cee,3ff33bcd35a85879,3fed6c8b43958106,3fe9a5119ce075f7 / 4010e7381d7dbf49 half 40351d5ecc9c35a1 mile 40410be74b0b1a85 sixty 3fffebc455dbf0f0 speed 404c50e0ee54f05f
horizon_gtx share 3ff0000000000000: 400f3b645a1cac08,4002810624dd2f1b,3ff9333333333333,3ff27ae147ae147b,3fec51eb851eb852,3fe9c28f5c28f5c3 / 401119999999999a half 403519fa97689713 mile 40410a4dca0f8f41 sixty 3fffcf75755fdc73 speed 404c47b9d9d4f8a5
vanguard_v8 share 0: 4010eb851eb851ec,4004147ae147ae14,3ffab851eb851eb8,3ff3ae147ae147ae,3ff0000000000000,3fea8f5c28f5c28f / 4009333333333333 half 403518cd7e18147c mile 4040869339c61363 sixty 400478815b982f3a speed 404e71789318995d
vanguard_v8 share 3fd3333333333333: 40104f765fd8adac,4003e66666666666,3ffb3e425aee631f,3ff463f141205bc0,3ff09374bc6a7efa,3fea8f5c28f5c28f / 40084af4f0d844d0 half 403504261c80ae60 mile 40407bec42031336 sixty 40045ee864285895 speed 404e746f27583123
vanguard_v8 share 3fe0000000000000: 400fced916872b02,4003c7ae147ae148,3ffb978d4fdf3b64,3ff4dd2f1a9fbe76,3ff0f5c28f5c28f6,3fea8f5c28f5c28f / 4007b020c49ba5e3 half 4034f955a23fe171 mile 40407690e4e27f06 sixty 400452279df30acd speed 404e7584296f177d
vanguard_v8 share 3fe6666666666666: 400efec56d5cfaad,4003a8f5c28f5c29,3ffbf0d844d013a9,3ff5566cf41f212d,3ff15810624dd2f2,3fea8f5c28f5c28f / 4007154c985f06f6 half 4034ed0e5a1328fc mile 404070835aa58706 sixty 40044757b2f89250 speed 404e77f8d5ea89d7
vanguard_v8 share 3ff0000000000000: 400dc6a7ef9db22d,40037ae147ae147b,3ffc76c8b4395810,3ff60c49ba5e353f,3ff1eb851eb851ec,3fea8f5c28f5c28f / 40062d0e56041893 half 4034d8cd739ff855 mile 4040668f8010c51c sixty 40043cf3d7a46268 speed 404ea7d55f6c3dcc
"""
}
