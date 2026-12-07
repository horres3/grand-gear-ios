import GrandGearSim
import XCTest

final class SuspensionKotlinTranscriptTests: XCTestCase {
    private let ids = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]

    private func hex(_ value: Double) -> String {
        String(value.bitPattern, radix: 16)
    }

    private func s(_ x: Suspension) -> String {
        "\(hex(x.stiffnessNPerM)) \(hex(x.dampingNsPerM)) \(hex(x.clearanceM))"
    }

    private func with(_ car: CarConfig, _ s: Suspension) -> CarConfig {
        var tuned = car
        tuned.suspension = s
        return tuned
    }

    private func race(_ tag: String, _ car: CarConfig, _ cfg: SuspensionConfig) throws -> [String] {
        try [Sim.halfMileM, Sim.mileM].map { d in
            let r = try simulate(car, RaceInput(), distanceM: d, suspension: cfg)
            return "\(tag) \(d): finish \(r.timeFinish.map(hex) ?? "null") 60ft \(r.time60ft.map(hex) ?? "null") speed \(hex(r.finishSpeedMs)) bottom \(r.bottomedOut)"
        }
    }

    private func transcript() throws -> [String] {
        let cfg = try SharedData.suspension()
        var lines: [String] = []
        for id in ids {
            let car = try SharedData.car(id)
            let f = car.factorySuspension
            lines.append("\(id) factory \(s(f)) freq \(hex(SuspensionModel.frequencyHz(car, f))) zeta \(hex(SuspensionModel.dampingRatio(car, f))) q \(hex(SuspensionModel.quality(car, cfg, f)))")
            for share in [0.0, 0.1, 0.3, 0.5, 0.7, 0.9, 1.0] {
                let x = try SuspensionCheck.shareSetup(car, cfg, share: share)
                let tuned = with(car, x)
                let e = try SuspensionModel.effect(tuned, cfg)
                lines.append(
                    "\(id) share \(share): \(s(x)) effect \(hex(e.gripFactor)) \(hex(e.cgHeightM)) "
                        + "\(hex(e.dragFactor)) \(hex(e.squatMPerMs2)) \(hex(e.travelM))"
                )
                if share == 0.3 || share == 1.0 { lines += try race("\(id) share \(share)", tuned, cfg) }
            }
            for c in [0.08, 0.10, 0.16, 0.18] {
                lines += try race("\(id) clearance \(c)", with(car, try Suspension(stiffnessNPerM: f.stiffnessNPerM, dampingNsPerM: f.dampingNsPerM, clearanceM: c)), cfg)
            }
            lines += try race("\(id) hard", with(car, try Suspension(stiffnessNPerM: cfg.stiffnessNPerM.upperBound, dampingNsPerM: cfg.dampingNsPerM.upperBound, clearanceM: 0.12)), cfg)
            let best = try SuspensionCheck.shareSetup(car, cfg, share: 1.0)
            lines += try race("\(id) soft low", with(car, try Suspension(stiffnessNPerM: best.stiffnessNPerM, dampingNsPerM: best.dampingNsPerM, clearanceM: 0.08)), cfg)
            for d in [Sim.halfMileM, Sim.mileM] {
                lines.append("\(id) best \(d): \(s(try SuspensionCheck.bestSetup(car, cfg, distanceM: d)))")
            }
        }
        return lines
    }

    func testTheSuspensionModelMatchesTheKotlinTranscriptBitForBit() throws {
        let expected = SuspensionKotlinTranscriptTests.kotlin.split(separator: "\n").map(String.init)
        let got = try transcript()
        XCTAssertEqual(got.count, expected.count)
        for (a, b) in zip(got, expected) { XCTAssertEqual(a, b) }
    }

    private static let kotlin = """
kaze_sx2 factory 40de910000000000 40a8380000000000 3fbeb851eb851eb8 freq 3ff99674399d5155 zeta 3fdfd8a58d78f0d2 q 3fe3c96a0104128d
kaze_sx2 share 0.0: 40de910000000000 40a8380000000000 3fbeb851eb851eb8 effect 3ff0000000000000 3fe0000000000000 3ff0000000000000 3f722d218107c7b3 3faeb851eb851eb8
kaze_sx2 share 0.1: 40dd9cb3fb46a3a5 40a85dfddd58d610 3fbeb851eb851eb8 effect 3ff028f5c28f5c60 3fe0000000000000 3ff0000000000000 3f729f7771ddeb45 3faeb851eb851eb8
kaze_sx2 share 0.3: 40dbc0ff68c436c4 40a8ac57f720db9b 3fbeb851eb851eb8 effect 3ff07ae147ae1548 3fe0000000000000 3ff0000000000000 3f73923ddb64fefa 3faeb851eb851eb8
kaze_sx2 share 0.3 804.672: finish 403628f107ac334b 60ft 4005786e1377fb1c speed 404cacd355971f86 bottom false
kaze_sx2 share 0.3 1609.344: finish 40417e162ddd9f51 60ft 4005786e1377fb1c speed 4050ae0aac8e4d04 bottom false
kaze_sx2 share 0.5: 40d9e5fb0713abc2 40a90116adaf7869 3fbeb851eb851eb8 effect 3ff0ccccccccccc8 3fe0000000000000 3ff0000000000000 3f74a40eda656199 3faeb851eb851eb8
kaze_sx2 share 0.7: 40d7ed1b7342640d 40a9637cf62221bf 3fbeb851eb851eb8 effect 3ff11eb851eb843c 3fe0000000000000 3ff0000000000000 3f75f1f232990f34 3faeb851eb851eb8
kaze_sx2 share 0.9: 40d57c127d44a236 40a9eba2a4cf4fd0 3fbeb851eb851eb8 effect 3ff170a3d70a3cf8 3fe0000000000000 3ff0000000000000 3f77dfb250179a2d 3faeb851eb851eb8
kaze_sx2 share 1.0: 40d2ac96f21bb1b9 40aaa1418d093cc8 3fbeb851eb851eb8 effect 3ff199999999999a 3fe0000000000000 3ff0000000000000 3f7ab6b2db6d6792 3faeb851eb851eb8
kaze_sx2 share 1.0 804.672: finish 4035d5b80809d3c4 60ft 4004a6358b5699b9 speed 404cb946a2d65f98 bottom false
kaze_sx2 share 1.0 1609.344: finish 404152e847370275 60ft 4004a6358b5699b9 speed 4050b00a23c42cef bottom false
kaze_sx2 clearance 0.08 804.672: finish 4036c13b04b31eda 60ft 40080c75a0509a41 speed 404cc93412eeae43 bottom true
kaze_sx2 clearance 0.08 1609.344: finish 4041beda8e6b0d7c 60ft 40080c75a0509a41 speed 4050d69e4ff4f618 bottom true
kaze_sx2 clearance 0.1 804.672: finish 4036552e5228a35f 60ft 4005f00926b046d1 speed 404cba321d6520f9 bottom false
kaze_sx2 clearance 0.1 1609.344: finish 40418e88d05b41d4 60ft 4005f00926b046d1 speed 4050c231440527c1 bottom false
kaze_sx2 clearance 0.16 804.672: finish 40364bd052ef4fe2 60ft 4005ab1d7e1b6758 speed 404c7c4cc7c2567c bottom false
kaze_sx2 clearance 0.16 1609.344: finish 40419d5f3fe5347b 60ft 4005ab1d7e1b6758 speed 405082ca456c31ce bottom false
kaze_sx2 clearance 0.18 804.672: finish 403648db7e1cd782 60ft 400593fcb7e03f62 speed 404c68122d71665e bottom false
kaze_sx2 clearance 0.18 1609.344: finish 4041a26817b66712 60ft 400593fcb7e03f62 speed 40506e2a8e5fc35c bottom false
kaze_sx2 hard 804.672: finish 4036f85f6050b802 60ft 40073cf7f9acb4e6 speed 404c88287ecb4d24 bottom false
kaze_sx2 hard 1609.344: finish 4041ea669edf21ec 60ft 40073cf7f9acb4e6 speed 4050a7bb280d3cb7 bottom false
kaze_sx2 soft low 804.672: finish 4036bf7c046cd374 60ft 4006e35821c8fd74 speed 404cbc82ca0c54a1 bottom true
kaze_sx2 soft low 1609.344: finish 4041bf8c7cc96e21 60ft 4006e35821c8fd74 speed 4050d487c3b85206 bottom true
kaze_sx2 best 804.672: 40d2ac96f21bb1b9 40aaa1418d093cc7 3fc70a3d70a3d70a
kaze_sx2 best 1609.344: 40d2ac96f21bb1b9 40aaa1418d093cc7 3fb9999999999999
apex_ultra factory 40e2818000000000 40adb00000000000 3fbeb851eb851eb8 freq 3ff999a98435ae67 zeta 3fe020a6faa672d6 q 3fe41ba35bab222b
apex_ultra share 0.0: 40e2818000000000 40adb00000000000 3fbeb851eb851eb8 effect 3ff0000000000000 3fe0000000000000 3ff0000000000000 3f72148558b3c67b 3faeb851eb851eb8
apex_ultra share 0.1: 40e1ee6cffbeb56c 40add7bee261b49f 3fbeb851eb851eb8 effect 3ff028f5c28f5cb2 3fe0000000000000 3ff0000000000000 3f72870493e6fa3e 3faeb851eb851eb8
apex_ultra share 0.3: 40e0cf3bdfeeb9bd 40ae29d18611c05d 3fbeb851eb851eb8 effect 3ff07ae147ae15a3 3fe0000000000000 3ff0000000000000 3f737ae1105b66f6 3faeb851eb851eb8
apex_ultra share 0.3 804.672: finish 40353de726f160d6 60ft 4004bd4d2a815c98 speed 404e2639ce0b4a1c bottom false
apex_ultra share 0.3 1609.344: finish 4040adb582c31c88 60ft 4004bd4d2a815c98 speed 40519d86e0cd91f1 bottom false
apex_ultra share 0.5: 40df5f3142983082 40ae82ae53c13d9b 3fbeb851eb851eb8 effect 3ff0cccccccccc43 3fe0000000000000 3ff0000000000000 3f748ee2e6b5e361 3faeb851eb851eb8
apex_ultra share 0.7: 40dcfa5c8276913d 40aee9e5db2603a0 3fbeb851eb851eb8 effect 3ff11eb851eb84a9 3fe0000000000000 3ff0000000000000 3f75e0739b906b8c 3faeb851eb851eb8
apex_ultra share 0.9: 40da02663db9a077 40af78a3391f4eef 3fbeb851eb851eb8 effect 3ff170a3d70a3cec 3fe0000000000000 3ff0000000000000 3f77d4e72df889e4 3faeb851eb851eb8
apex_ultra share 1.0: 40d696f8a9007805 40b01b5721b0f126 3fbeb851eb851eb8 effect 3ff199999999999a 3fe0000000000000 3ff0000000000000 3f7ab6b2db6d6792 3faeb851eb851eb8
apex_ultra share 1.0 804.672: finish 4034f2bdbb7b7bcd 60ft 4003ece80de6689d speed 404e313fce692da0 bottom false
apex_ultra share 1.0 1609.344: finish 404086cdd28ca482 60ft 4003ece80de6689d speed 40519fcf5586ab0a bottom false
apex_ultra clearance 0.08 804.672: finish 4035d75018077f93 60ft 400756846295f542 speed 404e3c0df4aa2c89 bottom true
apex_ultra clearance 0.08 1609.344: finish 4040f26a52de2307 60ft 400756846295f542 speed 4051c34033b536f0 bottom true
apex_ultra clearance 0.1 804.672: finish 403569e0e8e7a1c2 60ft 40053343c62019c0 speed 404e30b77999cfe3 bottom false
apex_ultra clearance 0.1 1609.344: finish 4040bfbde123e3d2 60ft 40053343c62019c0 speed 4051b012bee925a7 bottom false
apex_ultra clearance 0.16 804.672: finish 40355d2c7030d3de 60ft 4004ed7132334cbc speed 404df7c7496dc7b6 bottom false
apex_ultra clearance 0.16 1609.344: finish 4040c815b846f196 60ft 4004ed7132334cbc speed 40519b4a65a68d6e bottom false
apex_ultra clearance 0.18 804.672: finish 4035597058b9d551 60ft 4004d711186d80da speed 404de489e4ce5fcb bottom false
apex_ultra clearance 0.18 1609.344: finish 4040cb8bf1eb67b0 60ft 4004d711186d80da speed 40518855349b170c bottom false
apex_ultra hard 804.672: finish 403607ee55f2b436 60ft 40067bbfaaa1b3bb speed 404dfac977e41ed8 bottom false
apex_ultra hard 1609.344: finish 40411763613c4bec 60ft 40067bbfaaa1b3bb speed 40519608661d2007 bottom false
apex_ultra soft low 804.672: finish 4035d2bfc77466f8 60ft 400623bfc0000b0c speed 404e2da00a84392c bottom true
apex_ultra soft low 1609.344: finish 4040f1bcb1126d93 60ft 400623bfc0000b0c speed 4051c068f22d662e bottom true
apex_ultra best 804.672: 40d696f8a9007805 40b01b5721b0f126 3fc70a3d70a3d70a
apex_ultra best 1609.344: 40d696f8a9007805 40b01b5721b0f126 3fb9999999999999
zephyr_37 factory 40e2c00000000000 40adb00000000000 3fbeb851eb851eb8 freq 3ff9993504df1bc3 zeta 3fdfd538bd6182c2 q 3fe3c23a1e7ab49c
zephyr_37 share 0.0: 40e2c00000000000 40adb00000000000 3fbeb851eb851eb8 effect 3ff0000000000000 3fe0000000000000 3ff0000000000000 3f7229e27426d58f 3faeb851eb851eb8
zephyr_37 share 0.1: 40e229caac158b8f 40adde9a298a8815 3fbeb851eb851eb8 effect 3ff028f5c28f5d4c 3fe0000000000000 3ff0000000000000 3f729c6e9db6f847 3faeb851eb851eb8
zephyr_37 share 0.3: 40e1056610e32242 40ae3eb0b74e0c61 3fbeb851eb851eb8 effect 3ff07ae147ae142c 3fe0000000000000 3ff0000000000000 3f738f9ec09f13aa 3faeb851eb851eb8
zephyr_37 share 0.3 804.672: finish 403516892569d2c9 60ft 40041ab8aef9be9e speed 404e082f9bbd4df4 bottom false
zephyr_37 share 0.3 1609.344: finish 4040a0003ec0202c 60ft 40041ab8aef9be9e speed 4051d759ff93bc5a bottom false
zephyr_37 share 0.5: 40dfc315ef790f2b 40aea697ab582b7e 3fbeb851eb851eb8 effect 3ff0cccccccccdb6 3fe0000000000000 3ff0000000000000 3f74a1dc3544fe01 3faeb851eb851eb8
zephyr_37 share 0.7: 40dd56e5a4390fae 40af1f3603064a75 3fbeb851eb851eb8 effect 3ff11eb851eb85cd 3fe0000000000000 3ff0000000000000 3f75f03ab707b94c 3faeb851eb851eb8
zephyr_37 share 0.9: 40da5759368702e6 40afc6124367b5dd 3fbeb851eb851eb8 effect 3ff170a3d70a3d92 3fe0000000000000 3ff0000000000000 3f77dea9d1136830 3faeb851eb851eb8
zephyr_37 share 1.0: 40d6e413de748747 40b0525177794649 3fbeb851eb851eb8 effect 3ff199999999999a 3fe0000000000000 3ff0000000000000 3f7ab6b2db6d6791 3faeb851eb851eb8
zephyr_37 share 1.0 804.672: finish 4034d759af69485b 60ft 400346fc5bc53768 speed 404e0f5494929c95 bottom false
zephyr_37 share 1.0 1609.344: finish 40407f5ea44bb7fb 60ft 400346fc5bc53768 speed 4051d92d948051dc bottom false
zephyr_37 clearance 0.08 804.672: finish 4035c737e417ab28 60ft 4006cca47edec407 speed 404e180c10110b0c bottom true
zephyr_37 clearance 0.08 1609.344: finish 4040efc2c29d5cb6 60ft 4006cca47edec407 speed 4051fe6d13e6de44 bottom true
zephyr_37 clearance 0.1 804.672: finish 4035372405af5ff1 60ft 4004959e06d2134f speed 404e146bcb864169 bottom false
zephyr_37 clearance 0.1 1609.344: finish 4040ab5bb2fc1e6d 60ft 4004959e06d2134f speed 4051ebfa3d022e89 bottom false
zephyr_37 clearance 0.16 804.672: finish 40352eaa13ceb181 60ft 40044991f0cc0ec6 speed 404de44be0f80e60 bottom false
zephyr_37 clearance 0.16 1609.344: finish 4040b769317bcd5b 60ft 40044991f0cc0ec6 speed 4051ab0ea94ffa92 bottom false
zephyr_37 clearance 0.18 804.672: finish 40352b77990fd0fc 60ft 40042ff34cf652a8 speed 404dd55c7390727a bottom false
zephyr_37 clearance 0.18 1609.344: finish 4040bb33c88b7052 60ft 40042ff34cf652a8 speed 405196128058748b bottom false
zephyr_37 hard 804.672: finish 4035a9db98b3df87 60ft 4005e3d37dfd4c0b speed 404df545f5949b73 bottom false
zephyr_37 hard 1609.344: finish 4040ec3c9dee696c 60ft 4005e3d37dfd4c0b speed 4051d24511384938 bottom false
zephyr_37 soft low 804.672: finish 403580e20df29bdc 60ft 40058d1d2f1d4eca speed 404e1c3de654e4c3 bottom true
zephyr_37 soft low 1609.344: finish 4040cc04a66b69dd 60ft 40058d1d2f1d4eca speed 4051ffc09053285e bottom true
zephyr_37 best 804.672: 40d6e413de748746 40b0525177794649 3fc70a3d70a3d70a
zephyr_37 best 1609.344: 40d6e413de748746 40b0525177794649 3fb9999999999999
horizon_gtx factory 40e2fe8000000000 40ae780000000000 3fbeb851eb851eb8 freq 3ff998c38a2ca323 zeta 3fe01fce9b8728a1 q 3fe41baca641f25c
horizon_gtx share 0.0: 40e2fe8000000000 40ae780000000000 3fbeb851eb851eb8 effect 3ff0000000000000 3fe0000000000000 3ff0000000000000 3f72161c77212f07 3faeb851eb851eb8
horizon_gtx share 0.1: 40e267a0d1d9d19e 40aea0f66f279112 3fbeb851eb851eb8 effect 3ff028f5c28f5b81 3fe0000000000000 3ff0000000000000 3f72888ad0c4b90d 3faeb851eb851eb8
horizon_gtx share 0.3: 40e14103392e60d9 40aef58d278678e0 3fbeb851eb851eb8 effect 3ff07ae147ae1525 3fe0000000000000 3ff0000000000000 3f737c413ba9b146 3faeb851eb851eb8
horizon_gtx share 0.3 804.672: finish 4035264b68a4c4ba 60ft 40002443632039cc speed 404c5f0226fcc638 bottom false
horizon_gtx share 0.3 1609.344: finish 4041158ad88deace 60ft 40002443632039cc speed 40506aaf8238c047 bottom false
horizon_gtx share 0.5: 40e019eda6410296 40af51246fecc972 3fbeb851eb851eb8 effect 3ff0cccccccccd1c 3fe0000000000000 3ff0000000000000 3f749014d5d0c2f4 3faeb851eb851eb8
horizon_gtx share 0.7: 40ddbf223068bb5c 40afbb88b4050668 3fbeb851eb851eb8 effect 3ff11eb851eb8600 3fe0000000000000 3ff0000000000000 3f75e169175363f7 3faeb851eb851eb8
horizon_gtx share 0.9: 40dab36c4f99834c 40b027563ef83ce3 3fbeb851eb851eb8 effect 3ff170a3d70a3d74 3fe0000000000000 3ff0000000000000 3f77d57cd604c7db 3faeb851eb851eb8
horizon_gtx share 1.0: 40d7312f13e89687 40b0894bcd419b6b 3fbeb851eb851eb8 effect 3ff199999999999a 3fe0000000000000 3ff0000000000000 3f7ab6b2db6d6792 3faeb851eb851eb8
horizon_gtx share 1.0 804.672: finish 4035264b68a4c4ba 60ft 40002443632039cc speed 404c5f0226fcc638 bottom true
horizon_gtx share 1.0 1609.344: finish 4041158ad88deace 60ft 40002443632039cc speed 40506aaf8238c047 bottom true
horizon_gtx clearance 0.08 804.672: finish 40351b04b789ad66 60ft 40002417faae2e0b speed 404c85efc9f31e39 bottom true
horizon_gtx clearance 0.08 1609.344: finish 4041040416c340d8 60ft 40002417faae2e0b speed 405095fb72fc00f9 bottom true
horizon_gtx clearance 0.1 804.672: finish 403520aceac50e5e 60ft 4000242daedf0b61 speed 404c72e458ec5584 bottom true
horizon_gtx clearance 0.1 1609.344: finish 40410cd22a654af8 60ft 4000242daedf0b61 speed 4050805ac2aaadaf bottom true
horizon_gtx clearance 0.16 804.672: finish 4035318c79ec5365 60ft 4000246ecbd37e78 speed 404c39a36c1e8fe9 bottom false
horizon_gtx clearance 0.16 1609.344: finish 404126dbd61a7040 60ft 4000246ecbd37e78 speed 40503f85e5f95827 bottom false
horizon_gtx clearance 0.18 804.672: finish 403537326237df4a 60ft 4000248480458f12 speed 404c25db022dc53e bottom false
horizon_gtx clearance 0.18 1609.344: finish 40412f72f240d839 60ft 4000248480458f12 speed 405029ffb55584fd bottom false
horizon_gtx hard 804.672: finish 4035329e5c36218c 60ft 40006b2e3283db76 speed 404c5e95056a1907 bottom false
horizon_gtx hard 1609.344: finish 40411bca3d47717d 60ft 40006b2e3283db76 speed 40506a8dcdf9e377 bottom false
horizon_gtx soft low 804.672: finish 40351b04b789ad66 60ft 40002417faae2e0b speed 404c85efc9f31e39 bottom true
horizon_gtx soft low 1609.344: finish 4041040416c340d8 60ft 40002417faae2e0b speed 405095fb72fc00f9 bottom true
horizon_gtx best 804.672: 40c7700000000000 40a7825f330f406a 3fb47ae147ae147b
horizon_gtx best 1609.344: 40c7700000000000 40a7825f330f406a 3fb47ae147ae147b
vanguard_v8 factory 40e62b0000000000 40b1940000000000 3fbeb851eb851eb8 freq 3ff99d024958dceb zeta 3fdfe72ee98e23ce q 3fe3cb7da612ee3b
vanguard_v8 share 0.0: 40e62b0000000000 40b1940000000000 3fbeb851eb851eb8 effect 3ff0000000000000 3fe0000000000000 3ff0000000000000 3f72210715b0e35a 3faeb851eb851eb8
vanguard_v8 share 0.1: 40e5792716b6abaa 40b1aec23cf07c77 3fbeb851eb851eb8 effect 3ff028f5c28f5aff 3fe0000000000000 3ff0000000000000 3f7293d89268fe8a 3faeb851eb851eb8
vanguard_v8 share 0.3: 40e41ee1f8b36624 40b1e5eedf3c2093 3fbeb851eb851eb8 effect 3ff07ae147ae1494 3fe0000000000000 3ff0000000000000 3f7387ba2f010982 3faeb851eb851eb8
vanguard_v8 share 0.3 804.672: finish 4034f7f35cbbbc48 60ft 40041df3f40719b2 speed 404e770bbbcf550b bottom false
vanguard_v8 share 0.3 1609.344: finish 40407586f679ec29 60ft 40041df3f40719b2 speed 4052251c9afb67c7 bottom false
vanguard_v8 share 0.5: 40e2c52e1744e136 40b2219750d35723 3fbeb851eb851eb8 effect 3ff0cccccccccbeb 3fe0000000000000 3ff0000000000000 3f749ae869414bb3 3faeb851eb851eb8
vanguard_v8 share 0.7: 40e155d633fb44c0 40b266d62ac6dcbb 3fbeb851eb851eb8 effect 3ff11eb851eb853b 3fe0000000000000 3ff0000000000000 3f75ea98e1bd9e9b 3faeb851eb851eb8
vanguard_v8 share 0.9: 40df1e6ddad2db7b 40b2c699a0d9fe17 3fbeb851eb851eb8 effect 3ff170a3d70a3dd9 3fe0000000000000 3ff0000000000000 3f77db37f1ae69fd 3faeb851eb851eb8
vanguard_v8 share 1.0: 40db0849fd705902 40b3464392fbd8e5 3fbeb851eb851eb8 effect 3ff199999999999a 3fe0000000000000 3ff0000000000000 3f7ab6b2db6d6793 3faeb851eb851eb8
vanguard_v8 share 1.0 804.672: finish 4034bdc3cc2c388d 60ft 4003578fea672739 speed 404e7cc7d01b6af5 bottom false
vanguard_v8 share 1.0 1609.344: finish 40405799c3eb2c53 60ft 4003578fea672739 speed 405226a9f4ae53a3 bottom false
vanguard_v8 clearance 0.08 804.672: finish 4035c3298c1a9eb7 60ft 40069b4012d3a660 speed 404e74d9c44a5c6b bottom true
vanguard_v8 clearance 0.08 1609.344: finish 4040d575f1aefb67 60ft 40069b4012d3a660 speed 40524587ef9ab10e bottom true
vanguard_v8 clearance 0.1 804.672: finish 40351c888e5604b1 60ft 40048e75b1c95fb6 speed 404e820b10eeff1c bottom false
vanguard_v8 clearance 0.1 1609.344: finish 4040837b50e0554d 60ft 40048e75b1c95fb6 speed 4052380413d3852a bottom false
vanguard_v8 clearance 0.16 804.672: finish 403511fa845fea5e 60ft 40044c5f4ac16330 speed 404e50ff03869872 bottom false
vanguard_v8 clearance 0.16 1609.344: finish 40408d25f2350d84 60ft 40044c5f4ac16330 speed 4051fc14b3bf65c9 bottom false
vanguard_v8 clearance 0.18 804.672: finish 40350eace098797c 60ft 40043633fff16791 speed 404e4043909759b6 bottom false
vanguard_v8 clearance 0.18 1609.344: finish 404090793b8c2f16 60ft 40043633fff16791 speed 4051e867c0788571 bottom false
vanguard_v8 hard 804.672: finish 4035ab8c75c3b4ab 60ft 4005c83a405bfe29 speed 404e557b022a83ab bottom false
vanguard_v8 hard 1609.344: finish 4040d37539b7dabb 60ft 4005c83a405bfe29 speed 40521d87b1699918 bottom false
vanguard_v8 soft low 804.672: finish 40357accaa792d0d 60ft 400573eaf253d067 speed 404e80bfe43fac82 bottom true
vanguard_v8 soft low 1609.344: finish 4040afcb6a75d2ab 60ft 400573eaf253d067 speed 40524805964ffea8 bottom true
vanguard_v8 best 804.672: 40db0849fd705902 40b3464392fbd8e5 3fc70a3d70a3d70a
vanguard_v8 best 1609.344: 40db5da7b8ae7aec 40b3649ab44af9dd 3fb9999999999999
"""
}
