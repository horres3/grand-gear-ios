import GrandGearSim
import XCTest

final class CampaignKotlinTranscriptTests: XCTestCase {
    private let ids = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]
    private let shares: [[Double]] = [
        [0.0, 0.0, 0.0], [0.3, 0.0, 0.0], [0.0, 0.3, 0.0], [0.0, 0.0, 0.3], [0.3, 0.3, 0.3], [0.5, 0.0, 0.5],
        [0.5, 0.5, 0.5], [0.7, 0.5, 0.7], [0.8, 0.5, 1.0], [1.0, 0.5, 1.0], [0.65, 0.5, 0.75],
    ]

    private func hex(_ value: Double) -> String {
        String(value.bitPattern, radix: 16)
    }

    private func box(_ grant: BoxGrant?) -> String {
        switch grant {
        case nil: return "-"
        case let .placed(slot)?: return "placed \(slot)"
        case .queued?: return "Queued"
        case .noSlot?: return "NoSlot"
        case .alreadyToday?: return "AlreadyToday"
        case .alreadyDone?: return "AlreadyDone"
        }
    }

    private func show(_ outcome: CampaignOutcome) -> String {
        switch outcome {
        case let .won(w): return "won \(w.firstWin) \(w.bonus) \(w.prizeCar ?? "-") \(hex(w.marginS)) \(w.unpaid) \(box(w.box))"
        case let .lost(margin): return "lost \(hex(margin))"
        case .locked: return "locked"
        }
    }

    private func ordinal(_ state: StopState) -> String {
        switch state {
        case .locked: return "0"
        case .open: return "1"
        case .won: return "2"
        }
    }

    private func transcript() throws -> [String] {
        let world = try CampaignWorld.load()
        let full = world.full
        var lines: [String] = []
        for race in full.races {
            let plain = race.engine.factory ? race : try race.with(works: [:])
            lines.append("opp \(race.id) \(hex(try ShareBuild.opponentTime(plain, cars: world.cars, tune: world.tune, suspension: world.suspension)))")
        }
        for id in ids {
            for s in shares {
                let car = try world.built(id, s[0], s[1], s[2])
                let half = try XCTUnwrap(try simulate(car, RaceInput(), distanceM: Sim.halfMileM, suspension: world.suspension).timeFinish)
                let mile = try XCTUnwrap(try simulate(car, RaceInput(), distanceM: Sim.mileM, suspension: world.suspension).timeFinish)
                let lights = try world.hand(car, full.races[full.indexOf("docks")], car.shiftLightRpm)
                let ninety = try world.hand(car, full.races[full.indexOf("yard")], car.engine.redlineRpm * 0.9)
                lines.append("car \(id) \(s.map(hex).joined(separator: ",")) \(hex(half)) \(hex(mile)) \(hex(lights)) \(hex(ninety))")
            }
        }
        let c = Campaign(full)
        let economy = Economy(world.economy)
        let t: Int64 = 1_800_000_000_000
        let minute: Int64 = 60_000
        let day: Int64 = 20_000
        let plan: [(Int, Double, Double, String, Int64, Int64)] = [
            (1, 30.0, 40.0, "kaze_sx2", 0, 1), (0, 22.5, 22.32, "kaze_sx2", 1, 2), (0, 21.93, 22.32, "kaze_sx2", 2, 3),
            (0, 21.9, 22.32, "kaze_sx2", 4, 5), (0, 21.8, 22.32, "kaze_sx2", 6, 7), (0, 21.7, 22.32, "kaze_sx2", 8, 9),
            (1, 34.52, 34.74, "kaze_sx2", 10, 11), (0, 21.6, 22.32, "horizon_gtx", 12, 13), (2, 34.0, 34.46, "kaze_sx2", 14, 15),
            (3, 33.9, 34.17, "kaze_sx2", 16, 17), (16, 33.0, 34.0, "horizon_gtx", 18, 19), (16, 33.0, 34.0, "kaze_sx2", 20, 21),
            (17, 33.5, 33.5, "kaze_sx2", 22, 23), (17, 33.4, 33.79, "kaze_sx2", 24, 25), (4, 20.5, 20.77, "horizon_gtx", 26, 27),
            (0, 21.5, 22.32, "kaze_sx2", 40, 41), (0, 21.4, 22.32, "kaze_sx2", 42, 43), (5, 33.1, 33.37, "horizon_gtx", 44, 45),
        ]
        for (n, step) in plan.enumerated() {
            let (i, player, opponent, car, from, to) = step
            let start = t + from * minute
            let now = t + to * minute
            let warn = try c.needsWarning(i, carId: car, nowMs: start)
            let outcome = try? c.finish(i, player, opponent, economy, car, start, now)
            let pay = RacePay.duel(economy, "op-\(n)", outcome, full.races[i], day)
            let states = try (0..<c.size).map { ordinal(try c.state($0)) }.joined()
            lines.append(
                "step \(n) warn \(warn) \(outcome.map(show) ?? "refused") pay \(pay) balance \(economy.balance) states \(states)"
                    + " target \(c.targetStop()) map \(try c.targetMap()) wins \(c.wins) unpaid \(try c.unpaidLeftMs(i, carId: car, nowMs: now))"
                    + " hot \(c.heat.hotLeftMs(car, now))"
            )
            if n % 4 == 2 { c.carArrived() }
        }
        c.heat.accept("kaze_sx2", t + 44 * minute)
        c.heat.tick(t + 30 * minute)
        let save = try CampaignSave.toJson(c.snapshot())
        lines.append("save \(save)")
        let main = Campaign(try full.mainMaps())
        try main.restore(try savedCampaign(save))
        lines.append("main \(try CampaignSave.toJson(main.snapshot())) stop \(main.carStop)")
        return lines
    }

    func testEveryNumberMatchesTheTranscriptOfTheKotlinModel() throws {
        let expected = CampaignKotlinTranscriptTests.kotlin.split(separator: "\n").map(String.init)
        let actual = try transcript()
        XCTAssertEqual(actual.count, expected.count)
        for (a, e) in zip(actual, expected) where a != e {
            XCTFail("\nswift:  \(a)\nkotlin: \(e)")
        }
    }

    private static let kotlin = """
        opp yard 40363d70c834eb63
        opp docks 40415f4b317c2aef
        opp ring 40413b37174806d1
        opp boss 4041158ad88deace
        opp port_pier 4034c4369aeff0df
        opp port_terminal 4040af6917ae9977
        opp port_overpass 4040a4c76cb820ed
        opp port_boss 404082d95238cb09
        opp airfield_taxiway 4040869339c61363
        opp airfield_hangars 4034e89a4c342a7b
        opp airfield_runway 40404ee2d9147b5e
        opp airfield_boss 40403d77cc8bc8ff
        opp salt_camp 40404b73a3b7296c
        opp salt_line 40347c82dc72088c
        opp salt_mirage 404017bf5d4496d9
        opp salt_boss 403fb1820e7f5032
        opp club_dyno 404105582ea8ac6b
        opp club_king 4040f491c80b8b76
        car kaze_sx2 0,0,0 403652199e8dc2ec 4041937ec76c075b 4041669ac7e66dee 40360daf84adf7e4
        car kaze_sx2 3fd3333333333333,0,0 403633584a61182b 404173ca6daf2108 40414700b9fd8301 4035ee6d64a5d0bb
        car kaze_sx2 0,3fd3333333333333,0 40362efc21ed8716 4041857f003043e1 40415ae055a6d8b0 4035f5a5ba196cee
        car kaze_sx2 0,0,3fd3333333333333 403628f107ac334b 40417e162ddd9f51 404151562552a7d4 4035e4b2395185d2
        car kaze_sx2 3fd3333333333333,3fd3333333333333,3fd3333333333333 4035e75b7d7a693c 40415029e7e757fd 404125ba1f039a97 4035ad5dce5e5d1d
        car kaze_sx2 3fe0000000000000,0,3fe0000000000000 4035da49ef970e6d 40413b37174806d1 40410eaa97fabe76 4035957c754f0541
        car kaze_sx2 3fe0000000000000,3fe0000000000000,3fe0000000000000 4035a624478326ed 404124c49c991590 4040fc675a2fa869 40356fb407ca78d7
        car kaze_sx2 3fe6666666666666,3fe0000000000000,3fe6666666666666 4035782dd8aab6d9 404102fc96d85063 4040dacac56935a0 4035425a61154a80
        car kaze_sx2 3fe999999999999a,3fe0000000000000,3ff0000000000000 40354af7a59eeb92 4040e698d33a977e 4040be894b871bfc 4035154d4c111db9
        car kaze_sx2 3ff0000000000000,3fe0000000000000,3ff0000000000000 403534c4c0c67a33 4040d0c6ae4767e6 4040a91b0325d977 4034ffd97d1934d7
        car kaze_sx2 3fe4cccccccccccd,3fe0000000000000,3fe8000000000000 403577ef8f483ee3 404105582ea8ac6b 4040dd09c716f9e1 403541c3e71c0780
        car apex_ultra 0,0,0 403565910783f578 4040c25ffbe6ed5b 40409645611dd6c1 40353fa523e2b421
        car apex_ultra 3fd3333333333333,0,0 403547b10ac3395c 4040a4c76cb820ed 4040772808fb8720 40352127478bed98
        car apex_ultra 0,3fd3333333333333,0 40354d6fc5ce2054 4040b57ec6a38596 40408b3e3bdd2f9a 403529393c21fb82
        car apex_ultra 0,0,3fd3333333333333 40353de726f160d6 4040adb582c31c88 404081684acb794c 40351822c54b90d0
        car apex_ultra 3fd3333333333333,3fd3333333333333,3fd3333333333333 403506eac9b6fad6 404082d95238cb09 404056db354caedd 4034e2634ef6093d
        car apex_ultra 3fe0000000000000,0,3fe0000000000000 4034f1313cdfd7f5 40406e8b45be4de8 40403fdb709f8995 4034ca76b579483f
        car apex_ultra 3fe0000000000000,3fe0000000000000,3fe0000000000000 4034cc332758de7e 40405b3b2f8a5d15 40402f7021d39d16 4034a8933612ae75
        car apex_ultra 3fe6666666666666,3fe0000000000000,3fe6666666666666 4034a0c5998fb81b 40403be3bea795a0 40400f26a9fcf2ba 40347cd4cc6e8e2e
        car apex_ultra 3fe999999999999a,3fe0000000000000,3ff0000000000000 403477f217d8be6a 404022687d529848 403fea3d10bc54a1 403454bbdc7fde65
        car apex_ultra 3ff0000000000000,3fe0000000000000,3ff0000000000000 4034603ada4a39bc 40400d0ad172c722 403fbe045d5be4e6 40343c7bdf93acd6
        car apex_ultra 3fe4cccccccccccd,3fe0000000000000,3fe8000000000000 4034a125c64f1544 40403e4ffbdad64a 404011ca2332b733 40347d648c62d0aa
        car zephyr_37 0,0,0 40353461266bf619 4040af6917ae9977 40407b70ea6bf40f 40353a5284ad9720
        car zephyr_37 3fd3333333333333,0,0 40350659633ed701 4040838173cae16d 40404f9f461bd91d 40350981a03f0413
        car zephyr_37 0,3fd3333333333333,0 4035222d917dc0e7 4040a57a6546d774 4040724d6601f52a 40352a67bef58c29
        car zephyr_37 0,0,3fd3333333333333 403516892569d2c9 4040a0003ec0202c 40406bb6a586e134 40351e919149883f
        car zephyr_37 3fd3333333333333,3fd3333333333333,3fd3333333333333 4034d6bdb1450a73 40406a79906350f7 404036e43b324709 4034de7830307a1c
        car zephyr_37 3fe0000000000000,0,3fe0000000000000 4034b79d2668695d 40404db8b19a168f 4040194936affeed 4034bc8832407507
        car zephyr_37 3fe0000000000000,3fe0000000000000,3fe0000000000000 40349906b8eaa8b2 40403d77cc8bc8ff 40400a1a89889898 4034a24aead207cb
        car zephyr_37 3fe6666666666666,3fe0000000000000,3fe6666666666666 40346a01003f3668 4040185bd7e6e479 403fc98b438b3580 4034724e064e5e39
        car zephyr_37 3fe999999999999a,3fe0000000000000,3ff0000000000000 40343ff962b7e8aa 403ff88f43a05cad 403f90c521941b85 40344982a51c197a
        car zephyr_37 3ff0000000000000,3fe0000000000000,3ff0000000000000 403425376e086e65 403fc373533a052e 403f5b55b6a6981b 40342d323d80d72c
        car zephyr_37 3fe4cccccccccccd,3fe0000000000000,3fe8000000000000 40346bc092396137 40401c6dac021da7 403fd1ce14504276 40347541fde28b49
        car horizon_gtx 0,0,0 4035264b68a4c4ba 4041158ad88deace 4040e646a46b93a5 4034e3a63ea6cd39
        car horizon_gtx 3fd3333333333333,0,0 4034ea6498a11a77 4040e58a54af4883 4040b5beefa68e4a 4034a78bed10ef41
        car horizon_gtx 0,3fd3333333333333,0 4035225f983d8d08 40411139f08d08d2 4040e438e94e7c49 4034e283edf6b6ab
        car horizon_gtx 0,0,3fd3333333333333 4035264b68a4c4ba 4041158ad88deace 4040e646a46b93a5 4034e3a63ea6cd39
        car horizon_gtx 3fd3333333333333,3fd3333333333333,3fd3333333333333 4034e6b454c468b5 4040e1bff7d71531 4040b3c41b5efa50 4034a6888b7bee3c
        car horizon_gtx 3fe0000000000000,0,3fe0000000000000 4034c4369aeff0df 4040c6a7d1e4fd6d 404096a0e71cbdce 4034815b9cf03ac0
        car horizon_gtx 3fe0000000000000,3fe0000000000000,3fe0000000000000 4034be3632b26b05 4040c059c5ff7602 404093964027d4ea 40347fd75860b956
        car horizon_gtx 3fe6666666666666,3fe0000000000000,3fe6666666666666 403498a07b066b23 4040a24535f7313a 404074ea9aabfef5 40345a4d6bbf57d4
        car horizon_gtx 3fe999999999999a,3fe0000000000000,3ff0000000000000 4034861059323892 404093523ba5fe62 404065bb3275c927 403447c58e9188e4
        car horizon_gtx 3ff0000000000000,3fe0000000000000,3ff0000000000000 403460c9092254f0 40407507ade582a8 4040472a8386de07 40342311298ca07e
        car horizon_gtx 3fe4cccccccccccd,3fe0000000000000,3fe8000000000000 4034a1a96432a6e1 4040a99d15f9a864 40407c62c4288bb1 403463473bb605df
        car vanguard_v8 0,0,0 403518cd7e18147c 4040869339c61363 40405e37ad1940b6 40351049f4c9b37b
        car vanguard_v8 3fd3333333333333,0,0 4034ee85a440687c 40405bd66ac8d449 40403335a3964a36 4034e45aa0dcb0db
        car vanguard_v8 0,3fd3333333333333,0 403504261c80ae60 40407bec42031336 4040546b45b920c7 4034fc51495129f7
        car vanguard_v8 0,0,3fd3333333333333 4034f7f35cbbbc48 40407586f679ec29 40404d2eb618c969 4034efbc8962c3d4
        car vanguard_v8 3fd3333333333333,3fd3333333333333,3fd3333333333333 4034b581e68822cb 40403e3854cc6a67 40401678a7f300f7 4034acd970c4ddc0
        car vanguard_v8 3fe0000000000000,0,3fe0000000000000 40349787e364a473 4040211f56104c1e 403ff0ab6db27cb2 40348d6929f77587
        car vanguard_v8 3fe0000000000000,3fe0000000000000,3fe0000000000000 403478665d55ef76 40401159f03ff204 403fd346efbe2983 4034710893f4f051
        car vanguard_v8 3fe6666666666666,3fe0000000000000,3fe6666666666666 4034473903f4d018 403fd6004f0f5bdb 403f85bda5c4c645 40343f40160ac86c
        car vanguard_v8 3fe999999999999a,3fe0000000000000,3ff0000000000000 40341e08a1e56b64 403f9f7f9c248a95 403f4da730d9ff02 40341746b0f85ab5
        car vanguard_v8 3ff0000000000000,3fe0000000000000,3ff0000000000000 403400264d173994 403f68e99263cc96 403f141aa02eaffd 4033f786ae64aff6
        car vanguard_v8 3fe4cccccccccccd,3fe0000000000000,3fe8000000000000 40344a63508b7bc7 403fdf647317a315 403f8f3231eb9d76 40344337136b06a9
        step 0 warn false locked pay 0 balance 1000 states 100000000000000000 target 0 map 0 wins 0 unpaid 0 hot 0
        step 1 warn false lost bfc70a3d70a3d700 pay 0 balance 1000 states 100000000000000000 target 0 map 0 wins 0 unpaid 0 hot 0
        step 2 warn false won true 300 - 3fd8f5c28f5c2900 false - pay 450 balance 1750 states 210000000000000000 target 1 map 0 wins 1 unpaid 0 hot 0
        step 3 warn false won false 0 - 3fdae147ae147b00 false - pay 100 balance 1850 states 210000000000000000 target 1 map 0 wins 1 unpaid 0 hot 300000
        step 4 warn true won false 0 - 3fe0a3d70a3d70a0 false - pay 100 balance 1950 states 210000000000000000 target 1 map 0 wins 1 unpaid 900000 hot 0
        step 5 warn false won false 0 - 3fe3d70a3d70a3e0 true - pay 0 balance 1950 states 210000000000000000 target 1 map 0 wins 1 unpaid 780000 hot 0
        step 6 warn false won true 500 - 3fcc28f5c28f5c00 false - pay 450 balance 2900 states 221000000000000000 target 2 map 0 wins 2 unpaid 660000 hot 0
        step 7 warn false won false 0 - 3fe70a3d70a3d700 false - pay 100 balance 3000 states 221000000000000000 target 2 map 0 wins 2 unpaid 0 hot 300000
        step 8 warn false won true 800 - 3fdd70a3d70a3d80 false - pay 450 balance 4250 states 222100000000000000 target 3 map 0 wins 3 unpaid 420000 hot 0
        step 9 warn false won true 2000 horizon_gtx 3fd147ae147ae180 false placed 0 pay 450 balance 6700 states 222210000000000010 target 4 map 2 wins 4 unpaid 300000 hot 0
        step 10 warn false refused pay 0 balance 6700 states 222210000000000010 target 4 map 2 wins 4 unpaid 0 hot 0
        step 11 warn false won true 800 - 3ff0000000000000 false - pay 450 balance 7950 states 222210000000000021 target 4 map 2 wins 5 unpaid 60000 hot 0
        step 12 warn false lost 0 pay 0 balance 7950 states 222210000000000021 target 4 map 2 wins 5 unpaid 0 hot 0
        step 13 warn false won true 1200 - 3fd8f5c28f5c2900 false - pay 450 balance 9600 states 222210000000000022 target 4 map 2 wins 6 unpaid 0 hot 0
        step 14 warn false won true 700 - 3fd147ae147ae140 false - pay 450 balance 10750 states 222221000000000022 target 5 map 2 wins 7 unpaid 0 hot 0
        step 15 warn false won false 0 - 3fea3d70a3d70a40 false - pay 100 balance 10850 states 222221000000000022 target 5 map 2 wins 7 unpaid 0 hot 300000
        step 16 warn true won false 0 - 3fed70a3d70a3d80 false - pay 100 balance 10950 states 222221000000000022 target 5 map 2 wins 7 unpaid 900000 hot 0
        step 17 warn false won true 800 - 3fd147ae147ae100 false - pay 450 balance 12200 states 222222100000000022 target 6 map 2 wins 8 unpaid 0 hot 0
        save {"won":["yard","docks","ring","boss","port_pier","port_terminal","club_dyno","club_king"],"best":{"boss":33.9,"club_dyno":33.0,"club_king":33.4,"docks":34.52,"port_pier":20.5,"port_terminal":33.1,"ring":34.0,"yard":21.4},"carStop":5,"heat":{"horizon_gtx":{"hotUntil":1800001080000,"coolUntil":0,"warned":false},"kaze_sx2":{"hotUntil":0,"coolUntil":1800002700000,"warned":false}}}
        main {"won":["yard","docks","ring","boss","port_pier","port_terminal","club_dyno","club_king"],"best":{"boss":33.9,"club_dyno":33.0,"club_king":33.4,"docks":34.52,"port_pier":20.5,"port_terminal":33.1,"ring":34.0,"yard":21.4},"carStop":5,"heat":{"horizon_gtx":{"hotUntil":1800001080000,"coolUntil":0,"warned":false},"kaze_sx2":{"hotUntil":0,"coolUntil":1800002700000,"warned":false}}} stop 5
        """
}
