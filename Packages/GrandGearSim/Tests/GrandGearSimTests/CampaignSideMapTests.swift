import GrandGearSim
import XCTest

final class CampaignSideMapTests: XCTestCase {
    private static let kaze = "kaze_sx2"
    private static let club = 1
    private static let portMap = 2
    private static let threeWorks: Set<String> = ["flywheel_light", "pistons_light", "crank_balance"]

    private var world: CampaignWorld!
    private var withClub: CampaignConfig!
    private var released: CampaignConfig!
    private var dynoRace: CampaignRace!
    private var kingRace: CampaignRace!
    private var cityBoss = 0
    private var portFirst = 0
    private var dyno = 0
    private var king = 0

    override func setUpWithError() throws {
        world = try CampaignWorld.load()
        withClub = world.full
        released = try withClub.mainMaps()
        dyno = withClub.indexOf("club_dyno")
        king = withClub.indexOf("club_king")
        dynoRace = withClub.races[dyno]
        kingRace = withClub.races[king]
        cityBoss = try released.racesOfMap(0).last!
        portFirst = try released.racesOfMap(1).first!
    }

    private func economy() -> Economy { Economy(world.economy) }

    private func win<S: Sequence>(_ c: Campaign, _ e: Economy, _ races: S) throws where S.Element == Int {
        for i in races { XCTAssertNotNil(try c.finish(i, 20.0, 21.0, e).win, "race \(i)") }
    }

    func testTheSideMapKeepsTheReleasedStopsAndBosses() throws {
        XCTAssertEqual(withClub.races.count, released.races.count + 2)
        XCTAssertEqual(withClub.maps.count, released.maps.count + 1)
        XCTAssertEqual(Array(withClub.races.prefix(released.races.count)), released.races)
        XCTAssertEqual(try withClub.racesOfMap(Self.club), [dyno, king])
        XCTAssertEqual(try withClub.mapOfRace(dyno), Self.club)
        XCTAssertEqual(try withClub.racesOfMap(Self.portMap), try released.racesOfMap(1))
        XCTAssertEqual(try withClub.races.indices.filter { try withClub.isBoss($0) }, try released.races.indices.filter { try released.isBoss($0) })
        XCTAssertFalse(try withClub.isBoss(king))
        XCTAssertEqual(withClub.mainRaces, Array(released.races.indices))
        XCTAssertEqual(try withClub.firstMaps(1), try released.firstMaps(1))
        XCTAssertEqual(try withClub.firstMaps(2).races.dropFirst(try released.racesOfMap(0).count).map(\.id), ["club_dyno", "club_king"])
    }

    func testTheSideMapOpensWithTheNextMainMapAfterTheBoss() throws {
        let c = Campaign(withClub)
        let e = economy()
        try win(c, e, 0..<cityBoss)
        XCTAssertEqual(try c.state(dyno), .locked)
        XCTAssertEqual(try c.mapState(Self.club), .locked)
        XCTAssertEqual(try c.finish(dyno, 20.0, 21.0, e), .locked)
        try win(c, e, [cityBoss])
        XCTAssertEqual(try c.state(dyno), .open)
        XCTAssertEqual(try c.state(king), .locked)
        XCTAssertEqual(try c.state(portFirst), .open)
        XCTAssertEqual(try c.mapState(Self.club), .open)
        XCTAssertEqual(try c.mapState(Self.portMap), .open)
        try win(c, e, [dyno])
        XCTAssertEqual(try c.state(king), .open)
        try win(c, e, [king])
        XCTAssertEqual(try c.mapState(Self.club), .won)
        XCTAssertEqual(try c.mapWins(Self.club), 2)
    }

    func testTheMapCarNeverHeadsForTheSideMap() throws {
        let c = Campaign(withClub)
        let e = economy()
        try win(c, e, 0...cityBoss)
        XCTAssertEqual(c.targetStop(), portFirst)
        XCTAssertEqual(try c.targetMap(), Self.portMap)
        try win(c, e, [dyno, king])
        XCTAssertEqual(c.targetStop(), portFirst)
        c.carArrived()
        XCTAssertEqual(c.carStop, portFirst)
        try win(c, e, portFirst..<released.races.count)
        XCTAssertEqual(c.targetStop(), released.races.count - 1)
        XCTAssertEqual(c.wins, withClub.races.count)
    }

    func testTheSideRacesLeftForLastDoNotMoveTheCarTarget() throws {
        let c = Campaign(withClub)
        try win(c, economy(), released.races.indices)
        XCTAssertEqual(c.targetStop(), released.races.count - 1)
        XCTAssertEqual(try c.state(dyno), .open)
    }

    func testAReleasedSaveKeepsItsWinsAndFindsTheSideMapOpen() throws {
        let old = Campaign(released)
        try win(old, economy(), 0...(portFirst + 1))
        old.carArrived()
        let saved = old.snapshot()
        let c = Campaign(withClub)
        try c.restore(try savedCampaign(try CampaignSave.toJson(saved)))
        XCTAssertEqual(c.snapshot().won, saved.won)
        XCTAssertEqual(c.snapshot().best, saved.best)
        XCTAssertEqual(c.carStop, saved.carStop)
        XCTAssertEqual(try c.state(dyno), .open)
        XCTAssertEqual(try c.state(king), .locked)
    }

    func testSideWinsSurviveAGameThatDoesNotKnowTheSideMap() throws {
        let c = Campaign(withClub)
        let e = economy()
        try win(c, e, 0...cityBoss)
        try win(c, e, [dyno])
        let old = Campaign(released)
        try old.restore(c.snapshot())
        XCTAssertTrue(old.snapshot().won.contains("club_dyno"))
        let back = Campaign(withClub)
        try back.restore(old.snapshot())
        XCTAssertEqual(try back.state(dyno), .won)
        XCTAssertEqual(try back.state(king), .open)
    }

    func testASideWinPaysItsBonusOnceWithoutABoxOrACar() throws {
        let c = Campaign(withClub)
        let e = economy()
        try win(c, e, 0...cityBoss)
        let before = e.balance
        let first = try XCTUnwrap(try c.finish(dyno, 20.0, 21.0, e, Self.kaze, 0, 1_000).win)
        XCTAssertTrue(first.firstWin)
        XCTAssertEqual(first.bonus, dynoRace.bonus)
        XCTAssertNil(first.prizeCar)
        XCTAssertNil(first.box)
        XCTAssertEqual(e.balance, before + dynoRace.bonus)
        let again = try XCTUnwrap(try c.finish(dyno, 20.0, 21.0, e, Self.kaze, 2_000, 3_000).win)
        XCTAssertFalse(again.firstWin)
        XCTAssertEqual(again.bonus, 0)
        XCTAssertEqual(e.balance, before + dynoRace.bonus)
    }

    private func kaze(_ ecu: Double, _ gearbox: Double, _ suspension: Double, _ quality: Double = 0.0) throws -> CarConfig {
        let base = try XCTUnwrap(world.cars[Self.kaze])
        let engine = quality == 0.0 ? base : try EngineBuild.car(base, world.works, try EngineSetup(quality: Dictionary(uniqueKeysWithValues: Self.threeWorks.map { ($0, quality) })))
        return try ShareBuild.car(engine, ecuShare: ecu, gearboxShare: gearbox, suspensionShare: suspension, tune: world.tune, suspension: world.suspension)
    }

    private func onLights(_ car: CarConfig) throws -> Double { try world.lights(car, dynoRace) }

    private func onAuto(_ car: CarConfig) throws -> Double { try world.auto(car, dynoRace) }

    private func atBestRpm(_ car: CarConfig) throws -> Double { try world.bestHand(car, dynoRace) }

    func testARivalWithWorksRunsABuiltEngineWithTheSameEcuShare() throws {
        let factory = try XCTUnwrap(world.cars[Self.kaze])
        let rival = try ShareBuild.opponent(dynoRace, cars: world.cars, tune: world.tune, suspension: world.suspension, works: world.works)
        XCTAssertEqual(rival.engine.redlineRpm, factory.engine.redlineRpm + 600 * 0.5, accuracy: 1e-9)
        XCTAssertEqual(rival.factoryEngine, factory.engine)
        let share = try TuneCheck.shareTune(rival, world.tune, share: dynoRace.ecuShare)
        XCTAssertEqual(try TuneCheck.check(rival, world.tune, share).score, dynoRace.ecuShare, accuracy: 1e-3)
        XCTAssertEqual(try world.tune.maps(share), rival.ecu)
        let plain = try ShareBuild.opponentTime(try dynoRace.with(works: [:]), cars: world.cars, tune: world.tune, suspension: world.suspension)
        let built = try ShareBuild.opponentTime(dynoRace, cars: world.cars, tune: world.tune, suspension: world.suspension, works: world.works)
        XCTAssertNotEqual(plain, built)
        XCTAssertEqual(try ShareBuild.opponentTime(dynoRace, cars: world.cars, tune: world.tune, suspension: world.suspension, works: world.works), built)
        XCTAssertEqual(try ShareBuild.time(rival, dynoRace, suspension: world.suspension), built)
        let reason = refusal { _ = try ShareBuild.opponent(self.dynoRace, cars: self.world.cars, tune: self.world.tune, suspension: self.world.suspension) }
        XCTAssertEqual(reason, "campaign: race club_dyno needs the engine works catalogue")
    }

    func testTheKingOfTheDynoFallsToThreeBlueWorksOnTheLightsOnly() throws {
        let rival = try world.time(dynoRace)
        XCTAssertTrue((33.82...33.84).contains(rival), "dyno \(rival)")
        let plain = try kaze(0.5, 0.5, 0.5)
        XCTAssertGreaterThan(try onLights(plain), rival)
        XCTAssertGreaterThan(try atBestRpm(plain), rival)
        let blue = try kaze(0.5, 0.5, 0.5, 0.55)
        XCTAssertGreaterThanOrEqual(rival - (try onLights(blue)), 0.10)
        XCTAssertGreaterThan(try onAuto(blue), rival)
        XCTAssertGreaterThan(try onLights(try kaze(0.0, 0.0, 0.0, 1.0)), rival)
    }

    func testTheKingOfTheClubAsksForTheWorksAndASharperFlash() throws {
        let rival = try world.time(kingRace)
        XCTAssertTrue((33.67...33.69).contains(rival), "king \(rival)")
        XCTAssertGreaterThan(try onLights(try kaze(0.5, 0.5, 0.5, 0.55)), rival)
        XCTAssertGreaterThan(try onLights(try kaze(0.7, 0.5, 0.5)), rival)
        XCTAssertGreaterThan(try onLights(try kaze(0.7, 0.5, 0.7)), rival)
        let winner = try kaze(0.7, 0.5, 0.5, 0.55)
        XCTAssertGreaterThanOrEqual(rival - (try onLights(winner)), 0.10)
        XCTAssertGreaterThan(try onAuto(winner), rival)
    }

    func testTheConfigIsCheckedAgainstTheCarsAndTheWorksCatalogue() throws {
        let cars = Set(world.cars.keys)
        try withClub.check(cars: cars, works: world.works)
        try released.check(cars: cars, works: world.works)
        func withDyno(_ race: CampaignRace) throws -> CampaignConfig {
            try withClub.with(races: withClub.races.map { $0.id == self.dynoRace.id ? race : $0 })
        }
        XCTAssertTrue(refusal { try withDyno(try self.dynoRace.with(onlyCar: "no_such_car")).check(cars: cars, works: self.world.works) }.contains("unknown car no_such_car"))
        XCTAssertTrue(refusal { try withDyno(try self.dynoRace.with(works: ["no_such_work": 0.5])).check(cars: cars, works: self.world.works) }.contains("unknown works"))
        XCTAssertTrue(refusal {
            try withDyno(try self.dynoRace.with(works: ["flywheel_light": 0.5, "flywheel_superlight": 0.5])).check(cars: cars, works: self.world.works)
        }.contains("only one work fits"))
        var fewer = cars
        fewer.remove("horizon_gtx")
        XCTAssertTrue(refusal { try self.withClub.check(cars: fewer, works: self.world.works) }.contains("unknown car horizon_gtx"))
        let tall = try withDyno(try dynoRace.with(works: ["pistons_tall": 0.5]))
        XCTAssertTrue(refusal { try tall.check(cars: cars, works: self.world.works, aspirated: ["zephyr_37"]) }.contains("do not fit the engine of kaze_sx2"))
        try tall.check(cars: cars, works: world.works, aspirated: [dynoRace.carId])
    }

    func testTheFileHoldsTheKazeClubAsTheSecondMap() throws {
        XCTAssertEqual(withClub.races.count, 18)
        XCTAssertEqual(withClub.maps.map(\.id), ["city", "club", "port", "airfield", "salt"])
        XCTAssertEqual(withClub.maps.map(\.side), [false, true, false, false, false])
        XCTAssertEqual(withClub.maps[Self.club].raceIds, ["club_dyno", "club_king"])
        for race in [dynoRace!, kingRace!] {
            XCTAssertEqual(race.carId, Self.kaze)
            XCTAssertEqual(race.onlyCar, Self.kaze)
            XCTAssertEqual(race.distance, .mile)
            XCTAssertNil(race.prizeCar)
            XCTAssertEqual(Set(race.works.keys), Self.threeWorks)
        }
        XCTAssertEqual(Set(dynoRace.works.values), [0.5])
        XCTAssertEqual(Set(kingRace.works.values), [0.55])
        XCTAssertEqual([dynoRace.bonus, dynoRace.repeatReward, kingRace.bonus, kingRace.repeatReward], [800, 200, 1200, 300])
        XCTAssertEqual([dynoRace.paint, kingRace.paint], ["amber", "cobalt"])
        XCTAssertEqual(withClub.playerCar, Self.kaze)
        try withClub.check(cars: Set(world.cars.keys), works: world.works)
    }

    func testTheLoaderReadsTheSideMapAndTheOneMakeRule() throws {
        let text = """
            {"playerCar":"kaze_sx2","heat":{"windowMinutes":5,"cooldownMinutes":15},
            "races":[
              {"id":"a","car":"kaze_sx2","paint":"red","distance":"half","ecu":0.0,"gearbox":0.0,"suspension":0.0,"bonus":1,"prizeCar":"horizon_gtx","repeatReward":1},
              {"id":"b","car":"kaze_sx2","paint":"red","distance":"mile","ecu":0.0,"gearbox":0.0,"suspension":0.0,"bonus":1,"prizeCar":"apex_ultra","repeatReward":1},
              {"id":"s","car":"kaze_sx2","paint":"red","distance":"mile","ecu":0.5,"gearbox":0.0,"suspension":0.0,"bonus":1,"repeatReward":1,
               "onlyCar":"kaze_sx2","works":{"pistons_light":0.55}}],
            "maps":[{"id":"one","races":["a"]},{"id":"club","races":["s"],"side":true},{"id":"two","races":["b"]}]}
            """
        let config = try CampaignLoader.fromJson(text)
        XCTAssertEqual(config.maps.map(\.side), [false, true, false])
        XCTAssertEqual(config.races[2].onlyCar, "kaze_sx2")
        XCTAssertEqual(config.races[2].works, ["pistons_light": 0.55])
        XCTAssertNil(config.races[0].onlyCar)
        XCTAssertTrue(config.races[0].engine.factory)
        XCTAssertEqual(try config.opensAfter(2), 0)
        XCTAssertEqual(try config.opensAfter(1), 0)
        XCTAssertNil(try config.opensAfter(0))
        XCTAssertThrowsError(try CampaignLoader.fromJson(text.replacingOccurrences(of: "\"pistons_light\":0.55", with: "\"pistons_light\":1.5")))
        XCTAssertThrowsError(
            try CampaignLoader.fromJson(text.replacingOccurrences(of: "\"repeatReward\":1,\n", with: "\"repeatReward\":1,\"prizeCar\":\"zephyr_37\",\n"))
        )
        XCTAssertThrowsError(try config.with(maps: [config.maps[1], config.maps[0], config.maps[2]]))
        XCTAssertThrowsError(try config.with(races: [config.races[0], config.races[2], config.races[1]]))
        XCTAssertThrowsError(try config.races[2].with(onlyCar: ""))
    }

    func testAOneMakeRaceRefusesAnotherCar() throws {
        let c = Campaign(withClub)
        let e = economy()
        try win(c, e, 0...cityBoss)
        let before = e.balance
        XCTAssertThrowsError(try c.finish(dyno, 20.0, 21.0, e, "horizon_gtx", 0, 1_000))
        XCTAssertEqual(try c.state(dyno), .open)
        XCTAssertEqual(e.balance, before)
    }

    func testTwoSideMapsInARowOpenAfterTheSameBoss() throws {
        let extra = try CampaignRace(
            id: "side_extra", carId: Self.kaze, paint: "amber", distance: .mile, ecuShare: 0.5, gearboxShare: 0.5, suspensionShare: 0.5, bonus: 100,
            prizeCar: nil, repeatReward: 50, onlyCar: Self.kaze, works: ["flywheel_light": 0.4, "pistons_light": 0.4, "crank_balance": 0.4]
        )
        let config = try withClub.with(
            races: withClub.races + [extra],
            maps: Array(withClub.maps.prefix(2)) + [try CampaignMap(id: "side_more", raceIds: [extra.id], side: true)] + Array(withClub.maps.dropFirst(2))
        )
        XCTAssertEqual(try config.opensAfter(config.indexOf(extra.id)), cityBoss)
        XCTAssertEqual(try config.opensAfter(config.indexOf("club_dyno")), cityBoss)
        XCTAssertEqual(try config.opensAfter(portFirst), cityBoss)
        let last = try withClub.with(maps: [withClub.maps[0]] + Array(withClub.maps.dropFirst(2)) + [withClub.maps[1]])
        XCTAssertEqual(try last.opensAfter(last.indexOf("club_dyno")), released.races.count - 1)
    }
}
