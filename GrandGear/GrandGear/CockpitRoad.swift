import Foundation
import GrandGearSim
import SpriteKit

struct RoadCurve {
    private let logs: [CGFloat]
    private let last: Int

    init(_ values: [CGFloat]) throws {
        guard values.count >= 2, values.allSatisfy({ $0 > 0 }) else { throw SimError("a road curve needs two or more positive keys") }
        logs = values.map { log($0) }
        last = values.count - 1
    }

    var size: Int { logs.count }

    private func key(_ i: Int) -> CGFloat {
        if i < 0 { return logs[0] + (logs[1] - logs[0]) * CGFloat(i) }
        if i > last { return logs[last] + (logs[last] - logs[last - 1]) * CGFloat(i - last) }
        return logs[i]
    }

    func at(_ slot: CGFloat) -> CGFloat {
        if slot <= 0 { return exp(logs[0] + (logs[1] - logs[0]) * slot) }
        if slot >= CGFloat(last) { return exp(logs[last] + (logs[last] - logs[last - 1]) * (slot - CGFloat(last))) }
        let i = Int(slot.rounded(.down))
        let t = slot - CGFloat(i)
        let p0 = key(i - 1)
        let p1 = key(i)
        let p2 = key(i + 1)
        let p3 = key(i + 2)
        return exp(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t))
    }
}

struct CockpitRoadArt {
    let centreX: CGFloat
    let horizonY: CGFloat
    let dashColor: UIColor
    let dashHalf: RoadCurve
    let dashTop: RoadCurve
    let dashBottom: RoadCurve
    let poleColor: UIColor
    let headColor: UIColor
    let footColor: UIColor
    let lampSide: RoadCurve
    let lampFoot: RoadCurve
    let lampRise: RoadCurve
    let poleWidth: RoadCurve
    let armReach: RoadCurve
    let armRise: RoadCurve
    let armWidth: RoadCurve
    let headGap: RoadCurve
    let headLength: RoadCurve
    let headHeight: RoadCurve
    let footHalf: RoadCurve
    let footHeight: RoadCurve
    let sill: [CGFloat]
    let bandBottom: CGFloat
    let bandTop: CGFloat
    let lane: CGFloat
    let laneDepth: CGFloat

    var dashSlots: Int { dashHalf.size }
    var lampSlots: Int { lampSide.size }

    func shift(_ y: CGFloat) -> CGFloat { lane * (horizonY - y) / laneDepth }

    func dashX(_ y: CGFloat) -> CGFloat { centreX - shift(y) }

    func lampX(_ slot: CGFloat, _ side: CGFloat) -> CGFloat { centreX + side * lampSide.at(slot) - shift(horizonY - lampFoot.at(slot)) }

    func sheared(_ layer: [String: JsonValue]) -> [String: JsonValue] {
        let key = layer["p"] != nil ? "p" : "l"
        let points = (layer[key]?.array ?? []).compactMap(\.number)
        var moved = layer
        moved[key] = .array(points.indices.map { .number($0 % 2 == 0 ? points[$0] - Double(shift(CGFloat(points[$0 + 1]))) : points[$0]) })
        return moved
    }

    func sillY(_ x: CGFloat) -> CGFloat {
        if x <= sill[0] { return sill[1] }
        var k = 2
        while k < sill.count {
            if x <= sill[k] { return sill[k - 1] + (sill[k + 1] - sill[k - 1]) * (x - sill[k - 2]) / (sill[k] - sill[k - 2]) }
            k += 2
        }
        return sill[sill.count - 1]
    }
}

enum CockpitRoad {
    static let drop: CGFloat = 133
    static let dashStepM = 4.0
    static let lampStepM = 8.0
    static let glintStepM = 25.0
    static let smearMax: CGFloat = 0.5
    static let smearInkMin: CGFloat = 0.55
    static let glintMax: CGFloat = 0.08
    static let glintW: CGFloat = 320
    static let glintH: CGFloat = 84
    static let glintColumns = 8
    static let lampSlotsPast = 2
    private static let glintFullMs: CGFloat = 15
    private static let bandHeadroom: CGFloat = 4
    private static let lampLayers = 4

    static let dash = "dash"
    static let lamp = "lamp"
    static let sill = "sill"
    static let ground = "ground"

    static func mark(_ layer: [String: JsonValue]) -> String? { layer["road"]?.string }

    static func moves(_ layer: [String: JsonValue]) -> Bool { mark(layer) == dash || mark(layer) == lamp }

    static func phase(_ pathM: Double, _ stepM: Double) -> CGFloat {
        let steps = pathM / stepM
        let phase = CGFloat(Float(steps - steps.rounded(.down)))
        return phase < 1 ? phase : 0
    }

    static func smear(_ framePathM: Double, _ stepM: Double) -> CGFloat { Swift.min(Swift.max(CGFloat(Float(framePathM / stepM)), 0), smearMax) }

    static func smearInk(_ smear: CGFloat) -> CGFloat { 1 - (1 - smearInkMin) * smear / smearMax }

    static func glintX(_ glintPhase: CGFloat) -> CGFloat { -glintW / 2 + glintPhase * (Board.w + glintW) }

    static func glintInk(_ speedMs: CGFloat, _ column: Int) -> CGFloat {
        let across = 1 - abs(2 * (CGFloat(column) + 0.5) / CGFloat(glintColumns) - 1)
        return glintMax * Swift.min(Swift.max(speedMs / glintFullMs, 0), 1) * across
    }

    private static func floats(_ layer: [String: JsonValue], _ key: String, atLeast: Int = 4) throws -> [CGFloat] {
        guard let list = layer[key]?.array else { throw SimError("cockpit road: a \(mark(layer) ?? "") layer has no \(key)") }
        let values = list.compactMap(\.number).map { CGFloat($0) }
        guard values.count == list.count, values.count % 2 == 0, values.count >= atLeast else {
            throw SimError("cockpit road: \(key) of a \(mark(layer) ?? "") layer needs \(atLeast / 2) or more points")
        }
        return values
    }

    private static func low(_ values: [CGFloat], _ from: Int) -> CGFloat {
        stride(from: from, to: values.count, by: 2).map { values[$0] }.min() ?? values[from]
    }

    private static func high(_ values: [CGFloat], _ from: Int) -> CGFloat {
        stride(from: from, to: values.count, by: 2).map { values[$0] }.max() ?? values[from]
    }

    private static func color(_ layer: [String: JsonValue]) throws -> UIColor {
        guard let hex = layer["c"]?.string else { throw SimError("cockpit road: a \(mark(layer) ?? "") layer has no colour") }
        return try Art.color(hex, "cockpit road")
    }

    private static func curve(_ count: Int, _ value: (Int) throws -> CGFloat) throws -> RoadCurve {
        try RoadCurve((0..<count).map(value))
    }

    static func build(centreX: CGFloat, horizonY: CGFloat, lane: CGFloat, back: [[String: JsonValue]]) throws -> CockpitRoadArt {
        let dashes = try back.filter { mark($0) == dash }.map { try floats($0, "p") }
        let lampList = back.filter { mark($0) == lamp }
        guard let sillLayer = back.first(where: { mark($0) == sill }) else { throw SimError("cockpit road: the sill layer is missing") }
        let grounds = try back.filter { mark($0) == ground }.map { try floats($0, $0["p"] != nil ? "p" : "l") }
        guard !grounds.isEmpty else { throw SimError("cockpit road: the ground layers are missing") }
        let laneDepth = horizonY - grounds.map { low($0, 1) }.min()!
        guard laneDepth > 0 else { throw SimError("cockpit road: the ground must reach below the horizon") }
        guard dashes.count >= 2 else { throw SimError("cockpit road: two or more dashes are needed") }
        guard lampList.count % (lampLayers * 2) == 0, lampList.count >= lampLayers * 4 else {
            throw SimError("cockpit road: lamps come in pairs of \(lampLayers) layers")
        }
        let chunks = stride(from: 0, to: lampList.count, by: lampLayers).map { Array(lampList[$0..<$0 + lampLayers]) }
        let left = try chunks.filter { try floats($0[0], "l")[0] < centreX }
        guard left.count * 2 * lampLayers == lampList.count else { throw SimError("cockpit road: every lamp needs its mirror") }
        let pole = try left.map { try floats($0[0], "l") }
        let arm = try left.map { try floats($0[1], "l") }
        let head = try left.map { try floats($0[2], "p") }
        let foot = try left.map { try floats($0[3], "p") }
        func width(_ layer: Int, _ lamp: Int) throws -> CGFloat {
            guard let w = left[lamp][layer]["w"]?.number else { throw SimError("cockpit road: a lamp line has no width") }
            return CGFloat(w)
        }
        let outline = try floats(sillLayer, "p")
        let edge = (0..<outline.count / 2).filter { outline[$0 * 2 + 1] > 0 }.sorted { outline[$0 * 2] < outline[$1 * 2] }
        guard edge.count >= 2 else { throw SimError("cockpit road: the sill needs two or more points above the floor") }
        let sillLine = (0..<edge.count * 2).map { outline[edge[$0 / 2] * 2 + $0 % 2] }
        let lamps = left.count
        let near = lamps - 1
        let bandTop = horizonY + (0..<lamps).map { arm[$0][3] - horizonY }.max()! + bandHeadroom
        return CockpitRoadArt(
            centreX: centreX, horizonY: horizonY,
            dashColor: try color(back.first { mark($0) == dash }!),
            dashHalf: try curve(dashes.count) { (high(dashes[$0], 0) - low(dashes[$0], 0)) / 2 },
            dashTop: try curve(dashes.count) { horizonY - high(dashes[$0], 1) },
            dashBottom: try curve(dashes.count) { horizonY - low(dashes[$0], 1) },
            poleColor: try color(left[near][0]), headColor: try color(left[near][2]), footColor: try color(left[near][3]),
            lampSide: try curve(lamps) { centreX - pole[$0][0] },
            lampFoot: try curve(lamps) { horizonY - pole[$0][1] },
            lampRise: try curve(lamps) { pole[$0][3] - horizonY },
            poleWidth: try curve(lamps) { try width(0, $0) },
            armReach: try curve(lamps) { arm[$0][2] - arm[$0][0] },
            armRise: try curve(lamps) { arm[$0][3] - arm[$0][1] },
            armWidth: try curve(lamps) { try width(1, $0) },
            headGap: try curve(lamps) { low(head[$0], 0) - pole[$0][0] },
            headLength: try curve(lamps) { high(head[$0], 0) - low(head[$0], 0) },
            headHeight: try curve(lamps) { high(head[$0], 1) - low(head[$0], 1) },
            footHalf: try curve(lamps) { (high(foot[$0], 0) - low(foot[$0], 0)) / 2 },
            footHeight: try curve(lamps) { high(foot[$0], 1) - low(foot[$0], 1) },
            sill: sillLine,
            bandBottom: low(sillLine, 1),
            bandTop: bandTop,
            lane: lane,
            laneDepth: laneDepth
        )
    }
}

final class CockpitRoadNode: SKNode {
    private let road: CockpitRoadArt
    private let k: CGFloat
    private let dashes = SKShapeNode()
    private let lamps = SceneCanvas()
    private let glints = SceneCanvas()
    private let rival: CockpitRivalNode?

    init(art: CockpitArt, k: CGFloat, pixelsPerUnit: CGFloat, rival look: RivalLook? = nil, words: @escaping (CGContext) -> Void) {
        road = art.road
        self.k = k
        rival = look.map { CockpitRivalNode(look: $0, road: art.road, k: k, width: art.cluster.size.width) }
        super.init()
        dashes.strokeColor = .clear
        dashes.fillColor = road.dashColor
        addChild(dashes)
        addChild(lamps.node)
        if let rival {
            rival.zPosition = 0.5
            addChild(rival)
        }
        let band = CGRect(x: 0, y: road.bandBottom, width: art.cluster.size.width, height: road.bandTop - road.bandBottom)
        let cover = SKSpriteNode(texture: SKTexture(image: Art.image(in: band, pixelsPerUnit: pixelsPerUnit) { ctx in
            Art.draw(art.front, in: ctx)
            words(ctx)
        }), size: band.size)
        cover.anchorPoint = .zero
        cover.position = band.origin
        cover.zPosition = 1
        addChild(cover)
        glints.node.zPosition = 2
        addChild(glints.node)
    }

    required init?(coder: NSCoder) {
        nil
    }

    func update(pathM: Double, framePathM: Double, speedMs: Double, rivalGapM: Double = 0) {
        rival?.update(gapM: rivalGapM)
        let smear = CockpitRoad.smear(framePathM, CockpitRoad.dashStepM)
        drawDashes(CockpitRoad.phase(pathM, CockpitRoad.dashStepM), smear)
        lamps.begin()
        let lampPhase = CockpitRoad.phase(pathM, CockpitRoad.lampStepM)
        for i in 0..<(road.lampSlots + CockpitRoad.lampSlotsPast) {
            lamp(CGFloat(i) + lampPhase, -1)
            lamp(CGFloat(i) + lampPhase, 1)
        }
        lamps.end()
        glints.begin()
        glint(CockpitRoad.phase(pathM, CockpitRoad.glintStepM), CGFloat(speedMs))
        glints.end()
    }

    private func drawDashes(_ phase: CGFloat, _ smear: CGFloat) {
        let floor = road.bandBottom
        let path = CGMutablePath()
        for i in 0..<road.dashSlots {
            let slot = CGFloat(i) + phase
            let top = road.horizonY - road.dashTop.at(slot - smear)
            let bottom = Swift.max(floor, road.horizonY - road.dashBottom.at(slot))
            if top <= bottom { continue }
            let half = road.dashHalf.at(slot)
            let low = road.dashX(bottom)
            let high = road.dashX(top)
            path.addLines(between: [CGPoint(x: low - half, y: bottom), CGPoint(x: low + half, y: bottom), CGPoint(x: high + half, y: top), CGPoint(x: high - half, y: top)])
            path.closeSubpath()
        }
        dashes.path = path
        dashes.alpha = CockpitRoad.smearInk(smear)
    }

    private func lamp(_ slot: CGFloat, _ side: CGFloat) {
        let floor = road.bandBottom
        let x = road.lampX(slot, side)
        if x < -road.centreX || x > road.centreX * 3 { return }
        let foot = road.horizonY - road.lampFoot.at(slot)
        let top = road.horizonY + road.lampRise.at(slot)
        let armX = x - side * road.armReach.at(slot)
        let armY = top + road.armRise.at(slot)
        lamps.line(road.poleColor, x, Swift.max(floor, foot), x, top, road.poleWidth.at(slot))
        lamps.line(road.poleColor, x, top, armX, armY, road.armWidth.at(slot))
        let headNear = x - side * road.headGap.at(slot)
        let headFar = headNear - side * road.headLength.at(slot)
        let headHeight = road.headHeight.at(slot)
        lamps.rect(road.headColor, Swift.min(headNear, headFar), armY - headHeight, road.headLength.at(slot), headHeight)
        let footHeight = road.footHeight.at(slot)
        if foot - footHeight < floor { return }
        let footHalf = road.footHalf.at(slot)
        lamps.rect(road.footColor, x - footHalf, foot - footHeight, footHalf * 2, footHeight)
    }

    private func glint(_ glintPhase: CGFloat, _ speedMs: CGFloat) {
        if speedMs <= 0 { return }
        let column = CockpitRoad.glintW / CGFloat(CockpitRoad.glintColumns)
        let left = CockpitRoad.glintX(glintPhase) - CockpitRoad.glintW / 2
        for i in 0..<CockpitRoad.glintColumns {
            let x = left + CGFloat(i) * column
            if x + column <= 0 || x >= Board.w { continue }
            let top = Swift.min(road.sillY(x / k), road.sillY((x + column) / k))
            glints.rect(Theme.lampGlint, x / k, top - CockpitRoad.glintH / k, column / k, CockpitRoad.glintH / k, alpha: CockpitRoad.glintInk(speedMs, i) / CockpitRoad.glintMax)
        }
    }
}
