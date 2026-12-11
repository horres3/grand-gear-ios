@testable import GrandGear
import Combine
import GrandGearSim
import XCTest

final class CampaignScreenTests: XCTestCase {
    private func data(_ language: String = "en") throws -> GameData {
        try GameData.load(preferredLanguages: [language])
    }

    private func rgb(_ color: UIColor) -> [Float] { Array(CampaignLooks.rgba(color).prefix(3)) }

    func testTheAppShowsEveryMapInOrderWithOneStopPerRace() throws {
        let data = try data()
        XCTAssertEqual(data.campaign.maps.map(\.id), ["city", "club", "port", "airfield", "salt"])
        XCTAssertEqual(data.campaign.maps.map(\.side), [false, true, false, false, false])
        XCTAssertEqual(data.look.maps.map(\.id), data.campaign.maps.map(\.id))
        for (m, map) in data.campaign.maps.enumerated() {
            XCTAssertEqual(data.look.maps[m].stops.count, map.raceIds.count, map.id)
            XCTAssertEqual(data.look.maps[m].labels.count, map.raceIds.count, map.id)
        }
        XCTAssertEqual(data.rivals.arts.count, data.campaign.races.count)
    }

    func testEveryRaceAndMapHasItsTextsInBothLanguages() throws {
        for language in ["en", "ru"] {
            let data = try data(language)
            for race in data.campaign.races {
                XCTAssertNotEqual(CampaignTexts.king(data.texts, race.id), "grand_gear_campaign_king_\(race.id)", "\(language) \(race.id)")
                let key = CampaignTexts.challengeKey(race.id)
                XCTAssertNotEqual(data.texts.get(key), key, "\(language) \(race.id)")
            }
            for map in data.campaign.maps {
                XCTAssertNotEqual(CampaignTexts.map(data.texts, map.id), "grand_gear_campaign_map_\(map.id)", "\(language) \(map.id)")
            }
        }
    }

    func testTheStopsLieAlongTheRoadAtTheirPoints() throws {
        let road = try data().look.maps[0].road
        XCTAssertEqual(road.length, 975, accuracy: 3)
        let ends = try data().look.maps[0].stops.map { road.segmentEnd($0) }
        for (expected, end) in zip([Float(100), 334, 567, 915], ends) { XCTAssertEqual(end, expected, accuracy: 3) }
        let second = road.pointAt(ends[1])
        XCTAssertEqual(second.x, 290, accuracy: 0.5)
        XCTAssertEqual(second.y, 260, accuracy: 0.5)
        let boss = road.pointAt(ends[3])
        XCTAssertEqual(boss.x, 680, accuracy: 0.5)
        XCTAssertEqual(boss.y, 450, accuracy: 0.5)
        XCTAssertEqual(road.angleAt(50), 0, accuracy: 0.5)
        XCTAssertGreaterThan(road.angleAt(road.segmentEnd(2) + 100), 45)
        XCTAssertEqual(road.angleAt(road.length - 1), 0, accuracy: 1)
    }

    func testTheCarLeavesTheOldMapAtItsEndAndEntersTheNewOneFromItsStart() throws {
        let data = try data()
        let config = data.campaign
        let look = data.look
        let cityBoss = try config.racesOfMap(0).last ?? -1
        let portFirst = try config.racesOfMap(2)[0]
        let legs = try CampaignRoute.legs(look, config, cityBoss, portFirst)
        XCTAssertEqual(legs.map(\.map), [0, 2])
        XCTAssertEqual(legs[0].from, try CampaignRoute.park(look, config, cityBoss))
        XCTAssertEqual(legs[0].to, look.maps[0].road.length)
        XCTAssertEqual(legs[1].from, 0)
        XCTAssertEqual(legs[1].to, try CampaignRoute.park(look, config, portFirst))
        XCTAssertLessThan(legs[0].seconds, legs[1].seconds)
        let inside = try CampaignRoute.legs(look, config, 1, 2)
        XCTAssertEqual(inside, [DriveLeg(map: 0, from: try CampaignRoute.park(look, config, 1), to: try CampaignRoute.park(look, config, 2), seconds: look.sizes.driveSeconds)])
        XCTAssertTrue(try CampaignRoute.legs(look, config, 5, 5).isEmpty)
        for (m, map) in look.maps.enumerated() {
            var before: Float = 0
            for i in try config.racesOfMap(m) {
                let park = try CampaignRoute.park(look, config, i)
                XCTAssertTrue(park > before && park < map.road.length, "\(map.id) race \(i)")
                before = park
            }
            XCTAssertGreaterThanOrEqual(map.road.length - map.road.segmentEnd(map.stops[map.stops.count - 1]), look.sizes.bossRadius, map.id)
        }
    }

    func testAMapOpensOnItsFirstOpenRaceAndTheDriveEases() {
        XCTAssertEqual(CampaignRoute.pick([.won, .won, .open, .locked]), 2)
        XCTAssertEqual(CampaignRoute.pick([.locked, .locked]), 0)
        XCTAssertEqual(CampaignRoute.pick([.won, .won]), 0)
        XCTAssertEqual(CampaignDrive.ease(0), 0)
        XCTAssertEqual(CampaignDrive.ease(0.5), 0.5, accuracy: 1e-6)
        XCTAssertEqual(CampaignDrive.ease(1), 1, accuracy: 1e-6)
        XCTAssertEqual(CampaignDrive.ease(2), 1, accuracy: 1e-6)
        XCTAssertLessThan(CampaignDrive.ease(0.1), 0.1)
    }

    func testTheKingsOfTheCityKeepTheirColoursAndTheGlassStays() throws {
        let look = try data().look
        guard let kaze = look.sources["kaze_sx2"], let red = look.paints["red"] else { return XCTFail("kaze paints") }
        let body = UIColor(hex: "073625FF")
        for (paint, hex) in [("silver", "818181FF"), ("red", "6C090CFF"), ("black", "111111FF")] {
            let want = rgb(UIColor(hex: hex))
            let got = rgb(CampaignLooks.repaint(body, kaze, look.paints[paint]))
            for c in 0..<3 { XCTAssertEqual(got[c], want[c], accuracy: 0.003, paint) }
        }
        let glass = UIColor(hex: "16231CFF")
        XCTAssertEqual(rgb(CampaignLooks.repaint(glass, kaze, red)), rgb(glass))
        let painted = rgb(CampaignLooks.repaint(UIColor(hex: "0D4F37FF"), kaze, red))
        XCTAssertTrue(painted[0] > painted[1] && painted[0] > painted[2])
    }

    func testEveryRepaintedKingChangesTheBodyAndLeavesTheWheels() throws {
        let data = try data()
        for (i, race) in data.campaign.races.enumerated() where race.paint != CampaignLook.factoryPaint {
            guard let original = data.cars.first(where: { $0.config.id == race.carId })?.art else { return XCTFail(race.id) }
            let art = data.rivals.arts[i]
            let changed = zip(art.body, original.body).filter { rgb($0.color) != rgb($1.color) }.count
            XCTAssertGreaterThan(changed, 0, race.id)
            XCTAssertEqual(art.wheel.map { rgb($0.color) }, original.wheel.map { rgb($0.color) }, race.id)
        }
    }

    func testAMapDrawingFewerStopsThanItHasRacesIsAnError() throws {
        let data = try data()
        let look = try CampaignLooks.parse(try SharedData.text("assets/campaign/campaign.json"))
        XCTAssertNoThrow(try look.only(data.campaign))
        var maps = look.maps
        let first = maps[0]
        maps[0] = MapLook(id: first.id, road: first.road, stops: Array(first.stops.dropLast()), labels: Array(first.labels.dropLast()))
        let short = CampaignLook(sources: look.sources, paints: look.paints, sizes: look.sizes, maps: maps)
        XCTAssertThrowsError(try short.only(data.campaign)) { XCTAssertTrue("\($0)".contains(first.id)) }
    }

    func testABrokenLookIsRefused() throws {
        let text = try SharedData.text("assets/campaign/campaign.json")
        XCTAssertThrowsError(try CampaignLooks.parse(text.replacingOccurrences(of: "\"paint\": \"ruby\"", with: "\"paint\": \"pink\"")))
        XCTAssertThrowsError(try CampaignLooks.parse(text.replacingOccurrences(of: "\"stops\": [0, 1, 2, 3]", with: "\"stops\": [0, 2, 1, 3]")))
        XCTAssertThrowsError(try CampaignLooks.parse(text.replacingOccurrences(of: "\"stops\": [0, 1, 2, 3]", with: "\"stops\": [0, 1, 2, 9]")))
        XCTAssertEqual(try CampaignLooks.parse(text).maps.count, 5)
    }

    func testChipsBarsClockAndCarChoiceFollowAndroid() {
        let wide = ChipRow.fit([150, 220, 150], gap: 8, room: 376)
        XCTAssertEqual(wide.reduce(0, +) + 16, 376, accuracy: 0.01)
        XCTAssertEqual(ChipRow.fit([120, 120], gap: 8, room: 376), [120, 120])
        let russian = TuneBarSpan.span(labelLeft: 858, labelWidths: [40, 99, 116], valueRight: 1210, valueWidth: 60, gap: 10, minX: 958, maxWidth: 190)
        XCTAssertGreaterThanOrEqual(russian.x, 858 + 116 + 10)
        XCTAssertLessThanOrEqual(russian.x + russian.width, 1210 - 60 - 10 + 0.001)
        XCTAssertEqual(TuneBarSpan.span(labelLeft: 858, labelWidths: [30, 70, 90], valueRight: 1210, valueWidth: 48, gap: 10, minX: 958, maxWidth: 190), TuneBarSpan(x: 958, width: 190))
        XCTAssertEqual(TuneBarSpan.span(labelLeft: 858, labelWidths: [300], valueRight: 1210, valueWidth: 60, gap: 10, minX: 958, maxWidth: 190).width, 0)
        XCTAssertEqual(HeatClock.text(900_000), "15:00")
        XCTAssertEqual(HeatClock.text(899_001), "15:00")
        XCTAssertEqual(HeatClock.text(899_000), "14:59")
        XCTAssertEqual(HeatClock.text(192_000), "3:12")
        XCTAssertEqual(HeatClock.text(1), "0:01")
        XCTAssertEqual(HeatClock.text(-5000), "0:00")
        let ids = GameData.carIds
        let start = { (id: String) in id == "kaze_sx2" }
        let two = { (id: String) in id == "kaze_sx2" || id == "horizon_gtx" }
        for i in ids.indices { XCTAssertEqual(CampaignCar.index(ids, i, owns: start, startCar: "kaze_sx2"), 0) }
        XCTAssertEqual(CampaignCar.index(ids, 3, owns: two, startCar: "kaze_sx2"), 3)
        XCTAssertEqual(CampaignCar.index(ids, 4, owns: two, startCar: "kaze_sx2"), 0)
        XCTAssertEqual(CampaignCar.index(ids, -1, owns: two, startCar: "kaze_sx2"), 0)
        XCTAssertFalse(CampaignCar.canSwap(ids, owns: start))
        XCTAssertTrue(CampaignCar.canSwap(ids, owns: two))
    }

    func testOnlyTheBossOfEachMapIsDrivenOnTheManualGearbox() throws {
        let config = try data().campaign
        let manual = config.races.indices.filter { (try? BossRace.manualOnly(config, $0)) == true }
        XCTAssertEqual(manual.map { config.races[$0].id }, ["boss", "port_boss", "airfield_boss", "salt_boss"])
        XCTAssertFalse(try BossRace.manualOnly(config, nil))
        XCTAssertThrowsError(try BossRace.manualOnly(config, config.races.count))
    }

    func testALostLockedOrUnpaidRaceEarnsNothing() {
        XCTAssertTrue(RaceRewards.earned(nil))
        XCTAssertTrue(RaceRewards.earned(.won(CampaignWin(firstWin: false, bonus: 0, prizeCar: nil, marginS: 0.1))))
        XCTAssertFalse(RaceRewards.earned(.lost(marginS: -0.09)))
        XCTAssertFalse(RaceRewards.earned(.locked))
        let unpaid = CampaignOutcome.won(CampaignWin(firstWin: false, bonus: 0, prizeCar: nil, marginS: 0.1, unpaid: true))
        XCTAssertFalse(RaceRewards.earned(unpaid))
        XCTAssertTrue(RaceRewards.unpaid(unpaid))
        XCTAssertFalse(RaceRewards.unpaid(.lost(marginS: -0.09)))
    }

    func testTheRivalOnTheScreenFinishesAtTheOpponentTimeOfTheCard() throws {
        let data = try data()
        for i in data.campaign.races.indices {
            let runner = try RaceRunner(
                car: data.car, distanceM: data.campaign.races[i].distance.meters, autoShift: true, suspension: data.suspension, rival: try data.rivals.opponent(i)
            )
            guard let rival = runner.rival else { return XCTFail("no rival") }
            runner.advance(delta: 0.1, gas: true)
            XCTAssertEqual(rival.time, runner.race.time, data.campaign.races[i].id)
            while !rival.finished { rival.step(throttle: 1.0, shift: 0) }
            XCTAssertEqual(rival.result().timeFinish?.bitPattern, try data.rivals.time(i).bitPattern, data.campaign.races[i].id)
        }
    }

    func testTheGapSaysAheadBehindOrLevel() throws {
        let texts = try data().texts
        XCTAssertEqual(RaceScene.gapText(texts, 3.4), texts.format("grand_gear_campaign_gap_ahead", "3"))
        XCTAssertEqual(RaceScene.gapText(texts, -12.6), texts.format("grand_gear_campaign_gap_behind", "13"))
        XCTAssertEqual(RaceScene.gapText(texts, 0.49), texts.get("grand_gear_campaign_gap_level"))
        XCTAssertNotEqual(RaceScene.gapKey(0.6), RaceScene.gapKey(-0.6))
        XCTAssertEqual(RaceScene.gapKey(0.2), RaceScene.gapKey(-0.3))
    }

    func testTheCabinPutsTheGapOnItsPlateRightOfTheRoadAndTheDiamondOnTheBar() throws {
        let data = try data()
        let texts = data.texts
        let cabin = CabinNode(art: data.cockpit, car: data.car, texts: texts, duel: true, visible: 1560, pixelsPerUnit: 1)
        let marks = try XCTUnwrap(cabin.marks)
        cabin.showRival(share: 0.5, gap: -12.6, started: false, texts: texts)
        XCTAssertTrue(marks.label.isHidden)
        XCTAssertTrue(cabin.gapPlate.isHidden)
        XCTAssertEqual(marks.diamond.position, CGPoint(x: CabinNode.infoW / 2, y: 13))
        cabin.showRival(share: 0.5, gap: -12.6, started: true, texts: texts)
        XCTAssertFalse(marks.label.isHidden)
        XCTAssertEqual(marks.label.text, texts.format("grand_gear_campaign_gap_behind", "13"))
        let left = marks.mark.position.x
        let right = marks.label.position.x + marks.label.frame.width
        XCTAssertEqual(left, CabinNode.gapPlateX + 14, accuracy: 0.001)
        XCTAssertEqual(marks.mark.position.y, -23)
        XCTAssertFalse(cabin.gapPlate.isHidden)
        let plate = cabin.gapPlate.calculateAccumulatedFrame()
        XCTAssertEqual(plate.minX, CabinNode.gapPlateX, accuracy: 1.5)
        XCTAssertEqual(plate.width, DuelMarks.labelGap + marks.label.frame.width + 28, accuracy: 1.5)
        XCTAssertEqual(plate.minY, -40, accuracy: 1.5)
        XCTAssertEqual(plate.maxY, -4, accuracy: 1.5)
        XCTAssertTrue(plate.minX < left && plate.maxX > right)
        XCTAssertNil(CabinNode(art: data.cockpit, car: data.car, texts: texts, duel: false, visible: 1560, pixelsPerUnit: 1).marks)
    }

    func testTheSaveCarriesTheCampaignAndKeepsTheSideMapWinsOfAndroid() throws {
        let data = try data()
        let world = TestWorld()
        let wallet = world.wallet(data)
        let state = SaveState(
            opSeq: 3, economy: wallet.economy.snapshot(),
            campaign: CampaignSnapshot(won: ["yard", "club_dyno"], best: ["yard": 20.5, "club_dyno": 19.25], carStop: 1, heat: [:])
        )
        let text = try GameSave.encode(state)
        XCTAssertTrue(text.contains(",\"cars\":{},\"campaign\":{\"won\":[\"yard\",\"club_dyno\"]"))
        XCTAssertEqual(try GameSave.decode(text), state)
        world.store.set(text, forKey: Wallet.saveKey)
        let loaded = world.wallet(data)
        XCTAssertEqual(try loaded.campaign.state(0), .won)
        XCTAssertEqual(loaded.campaign.carStop, 1)
        XCTAssertEqual(loaded.campaign.snapshot().won, ["yard", "club_dyno"])
        XCTAssertEqual(loaded.campaign.snapshot().best["club_dyno"], 19.25)
        XCTAssertEqual(try loaded.campaign.state(try data.campaign.racesOfMap(1)[0]), .won)
        let old = try GameSave.encode(SaveState(opSeq: 0, economy: wallet.economy.snapshot()))
        XCTAssertNil(try GameSave.decode(old).campaign)
        XCTAssertNil(try GameSave.decode(old.replacingOccurrences(of: "\"cars\":{}", with: "\"cars\":{},\"campaign\":null")).campaign)
        XCTAssertThrowsError(try GameSave.decode(old.replacingOccurrences(of: "\"cars\":{}", with: "\"cars\":{},\"campaign\":7")))
    }

    func testANewGameOpensTheYardWithTheStartCarAndTheRestLocked() throws {
        let data = try data()
        let wallet = TestWorld().wallet(data)
        let game = try CampaignGame(data: data, wallet: wallet, carIndex: 3)
        XCTAssertFalse(game.driving)
        let sheet = game.sheet
        XCTAssertEqual(sheet.view, 0)
        XCTAssertEqual(sheet.card.race, 0)
        XCTAssertEqual(sheet.stops.map(\.state), [.open, .locked, .locked, .locked])
        XCTAssertEqual(sheet.pips, [.open, .locked, .locked, .locked, .locked])
        XCTAssertEqual(sheet.card.playerIndex, 0)
        XCTAssertEqual(sheet.card.rows[0], CampaignTexts.time(data.texts, try data.rivals.time(0)))
        XCTAssertEqual(sheet.card.rows[1], data.texts.get("grand_gear_campaign_best_none"))
        XCTAssertEqual(sheet.card.rows[2], data.texts.format("grand_gear_campaign_bonus_credits", data.texts.integer(data.economy.firstWinReward + data.campaign.races[0].bonus)))
        XCTAssertEqual(sheet.card.swapHint, "")
        XCTAssertEqual(sheet.prizeName, "Horizon GT-X")
        try game.select(2)
        XCTAssertEqual(game.sheet.card.state, .locked)
        XCTAssertEqual(game.sheet.card.lockedText, data.texts.format("grand_gear_campaign_locked_hint", "2"))
        try game.browse(1)
        XCTAssertEqual(game.sheet.view, 1)
        XCTAssertEqual(game.sheet.card.race, try data.campaign.racesOfMap(1)[0])
        XCTAssertEqual(game.sheet.card.lockedText, data.texts.format("grand_gear_campaign_locked_map", CampaignTexts.king(data.texts, "boss")))
    }

    func testTheShopWorkIsCutOnlyAfterTheDuelResultIsCounted() throws {
        let data = try data()
        let wallet = TestWorld().wallet(data)
        _ = wallet.economy.addCredits("credits", 20_000)
        _ = wallet.economy.addPart("kit", "crank_kit", .common)
        guard case .placed = try wallet.workshop.order("a", carId: "kaze_sx2", workId: "flywheel_light", tier: .common, nowMs: wallet.now, economy: wallet.economy) else {
            return XCTFail("the order is not placed")
        }
        let opponent = try data.rivals.time(0)
        XCTAssertThrowsError(try wallet.finishDuel(0, playerTime: -1, opponentTime: opponent, carId: "kaze_sx2", startMs: wallet.now))
        XCTAssertEqual(wallet.workshop.orderList[0].cutMs, 0)
        _ = try wallet.finishDuel(0, playerTime: opponent + 0.5, opponentTime: opponent, carId: "kaze_sx2", startMs: wallet.now)
        XCTAssertGreaterThan(wallet.workshop.orderList[0].cutMs, 0)
    }

    func testTheMapStopsAnimatingAndRedrawsOnceThePopAfterArrivingIsOver() throws {
        let data = try data()
        let world = TestWorld()
        let wallet = world.wallet(data)
        let opponent = try data.rivals.time(0)
        _ = try wallet.finishDuel(0, playerTime: opponent - 0.5, opponentTime: opponent, carId: "kaze_sx2", startMs: wallet.now)
        let game = try CampaignGame(data: data, wallet: wallet, carIndex: 0)
        try game.arrive()
        XCTAssertTrue(game.animating)
        var sent = 0
        let watch = game.objectWillChange.sink { if !game.animating { sent += 1 } }
        let settled = expectation(for: NSPredicate { _, _ in sent > 0 }, evaluatedWith: nil)
        wait(for: [settled], timeout: CampaignGame.popSeconds + 2)
        XCTAssertFalse(game.animating)
        watch.cancel()
    }

    func testAWinPaysTheBonusAndSendsTheCarToTheNextStop() throws {
        let data = try data()
        let world = TestWorld()
        let wallet = world.wallet(data)
        let before = wallet.balance
        let opponent = try data.rivals.time(0)
        let lost = try wallet.finishDuel(0, playerTime: opponent, opponentTime: opponent, carId: "kaze_sx2", startMs: wallet.now)
        XCTAssertEqual(lost.outcome, .lost(marginS: 0))
        XCTAssertNil(lost.box)
        XCTAssertEqual(wallet.balance, before)
        let won = try wallet.finishDuel(0, playerTime: opponent - 0.5, opponentTime: opponent, carId: "kaze_sx2", startMs: wallet.now)
        XCTAssertEqual(won.outcome.win?.firstWin, true)
        XCTAssertEqual(won.reward, data.economy.firstWinReward)
        XCTAssertEqual(wallet.balance, before + data.economy.firstWinReward + data.campaign.races[0].bonus)
        XCTAssertNotNil(won.box)
        let game = try CampaignGame(data: data, wallet: wallet, carIndex: 0)
        XCTAssertTrue(game.driving)
        XCTAssertEqual(game.sheet.card.race, 0)
        XCTAssertEqual(game.sheet.stops.map(\.state), [.won, .locked, .locked, .locked])
        try game.arrive()
        XCTAssertFalse(game.driving)
        XCTAssertEqual(wallet.campaign.carStop, 1)
        XCTAssertEqual(game.sheet.card.race, 1)
        XCTAssertEqual(game.sheet.stops.map(\.state), [.won, .open, .locked, .locked])
        XCTAssertEqual(game.sheet.card.rows[1], data.texts.get("grand_gear_campaign_best_none"))
        try game.select(0)
        XCTAssertEqual(game.sheet.card.rows[1], CampaignTexts.time(data.texts, opponent - 0.5))
        XCTAssertEqual(game.sheet.card.labels[2], data.texts.format("grand_gear_campaign_repeat_left", String(wallet.raceRewardsLeft)))
        let saved = TestWorld()
        saved.store.set(world.store.string(forKey: Wallet.saveKey), forKey: Wallet.saveKey)
        XCTAssertEqual(saved.wallet(data).campaign.snapshot(), wallet.campaign.snapshot())
    }

    func testABossWinGivesThePrizeCarAndAGoldBox() throws {
        let data = try data()
        let wallet = TestWorld().wallet(data)
        for i in 0..<3 {
            let time = try data.rivals.time(i)
            _ = try wallet.finishDuel(i, playerTime: time - 0.1, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        }
        let time = try data.rivals.time(3)
        let pay = try wallet.finishDuel(3, playerTime: time - 0.1, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        XCTAssertEqual(pay.outcome.win?.prizeCar, "horizon_gtx")
        XCTAssertTrue(wallet.economy.owns("horizon_gtx"))
        let line = RaceRewards.prizeLine(data.texts, carName: "Horizon GT-X", box: pay.outcome.win?.box)
        let lines = ["grand_gear_campaign_result_prize_box", "grand_gear_campaign_result_prize_box_wait"].map { data.texts.format($0, "Horizon GT-X") }
        XCTAssertTrue(lines.contains(line), line)
        let duel = Duel(race: 3, opponent: try data.rivals.opponent(3), opponentTime: time, art: data.rivals.arts[3], name: "Boss", manualOnly: true)
        let result = DuelResult(texts: data.texts, duel: duel, time: time - 0.1, outcome: pay.outcome, carName: { _ in "Horizon GT-X" }, cooled: false)
        XCTAssertEqual(result.title, data.texts.get("grand_gear_campaign_result_won"))
        XCTAssertEqual(result.gapLine, data.texts.format("grand_gear_campaign_result_faster", data.texts.number(0.1)))
        XCTAssertEqual(result.bonus, data.texts.format("grand_gear_campaign_result_bonus", data.texts.integer(data.campaign.races[3].bonus)))
        let game = try CampaignGame(data: data, wallet: wallet, carIndex: 3)
        XCTAssertEqual(game.sheet.card.playerIndex, 3)
        XCTAssertEqual(game.banner, data.texts.format("grand_gear_campaign_new_map", CampaignTexts.map(data.texts, "port")))
        XCTAssertEqual(game.legs.map(\.map), [0, 2])
        XCTAssertNotEqual(game.sheet.card.swapHint, "")
    }

    func testARepeatWinHeatsTheEngineAndAWinWhileCoolingPaysNothing() throws {
        let data = try data()
        let world = TestWorld()
        let wallet = world.wallet(data)
        let time = try data.rivals.time(0)
        _ = try wallet.finishDuel(0, playerTime: time - 0.1, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        let repeatWin = try wallet.finishDuel(0, playerTime: time - 0.1, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        XCTAssertEqual(repeatWin.outcome.win?.unpaid, false)
        XCTAssertEqual(repeatWin.reward, data.campaign.races[0].repeatReward)
        XCTAssertTrue(try wallet.campaign.needsWarning(0, carId: "kaze_sx2", nowMs: wallet.now))
        wallet.acceptHot("kaze_sx2")
        XCTAssertFalse(try wallet.campaign.needsWarning(0, carId: "kaze_sx2", nowMs: wallet.now))
        let hot = try wallet.finishDuel(0, playerTime: time - 0.1, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        XCTAssertGreaterThan(hot.reward, 0)
        XCTAssertGreaterThan(try wallet.campaign.unpaidLeftMs(0, carId: "kaze_sx2", nowMs: wallet.now), 0)
        let cold = try wallet.finishDuel(0, playerTime: time - 0.1, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        XCTAssertEqual(cold.outcome.win?.unpaid, true)
        XCTAssertEqual(cold.reward, 0)
        XCTAssertNil(cold.box)
        world.pass(data.campaign.heat.cooldownMs + 1)
        XCTAssertEqual(try wallet.campaign.unpaidLeftMs(0, carId: "kaze_sx2", nowMs: wallet.now), 0)
    }

    func testTheKazeClubIsAOneMakeSideMapWithBuiltRivals() throws {
        let data = try data()
        let texts = data.texts
        let world = TestWorld()
        let wallet = world.wallet(data)
        let club = try data.campaign.racesOfMap(1)
        XCTAssertEqual(club.map { data.campaign.races[$0].id }, ["club_dyno", "club_king"])
        XCTAssertEqual(try data.rivals.time(club[0]).bitPattern, 0x4040e9db75c817fe)
        XCTAssertEqual(try data.rivals.time(club[1]).bitPattern, 0x4040d728530aae0f)
        XCTAssertFalse(try BossRace.manualOnly(data.campaign, club[1]))
        for i in 0..<4 {
            let time = try data.rivals.time(i)
            _ = try wallet.finishDuel(i, playerTime: time - 0.1, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        }
        let game = try CampaignGame(data: data, wallet: wallet, carIndex: 3)
        try game.arrive()
        XCTAssertEqual(game.sheet.view, 2)
        try game.browse(-1)
        let sheet = game.sheet
        XCTAssertEqual(sheet.view, 1)
        XCTAssertTrue(sheet.side)
        XCTAssertEqual(sheet.pips[1], .open)
        XCTAssertEqual(sheet.stops.map(\.state), [.open, .locked])
        XCTAssertEqual(game.traveled(at: Date()), 0)
        XCTAssertEqual(sheet.prizeTitle, texts.get("grand_gear_campaign_one_make"))
        XCTAssertEqual(sheet.prizeName, texts.format("grand_gear_campaign_one_make_only", "Kaze SX-2"))
        XCTAssertFalse(sheet.prizeWon)
        XCTAssertEqual(sheet.prizeState, "")
        XCTAssertEqual(sheet.card.race, club[0])
        XCTAssertTrue(sheet.card.oneMake)
        XCTAssertEqual(sheet.card.playerIndex, 0)
        XCTAssertEqual(sheet.card.garageNote, texts.format("grand_gear_campaign_one_make_garage", "Horizon GT-X", "Kaze SX-2"))
        XCTAssertEqual(sheet.card.swapHint, texts.get("grand_gear_campaign_one_make"))
        XCTAssertEqual(sheet.card.engine, texts.get("grand_gear_campaign_rival_engine"))
        XCTAssertEqual(sheet.card.rows[0], CampaignTexts.time(texts, try data.rivals.time(club[0])))
        XCTAssertEqual(game.playerCarId, "kaze_sx2")
        try game.browse(1)
        XCTAssertFalse(game.sheet.side)
        XCTAssertFalse(game.sheet.card.oneMake)
        XCTAssertEqual(game.sheet.card.engine, "")
        XCTAssertEqual(game.sheet.card.garageNote, "")
        XCTAssertEqual(game.sheet.card.playerIndex, 3)
        XCTAssertEqual(game.sheet.prizeTitle, texts.get("grand_gear_campaign_prize_title"))
        let lostHere = try CampaignGame(data: data, wallet: wallet, carIndex: 0, focus: club[1])
        XCTAssertEqual(lostHere.sheet.view, 1)
        XCTAssertEqual(lostHere.sheet.card.race, club[1])
        XCTAssertEqual(lostHere.sheet.card.garageNote, "")
        XCTAssertEqual(lostHere.sheet.card.state, .locked)
        XCTAssertEqual(try CampaignGame(data: data, wallet: wallet, carIndex: 0, focus: 0).sheet.card.race, wallet.campaign.targetStop())
        XCTAssertTrue(lostHere.sheet.card.oneMake)
        XCTAssertEqual(lostHere.sheet.card.playerIndex, 0)
        let target = wallet.campaign.targetStop()
        let time = try data.rivals.time(club[0])
        let pay = try wallet.finishDuel(club[0], playerTime: time - 0.1, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        XCTAssertEqual(pay.outcome.win?.firstWin, true)
        XCTAssertEqual(wallet.campaign.targetStop(), target)
        let won = try CampaignGame(data: data, wallet: wallet, carIndex: 3, focus: club[0])
        XCTAssertFalse(won.driving)
        XCTAssertEqual(won.sheet.stops.map(\.state), [.won, .open])
        XCTAssertFalse(won.sheet.prizeWon)
        let restarted = TestWorld()
        restarted.store.set(world.store.string(forKey: Wallet.saveKey), forKey: Wallet.saveKey)
        let again = restarted.wallet(data)
        XCTAssertEqual(try again.campaign.state(club[0]), .won)
        XCTAssertEqual(again.campaign.targetStop(), target)
        XCTAssertEqual(try data.campaign.mapOfRace(target), 2)
    }
}
