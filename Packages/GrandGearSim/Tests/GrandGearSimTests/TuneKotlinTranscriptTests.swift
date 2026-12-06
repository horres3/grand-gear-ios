import GrandGearSim
import XCTest

final class TuneKotlinTranscriptTests: XCTestCase {
    private let ids = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]
    private let outcomes: [ProbeOutcome] = [.running, .rolledBack, .failed, .noKnock]

    private func hex(_ value: Double) -> String {
        String(value.bitPattern, radix: 16)
    }

    private func hex(_ hash: Int64) -> String {
        String(UInt64(bitPattern: hash), radix: 16)
    }

    private func mix(_ hash: Int64, _ value: Double) -> Int64 {
        hash &* 31 &+ Int64(bitPattern: value.bitPattern)
    }

    private func list(_ values: [Double]) -> String {
        values.map(hex).joined(separator: ",")
    }

    private func word(_ value: Int?) -> String {
        value.map(String.init) ?? "null"
    }

    private func show(_ tag: String, _ p: ProbeRun) -> String {
        var h: Int64 = 0
        for s in p.sensor {
            h = h &* 31 &+ Int64(s.step)
            h = mix(h, s.rpm)
            h = mix(h, s.ignition)
            h = mix(h, s.noise)
        }
        return "\(tag): outcome \(outcomes.firstIndex(of: p.outcome) ?? -1) steps \(p.steps) onset \(word(p.onsetStep)) rollback \(word(p.rollbackStep)) "
            + "\(hex(p.rollbackRpm)) \(hex(p.rollbackIgnition)) sensor \(p.sensor.count) hash \(hex(h)) "
            + "rpm \(hex(p.rpm)) gear \(p.gear) time \(hex(p.time)) ign \(hex(p.ignition)) points \(p.points.count)"
    }

    private func result(_ tag: String, _ r: TuneResult) -> String {
        "\(tag): gain \(hex(r.gain)) score \(hex(r.score)) rating \(r.rating.rawValue) knock \(r.knock) "
            + "peaks \(hex(r.peakTorque.value)) \(hex(r.peakTorque.rpm)) \(hex(r.peakPower.value)) \(hex(r.peakPower.rpm)) "
            + "stock \(hex(r.stockPeakTorque.value)) \(hex(r.stockPeakTorque.rpm)) \(hex(r.stockPeakPower.value)) \(hex(r.stockPeakPower.rpm)) "
            + "zones " + r.zones.map { "\(hex($0.fromRpm)):\(hex($0.toRpm)):\(hex($0.margin)):\($0.knock)" }.joined(separator: ",")
    }

    private func transcript() throws -> [String] {
        let cfg = try TuneLoader.fromJson(try SharedData.text("assets/tune/stage1.json"))
        var lines = ["failSteps \(cfg.failSteps)"]
        let tunes: [(String, Tune)] = [
            ("factory", .factory),
            ("good", try Tune(fuel: [1.08, 1.08, 1.08], ignition: [1.04, 1.05, 1.06])),
            ("over", try Tune(fuel: [1.08, 1.08, 1.08], ignition: [1.04, 1.12, 1.06])),
            ("lean", try Tune(fuel: [0.9, 0.9, 0.9], ignition: [1.0, 1.0, 1.0])),
            ("wild", try Tune(fuel: [1.1, 1.05, 0.5], ignition: [1.02, 1.03, 9.0])),
        ]
        for id in ids {
            let car = try SharedData.car(id)
            lines.append("\(id) columns: " + list((0..<Ecu.size).map { cfg.columnRpm(car, $0) }))
            let probe = try cfg.probeMaps(car)
            lines.append("\(id) probe map: " + list((0..<Ecu.size).map { probe.ignition.cell(load: 7, rpm: $0) }))
            let free = try ProbeRun.replay(car, cfg, rollbackStep: nil)
            lines.append(show("\(id) free", free))
            let onset = try XCTUnwrap(free.onsetStep)
            lines.append(show("\(id) press", try ProbeRun.replay(car, cfg, rollbackStep: onset + 30)))
            lines.append(show("\(id) last", try ProbeRun.replay(car, cfg, rollbackStep: onset + cfg.failSteps)))
            lines.append(show("\(id) early", try ProbeRun.replay(car, cfg, rollbackStep: 10)))
            let live = try ProbeRun(car, cfg)
            var h: Int64 = 0
            while !live.finished {
                live.step(rollback: false)
                h = mix(h, live.severity)
                h = mix(h, live.ignition)
                h = h &* 31 &+ (live.knocking ? 1 : 0)
            }
            lines.append("\(id) live: \(hex(h))")
            let best = try TuneCheck.bestTune(car, cfg)
            lines.append("\(id) best: \(list(best.fuel)) / \(list(best.ignition))")
            for share in [0.0, 0.3, 0.75, 1.0] {
                let t = try TuneCheck.shareTune(car, cfg, share: share)
                lines.append("\(id) share \(share): \(list(t.fuel)) / \(list(t.ignition))")
            }
            lines.append(result("\(id) check best", try TuneCheck.check(car, cfg, best)))
            for (name, tune) in tunes {
                lines.append(result("\(id) check \(name)", try TuneCheck.check(car, cfg, tune)))
                let maps = try cfg.maps(tune)
                var m: Int64 = 0
                for row in 0..<Ecu.size {
                    for col in 0..<Ecu.size {
                        m = mix(m, maps.fuel.cell(load: row, rpm: col))
                        m = mix(m, maps.ignition.cell(load: row, rpm: col))
                    }
                }
                lines.append("\(id) maps \(name): \(hex(m))")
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
failSteps 240
kaze_sx2 columns: 408c200000000000,409c200000000000,40a5180000000000,40ac200000000000,40b1940000000000,40b5180000000000,40b89c0000000000,40bc200000000000
kaze_sx2 probe map: 3ff0000000000000,3ff0000000000000,3ff014ea6e3e4fbe,3ff073095e56b694,3ff0d1284e6f1d6a,3ff12f473e878440,3ff18d662e9feb16,3ff1eb851eb851ec
kaze_sx2 free: outcome 2 steps 336 onset 96 rollback null 0 3ff0000000000000 sensor 85 hash cba46b590f3ff59c rpm 40b1609419132d3e gear 1 time 4006666666666666 ign 3ff0cbc7a46e85fa points 79
kaze_sx2 press: outcome 1 steps 126 onset 96 rollback 126 40b073c0e63594b0 3ff0b30353c7ddfb sensor 32 hash e248a3ccca1650a0 rpm 40b073c0e63594b0 gear 0 time 3ff0cccccccccccd ign 3ff0b30353c7ddfb points 32
kaze_sx2 last: outcome 1 steps 336 onset 96 rollback 336 40b1609419132d3e 3ff0cbc7a46e85fa sensor 84 hash 366d31aa6f30467e rpm 40b1609419132d3e gear 1 time 4006666666666666 ign 3ff0cbc7a46e85fa points 79
kaze_sx2 early: outcome 1 steps 10 onset null rollback 10 409951322a149eb9 3ff0000000000000 sensor 3 hash 154cda051c85f90b rpm 409951322a149eb9 gear 0 time 3fb5555555555555 ign 3ff0000000000000 points 3
kaze_sx2 live: de12e82e692dba48
kaze_sx2 best: 3ff147ae147ae140,3ff147ae147ae140,3ff147ae147ae140 / 3ff0c65d09a7a4b5,3ff0f52cc3700e08,3ff123fc7d38775b
kaze_sx2 share 0.0: 3ff0000000000000,3ff0000000000000,3ff0000000000000 / 3ff0000000000000,3ff0000000000000,3ff0000000000000
kaze_sx2 share 0.3: 3ff03faa0b5f0c27,3ff03faa0b5f0c27,3ff03faa0b5f0c27 / 3ff0268a2339feac,3ff02fa26dfe6e20,3ff038bab8c2dd93
kaze_sx2 share 0.75: 3ff0beaa2b16c5be,3ff0beaa2b16c5be,3ff0beaa2b16c5be / 3ff0736b9583456c,3ff08ea87718cf63,3ff0a9e558ae595a
kaze_sx2 share 1.0: 3ff147ae147ae140,3ff147ae147ae140,3ff147ae147ae140 / 3ff0c65d09a7a4b5,3ff0f52cc3700e08,3ff123fc7d38775b
kaze_sx2 check best: gain 3fb7d2a4e2a2cbc0 score 3ff0000000000000 rating 3 knock false peaks 4077eb395f7436ff 40af400000000000 4068a92f7fb0aae0 40b7a20000000000 stock 4076000000000000 40af400000000000 40666608eff2f597 40b6da0000000000 zones 40a5180000000000:40ac200000000000:0:false,40b1940000000000:40b5180000000000:0:false,40b89c0000000000:40bc200000000000:0:false
kaze_sx2 check factory: gain 0 score 0 rating 0 knock false peaks 4076000000000000 40af400000000000 40666608eff2f597 40b6da0000000000 stock 4076000000000000 40af400000000000 40666608eff2f597 40b6da0000000000 zones 40a5180000000000:40ac200000000000:3f90d2a6c405da00:false,40b1940000000000:40b5180000000000:3f9c869536202ec0:false,40b89c0000000000:40bc200000000000:3fa41d41d41d41c0:false
kaze_sx2 maps factory: 8000000000000000
kaze_sx2 check good: gain 3fb53dd42ea5df10 score 3fec885c3dc24882 rating 3 knock false peaks 4077b68b897d337a 40af400000000000 406868e6b33a4ce1 40b78e0000000000 stock 4076000000000000 40af400000000000 40666608eff2f597 40b6da0000000000 zones 40a5180000000000:40ac200000000000:3f8142ffb51a0a00:false,40b1940000000000:40b5180000000000:3f842ffb51a09f00:false,40b89c0000000000:40bc200000000000:3f871cf6ee273400:false
kaze_sx2 maps good: ebe456a61729d0bc
kaze_sx2 check over: gain bfb4248823c581d0 score 0 rating 0 knock true peaks 4077945f6a0f84f5 40ad740000000000 4068ab1962c8e147 40b8060000000000 stock 4076000000000000 40af400000000000 40666608eff2f597 40b6da0000000000 zones 40a5180000000000:40ac200000000000:3f8142ffb51a0a00:false,40b1940000000000:40b5180000000000:bfaecb0b69087c20:true,40b89c0000000000:40bc200000000000:3f871cf6ee273400:false
kaze_sx2 maps over: fe08f7b1f69cb3b8
kaze_sx2 check lean: gain bfe604189374bc6a score 0 rating 0 knock true peaks 4064000000000000 409c200000000000 404bf41358832e66 40b6da0000000000 stock 4076000000000000 40af400000000000 40666608eff2f597 40b6da0000000000 zones 40a5180000000000:40ac200000000000:3f90d2a6c405da00:true,40b1940000000000:40b5180000000000:3f9c869536202ec0:true,40b89c0000000000:40bc200000000000:3fa41d41d41d41c0:true
kaze_sx2 maps lean: 1956396b1afe2f64
kaze_sx2 check wild: gain bfc8c7ba2b34cde4 score 0 rating 0 knock true peaks 40774724ee4cf8e3 40af400000000000 4067e5b26c778b27 40b5680000000000 stock 4076000000000000 40af400000000000 40666608eff2f597 40b6da0000000000 zones 40a5180000000000:40ac200000000000:3fa2a6c405d9f740:false,40b1940000000000:40b5180000000000:3f92492492492480:false,40b89c0000000000:40bc200000000000:bfc4924924924928:true
kaze_sx2 maps wild: a7dbe528801470fc
apex_ultra columns: 4089000000000000,4099e49249249249,40a3a49249249249,40aa56db6db6db6e,40b0849249249249,40b3ddb6db6db6db,40b736db6db6db6e,40ba900000000000
apex_ultra probe map: 3ff0000000000000,3ff0000000000000,3ff001a209752171,3ff0639c40e8f7f0,3ff0c596785cce6f,3ff12790afd0a4ee,3ff1898ae7447b6d,3ff1eb851eb851ec
apex_ultra free: outcome 2 steps 360 onset 120 rollback null 0 3ff0000000000000 sensor 91 hash 975624fa696223f rpm 40b13b25d3fa113d gear 1 time 4008000000000000 ign 3ff0da75203dcf47 points 85
apex_ultra press: outcome 1 steps 150 onset 120 rollback 150 40b01d7f537a0e75 3ff0b9ce41af8dac sensor 38 hash 905cad4d8d185eae rpm 40b01d7f537a0e75 gear 0 time 3ff4000000000000 ign 3ff0b9ce41af8dac points 38
apex_ultra last: outcome 1 steps 360 onset 120 rollback 360 40b13b25d3fa113d 3ff0da75203dcf47 sensor 90 hash 15b8316c17403b57 rpm 40b13b25d3fa113d gear 1 time 4008000000000000 ign 3ff0da75203dcf47 points 85
apex_ultra early: outcome 1 steps 10 onset null rollback 10 4098e8407b08951c 3ff0000000000000 sensor 3 hash 17a266e15713341b rpm 4098e8407b08951c gear 0 time 3fb5555555555555 ign 3ff0000000000000 points 3
apex_ultra live: d51b0113b4de7727
apex_ultra best: 3ff147ae147ae140,3ff147ae147ae140,3ff147ae147ae140 / 3ff0d2a6c405d9f4,3ff101767dce4347,3ff130463796ac9a
apex_ultra share 0.0: 3ff0000000000000,3ff0000000000000,3ff0000000000000 / 3ff0000000000000,3ff0000000000000,3ff0000000000000
apex_ultra share 0.3: 3ff040923b9abccb,3ff040923b9abccb,3ff040923b9abccb / 3ff0298294080ba8,3ff032bc0a42b8e9,3ff03bf5807d662b
apex_ultra share 0.75: 3ff0c0d804c9551a,3ff0c0d804c9551a,3ff0c0d804c9551a / 3ff07bf8955cdb49,3ff0978528550c04,3ff0b311bb4d3cbf
apex_ultra share 1.0: 3ff147ae147ae140,3ff147ae147ae140,3ff147ae147ae140 / 3ff0d2a6c405d9f4,3ff101767dce4347,3ff130463796ac9a
apex_ultra check best: gain 3fb8b48d5366c340 score 3ff0000000000000 rating 3 knock false peaks 407dfe79ee02a779 40ac200000000000 4070b1b3285ea6bc 40b7340000000000 stock 407b900000000000 40ac200000000000 406e1edbeab7b8e6 40b6ee0000000000 zones 40a3a49249249249:40aa56db6db6db6e:0:false,40b0849249249249:40b3ddb6db6db6db:0:false,40b736db6db6db6e:40ba900000000000:0:false
apex_ultra check factory: gain 0 score 0 rating 0 knock false peaks 407b900000000000 40ac200000000000 406e1edbeab7b8e6 40b6ee0000000000 stock 407b900000000000 40ac200000000000 406e1edbeab7b8e6 40b6ee0000000000 zones 40a3a49249249249:40aa56db6db6db6e:3f93e5155b9329c0:false,40b0849249249249:40b3ddb6db6db6db:3f9f9903cdad7e80:false,40b736db6db6db6e:40ba900000000000:3fa5a6791fe3e9a0:false
apex_ultra maps factory: 8000000000000000
apex_ultra check good: gain 3fb551f616e9b2a0 score 3feb9d8804f1b27d rating 3 knock false peaks 407da87b56b8737a 40ac200000000000 407078e2b9e38432 40b7340000000000 stock 407b900000000000 40ac200000000000 406e1edbeab7b8e6 40b6ee0000000000 zones 40a3a49249249249:40aa56db6db6db6e:3f8767dce434a980:false,40b0849249249249:40b3ddb6db6db6db:3f8a54d880bb3e80:false,40b736db6db6db6e:40ba900000000000:3f8d41d41d41d380:false
apex_ultra maps good: ebe456a61729d0bc
apex_ultra check over: gain bfaf2e58ec142f10 score 0 rating 0 knock true peaks 407e05d28213a992 40abe40000000000 4070aad3e6842693 40b6800000000000 stock 407b900000000000 40ac200000000000 406e1edbeab7b8e6 40b6ee0000000000 zones 40a3a49249249249:40aa56db6db6db6e:3f8767dce434a980:false,40b0849249249249:40b3ddb6db6db6db:bfad41d41d41d440:true,40b736db6db6db6e:40ba900000000000:3f8d41d41d41d380:false
apex_ultra maps over: fe08f7b1f69cb3b8
apex_ultra check lean: gain bfe604189374bc6f score 0 rating 0 knock true peaks 406874312447b2f3 4099f00000000000 4052cb9377d6fea5 40b6ee0000000000 stock 407b900000000000 40ac200000000000 406e1edbeab7b8e6 40b6ee0000000000 zones 40a3a49249249249:40aa56db6db6db6e:3f93e5155b9329c0:true,40b0849249249249:40b3ddb6db6db6db:3f9f9903cdad7e80:true,40b736db6db6db6e:40ba900000000000:3fa5a6791fe3e9a0:true
apex_ultra maps lean: 1956396b1afe2f64
apex_ultra check wild: gain bfcaef4f554fe3ac score 0 rating 0 knock true peaks 407d0b0f3cf60d42 40adc40000000000 406e42d7e06304b0 40b4320000000000 stock 407b900000000000 40ac200000000000 406e1edbeab7b8e6 40b6ee0000000000 zones 40a3a49249249249:40aa56db6db6db6e:3fa42ffb51a09f20:false,40b0849249249249:40b3ddb6db6db6db:3f955b9329d67440:false,40b736db6db6db6e:40ba900000000000:bfc42ffb51a09f30:true
apex_ultra maps wild: a7dbe528801470fc
zephyr_37 columns: 4087700000000000,409ac92492492492,40a4ed2492492492,40ac75b6db6db6db,40b1ff2492492492,40b5c36db6db6db7,40b987b6db6db6db,40bd4c0000000000
zephyr_37 probe map: 3ff0000000000000,3ff0000000000000,3ff0118de5ab277f,3ff07058f1142ffb,3ff0cf23fc7d3877,3ff12def07e640f3,3ff18cba134f496f,3ff1eb851eb851ec
zephyr_37 free: outcome 2 steps 611 onset 182 rollback null 0 3ff0000000000000 sensor 153 hash de08bec42c504537 rpm 40ba16fcc4e3b12a gear 1 time 40145dddddddddde ign 3ff19acfa92fcb6c points 148
zephyr_37 press: outcome 1 steps 212 onset 182 rollback 212 40b505e4facfd9ac 3ff11b4d3fa22342 sensor 53 hash d17733b407efa9ae rpm 40b505e4facfd9ac gear 0 time 3ffc444444444444 ign 3ff11b4d3fa22342 points 53
zephyr_37 last: outcome 1 steps 422 onset 182 rollback 422 40b44db905c12f8e 3ff109326a706999 sensor 106 hash a582cbfec82e4166 rpm 40b44db905c12f8e gear 1 time 400c222222222222 ign 3ff109326a706999 points 101
zephyr_37 early: outcome 1 steps 10 onset null rollback 10 40996758fce7dc00 3ff0000000000000 sensor 3 hash 53f32a0a10aa18f1 rpm 40996758fce7dc00 gear 0 time 3fb5555555555555 ign 3ff0000000000000 points 3
zephyr_37 live: 31ef1cd0ebc33340
zephyr_37 best: 3ff147ae147ae140,3ff147ae147ae140,3ff147ae147ae140 / 3ff12cc3700e0b1b,3ff15b9329d6746e,3ff18a62e39eddc1
zephyr_37 share 0.0: 3ff0000000000000,3ff0000000000000,3ff0000000000000 / 3ff0000000000000,3ff0000000000000,3ff0000000000000
zephyr_37 share 0.3: 3ff045b347a125c1,3ff045b347a125c1,3ff045b347a125c1 / 3ff03ff994f214f1,3ff049ee9f2dac9f,3ff053e3a969444d
zephyr_37 share 0.75: 3ff0cc3768137cc8,3ff0cc3768137cc8,3ff0cc3768137cc8 / 3ff0bb7106d75f57,3ff0d89d836c712b,3ff0f5ca000182ff
zephyr_37 share 1.0: 3ff147ae147ae140,3ff147ae147ae140,3ff147ae147ae140 / 3ff12cc3700e0b1b,3ff15b9329d6746e,3ff18a62e39eddc1
zephyr_37 check best: gain 3fbea9e499a11480 score 3ff0000000000000 rating 3 knock false peaks 4079667a3d1a5b70 40b4500000000000 4071850b7d280cb0 40bb580000000000 stock 4076b00000000000 40b4500000000000 406ef88ac70a69b4 40bb580000000000 zones 40a4ed2492492492:40ac75b6db6db6db:0:false,40b1ff2492492492:40b5c36db6db6db7:0:false,40b987b6db6db6db:40bd4c0000000000:0:false
zephyr_37 check factory: gain 0 score 0 rating 0 knock false peaks 4076b00000000000 40b4500000000000 406ef88ac70a69b4 40bb580000000000 stock 4076b00000000000 40b4500000000000 406ef88ac70a69b4 40bb580000000000 zones 40a4ed2492492492:40ac75b6db6db6db:3fa536202ecfb9c0:false,40b1ff2492492492:40b5c36db6db6db7:3fab101767dce420:false,40b987b6db6db6db:40bd4c0000000000:3fb0750750750740:false
zephyr_37 maps factory: 8000000000000000
zephyr_37 check good: gain 3fb572b2480f53d0 score 3fe661fcaee46a90 rating 2 knock false peaks 4078958c7e28240b 40b4500000000000 4070f0986b4514bf 40bb580000000000 stock 4076b00000000000 40b4500000000000 406ef88ac70a69b4 40bb580000000000 zones 40a4ed2492492492:40ac75b6db6db6db:3fa11d8cba134f40:false,40b1ff2492492492:40b5c36db6db6db7:3fa1d8cba134f480:false,40b987b6db6db6db:40bd4c0000000000:3fa2940a885699c0:false
zephyr_37 maps good: ebe456a61729d0bc
zephyr_37 check over: gain 3f9cdf5cb501e440 score 3fce217c630968f9 rating 0 knock true peaks 407902249b92eb27 40b77a0000000000 4070f0986b4514bf 40bb580000000000 stock 4076b00000000000 40b4500000000000 406ef88ac70a69b4 40bb580000000000 zones 40a4ed2492492492:40ac75b6db6db6db:3fa11d8cba134f40:false,40b1ff2492492492:40b5c36db6db6db7:bfa1fe3e9c3baf60:true,40b987b6db6db6db:40bd4c0000000000:3fa2940a885699c0:false
zephyr_37 maps over: fe08f7b1f69cb3b8
zephyr_37 check lean: gain bfe604189374bc6a score 0 rating 0 knock true peaks 406eb00000000000 409ab80000000000 405353690777233d 40bb580000000000 stock 4076b00000000000 40b4500000000000 406ef88ac70a69b4 40bb580000000000 zones 40a4ed2492492492:40ac75b6db6db6db:3fa536202ecfb9c0:true,40b1ff2492492492:40b5c36db6db6db7:3fab101767dce420:true,40b987b6db6db6db:40bd4c0000000000:3fb0750750750740:true
zephyr_37 maps lean: 1956396b1afe2f64
zephyr_37 check wild: gain bfcccf3adcb71fa8 score 0 rating 0 knock true peaks 40782f9e4f765fd9 40b4500000000000 406cad5c8ec284a3 40b66c0000000000 stock 4076b00000000000 40b4500000000000 406ef88ac70a69b4 40bb580000000000 zones 40a4ed2492492492:40ac75b6db6db6db:3faf7390d2a6c400:false,40b1ff2492492492:40b5c36db6db6db7:3fa5f15f15f15f00:false,40b987b6db6db6db:40bd4c0000000000:bfc15f15f15f15f8:true
zephyr_37 maps wild: a7dbe528801470fc
horizon_gtx columns: 4089000000000000,409c924924924925,40a6524924924925,40ae5b6db6db6db7,40b3324924924925,40b736db6db6db6e,40bb3b6db6db6db7,40bf400000000000
horizon_gtx probe map: 3ff0000000000000,3ff0000000000000,3ff01feab8da1945,3ff07bd666d357cc,3ff0d7c214cc9654,3ff133adc2c5d4dc,3ff18f9970bf1364,3ff1eb851eb851ec
horizon_gtx free: outcome 2 steps 365 onset 125 rollback null 0 3ff0000000000000 sensor 92 hash e41ac0c7fb43dba8 rpm 40b4999a530b3d80 gear 1 time 4008555555555555 ign 3ff0f7de8bca0b2c points 88
horizon_gtx press: outcome 1 steps 155 onset 125 rollback 155 40b3203f515c040b 3ff0d6256618d4a3 sensor 39 hash d8625f8f20510adc rpm 40b3203f515c040b gear 0 time 3ff4aaaaaaaaaaab ign 3ff0d6256618d4a3 points 39
horizon_gtx last: outcome 1 steps 365 onset 125 rollback 365 40b4999a530b3d80 3ff0f7de8bca0b2c sensor 92 hash e41ac0c7fb43dba8 rpm 40b4999a530b3d80 gear 1 time 4008555555555555 ign 3ff0f7de8bca0b2c points 88
horizon_gtx early: outcome 1 steps 10 onset null rollback 10 40994c4e18541036 3ff0000000000000 sensor 3 hash 3ca1963f79eca6be rpm 40994c4e18541036 gear 0 time 3fb5555555555555 ign 3ff0000000000000 points 3
horizon_gtx live: 6d699f83aeeb71b0
horizon_gtx best: 3ff147ae147ae140,3ff147ae147ae140,3ff147ae147ae140 / 3ff0ef52cc3700de,3ff11e2285ff6a31,3ff14cf23fc7d384
horizon_gtx share 0.0: 3ff0000000000000,3ff0000000000000,3ff0000000000000 / 3ff0000000000000,3ff0000000000000,3ff0000000000000
horizon_gtx share 0.3: 3ff04245366297ad,3ff04245366297ad,3ff04245366297ad / 3ff03066aa019b94,3ff039de440fb13f,3ff04355de1dc6ea
horizon_gtx share 0.75: 3ff0c4ca1cb9c5be,3ff0c4ca1cb9c5be,3ff0c4ca1cb9c5be / 3ff08fba039bcb67,3ff0abd6e3240c39,3ff0c7f3c2ac4d0b
horizon_gtx share 1.0: 3ff147ae147ae140,3ff147ae147ae140,3ff147ae147ae140 / 3ff0ef52cc3700de,3ff11e2285ff6a31,3ff14cf23fc7d384
horizon_gtx check best: gain 3fba7b82c7b35790 score 3ff0000000000000 rating 3 knock false peaks 40783a9b9781ed6f 40b1300000000000 406cc10d9bd73f1f 40ba900000000000 stock 4076100000000000 40b1300000000000 4069d14f5271e187 40ba360000000000 zones 40a6524924924925:40ae5b6db6db6db7:0:false,40b3324924924925:40b736db6db6db6e:0:false,40bb3b6db6db6db7:40bf400000000000:0:false
horizon_gtx check factory: gain 0 score 0 rating 0 knock false peaks 4076100000000000 40b1300000000000 4069d14f5271e187 40ba360000000000 stock 4076100000000000 40b1300000000000 4069d14f5271e187 40ba360000000000 zones 40a6524924924925:40ae5b6db6db6db7:3f9b101767dce440:false,40b3324924924925:40b736db6db6db6e:3fa36202ecfb9c80:false,40bb3b6db6db6db7:40bf400000000000:3fa93bfa2608c6e0:false
horizon_gtx maps factory: 8000000000000000
horizon_gtx check good: gain 3fb541cc146587e0 score 3fe9af93f8ad3062 rating 2 knock false peaks 4077cb07746887a8 40b1300000000000 406c3183c59238d8 40ba900000000000 stock 4076100000000000 40b1300000000000 4069d14f5271e187 40ba360000000000 zones 40a6524924924925:40ae5b6db6db6db7:3f92def07e640f40:false,40b3324924924925:40b736db6db6db6e:3f94556e4ca759c0:false,40bb3b6db6db6db7:40bf400000000000:3f95cbec1aeaa440:false
horizon_gtx maps good: ebe456a61729d0bc
horizon_gtx check over: gain bfa10ea73ea498f0 score 0 rating 0 knock true peaks 4077f476de83ae76 40b07c0000000000 406cc106eade175f 40b9f00000000000 stock 4076100000000000 40b1300000000000 4069d14f5271e187 40ba360000000000 zones 40a6524924924925:40ae5b6db6db6db7:3f92def07e640f40:false,40b3324924924925:40b736db6db6db6e:bfa9ac53171cf700:true,40bb3b6db6db6db7:40bf400000000000:3f95cbec1aeaa440:false
horizon_gtx maps over: fe08f7b1f69cb3b8
horizon_gtx check lean: gain bfe604189374bc8e score 0 rating 0 knock true peaks 4065695e5a12b17a 409c980000000000 40501c3597cc2e87 40ba360000000000 stock 4076100000000000 40b1300000000000 4069d14f5271e187 40ba360000000000 zones 40a6524924924925:40ae5b6db6db6db7:3f9b101767dce440:true,40b3324924924925:40b736db6db6db6e:3fa36202ecfb9c80:true,40bb3b6db6db6db7:40bf400000000000:3fa93bfa2608c6e0:true
horizon_gtx maps lean: 1956396b1afe2f64
horizon_gtx check wild: gain bfc8ad315fb4d060 score 0 rating 0 knock true peaks 4077665ae73b352d 40b1f80000000000 406b675383810ffb 40b7ac0000000000 stock 4076100000000000 40b1300000000000 4069d14f5271e187 40ba360000000000 zones 40a6524924924925:40ae5b6db6db6db7:3fa7c57c57c57c60:false,40b3324924924925:40b736db6db6db6e:3f9c869536202ec0:false,40bb3b6db6db6db7:40bf400000000000:bfc34a9b101767e0:true
horizon_gtx maps wild: a7dbe528801470fc
vanguard_v8 columns: 4085e00000000000,4099000000000000,40a3880000000000,40aa900000000000,40b0cc0000000000,40b4500000000000,40b7d40000000000,40bb580000000000
vanguard_v8 probe map: 3ff0000000000000,3ff0000000000000,3ff0000000000000,3ff0624dd2f1a9fc,3ff0c49ba5e353f8,3ff126e978d4fdf4,3ff189374bc6a7f0,3ff1eb851eb851ec
vanguard_v8 free: outcome 2 steps 898 onset 148 rollback null 0 3ff0000000000000 sensor 225 hash ab64bf2cae65bacf rpm 40b7f2c4c1f7000d gear 2 time 401deeeeeeeeeeef ign 3ff18c93a5e25851 points 214
vanguard_v8 press: outcome 1 steps 178 onset 148 rollback 178 40b6b8127d305a5e 3ff16a341994654c sensor 45 hash f67fa1d9e5915d4 rpm 40b6b8127d305a5e gear 0 time 3ff7bbbbbbbbbbbc ign 3ff16a341994654c points 45
vanguard_v8 last: outcome 1 steps 388 onset 148 rollback 388 40b5aa28417b8910 3ff14cb8baf08560 sensor 97 hash 6b499a2c101d8f2c rpm 40b5aa28417b8910 gear 1 time 4009ddddddddddde ign 3ff14cb8baf08560 points 92
vanguard_v8 early: outcome 1 steps 10 onset null rollback 10 409a0f1f39de1991 3ff0000000000000 sensor 3 hash 8ec522d544d6a786 rpm 409a0f1f39de1991 gear 0 time 3fb5555555555555 ign 3ff0000000000000 points 3
vanguard_v8 live: 1e115dcf0935acbe
vanguard_v8 best: 3ff147ae147ae140,3ff147ae147ae140,3ff147ae147ae140 / 3ff155b9329d6744,3ff18488ec65d097,3ff1b358a62e39ea
vanguard_v8 share 0.0: 3ff0000000000000,3ff0000000000000,3ff0000000000000 / 3ff0000000000000,3ff0000000000000,3ff0000000000000
vanguard_v8 share 0.3: 3ff047746e6f0ffe,3ff047746e6f0ffe,3ff047746e6f0ffe / 3ff04a846489c3e2,3ff054b998e2c62b,3ff05eeecd3bc874
vanguard_v8 share 0.75: 3ff0cfbe715c9662,3ff0cfbe715c9662,3ff0cfbe715c9662 / 3ff0d8a5b0bbfbec,3ff0f6532ea4a3b2,3ff11400ac8d4b77
vanguard_v8 share 1.0: 3ff147ae147ae140,3ff147ae147ae140,3ff147ae147ae140 / 3ff155b9329d6744,3ff18488ec65d097,3ff1b358a62e39ea
vanguard_v8 check best: gain 3fc097c556b79c90 score 3ff0000000000000 rating 3 knock false peaks 40818d5c5ae46698 40adb00000000000 4074f6ebd8c11c0a 40ba2c0000000000 stock 407f400000000000 40adb00000000000 40725cdeabb14fc8 40ba2c0000000000 zones 40a3880000000000:40aa900000000000:0:false,40b0cc0000000000:40b4500000000000:0:false,40b7d40000000000:40bb580000000000:0:false
vanguard_v8 check factory: gain 0 score 0 rating 0 knock false peaks 407f400000000000 40adb00000000000 40725cdeabb14fc8 40ba2c0000000000 stock 407f400000000000 40adb00000000000 40725cdeabb14fc8 40ba2c0000000000 zones 40a3880000000000:40aa900000000000:3faa54d880bb3ee0:false,40b0cc0000000000:40b4500000000000:3fb01767dce434a0:false,40b7d40000000000:40bb580000000000:3fb30463796ac9d0:false
vanguard_v8 maps factory: 8000000000000000
vanguard_v8 check good: gain 3fb557d956b4e230 score 3fe494a0d362b628 rating 2 knock false peaks 4080d77777777778 40adb00000000000 4074166020be51be 40ba2c0000000000 stock 407f400000000000 40adb00000000000 40725cdeabb14fc8 40ba2c0000000000 zones 40a3880000000000:40aa900000000000:3fa63c450bfed460:false,40b0cc0000000000:40b4500000000000:3fa6f783f32079a0:false,40b7d40000000000:40bb580000000000:3fa7b2c2da421ee0:false
vanguard_v8 maps good: ebe456a61729d0bc
vanguard_v8 check over: gain 3faed1461ba3dcc0 score 3fddb764d116877f rating 0 knock true peaks 4081915ecba4cd4f 40af2c0000000000 4074166020be51be 40ba2c0000000000 stock 407f400000000000 40adb00000000000 40725cdeabb14fc8 40ba2c0000000000 zones 40a3880000000000:40aa900000000000:3fa63c450bfed460:false,40b0cc0000000000:40b4500000000000:bf99bf0c94a05480:true,40b7d40000000000:40bb580000000000:3fa7b2c2da421ee0:false
vanguard_v8 maps over: fe08f7b1f69cb3b8
vanguard_v8 check lean: gain bfe604189374bc6a score 0 rating 0 knock true peaks 4076800000000000 4099000000000000 4056eaaf7e355957 40ba2c0000000000 stock 407f400000000000 40adb00000000000 40725cdeabb14fc8 40ba2c0000000000 zones 40a3880000000000:40aa900000000000:3faa54d880bb3ee0:true,40b0cc0000000000:40b4500000000000:3fb01767dce434a0:true,40b7d40000000000:40bb580000000000:3fb30463796ac9d0:true
vanguard_v8 maps lean: 1956396b1afe2f64
vanguard_v8 check wild: gain bfca43f7f4c29988 score 0 rating 0 knock true peaks 4080910070da303d 40afb80000000000 407212eb89588626 40b4fa0000000000 stock 407f400000000000 40adb00000000000 40725cdeabb14fc8 40ba2c0000000000 zones 40a3880000000000:40aa900000000000:3fb2492492492490:false,40b0cc0000000000:40b4500000000000:3fab101767dce420:false,40b7d40000000000:40bb580000000000:bfc01767dce434b0:true
vanguard_v8 maps wild: a7dbe528801470fc
"""
}
