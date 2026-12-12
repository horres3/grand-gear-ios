import Foundation
import GrandGearSim

enum Hub {
    static let worldW: Float = 3700
    static let walkMargin: Float = 60
    static let skinTones = 4
    static let clothTones = 6
}

private func need(_ condition: Bool, _ message: @autoclosure () -> String) throws {
    if !condition { throw SimError(message()) }
}

enum HubPlace: CaseIterable {
    case garage, box, track

    var key: String {
        switch self {
        case .garage: return "garage"
        case .box: return "box"
        case .track: return "track"
        }
    }
}

struct HubHeadcount: Equatable {
    let walkers: Int
    let groups: [HubPlace: Int]

    init(walkers: Int, groups: [HubPlace: Int]) throws {
        try need(walkers >= 0, "hub: walkers cannot be negative")
        try need(Set(groups.keys) == Set(HubPlace.allCases), "hub: every place needs a group size")
        try need(groups.values.allSatisfy { $0 >= 0 }, "hub: a group size cannot be negative")
        try need((groups[.garage] ?? 0) >= 2, "hub: the garage needs two people to paint the tag")
        self.walkers = walkers
        self.groups = groups
    }
}

struct GraffitiTimes: Equatable {
    let walkToWall: Float
    let spray: Float
    let walkBack: Float
    let hold: Float
    let vanArrive: Float
    let workerOut: Float
    let paint: Float
    let workerBack: Float
    let vanLeave: Float
    let rest: Float
    let dry: Float

    var all: [Float] { [walkToWall, spray, walkBack, hold, vanArrive, workerOut, paint, workerBack, vanLeave, rest] }

    var cycle: Float { all.reduce(0, +) }

    init(walkToWall: Float, spray: Float, walkBack: Float, hold: Float, vanArrive: Float, workerOut: Float, paint: Float, workerBack: Float, vanLeave: Float, rest: Float, dry: Float) throws {
        self.walkToWall = walkToWall
        self.spray = spray
        self.walkBack = walkBack
        self.hold = hold
        self.vanArrive = vanArrive
        self.workerOut = workerOut
        self.paint = paint
        self.workerBack = workerBack
        self.vanLeave = vanLeave
        self.rest = rest
        self.dry = dry
        try need(all.allSatisfy { $0 > 0 }, "hub: every graffiti step needs a positive length")
        try need(dry > 0 && dry <= workerBack + vanLeave + rest, "hub: the paint must dry before the next tag")
    }
}

struct HubConfig: Equatable {
    let northern: Bool
    let dark: HubHeadcount
    let light: HubHeadcount
    let tags: [String]
    let times: GraffitiTimes

    init(northern: Bool, dark: HubHeadcount, light: HubHeadcount, tags: [String], times: GraffitiTimes) throws {
        try need(!tags.isEmpty && tags.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }, "hub: tags are missing")
        self.northern = northern
        self.dark = dark
        self.light = light
        self.tags = tags
        self.times = times
    }

    func headcount(lightTheme: Bool) -> HubHeadcount { lightTheme ? light : dark }
}

enum HubLoader {
    private static func object(_ from: [String: JsonValue], _ key: String) throws -> [String: JsonValue] {
        guard let value = from[key]?.object else { throw SimError("hub: \(key) is missing") }
        return value
    }

    private static func num(_ from: [String: JsonValue], _ key: String) throws -> Double {
        guard let value = from[key]?.number else { throw SimError("hub: \(key) is missing") }
        return value
    }

    private static func int(_ from: [String: JsonValue], _ key: String) throws -> Int {
        let value = try num(from, key)
        try need(value == value.rounded(.toNearestOrEven), "hub: \(key) must be a whole number")
        try need(value >= Double(Int32.min) && value <= Double(Int32.max), "hub: \(key) is out of range")
        return Int(value)
    }

    static func fromJson(_ text: String) throws -> HubConfig {
        guard let root = try Json.parse(text).object else { throw SimError("hub: the root must be an object") }
        let northern: Bool
        switch root["hemisphere"]?.string {
        case "north": northern = true
        case "south": northern = false
        default: throw SimError("hub: hemisphere must be north or south")
        }
        let walkers = try object(root, "walkers")
        let groups = try object(root, "groups")
        func headcount(_ theme: String) throws -> HubHeadcount {
            let g = try object(groups, theme)
            var sizes: [HubPlace: Int] = [:]
            for place in HubPlace.allCases { sizes[place] = try int(g, place.key) }
            return try HubHeadcount(walkers: try int(walkers, theme), groups: sizes)
        }
        let graffiti = try object(root, "graffiti")
        guard let tagValues = graffiti["tags"]?.array else { throw SimError("hub: tags are missing") }
        let tags = try tagValues.map { value -> String in
            guard let tag = value.string else { throw SimError("hub: a tag must be text") }
            return tag
        }
        func s(_ key: String) throws -> Float { Float(try num(graffiti, key)) }
        let times = try GraffitiTimes(
            walkToWall: s("walkToWallS"), spray: s("sprayS"), walkBack: s("walkBackS"), hold: s("holdS"), vanArrive: s("vanArriveS"),
            workerOut: s("workerOutS"), paint: s("paintS"), workerBack: s("workerBackS"), vanLeave: s("vanLeaveS"), rest: s("restS"), dry: s("dryS")
        )
        return try HubConfig(northern: northern, dark: headcount("dark"), light: headcount("light"), tags: tags, times: times)
    }
}

enum GraffitiStep: Int, CaseIterable, Comparable {
    case walkToWall, spray, walkBack, hold, vanArrive, workerOut, paint, workerBack, vanLeave, rest

    static func < (a: GraffitiStep, b: GraffitiStep) -> Bool { a.rawValue < b.rawValue }
}

struct GraffitiMoment: Equatable {
    let step: GraffitiStep
    let progress: Float
    let tag: Int
    let drawn: Float
    let covered: Float
    let wet: Float

    var rollerEdge: Bool { step == .paint }
    var vanVisible: Bool { step >= .vanArrive && step <= .vanLeave }
}

struct GraffitiCycle {
    let times: GraffitiTimes
    let tagCount: Int

    func at(_ clock: Float) -> GraffitiMoment {
        let cycle = times.cycle
        let turn = Int(Double(clock / cycle).rounded(.down))
        let t = Swift.min(Swift.max(clock - Float(turn) * cycle, 0), cycle)
        let lengths = times.all
        var start: Float = 0
        var step = GraffitiStep.rest
        var progress: Float = 1
        for (i, length) in lengths.enumerated() {
            if t < start + length || i == lengths.count - 1 {
                step = GraffitiStep.allCases[i]
                progress = Swift.min(Swift.max((t - start) / length, 0), 1)
                break
            }
            start += length
        }
        let drawn: Float = step < .spray ? 0 : step == .spray ? progress : 1
        let covered: Float = step < .paint ? 0 : step == .paint ? progress : 1
        let paintEnd = lengths.prefix(GraffitiStep.paint.rawValue + 1).reduce(0, +)
        let wet: Float
        if step < .paint {
            wet = 0
        } else if step == .paint {
            wet = 1
        } else {
            wet = Swift.min(Swift.max(1 - (t - paintEnd) / times.dry, 0), 1)
        }
        let tag = ((turn % tagCount) + tagCount) % tagCount
        return GraffitiMoment(step: step, progress: progress, tag: tag, drawn: drawn, covered: covered, wet: wet)
    }
}

struct HubLook: Equatable {
    let skin: Int
    let top: Int
    let legs: Int
    let height: Float
    let sway: Float
}

struct HubWalker {
    let x0: Float
    let y: Float
    let dir: Int
    let speed: Float
    let look: HubLook

    func xAt(_ clock: Float) -> Float {
        let span = Hub.worldW + 2 * Hub.walkMargin
        let moved = (x0 + Hub.walkMargin + Float(dir) * speed * clock).truncatingRemainder(dividingBy: span)
        return (moved < 0 ? moved + span : moved) - Hub.walkMargin
    }
}

struct HubStander {
    let place: HubPlace
    let x: Float
    let y: Float
    let dir: Int
    let look: HubLook
    let phone: Bool
}

final class HubCrowd {
    private static let homes: [HubPlace: [Float]] = [
        .garage: [630, 668, 708, 744],
        .box: [1440, 1478, 1800, 1836],
        .track: [2350, 2388, 3210, 3248],
    ]

    private let random: SeedRandom
    private(set) var walkers: [HubWalker] = []
    private(set) var standers: [HubStander] = []

    init(_ count: HubHeadcount, seed: Int64) throws {
        random = SeedRandom(seed: seed)
        walkers = try (0..<count.walkers).map { _ in
            let x0 = try unit() * Hub.worldW
            let y = try 114 + unit() * 26
            let dir = try random.nextInt(bound: 2) == 0 ? -1 : 1
            let speed = try 38 + unit() * 30
            return HubWalker(x0: x0, y: y, dir: dir, speed: speed, look: try look())
        }
        for place in HubPlace.allCases {
            let homes = HubCrowd.homes[place] ?? []
            for i in 0..<Swift.min(count.groups[place] ?? 0, homes.count) {
                standers.append(HubStander(place: place, x: homes[i], y: 142 + Float(i * 7 % 3) * 6, dir: i % 2 == 0 ? 1 : -1, look: try look(), phone: i == 1))
            }
        }
    }

    var taggers: [HubStander] { Array(standers.filter { $0.place == .garage }.prefix(2)) }

    private func unit() throws -> Float { Float(try random.nextInt(bound: 10_000)) / 10_000 }

    private func look() throws -> HubLook {
        let skin = try random.nextInt(bound: Hub.skinTones)
        let top = try random.nextInt(bound: Hub.clothTones)
        let legs = try random.nextInt(bound: Hub.clothTones)
        let height = try 66 + unit() * 14
        let sway = try unit() * 6
        return HubLook(skin: skin, top: top, legs: legs, height: height, sway: sway)
    }
}
