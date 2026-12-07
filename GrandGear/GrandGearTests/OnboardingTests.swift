@testable import GrandGear
import GrandGearSim
import XCTest

final class OnboardingTests: XCTestCase {
    private var data: GameData!

    override func setUpWithError() throws {
        data = try GameData.load(preferredLanguages: ["en"])
    }

    private func winTo(_ wallet: Wallet, _ races: Int) throws {
        for i in 0..<races {
            let time = try data.rivals.time(i)
            _ = try wallet.finishDuel(i, playerTime: time - 0.1, opponentTime: time, carId: "kaze_sx2", startMs: wallet.now)
        }
    }

    func testTheSaveTextIsTheOneOfAndroid() throws {
        let state = Onboarding(step: .done, marks: [.gearGift, .docksScene, .clubLine])
        XCTAssertEqual(OnboardingSave.toJson(state), "{\"step\":\"done\",\"marks\":[\"docks_scene\",\"gear_gift\",\"club_line\"]}")
        let back = try OnboardingSave.fromMap(try XCTUnwrap(Json.parse(OnboardingSave.toJson(state)).object))
        XCTAssertEqual(back, state)
        let odd = try OnboardingSave.fromMap(try XCTUnwrap(Json.parse("{\"step\":\"later\",\"marks\":[\"ring_win\",\"new_mark\"]}").object))
        XCTAssertEqual(odd, Onboarding(step: .done, marks: [.ringWin]))
        XCTAssertThrowsError(try OnboardingSave.fromMap(try XCTUnwrap(Json.parse("{\"step\":\"done\",\"marks\":[1]}").object)))
        XCTAssertThrowsError(try OnboardingSave.fromMap(try XCTUnwrap(Json.parse("{\"step\":\"done\"}").object)))
        XCTAssertEqual(try OnboardingSave.fromMap(try XCTUnwrap(Json.parse("{\"step\":\"REMATCH\",\"marks\":[]}").object)), .told)
        XCTAssertEqual(OnboardingMark.allCases.filter(\.story).count, 7)
    }

    func testTheGameSaveCarriesOnboardingAfterTheCampaign() throws {
        let economy = TestWorld().wallet(data).economy.snapshot()
        let campaign = CampaignSnapshot(won: ["yard"], best: [:], carStop: 1)
        let text = try GameSave.encode(SaveState(opSeq: 3, economy: economy, campaign: campaign, onboarding: Onboarding(step: .rematch, marks: [.heatLine])))
        XCTAssertTrue(text.hasSuffix(",\"onboarding\":{\"step\":\"rematch\",\"marks\":[\"heat_line\"]}}"), text)
        XCTAssertEqual(try GameSave.decode(text).onboarding, Onboarding(step: .rematch, marks: [.heatLine]))
        XCTAssertNil(try GameSave.decode(try GameSave.encode(SaveState(opSeq: 3, economy: economy))).onboarding)
    }

    func testChapterScenesFollowTheWinsAndOneSeenSceneHidesTheEarlierOnes() {
        let told = Onboarding.told
        XCTAssertNil(ChapterGuide.mapScene(told, wins: 0))
        XCTAssertEqual(ChapterGuide.mapScene(told, wins: 1), .chapter1)
        XCTAssertEqual(ChapterGuide.mapScene(told, wins: 3), .chapter3)
        XCTAssertNil(ChapterGuide.mapScene(told, wins: 4))
        XCTAssertNil(ChapterGuide.mapScene(nil, wins: 1))
        XCTAssertNil(ChapterGuide.mapScene(.start, wins: 1))
        let seen = ChapterGuide.seenOnMap(told, .chapter2)
        XCTAssertEqual(seen.marks, [.docksScene, .ringScene])
        XCTAssertNil(ChapterGuide.mapScene(seen, wins: 2))
        XCTAssertEqual(ChapterGuide.resultScene(told, raceId: "boss", won: true), .finale)
        XCTAssertNil(ChapterGuide.resultScene(told, raceId: "boss", won: false))
        XCTAssertNil(ChapterGuide.resultScene(told, raceId: "yard", won: true))
        XCTAssertEqual(ChapterGuide.seenOnResult(told, .finale).marks, [.finalScene])
        XCTAssertTrue(ChapterGuide.giftDue(told, .chapter1))
        XCTAssertFalse(ChapterGuide.giftDue(told, .chapter2))
        XCTAssertFalse(ChapterGuide.giftDue(nil, .chapter1))
        XCTAssertEqual(ClubGuide.lostScene(raceId: "club_king", lost: true), .clubLostKing)
        XCTAssertNil(ClubGuide.lostScene(raceId: "club_king", lost: false))
        XCTAssertNil(ClubGuide.lostScene(raceId: "yard", lost: true))
    }

    func testThePortStoryWaitsForTheCityAndIsToldOnce() throws {
        let wallet = TestWorld().wallet(data)
        XCTAssertNil(try MapStories.mapScene(.told, wallet.campaign))
        try winTo(wallet, 4)
        XCTAssertEqual(try MapStories.mapScene(.told, wallet.campaign), .port)
        XCTAssertEqual(try MapStories.mapScene(nil, wallet.campaign), .port)
        XCTAssertNil(try MapStories.mapScene(.start, wallet.campaign))
        let seen = MapStories.seen(nil, .port)
        XCTAssertEqual(seen, Onboarding.veteran.mark(.portScene))
        XCTAssertNil(try MapStories.mapScene(seen, wallet.campaign))
        XCTAssertEqual(MapStories.resultScene(.told, raceId: "port_boss", firstWin: true), .portWin)
        XCTAssertNil(MapStories.resultScene(.told, raceId: "port_boss", firstWin: false))
        XCTAssertNil(MapStories.resultScene(Onboarding.told.mark(.portWin), raceId: "port_boss", firstWin: true))
    }

    func testRayGivesTheGearboxOnceWithTheDocksSceneAndTheMapMarksItSeen() throws {
        let world = TestWorld()
        let wallet = world.wallet(data)
        XCTAssertEqual(wallet.onboarding, .told)
        try winTo(wallet, 1)
        let gear = try XCTUnwrap(data.economy.parts.first { $0.slot == "gearbox" })
        let before = wallet.economy.count(gear.id, .common)
        let game = try CampaignGame(data: data, wallet: wallet, carIndex: 0)
        let show = try XCTUnwrap(game.coach)
        XCTAssertEqual(show.scene, .chapter1)
        XCTAssertEqual(show.name(data.texts), "Docks King")
        XCTAssertEqual(show.part(data.texts), data.texts.format("grand_gear_coach_chapter", "1", "3"))
        XCTAssertFalse(show.gift)
        XCTAssertEqual(show.note, data.texts.get("grand_gear_coach_gift_placed"))
        XCTAssertEqual(wallet.economy.count(gear.id, .common), before + 1)
        game.coachNext()
        XCTAssertEqual(game.coach?.say.speaker, .ray)
        XCTAssertTrue(try XCTUnwrap(game.coach).gift)
        game.coachNext()
        XCTAssertNil(game.coach)
        XCTAssertEqual(wallet.onboarding?.marks, [.gearGift, .docksScene])
        let reloaded = world.wallet(data)
        XCTAssertEqual(reloaded.onboarding?.marks, [.gearGift, .docksScene])
        XCTAssertNil(try CampaignGame(data: data, wallet: reloaded, carIndex: 0).coach)
        XCTAssertNil(reloaded.giveRayGear())
        XCTAssertEqual(reloaded.economy.count(gear.id, .common), before + 1)
    }

    func testALegacySaveWithoutOnboardingSkipsTheChaptersButTellsThePort() throws {
        let world = TestWorld()
        let wallet = world.wallet(data)
        try winTo(wallet, 4)
        world.store.set(try GameSave.encode(SaveState(opSeq: 9, economy: wallet.economy.snapshot(), campaign: wallet.campaign.snapshot())), forKey: Wallet.saveKey)
        let legacy = world.wallet(data)
        XCTAssertNil(legacy.onboarding)
        let game = try CampaignGame(data: data, wallet: legacy, carIndex: 0)
        try game.arrive()
        XCTAssertEqual(game.coach?.scene, .port)
        XCTAssertEqual(game.coach?.name(data.texts), CampaignTexts.king(data.texts, "port_boss"))
        game.coachNext()
        game.coachNext()
        game.coachNext()
        XCTAssertNil(game.coach)
        XCTAssertEqual(legacy.onboarding, Onboarding.veteran.mark(.portScene))
    }

    func testTheRayBustAndEveryLineHaveTheirTexts() {
        let texts = data.texts
        for scene in CoachScene.allCases {
            for say in scene.lines { XCTAssertNotEqual(texts.get(say.key), say.key, say.key) }
        }
        for key in ["grand_gear_coach_ray", "grand_gear_coach_ray_about", "grand_gear_coach_next", "grand_gear_coach_gift_title", "grand_gear_coach_gift_paid"] {
            XCTAssertNotEqual(texts.get(key), key)
        }
    }
}
