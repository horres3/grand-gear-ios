import Foundation

private let msPerMinute: Int64 = 60_000

func isCampaignId(_ text: String) -> Bool {
    !text.isEmpty && text.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" }
}

private func plain(_ text: String) -> Bool {
    text.unicodeScalars.allSatisfy { $0 != "\"" && $0 != "\\" && $0.value >= 32 }
}

private func javaLong(_ value: Double) -> Int64 {
    if value.isNaN { return 0 }
    if value >= 9_223_372_036_854_775_807.0 { return .max }
    if value <= -9_223_372_036_854_775_808.0 { return .min }
    return Int64(value)
}

public struct EngineSetup: Equatable {
    public static let factorySetup = EngineSetup(checked: [:])

    public let quality: [String: Double]

    private init(checked: [String: Double]) {
        quality = checked
    }

    public init(quality: [String: Double] = [:]) throws {
        try require(quality.values.allSatisfy { $0 > 0 && $0 <= 1 }, "engine setup: quality must be in (0, 1]")
        self.quality = quality
    }

    public var factory: Bool { quality.isEmpty }
}

public enum CampaignDistance: String, CaseIterable, Equatable {
    case half
    case mile

    public var meters: Double {
        switch self {
        case .half: return Sim.halfMileM
        case .mile: return Sim.mileM
        }
    }
}

public struct CampaignRace: Equatable {
    public let id: String
    public let carId: String
    public let paint: String
    public let distance: CampaignDistance
    public let ecuShare: Double
    public let gearboxShare: Double
    public let suspensionShare: Double
    public let bonus: Int
    public let prizeCar: String?
    public let repeatReward: Int
    public let onlyCar: String?
    public let works: [String: Double]
    public let engine: EngineSetup

    public init(
        id: String, carId: String, paint: String, distance: CampaignDistance, ecuShare: Double, gearboxShare: Double, suspensionShare: Double,
        bonus: Int, prizeCar: String?, repeatReward: Int, onlyCar: String? = nil, works: [String: Double] = [:]
    ) throws {
        try require(isCampaignId(id), "campaign: bad race id \(id)")
        try require(onlyCar.map(isCampaignId) ?? true, "campaign: race \(id) has a bad onlyCar")
        try require(works.values.allSatisfy { $0 > 0 && $0 <= 1 }, "campaign: race \(id) has a work quality outside (0, 1]")
        for share in [ecuShare, gearboxShare, suspensionShare] {
            try require(share >= 0.0 && share <= 1.0, "campaign: race \(id) has a share outside 0..1")
        }
        try require(bonus >= 0, "campaign: race \(id) has a negative bonus")
        try require(repeatReward >= 0, "campaign: race \(id) has a negative repeat reward")
        self.id = id
        self.carId = carId
        self.paint = paint
        self.distance = distance
        self.ecuShare = ecuShare
        self.gearboxShare = gearboxShare
        self.suspensionShare = suspensionShare
        self.bonus = bonus
        self.prizeCar = prizeCar
        self.repeatReward = repeatReward
        self.onlyCar = onlyCar
        self.works = works
        engine = try EngineSetup(quality: works)
    }
}

public struct CampaignMap: Equatable {
    public let id: String
    public let raceIds: [String]
    public let side: Bool

    public init(id: String, raceIds: [String], side: Bool = false) throws {
        try require(isCampaignId(id), "campaign: bad map id \(id)")
        try require(!raceIds.isEmpty, "campaign: map \(id) has no races")
        self.id = id
        self.raceIds = raceIds
        self.side = side
    }
}

public struct CampaignConfig: Equatable {
    public let playerCar: String
    public let races: [CampaignRace]
    public let heat: HeatConfig
    public let maps: [CampaignMap]
    public let mainRaces: [Int]
    private let raceMaps: [Int]
    private let mapRaces: [[Int]]
    private let opensAfterRace: [Int?]

    public init(playerCar: String, races: [CampaignRace], heat: HeatConfig, maps: [CampaignMap]) throws {
        self.playerCar = playerCar
        self.races = races
        self.heat = heat
        self.maps = maps
        try require(!races.isEmpty, "campaign: no races")
        try require(Set(races.map(\.id)).count == races.count, "campaign: race ids repeat")
        try require(!maps.isEmpty, "campaign: no maps")
        try require(!maps[0].side, "campaign: the first map must be a main one")
        var seen = Set<String>()
        for map in maps where !seen.insert(map.id).inserted {
            throw SimError("campaign: map id \(map.id) repeats")
        }
        let index = { (id: String) in races.firstIndex { $0.id == id } ?? -1 }
        let listed = maps.flatMap(\.raceIds)
        for id in listed { try require(index(id) >= 0, "campaign: a map names an unknown race \(id)") }
        for race in races {
            let times = listed.filter { $0 == race.id }.count
            try require(times > 0, "campaign: race \(race.id) is outside every map")
            try require(times == 1, "campaign: race \(race.id) is listed in the maps more than once")
        }
        let mapRaces = maps.map { $0.raceIds.map(index) }
        let mainRaces = maps.indices.filter { !maps[$0].side }.flatMap { mapRaces[$0] }
        try require(mainRaces == Array(mainRaces.indices), "campaign: the main maps must list their races in the order they open, ahead of every side race")
        for (m, map) in maps.enumerated() {
            try require(mapRaces[m] == mapRaces[m].sorted(), "campaign: map \(map.id) must list its races in the order they open")
            let prized = map.raceIds.filter { races[index($0)].prizeCar != nil }
            if map.side {
                try require(prized.isEmpty, "campaign: the side map \(map.id) must have no prize race")
            } else {
                try require(!prized.isEmpty, "campaign: map \(map.id) has no boss with a prize car")
                try require(prized == [map.raceIds.last!], "campaign: the boss of map \(map.id) must be its only prize race and the last one")
            }
        }
        var raceMaps = Array(repeating: 0, count: races.count)
        var opensAfter = [Int?](repeating: nil, count: races.count)
        var boss: Int?
        for (m, map) in maps.enumerated() {
            var before = boss
            for race in mapRaces[m] {
                raceMaps[race] = m
                opensAfter[race] = before
                before = race
            }
            if !map.side { boss = mapRaces[m].last }
        }
        self.mapRaces = mapRaces
        self.mainRaces = mainRaces
        self.raceMaps = raceMaps
        opensAfterRace = opensAfter
    }

    public func indexOf(_ id: String) -> Int {
        races.firstIndex { $0.id == id } ?? -1
    }

    public func mapOfRace(_ race: Int) throws -> Int {
        try require(races.indices.contains(race), "campaign: no race \(race)")
        return raceMaps[race]
    }

    public func racesOfMap(_ map: Int) throws -> [Int] {
        try require(maps.indices.contains(map), "campaign: no map \(map)")
        return mapRaces[map]
    }

    public func opensAfter(_ race: Int) throws -> Int? {
        try require(races.indices.contains(race), "campaign: no race \(race)")
        return opensAfterRace[race]
    }

    public func isBoss(_ race: Int) throws -> Bool {
        let map = try mapOfRace(race)
        return !maps[map].side && race == mapRaces[map].last
    }

    public func mainMaps() throws -> CampaignConfig {
        let kept = maps.filter { !$0.side }
        let ids = Set(kept.flatMap(\.raceIds))
        return try CampaignConfig(playerCar: playerCar, races: races.filter { ids.contains($0.id) }, heat: heat, maps: kept)
    }

    public func check(cars: Set<String>, works: EngineWorksConfig, aspirated: Set<String> = []) throws {
        try require(cars.contains(playerCar), "campaign: the player car \(playerCar) is unknown")
        for race in races {
            for car in [race.carId, race.prizeCar, race.onlyCar].compactMap({ $0 }) {
                try require(cars.contains(car), "campaign: race \(race.id) names an unknown car \(car)")
            }
            _ = try works.change(race.engine)
            let alien = try race.engine.quality.keys.sorted().filter { !(try works.work($0).fits(aspirated: aspirated.contains(race.carId))) }
            try require(alien.isEmpty, "campaign: the works \(kotlinList(alien)) of race \(race.id) do not fit the engine of \(race.carId)")
        }
    }

    public func firstMaps(_ count: Int) throws -> CampaignConfig {
        try require(count >= 1 && count <= maps.count, "campaign: there are \(maps.count) maps, not \(count)")
        let kept = Array(maps.prefix(count))
        let ids = Set(kept.flatMap(\.raceIds))
        return try CampaignConfig(playerCar: playerCar, races: races.filter { ids.contains($0.id) }, heat: heat, maps: kept)
    }
}

public enum CampaignLoader {
    public static func fromJson(_ text: String) throws -> CampaignConfig {
        guard let root = try Json.parse(text).object else { throw SimError("campaign: the root must be an object") }
        func given(_ from: [String: JsonValue], _ key: String) -> JsonValue? {
            guard let value = from[key], !value.isNull else { return nil }
            return value
        }
        func string(_ from: [String: JsonValue], _ key: String) throws -> String {
            guard let value = from[key]?.string else { throw SimError("campaign: \(key) is missing") }
            return value
        }
        func share(_ from: [String: JsonValue], _ key: String) throws -> Double {
            guard let value = from[key]?.number else { throw SimError("campaign: \(key) is missing") }
            return value
        }
        func whole(_ from: [String: JsonValue], _ key: String) throws -> Int {
            guard let value = from[key]?.number else { throw SimError("campaign: \(key) is missing") }
            try require(value == value.rounded(.toNearestOrEven), "campaign: \(key) must be a whole number")
            return javaInt(value)
        }
        func car(_ from: [String: JsonValue], _ key: String) throws -> String? {
            guard let value = given(from, key) else { return nil }
            guard let id = value.string else { throw SimError("campaign: \(key) must be a car id") }
            return id
        }
        guard let raceList = root["races"]?.array else { throw SimError("campaign: races is missing") }
        let races = try raceList.map { item -> CampaignRace in
            guard let race = item.object else { throw SimError("campaign: a race must be an object") }
            guard let distance = CampaignDistance(rawValue: try string(race, "distance")) else { throw SimError("campaign: distance must be half or mile") }
            var works: [String: Double] = [:]
            if let value = given(race, "works") {
                guard let list = value.object else { throw SimError("campaign: works must be an object") }
                for (work, quality) in list {
                    guard let q = quality.number else { throw SimError("campaign: the quality of \(work) must be a number") }
                    works[work] = q
                }
            }
            return try CampaignRace(
                id: string(race, "id"),
                carId: string(race, "car"),
                paint: string(race, "paint"),
                distance: distance,
                ecuShare: share(race, "ecu"),
                gearboxShare: share(race, "gearbox"),
                suspensionShare: share(race, "suspension"),
                bonus: whole(race, "bonus"),
                prizeCar: car(race, "prizeCar"),
                repeatReward: whole(race, "repeatReward"),
                onlyCar: car(race, "onlyCar"),
                works: works
            )
        }
        guard let heat = root["heat"]?.object else { throw SimError("campaign: heat is missing") }
        func minutes(_ key: String) throws -> Int64 {
            let value = try whole(heat, key)
            try require(value >= 0, "campaign: \(key) must not be negative")
            return Int64(value) * msPerMinute
        }
        guard let mapList = root["maps"]?.array else { throw SimError("campaign: maps is missing") }
        let maps = try mapList.map { item -> CampaignMap in
            guard let map = item.object else { throw SimError("campaign: a map must be an object") }
            guard let ids = map["races"]?.array else { throw SimError("campaign: races of a map is missing") }
            var side = false
            if let value = given(map, "side") {
                guard let flag = value.bool else { throw SimError("campaign: side must be true or false") }
                side = flag
            }
            return try CampaignMap(
                id: string(map, "id"),
                raceIds: ids.map { guard let id = $0.string else { throw SimError("campaign: a map must list race ids") }; return id },
                side: side
            )
        }
        let playerCar = try string(root, "playerCar")
        return try CampaignConfig(
            playerCar: playerCar, races: races, heat: HeatConfig(windowMs: minutes("windowMinutes"), cooldownMs: minutes("cooldownMinutes")), maps: maps
        )
    }
}

public enum ShareBuild {
    public static func car(
        _ base: CarConfig, ecuShare: Double, gearboxShare: Double, suspensionShare: Double, tune: TuneConfig, suspension: SuspensionConfig
    ) throws -> CarConfig {
        var geared = try GearboxCheck.withShare(try flashed(base, ecuShare: ecuShare, tune: tune), share: gearboxShare)
        geared.suspension = try SuspensionCheck.shareSetup(geared, suspension, share: suspensionShare)
        return try ShiftSearch.lit(geared, suspension: suspension)
    }

    public static func flashed(_ base: CarConfig, ecuShare: Double, tune: TuneConfig) throws -> CarConfig {
        var factory = base
        factory.ecu = .neutral
        return ecuShare > 0.0 ? try TuneCheck.withTune(factory, tune, try TuneCheck.shareTune(factory, tune, share: ecuShare)) : factory
    }

    public static func opponent(
        _ race: CampaignRace, cars: [String: CarConfig], tune: TuneConfig, suspension: SuspensionConfig, works: EngineWorksConfig? = nil
    ) throws -> CarConfig {
        guard let base = cars[race.carId] else { throw SimError("campaign: race \(race.id) names an unknown car \(race.carId)") }
        var built = base
        if !race.engine.factory {
            guard let works else { throw SimError("campaign: race \(race.id) needs the engine works catalogue") }
            built = try EngineBuild.car(base, works, race.engine)
        }
        return try car(
            built, ecuShare: race.ecuShare, gearboxShare: race.gearboxShare, suspensionShare: race.suspensionShare, tune: tune, suspension: suspension
        )
    }

    public static func opponentTime(
        _ race: CampaignRace, cars: [String: CarConfig], tune: TuneConfig, suspension: SuspensionConfig, works: EngineWorksConfig? = nil
    ) throws -> Double {
        try time(try opponent(race, cars: cars, tune: tune, suspension: suspension, works: works), race, suspension: suspension)
    }

    public static func time(_ opponent: CarConfig, _ race: CampaignRace, suspension: SuspensionConfig) throws -> Double {
        guard let time = try simulate(opponent, RaceInput(), distanceM: race.distance.meters, suspension: suspension).timeFinish else {
            throw SimError("campaign: the opponent of \(race.id) never finishes")
        }
        return time
    }
}

public struct HeatConfig: Equatable {
    public let windowMs: Int64
    public let cooldownMs: Int64

    public init(windowMs: Int64, cooldownMs: Int64) throws {
        try require(windowMs >= 0 && cooldownMs >= 0, "campaign: heat times must not be negative")
        self.windowMs = windowMs
        self.cooldownMs = cooldownMs
    }
}

public enum EngineState: Equatable {
    case cold
    case hot
    case cooling
}

public struct CarHeat: Equatable {
    public let hotUntilMs: Int64
    public let coolUntilMs: Int64
    public let warned: Bool

    public init(hotUntilMs: Int64, coolUntilMs: Int64, warned: Bool) throws {
        try require(hotUntilMs >= 0 && coolUntilMs >= 0, "campaign save: heat times must not be negative")
        self.hotUntilMs = hotUntilMs
        self.coolUntilMs = coolUntilMs
        self.warned = warned
    }

    fileprivate init(checkedHot: Int64, cool: Int64, warned: Bool) {
        hotUntilMs = checkedHot
        coolUntilMs = cool
        self.warned = warned
    }
}

public final class EngineHeat {
    public let config: HeatConfig
    private var cars: [String: CarHeat] = [:]

    public init(_ config: HeatConfig) {
        self.config = config
    }

    private static func clamp(_ value: Int64, _ high: Int64) -> Int64 {
        Swift.min(Swift.max(value, 0), high)
    }

    public func hotLeftMs(_ carId: String, _ nowMs: Int64) -> Int64 {
        cars[carId].map { EngineHeat.clamp($0.hotUntilMs &- nowMs, config.windowMs) } ?? 0
    }

    public func coolingLeftMs(_ carId: String, _ nowMs: Int64) -> Int64 {
        cars[carId].map { EngineHeat.clamp($0.coolUntilMs &- nowMs, config.cooldownMs) } ?? 0
    }

    public func state(_ carId: String, _ nowMs: Int64) -> EngineState {
        if coolingLeftMs(carId, nowMs) > 0 { return .cooling }
        if hotLeftMs(carId, nowMs) > 0 { return .hot }
        return .cold
    }

    public func needsWarning(_ carId: String, _ nowMs: Int64) -> Bool {
        state(carId, nowMs) == .hot && cars[carId]?.warned == false
    }

    public func accept(_ carId: String, _ nowMs: Int64) {
        guard let heat = cars[carId] else { return }
        if state(carId, nowMs) == .hot { cars[carId] = CarHeat(checkedHot: heat.hotUntilMs, cool: heat.coolUntilMs, warned: true) }
    }

    @discardableResult
    public func won(_ carId: String, hotStart: Bool, _ nowMs: Int64) -> EngineState {
        if state(carId, nowMs) != .cooling {
            cars[carId] = hotStart
                ? CarHeat(checkedHot: 0, cool: nowMs &+ config.cooldownMs, warned: false)
                : CarHeat(checkedHot: nowMs &+ config.windowMs, cool: 0, warned: false)
        }
        return state(carId, nowMs)
    }

    public func tick(_ nowMs: Int64) {
        for (id, heat) in cars {
            let hot = Swift.min(heat.hotUntilMs, nowMs &+ config.windowMs)
            let cool = Swift.min(heat.coolUntilMs, nowMs &+ config.cooldownMs)
            if hot != heat.hotUntilMs || cool != heat.coolUntilMs { cars[id] = CarHeat(checkedHot: hot, cool: cool, warned: heat.warned) }
        }
    }

    public func snapshot() -> [String: CarHeat] { cars }

    public func restore(_ from: [String: CarHeat]) {
        cars = from
    }
}

public enum StopState: Equatable {
    case locked
    case open
    case won
}

public struct CampaignWin: Equatable {
    public let firstWin: Bool
    public let bonus: Int
    public let prizeCar: String?
    public let marginS: Double
    public let unpaid: Bool
    public let box: BoxGrant?

    public init(firstWin: Bool, bonus: Int, prizeCar: String?, marginS: Double, unpaid: Bool = false, box: BoxGrant? = nil) {
        self.firstWin = firstWin
        self.bonus = bonus
        self.prizeCar = prizeCar
        self.marginS = marginS
        self.unpaid = unpaid
        self.box = box
    }
}

public enum CampaignOutcome: Equatable {
    case won(CampaignWin)
    case lost(marginS: Double)
    case locked

    public var win: CampaignWin? {
        if case let .won(win) = self { return win }
        return nil
    }
}

public struct CampaignSnapshot: Equatable {
    public let won: [String]
    public let best: [String: Double]
    public let carStop: Int
    public let heat: [String: CarHeat]

    public init(won: [String], best: [String: Double], carStop: Int, heat: [String: CarHeat] = [:]) {
        self.won = won
        self.best = best
        self.carStop = carStop
        self.heat = heat
    }
}

public enum RacePay {
    @discardableResult
    public static func free(_ economy: Economy, _ opId: String, _ today: Int64) -> Int {
        economy.rewardRace(opId, economy.config.freeRaceReward, today)
    }

    @discardableResult
    public static func duel(_ economy: Economy, _ opId: String, _ outcome: CampaignOutcome?, _ race: CampaignRace, _ today: Int64) -> Int {
        guard let win = outcome?.win else { return 0 }
        if win.firstWin { return economy.rewardFirstWin(opId) }
        if win.unpaid { return 0 }
        return economy.rewardRace(opId, race.repeatReward, today)
    }

    public static func firstWinTotal(_ economy: Economy, _ race: CampaignRace) -> Int {
        economy.config.firstWinReward + race.bonus
    }
}

public final class Campaign {
    public static let maxLaterRaces = 64

    public let config: CampaignConfig
    public let heat: EngineHeat
    public private(set) var carStop = 0
    private var wonRaces: [Bool]
    private var bestTimes: [Double]
    private var laterWon: [String] = []
    private var laterBest: [String: Double] = [:]

    public init(_ config: CampaignConfig) {
        self.config = config
        heat = EngineHeat(config.heat)
        wonRaces = Array(repeating: false, count: config.races.count)
        bestTimes = Array(repeating: .nan, count: config.races.count)
    }

    public var size: Int { wonRaces.count }

    public var wins: Int { wonRaces.filter { $0 }.count }

    public var mapCount: Int { config.maps.count }

    public func mapWins(_ map: Int) throws -> Int {
        try config.racesOfMap(map).filter { wonRaces[$0] }.count
    }

    public func mapState(_ map: Int) throws -> StopState {
        let races = try config.racesOfMap(map)
        if races.allSatisfy({ wonRaces[$0] }) { return .won }
        if try state(races[0]) == .locked { return .locked }
        return .open
    }

    public func targetMap() throws -> Int {
        try config.mapOfRace(targetStop())
    }

    public func state(_ index: Int) throws -> StopState {
        guard wonRaces.indices.contains(index) else { throw SimError("campaign: no race \(index)") }
        if wonRaces[index] { return .won }
        guard let after = try config.opensAfter(index) else { return .open }
        return wonRaces[after] ? .open : .locked
    }

    public func best(_ index: Int) -> Double? {
        bestTimes[index].isNaN ? nil : bestTimes[index]
    }

    public func targetStop() -> Int {
        config.mainRaces.first { !wonRaces[$0] } ?? config.mainRaces[config.mainRaces.count - 1]
    }

    public func carArrived() {
        carStop = targetStop()
    }

    public func finish(_ index: Int, playerTime: Double, opponentTime: Double, economy: Economy) throws -> CampaignOutcome {
        try require(
            playerTime.isFinite && playerTime > 0 && opponentTime.isFinite && opponentTime > 0, "campaign: times must be positive"
        )
        if try state(index) == .locked { return .locked }
        let margin = opponentTime - playerTime
        if playerTime >= opponentTime { return .lost(marginS: margin) }
        if bestTimes[index].isNaN || playerTime < bestTimes[index] { bestTimes[index] = playerTime }
        if wonRaces[index] { return .won(CampaignWin(firstWin: false, bonus: 0, prizeCar: nil, marginS: margin)) }
        wonRaces[index] = true
        let race = config.races[index]
        let bonus = economy.addCredits("campaign:\(race.id):bonus", race.bonus)
        let prize = race.prizeCar.flatMap { economy.grantCar("campaign:\(race.id):car", $0) ? $0 : nil }
        return .won(CampaignWin(firstWin: true, bonus: bonus, prizeCar: prize, marginS: margin))
    }

    public func finish(
        _ index: Int, playerTime: Double, opponentTime: Double, economy: Economy, carId: String, startMs: Int64, nowMs: Int64
    ) throws -> CampaignOutcome {
        let only = config.races.indices.contains(index) ? config.races[index].onlyCar : nil
        try require(only == nil || only == carId, "campaign: race \(index) runs on \(only ?? "null") only, not on \(carId)")
        let start = heat.state(carId, startMs)
        let outcome = try finish(index, playerTime: playerTime, opponentTime: opponentTime, economy: economy)
        guard let win = outcome.win else { return outcome }
        if win.firstWin {
            if try !config.isBoss(index) { return outcome }
            let box = economy.grantBox("campaign:\(config.races[index].id):box", .gold, nowMs)
            return .won(CampaignWin(firstWin: true, bonus: win.bonus, prizeCar: win.prizeCar, marginS: win.marginS, box: box))
        }
        if start == .cooling { return .won(CampaignWin(firstWin: false, bonus: win.bonus, prizeCar: win.prizeCar, marginS: win.marginS, unpaid: true)) }
        heat.won(carId, hotStart: start == .hot, nowMs)
        return outcome
    }

    public func needsWarning(_ index: Int, carId: String, nowMs: Int64) throws -> Bool {
        try state(index) == .won && heat.needsWarning(carId, nowMs)
    }

    public func unpaidLeftMs(_ index: Int, carId: String, nowMs: Int64) throws -> Int64 {
        try state(index) == .won ? heat.coolingLeftMs(carId, nowMs) : 0
    }

    public func snapshot() -> CampaignSnapshot {
        var best: [String: Double] = [:]
        for i in config.races.indices where !bestTimes[i].isNaN { best[config.races[i].id] = bestTimes[i] }
        best.merge(laterBest) { $1 }
        return CampaignSnapshot(
            won: config.races.indices.filter { wonRaces[$0] }.map { config.races[$0].id } + laterWon, best: best, carStop: carStop, heat: heat.snapshot()
        )
    }

    private func later(_ id: String) -> Bool {
        config.indexOf(id) < 0 && isCampaignId(id)
    }

    public func restore(_ from: CampaignSnapshot) throws {
        try require(from.best.values.allSatisfy { $0.isFinite && $0 > 0 }, "campaign save: bad best time")
        try require(from.carStop >= 0, "campaign save: bad car stop")
        wonRaces = Array(repeating: false, count: config.races.count)
        bestTimes = Array(repeating: .nan, count: config.races.count)
        for id in from.won {
            let i = config.indexOf(id)
            if i >= 0 { wonRaces[i] = true }
        }
        for (id, time) in from.best {
            let i = config.indexOf(id)
            if i >= 0 { bestTimes[i] = time }
        }
        var seen = Set<String>()
        laterWon = Array(from.won.filter { later($0) && seen.insert($0).inserted }.prefix(Campaign.maxLaterRaces))
        laterBest = from.best.filter { laterWon.contains($0.key) }
        carStop = Swift.min(from.carStop, targetStop())
        heat.restore(from.heat)
    }
}

public enum CampaignSave {
    private static func quoted(_ text: String) throws -> String {
        try require(plain(text), "campaign save: bad characters in \(text)")
        return "\"\(text)\""
    }

    public static func toJson(_ s: CampaignSnapshot) throws -> String {
        let won = try s.won.map(quoted).joined(separator: ",")
        let best = try s.best.sorted { $0.key < $1.key }.map { "\(try quoted($0.key)):\($0.value)" }.joined(separator: ",")
        let heat = try s.heat.sorted { $0.key < $1.key }.map {
            "\(try quoted($0.key)):{\"hotUntil\":\($0.value.hotUntilMs),\"coolUntil\":\($0.value.coolUntilMs),\"warned\":\($0.value.warned)}"
        }.joined(separator: ",")
        return "{\"won\":[\(won)],\"best\":{\(best)},\"carStop\":\(s.carStop),\"heat\":{\(heat)}}"
    }

    private static func time(_ from: [String: JsonValue], _ key: String, _ carId: String) throws -> Int64 {
        guard let value = from[key]?.number else { throw SimError("campaign save: \(key) of \(carId) must be a number") }
        try require(value == value.rounded(.toNearestOrEven) && value >= 0.0, "campaign save: \(key) of \(carId) must be a whole number of ms")
        return javaLong(value)
    }

    public static func fromMap(_ root: [String: JsonValue]) throws -> CampaignSnapshot {
        guard let wonList = root["won"]?.array else { throw SimError("campaign save: won is missing") }
        let won = try wonList.map { item -> String in
            guard let id = item.string else { throw SimError("campaign save: won must hold race ids") }
            return id
        }
        guard let bestMap = root["best"]?.object else { throw SimError("campaign save: best is missing") }
        var best: [String: Double] = [:]
        for (id, value) in bestMap {
            guard let time = value.number else { throw SimError("campaign save: best of \(id) must be a number") }
            best[id] = time
        }
        guard let stop = root["carStop"]?.number else { throw SimError("campaign save: carStop is missing") }
        try require(stop == stop.rounded(.toNearestOrEven), "campaign save: carStop must be a whole number")
        var heat: [String: CarHeat] = [:]
        if let value = root["heat"], !value.isNull {
            guard let cars = value.object else { throw SimError("campaign save: heat must be an object") }
            for (id, item) in cars {
                try require(plain(id), "campaign save: bad characters in a heat car id")
                guard let car = item.object else { throw SimError("campaign save: heat of \(id) must be an object") }
                guard let warned = car["warned"]?.bool else { throw SimError("campaign save: warned of \(id) must be true or false") }
                heat[id] = try CarHeat(hotUntilMs: time(car, "hotUntil", id), coolUntilMs: time(car, "coolUntil", id), warned: warned)
            }
        }
        return CampaignSnapshot(won: won, best: best, carStop: javaInt(stop), heat: heat)
    }
}
