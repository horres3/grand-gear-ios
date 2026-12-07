import GrandGearSim
import XCTest

final class DynoKotlinTranscriptTests: XCTestCase {
    private let ids = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]

    private func hex(_ value: Double) -> String {
        String(value.bitPattern, radix: 16)
    }

    private func mix(_ hash: Int64, _ value: Double) -> Int64 {
        hash &* 31 &+ Int64(bitPattern: value.bitPattern)
    }

    private func show(_ tag: String, _ run: DynoRun) -> [String] {
        var h: Int64 = 0
        for p in run.points {
            h = mix(h, p.t)
            h = mix(h, p.rpm)
            h = mix(h, p.speedKmh)
            h = h &* 31 &+ Int64(p.gear)
            h = mix(h, p.torqueNm)
            h = mix(h, p.powerKw)
            h = mix(h, p.forceN)
        }
        var lines = [
            "\(tag): points \(run.points.count) hash \(String(UInt64(bitPattern: h), radix: 16)) time \(hex(run.time)) rpm \(hex(run.rpm)) "
                + "speed \(hex(run.speedKmh)) gear \(run.gear) finished \(run.finished) aborted \(run.aborted)",
            "\(tag) shifts: " + run.shifts.map { "\($0.from):\(hex($0.rpm)):\(hex($0.speedKmh))" }.joined(separator: ","),
        ]
        if let last = run.points.last {
            lines.append(
                "\(tag) last: \(hex(last.t)) \(hex(last.rpm)) \(hex(last.speedKmh)) \(last.gear) "
                    + "\(hex(last.torqueNm)) \(hex(last.powerKw)) \(hex(last.forceN))"
            )
        }
        return lines
    }

    private func transcript() throws -> [String] {
        var lines: [String] = []
        for id in ids {
            let car = try SharedData.car(id)
            let t = Dyno.peakTorque(car)
            let p = Dyno.peakPower(car)
            lines.append("\(id) peaks: \(hex(t.value)) \(hex(t.rpm)) \(hex(p.value)) \(hex(p.rpm))")
            let gears = car.transmission.gearRatios.count
            lines.append("\(id) best: " + (try (0..<gears - 1).map { hex(try Dyno.bestShiftRpm(car, gear: $0)) }).joined(separator: ","))
            let probes = [1500.0, 3333.3, 5000.0, car.engine.redlineRpm]
            lines.append(
                "\(id) curves: " + (0..<gears).map { g in
                    probes.map { hex(Dyno.forceN(car, gear: g, rpm: $0)) + "~" + hex(Dyno.speedKmh(car, gear: g, rpm: $0)) }.joined(separator: "/")
                }.joined(separator: ",")
            )
            let manual = DynoRun(car)
            while !manual.finished { manual.step(throttle: 1.0, shift: manual.rpm >= 6000.0 ? 1 : 0) }
            lines += show("\(id) manual", manual)
            let auto = DynoRun(car, auto: true)
            while !auto.finished { auto.step(throttle: 1.0, shift: 0) }
            lines += show("\(id) auto", auto)
            let lazy = DynoRun(car)
            var i = 0
            while !lazy.finished && i < 3000 {
                lazy.step(throttle: i % 600 < 400 ? 1.0 : 0.3, shift: i % 700 == 699 ? 1 : 0)
                i += 1
            }
            lines += show("\(id) lazy", lazy)
        }
        let stuck = DynoRun(try SharedData.car("kaze_sx2"))
        while !stuck.finished { stuck.step(throttle: 1.0, shift: 0) }
        lines += show("kaze stuck", stuck)
        return lines
    }

    func testEveryNumberMatchesTheTranscriptOfTheKotlinModel() throws {
        let expected = kotlinTranscript.split(separator: "\n").map(String.init)
        let actual = try transcript()
        XCTAssertEqual(actual.count, expected.count)
        for (ours, theirs) in zip(actual, expected) { XCTAssertEqual(ours, theirs) }
    }

    private let kotlinTranscript = """
kaze_sx2 peaks: 4076000000000000 40af400000000000 40666608eff2f597 40b6da0000000000
kaze_sx2 best: 40bc200000000000,40bbd00000000000,40ba680000000000,40ba7c0000000000
kaze_sx2 curves: 40b78d8570e6f2e9~402905ae73c31557/40ca87d1aeb5fbf4~403bcd5a48264cad/40cacd2dea67e848~4044da116077e71e/40c24613ab756431~404e06d157b6e667,40aafa7188f42fe9~4035d8577e808582/40be639bc51d3a7f~404845a6a456bc7c/40beb30e6fb4c3c3~40523448e96b19ec/40b4ee7291fb3fa8~405a36cf649a39ce,40a28d8aa53fc00a~403fc3fbb46d61d7/40b4e603c0e47425~4051a5b928ce5431/40b51ca698bb4d49~405a78a7165b26de/40acc9fa732df508~40630f309f74d44d,409c5e4bc6a7ef9f~4044c65128affbe5/40aff473577b1119~4057152e9ac00ddf/40b023fef9db22d2~40614fee4c92a73f/40a6028a3d70a3d8~4068edfafd9ffb12,409588152977c88f~404b5f015bb84e3c/40a840f643ad8923~405e697bcce619b1/40a8805eb399f5e1~4066cf2bcc6eebdd/40a0b49da9003eeb~40706c3403d4fbbd
kaze_sx2 manual: points 684 hash 60a6a525204010ab time 4037644444444383 rpm 40bc200000000000 speed 40706ce1a163f12c gear 4 finished true aborted false
kaze_sx2 manual shifts: 1:40b77ae8a48865c6:40492cd1d2d295f6,2:40b776265930c0df:4055e756ad7d144c,3:40b77252f00ec8cb:405fcdcf91ab37cf,4:40b77011e8d8014d:4064c8fa8a108805
kaze_sx2 manual last: 4037644444444383 40bc200000000000 40706ce1a163f12c 4 406c200000000000 406534ac0f19860b 40a0b49da9003eeb
kaze_sx2 auto: points 682 hash 26292e204b31eb2e time 40373999999998db rpm 40bc200000000000 speed 40706c6142bb0461 gear 4 finished true aborted false
kaze_sx2 auto shifts: 1:40bb55e1ed45bd9a:404d45c1bcbf51c9,2:40bb4ebfa59ded4d:40597b704c59e593,3:40bb4bf1c4bc7df1:4062823fa158a810,4:40bb4938a637b493:406831c0fdd26ff8
kaze_sx2 auto last: 40373999999998db 40bc200000000000 40706c6142bb0461 4 406c200000000000 406534ac0f19860b 40a0b49da9003eeb
kaze_sx2 lazy: points 485 hash 8757d9eeefb36690 time 4038ffffffffff25 rpm 40b4cfb229ae9067 speed 40684e3fa8c20c56 gear 4 finished false aborted false
kaze_sx2 lazy shifts: 1:40bc200000000000:404e0daf833dd9c9,2:40bc200000000000:405a3d02222487ae,3:40bc200000000000:4063108af8541978,4:40bb19f09c6770a6:406807dda8e392c2
kaze_sx2 lazy last: 40374ccccccccc0d 40bb15091a6e4a92 40680158cac9b9bd 3 406dcb24a282bbe3 4065a180a8483acc 40a750cfbf755960
apex_ultra peaks: 407b900000000000 40ac200000000000 406e1edbeab7b8e6 40b6ee0000000000
apex_ultra best: 40ba900000000000,40ba900000000000,40ba680000000000,40ba900000000000,40ba2c0000000000
apex_ultra curves: 40b8e92d2caff6d3~402e2f392725b83e/40cd1004e3a81b79~4040c4dbdf76a858/40cc46f5024b33db~4049275a4b4a1989/40c58b655714b9cc~40511ac2851de867,40aeb93d66cf41f2~403879459b90892e/40c1ec0b4f50db39~404b3157f70fed9f/40c1700e17c1bda5~4054650f56f87252/40ba925e9e1b0898~405bbca438d701de,40a5efa5dfa43fe7~4041238ca9b67ff8/40b9979251cd7e79~40530b0196fcb8a3/40b8e684f0068dba~405c90951adad549/40b2f8c6cf41f213~40636c8e59f0f76e,40a1148a454de7eb~404602eca73af841/40b3ed4873f53ca5~405874f6eb7940a3/40b3636c86056820~406257c53606798c/40ad8b50092ccf6d~4068f23f6831c405,409a09751eb851ec~404ce105564945b7/40ae605897ca2120~40600b3156e2ff65/40ad8e31eb851eb9~406810d9c7e7ba18/40a684b851eb851e~40705d60e418744d,4094a5b532378ab1~4052356cedc4f565/40a816a47652356a~40643b4f54105ecb/40a76ffe1d53cdde~406e590ae19d98fd/40a1db6c471b4785~4074a2f2eb56afb6
apex_ultra manual: points 962 hash c93f01a323a7052f time 40406ddddddddd32 rpm 40ba900000000000 speed 4074a37df2c37b43 gear 5 finished true aborted false
apex_ultra manual shifts: 1:40b7789a30f6ab0a:404e55b83791e534,2:40b778f2925e5b56:40588c0b8dd3d048,3:40b77406f6f02181:406129fc2dcbb51c,4:40b772b55614dbe3:4066083a2d3d3122,5:40b77197825d0f4a:406ce51b35285d62
apex_ultra manual last: 40406ddddddddd32 40ba900000000000 4074a37df2c37b43 5 4074000000000000 406c7bd892b3aa92 40a1db6c471b4785
apex_ultra auto: points 946 hash 67402c979b5d2204 time 40401bbbbbbbbb15 rpm 40ba900000000000 speed 4074a3102a3f94c1 gear 5 finished true aborted false
apex_ultra auto shifts: 1:40b9d257699db3f0:4050aca8bcc22e28,2:40b9caad02921276:405af6e1f99ab8f7,3:40b9c5a6408f9dd7:4062dba7badc9bf8,4:40b9c4b4d466c2fe:406835c007d904b1,5:40b9c58022e3fe4b:406fc31c3b591599
apex_ultra auto last: 40401bbbbbbbbb15 40ba900000000000 4074a3102a3f94c1 5 4074000000000000 406c7bd892b3aa92 40a1db6c471b4785
apex_ultra lazy: points 485 hash d41ba60f82938b1e time 4038ffffffffff25 rpm 40b47daf95b6d805 speed 4069400c4c700fe6 gear 4 finished false aborted false
apex_ultra lazy shifts: 1:40ba900000000000:405121e80f0d89a2,2:40ba900000000000:405bc08b821f047a,3:40ba900000000000:40636db089ac11e8,4:40ba84cce4ba90e2:4068ea0a6b5cf674
apex_ultra lazy last: 40374ccccccccc0d 40ba7fdfaf3e89a6 4068e31a48620661 3 407415806bac9dcd 406c891a65d4b436 40adab1337defc94
zephyr_37 peaks: 4076b00000000000 40b4500000000000 406ef88ac70a69b4 40bb580000000000
zephyr_37 best: 40bd4c0000000000,40bd4c0000000000,40bd4c0000000000,40bd4c0000000000,40bd4c0000000000
zephyr_37 curves: 40c04c27a618b5c6~402d4da9feef44a4/40c5d86fb0c50e7e~4040478ca9780c73/40c8f762ddc3cfa7~40486b62ff1cb934/40c57fb1944c2bb4~4052508a3f558ae7,40b3f7464ce689ac~4037eb58a424767c/40bac34017d9cbda~404a93a667f0b4b5/40be9609a6d38c17~4053eec9de1e62bd/40ba56884fa7f186~405de62ecd2d941c,40abe777d76d60cc~40411d5c1d2bbeb6/40b2b39ee89206be~40530420ff562906/40b55f97b55939cc~405c8644309e3dd9/40b267a6317e9c70~406564b32476ae63,40a5d6bb45220e6e~4045de3673d32fb3/40ad45ec707312be~40584c2c943346bf/40b0ba432f81933a~4062392d6085526b/40accf01ee42b670~406b55c410c7fba1,40a12eaff11aff12~404bcb540e9b0283/40a70815aba87c52~405ee1d7613a0116/40aa526a1fa6a1fb~40672970b6d68218/40a6aa860d0860d1~40715f148920e192,409b491d8a23b3c6~405180af73986ca0/40a2497dc01ac504~4063727d4fed1218/40a4e64d181b58ad~406d2bcf15fe0a60/40a1ff342a178c5d~4075e0db507e87c9
zephyr_37 manual: points 1183 hash 5b40325c393b94b6 time 40440fffffffff1a rpm 40bd4c0000000000 speed 4075e13208c7abf8 gear 5 finished true aborted false
zephyr_37 manual shifts: 1:40b773e7646c2e77:404d6ca38c6be876,2:40b7745352a053d8:4057f8a4d5e5bfa7,3:40b773b71ea05723:4061234971a03e56,4:40b77120b08de17a:4065e1d06805a2e6,5:40b7702f65fa41ca:406bcd91e2fb6237
zephyr_37 manual last: 40440fffffffff1a 40bd4c0000000000 4075e13208c7abf8 5 4073600000000000 406e6f26580a8e9b 40a1ff342a178c5d
zephyr_37 auto: points 1084 hash 8d1eec2f26a6e71e time 4042733333333267 rpm 40bd4c0000000000 speed 4075e14c979f6b37 gear 5 finished true aborted false
zephyr_37 auto shifts: 1:40bc7da23ce0660d:4051db5a40128ad6,2:40bc6d9314a61cb6:405d0b415dec849b,3:40bc6ba70fb48a5f:4064c3cbd4d97cff,4:40bc6c404c202fc8:406a875102cb225e,5:40bc6b0c4d342d36:4070da9d716edc23
zephyr_37 auto last: 4042733333333267 40bd4c0000000000 4075e14c979f6b37 5 4073600000000000 406e6f26580a8e9b 40a1ff342a178c5d
zephyr_37 lazy: points 485 hash a5e64ce59c434ee1 time 4038ffffffffff25 rpm 40b65e9332ef80e8 speed 406a877219c29454 gear 4 finished false aborted false
zephyr_37 lazy shifts: 1:40bd4c0000000000:40525ad506920473,2:40bd4c0000000000:405ded67484fea7d,3:40bd1d189ccc830f:40654547be68e8db,4:40bc24262dc98984:406a44125adb9afe
zephyr_37 lazy last: 40374ccccccccc0d 40bc1f1e72625d90 406a3d087e6a5a9c 3 40746d96e549a812 406ecd11efbc6447 40ae5fdbf3368d2b
horizon_gtx peaks: 4076100000000000 40b1300000000000 4069d14f5271e187 40ba360000000000
horizon_gtx best: 40bf400000000000,40be820000000000,40bd2e0000000000,40bd880000000000,40bce80000000000
horizon_gtx curves: 40baca84252bd3c3~402700ee0819f1aa/40cb5df3c127e31e~40398f309e25a1ff/40ce3f7c6c083126~40432b7106c04963/40c3e093977318fc~404eabe80acd4237,40b08572bc6a7ef9~4032a6c6343c8531/40c0e05e20494ba4~4044b9406c445ed9/40c2a72ef5c28f5b~404f15f501ba3352/40b883f49374bc6b~4058de5d9afb5c40,40a797823645a1cb~403a1f8482e518bd/40b81956ae1a8fce~404d068036675b0f/40baa2ccd1eb851e~4055c4ee6d143f49/40b180ecfef9db22~40616a58574365d4,40a25e92a9930be1~4040c662a72d10c3/40b2c3a9bd7f7ce3~4052a37dd8022cb7/40b4bd5b43958107~405bf54f16a07147/40ab4202eb1c432e~40665dd8dee6c105,409c008e66666665~4046023bccffbbe3/40ac9aa836b8f9b1~405874326b466feb/40af9d87ffffffff~40625731d57fc73d/40a4c69b33333333~406d584fbbffa52d,409634aa4467381d~404bc0f5dcbd7c43/40a6aeddf831eade~405ed6524dd09776/40a9122b978d4fde~406720cce29de78d/40a079a79e1b089a~407280a3e87e52d7
horizon_gtx manual: points 966 hash 5d3ea0aa2427fc3c time 40406fffffffff54 rpm 40bf400000000000 speed 407280c7d1c10067 gear 5 finished true aborted false
horizon_gtx manual shifts: 1:40b780085f750817:40472b61dcdf5ed4,2:40b776df192b903c:4052b5e45cd4f3dc,3:40b7745d8ffba7d4:405a2ba584fb0d18,4:40b771be83158de9:4060ca86b7b9c131,5:40b7718f473ed167:406605ef7b1c7ce9
horizon_gtx manual last: 40406fffffffff54 40bf400000000000 407280c7d1c10067 5 406cc00000000000 406815e630c155e1 40a079a79e1b089a
horizon_gtx auto: points 939 hash 517c1cd723710f5d time 403ff5555555540b rpm 40bf400000000000 speed 407280d6b08651b3 gear 5 finished true aborted false
horizon_gtx auto shifts: 1:40be5c073c303ef7:404de00ab73a999f,2:40be528eef2e2f26:405828993f0c23d2,3:40be549534f5ae4a:4060e9da1629d1b9,4:40be50451875d226:4065b46b4aa3ecbc,5:40be5150f50cd82a:406c79d80b6742d8
horizon_gtx auto last: 403ff5555555540b 40bf400000000000 407280d6b08651b3 5 406cc00000000000 406815e630c155e1 40a079a79e1b089a
horizon_gtx lazy: points 485 hash d376ef9c26796918 time 4038ffffffffff25 rpm 40b7f501194b71e7 speed 40667f7af74c2419 gear 4 finished false aborted false
horizon_gtx lazy shifts: 1:40bf400000000000:404eb55df9fe7e83,2:40bf400000000000:4058e074c2320b4e,3:40bf400000000000:40616aaccd888cdb,4:40bf11d9ab1bc340:40663ee267611cfb
horizon_gtx lazy last: 40374ccccccccc0d 40bf0c10eaeec6a3 406638ad2b692ec2 3 406d131821b52895 4068330862508be9 40ab90cb035d419c
vanguard_v8 peaks: 407f400000000000 40adb00000000000 40725cdeabb14fc8 40ba2c0000000000
vanguard_v8 best: 40bb580000000000,40bb580000000000,40bb580000000000,40bb580000000000,40bb580000000000
vanguard_v8 curves: 40c964bdac37dac2~402c029902dfd2cf/40d180db320ca53e~403f1f404863f44b/40d1c684c55a4c56~4047577f82652fac/40cd056b0df6b0df~405056d941ad3af9,40be22d3c8253c81~40379a2832de41f5/40c4c5b4d9f596b5~404a3970cfdde9e7/40c518610c1a10c1~4053ab217fb936f7/40c1387904a7904a~405b892ee6034cf3,40b40cf904a7904a~4041bca9b4ca488f/40bba426b5ec06c3~4053b5216cb0bb46/40bc12296cea96ce~405d8fc582a678ef/40b6ea4129e4129d~4064b170a84154a7,40ad89253c8253c9~404814f710851dd4/40b45bc6aac7e653~405ac1e4892a3a9f/40b4accd43f4d43f~406411788dc44387/40b0e0a7904a7905~406c18759345f822,40a80345d1745d17~404d9ee835997e4b/40b08d375f238f8c~406074af1c0954b1/40b0cf1745d1745d~4068af16d7553e94/40ab71745d1745d1~4071475cc9eedf01,40a3ee3c8253c824~4051d8042ca05241/40ab79c76fd9c034~4063d385ddec660b/40abe72183421833~406dbd5c4a608915/40a6c72094f2094d~4074d15a34105ff6
vanguard_v8 manual: points 979 hash 5fb2baa040626d06 time 4040c11111111060 rpm 40bb580000000000 speed 4074d167b1503cac gear 5 finished true aborted false
vanguard_v8 manual shifts: 1:40b7820154c25d0c:404c346c78112234,2:40b7707e3b27a7d0:4057a4514d8655bf,3:40b7709129797e97:4061c075515d4624,4:40b771baeee96a24:40681943d8ef4d89,5:40b7716ea5492b63:406da2c83c1381ce
vanguard_v8 manual last: 4040c11111111060 40bb580000000000 4074d167b1503cac 5 4079000000000000 40725371ed71b636 40a6c72094f2094d
vanguard_v8 auto: points 946 hash 3cc6e442d676be14 time 4040311111111069 rpm 40bb580000000000 speed 4074d1b59f87902c gear 5 finished true aborted false
vanguard_v8 auto shifts: 1:40ba9ab8af9f7e54:404fe529dc9dc0ea,2:40ba8b6af924a637:405ac3ee77d96e04,3:40ba86399a61c82c:406415be60efe6eb,4:40ba8717b6f1978c:406b441927fcfb31,5:40ba86d17975c384:4070c41dbdc38bf0
vanguard_v8 auto last: 4040311111111069 40bb580000000000 4074d1b59f87902c 5 4079000000000000 40725371ed71b636 40a6c72094f2094d
vanguard_v8 lazy: points 482 hash e154af106e96382e time 4038ffffffffff25 rpm 40b4bbc8039c4575 speed 406a348b875c274b gear 4 finished false aborted false
vanguard_v8 lazy shifts: 1:40bb580000000000:405057c74737614d,2:40bb580000000000:405b8a5055ab0366,3:40bb43337040cd29:4064a4ab3f861edd,4:40b92b69d0d27d73:4069def82d3baa9f
vanguard_v8 lazy last: 40374ccccccccc0d 40b926bd8e068e31 4069d7c4b2dceb2a 3 407b1101f4c78e3f 40723ff9c8a004f5 40b245c9ef36ffef
kaze stuck: points 2700 hash 47f24b499b660fea time 40568000000004dd rpm 40bc200000000000 speed 404e0daf833dd9c9 gear 0 finished true aborted true
kaze stuck shifts: 
kaze stuck last: 40567ddddddde2b9 40bc200000000000 404e0daf833dd9c9 0 406c200000000000 406534ac0f19860b 40c24613ab756431
"""
}
