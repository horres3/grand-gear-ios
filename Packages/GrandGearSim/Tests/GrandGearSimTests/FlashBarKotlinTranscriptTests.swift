import GrandGearSim
import XCTest

final class FlashBarKotlinTranscriptTests: XCTestCase {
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

    private func firstStepIn(_ cfg: FlashBarConfig, _ zone: FlashZone, _ seed: Int64, _ tier: PartTier, from: Int) throws -> Int {
        let run = try FlashBarRun(cfg, seed: seed, tier: tier)
        while run.steps < from || run.zone != zone {
            run.step(press: false)
            if run.steps > 100_000 { return -1 }
        }
        return run.steps
    }

    private func show(_ tag: String, _ r: FlashBarRun) -> String {
        "\(tag): outcome \(r.outcome.rawValue) steps \(r.steps) left \(r.attemptsLeft) last \(r.lastPress?.rawValue ?? -1) "
            + "share \(hex(r.share)) purples \(r.purpleSectors.map(String.init).joined(separator: ",")) sector \(r.sector) pos \(hex(r.position))"
    }

    private func transcript() throws -> [String] {
        let cfg = try FlashBarLoader.fromJson(try SharedData.text("assets/tune/flashbar.json"))
        let tune = try TuneLoader.fromJson(try SharedData.text("assets/tune/stage1.json"))
        let suspension = try SharedData.suspension()
        var lines = ["sectors \(cfg.sectors) passSteps \(cfg.passSteps)"]
        let seeds: [Int64] = [1, 2, 3, 5, 9, 77, -1, .min, .max, 123_456_789_012_345]
        for seed in seeds {
            for tier in PartTier.allCases {
                let tag = "seed \(seed) tier \(tier.rawValue)"
                let run = try FlashBarRun(cfg, seed: seed, tier: tier)
                var moves = ["0:" + run.purpleSectors.map(String.init).joined(separator: "+")]
                var last = run.purpleSectors
                var h: Int64 = 0
                while run.pass < 40 {
                    run.step(press: false)
                    h = h &* 31 &+ Int64(run.sector)
                    h = h &* 31 &+ Int64(run.zone.rawValue)
                    h = h &* 31 &+ Int64(bitPattern: run.position.bitPattern)
                    if run.purpleSectors != last {
                        last = run.purpleSectors
                        moves.append("\(run.steps):" + last.map(String.init).joined(separator: "+"))
                    }
                }
                lines.append("\(tag) moves: " + moves.joined(separator: " "))
                lines.append("\(tag) hash: \(hex(h))")
                for zone in FlashZone.allCases {
                    let first = try firstStepIn(cfg, zone, seed, tier, from: 0)
                    lines.append("\(tag) first \(zone.rawValue): \(first)")
                    if first >= 0 {
                        lines.append(show("\(tag) hit \(zone.rawValue)", try FlashBarRun.replay(cfg, seed: seed, presses: [first], maxSteps: 100_000, tier: tier)))
                    }
                }
                let grey = try firstStepIn(cfg, .grey, seed, tier, from: 0)
                let grey2 = try firstStepIn(cfg, .grey, seed, tier, from: grey + 1)
                let grey3 = try firstStepIn(cfg, .grey, seed, tier, from: grey2 + 1)
                let blue = try firstStepIn(cfg, .blue, seed, tier, from: grey + 1)
                lines.append(show("\(tag) grey", try FlashBarRun.replay(cfg, seed: seed, presses: [grey], maxSteps: grey + 5, tier: tier)))
                lines.append(show("\(tag) grey grey", try FlashBarRun.replay(cfg, seed: seed, presses: [grey, grey2], maxSteps: 100_000, tier: tier)))
                lines.append(show("\(tag) grey blue", try FlashBarRun.replay(cfg, seed: seed, presses: [grey, blue], maxSteps: 100_000, tier: tier)))
                lines.append(
                    show("\(tag) extra grey grey", try FlashBarRun.replay(cfg, seed: seed, presses: [grey, grey2], maxSteps: grey2 + 5, tier: tier, extraAttempts: 1))
                )
                lines.append(
                    show(
                        "\(tag) extra grey grey grey",
                        try FlashBarRun.replay(cfg, seed: seed, presses: [grey, grey2, grey3], maxSteps: 100_000, tier: tier, extraAttempts: 1)
                    )
                )
                for press in [0, 50, 131, 132, 400, 1000, 5000] {
                    lines.append(show("\(tag) press \(press)", try FlashBarRun.replay(cfg, seed: seed, presses: [press], maxSteps: 100_000, tier: tier)))
                }
            }
        }
        for id in ids {
            var car = try SharedData.car(id)
            car.ecu = .neutral
            let was = try simulate(car, RaceInput(), distanceM: Sim.halfMileM, suspension: suspension)
            lines.append(
                "\(id) factory: torque \(hex(Dyno.peakTorque(car).value)) power \(hex(Dyno.peakPower(car).value)) half \(hex(try XCTUnwrap(was.timeFinish)))"
            )
            for share in [cfg.blueShare, cfg.purpleShare] {
                let t = try TuneCheck.shareTune(car, tune, share: share)
                let tuned = try TuneCheck.withTune(car, tune, t)
                let now = try simulate(tuned, RaceInput(), distanceM: Sim.halfMileM, suspension: suspension)
                var h: Int64 = 0
                var rpm = car.engine.idleRpm
                while rpm <= car.engine.redlineRpm {
                    h = h &* 31 &+ Int64(bitPattern: Dyno.torqueNm(tuned, rpm: rpm).bitPattern)
                    rpm += 100.0
                }
                lines.append(
                    "\(id) share \(share): \(list(t.fuel)) / \(list(t.ignition)) torque \(hex(Dyno.peakTorque(tuned).value)) "
                        + "power \(hex(Dyno.peakPower(tuned).value)) half \(hex(try XCTUnwrap(now.timeFinish))) knock \(now.detonation) curve \(hex(h))"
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
sectors 24 passSteps 132
seed 1 tier 0 moves: 0:8 396:3 792:15 1188:5 1584:16 1980:10 2376:12 2772:16 3168:23 3564:16 3960:5 4356:20 4752:5 5148:1
seed 1 tier 0 hash: 60eb5acff34beb7c
seed 1 tier 0 first 0: 0
seed 1 tier 0 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 8 sector 0 pos 3f6f07c1f07c1f08
seed 1 tier 0 first 1: 16
seed 1 tier 0 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 14 sector 10 pos 3fdae8ba2e8ba2e8
seed 1 tier 0 first 2: 27
seed 1 tier 0 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 8 sector 5 pos 3fcaaaaaaaaaaaab
seed 1 tier 0 first 3: 44
seed 1 tier 0 hit 3: outcome 4 steps 44 left 2 last 3 share 3fe0000000000000 purples 8 sector 8 pos 3fd59364d9364d93
seed 1 tier 0 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 8 sector 3 pos 3fc4d9364d9364d9
seed 1 tier 0 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 8 sector 3 pos 3fc0f83e0f83e0f8
seed 1 tier 0 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 8 sector 5 pos 3fcaaaaaaaaaaaab
seed 1 tier 0 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 8 sector 4 pos 3fc5d1745d1745d1
seed 1 tier 0 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 8 sector 3 pos 3fc1f07c1f07c1f0
seed 1 tier 0 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 8 sector 0 pos 3f6f07c1f07c1f08
seed 1 tier 0 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 8 sector 9 pos 3fd87c1f07c1f07c
seed 1 tier 0 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 8 sector 23 pos 3fefe0f83e0f83e1
seed 1 tier 0 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 8 sector 23 pos 3fefe0f83e0f83e1
seed 1 tier 0 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 3 sector 23 pos 3feee8ba2e8ba2e9
seed 1 tier 0 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 15 sector 10 pos 3fdae8ba2e8ba2e8
seed 1 tier 0 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 5 sector 2 pos 3fbe0f83e0f83e10
seed 1 tier 1 moves: 0:8 396:3 792:15 1188:5 1584:16 1980:10 2376:12 2772:16 3168:23 3564:16 3960:5 4356:20 4752:5 5148:1
seed 1 tier 1 hash: 637ad7c3c8d3f647
seed 1 tier 1 first 0: 0
seed 1 tier 1 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 8 sector 0 pos 3f6f07c1f07c1f08
seed 1 tier 1 first 1: 16
seed 1 tier 1 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 14 sector 10 pos 3fdae8ba2e8ba2e8
seed 1 tier 1 first 2: 22
seed 1 tier 1 hit 2: outcome 3 steps 22 left 2 last 2 share 3fd3333333333333 purples 8 sector 4 pos 3fc5d1745d1745d1
seed 1 tier 1 first 3: 44
seed 1 tier 1 hit 3: outcome 4 steps 44 left 2 last 3 share 3fe0000000000000 purples 8 sector 8 pos 3fd59364d9364d93
seed 1 tier 1 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 8 sector 3 pos 3fc4d9364d9364d9
seed 1 tier 1 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 8 sector 3 pos 3fc0f83e0f83e0f8
seed 1 tier 1 grey blue: outcome 3 steps 22 left 1 last 2 share 3fd3333333333333 purples 8 sector 4 pos 3fc5d1745d1745d1
seed 1 tier 1 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 8 sector 4 pos 3fc5d1745d1745d1
seed 1 tier 1 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 8 sector 3 pos 3fc1f07c1f07c1f0
seed 1 tier 1 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 8 sector 0 pos 3f6f07c1f07c1f08
seed 1 tier 1 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 8 sector 9 pos 3fd87c1f07c1f07c
seed 1 tier 1 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 8 sector 23 pos 3fefe0f83e0f83e1
seed 1 tier 1 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 8 sector 23 pos 3fefe0f83e0f83e1
seed 1 tier 1 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 3 sector 23 pos 3feee8ba2e8ba2e9
seed 1 tier 1 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 15 sector 10 pos 3fdae8ba2e8ba2e8
seed 1 tier 1 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 5 sector 2 pos 3fbe0f83e0f83e10
seed 1 tier 2 moves: 0:8+3 396:15+5 792:4+16 1188:10+12 1584:16+23 1980:5+20 2376:1+8 2772:7+12 3168:11+6 3564:22+3 3960:18+5 4356:3+13 4752:21+6 5148:19+22
seed 1 tier 2 hash: 33b85021bf84f74f
seed 1 tier 2 first 0: 0
seed 1 tier 2 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 8,3 sector 0 pos 3f6f07c1f07c1f08
seed 1 tier 2 first 1: 22
seed 1 tier 2 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 19,4 sector 10 pos 3fdae8ba2e8ba2e8
seed 1 tier 2 first 2: 27
seed 1 tier 2 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 8,3 sector 5 pos 3fcaaaaaaaaaaaab
seed 1 tier 2 first 3: 16
seed 1 tier 2 hit 3: outcome 4 steps 16 left 2 last 3 share 3fe0000000000000 purples 8,3 sector 3 pos 3fc0000000000000
seed 1 tier 2 grey: outcome 0 steps 27 left 1 last 1 share 0 purples 8,3 sector 5 pos 3fcaaaaaaaaaaaab
seed 1 tier 2 grey grey: outcome 2 steps 23 left 0 last 1 share 0 purples 8,3 sector 4 pos 3fc6c9b26c9b26ca
seed 1 tier 2 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 8,3 sector 5 pos 3fcaaaaaaaaaaaab
seed 1 tier 2 extra grey grey: outcome 0 steps 28 left 1 last 1 share 0 purples 8,3 sector 5 pos 3fcba2e8ba2e8ba3
seed 1 tier 2 extra grey grey grey: outcome 2 steps 24 left 0 last 1 share 0 purples 8,3 sector 4 pos 3fc7c1f07c1f07c2
seed 1 tier 2 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 8,3 sector 0 pos 3f6f07c1f07c1f08
seed 1 tier 2 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 8,3 sector 9 pos 3fd87c1f07c1f07c
seed 1 tier 2 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 8,3 sector 23 pos 3fefe0f83e0f83e1
seed 1 tier 2 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 8,3 sector 23 pos 3fefe0f83e0f83e1
seed 1 tier 2 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 15,5 sector 23 pos 3feee8ba2e8ba2e9
seed 1 tier 2 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 4,16 sector 10 pos 3fdae8ba2e8ba2e8
seed 1 tier 2 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 21,6 sector 2 pos 3fbe0f83e0f83e10
seed 2 tier 0 moves: 0:23 396:1 792:7 1188:18 1584:12 1980:1 2376:19 2772:17 3168:7 3564:22 3960:2 4356:8 4752:15 5148:9
seed 2 tier 0 hash: a7a2a414ffc8ab64
seed 2 tier 0 first 0: 0
seed 2 tier 0 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 23 sector 0 pos 3f6f07c1f07c1f08
seed 2 tier 0 first 1: 16
seed 2 tier 0 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 21 sector 10 pos 3fdae8ba2e8ba2e8
seed 2 tier 0 first 2: 27
seed 2 tier 0 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 23 sector 5 pos 3fcaaaaaaaaaaaab
seed 2 tier 0 first 3: 126
seed 2 tier 0 hit 3: outcome 4 steps 126 left 2 last 3 share 3fe0000000000000 purples 23 sector 23 pos 3feeaaaaaaaaaaab
seed 2 tier 0 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 23 sector 3 pos 3fc4d9364d9364d9
seed 2 tier 0 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 23 sector 3 pos 3fc0f83e0f83e0f8
seed 2 tier 0 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 23 sector 5 pos 3fcaaaaaaaaaaaab
seed 2 tier 0 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 23 sector 4 pos 3fc5d1745d1745d1
seed 2 tier 0 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 23 sector 3 pos 3fc1f07c1f07c1f0
seed 2 tier 0 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 23 sector 0 pos 3f6f07c1f07c1f08
seed 2 tier 0 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 23 sector 9 pos 3fd87c1f07c1f07c
seed 2 tier 0 press 131: outcome 4 steps 131 left 2 last 3 share 3fe0000000000000 purples 23 sector 23 pos 3fefe0f83e0f83e1
seed 2 tier 0 press 132: outcome 4 steps 132 left 2 last 3 share 3fe0000000000000 purples 23 sector 23 pos 3fefe0f83e0f83e1
seed 2 tier 0 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 1 sector 23 pos 3feee8ba2e8ba2e9
seed 2 tier 0 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 7 sector 10 pos 3fdae8ba2e8ba2e8
seed 2 tier 0 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 15 sector 2 pos 3fbe0f83e0f83e10
seed 2 tier 1 moves: 0:23 396:1 792:7 1188:18 1584:12 1980:1 2376:19 2772:17 3168:7 3564:22 3960:2 4356:8 4752:15 5148:9
seed 2 tier 1 hash: 202f4f06793faf72
seed 2 tier 1 first 0: 0
seed 2 tier 1 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 23 sector 0 pos 3f6f07c1f07c1f08
seed 2 tier 1 first 1: 16
seed 2 tier 1 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 21 sector 10 pos 3fdae8ba2e8ba2e8
seed 2 tier 1 first 2: 22
seed 2 tier 1 hit 2: outcome 3 steps 22 left 2 last 2 share 3fd3333333333333 purples 23 sector 4 pos 3fc5d1745d1745d1
seed 2 tier 1 first 3: 126
seed 2 tier 1 hit 3: outcome 4 steps 126 left 2 last 3 share 3fe0000000000000 purples 23 sector 23 pos 3feeaaaaaaaaaaab
seed 2 tier 1 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 23 sector 3 pos 3fc4d9364d9364d9
seed 2 tier 1 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 23 sector 3 pos 3fc0f83e0f83e0f8
seed 2 tier 1 grey blue: outcome 3 steps 22 left 1 last 2 share 3fd3333333333333 purples 23 sector 4 pos 3fc5d1745d1745d1
seed 2 tier 1 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 23 sector 4 pos 3fc5d1745d1745d1
seed 2 tier 1 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 23 sector 3 pos 3fc1f07c1f07c1f0
seed 2 tier 1 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 23 sector 0 pos 3f6f07c1f07c1f08
seed 2 tier 1 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 23 sector 9 pos 3fd87c1f07c1f07c
seed 2 tier 1 press 131: outcome 4 steps 131 left 2 last 3 share 3fe0000000000000 purples 23 sector 23 pos 3fefe0f83e0f83e1
seed 2 tier 1 press 132: outcome 4 steps 132 left 2 last 3 share 3fe0000000000000 purples 23 sector 23 pos 3fefe0f83e0f83e1
seed 2 tier 1 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 1 sector 23 pos 3feee8ba2e8ba2e9
seed 2 tier 1 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 7 sector 10 pos 3fdae8ba2e8ba2e8
seed 2 tier 1 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 15 sector 2 pos 3fbe0f83e0f83e10
seed 2 tier 2 moves: 0:23+1 396:7+18 792:12+1 1188:19+17 1584:7+22 1980:2+3 2376:8+15 2772:4+1 3168:18+8 3564:14+16 3960:19+2 4356:1+23 4752:22+1 5148:4+18
seed 2 tier 2 hash: be26057ee8646f8c
seed 2 tier 2 first 0: 0
seed 2 tier 2 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 23,1 sector 0 pos 3f6f07c1f07c1f08
seed 2 tier 2 first 1: 16
seed 2 tier 2 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 14,1 sector 10 pos 3fdae8ba2e8ba2e8
seed 2 tier 2 first 2: 27
seed 2 tier 2 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 23,1 sector 5 pos 3fcaaaaaaaaaaaab
seed 2 tier 2 first 3: 5
seed 2 tier 2 hit 3: outcome 4 steps 5 left 2 last 3 share 3fe0000000000000 purples 23,1 sector 1 pos 3fa5555555555555
seed 2 tier 2 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 23,1 sector 3 pos 3fc4d9364d9364d9
seed 2 tier 2 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 23,1 sector 3 pos 3fc0f83e0f83e0f8
seed 2 tier 2 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 23,1 sector 5 pos 3fcaaaaaaaaaaaab
seed 2 tier 2 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 23,1 sector 4 pos 3fc5d1745d1745d1
seed 2 tier 2 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 23,1 sector 3 pos 3fc1f07c1f07c1f0
seed 2 tier 2 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 23,1 sector 0 pos 3f6f07c1f07c1f08
seed 2 tier 2 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 23,1 sector 9 pos 3fd87c1f07c1f07c
seed 2 tier 2 press 131: outcome 4 steps 131 left 2 last 3 share 3fe0000000000000 purples 23,1 sector 23 pos 3fefe0f83e0f83e1
seed 2 tier 2 press 132: outcome 4 steps 132 left 2 last 3 share 3fe0000000000000 purples 23,1 sector 23 pos 3fefe0f83e0f83e1
seed 2 tier 2 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 7,18 sector 23 pos 3feee8ba2e8ba2e9
seed 2 tier 2 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 12,1 sector 10 pos 3fdae8ba2e8ba2e8
seed 2 tier 2 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 22,1 sector 2 pos 3fbe0f83e0f83e10
seed 3 tier 0 moves: 0:22 396:4 792:16 1188:23 1584:3 1980:12 2376:9 2772:6 3168:2 3564:9 3960:14 4356:21 4752:11 5148:18
seed 3 tier 0 hash: 648222eb4b38e446
seed 3 tier 0 first 0: 0
seed 3 tier 0 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 22 sector 0 pos 3f6f07c1f07c1f08
seed 3 tier 0 first 1: 16
seed 3 tier 0 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 17 sector 10 pos 3fdae8ba2e8ba2e8
seed 3 tier 0 first 2: 27
seed 3 tier 0 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 22 sector 5 pos 3fcaaaaaaaaaaaab
seed 3 tier 0 first 3: 121
seed 3 tier 0 hit 3: outcome 4 steps 121 left 2 last 3 share 3fe0000000000000 purples 22 sector 22 pos 3fed745d1745d174
seed 3 tier 0 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 22 sector 3 pos 3fc4d9364d9364d9
seed 3 tier 0 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 22 sector 3 pos 3fc0f83e0f83e0f8
seed 3 tier 0 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 22 sector 5 pos 3fcaaaaaaaaaaaab
seed 3 tier 0 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 22 sector 4 pos 3fc5d1745d1745d1
seed 3 tier 0 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 22 sector 3 pos 3fc1f07c1f07c1f0
seed 3 tier 0 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 22 sector 0 pos 3f6f07c1f07c1f08
seed 3 tier 0 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 22 sector 9 pos 3fd87c1f07c1f07c
seed 3 tier 0 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 22 sector 23 pos 3fefe0f83e0f83e1
seed 3 tier 0 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 22 sector 23 pos 3fefe0f83e0f83e1
seed 3 tier 0 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 4 sector 23 pos 3feee8ba2e8ba2e9
seed 3 tier 0 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 16 sector 10 pos 3fdae8ba2e8ba2e8
seed 3 tier 0 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 11 sector 2 pos 3fbe0f83e0f83e10
seed 3 tier 1 moves: 0:22 396:4 792:16 1188:23 1584:3 1980:12 2376:9 2772:6 3168:2 3564:9 3960:14 4356:21 4752:11 5148:18
seed 3 tier 1 hash: 9c0b17dfbcdab911
seed 3 tier 1 first 0: 0
seed 3 tier 1 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 22 sector 0 pos 3f6f07c1f07c1f08
seed 3 tier 1 first 1: 16
seed 3 tier 1 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 17 sector 10 pos 3fdae8ba2e8ba2e8
seed 3 tier 1 first 2: 22
seed 3 tier 1 hit 2: outcome 3 steps 22 left 2 last 2 share 3fd3333333333333 purples 22 sector 4 pos 3fc5d1745d1745d1
seed 3 tier 1 first 3: 121
seed 3 tier 1 hit 3: outcome 4 steps 121 left 2 last 3 share 3fe0000000000000 purples 22 sector 22 pos 3fed745d1745d174
seed 3 tier 1 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 22 sector 3 pos 3fc4d9364d9364d9
seed 3 tier 1 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 22 sector 3 pos 3fc0f83e0f83e0f8
seed 3 tier 1 grey blue: outcome 3 steps 22 left 1 last 2 share 3fd3333333333333 purples 22 sector 4 pos 3fc5d1745d1745d1
seed 3 tier 1 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 22 sector 4 pos 3fc5d1745d1745d1
seed 3 tier 1 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 22 sector 3 pos 3fc1f07c1f07c1f0
seed 3 tier 1 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 22 sector 0 pos 3f6f07c1f07c1f08
seed 3 tier 1 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 22 sector 9 pos 3fd87c1f07c1f07c
seed 3 tier 1 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 22 sector 23 pos 3fefe0f83e0f83e1
seed 3 tier 1 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 22 sector 23 pos 3fefe0f83e0f83e1
seed 3 tier 1 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 4 sector 23 pos 3feee8ba2e8ba2e9
seed 3 tier 1 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 16 sector 10 pos 3fdae8ba2e8ba2e8
seed 3 tier 1 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 11 sector 2 pos 3fbe0f83e0f83e10
seed 3 tier 2 moves: 0:22+4 396:16+23 792:3+12 1188:11+9 1584:6+7 1980:2+9 2376:14+21 2772:11+18 3168:4+6 3564:1+3 3960:10+14 4356:3+16 4752:16+10 5148:4+15
seed 3 tier 2 hash: 8094c50dd9748f0e
seed 3 tier 2 first 0: 0
seed 3 tier 2 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 22,4 sector 0 pos 3f6f07c1f07c1f08
seed 3 tier 2 first 1: 16
seed 3 tier 2 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 22,23 sector 10 pos 3fdae8ba2e8ba2e8
seed 3 tier 2 first 2: 27
seed 3 tier 2 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 22,4 sector 5 pos 3fcaaaaaaaaaaaab
seed 3 tier 2 first 3: 22
seed 3 tier 2 hit 3: outcome 4 steps 22 left 2 last 3 share 3fe0000000000000 purples 22,4 sector 4 pos 3fc5d1745d1745d1
seed 3 tier 2 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 22,4 sector 3 pos 3fc4d9364d9364d9
seed 3 tier 2 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 22,4 sector 3 pos 3fc0f83e0f83e0f8
seed 3 tier 2 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 22,4 sector 5 pos 3fcaaaaaaaaaaaab
seed 3 tier 2 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 22,4 sector 4 pos 3fc5d1745d1745d1
seed 3 tier 2 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 22,4 sector 3 pos 3fc1f07c1f07c1f0
seed 3 tier 2 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 22,4 sector 0 pos 3f6f07c1f07c1f08
seed 3 tier 2 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 22,4 sector 9 pos 3fd87c1f07c1f07c
seed 3 tier 2 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 22,4 sector 23 pos 3fefe0f83e0f83e1
seed 3 tier 2 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 22,4 sector 23 pos 3fefe0f83e0f83e1
seed 3 tier 2 press 400: outcome 4 steps 400 left 2 last 3 share 3fe0000000000000 purples 16,23 sector 23 pos 3feee8ba2e8ba2e9
seed 3 tier 2 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 3,12 sector 10 pos 3fdae8ba2e8ba2e8
seed 3 tier 2 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 16,10 sector 2 pos 3fbe0f83e0f83e10
seed 5 tier 0 moves: 0:13 396:20 792:11 1188:2 1584:18 1980:2 2376:16 2772:13 3168:20 3564:17 3960:19 4356:14 4752:11 5148:5
seed 5 tier 0 hash: 596d785460439231
seed 5 tier 0 first 0: 0
seed 5 tier 0 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13 sector 0 pos 3f6f07c1f07c1f08
seed 5 tier 0 first 1: 16
seed 5 tier 0 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 2 sector 10 pos 3fdae8ba2e8ba2e8
seed 5 tier 0 first 2: 27
seed 5 tier 0 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 13 sector 5 pos 3fcaaaaaaaaaaaab
seed 5 tier 0 first 3: 71
seed 5 tier 0 hit 3: outcome 4 steps 71 left 2 last 3 share 3fe0000000000000 purples 13 sector 13 pos 3fe1555555555555
seed 5 tier 0 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 13 sector 3 pos 3fc4d9364d9364d9
seed 5 tier 0 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 13 sector 3 pos 3fc0f83e0f83e0f8
seed 5 tier 0 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 13 sector 5 pos 3fcaaaaaaaaaaaab
seed 5 tier 0 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 13 sector 4 pos 3fc5d1745d1745d1
seed 5 tier 0 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 13 sector 3 pos 3fc1f07c1f07c1f0
seed 5 tier 0 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13 sector 0 pos 3f6f07c1f07c1f08
seed 5 tier 0 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 13 sector 9 pos 3fd87c1f07c1f07c
seed 5 tier 0 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 13 sector 23 pos 3fefe0f83e0f83e1
seed 5 tier 0 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 13 sector 23 pos 3fefe0f83e0f83e1
seed 5 tier 0 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 20 sector 23 pos 3feee8ba2e8ba2e9
seed 5 tier 0 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 11 sector 10 pos 3fdae8ba2e8ba2e8
seed 5 tier 0 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 11 sector 2 pos 3fbe0f83e0f83e10
seed 5 tier 1 moves: 0:13 396:20 792:11 1188:2 1584:18 1980:2 2376:16 2772:13 3168:20 3564:17 3960:19 4356:14 4752:11 5148:5
seed 5 tier 1 hash: ad86db19df51df9d
seed 5 tier 1 first 0: 0
seed 5 tier 1 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13 sector 0 pos 3f6f07c1f07c1f08
seed 5 tier 1 first 1: 16
seed 5 tier 1 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 2 sector 10 pos 3fdae8ba2e8ba2e8
seed 5 tier 1 first 2: 22
seed 5 tier 1 hit 2: outcome 3 steps 22 left 2 last 2 share 3fd3333333333333 purples 13 sector 4 pos 3fc5d1745d1745d1
seed 5 tier 1 first 3: 71
seed 5 tier 1 hit 3: outcome 4 steps 71 left 2 last 3 share 3fe0000000000000 purples 13 sector 13 pos 3fe1555555555555
seed 5 tier 1 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 13 sector 3 pos 3fc4d9364d9364d9
seed 5 tier 1 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 13 sector 3 pos 3fc0f83e0f83e0f8
seed 5 tier 1 grey blue: outcome 3 steps 22 left 1 last 2 share 3fd3333333333333 purples 13 sector 4 pos 3fc5d1745d1745d1
seed 5 tier 1 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 13 sector 4 pos 3fc5d1745d1745d1
seed 5 tier 1 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 13 sector 3 pos 3fc1f07c1f07c1f0
seed 5 tier 1 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13 sector 0 pos 3f6f07c1f07c1f08
seed 5 tier 1 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 13 sector 9 pos 3fd87c1f07c1f07c
seed 5 tier 1 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 13 sector 23 pos 3fefe0f83e0f83e1
seed 5 tier 1 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 13 sector 23 pos 3fefe0f83e0f83e1
seed 5 tier 1 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 20 sector 23 pos 3feee8ba2e8ba2e9
seed 5 tier 1 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 11 sector 10 pos 3fdae8ba2e8ba2e8
seed 5 tier 1 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 11 sector 2 pos 3fbe0f83e0f83e10
seed 5 tier 2 moves: 0:13+20 396:11+2 792:18+16 1188:13+20 1584:17+14 1980:13+11 2376:11+5 2772:13+19 3168:20+5 3564:0+7 3960:17+11 4356:8+15 4752:19+10 5148:23+15
seed 5 tier 2 hash: 80a963c7c99d68d7
seed 5 tier 2 first 0: 0
seed 5 tier 2 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13,20 sector 0 pos 3f6f07c1f07c1f08
seed 5 tier 2 first 1: 16
seed 5 tier 2 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 23,18 sector 10 pos 3fdae8ba2e8ba2e8
seed 5 tier 2 first 2: 27
seed 5 tier 2 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 13,20 sector 5 pos 3fcaaaaaaaaaaaab
seed 5 tier 2 first 3: 71
seed 5 tier 2 hit 3: outcome 4 steps 71 left 2 last 3 share 3fe0000000000000 purples 13,20 sector 13 pos 3fe1555555555555
seed 5 tier 2 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 13,20 sector 3 pos 3fc4d9364d9364d9
seed 5 tier 2 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 13,20 sector 3 pos 3fc0f83e0f83e0f8
seed 5 tier 2 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 13,20 sector 5 pos 3fcaaaaaaaaaaaab
seed 5 tier 2 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 13,20 sector 4 pos 3fc5d1745d1745d1
seed 5 tier 2 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 13,20 sector 3 pos 3fc1f07c1f07c1f0
seed 5 tier 2 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13,20 sector 0 pos 3f6f07c1f07c1f08
seed 5 tier 2 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 13,20 sector 9 pos 3fd87c1f07c1f07c
seed 5 tier 2 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 13,20 sector 23 pos 3fefe0f83e0f83e1
seed 5 tier 2 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 13,20 sector 23 pos 3fefe0f83e0f83e1
seed 5 tier 2 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 11,2 sector 23 pos 3feee8ba2e8ba2e9
seed 5 tier 2 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 18,16 sector 10 pos 3fdae8ba2e8ba2e8
seed 5 tier 2 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 19,10 sector 2 pos 3fbe0f83e0f83e10
seed 9 tier 0 moves: 0:2 396:17 792:3 1188:0 1584:8 1980:15 2376:6 2772:12 3168:1 3564:8 3960:4 4356:22 4752:8 5148:20
seed 9 tier 0 hash: ff8c5beb30d7bd7d
seed 9 tier 0 first 0: 0
seed 9 tier 0 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 2 sector 0 pos 3f6f07c1f07c1f08
seed 9 tier 0 first 1: 16
seed 9 tier 0 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 17 sector 10 pos 3fdae8ba2e8ba2e8
seed 9 tier 0 first 2: 27
seed 9 tier 0 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 2 sector 5 pos 3fcaaaaaaaaaaaab
seed 9 tier 0 first 3: 11
seed 9 tier 0 hit 3: outcome 4 steps 11 left 2 last 3 share 3fe0000000000000 purples 2 sector 2 pos 3fb64d9364d9364e
seed 9 tier 0 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 2 sector 3 pos 3fc4d9364d9364d9
seed 9 tier 0 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 2 sector 3 pos 3fc0f83e0f83e0f8
seed 9 tier 0 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 2 sector 5 pos 3fcaaaaaaaaaaaab
seed 9 tier 0 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 2 sector 4 pos 3fc5d1745d1745d1
seed 9 tier 0 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 2 sector 3 pos 3fc1f07c1f07c1f0
seed 9 tier 0 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 2 sector 0 pos 3f6f07c1f07c1f08
seed 9 tier 0 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 2 sector 9 pos 3fd87c1f07c1f07c
seed 9 tier 0 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 2 sector 23 pos 3fefe0f83e0f83e1
seed 9 tier 0 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 2 sector 23 pos 3fefe0f83e0f83e1
seed 9 tier 0 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 17 sector 23 pos 3feee8ba2e8ba2e9
seed 9 tier 0 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 3 sector 10 pos 3fdae8ba2e8ba2e8
seed 9 tier 0 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 8 sector 2 pos 3fbe0f83e0f83e10
seed 9 tier 1 moves: 0:2 396:17 792:3 1188:0 1584:8 1980:15 2376:6 2772:12 3168:1 3564:8 3960:4 4356:22 4752:8 5148:20
seed 9 tier 1 hash: 2a47ebb82ccb7189
seed 9 tier 1 first 0: 0
seed 9 tier 1 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 2 sector 0 pos 3f6f07c1f07c1f08
seed 9 tier 1 first 1: 16
seed 9 tier 1 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 17 sector 10 pos 3fdae8ba2e8ba2e8
seed 9 tier 1 first 2: 22
seed 9 tier 1 hit 2: outcome 3 steps 22 left 2 last 2 share 3fd3333333333333 purples 2 sector 4 pos 3fc5d1745d1745d1
seed 9 tier 1 first 3: 11
seed 9 tier 1 hit 3: outcome 4 steps 11 left 2 last 3 share 3fe0000000000000 purples 2 sector 2 pos 3fb64d9364d9364e
seed 9 tier 1 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 2 sector 3 pos 3fc4d9364d9364d9
seed 9 tier 1 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 2 sector 3 pos 3fc0f83e0f83e0f8
seed 9 tier 1 grey blue: outcome 3 steps 22 left 1 last 2 share 3fd3333333333333 purples 2 sector 4 pos 3fc5d1745d1745d1
seed 9 tier 1 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 2 sector 4 pos 3fc5d1745d1745d1
seed 9 tier 1 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 2 sector 3 pos 3fc1f07c1f07c1f0
seed 9 tier 1 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 2 sector 0 pos 3f6f07c1f07c1f08
seed 9 tier 1 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 2 sector 9 pos 3fd87c1f07c1f07c
seed 9 tier 1 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 2 sector 23 pos 3fefe0f83e0f83e1
seed 9 tier 1 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 2 sector 23 pos 3fefe0f83e0f83e1
seed 9 tier 1 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 17 sector 23 pos 3feee8ba2e8ba2e9
seed 9 tier 1 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 3 sector 10 pos 3fdae8ba2e8ba2e8
seed 9 tier 1 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 8 sector 2 pos 3fbe0f83e0f83e10
seed 9 tier 2 moves: 0:2+17 396:0+8 792:15+6 1188:6+12 1584:1+8 1980:4+22 2376:22+8 2772:20+2 3168:18+21 3564:14+10 3960:4+14 4356:18+3 4752:14+17 5148:12+6
seed 9 tier 2 hash: 24009e873c36a182
seed 9 tier 2 first 0: 0
seed 9 tier 2 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 2,17 sector 0 pos 3f6f07c1f07c1f08
seed 9 tier 2 first 1: 16
seed 9 tier 2 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 16,11 sector 10 pos 3fdae8ba2e8ba2e8
seed 9 tier 2 first 2: 27
seed 9 tier 2 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 2,17 sector 5 pos 3fcaaaaaaaaaaaab
seed 9 tier 2 first 3: 11
seed 9 tier 2 hit 3: outcome 4 steps 11 left 2 last 3 share 3fe0000000000000 purples 2,17 sector 2 pos 3fb64d9364d9364e
seed 9 tier 2 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 2,17 sector 3 pos 3fc4d9364d9364d9
seed 9 tier 2 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 2,17 sector 3 pos 3fc0f83e0f83e0f8
seed 9 tier 2 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 2,17 sector 5 pos 3fcaaaaaaaaaaaab
seed 9 tier 2 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 2,17 sector 4 pos 3fc5d1745d1745d1
seed 9 tier 2 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 2,17 sector 3 pos 3fc1f07c1f07c1f0
seed 9 tier 2 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 2,17 sector 0 pos 3f6f07c1f07c1f08
seed 9 tier 2 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 2,17 sector 9 pos 3fd87c1f07c1f07c
seed 9 tier 2 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 2,17 sector 23 pos 3fefe0f83e0f83e1
seed 9 tier 2 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 2,17 sector 23 pos 3fefe0f83e0f83e1
seed 9 tier 2 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 0,8 sector 23 pos 3feee8ba2e8ba2e9
seed 9 tier 2 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 15,6 sector 10 pos 3fdae8ba2e8ba2e8
seed 9 tier 2 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 14,17 sector 2 pos 3fbe0f83e0f83e10
seed 77 tier 0 moves: 0:16 396:18 792:6 1188:4 1584:23 1980:18 2376:5 2772:0 3168:14 3564:16 3960:1 4356:11 4752:7 5148:10
seed 77 tier 0 hash: eebe3f4e4232b89c
seed 77 tier 0 first 0: 0
seed 77 tier 0 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16 sector 0 pos 3f6f07c1f07c1f08
seed 77 tier 0 first 1: 16
seed 77 tier 0 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 20 sector 10 pos 3fdae8ba2e8ba2e8
seed 77 tier 0 first 2: 27
seed 77 tier 0 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 16 sector 5 pos 3fcaaaaaaaaaaaab
seed 77 tier 0 first 3: 88
seed 77 tier 0 hit 3: outcome 4 steps 88 left 2 last 3 share 3fe0000000000000 purples 16 sector 16 pos 3fe5745d1745d174
seed 77 tier 0 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 16 sector 3 pos 3fc4d9364d9364d9
seed 77 tier 0 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 16 sector 3 pos 3fc0f83e0f83e0f8
seed 77 tier 0 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 16 sector 5 pos 3fcaaaaaaaaaaaab
seed 77 tier 0 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 16 sector 4 pos 3fc5d1745d1745d1
seed 77 tier 0 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 16 sector 3 pos 3fc1f07c1f07c1f0
seed 77 tier 0 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16 sector 0 pos 3f6f07c1f07c1f08
seed 77 tier 0 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 16 sector 9 pos 3fd87c1f07c1f07c
seed 77 tier 0 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 16 sector 23 pos 3fefe0f83e0f83e1
seed 77 tier 0 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 16 sector 23 pos 3fefe0f83e0f83e1
seed 77 tier 0 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 18 sector 23 pos 3feee8ba2e8ba2e9
seed 77 tier 0 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 6 sector 10 pos 3fdae8ba2e8ba2e8
seed 77 tier 0 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 7 sector 2 pos 3fbe0f83e0f83e10
seed 77 tier 1 moves: 0:16 396:18 792:6 1188:4 1584:23 1980:18 2376:5 2772:0 3168:14 3564:16 3960:1 4356:11 4752:7 5148:10
seed 77 tier 1 hash: d854e5b77136b748
seed 77 tier 1 first 0: 0
seed 77 tier 1 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16 sector 0 pos 3f6f07c1f07c1f08
seed 77 tier 1 first 1: 16
seed 77 tier 1 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 20 sector 10 pos 3fdae8ba2e8ba2e8
seed 77 tier 1 first 2: 22
seed 77 tier 1 hit 2: outcome 3 steps 22 left 2 last 2 share 3fd3333333333333 purples 16 sector 4 pos 3fc5d1745d1745d1
seed 77 tier 1 first 3: 88
seed 77 tier 1 hit 3: outcome 4 steps 88 left 2 last 3 share 3fe0000000000000 purples 16 sector 16 pos 3fe5745d1745d174
seed 77 tier 1 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 16 sector 3 pos 3fc4d9364d9364d9
seed 77 tier 1 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 16 sector 3 pos 3fc0f83e0f83e0f8
seed 77 tier 1 grey blue: outcome 3 steps 22 left 1 last 2 share 3fd3333333333333 purples 16 sector 4 pos 3fc5d1745d1745d1
seed 77 tier 1 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 16 sector 4 pos 3fc5d1745d1745d1
seed 77 tier 1 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 16 sector 3 pos 3fc1f07c1f07c1f0
seed 77 tier 1 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16 sector 0 pos 3f6f07c1f07c1f08
seed 77 tier 1 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 16 sector 9 pos 3fd87c1f07c1f07c
seed 77 tier 1 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 16 sector 23 pos 3fefe0f83e0f83e1
seed 77 tier 1 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 16 sector 23 pos 3fefe0f83e0f83e1
seed 77 tier 1 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 18 sector 23 pos 3feee8ba2e8ba2e9
seed 77 tier 1 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 6 sector 10 pos 3fdae8ba2e8ba2e8
seed 77 tier 1 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 7 sector 2 pos 3fbe0f83e0f83e10
seed 77 tier 2 moves: 0:16+18 396:6+5 792:4+23 1188:18+5 1584:0+14 1980:16+1 2376:11+7 2772:23+17 3168:15+4 3564:17+10 3960:8+1 4356:14+20 4752:18+13 5148:14+18
seed 77 tier 2 hash: 245ea24021f4db13
seed 77 tier 2 first 0: 0
seed 77 tier 2 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16,18 sector 0 pos 3f6f07c1f07c1f08
seed 77 tier 2 first 1: 16
seed 77 tier 2 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 13,2 sector 10 pos 3fdae8ba2e8ba2e8
seed 77 tier 2 first 2: 27
seed 77 tier 2 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 16,18 sector 5 pos 3fcaaaaaaaaaaaab
seed 77 tier 2 first 3: 88
seed 77 tier 2 hit 3: outcome 4 steps 88 left 2 last 3 share 3fe0000000000000 purples 16,18 sector 16 pos 3fe5745d1745d174
seed 77 tier 2 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 16,18 sector 3 pos 3fc4d9364d9364d9
seed 77 tier 2 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 16,18 sector 3 pos 3fc0f83e0f83e0f8
seed 77 tier 2 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 16,18 sector 5 pos 3fcaaaaaaaaaaaab
seed 77 tier 2 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 16,18 sector 4 pos 3fc5d1745d1745d1
seed 77 tier 2 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 16,18 sector 3 pos 3fc1f07c1f07c1f0
seed 77 tier 2 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16,18 sector 0 pos 3f6f07c1f07c1f08
seed 77 tier 2 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 16,18 sector 9 pos 3fd87c1f07c1f07c
seed 77 tier 2 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 16,18 sector 23 pos 3fefe0f83e0f83e1
seed 77 tier 2 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 16,18 sector 23 pos 3fefe0f83e0f83e1
seed 77 tier 2 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 6,5 sector 23 pos 3feee8ba2e8ba2e9
seed 77 tier 2 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 4,23 sector 10 pos 3fdae8ba2e8ba2e8
seed 77 tier 2 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 18,13 sector 2 pos 3fbe0f83e0f83e10
seed -1 tier 0 moves: 0:16 396:4 792:12 1188:9 1584:15 1980:9 2376:18 2772:10 3168:18 3564:14 3960:18 4356:3 4752:21 5148:5
seed -1 tier 0 hash: bab1d295798c5716
seed -1 tier 0 first 0: 0
seed -1 tier 0 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16 sector 0 pos 3f6f07c1f07c1f08
seed -1 tier 0 first 1: 16
seed -1 tier 0 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 1 sector 10 pos 3fdae8ba2e8ba2e8
seed -1 tier 0 first 2: 27
seed -1 tier 0 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 16 sector 5 pos 3fcaaaaaaaaaaaab
seed -1 tier 0 first 3: 88
seed -1 tier 0 hit 3: outcome 4 steps 88 left 2 last 3 share 3fe0000000000000 purples 16 sector 16 pos 3fe5745d1745d174
seed -1 tier 0 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 16 sector 3 pos 3fc4d9364d9364d9
seed -1 tier 0 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 16 sector 3 pos 3fc0f83e0f83e0f8
seed -1 tier 0 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 16 sector 5 pos 3fcaaaaaaaaaaaab
seed -1 tier 0 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 16 sector 4 pos 3fc5d1745d1745d1
seed -1 tier 0 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 16 sector 3 pos 3fc1f07c1f07c1f0
seed -1 tier 0 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16 sector 0 pos 3f6f07c1f07c1f08
seed -1 tier 0 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 16 sector 9 pos 3fd87c1f07c1f07c
seed -1 tier 0 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 16 sector 23 pos 3fefe0f83e0f83e1
seed -1 tier 0 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 16 sector 23 pos 3fefe0f83e0f83e1
seed -1 tier 0 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 4 sector 23 pos 3feee8ba2e8ba2e9
seed -1 tier 0 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 12 sector 10 pos 3fdae8ba2e8ba2e8
seed -1 tier 0 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 21 sector 2 pos 3fbe0f83e0f83e10
seed -1 tier 1 moves: 0:16 396:4 792:12 1188:9 1584:15 1980:9 2376:18 2772:10 3168:18 3564:14 3960:18 4356:3 4752:21 5148:5
seed -1 tier 1 hash: f23ac789eb2e2be1
seed -1 tier 1 first 0: 0
seed -1 tier 1 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16 sector 0 pos 3f6f07c1f07c1f08
seed -1 tier 1 first 1: 16
seed -1 tier 1 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 1 sector 10 pos 3fdae8ba2e8ba2e8
seed -1 tier 1 first 2: 22
seed -1 tier 1 hit 2: outcome 3 steps 22 left 2 last 2 share 3fd3333333333333 purples 16 sector 4 pos 3fc5d1745d1745d1
seed -1 tier 1 first 3: 88
seed -1 tier 1 hit 3: outcome 4 steps 88 left 2 last 3 share 3fe0000000000000 purples 16 sector 16 pos 3fe5745d1745d174
seed -1 tier 1 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 16 sector 3 pos 3fc4d9364d9364d9
seed -1 tier 1 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 16 sector 3 pos 3fc0f83e0f83e0f8
seed -1 tier 1 grey blue: outcome 3 steps 22 left 1 last 2 share 3fd3333333333333 purples 16 sector 4 pos 3fc5d1745d1745d1
seed -1 tier 1 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 16 sector 4 pos 3fc5d1745d1745d1
seed -1 tier 1 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 16 sector 3 pos 3fc1f07c1f07c1f0
seed -1 tier 1 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16 sector 0 pos 3f6f07c1f07c1f08
seed -1 tier 1 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 16 sector 9 pos 3fd87c1f07c1f07c
seed -1 tier 1 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 16 sector 23 pos 3fefe0f83e0f83e1
seed -1 tier 1 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 16 sector 23 pos 3fefe0f83e0f83e1
seed -1 tier 1 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 4 sector 23 pos 3feee8ba2e8ba2e9
seed -1 tier 1 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 12 sector 10 pos 3fdae8ba2e8ba2e8
seed -1 tier 1 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 21 sector 2 pos 3fbe0f83e0f83e10
seed -1 tier 2 moves: 0:16+4 396:12+9 792:15+18 1188:10+14 1584:18+3 1980:21+5 2376:0+20 2772:3+9 3168:1+20 3564:22+7 3960:1+9 4356:3+11 4752:1+2 5148:7+11
seed -1 tier 2 hash: 533fd0729fb08e8e
seed -1 tier 2 first 0: 0
seed -1 tier 2 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16,4 sector 0 pos 3f6f07c1f07c1f08
seed -1 tier 2 first 1: 16
seed -1 tier 2 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 13,5 sector 10 pos 3fdae8ba2e8ba2e8
seed -1 tier 2 first 2: 27
seed -1 tier 2 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 16,4 sector 5 pos 3fcaaaaaaaaaaaab
seed -1 tier 2 first 3: 22
seed -1 tier 2 hit 3: outcome 4 steps 22 left 2 last 3 share 3fe0000000000000 purples 16,4 sector 4 pos 3fc5d1745d1745d1
seed -1 tier 2 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 16,4 sector 3 pos 3fc4d9364d9364d9
seed -1 tier 2 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 16,4 sector 3 pos 3fc0f83e0f83e0f8
seed -1 tier 2 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 16,4 sector 5 pos 3fcaaaaaaaaaaaab
seed -1 tier 2 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 16,4 sector 4 pos 3fc5d1745d1745d1
seed -1 tier 2 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 16,4 sector 3 pos 3fc1f07c1f07c1f0
seed -1 tier 2 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 16,4 sector 0 pos 3f6f07c1f07c1f08
seed -1 tier 2 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 16,4 sector 9 pos 3fd87c1f07c1f07c
seed -1 tier 2 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 16,4 sector 23 pos 3fefe0f83e0f83e1
seed -1 tier 2 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 16,4 sector 23 pos 3fefe0f83e0f83e1
seed -1 tier 2 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 12,9 sector 23 pos 3feee8ba2e8ba2e9
seed -1 tier 2 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 15,18 sector 10 pos 3fdae8ba2e8ba2e8
seed -1 tier 2 press 5000: outcome 4 steps 5000 left 2 last 3 share 3fe0000000000000 purples 1,2 sector 2 pos 3fbe0f83e0f83e10
seed -9223372036854775808 tier 0 moves: 0:21 396:1 792:8 1188:12 1584:9 1980:23 2376:1 2772:6 3168:12 3564:0 3960:15 4356:19 4752:10 5148:15
seed -9223372036854775808 tier 0 hash: 3a7b0565f6302f43
seed -9223372036854775808 tier 0 first 0: 0
seed -9223372036854775808 tier 0 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 21 sector 0 pos 3f6f07c1f07c1f08
seed -9223372036854775808 tier 0 first 1: 16
seed -9223372036854775808 tier 0 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 22 sector 10 pos 3fdae8ba2e8ba2e8
seed -9223372036854775808 tier 0 first 2: 27
seed -9223372036854775808 tier 0 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 21 sector 5 pos 3fcaaaaaaaaaaaab
seed -9223372036854775808 tier 0 first 3: 115
seed -9223372036854775808 tier 0 hit 3: outcome 4 steps 115 left 2 last 3 share 3fe0000000000000 purples 21 sector 21 pos 3fec000000000000
seed -9223372036854775808 tier 0 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 21 sector 3 pos 3fc4d9364d9364d9
seed -9223372036854775808 tier 0 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 21 sector 3 pos 3fc0f83e0f83e0f8
seed -9223372036854775808 tier 0 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 21 sector 5 pos 3fcaaaaaaaaaaaab
seed -9223372036854775808 tier 0 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 21 sector 4 pos 3fc5d1745d1745d1
seed -9223372036854775808 tier 0 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 21 sector 3 pos 3fc1f07c1f07c1f0
seed -9223372036854775808 tier 0 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 21 sector 0 pos 3f6f07c1f07c1f08
seed -9223372036854775808 tier 0 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 21 sector 9 pos 3fd87c1f07c1f07c
seed -9223372036854775808 tier 0 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 21 sector 23 pos 3fefe0f83e0f83e1
seed -9223372036854775808 tier 0 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 21 sector 23 pos 3fefe0f83e0f83e1
seed -9223372036854775808 tier 0 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 1 sector 23 pos 3feee8ba2e8ba2e9
seed -9223372036854775808 tier 0 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 8 sector 10 pos 3fdae8ba2e8ba2e8
seed -9223372036854775808 tier 0 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 10 sector 2 pos 3fbe0f83e0f83e10
seed -9223372036854775808 tier 1 moves: 0:21 396:1 792:8 1188:12 1584:9 1980:23 2376:1 2772:6 3168:12 3564:0 3960:15 4356:19 4752:10 5148:15
seed -9223372036854775808 tier 1 hash: 328a70c6ab75f12f
seed -9223372036854775808 tier 1 first 0: 0
seed -9223372036854775808 tier 1 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 21 sector 0 pos 3f6f07c1f07c1f08
seed -9223372036854775808 tier 1 first 1: 16
seed -9223372036854775808 tier 1 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 22 sector 10 pos 3fdae8ba2e8ba2e8
seed -9223372036854775808 tier 1 first 2: 22
seed -9223372036854775808 tier 1 hit 2: outcome 3 steps 22 left 2 last 2 share 3fd3333333333333 purples 21 sector 4 pos 3fc5d1745d1745d1
seed -9223372036854775808 tier 1 first 3: 115
seed -9223372036854775808 tier 1 hit 3: outcome 4 steps 115 left 2 last 3 share 3fe0000000000000 purples 21 sector 21 pos 3fec000000000000
seed -9223372036854775808 tier 1 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 21 sector 3 pos 3fc4d9364d9364d9
seed -9223372036854775808 tier 1 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 21 sector 3 pos 3fc0f83e0f83e0f8
seed -9223372036854775808 tier 1 grey blue: outcome 3 steps 22 left 1 last 2 share 3fd3333333333333 purples 21 sector 4 pos 3fc5d1745d1745d1
seed -9223372036854775808 tier 1 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 21 sector 4 pos 3fc5d1745d1745d1
seed -9223372036854775808 tier 1 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 21 sector 3 pos 3fc1f07c1f07c1f0
seed -9223372036854775808 tier 1 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 21 sector 0 pos 3f6f07c1f07c1f08
seed -9223372036854775808 tier 1 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 21 sector 9 pos 3fd87c1f07c1f07c
seed -9223372036854775808 tier 1 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 21 sector 23 pos 3fefe0f83e0f83e1
seed -9223372036854775808 tier 1 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 21 sector 23 pos 3fefe0f83e0f83e1
seed -9223372036854775808 tier 1 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 1 sector 23 pos 3feee8ba2e8ba2e9
seed -9223372036854775808 tier 1 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 8 sector 10 pos 3fdae8ba2e8ba2e8
seed -9223372036854775808 tier 1 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 10 sector 2 pos 3fbe0f83e0f83e10
seed -9223372036854775808 tier 2 moves: 0:21+1 396:8+12 792:23+1 1188:6+12 1584:0+15 1980:19+10 2376:10+15 2772:14+12 3168:5+8 3564:9+10 3960:21+13 4356:6+17 4752:17+6 5148:22+17
seed -9223372036854775808 tier 2 hash: 5142873b22f38abd
seed -9223372036854775808 tier 2 first 0: 0
seed -9223372036854775808 tier 2 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 21,1 sector 0 pos 3f6f07c1f07c1f08
seed -9223372036854775808 tier 2 first 1: 16
seed -9223372036854775808 tier 2 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 4,7 sector 10 pos 3fdae8ba2e8ba2e8
seed -9223372036854775808 tier 2 first 2: 27
seed -9223372036854775808 tier 2 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 21,1 sector 5 pos 3fcaaaaaaaaaaaab
seed -9223372036854775808 tier 2 first 3: 5
seed -9223372036854775808 tier 2 hit 3: outcome 4 steps 5 left 2 last 3 share 3fe0000000000000 purples 21,1 sector 1 pos 3fa5555555555555
seed -9223372036854775808 tier 2 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 21,1 sector 3 pos 3fc4d9364d9364d9
seed -9223372036854775808 tier 2 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 21,1 sector 3 pos 3fc0f83e0f83e0f8
seed -9223372036854775808 tier 2 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 21,1 sector 5 pos 3fcaaaaaaaaaaaab
seed -9223372036854775808 tier 2 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 21,1 sector 4 pos 3fc5d1745d1745d1
seed -9223372036854775808 tier 2 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 21,1 sector 3 pos 3fc1f07c1f07c1f0
seed -9223372036854775808 tier 2 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 21,1 sector 0 pos 3f6f07c1f07c1f08
seed -9223372036854775808 tier 2 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 21,1 sector 9 pos 3fd87c1f07c1f07c
seed -9223372036854775808 tier 2 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 21,1 sector 23 pos 3fefe0f83e0f83e1
seed -9223372036854775808 tier 2 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 21,1 sector 23 pos 3fefe0f83e0f83e1
seed -9223372036854775808 tier 2 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 8,12 sector 23 pos 3feee8ba2e8ba2e9
seed -9223372036854775808 tier 2 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 23,1 sector 10 pos 3fdae8ba2e8ba2e8
seed -9223372036854775808 tier 2 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 17,6 sector 2 pos 3fbe0f83e0f83e10
seed 9223372036854775807 tier 0 moves: 0:19 396:16 792:5 1188:13 1584:9 1980:19 2376:6 2772:0 3168:23 3564:19 3960:0 4356:17 4752:11 5148:23
seed 9223372036854775807 tier 0 hash: fb1944f7c8aa858
seed 9223372036854775807 tier 0 first 0: 0
seed 9223372036854775807 tier 0 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 19 sector 0 pos 3f6f07c1f07c1f08
seed 9223372036854775807 tier 0 first 1: 16
seed 9223372036854775807 tier 0 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 17 sector 10 pos 3fdae8ba2e8ba2e8
seed 9223372036854775807 tier 0 first 2: 27
seed 9223372036854775807 tier 0 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 19 sector 5 pos 3fcaaaaaaaaaaaab
seed 9223372036854775807 tier 0 first 3: 104
seed 9223372036854775807 tier 0 hit 3: outcome 4 steps 104 left 2 last 3 share 3fe0000000000000 purples 19 sector 19 pos 3fe9555555555555
seed 9223372036854775807 tier 0 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 19 sector 3 pos 3fc4d9364d9364d9
seed 9223372036854775807 tier 0 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 19 sector 3 pos 3fc0f83e0f83e0f8
seed 9223372036854775807 tier 0 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 19 sector 5 pos 3fcaaaaaaaaaaaab
seed 9223372036854775807 tier 0 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 19 sector 4 pos 3fc5d1745d1745d1
seed 9223372036854775807 tier 0 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 19 sector 3 pos 3fc1f07c1f07c1f0
seed 9223372036854775807 tier 0 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 19 sector 0 pos 3f6f07c1f07c1f08
seed 9223372036854775807 tier 0 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 19 sector 9 pos 3fd87c1f07c1f07c
seed 9223372036854775807 tier 0 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 19 sector 23 pos 3fefe0f83e0f83e1
seed 9223372036854775807 tier 0 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 19 sector 23 pos 3fefe0f83e0f83e1
seed 9223372036854775807 tier 0 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 16 sector 23 pos 3feee8ba2e8ba2e9
seed 9223372036854775807 tier 0 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 5 sector 10 pos 3fdae8ba2e8ba2e8
seed 9223372036854775807 tier 0 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 11 sector 2 pos 3fbe0f83e0f83e10
seed 9223372036854775807 tier 1 moves: 0:19 396:16 792:5 1188:13 1584:9 1980:19 2376:6 2772:0 3168:23 3564:19 3960:0 4356:17 4752:11 5148:23
seed 9223372036854775807 tier 1 hash: 5505bc39701815a4
seed 9223372036854775807 tier 1 first 0: 0
seed 9223372036854775807 tier 1 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 19 sector 0 pos 3f6f07c1f07c1f08
seed 9223372036854775807 tier 1 first 1: 16
seed 9223372036854775807 tier 1 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 17 sector 10 pos 3fdae8ba2e8ba2e8
seed 9223372036854775807 tier 1 first 2: 22
seed 9223372036854775807 tier 1 hit 2: outcome 3 steps 22 left 2 last 2 share 3fd3333333333333 purples 19 sector 4 pos 3fc5d1745d1745d1
seed 9223372036854775807 tier 1 first 3: 104
seed 9223372036854775807 tier 1 hit 3: outcome 4 steps 104 left 2 last 3 share 3fe0000000000000 purples 19 sector 19 pos 3fe9555555555555
seed 9223372036854775807 tier 1 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 19 sector 3 pos 3fc4d9364d9364d9
seed 9223372036854775807 tier 1 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 19 sector 3 pos 3fc0f83e0f83e0f8
seed 9223372036854775807 tier 1 grey blue: outcome 3 steps 22 left 1 last 2 share 3fd3333333333333 purples 19 sector 4 pos 3fc5d1745d1745d1
seed 9223372036854775807 tier 1 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 19 sector 4 pos 3fc5d1745d1745d1
seed 9223372036854775807 tier 1 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 19 sector 3 pos 3fc1f07c1f07c1f0
seed 9223372036854775807 tier 1 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 19 sector 0 pos 3f6f07c1f07c1f08
seed 9223372036854775807 tier 1 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 19 sector 9 pos 3fd87c1f07c1f07c
seed 9223372036854775807 tier 1 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 19 sector 23 pos 3fefe0f83e0f83e1
seed 9223372036854775807 tier 1 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 19 sector 23 pos 3fefe0f83e0f83e1
seed 9223372036854775807 tier 1 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 16 sector 23 pos 3feee8ba2e8ba2e9
seed 9223372036854775807 tier 1 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 5 sector 10 pos 3fdae8ba2e8ba2e8
seed 9223372036854775807 tier 1 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 11 sector 2 pos 3fbe0f83e0f83e10
seed 9223372036854775807 tier 2 moves: 0:19+16 396:5+13 792:9+19 1188:19+6 1584:0+23 1980:19+0 2376:17+11 2772:23+16 3168:6+7 3564:2+14 3960:6+16 4356:0+14 4752:8+21 5148:18+16
seed 9223372036854775807 tier 2 hash: e2b366bb12d8bca6
seed 9223372036854775807 tier 2 first 0: 0
seed 9223372036854775807 tier 2 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 19,16 sector 0 pos 3f6f07c1f07c1f08
seed 9223372036854775807 tier 2 first 1: 16
seed 9223372036854775807 tier 2 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 16,22 sector 10 pos 3fdae8ba2e8ba2e8
seed 9223372036854775807 tier 2 first 2: 27
seed 9223372036854775807 tier 2 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 19,16 sector 5 pos 3fcaaaaaaaaaaaab
seed 9223372036854775807 tier 2 first 3: 88
seed 9223372036854775807 tier 2 hit 3: outcome 4 steps 88 left 2 last 3 share 3fe0000000000000 purples 19,16 sector 16 pos 3fe5745d1745d174
seed 9223372036854775807 tier 2 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 19,16 sector 3 pos 3fc4d9364d9364d9
seed 9223372036854775807 tier 2 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 19,16 sector 3 pos 3fc0f83e0f83e0f8
seed 9223372036854775807 tier 2 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 19,16 sector 5 pos 3fcaaaaaaaaaaaab
seed 9223372036854775807 tier 2 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 19,16 sector 4 pos 3fc5d1745d1745d1
seed 9223372036854775807 tier 2 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 19,16 sector 3 pos 3fc1f07c1f07c1f0
seed 9223372036854775807 tier 2 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 19,16 sector 0 pos 3f6f07c1f07c1f08
seed 9223372036854775807 tier 2 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 19,16 sector 9 pos 3fd87c1f07c1f07c
seed 9223372036854775807 tier 2 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 19,16 sector 23 pos 3fefe0f83e0f83e1
seed 9223372036854775807 tier 2 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 19,16 sector 23 pos 3fefe0f83e0f83e1
seed 9223372036854775807 tier 2 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 5,13 sector 23 pos 3feee8ba2e8ba2e9
seed 9223372036854775807 tier 2 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 9,19 sector 10 pos 3fdae8ba2e8ba2e8
seed 9223372036854775807 tier 2 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 8,21 sector 2 pos 3fbe0f83e0f83e10
seed 123456789012345 tier 0 moves: 0:13 396:6 792:23 1188:4 1584:0 1980:22 2376:13 2772:9 3168:13 3564:0 3960:17 4356:8 4752:1 5148:22
seed 123456789012345 tier 0 hash: 84eb3873e7138a96
seed 123456789012345 tier 0 first 0: 0
seed 123456789012345 tier 0 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13 sector 0 pos 3f6f07c1f07c1f08
seed 123456789012345 tier 0 first 1: 16
seed 123456789012345 tier 0 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 7 sector 10 pos 3fdae8ba2e8ba2e8
seed 123456789012345 tier 0 first 2: 27
seed 123456789012345 tier 0 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 13 sector 5 pos 3fcaaaaaaaaaaaab
seed 123456789012345 tier 0 first 3: 71
seed 123456789012345 tier 0 hit 3: outcome 4 steps 71 left 2 last 3 share 3fe0000000000000 purples 13 sector 13 pos 3fe1555555555555
seed 123456789012345 tier 0 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 13 sector 3 pos 3fc4d9364d9364d9
seed 123456789012345 tier 0 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 13 sector 3 pos 3fc0f83e0f83e0f8
seed 123456789012345 tier 0 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 13 sector 5 pos 3fcaaaaaaaaaaaab
seed 123456789012345 tier 0 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 13 sector 4 pos 3fc5d1745d1745d1
seed 123456789012345 tier 0 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 13 sector 3 pos 3fc1f07c1f07c1f0
seed 123456789012345 tier 0 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13 sector 0 pos 3f6f07c1f07c1f08
seed 123456789012345 tier 0 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 13 sector 9 pos 3fd87c1f07c1f07c
seed 123456789012345 tier 0 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 13 sector 23 pos 3fefe0f83e0f83e1
seed 123456789012345 tier 0 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 13 sector 23 pos 3fefe0f83e0f83e1
seed 123456789012345 tier 0 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 6 sector 23 pos 3feee8ba2e8ba2e9
seed 123456789012345 tier 0 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 23 sector 10 pos 3fdae8ba2e8ba2e8
seed 123456789012345 tier 0 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 1 sector 2 pos 3fbe0f83e0f83e10
seed 123456789012345 tier 1 moves: 0:13 396:6 792:23 1188:4 1584:0 1980:22 2376:13 2772:9 3168:13 3564:0 3960:17 4356:8 4752:1 5148:22
seed 123456789012345 tier 1 hash: 113bcf8f0b26d1c1
seed 123456789012345 tier 1 first 0: 0
seed 123456789012345 tier 1 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13 sector 0 pos 3f6f07c1f07c1f08
seed 123456789012345 tier 1 first 1: 16
seed 123456789012345 tier 1 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 7 sector 10 pos 3fdae8ba2e8ba2e8
seed 123456789012345 tier 1 first 2: 22
seed 123456789012345 tier 1 hit 2: outcome 3 steps 22 left 2 last 2 share 3fd3333333333333 purples 13 sector 4 pos 3fc5d1745d1745d1
seed 123456789012345 tier 1 first 3: 71
seed 123456789012345 tier 1 hit 3: outcome 4 steps 71 left 2 last 3 share 3fe0000000000000 purples 13 sector 13 pos 3fe1555555555555
seed 123456789012345 tier 1 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 13 sector 3 pos 3fc4d9364d9364d9
seed 123456789012345 tier 1 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 13 sector 3 pos 3fc0f83e0f83e0f8
seed 123456789012345 tier 1 grey blue: outcome 3 steps 22 left 1 last 2 share 3fd3333333333333 purples 13 sector 4 pos 3fc5d1745d1745d1
seed 123456789012345 tier 1 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 13 sector 4 pos 3fc5d1745d1745d1
seed 123456789012345 tier 1 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 13 sector 3 pos 3fc1f07c1f07c1f0
seed 123456789012345 tier 1 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13 sector 0 pos 3f6f07c1f07c1f08
seed 123456789012345 tier 1 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 13 sector 9 pos 3fd87c1f07c1f07c
seed 123456789012345 tier 1 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 13 sector 23 pos 3fefe0f83e0f83e1
seed 123456789012345 tier 1 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 13 sector 23 pos 3fefe0f83e0f83e1
seed 123456789012345 tier 1 press 400: outcome 1 steps 400 left 2 last 0 share 0 purples 6 sector 23 pos 3feee8ba2e8ba2e9
seed 123456789012345 tier 1 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 23 sector 10 pos 3fdae8ba2e8ba2e8
seed 123456789012345 tier 1 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 1 sector 2 pos 3fbe0f83e0f83e10
seed 123456789012345 tier 2 moves: 0:13+6 396:23+4 792:0+22 1188:13+9 1584:0+17 1980:8+1 2376:22+7 2772:16+12 3168:20+8 3564:0+21 3960:21+23 4356:16+19 4752:13+4 5148:16+6
seed 123456789012345 tier 2 hash: 803789c46829ee82
seed 123456789012345 tier 2 first 0: 0
seed 123456789012345 tier 2 hit 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13,6 sector 0 pos 3f6f07c1f07c1f08
seed 123456789012345 tier 2 first 1: 16
seed 123456789012345 tier 2 hit 1: outcome 0 steps 100000 left 1 last 1 share 0 purples 15,17 sector 10 pos 3fdae8ba2e8ba2e8
seed 123456789012345 tier 2 first 2: 27
seed 123456789012345 tier 2 hit 2: outcome 3 steps 27 left 2 last 2 share 3fd3333333333333 purples 13,6 sector 5 pos 3fcaaaaaaaaaaaab
seed 123456789012345 tier 2 first 3: 33
seed 123456789012345 tier 2 hit 3: outcome 4 steps 33 left 2 last 3 share 3fe0000000000000 purples 13,6 sector 6 pos 3fd03e0f83e0f83e
seed 123456789012345 tier 2 grey: outcome 0 steps 21 left 1 last 1 share 0 purples 13,6 sector 3 pos 3fc4d9364d9364d9
seed 123456789012345 tier 2 grey grey: outcome 2 steps 17 left 0 last 1 share 0 purples 13,6 sector 3 pos 3fc0f83e0f83e0f8
seed 123456789012345 tier 2 grey blue: outcome 3 steps 27 left 1 last 2 share 3fd3333333333333 purples 13,6 sector 5 pos 3fcaaaaaaaaaaaab
seed 123456789012345 tier 2 extra grey grey: outcome 0 steps 22 left 1 last 1 share 0 purples 13,6 sector 4 pos 3fc5d1745d1745d1
seed 123456789012345 tier 2 extra grey grey grey: outcome 2 steps 18 left 0 last 1 share 0 purples 13,6 sector 3 pos 3fc1f07c1f07c1f0
seed 123456789012345 tier 2 press 0: outcome 1 steps 0 left 2 last 0 share 0 purples 13,6 sector 0 pos 3f6f07c1f07c1f08
seed 123456789012345 tier 2 press 50: outcome 1 steps 50 left 2 last 0 share 0 purples 13,6 sector 9 pos 3fd87c1f07c1f07c
seed 123456789012345 tier 2 press 131: outcome 1 steps 131 left 2 last 0 share 0 purples 13,6 sector 23 pos 3fefe0f83e0f83e1
seed 123456789012345 tier 2 press 132: outcome 1 steps 132 left 2 last 0 share 0 purples 13,6 sector 23 pos 3fefe0f83e0f83e1
seed 123456789012345 tier 2 press 400: outcome 4 steps 400 left 2 last 3 share 3fe0000000000000 purples 23,4 sector 23 pos 3feee8ba2e8ba2e9
seed 123456789012345 tier 2 press 1000: outcome 1 steps 1000 left 2 last 0 share 0 purples 0,22 sector 10 pos 3fdae8ba2e8ba2e8
seed 123456789012345 tier 2 press 5000: outcome 1 steps 5000 left 2 last 0 share 0 purples 13,4 sector 2 pos 3fbe0f83e0f83e10
kaze_sx2 factory: torque 4076000000000000 power 40666608eff2f597 half 403652199e8dc2ec
kaze_sx2 share 0.3: 3ff03faa0b5f0c27,3ff03faa0b5f0c27,3ff03faa0b5f0c27 / 3ff0268a2339feac,3ff02fa26dfe6e20,3ff038bab8c2dd93 torque 407696f0bfd4028c power 40670daaa784cc20 half 403633584a61182b knock false curve b383cf12c7de521c
kaze_sx2 share 0.5: 3ff071524fbbd7ab,3ff071524fbbd7ab,3ff071524fbbd7ab / 3ff04499996906ad,3ff054c9edf19333,3ff064fa427a1fb9 torque 4076fac082b6a536 power 40677ecf248138b8 half 40361f948dbed93b knock false curve b235f226c21f458d
apex_ultra factory: torque 407b900000000000 power 406e1edbeab7b8e6 half 403565910783f578
apex_ultra share 0.3: 3ff040923b9abccb,3ff040923b9abccb,3ff040923b9abccb / 3ff0298294080ba8,3ff032bc0a42b8e9,3ff03bf5807d662b torque 407c50ef633efe9b power 406f0f5d0485a0e2 half 403547b10ac3395c knock false curve 6df4cd1f7e63d756
apex_ultra share 0.5: 3ff072d5c9fb4d6e,3ff072d5c9fb4d6e,3ff072d5c9fb4d6e / 3ff049d294218d35,3ff05a3a434573b3,3ff06aa1f2695a30 torque 407cd01ad2c0a183 power 406fb27d6e3ce7c5 half 403534ad1cd794bb knock false curve 4e4e149b902992b8
zephyr_37 factory: torque 4076b00000000000 power 406ef88ac70a69b4 half 40353461266bf619
zephyr_37 share 0.3: 3ff045b347a125c1,3ff045b347a125c1,3ff045b347a125c1 / 3ff03ff994f214f1,3ff049ee9f2dac9f,3ff053e3a969444d torque 40778073b1f43f73 power 4070145b439adb94 half 40350659633ed701 knock false curve 78aaaa47998df120
zephyr_37 share 0.5: 3ff07b322fd26ade,3ff07b322fd26ade,3ff07b322fd26ade / 3ff071138cced8f4,3ff082ad015a9f14,3ff0944675e66534 torque 40780b63e780a3ba power 40707ae0abc4f1b3 half 4034e89a4c342a7b knock false curve 637f1b220fcd136f
horizon_gtx factory: torque 4076100000000000 power 4069d14f5271e187 half 4035264b68a4c4ba
horizon_gtx share 0.3: 3ff04245366297ad,3ff04245366297ad,3ff04245366297ad / 3ff03066aa019b94,3ff039de440fb13f,3ff04355de1dc6ea torque 4076b95ed1bae4ed power 406aab4ce806a827 half 4034ea6498a11a77 knock false curve 37698129ca5a8cb0
horizon_gtx share 0.5: 3ff075a49b970ffd,3ff075a49b970ffd,3ff075a49b970ffd / 3ff055ebe12ddf57,3ff066ba408c987b,3ff077889feb51a0 torque 4077298b9a2615ea power 406b3ebf3af0bdae half 4034c4369aeff0df knock false curve de47254fe33f7587
vanguard_v8 factory: torque 407f400000000000 power 40725cdeabb14fc8 half 403518cd7e18147c
vanguard_v8 share 0.3: 3ff047746e6f0ffe,3ff047746e6f0ffe,3ff047746e6f0ffe / 3ff04a846489c3e2,3ff054b998e2c62b,3ff05eeecd3bc874 torque 40803625315a6a85 power 40731fdf7856de84 half 4034ee85a440687c knock false curve 869650bf7b06d1b
vanguard_v8 share 0.5: 3ff07df970514c26,3ff07df970514c26,3ff07df970514c26 / 3ff0835f8ebb2e81,3ff0955e9ec6cbac,3ff0a75daed268d6 torque 408099a1935cf638 power 4073a34038261a3e half 4034d4330c819e36 knock false curve 788f8eb998dc5b54
"""
}
