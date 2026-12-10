import Foundation
import GrandGearSim
import UIKit

struct PaintSource {
    let hueFrom: Float
    let hueTo: Float
    let saturationFrom: Float
    let saturationTo: Float
    let lightFrom: Float
    let lightTo: Float
    let lightShift: Float
}

struct Paint {
    let hue: Float
    let saturation: Float
    let lightBase: Float
    let lightScale: Float
    let lightMax: Float
}

struct MapLabel {
    let x: Float
    let top: Float
    let right: Bool
}

struct MapSizes {
    let nodeRadius: Float
    let bossRadius: Float
    let parkGap: Float
    let driveSeconds: Float
    let carScale: Float
}

struct MapLook {
    let id: String
    let road: MapRoad
    let stops: [Int]
    let labels: [MapLabel]
}

struct DriveLeg: Equatable {
    let map: Int
    let from: Float
    let to: Float
    let seconds: Float
}

struct CampaignLook {
    static let factoryPaint = "factory"

    let sources: [String: PaintSource]
    let paints: [String: Paint]
    let sizes: MapSizes
    let maps: [MapLook]

    func only(_ config: CampaignConfig) throws -> CampaignLook {
        let shown = try config.maps.map { map in
            guard let look = maps.first(where: { $0.id == map.id }) else { throw SimError("campaign look: map \(map.id) is missing") }
            guard look.stops.count == map.raceIds.count else {
                throw SimError("campaign look: map \(map.id) draws \(look.stops.count) stops for \(map.raceIds.count) races")
            }
            return look
        }
        return CampaignLook(sources: sources, paints: paints, sizes: sizes, maps: shown)
    }
}

enum CampaignRoute {
    static let leaveShare: Float = 0.6

    static func radius(_ sizes: MapSizes, boss: Bool) -> Float { boss ? sizes.bossRadius : sizes.nodeRadius }

    static func park(_ look: CampaignLook, _ config: CampaignConfig, _ race: Int) throws -> Float {
        let map = try config.mapOfRace(race)
        let shown = look.maps[map]
        guard let k = try config.racesOfMap(map).firstIndex(of: race) else { throw SimError("campaign: race \(race) is not on map \(map)") }
        return shown.road.segmentEnd(shown.stops[k]) - radius(look.sizes, boss: try config.isBoss(race)) - look.sizes.parkGap
    }

    static func legs(_ look: CampaignLook, _ config: CampaignConfig, _ carStop: Int, _ target: Int) throws -> [DriveLeg] {
        if carStop == target { return [] }
        let from = try config.mapOfRace(carStop)
        let to = try config.mapOfRace(target)
        let seconds = look.sizes.driveSeconds
        if from == to { return [DriveLeg(map: from, from: try park(look, config, carStop), to: try park(look, config, target), seconds: seconds)] }
        return [
            DriveLeg(map: from, from: try park(look, config, carStop), to: look.maps[from].road.length, seconds: seconds * leaveShare),
            DriveLeg(map: to, from: 0, to: try park(look, config, target), seconds: seconds),
        ]
    }

    static func pick(_ states: [StopState]) -> Int { states.firstIndex(of: .open) ?? 0 }
}

enum CampaignCar {
    static func index(_ carIds: [String], _ selected: Int, owns: (String) -> Bool, startCar: String, onlyCar: String? = nil) -> Int {
        if let onlyCar { return carIds.firstIndex(of: onlyCar) ?? -1 }
        if carIds.indices.contains(selected), owns(carIds[selected]) { return selected }
        return carIds.firstIndex(of: startCar) ?? -1
    }

    static func canSwap(_ carIds: [String], owns: (String) -> Bool) -> Bool { carIds.filter(owns).count > 1 }
}

enum BossRace {
    static func manualOnly(_ config: CampaignConfig, _ race: Int?) -> Bool {
        guard let race else { return false }
        return (try? config.isBoss(race)) ?? false
    }
}

enum RaceRewards {
    static func unpaid(_ outcome: CampaignOutcome?) -> Bool { outcome?.win?.unpaid == true }

    static func earned(_ outcome: CampaignOutcome?) -> Bool {
        guard let outcome else { return true }
        return outcome.win.map { !$0.unpaid } ?? false
    }

    static func prizeLine(_ texts: Texts, carName: String?, box: BoxGrant?) -> String {
        let placed: Bool
        if case .placed = box { placed = true } else { placed = false }
        let waits = box == .queued
        if let carName, placed { return texts.format("grand_gear_campaign_result_prize_box", carName) }
        if let carName, waits { return texts.format("grand_gear_campaign_result_prize_box_wait", carName) }
        if let carName { return texts.format("grand_gear_campaign_result_prize", carName) }
        if placed { return texts.get("grand_gear_campaign_result_box") }
        if waits { return texts.get("grand_gear_campaign_result_box_wait") }
        return ""
    }
}

enum ChipRow {
    static func fit(_ widths: [CGFloat], gap: CGFloat, room: CGFloat) -> [CGFloat] {
        let sum = widths.reduce(0, +)
        let total = sum + gap * CGFloat(Swift.max(widths.count - 1, 0))
        if total <= room { return widths }
        let k = (room - gap * CGFloat(widths.count - 1)) / sum
        return widths.map { $0 * k }
    }
}

enum ShareBands {
    static let bluePercent = 30
    static let purplePercent = 50

    static func percent(_ share: Double) -> Int { Int((share * 100).rounded(.toNearestOrAwayFromZero)) }

    static func color(_ share: Double) -> UIColor {
        if percent(share) >= purplePercent { return Theme.tier(.epic) }
        if percent(share) >= bluePercent { return Theme.tier(.rare) }
        return Theme.muted
    }
}

enum HeatClock {
    static func seconds(_ ms: Int64) -> Int64 { (Swift.max(ms, 0) + 999) / 1000 }

    static func text(_ ms: Int64) -> String {
        let s = seconds(ms)
        return "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)"
    }
}

enum CampaignDrive {
    static func ease(_ t: Float) -> Float {
        let x = Swift.min(Swift.max(t, 0), 1)
        if x < 0.5 { return 2 * x * x }
        let rest = -2 * x + 2
        return 1 - rest * rest / 2
    }
}

enum CampaignLooks {
    static func parse(_ text: String) throws -> CampaignLook {
        guard let root = try Json.parse(text).object else { throw SimError("campaign look: the root must be an object") }
        func obj(_ from: [String: JsonValue], _ key: String) throws -> [String: JsonValue] {
            guard let value = from[key]?.object else { throw SimError("campaign look: \(key) is missing") }
            return value
        }
        func num(_ from: [String: JsonValue], _ key: String) throws -> Float {
            guard let value = from[key]?.number else { throw SimError("campaign look: \(key) is missing") }
            return Float(value)
        }
        func point(_ value: JsonValue?) throws -> [Float] {
            guard let list = value?.array else { throw SimError("campaign look: a point must be a list") }
            guard list.count == 2 else { throw SimError("campaign look: a point has two numbers") }
            return try list.map {
                guard let n = $0.number else { throw SimError("campaign look: a point must hold numbers") }
                return Float(n)
            }
        }
        var sources: [String: PaintSource] = [:]
        for (car, value) in try obj(root, "paintSources") {
            guard let s = value.object else { throw SimError("campaign look: paint source \(car)") }
            sources[car] = PaintSource(
                hueFrom: try num(s, "hueFrom"), hueTo: try num(s, "hueTo"), saturationFrom: try num(s, "saturationFrom"),
                saturationTo: try num(s, "saturationTo"), lightFrom: try num(s, "lightFrom"), lightTo: try num(s, "lightTo"), lightShift: try num(s, "lightShift")
            )
        }
        var paints: [String: Paint] = [:]
        for (name, value) in try obj(root, "paints") {
            guard let p = value.object else { throw SimError("campaign look: paint \(name)") }
            paints[name] = Paint(
                hue: try num(p, "hue"), saturation: try num(p, "saturation"), lightBase: try num(p, "lightBase"),
                lightScale: try num(p, "lightScale"), lightMax: try num(p, "lightMax")
            )
        }
        guard let races = root["races"]?.array else { throw SimError("campaign look: races is missing") }
        for item in races {
            guard let race = item.object else { throw SimError("campaign look: a race must be an object") }
            let paint = race["paint"]?.string
            if paint == CampaignLook.factoryPaint { continue }
            guard let paint, paints[paint] != nil else { throw SimError("campaign look: unknown paint \(paint ?? "null")") }
            guard let car = race["car"]?.string, sources[car] != nil else { throw SimError("campaign look: no paint source for \(race["car"]?.string ?? "null")") }
        }
        let m = try obj(root, "map")
        let sizes = MapSizes(
            nodeRadius: try num(m, "nodeRadius"), bossRadius: try num(m, "bossRadius"), parkGap: try num(m, "parkGap"),
            driveSeconds: try num(m, "driveSeconds"), carScale: try num(m, "carScale")
        )
        guard let mapList = root["maps"]?.array else { throw SimError("campaign look: maps is missing") }
        let maps = try mapList.map { item -> MapLook in
            guard let entry = item.object else { throw SimError("campaign look: a map must be an object") }
            guard let id = entry["id"]?.string else { throw SimError("campaign look: a map has no id") }
            guard let raceIds = entry["races"]?.array else { throw SimError("campaign look: map \(id) has no races") }
            let road = try obj(entry, "road")
            let start = try point(road["start"])
            guard let segmentList = road["segments"]?.array else { throw SimError("campaign look: segments is missing") }
            let segments = try segmentList.map { part -> RoadSegment in
                guard let s = part.object else { throw SimError("campaign look: a segment must be an object") }
                let to = try point(s["to"])
                if s["c1"] == nil { return RoadSegment(c1: nil, c2: nil, to: to) }
                return RoadSegment(c1: try point(s["c1"]), c2: try point(s["c2"]), to: to)
            }
            guard let stopList = road["stops"]?.array else { throw SimError("campaign look: stops is missing") }
            let stops = try stopList.map { value -> Int in
                guard let v = value.number else { throw SimError("campaign look: stops must hold segment numbers") }
                guard v == v.rounded(), v >= 0, v < Double(segments.count) else { throw SimError("campaign look: stop \(v) is not a segment") }
                return Int(v)
            }
            guard zip(stops, stops.dropFirst()).allSatisfy({ $0 < $1 }) else { throw SimError("campaign look: stops must follow the road") }
            guard stops.count == raceIds.count else { throw SimError("campaign look: map \(id) needs one stop per race") }
            guard let labelList = road["labels"]?.array else { throw SimError("campaign look: labels is missing") }
            let labels = try labelList.map { value -> MapLabel in
                guard let l = value.object else { throw SimError("campaign look: a label must be an object") }
                return MapLabel(x: try num(l, "x"), top: try num(l, "top"), right: l["align"]?.string == "right")
            }
            guard labels.count == stops.count else { throw SimError("campaign look: one label per stop") }
            return MapLook(id: id, road: try MapRoad(start: start, segments: segments), stops: stops, labels: labels)
        }
        guard !maps.isEmpty else { throw SimError("campaign look: no maps") }
        return CampaignLook(sources: sources, paints: paints, sizes: sizes, maps: maps)
    }

    static func rgba(_ color: UIColor) -> [Float] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return [Float(r), Float(g), Float(b), Float(a)]
    }

    static func repaint(_ color: UIColor, _ source: PaintSource, _ paint: Paint?) -> UIColor {
        guard let paint else { return color }
        let c = rgba(color)
        let hls = hls(c[0], c[1], c[2])
        let h = hls[0]
        let l = hls[1]
        let s = hls[2]
        if h < source.hueFrom || h > source.hueTo || s < source.saturationFrom || s > source.saturationTo { return color }
        if l < source.lightFrom || l > source.lightTo { return color }
        let light = Swift.min(Swift.max(paint.lightBase + (l + source.lightShift) * paint.lightScale, 0.02), paint.lightMax)
        let out = rgb(paint.hue, light, paint.saturation)
        return UIColor(red: CGFloat(out[0]), green: CGFloat(out[1]), blue: CGFloat(out[2]), alpha: CGFloat(c[3]))
    }

    static func repaint(_ art: CarArt, _ source: PaintSource?, _ paint: Paint?) -> CarArt {
        guard let paint, let source else { return art }
        var painted = art
        painted.body = art.body.map { ArtLayer(color: repaint($0.color, source, paint), polygon: $0.polygon, line: $0.line, width: $0.width) }
        return painted
    }

    private static func hls(_ r: Float, _ g: Float, _ b: Float) -> [Float] {
        let maxC = Swift.max(r, g, b)
        let minC = Swift.min(r, g, b)
        let l = (maxC + minC) / 2
        if maxC == minC { return [0, l, 0] }
        let d = maxC - minC
        let s = l <= 0.5 ? d / (maxC + minC) : d / (2 - maxC - minC)
        let raw: Float
        if maxC == r {
            raw = (g - b) / d
        } else if maxC == g {
            raw = 2 + (b - r) / d
        } else {
            raw = 4 + (r - g) / d
        }
        let h = raw / 6
        return [(h.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1), l, s]
    }

    private static func rgb(_ h: Float, _ l: Float, _ s: Float) -> [Float] {
        if s == 0 { return [l, l, l] }
        let m2 = l <= 0.5 ? l * (1 + s) : l + s - l * s
        let m1 = 2 * l - m2
        func channel(_ hue: Float) -> Float {
            let x = (hue.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1)
            if x < 1.0 / 6.0 { return m1 + (m2 - m1) * x * 6 }
            if x < 0.5 { return m2 }
            if x < 2.0 / 3.0 { return m1 + (m2 - m1) * (2.0 / 3.0 - x) * 6 }
            return m1
        }
        return [channel(h + 1.0 / 3.0), channel(h), channel(h - 1.0 / 3.0)]
    }
}

struct RoadSegment {
    let c1: [Float]?
    let c2: [Float]?
    let to: [Float]
}

struct MapRoad {
    static let curveSteps = 32

    private let xs: [Float]
    private let ys: [Float]
    private let lengths: [Float]
    private let segmentEnds: [Float]

    init(start: [Float], segments: [RoadSegment]) throws {
        guard !segments.isEmpty else { throw SimError("campaign look: the road has no segments") }
        var px = [start[0]]
        var py = [start[1]]
        var ends: [Int] = []
        var from = start
        for s in segments {
            if let c1 = s.c1, let c2 = s.c2 {
                for k in 1...MapRoad.curveSteps {
                    let t = Float(k) / Float(MapRoad.curveSteps)
                    let u = 1 - t
                    px.append(u * u * u * from[0] + 3 * u * u * t * c1[0] + 3 * u * t * t * c2[0] + t * t * t * s.to[0])
                    py.append(u * u * u * from[1] + 3 * u * u * t * c1[1] + 3 * u * t * t * c2[1] + t * t * t * s.to[1])
                }
            } else {
                px.append(s.to[0])
                py.append(s.to[1])
            }
            ends.append(px.count - 1)
            from = s.to
        }
        var lengths = [Float](repeating: 0, count: px.count)
        for i in 1..<px.count { lengths[i] = lengths[i - 1] + hypotf(px[i] - px[i - 1], py[i] - py[i - 1]) }
        xs = px
        ys = py
        self.lengths = lengths
        segmentEnds = ends.map { lengths[$0] }
    }

    var length: Float { lengths[lengths.count - 1] }

    var points: Int { xs.count }

    func x(_ i: Int) -> Float { xs[i] }

    func y(_ i: Int) -> Float { ys[i] }

    func at(_ i: Int) -> Float { lengths[i] }

    func segmentEnd(_ segment: Int) -> Float { segmentEnds[segment] }

    private func index(_ distance: Float) -> Int {
        let d = Swift.min(Swift.max(distance, 0), length)
        var low = 0
        var high = lengths.count - 1
        while high - low > 1 {
            let mid = (low + high) / 2
            if lengths[mid] <= d { low = mid } else { high = mid }
        }
        return low
    }

    func pointAt(_ distance: Float) -> (x: Float, y: Float) {
        let i = index(distance)
        let j = Swift.min(i + 1, xs.count - 1)
        let span = lengths[j] - lengths[i]
        let t = span <= 0 ? 0 : (Swift.min(Swift.max(distance, 0), length) - lengths[i]) / span
        return (xs[i] + (xs[j] - xs[i]) * t, ys[i] + (ys[j] - ys[i]) * t)
    }

    func angleAt(_ distance: Float) -> Float {
        let i = index(distance)
        let j = Swift.min(i + 1, xs.count - 1)
        let a = i == j ? i - 1 : i
        let dx = xs[j] - xs[a]
        let dy = ys[j] - ys[a]
        return abs(dx) + abs(dy) == 0 ? 0 : atan2f(dy, dx) * 180 / .pi
    }
}
