import GrandGearSim
import UIKit

struct ArtLayer {
    let color: UIColor
    let polygon: [CGPoint]
    let line: [CGPoint]
    let width: CGFloat
}

enum Art {
    static func layers(_ value: JsonValue?, _ what: String) throws -> [ArtLayer] {
        guard let list = value?.array else { throw SimError("\(what) is missing") }
        return try list.map { item in
            guard let layer = item.object, let hex = layer["c"]?.string else { throw SimError("\(what): a layer has no colour") }
            let color = try Art.color(hex, what)
            if let outline = layer["p"] {
                return ArtLayer(color: color, polygon: try points(outline, what), line: [], width: 0)
            }
            guard let width = layer["w"]?.number else { throw SimError("\(what): a line layer has no width") }
            return ArtLayer(color: color, polygon: [], line: try points(layer["l"], what), width: CGFloat(width))
        }
    }

    static func color(_ hex: String, _ what: String) throws -> UIColor {
        guard hex.count == 6 || hex.count == 8, UInt64(hex, radix: 16) != nil else {
            throw SimError("\(what): colour \(hex) must be RRGGBB or RRGGBBAA")
        }
        return UIColor(hex: hex)
    }

    private static func points(_ value: JsonValue?, _ what: String) throws -> [CGPoint] {
        guard let flat = value?.array, flat.count % 2 == 0 else { throw SimError("\(what): a contour must hold pairs of numbers") }
        return try stride(from: 0, to: flat.count, by: 2).map { i in
            guard let x = flat[i].number, let y = flat[i + 1].number else { throw SimError("\(what): a contour must hold numbers") }
            return CGPoint(x: x, y: y)
        }
    }

    static func bounds(_ layers: [ArtLayer]) -> CGRect {
        var box = CGRect.null
        for layer in layers {
            for p in layer.polygon { box = box.union(CGRect(origin: p, size: .zero)) }
            for p in layer.line { box = box.union(CGRect(origin: p, size: .zero).insetBy(dx: -layer.width / 2, dy: -layer.width / 2)) }
        }
        return box.isNull ? .zero : box.insetBy(dx: -1, dy: -1).integral
    }

    static func draw(_ layers: [ArtLayer], in ctx: CGContext) {
        for layer in layers {
            if layer.polygon.count > 2 {
                ctx.setFillColor(layer.color.cgColor)
                ctx.addLines(between: layer.polygon)
                ctx.closePath()
                ctx.fillPath()
            }
            if layer.line.count > 1 {
                ctx.setStrokeColor(layer.color.cgColor)
                ctx.setLineWidth(layer.width)
                ctx.setLineJoin(.bevel)
                ctx.addLines(between: layer.line)
                ctx.strokePath()
            }
        }
    }

    static func image(in rect: CGRect, pixelsPerUnit: CGFloat, _ draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = pixelsPerUnit
        format.opaque = false
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { renderer in
            let ctx = renderer.cgContext
            ctx.translateBy(x: -rect.minX, y: rect.maxY)
            ctx.scaleBy(x: 1, y: -1)
            draw(ctx)
        }
    }

    static func image(_ layers: [ArtLayer], in rect: CGRect, pixelsPerUnit: CGFloat) -> UIImage {
        image(in: rect, pixelsPerUnit: pixelsPerUnit) { draw(layers, in: $0) }
    }

    static func text(_ string: String, centre: CGPoint, lineHeight: CGFloat, fontName: String, color: UIColor, in ctx: CGContext) {
        guard let unit = UIFont(name: fontName, size: 1) else { return }
        let font = unit.withSize(lineHeight / unit.lineHeight)
        let attributed = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        let width = attributed.size().width
        ctx.saveGState()
        ctx.translateBy(x: centre.x - width / 2, y: centre.y + font.capHeight / 2)
        ctx.scaleBy(x: 1, y: -1)
        attributed.draw(at: CGPoint(x: 0, y: font.capHeight - font.ascender))
        ctx.restoreGState()
    }
}

struct CarArt {
    static let length: CGFloat = 440

    let wheelY: CGFloat
    let rearX: CGFloat
    let frontX: CGFloat
    let wells: [ArtLayer]
    let wheel: [ArtLayer]
    let spin: [ArtLayer]
    var body: [ArtLayer]

    init(json text: String) throws {
        guard let root = try Json.parse(text).object else { throw SimError("car art: the root must be an object") }
        func num(_ key: String) throws -> CGFloat {
            guard let value = root[key]?.number else { throw SimError("car art: \(key) is missing") }
            return CGFloat(value)
        }
        wheelY = try num("wheelY")
        rearX = try num("rearX")
        frontX = try num("frontX")
        wells = try Art.layers(root["wells"], "car art: wells")
        wheel = try Art.layers(root["wheel"], "car art: wheel")
        spin = try Art.layers(root["spin"], "car art: spin")
        body = try Art.layers(root["body"], "car art: body")
    }
}

extension CarArt {
    func draw(in cg: CGContext, fillWells: Bool = true, wheelAngleDeg: CGFloat = 0, pitchDeg: CGFloat = 0) {
        let pitched = { (layers: [ArtLayer]) in
            cg.saveGState()
            cg.translateBy(x: frontX, y: wheelY)
            cg.rotate(by: pitchDeg * .pi / 180)
            cg.translateBy(x: -frontX, y: -wheelY)
            Art.draw(layers, in: cg)
            cg.restoreGState()
        }
        if fillWells { pitched(wells) }
        for wheelX in [rearX, frontX] {
            cg.saveGState()
            cg.translateBy(x: wheelX, y: wheelY)
            Art.draw(wheel, in: cg)
            cg.rotate(by: wheelAngleDeg * .pi / 180)
            Art.draw(spin, in: cg)
            cg.restoreGState()
        }
        pitched(body)
    }
}

struct ClusterArt {
    struct Dial {
        let centre: CGPoint
    }

    let size: CGSize
    let tach: Dial
    let speed: Dial
    let gearCentre: CGPoint
    let gearSize: CGFloat
    let zeroDeg: Double
    let sweepDeg: Double
    let tickMajor: UIColor
    let tickMinor: UIColor
    let label: UIColor
    let unit: UIColor
    let redZone: UIColor
    let gearInk: UIColor
    let back: [ArtLayer]
    let needle: [ArtLayer]
    let hub: [ArtLayer]
    let lampX: [CGFloat]
    let lampY: CGFloat
    let lampRadius: CGFloat

    init(json text: String) throws {
        guard let root = try Json.parse(text).object else { throw SimError("cluster art: the root must be an object") }
        try self.init(root: root)
    }

    init(root: [String: JsonValue]) throws {
        func num(_ from: [String: JsonValue], _ key: String) throws -> Double {
            guard let value = from[key]?.number else { throw SimError("cluster art: \(key) is missing") }
            return value
        }
        func part(_ key: String) throws -> [String: JsonValue] {
            guard let value = root[key]?.object else { throw SimError("cluster art: \(key) is missing") }
            return value
        }
        func color(_ key: String) throws -> UIColor {
            guard let hex = root[key]?.string else { throw SimError("cluster art: \(key) is missing") }
            return try Art.color(hex, "cluster art: \(key)")
        }
        func dial(_ key: String) throws -> Dial {
            let d = try part(key)
            return Dial(centre: CGPoint(x: try num(d, "x"), y: try num(d, "y")))
        }
        size = CGSize(width: try num(root, "w"), height: try num(root, "h"))
        tach = try dial("tach")
        speed = try dial("speed")
        let gear = try part("gear")
        gearCentre = CGPoint(x: try num(gear, "x"), y: try num(gear, "y"))
        gearSize = CGFloat(try num(gear, "size"))
        zeroDeg = try num(root, "zeroDeg")
        sweepDeg = try num(root, "sweepDeg")
        tickMajor = try color("tickMajor")
        tickMinor = try color("tickMinor")
        label = try color("label")
        unit = try color("unit")
        redZone = try color("redZone")
        gearInk = try color("gearInk")
        back = try Art.layers(root["back"], "cluster art: back")
        needle = try Art.layers(root["needle"], "cluster art: needle")
        hub = try Art.layers(root["hub"], "cluster art: hub")
        let lamps = try part("lamps")
        guard let xs = lamps["x"]?.array?.compactMap(\.number), xs.count == ShiftLights.lamps else {
            throw SimError("cluster art: there must be \(ShiftLights.lamps) lamps")
        }
        lampX = xs.map { CGFloat($0) }
        lampY = CGFloat(try num(lamps, "y"))
        lampRadius = CGFloat(try num(lamps, "r"))
    }
}
