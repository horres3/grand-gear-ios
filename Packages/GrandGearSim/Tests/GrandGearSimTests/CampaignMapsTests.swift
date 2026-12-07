import GrandGearSim
import XCTest

final class CampaignMapsTests: XCTestCase {
    private static let bossMarginS = 0.10
    private static let city = 0
    private static let port = 1
    private static let airfield = 2
    private static let salt = 3
    private static let kaze = "kaze_sx2"
    private static let horizon = "horizon_gtx"
    private static let apex = "apex_ultra"
    private static let zephyr = "zephyr_37"

    private struct Setup {
        let carId: String
        let ecu: Double
        let gearbox: Double
        let suspension: Double
    }

    private func stock(_ carId: String) -> Setup { Setup(carId: carId, ecu: 0, gearbox: 0, suspension: 0) }

    private func ecuOnly(_ carId: String, _ share: Double) -> Setup { Setup(carId: carId, ecu: share, gearbox: 0, suspension: 0) }

    private func limit(_ carId: String) -> Setup { Setup(carId: carId, ecu: 1.0, gearbox: 0.5, suspension: 1.0) }

    private var world: CampaignWorld!
    private var config: CampaignConfig!

    override func setUpWithError() throws {
        world = try CampaignWorld.load()
        config = try world.full.mainMaps()
    }

    private func race(_ id: String) -> CampaignRace { config.races[config.indexOf(id)] }

    private func built(_ s: Setup) throws -> CarConfig { try world.built(s.carId, s.ecu, s.gearbox, s.suspension) }

    private func onAuto(_ s: Setup, _ id: String) throws -> Double { try world.auto(try built(s), race(id)) }

    private func onLights(_ s: Setup, _ id: String) throws -> Double { try world.lights(try built(s), race(id)) }

    private func bestHand(_ s: Setup, _ id: String) throws -> Double { try world.bestHand(try built(s), race(id)) }

    private func margin(_ time: Double, _ id: String) throws -> Double { try world.time(race(id)) - time }

    private func economy() -> Economy { Economy(world.economy) }

    private func winAll(_ c: Campaign, _ e: Economy, _ races: ClosedRange<Int>, file: StaticString = #filePath, line: UInt = #line) throws {
        for i in races { XCTAssertNotNil(try c.finish(i, 20.0, 21.0, e).win, "race \(i)", file: file, line: line) }
    }

    private func golds(_ e: Economy) -> [BoxKind] { e.snapshot().boxes.compactMap { $0?.kind } }

    private func isPlaced(_ box: BoxGrant?) -> Bool {
        if case .placed = box { return true }
        return false
    }

    func testTheFileGroupsTheRacesIntoMapsOfThreeKingsAndABoss() throws {
        XCTAssertEqual(config.maps.map(\.id), ["city", "port", "airfield", "salt"])
        XCTAssertEqual(config.maps[Self.city].raceIds, ["yard", "docks", "ring", "boss"])
        XCTAssertEqual(config.maps[Self.port].raceIds, ["port_pier", "port_terminal", "port_overpass", "port_boss"])
        XCTAssertEqual(config.maps[Self.airfield].raceIds, ["airfield_taxiway", "airfield_hangars", "airfield_runway", "airfield_boss"])
        XCTAssertEqual(config.maps[Self.salt].raceIds, ["salt_camp", "salt_line", "salt_mirage", "salt_boss"])
        XCTAssertEqual(config.races.map(\.id), config.maps.flatMap(\.raceIds))
        XCTAssertEqual(config.maps.map { race($0.raceIds.last!).prizeCar }, ["horizon_gtx", "apex_ultra", "zephyr_37", "vanguard_v8"])
        XCTAssertTrue(config.maps.allSatisfy { $0.raceIds.count == 4 })
        for r in config.races {
            XCTAssertNotNil(world.cars[r.carId], r.id)
            if let prize = r.prizeCar { XCTAssertNotNil(world.cars[prize], prize) }
        }
    }

    func testEveryRaceKnowsItsMapAndTheBossIsTheLastRaceOfTheMap() throws {
        XCTAssertEqual(try config.races.indices.map { try config.mapOfRace($0) }, [0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3])
        XCTAssertEqual(try config.races.indices.filter { try config.isBoss($0) }, [3, 7, 11, 15])
        XCTAssertEqual(try config.racesOfMap(Self.city), Array(0...3))
        XCTAssertEqual(try config.racesOfMap(Self.port), Array(4...7))
        XCTAssertEqual(try config.racesOfMap(Self.airfield), Array(8...11))
        XCTAssertEqual(try config.racesOfMap(Self.salt), Array(12...15))
        XCTAssertThrowsError(try config.mapOfRace(config.races.count))
        XCTAssertThrowsError(try config.racesOfMap(config.maps.count))
    }

    private func pays(_ map: Int, bonuses: [Int], repeats: [Int], totals: [Int]) throws {
        let races = try config.racesOfMap(map).map { config.races[$0] }
        XCTAssertEqual(races.map(\.bonus), bonuses)
        XCTAssertEqual(races.map(\.repeatReward), repeats)
        let e = economy()
        XCTAssertEqual(races.map { RacePay.firstWinTotal(e, $0) }, totals)
    }

    func testThePortPaysTheAgreedBonusesAndRepeats() throws {
        try pays(Self.port, bonuses: [700, 800, 1000, 2000], repeats: [200, 250, 300, 400], totals: [1150, 1250, 1450, 2450])
    }

    func testTheAirfieldPaysTheAgreedBonusesAndRepeats() throws {
        try pays(Self.airfield, bonuses: [1000, 1200, 1500, 2700], repeats: [300, 350, 400, 500], totals: [1450, 1650, 1950, 3150])
    }

    func testTheSaltFlatsPayTheAgreedBonusesAndRepeats() throws {
        try pays(Self.salt, bonuses: [1300, 1700, 2000, 3300], repeats: [400, 450, 500, 600], totals: [1750, 2150, 2450, 3750])
    }

    private func loaded(_ from: String, _ to: String) -> String {
        refusal { _ = try CampaignLoader.fromJson(world.text.replacingOccurrences(of: from, with: to)) }
    }

    func testARaceOutsideAMapOrInTwoMapsIsRefused() throws {
        let outside = loaded("[\"port_pier\", ", "[")
        XCTAssertTrue(outside.contains("port_pier") && outside.contains("outside"), outside)
        let twice = loaded("\"ring\", \"boss\"]", "\"ring\", \"boss\", \"port_pier\"]")
        XCTAssertTrue(twice.contains("port_pier") && twice.contains("more than once"), twice)
        let ghost = loaded("\"port_boss\"]", "\"port_boss\", \"ghost\"]")
        XCTAssertTrue(ghost.contains("ghost"), ghost)
        let shuffled = loaded("[\"yard\", \"docks\", ", "[\"docks\", \"yard\", ")
        XCTAssertTrue(shuffled.contains("order"), shuffled)
        let noMaps = loaded("\"maps\"", "\"cards\"")
        XCTAssertTrue(noMaps.contains("maps"), noMaps)
        let sameMapTwice = refusal {
            _ = try self.config.with(maps: [
                try CampaignMap(id: "city", raceIds: self.config.maps[Self.city].raceIds), try CampaignMap(id: "city", raceIds: self.config.maps[Self.port].raceIds),
            ])
        }
        XCTAssertTrue(sameMapTwice.contains("city"), sameMapTwice)
    }

    func testAMapWithoutABossOrWithTheBossInTheMiddleIsRefused() throws {
        let noBoss = loaded("\"prizeCar\": \"apex_ultra\", ", "")
        XCTAssertTrue(noBoss.contains("port") && noBoss.contains("no boss"), noBoss)
        let early = try config.races.map { r -> CampaignRace in
            switch r.id {
            case "port_overpass": return try r.with(prizeCar: "apex_ultra")
            case "port_boss": return try r.with(prizeCar: .some(nil))
            default: return r
            }
        }
        let middle = refusal { _ = try self.config.with(races: early) }
        XCTAssertTrue(middle.contains("port") && middle.contains("last"), middle)
        let second = try config.races.map { $0.id == "port_pier" ? try $0.with(prizeCar: "zephyr_37") : $0 }
        let two = refusal { _ = try self.config.with(races: second) }
        XCTAssertTrue(two.contains("port") && two.contains("last"), two)
    }

    func testTheFirstMapsAloneAreAShorterCampaignWithTheSameRaces() throws {
        let city = try config.firstMaps(1)
        XCTAssertEqual(city.maps.map(\.id), ["city"])
        XCTAssertEqual(city.races, Array(config.races.prefix(4)))
        XCTAssertEqual(city.heat, config.heat)
        XCTAssertEqual(city.playerCar, config.playerCar)
        XCTAssertEqual(try config.firstMaps(2).races, Array(config.races.prefix(8)))
        XCTAssertEqual(try config.firstMaps(config.maps.count), config)
        XCTAssertEqual(Campaign(city).size, 4)
        XCTAssertThrowsError(try config.firstMaps(0))
        XCTAssertThrowsError(try config.firstMaps(config.maps.count + 1))
    }

    func testAMapOpensWhenTheBossOfThePreviousOneFalls() throws {
        let c = Campaign(try config.firstMaps(2))
        let e = economy()
        XCTAssertEqual(try c.mapStates(), [.open, .locked])
        XCTAssertEqual(try c.targetMap(), Self.city)
        try winAll(c, e, 0...2)
        XCTAssertEqual(try c.mapStates(), [.open, .locked])
        XCTAssertEqual(try c.mapWins(Self.city), 3)
        XCTAssertEqual(try c.finish(4, 20.0, 21.0, e), .locked)
        try winAll(c, e, 3...3)
        XCTAssertEqual(try c.mapStates(), [.won, .open])
        XCTAssertEqual(try c.targetMap(), Self.port)
        XCTAssertEqual(try c.state(4), .open)
        XCTAssertEqual(try c.state(5), .locked)
        XCTAssertEqual(try c.mapWins(Self.port), 0)
        try winAll(c, e, 4...7)
        XCTAssertEqual(try c.mapStates(), [.won, .won])
        XCTAssertEqual(try c.targetMap(), Self.port)
        XCTAssertEqual(c.targetStop(), 7)
        XCTAssertEqual(try c.mapWins(Self.port), 4)
        XCTAssertThrowsError(try c.mapState(2))
    }

    func testTheAirfieldOpensAfterThePortBossAndEndsTheCampaign() throws {
        let c = Campaign(try config.firstMaps(3))
        let e = economy()
        try winAll(c, e, 0...6)
        XCTAssertEqual(try c.mapStates(), [.won, .open, .locked])
        XCTAssertEqual(try c.finish(8, 20.0, 21.0, e), .locked)
        try winAll(c, e, 7...7)
        XCTAssertEqual(try c.mapStates(), [.won, .won, .open])
        XCTAssertEqual(try c.targetMap(), Self.airfield)
        XCTAssertEqual(c.targetStop(), 8)
        XCTAssertEqual(try c.state(8), .open)
        XCTAssertEqual(try c.state(9), .locked)
        try winAll(c, e, 8...11)
        XCTAssertEqual(try c.mapStates(), [.won, .won, .won])
        XCTAssertEqual(try c.targetMap(), Self.airfield)
        XCTAssertEqual(c.targetStop(), 11)
        XCTAssertEqual(c.wins, 12)
    }

    func testTheSaltFlatsOpenAfterTheAirfieldBossAndEndTheCampaign() throws {
        let c = Campaign(config)
        let e = economy()
        try winAll(c, e, 0...10)
        XCTAssertEqual(try c.mapStates(), [.won, .won, .open, .locked])
        XCTAssertEqual(try c.finish(12, 20.0, 21.0, e), .locked)
        try winAll(c, e, 11...11)
        XCTAssertEqual(try c.targetMap(), Self.salt)
        XCTAssertEqual(c.targetStop(), 12)
        XCTAssertEqual(try c.state(12), .open)
        try winAll(c, e, 12...15)
        XCTAssertEqual(try c.mapStates(), Array(repeating: .won, count: 4))
        XCTAssertEqual(try c.targetMap(), Self.salt)
        XCTAssertEqual(c.targetStop(), 15)
        XCTAssertEqual(c.wins, 16)
        XCTAssertEqual(c.size, 16)
    }

    private func bossOnce(_ boss: Int, _ prize: String, _ bonus: Int, _ carId: String, _ playerTime: Double, _ again: Double, _ opponent: Double) throws {
        let now: Int64 = 1_000_000
        let c = Campaign(config)
        let e = economy()
        try c.restore(CampaignSnapshot(won: config.races.prefix(boss).map(\.id), best: [:], carStop: boss - 1))
        XCTAssertFalse(e.owns(prize))
        let before = e.balance
        let first = try XCTUnwrap(try c.finish(boss, playerTime, opponent, e, carId, now, now).win)
        XCTAssertTrue(first.firstWin)
        XCTAssertEqual(first.bonus, bonus)
        XCTAssertEqual(first.prizeCar, prize)
        XCTAssertTrue(isPlaced(first.box))
        XCTAssertTrue(e.owns(prize))
        XCTAssertEqual(golds(e), [.gold])
        let repeated = try XCTUnwrap(try c.finish(boss, again, opponent, e, carId, now, now).win)
        XCTAssertFalse(repeated.firstWin)
        XCTAssertEqual(repeated.bonus, 0)
        XCTAssertNil(repeated.prizeCar)
        XCTAssertNil(repeated.box)
        XCTAssertGreaterThanOrEqual(e.balance, before + bonus)
        XCTAssertEqual(golds(e), [.gold])
    }

    func testTheSaltFlatsBossGivesItsCarItsBonusAndAGoldBoxOnce() throws {
        try bossOnce(15, "vanguard_v8", 3300, Self.zephyr, 31.57, 31.5, 31.69)
    }

    func testTheAirfieldBossGivesItsCarItsBonusAndAGoldBoxOnce() throws {
        try bossOnce(11, "zephyr_37", 2700, Self.apex, 32.37, 32.3, 32.48)
    }

    func testThePortBossGivesItsCarAndItsBonusOnce() throws {
        let c = Campaign(config)
        let e = economy()
        try winAll(c, e, 0...6)
        XCTAssertFalse(e.owns("apex_ultra"))
        let before = e.balance
        let first = try XCTUnwrap(try c.finish(7, 32.9, 33.02, e).win)
        XCTAssertTrue(first.firstWin)
        XCTAssertEqual(first.bonus, 2000)
        XCTAssertEqual(first.prizeCar, "apex_ultra")
        XCTAssertTrue(e.owns("apex_ultra"))
        XCTAssertEqual(e.balance, before + 2000)
        let again = try XCTUnwrap(try c.finish(7, 32.8, 33.02, e).win)
        XCTAssertFalse(again.firstWin)
        XCTAssertEqual(again.bonus, 0)
        XCTAssertNil(again.prizeCar)
        let replay = Campaign(config)
        try winAll(replay, e, 0...7)
        XCTAssertEqual(replay.wins, 8)
        XCTAssertEqual(e.balance, before + 2000)
    }

    func testABossWhoseCarIsAlreadyOwnedStillPaysTheBonus() throws {
        let c = Campaign(config)
        let e = economy()
        try winAll(c, e, 0...6)
        XCTAssertTrue(e.grantCar("dev:apex", "apex_ultra"))
        let before = e.balance
        let outcome = try XCTUnwrap(try c.finish(7, 32.9, 33.02, e).win)
        XCTAssertEqual(outcome.bonus, 2000)
        XCTAssertNil(outcome.prizeCar)
        XCTAssertEqual(e.balance, before + 2000)
        XCTAssertTrue(e.owns("apex_ultra"))
    }

    func testTheFirstWinOverABossGivesAGoldBoxOnce() throws {
        let now: Int64 = 1_000_000
        let c = Campaign(config)
        let e = economy()
        for i in 0...2 {
            let king = try XCTUnwrap(try c.finish(i, 20.0, 21.0, e, Self.kaze, now, now).win)
            XCTAssertNil(king.box, "race \(i)")
        }
        let boss = try XCTUnwrap(try c.finish(3, 20.0, 21.0, e, Self.kaze, now, now).win)
        XCTAssertTrue(isPlaced(boss.box))
        XCTAssertEqual(golds(e), [.gold])
        let again = try XCTUnwrap(try c.finish(3, 20.0, 21.0, e, Self.kaze, now, now).win)
        XCTAssertNil(again.box)
        XCTAssertEqual(e.snapshot().boxes.compactMap { $0 }.count, 1)
        for i in 4...6 { _ = try c.finish(i, 20.0, 21.0, e, Self.horizon, now, now) }
        let port = try XCTUnwrap(try c.finish(7, 20.0, 21.0, e, Self.horizon, now, now).win)
        XCTAssertTrue(isPlaced(port.box))
        XCTAssertEqual(golds(e), [.gold, .gold])
    }

    func testABossBeatenBeforeTheUpdateGivesNoBoxLater() throws {
        let now: Int64 = 1_000_000
        let c = Campaign(config)
        let e = economy()
        try c.restore(CampaignSnapshot(won: ["yard", "docks", "ring", "boss"], best: [:], carStop: 3))
        let repeated = try XCTUnwrap(try c.finish(3, 20.0, 21.0, e, Self.kaze, now, now).win)
        XCTAssertFalse(repeated.firstWin)
        XCTAssertNil(repeated.box)
        XCTAssertTrue(e.snapshot().boxes.allSatisfy { $0 == nil })
    }

    func testAGoldBoxWaitsWhenEverySlotIsTaken() throws {
        let now: Int64 = 1_000_000
        let c = Campaign(config)
        let e = economy()
        for i in 0..<world.economy.boxes.slots { _ = e.grantBox("fill-\(i)", .bronze, now) }
        for i in 0...2 { _ = try c.finish(i, 20.0, 21.0, e, Self.kaze, now, now) }
        let boss = try XCTUnwrap(try c.finish(3, 20.0, 21.0, e, Self.kaze, now, now).win)
        XCTAssertEqual(boss.box, .queued)
        XCTAssertEqual(boss.bonus, 2000)
    }

    func testWinsOverRacesThisVersionDoesNotKnowSurviveTheSave() throws {
        let city = Campaign(try config.firstMaps(1))
        try city.restore(try savedCampaign("{\"won\":[\"yard\",\"port_pier\",\"moon_boss\",\"port_pier\"],\"best\":{\"yard\":21.5,\"port_pier\":20.6},\"carStop\":1}"))
        XCTAssertEqual(city.wins, 1)
        XCTAssertEqual(city.carStop, 1)
        let kept = city.snapshot()
        XCTAssertEqual(kept.won, ["yard", "port_pier", "moon_boss"])
        XCTAssertEqual(kept.best, ["yard": 21.5, "port_pier": 20.6])
        XCTAssertEqual(try savedCampaign(try CampaignSave.toJson(kept)), kept)
        _ = try city.finish(1, 34.0, 34.74, economy())
        XCTAssertEqual(city.snapshot().won, ["yard", "docks", "port_pier", "moon_boss"])
        let full = Campaign(config)
        try full.restore(city.snapshot())
        XCTAssertEqual(try full.state(config.indexOf("port_pier")), .won)
        XCTAssertEqual(full.best(config.indexOf("port_pier")), 20.6)
        XCTAssertEqual(full.snapshot().won, ["yard", "docks", "port_pier", "moon_boss"])
    }

    func testAWinWithABrokenIdIsDroppedAndAFreshSaveForgetsTheOldOnes() throws {
        let c = Campaign(config)
        try c.restore(
            CampaignSnapshot(won: ["yard", "Bad Id", "quo\"te", "", "later_race"], best: ["Bad Id": 10.0, "later_race": 30.0, "never_won": 9.0], carStop: 0)
        )
        XCTAssertEqual(c.snapshot().won, ["yard", "later_race"])
        XCTAssertEqual(c.snapshot().best, ["later_race": 30.0])
        _ = try CampaignSave.toJson(c.snapshot())
        try c.restore(CampaignSnapshot(won: [], best: [:], carStop: 0))
        XCTAssertEqual(c.snapshot(), CampaignSnapshot(won: [], best: [:], carStop: 0))
    }

    func testASaveCannotGrowWithoutLimitOnMadeUpWins() throws {
        let made = (1...(Campaign.maxLaterRaces + 50)).map { "made_up_\($0)" }
        let c = Campaign(config)
        try c.restore(CampaignSnapshot(won: ["yard"] + made, best: Dictionary(uniqueKeysWithValues: made.map { ($0, 30.0) }), carStop: 0))
        XCTAssertEqual(c.snapshot().won, ["yard"] + made.prefix(Campaign.maxLaterRaces))
        XCTAssertEqual(Set(c.snapshot().best.keys), Set(made.prefix(Campaign.maxLaterRaces)))
    }

    func testOpponentsOfAMapGetFasterOnTheSameDistance() throws {
        for map in config.maps.indices {
            for d in CampaignDistance.allCases {
                let ladder = try config.racesOfMap(map).map { config.races[$0] }.filter { $0.distance == d }.map { try world.time($0) }
                XCTAssertEqual(ladder, ladder.sorted(by: >), "\(config.maps[map].id) \(d.rawValue)")
            }
        }
    }

    private func kings(_ map: Int, _ times: [Double]) throws {
        let races = try config.racesOfMap(map).map { config.races[$0] }
        for (r, expected) in zip(races, times) {
            XCTAssertEqual(try world.time(r), expected, accuracy: 0.01, r.id)
            XCTAssertEqual(try world.time(r), try ShareBuild.opponentTime(r, cars: world.cars, tune: world.tune, suspension: world.suspension), r.id)
        }
    }

    func testThePortKingsDriveTheAgreedTimesEveryTime() throws {
        try kings(Self.port, [20.77, 33.37, 33.29, 33.02])
    }

    func testTheAirfieldKingsDriveTheAgreedTimesEveryTime() throws {
        try kings(Self.airfield, [33.05, 20.91, 32.62, 32.48])
    }

    func testTheSaltFlatsKingsDriveTheAgreedTimesEveryTime() throws {
        try kings(Self.salt, [32.59, 20.49, 32.19, 31.69])
    }

    func testTheAirfieldBossFallsToAPurpleApexOnTheHandOnly() throws {
        let purple = Setup(carId: Self.apex, ecu: 0.5, gearbox: 0.5, suspension: 0.5)
        let boss = "airfield_boss"
        XCTAssertGreaterThanOrEqual(try margin(try onLights(purple, boss), boss), Self.bossMarginS, "purple on the lights")
        XCTAssertLessThan(try margin(try onAuto(purple, boss), boss), 0.0, "purple on auto")
        XCTAssertLessThan(try margin(try bestHand(Setup(carId: Self.apex, ecu: 0.5, gearbox: 0, suspension: 0.5), boss), boss), 0.0, "no gearbox")
        XCTAssertLessThan(try margin(try bestHand(Setup(carId: Self.apex, ecu: 0.3, gearbox: 0.3, suspension: 0.3), boss), boss), 0.0, "blue")
        XCTAssertLessThan(try margin(try bestHand(limit(Self.horizon), boss), boss), 0.0, "the car of the port at its limit")
    }

    func testEachAirfieldKingHasTheWinsAndDefeatsThePrdNames() throws {
        let taxiway = "airfield_taxiway"
        XCTAssertGreaterThanOrEqual(try margin(try onLights(ecuOnly(Self.apex, 0.3), taxiway), taxiway), Self.bossMarginS)
        XCTAssertGreaterThanOrEqual(try margin(try onLights(ecuOnly(Self.horizon, 0.7), taxiway), taxiway), Self.bossMarginS)
        XCTAssertLessThan(try margin(try onLights(stock(Self.apex), taxiway), taxiway), 0.0)
        let hangars = "airfield_hangars"
        XCTAssertGreaterThanOrEqual(try margin(try onLights(Setup(carId: Self.apex, ecu: 0.3, gearbox: 0.3, suspension: 0.3), hangars), hangars), Self.bossMarginS)
        XCTAssertGreaterThan(try margin(try onLights(ecuOnly(Self.horizon, 0.3), hangars), hangars), 0.0)
        XCTAssertLessThan(try margin(try onLights(ecuOnly(Self.apex, 0.5), hangars), hangars), 0.0)
        let runway = "airfield_runway"
        XCTAssertGreaterThanOrEqual(try margin(try onLights(Setup(carId: Self.apex, ecu: 0.5, gearbox: 0, suspension: 0.5), runway), runway), Self.bossMarginS)
        XCTAssertGreaterThan(try margin(try onLights(limit(Self.horizon), runway), runway), 0.0)
        XCTAssertLessThan(try margin(try onLights(Setup(carId: Self.apex, ecu: 0.3, gearbox: 0.3, suspension: 0.3), runway), runway), 0.0)
    }

    func testTheSaltFlatsBossFallsToAMasterZephyrOnTheHandOnly() throws {
        let boss = "salt_boss"
        let master = Setup(carId: Self.zephyr, ecu: 0.8, gearbox: 0.5, suspension: 1.0)
        XCTAssertGreaterThanOrEqual(try margin(try onLights(master, boss), boss), Self.bossMarginS, "master on the lights")
        XCTAssertGreaterThanOrEqual(try margin(try onLights(limit(Self.zephyr), boss), boss), Self.bossMarginS, "the limit on the lights")
        XCTAssertLessThan(try margin(try onAuto(master, boss), boss), 0.0, "master on auto")
        XCTAssertLessThan(try margin(try bestHand(Setup(carId: Self.zephyr, ecu: 0.7, gearbox: 0.5, suspension: 0.7), boss), boss), 0.0, "a step lower")
        XCTAssertLessThan(try margin(try bestHand(limit(Self.apex), boss), boss), 0.0, "the car of the airfield at its limit")
    }

    func testEachSaltFlatsKingHasTheWinsAndDefeatsThePrdNames() throws {
        let camp = "salt_camp"
        XCTAssertGreaterThanOrEqual(try margin(try onLights(ecuOnly(Self.zephyr, 0.5), camp), camp), Self.bossMarginS)
        XCTAssertGreaterThanOrEqual(try margin(try onLights(Setup(carId: Self.apex, ecu: 0.5, gearbox: 0.5, suspension: 0.5), camp), camp), Self.bossMarginS)
        XCTAssertLessThan(try margin(try onLights(ecuOnly(Self.zephyr, 0.3), camp), camp), 0.0)
        let line = "salt_line"
        XCTAssertGreaterThanOrEqual(try margin(try onLights(Setup(carId: Self.zephyr, ecu: 0.5, gearbox: 0.3, suspension: 0.5), line), line), Self.bossMarginS)
        XCTAssertGreaterThanOrEqual(try margin(try onLights(ecuOnly(Self.horizon, 0.7), line), line), Self.bossMarginS)
        XCTAssertLessThan(try margin(try onLights(Setup(carId: Self.zephyr, ecu: 0.3, gearbox: 0.3, suspension: 0.3), line), line), 0.0)
        XCTAssertLessThan(try margin(try onLights(Setup(carId: Self.apex, ecu: 0.5, gearbox: 0.5, suspension: 0.5), line), line), 0.0)
        let mirage = "salt_mirage"
        XCTAssertGreaterThanOrEqual(try margin(try onLights(Setup(carId: Self.zephyr, ecu: 0.5, gearbox: 0.5, suspension: 0.5), mirage), mirage), Self.bossMarginS)
        XCTAssertLessThan(try margin(try bestHand(Setup(carId: Self.zephyr, ecu: 0.5, gearbox: 0, suspension: 0.5), mirage), mirage), 0.0)
    }

    func testThePortBossFallsToATunedHorizonOnTheHandOnly() throws {
        let boss = "port_boss"
        let master = Setup(carId: Self.horizon, ecu: 0.7, gearbox: 0.5, suspension: 0.7)
        let purple = Setup(carId: Self.horizon, ecu: 0.5, gearbox: 0.5, suspension: 0.5)
        XCTAssertGreaterThanOrEqual(try margin(try onLights(master, boss), boss), Self.bossMarginS, "master on the lights")
        XCTAssertGreaterThan(try margin(try onLights(ecuOnly(Self.horizon, 0.7), boss), boss), 0.0, "the flash alone")
        XCTAssertLessThan(try margin(try onAuto(master, boss), boss), 0.0, "master on auto")
        XCTAssertLessThan(try margin(try bestHand(purple, boss), boss), 0.0, "purple at its best shift point")
        XCTAssertLessThan(try margin(try bestHand(limit(Self.kaze), boss), boss), 0.0, "the car of the city at its limit")
        XCTAssertLessThan(try margin(try onAuto(purple, boss), boss), 0.0, "purple on auto")
    }

    func testEachPortKingHasTheWinsAndDefeatsThePrdNames() throws {
        let pier = "port_pier"
        XCTAssertGreaterThanOrEqual(try margin(try onLights(ecuOnly(Self.horizon, 0.3), pier), pier), Self.bossMarginS)
        XCTAssertLessThan(try margin(try onLights(stock(Self.horizon), pier), pier), 0.0)
        XCTAssertLessThan(try margin(try onLights(limit(Self.kaze), pier), pier), 0.0)
        let terminal = "port_terminal"
        XCTAssertGreaterThanOrEqual(try margin(try onLights(ecuOnly(Self.horizon, 0.5), terminal), terminal), Self.bossMarginS)
        XCTAssertGreaterThan(try margin(try onLights(limit(Self.kaze), terminal), terminal), 0.0)
        XCTAssertLessThan(try margin(try onLights(ecuOnly(Self.horizon, 0.3), terminal), terminal), 0.0)
        XCTAssertLessThan(try margin(try onAuto(ecuOnly(Self.horizon, 0.5), terminal), terminal), 0.0)
        let overpass = "port_overpass"
        XCTAssertGreaterThanOrEqual(try margin(try onLights(ecuOnly(Self.horizon, 0.5), overpass), overpass), Self.bossMarginS)
        XCTAssertLessThan(try margin(try onLights(ecuOnly(Self.horizon, 0.3), overpass), overpass), 0.0)
        XCTAssertLessThan(try margin(try onLights(limit(Self.kaze), overpass), overpass), 0.0)
    }
}
