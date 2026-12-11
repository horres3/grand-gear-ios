import Foundation
import GrandGearSim
import SpriteKit

struct RivalSpot: Equatable {
    var centreX: CGFloat = 0
    var groundY: CGFloat = 0
    var width: CGFloat = 0
    var height: CGFloat = 0
}

enum RearDetail {
    case always
    case near
    case far
}

struct RearLayer {
    let ink: String
    let detail: RearDetail
    let points: [CGPoint]

    func shown(fine: Bool) -> Bool { detail == .always || (detail == .near) == fine }
}

struct RearArt {
    let layers: [RearLayer]
    let outline: [CGPoint]
}

struct RivalLook {
    let art: RearArt
    let inks: [UIColor]

    init(art: RearArt, paint: UIColor) {
        self.art = art
        inks = art.layers.map { RearArts.ink($0.ink, paint) }
    }
}

enum RearArts {
    static let paint = "paint"
    static let shade = "shade"
    static let deep = "deep"
    static let gloss = "gloss"
    static let ember = "ember"
    private static let roundSteps = 16
    private static let shadeMix: CGFloat = 0.35
    private static let deepMix: CGFloat = 0.6
    private static let glossMix: CGFloat = 0.3
    private static let emberMix: CGFloat = 0.45
    static let dir = "cars/art/rear"
    private static let fixed: [String: UIColor] = [
        "tyre": Theme.bg,
        "glass": Theme.shade1,
        "trim": Theme.panel,
        "post": Theme.shade2,
        "tail": Theme.tailLight,
        "amber": Theme.accent2,
        "plate": Theme.text,
        "pipe": Theme.muted,
        "light": Theme.lampLight,
    ]

    static var inks: Set<String> { Set(fixed.keys).union([paint, shade, deep, gloss, ember]) }

    static func ink(_ name: String, _ paintColor: UIColor) -> UIColor {
        let solid = paintColor.withAlphaComponent(1)
        switch name {
        case paint: return solid
        case shade: return solid.mixed(Theme.bg, shadeMix)
        case deep: return solid.mixed(Theme.bg, deepMix)
        case gloss: return solid.mixed(Theme.text, glossMix)
        case ember: return Theme.tailLight.mixed(Theme.bg, emberMix)
        default: return fixed[name]!
        }
    }

    static func parse(_ text: String) throws -> RearArt {
        guard let root = try Json.parse(text).object else { throw SimError("rear art: the root must be an object") }
        guard let shapes = root["shapes"]?.array else { throw SimError("rear art: shapes are missing") }
        func floats(_ value: JsonValue?) throws -> [CGFloat] {
            guard let list = value?.array else { throw SimError("rear art: a shape needs numbers") }
            return try list.map { item in
                guard let number = item.number else { throw SimError("rear art: a shape needs numbers") }
                return CGFloat(number)
            }
        }
        func pairs(_ values: [CGFloat]) throws -> [CGPoint] {
            guard values.count % 2 == 0 else { throw SimError("rear art: points come in pairs, \(values.count) numbers given") }
            return stride(from: 0, to: values.count, by: 2).map { CGPoint(x: values[$0], y: values[$0 + 1]) }
        }
        let layers = try shapes.map { item -> RearLayer in
            guard let shape = item.object, let ink = shape["c"]?.string else { throw SimError("rear art: a shape has no ink") }
            guard inks.contains(ink) else { throw SimError("rear art: unknown ink \(ink)") }
            let detail: RearDetail
            switch shape["d"] {
            case nil: detail = .always
            case .string("near"): detail = .near
            case .string("far"): detail = .far
            default: throw SimError("rear art: unknown detail \(String(describing: shape["d"]))")
            }
            let points: [CGPoint]
            if shape["p"] != nil {
                points = try pairs(try floats(shape["p"]))
            } else if shape["r"] != nil {
                let r = try floats(shape["r"])
                guard r.count == 4 else { throw SimError("rear art: r needs x, y, width and height") }
                points = [CGPoint(x: r[0], y: r[1]), CGPoint(x: r[0] + r[2], y: r[1]), CGPoint(x: r[0] + r[2], y: r[1] + r[3]), CGPoint(x: r[0], y: r[1] + r[3])]
            } else if shape["o"] != nil {
                let o = try floats(shape["o"])
                guard o.count == 3 else { throw SimError("rear art: o needs the centre and the radius") }
                points = round(o[0], o[1], o[2], o[2] / CockpitRival.aspect)
            } else if shape["e"] != nil {
                let e = try floats(shape["e"])
                guard e.count == 4 else { throw SimError("rear art: e needs the centre and two radii") }
                points = round(e[0], e[1], e[2], e[3])
            } else {
                throw SimError("rear art: a shape needs p, r, o or e")
            }
            guard points.count >= 3 else { throw SimError("rear art: a shape needs three or more points") }
            return RearLayer(ink: ink, detail: detail, points: points)
        }
        guard root["outline"] != nil else { throw SimError("rear art: outline is missing") }
        let outline = try floats(root["outline"])
        guard outline.count >= 6, outline.count % 2 == 0 else { throw SimError("rear art: the outline needs three or more points") }
        return RearArt(layers: layers, outline: try pairs(outline))
    }

    private static func round(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> [CGPoint] {
        (0..<roundSteps).map { i in
            let a = CGFloat(Float(2.0 * Double.pi * Double(i) / Double(roundSteps)))
            return CGPoint(x: cx + rx * cos(a), y: cy + ry * sin(a))
        }
    }
}

enum CockpitRival {
    static let minGapM = 3.0
    static let eyeM = 2.0
    static let depth = 480.0
    static let laneShare: CGFloat = 0.52
    static let aspect: CGFloat = 0.72
    static let minW: CGFloat = 4
    static let fineW: CGFloat = 40
    static let lineMax: CGFloat = 1.5
    static let lineShare: CGFloat = 1.0 / 30.0
    static let gapPlateLeft: CGFloat = 656
    static let glassLeft: CGFloat = 100

    static func spot(_ road: CockpitRoadArt, _ gapM: Double, _ k: CGFloat) -> RivalSpot? {
        if gapM < minGapM { return nil }
        let spot = place(road, gapM)
        return spot.width * k >= minW ? spot : nil
    }

    static func place(_ road: CockpitRoadArt, _ gapM: Double) -> RivalSpot {
        var spot = RivalSpot()
        spot.groundY = road.horizonY - CGFloat(Float(depth / (gapM - eyeM)))
        let laneWidth = 2 * road.shift(spot.groundY)
        spot.centreX = road.centreX - laneWidth
        spot.width = laneShare * laneWidth
        spot.height = aspect * spot.width
        return spot
    }

    static func fine(_ width: CGFloat, _ k: CGFloat) -> Bool { width * k >= fineW }

    static func lineWidth(_ width: CGFloat, _ k: CGFloat) -> CGFloat { Swift.min(lineMax, width * k * lineShare) / k }

    static func paint(_ art: CarArt) -> UIColor {
        var best = art.body[0]
        var bestArea: CGFloat = -1
        for layer in art.body {
            let p = layer.polygon
            var twice: CGFloat = 0
            for i in p.indices {
                let j = (i + 1) % p.count
                twice += p[i].x * p[j].y - p[j].x * p[i].y
            }
            let area = abs(twice) / 2
            if area > bestArea {
                bestArea = area
                best = layer
            }
        }
        return best.color
    }
}

final class CockpitRivalNode: SKNode {
    private static let texturePixels: CGFloat = 512
    static let outlineUnit: CGFloat = 100

    private let road: CockpitRoadArt
    private let k: CGFloat
    private let look: RivalLook
    private let car = SKSpriteNode()
    let outline = SKShapeNode()
    private let fineTexture: SKTexture
    private let farTexture: SKTexture
    private let box: CGRect

    init(look: RivalLook, road: CockpitRoadArt, k: CGFloat, width: CGFloat) {
        self.road = road
        self.k = k
        self.look = look
        var bounds = CGRect.null
        for layer in look.art.layers {
            for p in layer.points { bounds = bounds.union(CGRect(origin: p, size: .zero)) }
        }
        box = bounds
        func texture(_ fine: Bool) -> SKTexture {
            SKTexture(image: Art.image(in: bounds, pixelsPerUnit: CockpitRivalNode.texturePixels) { ctx in
                for (i, layer) in look.art.layers.enumerated() where layer.shown(fine: fine) {
                    ctx.setFillColor(look.inks[i].cgColor)
                    ctx.addLines(between: layer.points)
                    ctx.closePath()
                    ctx.fillPath()
                }
            })
        }
        fineTexture = texture(true)
        farTexture = texture(false)
        super.init()
        let crop = SKCropNode()
        let mask = SKSpriteNode(color: .white, size: CGSize(width: width - CockpitRival.glassLeft, height: road.horizonY - road.bandBottom + 1000))
        mask.anchorPoint = .zero
        mask.position = CGPoint(x: CockpitRival.glassLeft, y: road.bandBottom)
        crop.maskNode = mask
        car.anchorPoint = .zero
        crop.addChild(car)
        outline.fillColor = .clear
        outline.strokeColor = Theme.shade2
        outline.lineJoin = .bevel
        let path = CGMutablePath()
        path.addLines(between: look.art.outline.map { CGPoint(x: $0.x * CockpitRivalNode.outlineUnit, y: $0.y * CockpitRival.aspect * CockpitRivalNode.outlineUnit) })
        path.closeSubpath()
        outline.path = path
        crop.addChild(outline)
        addChild(crop)
        isHidden = true
    }

    required init?(coder: NSCoder) {
        nil
    }

    func update(gapM: Double) {
        guard let spot = CockpitRival.spot(road, gapM, k) else {
            isHidden = true
            return
        }
        isHidden = false
        let left = spot.centreX - spot.width / 2
        let fine = CockpitRival.fine(spot.width, k)
        let texture = fine ? fineTexture : farTexture
        if car.texture !== texture { car.texture = texture }
        car.position = CGPoint(x: left + box.minX * spot.width, y: spot.groundY + box.minY * spot.height)
        car.size = CGSize(width: box.width * spot.width, height: box.height * spot.height)
        let scale = spot.width / CockpitRivalNode.outlineUnit
        outline.position = CGPoint(x: left, y: spot.groundY)
        outline.setScale(scale)
        let line = CockpitRival.lineWidth(spot.width, k) / scale
        if outline.lineWidth != line { outline.lineWidth = line }
    }
}
