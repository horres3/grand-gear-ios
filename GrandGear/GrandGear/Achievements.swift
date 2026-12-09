import Foundation
import GrandGearSim

enum AchievementCounter: String, CaseIterable {
    case purple
    case lights
}

enum Achievement: String, CaseIterable {
    case rematch
    case docks
    case ring
    case boss
    case allPurple = "all_purple"
    case flawlessRunIn = "flawless_run_in"
    case masterFlash = "master_flash"
    case deadOn = "dead_on"
    case purpleTouch = "purple_touch"
    case cleanRun = "clean_run"
    case lights100 = "lights_100"
    case epicPart = "epic_part"
    case kazeHalf = "kaze_half"
    case horizonMile = "horizon_mile"
    case kazeLimit = "kaze_limit"
    case portBoss = "port_boss"
    case airfieldBoss = "airfield_boss"
    case saltBoss = "salt_boss"

    var counter: AchievementCounter? {
        switch self {
        case .purpleTouch: return .purple
        case .lights100: return .lights
        default: return nil
        }
    }

    var incremental: Bool { counter != nil }
}

struct RecordGoal: Equatable {
    let achievement: Achievement
    let carId: String
    let distanceM: Double
    let underS: Double
}

struct AchievementConfig: Equatable {
    private static let maxSteps = 10_000
    private static let ownRules: Set<Achievement> = [.allPurple, .flawlessRunIn, .masterFlash, .deadOn, .cleanRun, .epicPart]

    let kings: [String: Achievement]
    let steps: [Achievement: Int]
    let masterPercent: Int
    let deadOnPercent: Int
    let cleanRunShifts: Int
    let records: [RecordGoal]

    init(kings: [String: Achievement], steps: [Achievement: Int], masterPercent: Int, deadOnPercent: Int, cleanRunShifts: Int, records: [RecordGoal]) throws {
        guard Set(kings.values).count == kings.count, !kings.values.contains(where: \.incremental) else {
            throw SimError("achievements: each king needs its own standard achievement")
        }
        guard Set(steps.keys) == Set(Achievement.allCases.filter(\.incremental)) else { throw SimError("achievements: every incremental achievement needs its steps") }
        guard steps.values.allSatisfy({ (1...AchievementConfig.maxSteps).contains($0) }) else {
            throw SimError("achievements: steps must be 1 to \(AchievementConfig.maxSteps)")
        }
        guard (1...100).contains(masterPercent), (1...100).contains(deadOnPercent) else { throw SimError("achievements: percents must be 1 to 100") }
        guard cleanRunShifts >= 1 else { throw SimError("achievements: a clean run needs at least one shift") }
        guard Set(records.map(\.achievement)).count == records.count, !records.contains(where: { $0.achievement.incremental }) else {
            throw SimError("achievements: each record needs its own standard achievement")
        }
        guard records.allSatisfy({ $0.underS > 0 }) else { throw SimError("achievements: a record time must be positive") }
        guard !(Array(kings.values) + records.map(\.achievement)).contains(where: { AchievementConfig.ownRules.contains($0) }) else {
            throw SimError("achievements: kings and records cannot reuse an achievement with its own rule")
        }
        self.kings = kings
        self.steps = steps
        self.masterPercent = masterPercent
        self.deadOnPercent = deadOnPercent
        self.cleanRunShifts = cleanRunShifts
        self.records = records
    }
}

enum AchievementLoader {
    static func fromJson(_ text: String, masterShare: Double) throws -> AchievementConfig {
        guard let root = try Json.parse(text).object else { throw SimError("achievements: the root must be an object") }
        func achievement(_ value: JsonValue?) throws -> Achievement {
            guard let id = value?.string, let a = Achievement(rawValue: id) else { throw SimError("achievements: unknown achievement \(value.map { "\($0)" } ?? "null")") }
            return a
        }
        func whole(_ from: [String: JsonValue], _ key: String) throws -> Int {
            guard let v = from[key]?.number else { throw SimError("achievements: \(key) is missing") }
            guard v == v.rounded(), let n = Int(exactly: v) else { throw SimError("achievements: \(key) must be a whole number") }
            return n
        }
        guard let kingMap = root["kings"]?.object else { throw SimError("achievements: kings is missing") }
        let kings = try kingMap.mapValues { try achievement($0) }
        guard let stepMap = root["steps"]?.object else { throw SimError("achievements: steps is missing") }
        let steps = Dictionary(uniqueKeysWithValues: try stepMap.keys.map { id in (try achievement(.string(id)), try whole(stepMap, id)) })
        let distances = ["half": Sim.halfMileM, "mile": Sim.mileM]
        guard let list = root["records"]?.array else { throw SimError("achievements: records is missing") }
        let records = try list.map { item -> RecordGoal in
            guard let r = item.object else { throw SimError("achievements: a record must be an object") }
            guard let car = r["car"]?.string else { throw SimError("achievements: a record needs a car") }
            guard let distance = r["distance"]?.string.flatMap({ distances[$0] }) else { throw SimError("achievements: a record distance must be half or mile") }
            guard let under = r["underS"]?.number else { throw SimError("achievements: a record needs underS") }
            return RecordGoal(achievement: try achievement(r["id"]), carId: car, distanceM: distance, underS: under)
        }
        return try AchievementConfig(
            kings: kings, steps: steps, masterPercent: ShareBands.percent(masterShare), deadOnPercent: try whole(root, "deadOnPercent"),
            cleanRunShifts: try whole(root, "cleanRunShifts"), records: records
        )
    }
}

struct AchievementState: Equatable {
    static let empty = AchievementState()

    private(set) var counts: [AchievementCounter: Int] = [:]
    private(set) var done: Set<Achievement> = []

    init(counts: [AchievementCounter: Int] = [:], done: Set<Achievement> = []) {
        self.counts = counts.filter { $0.value > 0 }
        self.done = done
    }

    var isEmpty: Bool { counts.isEmpty && done.isEmpty }

    func count(_ counter: AchievementCounter) -> Int { counts[counter] ?? 0 }

    func add(_ counter: AchievementCounter, _ by: Int) -> AchievementState {
        guard by > 0 else { return self }
        var next = self
        next.counts[counter] = count(counter) + by
        return next
    }

    func earn<S: Sequence>(_ earned: S) -> AchievementState where S.Element == Achievement {
        var next = self
        next.done.formUnion(earned)
        return next
    }
}

enum AchievementSave {
    static func toJson(_ state: AchievementState) -> String {
        let counts = AchievementCounter.allCases.filter { state.count($0) > 0 }.map { "\"\($0.rawValue)\":\(state.count($0))" }.joined(separator: ",")
        let done = Achievement.allCases.filter { state.done.contains($0) }.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
        return "{\"counts\":{\(counts)},\"done\":[\(done)]}"
    }

    static func fromMap(_ map: [String: JsonValue]) throws -> AchievementState {
        if map.isEmpty { return .empty }
        guard let counts = map["counts"]?.object else { throw SimError("save: achievement counts must be an object") }
        var parsed: [AchievementCounter: Int] = [:]
        for (key, value) in counts {
            guard let counter = AchievementCounter(rawValue: key) else { continue }
            guard let n = value.number else { throw SimError("save: achievement count \(key) must be a number") }
            guard n == n.rounded(), n >= 0, n <= Double(Int32.max), let whole = Int(exactly: n) else {
                throw SimError("save: achievement count \(key) must be a whole number")
            }
            if whole > 0 { parsed[counter] = whole }
        }
        guard let list = map["done"]?.array else { throw SimError("save: achievements done must be a list") }
        let done = try list.compactMap { value -> Achievement? in
            guard let id = value.string else { throw SimError("save: achievements done must hold ids") }
            return Achievement(rawValue: id)
        }
        return AchievementState(counts: parsed, done: Set(done))
    }
}

struct CarProgress: Equatable {
    let carId: String
    let owned: Bool
    let ecuPercent: Int
    let gearPercent: Int
    let suspensionPercent: Int
}

struct ProgressFacts {
    let kingsWon: [String]
    let cars: [CarProgress]
    let epicParts: Int
}

struct RaceFacts {
    let carId: String
    let owned: Bool
    let distanceM: Double
    let timeS: Double?
    let lesson: Bool
    let manualUps: Int
    let lampUps: Int
    let autoUsed: Bool
}

struct AchievementProgress: Equatable {
    let achievement: Achievement
    let steps: Int
    let unlocked: Bool
}

struct AchievementRules {
    let config: AchievementConfig

    func derived(_ facts: ProgressFacts) -> Set<Achievement> {
        var out = Set(facts.kingsWon.compactMap { config.kings[$0] })
        for car in facts.cars where car.owned {
            let purple = ShareBands.purplePercent
            if car.ecuPercent >= purple && car.gearPercent >= purple && car.suspensionPercent >= purple { out.insert(.allPurple) }
            if car.ecuPercent >= config.masterPercent { out.insert(.masterFlash) }
            if car.suspensionPercent >= config.deadOnPercent { out.insert(.deadOn) }
        }
        if facts.epicParts > 0 { out.insert(.epicPart) }
        return out
    }

    func race(_ state: AchievementState, _ race: RaceFacts) -> AchievementState {
        guard !race.lesson, let time = race.timeS else { return state }
        var earned: [Achievement] = []
        if !race.autoUsed && race.manualUps >= config.cleanRunShifts && race.lampUps == race.manualUps { earned.append(.cleanRun) }
        if race.owned {
            for goal in config.records where goal.carId == race.carId && goal.distanceM == race.distanceM && time < goal.underS { earned.append(goal.achievement) }
        }
        return state.add(.lights, race.lampUps).earn(earned)
    }

    func flash(_ state: AchievementState, _ outcome: FlashOutcome) -> AchievementState {
        outcome == .purple ? state.add(.purple, 1) : state
    }

    func gearbox(_ state: AchievementState, hits: [FlashZone], shifts: Int) -> AchievementState {
        let purple = hits.filter { $0 == .purple }.count
        let next = state.add(.purple, purple)
        return shifts > 0 && purple == shifts ? next.earn([.flawlessRunIn]) : next
    }

    func merge(_ state: AchievementState, _ zone: MergeZone, _ tier: PartTier?) -> AchievementState {
        let next = zone == .purple ? state.add(.purple, 1) : state
        return tier == .epic ? next.earn([.epicPart]) : next
    }

    func progress(_ state: AchievementState, _ facts: ProgressFacts) -> [AchievementProgress] {
        let derived = derived(facts)
        return Achievement.allCases.map { a in
            guard let counter = a.counter, let total = config.steps[a] else {
                return AchievementProgress(achievement: a, steps: 0, unlocked: state.done.contains(a) || derived.contains(a))
            }
            let steps = Swift.min(state.count(counter), total)
            return AchievementProgress(achievement: a, steps: steps, unlocked: steps >= total)
        }
    }
}

struct ShiftTally {
    private(set) var manual = 0
    private(set) var onLights = 0
    private(set) var auto = false

    mutating func stepped(gearBefore: Int, gearAfter: Int, requested: Int, steadyBefore: Bool) {
        guard gearAfter > gearBefore else { return }
        guard requested != 0 else {
            auto = true
            return
        }
        manual += 1
        if steadyBefore { onLights += 1 }
    }
}
