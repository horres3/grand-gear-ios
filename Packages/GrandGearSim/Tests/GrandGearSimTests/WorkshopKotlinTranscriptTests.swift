import GrandGearSim
import XCTest

final class WorkshopKotlinTranscriptTests: XCTestCase {
    private var out: [String] = []

    private func line(_ text: String) { out.append(text) }

    private func hex(_ value: Double) -> String { String(value.bitPattern, radix: 16) }

    private func tierName(_ tier: PartTier) -> String { ["COMMON", "RARE", "EPIC"][tier.rawValue] }

    private func ord(_ o: WorkOrder) -> String {
        "\(o.number) \(o.carId) \(o.workId) \(o.kind.rawValue) \(tierName(o.tier)) \(o.kits) \(o.fee) \(o.notBeforeMs) \(o.durationMs) \(o.cutMs) \(o.retryAtMs)"
    }

    private func fit(_ f: Fit?) -> String { f.map { "\($0.workId) \(hex($0.quality))" } ?? "none" }

    private func or(_ r: OrderResult) -> String {
        switch r {
        case .placed(let order): return "placed \(ord(order))"
        case .notEnoughCredits(let missing): return "credits \(missing)"
        case .unknownWork: return "UnknownWork"
        case .notOwned: return "NotOwned"
        case .nodeBusy: return "NodeBusy"
        case .queueFull: return "QueueFull"
        case .noKit: return "NoKit"
        case .needsUpdate: return "NeedsUpdate"
        case .alreadyDone: return "AlreadyDone"
        }
    }

    private func cr(_ r: CancelResult) -> String {
        switch r {
        case .cancelled(let order): return "cancelled \(ord(order))"
        case .started: return "Started"
        case .unknownOrder: return "UnknownOrder"
        case .alreadyDone: return "AlreadyDone"
        }
    }

    private func ir(_ r: InstallResult) -> String {
        switch r {
        case .fitted(let f, let removed): return "fitted \(fit(f)) removed \(fit(removed))"
        case .failed(let retryAtMs): return "failed \(retryAtMs)"
        case .tooEarly(let leftMs): return "early \(leftMs)"
        case .notReady: return "NotReady"
        case .wrongKind: return "WrongKind"
        case .unknownOrder: return "UnknownOrder"
        case .alreadyDone: return "AlreadyDone"
        }
    }

    private func q(_ m: [String: Double]) -> String { m.sorted { $0.key < $1.key }.map { "\($0.key)=\(hex($0.value))" }.joined(separator: ",") }

    private func row(_ r: CompareRow) -> String {
        "\(CompareKind.allCases.firstIndex(of: r.kind)!) \(hex(r.was)) \(hex(r.now)) \(hex(r.delta)) \(r.changed) \(r.better)"
    }

    private func runShow(_ tag: String, _ r: BalanceRun) -> String {
        "\(tag) o \(r.outcome?.rawValue ?? -1) hits \(r.hits.map { String($0.rawValue) }.joined(separator: ",")) total \(r.totalSteps) steps \(r.steps) w \(r.weight) "
            + "left \(r.attemptsLeft) last \(r.lastPress?.rawValue ?? -1) off \(hex(r.offset))"
    }

    private func parsed(_ text: String) throws -> WorkshopSnapshot { try WorkshopSave.fromMap(try Json.parse(text).object ?? [:]) }

    func testTheModelPrintsWhatKotlinPrints() throws {
        let tiers: [PartTier] = [.common, .rare, .epic]
        let cfg = try BalanceLoader.fromJson(try SharedData.text("assets/tune/balance.json"))
        line("turn " + (0..<cfg.weights).map { String(cfg.turnSteps($0)) }.joined(separator: ","))
        for seed: Int64 in [1, 7, 42, 2026, -5] {
            for tier in tiers {
                let r = try BalanceRun(cfg, seed: seed, tier: tier)
                line("B \(seed) \(tierName(tier)) \(hex(r.blueWidth)) \(hex(r.purpleWidth)) " + (0..<cfg.weights).map { hex(r.purpleStart($0)) + "/" + hex(r.start($0)) }.joined(separator: ","))
                for target in FlashZone.allCases {
                    let run = try BalanceRun(cfg, seed: seed, tier: tier, extraAttempts: target == .grey ? 1 : 0)
                    while !run.finished && run.totalSteps < 20000 { run.step(press: run.zone == target) }
                    line(runShow("T\(target.rawValue)", run))
                }
                line(runShow("R", try BalanceRun.replay(cfg, seed: seed, presses: [30, 95, 160, 300, 451, 700], maxSteps: 2000, tier: tier)))
                line(runShow("Q", try BalanceRun.replay(cfg, seed: seed, presses: [10, 20], maxSteps: 15, tier: tier, extraAttempts: 2)))
            }
        }

        let works = try EngineWorksLoader.fromJson(try SharedData.text("assets/tune/engineworks.json"))
        var config = try EconomyData.config()
        config.startCars = ["kaze_sx2", "apex_ultra"]
        let economy = Economy(config)
        try Workshop(works).check(config)
        for i in 0..<6 { _ = economy.addPart("k\(i)", "crank_kit", .common) }
        for i in 0..<2 { _ = economy.addPart("r\(i)", "crank_kit", .rare) }
        _ = economy.addPart("e0", "crank_kit", .epic)
        _ = economy.addCredits("c0", 20_000)
        let minute: Int64 = 60_000
        let t0: Int64 = 10 * 24 * 60 * minute
        let shop = Workshop(works)
        func state(_ tag: String, _ now: Int64) {
            line("S \(tag) " + shop.orderList.map { "\($0.number):\(shop.phase($0.number, nowMs: now)!.rawValue):\(shop.leftMs($0.number, nowMs: now)):\(shop.retryLeftMs($0.number, nowMs: now))" }.joined(separator: ";")
                + " ready \(shop.readyCount(now)) working \(shop.working(now)?.number ?? 0) bal \(economy.balance) kits " + tiers.map { String(economy.count("crank_kit", $0)) }.joined(separator: ","))
        }
        func price(_ car: String, _ work: String) -> String { shop.price(car, work).map { "\($0.kind.rawValue) \($0.kits) \($0.fee) \($0.durationMs)" } ?? "null" }
        func order(_ op: String, _ car: String, _ work: String, _ tier: PartTier, _ now: Int64) throws -> String {
            or(try shop.order(op, carId: car, workId: work, tier: tier, nowMs: now, economy: economy))
        }
        line("P " + price("kaze_sx2", "pistons_light") + " | " + price("kaze_sx2", "turbo_big"))
        line("O " + (try order("o1", "kaze_sx2", "flywheel_light", .common, t0)))
        line("O " + (try order("o1", "kaze_sx2", "flywheel_light", .common, t0)))
        line("O " + (try order("o2", "kaze_sx2", "flywheel_superlight", .common, t0)))
        line("O " + (try order("o3", "apex_ultra", "pistons_light", .rare, t0)))
        line("O " + (try order("o4", "kaze_sx2", "crank_balance", .epic, t0)))
        line("O " + (try order("o5", "apex_ultra", "crank_balance", .common, t0)))
        line("O " + (try order("o6", "vanguard_v8", "flywheel_light", .common, t0)))
        line("O " + (try order("o7", "kaze_sx2", "turbo_big", .common, t0)))
        line("O " + (try order("o8", "apex_ultra", "crank_balance", .epic, t0)))
        for m: Int64 in [0, 5, 20, 45, 180] { state("t\(m)", t0 + m * minute) }
        line("C \(shop.raceFinished("race1", nowMs: t0 + 10 * minute)) \(shop.raceFinished("race1", nowMs: t0 + 10 * minute))")
        line("C " + (2...12).map { String(shop.raceFinished("race\($0)", nowMs: t0 + (10 + Int64($0)) * minute)) }.joined(separator: ","))
        state("cut", t0 + 20 * minute)
        line("X " + cr(try shop.cancel("x1", number: 3, nowMs: t0 + 20 * minute, economy: economy)) + " | " + cr(try shop.cancel("x1", number: 3, nowMs: t0 + 20 * minute, economy: economy)))
        line("X " + cr(try shop.cancel("x2", number: 1, nowMs: t0 + 20 * minute, economy: economy)) + " | " + cr(try shop.cancel("x3", number: 99, nowMs: t0 + 20 * minute, economy: economy)))
        line("X " + cr(try shop.cancel("x4", number: 2, nowMs: t0 + 20 * minute, economy: economy)))
        state("cancel", t0 + 20 * minute)
        line("I " + ir(try shop.install("i1", number: 1, outcome: .red, nowMs: t0 + 20 * minute)))
        line("I " + ir(try shop.install("i2", number: 1, outcome: .blue, nowMs: t0 + 25 * minute)))
        line("I " + ir(try shop.swap("i3", number: 1, nowMs: t0 + 25 * minute)))
        line("I " + ir(try shop.install("i4", number: 2, outcome: .blue, nowMs: t0 + 25 * minute)))
        state("retry", t0 + 25 * minute)
        line("I " + ir(try shop.install("i5", number: 1, outcome: .blue, nowMs: t0 + 36 * minute)))
        line("I " + ir(try shop.install("i5", number: 1, outcome: .blue, nowMs: t0 + 36 * minute)))
        line("F " + fit(shop.fitOf("kaze_sx2", nodeId: "flywheel")) + " " + fit(shop.fitOf("kaze_sx2", nodeId: "crank")))
        line("J " + (try WorkshopSave.toJson(shop.snapshot())))
        line("P " + price("kaze_sx2", "flywheel_light") + " | " + price("kaze_sx2", "flywheel_superlight"))
        line("O " + (try order("o9", "kaze_sx2", "flywheel_superlight", .rare, t0 + 40 * minute)))
        state("t400", t0 + 400 * minute)
        line("I " + ir(try shop.install("i6", number: 2, outcome: .purple, nowMs: t0 + 400 * minute)))
        line("I " + ir(try shop.install("i7", number: 4, outcome: .grey, nowMs: t0 + 400 * minute)))
        line("P " + price("kaze_sx2", "flywheel_light"))
        line("O " + (try order("o10", "kaze_sx2", "flywheel_light", .common, t0 + 401 * minute)))
        line("I " + ir(try shop.install("i8", number: 5, outcome: .blue, nowMs: t0 + 412 * minute)))
        line("I " + ir(try shop.swap("i9", number: 5, nowMs: t0 + 412 * minute)))
        line("O " + (try order("o11", "kaze_sx2", "flywheel_light", .epic, t0 + 413 * minute)))
        line("O " + (try order("o12", "apex_ultra", "pistons_light", .common, t0 + 413 * minute)))
        line("I " + ir(try shop.install("i10", number: 7, outcome: .purple, nowMs: t0 + 900 * minute)))
        line("O " + (try order("o13", "apex_ultra", "pistons_short", .common, t0 + 901 * minute)))
        line("M \(shop.markStripped("pistons")) \(shop.markStripped("pistons")) \(shop.markStripped("nope")) \(shop.stripped("pistons")) \(shop.stripped("crank"))")
        state("end", t0 + 901 * minute)
        line("Q kaze " + q(try shop.setup("kaze_sx2").quality) + " apex " + q(try shop.setup("apex_ultra").quality) + " shelf " + q(shop.shelf("kaze_sx2")))
        let json = try WorkshopSave.toJson(shop.snapshot())
        line("J \(json)")
        let again = Workshop(works)
        try again.restore(try parsed(json))
        line("R \(try WorkshopSave.toJson(again.snapshot()) == json) \(again.snapshot() == shop.snapshot())")
        let later = #"{"cars":{"kaze_sx2":{"fitted":{"flywheel_light":0.55,"turbo_big":0.4},"shelf":{"cams_hot":1.0}}},"orders":[{"n":2,"car":"apex_ultra","work":"intake_big","kind":"NEW","tier":"RARE","kits":1,"fee":300,"notBefore":5,"duration":600000,"cut":0,"retryAt":0}],"placed":3,"stripped":["pistons"]}"#
        let keep = Workshop(works)
        try keep.restore(try parsed(later))
        line("L \(try WorkshopSave.toJson(keep.snapshot()) == later) \(try WorkshopSave.toJson(keep.snapshot()))")
        line("L " + q(keep.fitted("kaze_sx2")) + " " + or(try keep.refusal("kaze_sx2", "crank_balance", tier: .common, nowMs: 0, economy: economy) ?? .alreadyDone)
            + " " + or(try keep.refusal("apex_ultra", "crank_balance", tier: .common, nowMs: 0, economy: economy) ?? .alreadyDone) + " " + cr(try keep.cancel("z", number: 2, nowMs: 0, economy: economy)))
        let order1 = #"{"n":1,"car":"kaze_sx2","work":"flywheel_light","kind":"NEW","tier":"COMMON","kits":1,"fee":200,"notBefore":0,"duration":60000,"cut":0,"retryAt":0}"#
        let bad = [
            #"{"cars":{},"orders":[{"n":2,"car":"kaze_sx2","work":"flywheel_light","kind":"NEW","tier":"COMMON","kits":1,"fee":200,"notBefore":0,"duration":60000,"cut":0,"retryAt":0}],"placed":1}"#,
            #"{"cars":{"kaze_sx2":{"fitted":{"flywheel_light":0.4,"flywheel_superlight":0.4},"shelf":{}}},"orders":[],"placed":0}"#,
            #"{"cars":{"kaze_sx2":{"fitted":{"flywheel_light":1.5},"shelf":{}}},"orders":[],"placed":0}"#,
            #"{"cars":{"kaze_sx2":{"fitted":{"flywheel_light":0.4},"shelf":{"flywheel_light":0.4}}},"orders":[],"placed":0}"#,
            #"{"cars":{},"orders":[{"n":1,"car":"kaze_sx2","work":"flywheel_light","kind":"SWAP","tier":"COMMON","kits":0,"fee":0,"notBefore":0,"duration":60000,"cut":0,"retryAt":0}],"placed":1}"#,
            #"{"cars":{},"orders":[{"n":1,"car":"kaze_sx2","work":"flywheel_light","kind":"NEW","tier":"COMMON","kits":1,"fee":200,"notBefore":0,"duration":60000,"cut":70000,"retryAt":0}],"placed":1}"#,
            #"{"cars":{},"orders":[{"n":1,"car":"kaze_sx2","work":"flywheel_light","kind":"NEW","tier":"COMMON","kits":1,"fee":200,"notBefore":1e30,"duration":60000,"cut":0,"retryAt":0}],"placed":1}"#,
            #"{"cars":{},"orders":[{"n":1,"car":"kaze_sx2","work":"flywheel_light","kind":"NEW","tier":"COMMON","kits":1.5,"fee":200,"notBefore":0,"duration":60000,"cut":0,"retryAt":0}],"placed":1}"#,
            #"{"cars":{},"orders":[{"n":1,"car":"kaze_sx2","work":"flywheel_light","kind":"OLD","tier":"COMMON","kits":1,"fee":200,"notBefore":0,"duration":60000,"cut":0,"retryAt":0}],"placed":1}"#,
            #"{"cars":{},"orders":[],"placed":0,"stripped":["a b"]}"#,
            #"{"cars":{},"orders":[],"placed":0,"stripped":"pistons"}"#,
            #"{"cars":{"kaze_sx2":{"fitted":{"flywheel_light":"x"},"shelf":{}}},"orders":[],"placed":0}"#,
            #"{"cars":{},"orders":["# + order1 + #",{"n":2,"car":"kaze_sx2","work":"flywheel_superlight","kind":"NEW","tier":"COMMON","kits":1,"fee":200,"notBefore":0,"duration":60000,"cut":0,"retryAt":0}],"placed":2}"#,
        ]
        for text in bad {
            do {
                try Workshop(works).restore(try parsed(text))
                line("E accepted")
            } catch {
                line("E \((error as? SimError)?.message ?? "\(error)")")
            }
        }

        let suspension = try SharedData.suspension()
        let sets: [[String: Double]] = [
            ["flywheel_superlight": 0.7],
            ["pistons_short": 0.55, "crank_balance": 0.4],
            ["flywheel_light": 1.0, "pistons_light": 0.7, "crank_balance": 0.7],
        ]
        for id in ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"] {
            let car = try SharedData.car(id)
            line("D \(id) spin \(EngineCompare.spinUpS(car, toRpm: car.engine.redlineRpm).map(hex) ?? "null") same \(try EngineCompare.sameCurve(car, car, stepRpm: 50.0))")
            let built = try sets.map { try EngineBuild.car(car, works, try EngineSetup(quality: $0)) }
            for (i, b) in built.enumerated() {
                line("D \(id) \(i) same \(try EngineCompare.sameCurve(car, b, stepRpm: 50.0)) rows " + (try EngineCompare.rows(car, b, suspension: suspension)).map(row).joined(separator: ";"))
            }
            line("D \(id) 0to2 rows " + (try EngineCompare.rows(built[0], built[2], suspension: nil)).map(row).joined(separator: ";"))
            let lights = try EngineCompare.byLights(built[2], distanceM: 804.672, suspension: suspension)
            line("D \(id) lights \(lights.time60ft.map(hex) ?? "null") \(lights.timeFinish.map(hex) ?? "null")")
        }

        let expected = kotlinTranscript.split(separator: "\n").map(String.init)
        XCTAssertEqual(out.count, expected.count)
        for (ours, theirs) in zip(out, expected) { XCTAssertEqual(ours, theirs) }
    }

    private let kotlinTranscript = #"""
turn 240,204,173
B 1 COMMON 3fbeb851eb851eb8 3fa47ae147ae147b 3f707314ca925fe0/3fca37154003254f,bfa42917507e9d96/3fb060dcb9a9da59,bf7016ce789e7758/3fcd8b60f1b25f63
T0 o 0 hits  total 48 steps 47 w 0 left 2 last 0 off 3fd9a413288a1b30
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fcbd0aed99cbee9
T2 o 2 hits 2,2,2 total 482 steps 0 w 3 left 2 last 2 off 3fcd8b60f1b25f63
T3 o 3 hits 3,3,3 total 511 steps 0 w 3 left 2 last 3 off 3fcd8b60f1b25f63
R o 1 hits  total 96 steps 96 w 0 left 0 last 1 off bfd94adbc664d3be
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd11b8aa00192a8
B 1 RARE 3fc47ae147ae147b 3fa47ae147ae147b 3f9068986fcdee34/3fcbaf533f423530,bfa91eeaa6d26742/3fb5703f2d3c792d,3f70d38cda6e75f0/3fced17c5ef62f9c
T0 o 0 hits  total 46 steps 45 w 0 left 2 last 0 off 3fd9d7a99fa11a98
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fcd48ecd8dbceca
T2 o 2 hits 2,2,2 total 461 steps 0 w 3 left 2 last 2 off 3fced17c5ef62f9c
T3 o 3 hits 3,3,3 total 505 steps 0 w 3 left 2 last 3 off 3fced17c5ef62f9c
R o 1 hits  total 96 steps 96 w 0 left 0 last 1 off bfd88ebcc6c54bce
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd1d7a99fa11a98
B 1 EPIC 3fbeb851eb851eb8 3fb1eb851eb851ec bf94784230fcf810/3fca37154003254f,bfa81ecd4aa10e02/3fb060dcb9a9da59,bf998dcdb37c99b0/3fcd8b60f1b25f63
T0 o 0 hits  total 48 steps 47 w 0 left 2 last 0 off 3fd9a413288a1b30
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fcbd0aed99cbee9
T2 o 2 hits 2,2,2 total 482 steps 0 w 3 left 2 last 2 off 3fcd8b60f1b25f63
T3 o 3 hits 3,3,3 total 501 steps 0 w 3 left 2 last 3 off 3fcd8b60f1b25f63
R o 1 hits  total 96 steps 96 w 0 left 0 last 1 off bfd94adbc664d3be
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd11b8aa00192a8
B 7 COMMON 3fbeb851eb851eb8 3fa47ae147ae147b bf90d7be9856a37c/3fd508e581cf7879,bf912556d19dece8/3fd11da37ef5a965,bfa0c4dec1c1d6d0/3fc9bfdf7e8038a0
T0 o 0 hits  total 19 steps 18 w 0 left 2 last 0 off 3fd9d5b24e9c4546
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd5d5b24e9c4546
T2 o 2 hits 2,2,2 total 416 steps 0 w 3 left 2 last 2 off 3fc9bfdf7e8038a0
T3 o 3 hits 3,3,3 total 441 steps 0 w 3 left 2 last 3 off 3fc9bfdf7e8038a0
R o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fdd08e581cf7879
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd908e581cf7879
B 7 RARE 3fc47ae147ae147b 3fa47ae147ae147b bf8e0c5a8155d5f8/3fd54da4ce8101f3,bf8ef5232d2bb238/3fd19d66adb402d1,bfa40895d0b73d19/3fcb3f20a73f748a
T0 o 0 hits  total 18 steps 17 w 0 left 2 last 0 off 3fd9d62d57098a7c
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd61a719b4dcec0
T2 o 2 hits 2,2,2 total 399 steps 0 w 3 left 2 last 2 off 3fcb3f20a73f748a
T3 o 3 hits 3,3,3 total 435 steps 0 w 3 left 2 last 3 off 3fcb3f20a73f748a
R o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fdd4da4ce8101f3
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd94da4ce8101f3
B 7 EPIC 3fbeb851eb851eb8 3fb1eb851eb851ec bfa0c88a47ecfe9c/3fd508e581cf7879,bfa0e0c9d9d3458e/3fd11da37ef5a965,bfa60029f16b11c7/3fc9bfdf7e8038a0
T0 o 0 hits  total 19 steps 18 w 0 left 2 last 0 off 3fd9d5b24e9c4546
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd5d5b24e9c4546
T2 o 2 hits 2,2,2 total 416 steps 0 w 3 left 2 last 2 off 3fc9bfdf7e8038a0
T3 o 3 hits 3,3,3 total 431 steps 0 w 3 left 2 last 3 off 3fc9bfdf7e8038a0
R o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fdd08e581cf7879
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd908e581cf7879
B 42 COMMON 3fbeb851eb851eb8 3fa47ae147ae147b 3f816659d12cadd8/3fd136262cba732e,3f754434e3369b90/3fd4fdc1615ebfa9,3f5dc0db2702a340/3fcb661f18c9fb62
T0 o 0 hits  total 33 steps 32 w 0 left 2 last 0 off 3fd9beaeb542fbb6
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd202f2f9873ffb
T2 o 2 hits 2,2,2 total 416 steps 0 w 3 left 2 last 2 off 3fcb661f18c9fb62
T3 o 3 hits 3,3,3 total 457 steps 0 w 3 left 2 last 3 off 3fcb661f18c9fb62
R o 1 hits  total 96 steps 96 w 0 left 0 last 1 off bfd5304039abf338
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd536262cba732e
B 42 RARE 3fc47ae147ae147b 3fa47ae147ae147b 3f974a3400b88ca0/3fd1b4784230fcf8,3f923704790b8494/3fd5432873bc903f,3f8a0f0a5efe9318/3fcccc89b0ee49f6
T0 o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fd9b4784230fcf8
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd281450efdc9c5
T2 o 2 hits 2,2,2 total 399 steps 0 w 3 left 2 last 2 off 3fcccc89b0ee49f6
T3 o 3 hits 3,3,3 total 460 steps 0 w 3 left 2 last 3 off 3fcccc89b0ee49f6
R o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fd9b4784230fcf8
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd5b4784230fcf8
B 42 EPIC 3fbeb851eb851eb8 3fb1eb851eb851ec bf919a415f45e0b8/3fd136262cba732e,bf93b7952d234ebc/3fd4fdc1615ebfa9,bf95e0b4e11dbcaa/3fcb661f18c9fb62
T0 o 0 hits  total 33 steps 32 w 0 left 2 last 0 off 3fd9beaeb542fbb6
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd202f2f9873ffb
T2 o 2 hits 2,2,2 total 416 steps 0 w 3 left 2 last 2 off 3fcb661f18c9fb62
T3 o 3 hits 3,3,3 total 442 steps 0 w 3 left 2 last 3 off 3fcb661f18c9fb62
R o 1 hits  total 96 steps 96 w 0 left 0 last 1 off bfd5304039abf338
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd536262cba732e
B 2026 COMMON 3fbeb851eb851eb8 3fa47ae147ae147b bf9bf9c62a1b5c7e/3fd365fd8adab9f6,bfa22b7baecd0786/3fd002a77a2cecc8,3f79220ff5408950/3fd4d5171e29b6b3
T0 o 0 hits  total 25 steps 24 w 0 left 2 last 0 off 3fd9cc63f141205c
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd432ca57a786c3
T2 o 2 hits 2,2,2 total 404 steps 0 w 3 left 2 last 2 off 3fd4d5171e29b6b3
T3 o 3 hits 3,3,3 total 428 steps 0 w 3 left 2 last 3 off 3fd4d5171e29b6b3
R o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fdb65fd8adab9f6
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd765fd8adab9f6
B 2026 RARE 3fc47ae147ae147b 3fa47ae147ae147b bf9fb9389b520080/3fd3c36113404ea5,bfa6228134480629/3fd09310129cbab6,3f93aa369fcf3dc0/3fd51ce28ed5f139
T0 o 0 hits  total 23 steps 22 w 0 left 2 last 0 off 3fd9a13ef11e2c83
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd4902de00d1b72
T2 o 2 hits 2,2,2 total 388 steps 0 w 3 left 2 last 2 off 3fd51ce28ed5f139
T3 o 3 hits 3,3,3 total 425 steps 0 w 3 left 2 last 3 off 3fd51ce28ed5f139
R o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fdbc36113404ea5
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd7c36113404ea5
B 2026 EPIC 3fbeb851eb851eb8 3fb1eb851eb851ec bfa4432ca57a786c/3fd365fd8adab9f6,bfa6e04c05921038/3fd002a77a2cecc8,bf931ceaf251c196/3fd4d5171e29b6b3
T0 o 0 hits  total 25 steps 24 w 0 left 2 last 0 off 3fd9cc63f141205c
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd432ca57a786c3
T2 o 2 hits 2,2,2 total 404 steps 0 w 3 left 2 last 2 off 3fd4d5171e29b6b3
T3 o 3 hits 3,3,3 total 419 steps 0 w 3 left 2 last 3 off 3fd4d5171e29b6b3
R o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fdb65fd8adab9f6
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fd765fd8adab9f6
B -5 COMMON 3fbeb851eb851eb8 3fa47ae147ae147b bfa011904b3c3e75/3fd63b46fdeb52ca,bf96ce789e774eec/3fd38b502ababeae,bf87df19d66adb44/3fd6c9e236c15d2d
T0 o 0 hits  total 14 steps 13 w 0 left 2 last 0 off 3fd9b2be7562ca42
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd70813cab81f97
T2 o 2 hits 2,2,2 total 378 steps 0 w 3 left 2 last 2 off 3fd6c9e236c15d2d
T3 o 3 hits 3,3,3 total 401 steps 0 w 3 left 2 last 3 off 3fd6c9e236c15d2d
R o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fde3b46fdeb52ca
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fda3b46fdeb52ca
B -5 RARE 3fc47ae147ae147b 3fa47ae147ae147b bfa2fba01eeed890/3fd66e008e9b38d6,bf97f84449dbec24/3fd3e681a9b8cb8e,bf7ea78af3e468d0/3fd6f4384ba0e843
T0 o 0 hits  total 13 steps 12 w 0 left 2 last 0 off 3fd9a133c1ce6c09
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd73acd5b6805a3
T2 o 2 hits 2,2,2 total 363 steps 0 w 3 left 2 last 2 off 3fd6f4384ba0e843
T3 o 3 hits 3,3,3 total 396 steps 0 w 3 left 2 last 3 off 3fd6f4384ba0e843
R o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fde6e008e9b38d6
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fda6e008e9b38d6
B -5 EPIC 3fbeb851eb851eb8 3fb1eb851eb851ec bfa59018e757928e/3fd63b46fdeb52ca,bfa2a5a469d7342f/3fd38b502ababeae,bf9e7ff583a53b90/3fd6c9e236c15d2d
T0 o 0 hits  total 14 steps 13 w 0 left 2 last 0 off 3fd9b2be7562ca42
T1 o 1 hits  total 3 steps 3 w 0 left 0 last 1 off 3fd70813cab81f97
T2 o 2 hits 2,2,2 total 378 steps 0 w 3 left 2 last 2 off 3fd6c9e236c15d2d
T3 o 3 hits 3,3,3 total 392 steps 0 w 3 left 2 last 3 off 3fd6c9e236c15d2d
R o 0 hits  total 31 steps 30 w 0 left 2 last 0 off 3fde3b46fdeb52ca
Q o -1 hits  total 15 steps 15 w 0 left 3 last 1 off 3fda3b46fdeb52ca
P NEW 1 800 7200000 | null
O placed 1 kaze_sx2 flywheel_light NEW COMMON 1 200 864000000 1800000 0 0
O AlreadyDone
O NodeBusy
O placed 2 apex_ultra pistons_light NEW RARE 1 800 864000000 7200000 0 0
O placed 3 kaze_sx2 crank_balance NEW EPIC 1 400 864000000 3600000 0 0
O QueueFull
O NotOwned
O UnknownWork
O QueueFull
S t0 1:1:1800000:0;2:0:9000000:0;3:0:12600000:0 ready 0 working 1 bal 19600 kits 5,1,0
S t5 1:1:1500000:0;2:0:8700000:0;3:0:12300000:0 ready 0 working 1 bal 19600 kits 5,1,0
S t20 1:1:600000:0;2:0:7800000:0;3:0:11400000:0 ready 0 working 1 bal 19600 kits 5,1,0
S t45 1:2:0:0;2:1:6300000:0;3:0:9900000:0 ready 1 working 2 bal 19600 kits 5,1,0
S t180 1:2:0:0;2:2:0:0;3:1:1800000:0 ready 2 working 3 bal 19600 kits 5,1,0
C 120000 0
C 120000,120000,120000,120000,120000,120000,120000,120000,120000,120000,120000
S cut 1:2:0:0;2:1:6360000:0;3:0:9960000:0 ready 1 working 2 bal 19600 kits 5,1,0
X cancelled 3 kaze_sx2 crank_balance NEW EPIC 1 400 864000000 3600000 0 0 | AlreadyDone
X Started | UnknownOrder
X Started
S cancel 1:2:0:0;2:1:6360000:0 ready 1 working 2 bal 20000 kits 5,1,1
I failed 866100000
I early 600000
I WrongKind
I NotReady
S retry 1:2:0:600000;2:1:6060000:0 ready 1 working 2 bal 20000 kits 5,1,1
I fitted flywheel_light 3fe199999999999a removed none
I AlreadyDone
F flywheel_light 3fe199999999999a none
J {"cars":{"kaze_sx2":{"fitted":{"flywheel_light":0.55},"shelf":{}}},"orders":[{"n":2,"car":"apex_ultra","work":"pistons_light","kind":"NEW","tier":"RARE","kits":1,"fee":800,"notBefore":864960000,"duration":7200000,"cut":600000,"retryAt":0}],"placed":3}
P REFINE 1 100 900000 | NEW 1 400 2700000
O placed 4 kaze_sx2 flywheel_superlight NEW RARE 1 400 866400000 2700000 0 0
S t400 2:2:0:0;4:2:0:0 ready 2 working 0 bal 19600 kits 5,0,1
I fitted pistons_light 3fe6666666666666 removed none
I fitted flywheel_superlight 3fd999999999999a removed flywheel_light 3fe199999999999a
P SWAP 0 0 600000
O placed 5 kaze_sx2 flywheel_light SWAP COMMON 0 0 888060000 600000 0 0
I WrongKind
I fitted flywheel_light 3fe199999999999a removed flywheel_superlight 3fd999999999999a
O placed 6 kaze_sx2 flywheel_light REFINE EPIC 1 100 888780000 900000 0 0
O placed 7 apex_ultra pistons_light REFINE COMMON 1 400 888780000 3600000 0 0
I fitted pistons_light 3fed1eb851eb851e removed none
O placed 8 apex_ultra pistons_short NEW COMMON 1 800 918060000 7200000 0 0
M true false false true false
S end 6:2:0:0;8:1:7200000:0 ready 1 working 8 bal 18300 kits 3,0,0
Q kaze flywheel_light=3fe199999999999a apex pistons_light=3fed1eb851eb851e shelf flywheel_superlight=3fd999999999999a
J {"cars":{"apex_ultra":{"fitted":{"pistons_light":0.9099999999999999},"shelf":{}},"kaze_sx2":{"fitted":{"flywheel_light":0.55},"shelf":{"flywheel_superlight":0.4}}},"orders":[{"n":6,"car":"kaze_sx2","work":"flywheel_light","kind":"REFINE","tier":"EPIC","kits":1,"fee":100,"notBefore":888780000,"duration":900000,"cut":0,"retryAt":0},{"n":8,"car":"apex_ultra","work":"pistons_short","kind":"NEW","tier":"COMMON","kits":1,"fee":800,"notBefore":918060000,"duration":7200000,"cut":0,"retryAt":0}],"placed":8,"stripped":["pistons"]}
R true true
L true {"cars":{"kaze_sx2":{"fitted":{"flywheel_light":0.55,"turbo_big":0.4},"shelf":{"cams_hot":1.0}}},"orders":[{"n":2,"car":"apex_ultra","work":"intake_big","kind":"NEW","tier":"RARE","kits":1,"fee":300,"notBefore":5,"duration":600000,"cut":0,"retryAt":0}],"placed":3,"stripped":["pistons"]}
L flywheel_light=3fe199999999999a NeedsUpdate NeedsUpdate UnknownOrder
E workshop save: order numbers do not match the counter
E workshop save: kaze_sx2 has two works in one node
E workshop save: quality of kaze_sx2 must be in (0, 1]
E workshop save: kaze_sx2 holds a work both fitted and on the shelf
E workshop save: order 1 does not match the parts of kaze_sx2
E workshop save: bad order times
E workshop save: bad order times
E workshop save: kits must be a whole number
E workshop save: unknown order kind
E accepted
E workshop save: stripped must be a list
E workshop save: quality of flywheel_light must be a number
E workshop save: two orders for one node
D kaze_sx2 spin 400a8734900de5ec same true
D kaze_sx2 0 same true rows 2 400a8734900de5ec 4009f852ac242f4a bfb1dc3c7d36d440 true true;4 4005d9222949669b 4006420fa388a6aa 3faa3b5e8fd003c0 true false;5 4041669ac7e66dee 40415d645040e603 bfb26cef4b0fd600 true true
D kaze_sx2 1 same false rows 0 40bc200000000000 40bc700000000000 4054000000000000 true true;1 40666608eff2f597 4066602faa85daee bfba1cac08312780 true false;2 400a8734900de5ec 400a99c7d05bb020 3f8293404dca3400 true false;3 bf8eb851eb851eb8 bf70624dd2f1a9fa 3ff199999999999a true true;5 4041669ac7e66dee 4041685b86605ef8 3f8c0be79f10a000 true false
D kaze_sx2 2 same false rows 0 40bc200000000000 40bdc40000000000 407a400000000000 true true;1 40666608eff2f597 4066cacd4e287278 3ffc1e1b089a024c true true;2 400a8734900de5ec 4009bd2113bdc283 bfb9426f8a046d20 true true;3 bf8eb851eb851eb8 bf947ae147ae147b bfe0000000000001 true false;4 4005d9222949669b 40060087450223ff 3f93b28ddc5eb200 true false;5 4041669ac7e66dee 404148868fc77f89 bfce14381eee6500 true true
D kaze_sx2 0to2 rows 0 40bc200000000000 40bdc40000000000 407a400000000000 true true;1 40666608eff2f597 4066cacd4e287278 3ffc1e1b089a024c true true;2 4009f852ac242f4a 4009bd2113bdc283 bf9d98cc33366380 true true;3 bf8eb851eb851eb8 bf947ae147ae147b bfe0000000000001 true false;4 4006420fa388a6aa 40060087450223ff bfa06217a1a0aac0 true true;5 40415d645040e603 404148868fc77f89 bfc4ddc079667a00 true true
D kaze_sx2 lights 40060087450223ff 4035e3c94930ad64
D apex_ultra spin 400a737eefa9aad5 same true
D apex_ultra 0 same true rows 2 400a737eefa9aad5 4009fdd30fdfe14f bfad6af7f2726180 true true;4 40051c126d0e3ef7 4005888a861b3baf 3fab1e06433f2e00 true false;5 40409645611dd6c1 40408f77e9deb91f bfab35dcfc768800 true true
D apex_ultra 1 same false rows 0 40ba900000000000 40bae00000000000 4054000000000000 true true;1 406e1edbeab7b8e6 406e16fe7514ef16 bfba1cac08312140 true false;2 400a737eefa9aad5 400a85d61ba154ad 3f82572bf7a9d800 true false;3 bf889374bc6a7efa bf50624dd2f1a9f8 3ff199999999999a true true;5 40409645611dd6c1 4040977807c80bf8 3f832a6aa3537000 true false
D apex_ultra 2 same false rows 0 40ba900000000000 40bc340000000000 407a400000000000 true true;1 406e1edbeab7b8e6 406ea65da726be38 3ffc1e1b089a02b0 true true;2 400a737eefa9aad5 4009c0a1e3fcef9e bfb65ba1759766e0 true true;3 bf889374bc6a7efa bf916872b020c49c bfe0000000000001 true false;4 40051c126d0e3ef7 4005470595334bf6 3f95799412867f80 true false;5 40409645611dd6c1 40407fba42b2716c bfc68b1e6b655500 true true
D apex_ultra 0to2 rows 0 40ba900000000000 40bc340000000000 407a400000000000 true true;1 406e1edbeab7b8e6 406ea65da726be38 3ffc1e1b089a02b0 true true;2 4009fdd30fdfe14f 4009c0a1e3fcef9e bf9e9895f178d880 true true;3 bf889374bc6a7efa bf916872b020c49c bfe0000000000001 true false;4 4005888a861b3baf 4005470595334bf6 bfa0613c39fbee40 true true;5 40408f77e9deb91f 40407fba42b2716c bfbf7b4e588f6600 true true
D apex_ultra lights 4005470595334bf6 4034ff6242905231
D zephyr_37 spin 4011e1b825a9a087 same true
D zephyr_37 0 same true rows 2 4011e1b825a9a087 401196955cffadf3 bfb2c8b22a7ca500 true true;4 40047c5d1ca500e5 4004f46c1eefd377 3fae03c092b4a480 true false;5 40407b70ea6bf40f 40407c61664f2324 3f7e0f7c65e2a000 true false
D zephyr_37 1 same false rows 0 40bd4c0000000000 40bd9c0000000000 4054000000000000 true true;1 406ef88ac70a69b4 406ef0747a01c66c bfba1cac08312780 true false;2 4011e1b825a9a087 4011ef35a0ee3967 3f8afaf68931c000 true false;3 3f847ae147ae147b 3f95810624dd2f1b 3ff199999999999a true true;5 40407b70ea6bf40f 404077f2faa69b25 bf9bef7e2ac75000 true true
D zephyr_37 2 same false rows 0 40bd4c0000000000 40bef00000000000 407a400000000000 true true;1 406ef88ac70a69b4 406f83dfd45dda54 3ffc1e1b089a024c true true;2 4011e1b825a9a087 401171a6bcf714ce bfbc045a2ca2ee40 true true;3 3f847ae147ae147b 3f747ae147ae147b bfe0000000000000 true false;4 40047c5d1ca500e5 4004af312bbb34a9 3f996a078b19e200 true false;5 40407b70ea6bf40f 40404b822c5a78de bfd7f75f08bd9880 true true
D zephyr_37 0to2 rows 0 40bd4c0000000000 40bef00000000000 407a400000000000 true true;1 406ef88ac70a69b4 406f83dfd45dda54 3ffc1e1b089a024c true true;2 401196955cffadf3 401171a6bcf714ce bfa27750044c9280 true true;3 3f847ae147ae147b 3f747ae147ae147b bfe0000000000000 true false;4 4004f46c1eefd377 4004af312bbb34a9 bfa14ebccd27b380 true true;5 40407c61664f2324 40404b822c5a78de bfd86f9cfa552300 true true
D zephyr_37 lights 4004af312bbb34a9 4034b611b614e97a
D horizon_gtx spin 400cd8d9e22303c4 same true
D horizon_gtx 0 same true rows 2 400cd8d9e22303c4 400c1c1ebfc0c0d2 bfb797644c485e40 true true;4 400024e65234106b 40002df6d9a01a6e 3f72210ed8140600 true false;5 4040e646a46b93a5 4040d808971148bc bfbc7c1ab495d200 true true
D horizon_gtx 1 same false rows 0 40bf400000000000 40bf900000000000 4054000000000000 true true;1 4069d14f5271e187 4069ca917fc281d9 bfba1cac08312460 true false;2 400cd8d9e22303c4 400cede91483e93f 3f850f3260e57b00 true false;3 bf747ae147ae147b 3f789374bc6a7efb 3ff199999999999a true true;4 400024e65234106b 40002bf0049e2ec3 3f6c26c9a8796000 true false;5 4040e646a46b93a5 4040e9028a772dfc 3f95df305cd2b800 true false
D horizon_gtx 2 same false rows 0 40bf400000000000 40c0720000000000 407a400000000000 true true;1 4069d14f5271e187 406a45756415f84d 3ffc1e1b089a024c true true;2 400cd8d9e22303c4 400be1405c1998b1 bfbef330c12d6260 true true;3 bf747ae147ae147b bf847ae147ae147b bfe0000000000000 true false;4 400024e65234106b 40001b9be5955909 bf7294d93d6ec400 true true;5 4040e646a46b93a5 4040c6166aada350 bfd0181cdef82a80 true true
D horizon_gtx 0to2 rows 0 40bf400000000000 40c0720000000000 407a400000000000 true true;1 4069d14f5271e187 406a45756415f84d 3ffc1e1b089a024c true true;2 400c1c1ebfc0c0d2 400be1405c1998b1 bf9d6f31d3941080 true true;3 bf747ae147ae147b bf847ae147ae147b bfe0000000000000 true false;4 40002df6d9a01a6e 40001b9be5955909 bf825af40ac16500 true true;5 4040d808971148bc 4040c6166aada350 bfc1f22c63a56c00 true true
D horizon_gtx lights 40001b9be5955909 4034ae6517b9ac3b
D vanguard_v8 spin 400ae2145ce4da0d same true
D vanguard_v8 0 same true rows 2 400ae2145ce4da0d 400a5a093e0ff1bf bfb10163da9d09c0 true true;4 400478815b982f3a 4004db1030f98fd8 3fa8a3b558582780 true false;5 40405e37ad1940b6 404054de71e9685c bfb2b2765fb0b400 true true
D vanguard_v8 1 same false rows 0 40bb580000000000 40bba80000000000 4054000000000000 true true;1 40725cdeabb14fc8 407258132df700e1 bfba1cac08312460 true false;2 400ae2145ce4da0d 400af4fce29960a3 3f82e885b4869600 true false;3 3f947ae147ae147b 3f9fbe76c8b43958 3ff1999999999999 true true;5 40405e37ad1940b6 40405c7fca8d5dbb bf8b7e28be2fb000 true true
D vanguard_v8 2 same false rows 0 40bb580000000000 40bcfc0000000000 407a400000000000 true true;1 40725cdeabb14fc8 4072af7b04dbb409 3ffc1e1b089a01e8 true true;2 400ae2145ce4da0d 400a1dec77a77904 bfb884fca7ac2120 true true;3 3f947ae147ae147b 3f8eb851eb851eb8 bfe0000000000001 true false;4 400478815b982f3a 40049ce5c5b4188d 3f9232350df4a980 true false;5 40405e37ad1940b6 40402f191412d874 bfd78f4c83342100 true true
D vanguard_v8 0to2 rows 0 40bb580000000000 40bcfc0000000000 407a400000000000 true true;1 40725cdeabb14fc8 4072af7b04dbb409 3ffc1e1b089a01e8 true true;2 400a5a093e0ff1bf 400a1dec77a77904 bf9e0e63343c5d80 true true;3 3f947ae147ae147b 3f8eb851eb851eb8 bfe0000000000001 true false;4 4004db1030f98fd8 40049ce5c5b4188d bf9f1535a2bba580 true true;5 404054de71e9685c 40402f191412d874 bfd2e2aeeb47f400 true true
D vanguard_v8 lights 40049ce5c5b4188d 4034a1e5e71e836b
"""#
}
