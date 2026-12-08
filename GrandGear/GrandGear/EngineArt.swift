import GrandGearSim
import SwiftUI

enum EngineArtSize {
    static let left: CGFloat = 60
    static let w: CGFloat = 780
    static let h: CGFloat = 520
    static let area = CGRect(x: 40, y: 158, width: 800, height: 440)
}

struct ArtBox {
    let x: CGFloat
    let y: CGFloat
    let w: CGFloat
    let h: CGFloat

    var midX: CGFloat { x + w / 2 }

    var midY: CGFloat { y + h / 2 }

    func holds(_ ax: CGFloat, _ ay: CGFloat) -> Bool { ax >= x && ax <= x + w && ay >= y && ay <= y + h }
}

struct EngineFrame {
    let left: CGFloat
    let top: CGFloat
    let scale: CGFloat

    func x(_ ax: CGFloat) -> CGFloat { left + (ax - EngineArtSize.left) * scale }

    func y(_ ay: CGFloat) -> CGFloat { top - ay * scale }

    func artX(_ vx: CGFloat) -> CGFloat { (vx - left) / scale + EngineArtSize.left }

    func artY(_ vy: CGFloat) -> CGFloat { (top - vy) / scale }

    func rect(_ box: ArtBox) -> CGRect { CGRect(x: x(box.x), y: y(box.y + box.h), width: box.w * scale, height: box.h * scale) }

    static func fit(_ area: CGRect) -> EngineFrame { window(area, ArtBox(x: EngineArtSize.left, y: 0, w: EngineArtSize.w, h: EngineArtSize.h)) }

    static func window(_ area: CGRect, _ shown: ArtBox) -> EngineFrame {
        let scale = Swift.min(area.width / shown.w, area.height / shown.h)
        let left = area.minX + (area.width - shown.w * scale) / 2 - (shown.x - EngineArtSize.left) * scale
        let top = area.minY + area.height - (area.height - shown.h * scale) / 2 + shown.y * scale
        return EngineFrame(left: left, top: top, scale: scale)
    }
}

struct EngineGeometry {
    static let blockLeft: CGFloat = 170
    static let blockRight: CGFloat = 650
    static let blockPad: CGFloat = 10
    static let blockTop: CGFloat = 170
    static let blockH: CGFloat = 232
    static let boreTop: CGFloat = 174
    static let boreH: CGFloat = 170
    static let pistonH: CGFloat = 48
    static let crankY: CGFloat = 400
    static let crankLeft: CGFloat = 150
    static let crankRight: CGFloat = 700
    static let flywheelX: CGFloat = 700
    static let flywheelTop: CGFloat = 300
    static let flywheelW: CGFloat = 28
    static let flywheelH: CGFloat = 200

    let cylinders: Int
    let turbines: Int
    let pitch: CGFloat
    let bore: CGFloat
    private let lifts: [CGFloat]

    init(cylinders: Int, turbines: Int) {
        self.cylinders = cylinders
        self.turbines = turbines
        pitch = (EngineGeometry.blockRight - EngineGeometry.blockLeft - 2 * EngineGeometry.blockPad) / CGFloat(cylinders)
        bore = pitch * 0.73
        switch cylinders {
        case 3: lifts = [-1, 1, 0]
        case 4: lifts = [-1, 1, 1, -1]
        case 6: lifts = [-1, 0, 1, 1, 0, -1]
        default: lifts = (0..<cylinders).map { $0 % 2 == 0 ? -1 : 1 }
        }
    }

    func boreLeft(_ i: Int) -> CGFloat { EngineGeometry.blockLeft + EngineGeometry.blockPad + pitch * CGFloat(i) + (pitch - bore) / 2 }

    func boreCenter(_ i: Int) -> CGFloat { boreLeft(i) + bore / 2 }

    func pistonTop(_ i: Int) -> CGFloat { 226 + lifts[i] * 40 }

    func pinY(_ i: Int) -> CGFloat { EngineGeometry.crankY + lifts[i] * 40 }

    var journals: Int { cylinders + 1 }

    func journalX(_ k: Int) -> CGFloat { EngineGeometry.blockLeft + EngineGeometry.blockPad + pitch * CGFloat(k) }

    var block: ArtBox { ArtBox(x: EngineGeometry.blockLeft, y: EngineGeometry.blockTop, w: EngineGeometry.blockRight - EngineGeometry.blockLeft, h: EngineGeometry.blockH) }

    var bores: ArtBox {
        ArtBox(
            x: EngineGeometry.blockLeft + EngineGeometry.blockPad, y: EngineGeometry.boreTop, w: EngineGeometry.blockRight - EngineGeometry.blockLeft - 2 * EngineGeometry.blockPad,
            h: EngineGeometry.boreH
        )
    }

    var cover: ArtBox { ArtBox(x: 176, y: 64, w: 468, h: 48) }

    var head: ArtBox { ArtBox(x: EngineGeometry.blockLeft, y: 112, w: EngineGeometry.blockRight - EngineGeometry.blockLeft, h: 58) }

    var pan: ArtBox { ArtBox(x: EngineGeometry.blockLeft, y: 406, w: EngineGeometry.blockRight - EngineGeometry.blockLeft, h: 48) }

    var sump: ArtBox { ArtBox(x: 215, y: 451, w: 350, h: 42) }

    var flywheel: ArtBox { ArtBox(x: EngineGeometry.flywheelX, y: EngineGeometry.flywheelTop, w: EngineGeometry.flywheelW, h: EngineGeometry.flywheelH) }

    var crankBox: ArtBox { ArtBox(x: EngineGeometry.crankLeft, y: EngineGeometry.crankY - 40 - 15, w: EngineGeometry.crankRight - EngineGeometry.crankLeft, h: 2 * 40 + 30) }

    func piston(_ i: Int) -> ArtBox { ArtBox(x: boreLeft(i) + 2, y: pistonTop(i), w: bore - 4, h: EngineGeometry.pistonH) }

    func zone(_ spot: EngineSpot) -> ArtBox {
        switch spot {
        case .flywheel: return ArtBox(x: 668, y: 284, w: 104, h: 232)
        case .pistons:
            return ArtBox(
                x: EngineGeometry.blockLeft + EngineGeometry.blockPad, y: EngineGeometry.boreTop, w: EngineGeometry.blockRight - EngineGeometry.blockLeft - 2 * EngineGeometry.blockPad,
                h: 156
            )
        case .crank: return ArtBox(x: 160, y: 345, w: 500, h: 115)
        }
    }

    func marker(_ spot: EngineSpot) -> CGPoint {
        switch spot {
        case .flywheel: return CGPoint(x: EngineGeometry.flywheelX + EngineGeometry.flywheelW / 2, y: EngineGeometry.flywheelTop + 50)
        case .pistons: return CGPoint(x: (EngineGeometry.blockLeft + EngineGeometry.blockRight) / 2, y: 150)
        case .crank: return CGPoint(x: (EngineGeometry.blockLeft + EngineGeometry.blockRight) / 2, y: EngineGeometry.crankY + 62)
        }
    }

    func crank() -> [CGPoint] {
        var out = [CGPoint(x: EngineGeometry.crankLeft, y: EngineGeometry.crankY)]
        for i in 0..<cylinders where pinY(i) != EngineGeometry.crankY {
            let half = bore * 0.36
            out += [
                CGPoint(x: boreCenter(i) - half, y: EngineGeometry.crankY), CGPoint(x: boreCenter(i) - half, y: pinY(i)),
                CGPoint(x: boreCenter(i) + half, y: pinY(i)), CGPoint(x: boreCenter(i) + half, y: EngineGeometry.crankY),
            ]
        }
        out.append(CGPoint(x: EngineGeometry.crankRight, y: EngineGeometry.crankY))
        return out
    }

    func spotAt(_ ax: CGFloat, _ ay: CGFloat) -> EngineSpot? { EngineSpot.allCases.first { zone($0).holds(ax, ay) } }

    func inside(_ ax: CGFloat, _ ay: CGFloat) -> Bool {
        ax >= EngineArtSize.left && ax <= EngineArtSize.left + EngineArtSize.w && ay >= 0 && ay <= EngineArtSize.h
    }
}

struct SpotLook {
    let color: UIColor
    let dashed: Bool
    let ready: Bool
    let selected: Bool
}

struct EnginePen {
    let ctx: GraphicsContext
    let frame: EngineFrame
    let k: CGFloat

    func point(_ ax: CGFloat, _ ay: CGFloat) -> CGPoint { CGPoint(x: frame.x(ax) * k, y: (Board.h - frame.y(ay)) * k) }

    private func size(_ v: CGFloat) -> CGFloat { v * frame.scale * k }

    func fill(_ ax: CGFloat, _ ay: CGFloat, _ aw: CGFloat, _ ah: CGFloat, _ c: UIColor) {
        ctx.fill(Path(CGRect(origin: point(ax, ay), size: CGSize(width: size(aw), height: size(ah)))), with: .color(c.color))
    }

    func line(_ c: UIColor, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ w: CGFloat) {
        var path = Path()
        path.move(to: point(x1, y1))
        path.addLine(to: point(x2, y2))
        ctx.stroke(path, with: .color(c.color), lineWidth: size(w))
    }

    func dashes(_ c: UIColor, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ w: CGFloat) {
        let length = hypot(x2 - x1, y2 - y1)
        guard length > 0 else { return }
        let ux = (x2 - x1) / length
        let uy = (y2 - y1) / length
        var at: CGFloat = 0
        while at < length {
            let end = Swift.min(at + 14, length)
            line(c, x1 + ux * at, y1 + uy * at, x1 + ux * end, y1 + uy * end, w)
            at += 22
        }
    }

    func disc(_ c: UIColor, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        let centre = point(x, y)
        ctx.fill(Path(ellipseIn: CGRect(x: centre.x - size(r), y: centre.y - size(r), width: size(r) * 2, height: size(r) * 2)), with: .color(c.color))
    }

    func ring(_ c: UIColor, _ fill: UIColor, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ w: CGFloat = 3) {
        disc(c, x, y, r)
        disc(fill, x, y, r - w)
    }

    func box(_ c: UIColor, _ inner: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ t: CGFloat = 3) {
        fill(x, y, w, h, c)
        fill(x + t, y + t, w - 2 * t, h - 2 * t, inner)
    }

    func oval(_ c: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        ctx.fill(Path(ellipseIn: CGRect(origin: point(x, y), size: CGSize(width: size(w), height: size(h)))), with: .color(c.color))
    }

    func stroke(_ look: SpotLook, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ w: CGFloat) {
        if look.dashed { dashes(look.color, x1, y1, x2, y2, w) } else { line(look.color, x1, y1, x2, y2, w) }
    }

    func frameBox(_ look: SpotLook, _ inner: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ t: CGFloat) {
        guard look.dashed else { return box(look.color, inner, x, y, w, h, t) }
        fill(x, y, w, h, inner)
        dashes(look.color, x, y, x + w, y, t)
        dashes(look.color, x, y + h, x + w, y + h, t)
        dashes(look.color, x, y, x, y + h, t)
        dashes(look.color, x + w, y, x + w, y + h, t)
    }

    func dashedBox(_ c: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ t: CGFloat) {
        dashes(c, x, y, x + w, y, t)
        dashes(c, x, y + h, x + w, y + h, t)
        dashes(c, x, y, x, y + h, t)
        dashes(c, x + w, y, x + w, y + h, t)
    }

    func hoop(_ c: UIColor, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ w: CGFloat) {
        let centre = point(x, y)
        ctx.stroke(Path(ellipseIn: CGRect(x: centre.x - size(r), y: centre.y - size(r), width: size(r) * 2, height: size(r) * 2)), with: .color(c.color), lineWidth: size(w))
    }

    func tick(_ c: UIColor, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ w: CGFloat) {
        line(c, x - s, y, x - s * 0.3, y + s * 0.7, w)
        line(c, x - s * 0.3, y + s * 0.7, x + s, y - s * 0.7, w)
    }

    func label(_ string: String, _ x: CGFloat, _ y: CGFloat, _ c: UIColor) {
        ctx.draw(Text(string).font(.custom(FontName.regular, fixedSize: FontSize.small * k)).foregroundColor(c.color), at: point(x, y), anchor: .center)
    }
}

struct EngineArt {
    let geo: EngineGeometry

    func draw(_ s: EnginePen, _ looks: (EngineSpot) -> SpotLook, numbers: [EngineSpot: String]) {
        typealias G = EngineGeometry
        let grey = Theme.shade2
        let panel = Theme.panel
        let n = geo.cylinders
        let railLeft = geo.boreLeft(0) + geo.bore * 0.25
        let railRight = geo.boreLeft(n - 1) + geo.bore * 0.75
        s.box(grey, panel, railLeft - 30, 20, railRight - railLeft + 60, 24)
        for i in 0..<n { s.line(grey, geo.boreCenter(i), 44, geo.boreCenter(i), 62, 10) }
        s.box(grey, panel, 176, 64, 468, 48)
        s.line(grey, G.crankLeft, 92, 640, 92, 8)
        s.box(grey, panel, G.blockLeft, 112, G.blockRight - G.blockLeft, 58)
        let lobe = Swift.min(1, geo.bore / 84)
        for i in 0..<n {
            for side: CGFloat in [-1, 1] {
                let x = geo.boreCenter(i) + side * geo.bore * 0.21
                s.oval(grey, x - 9 * lobe, 77, 18 * lobe, 30)
                s.line(grey, x, 108, x, 160, 4)
                s.line(grey, x - 14 * lobe, 163, x + 14 * lobe, 163, 6)
            }
        }
        s.ring(grey, panel, G.crankLeft, 92, 26)
        s.dashes(grey, 126, 100, 136, 394, 3)
        s.dashes(grey, 174, 100, 164, 394, 3)
        s.ring(grey, panel, 118, 250, 20)
        s.line(grey, 98, 250, 64, 250, 10)

        s.box(grey, Theme.track, G.blockLeft, G.blockTop, G.blockRight - G.blockLeft, G.blockH)
        for i in 0..<n { s.fill(geo.boreLeft(i), G.boreTop, geo.bore, G.boreH, Theme.bg) }
        s.box(grey, panel, G.blockLeft, 406, G.blockRight - G.blockLeft, 48)
        s.box(grey, panel, 215, 451, 350, 42)
        s.line(grey, 226, 482, 554, 482, 8)

        switch geo.turbines {
        case 0:
            s.line(grey, G.blockRight, 140, 716, 140, 16)
            s.line(grey, 716, 140, 772, 214, 16)
            s.line(grey, 772, 214, 836, 214, 16)
        case 1:
            s.line(grey, G.blockRight, 140, 690, 140, 16)
            s.line(grey, 752, 168, 790, 214, 16)
            s.line(grey, 790, 214, 836, 214, 16)
            s.ring(grey, panel, 726, 140, 38)
            s.ring(grey, panel, 726, 140, 14)
        default:
            s.line(grey, G.blockRight, 126, 690, 126, 16)
            s.line(grey, 716, 150, 770, 190, 14)
            s.line(grey, 796, 206, 836, 214, 16)
            s.ring(grey, panel, 716, 126, 30)
            s.ring(grey, panel, 716, 126, 11)
            s.ring(grey, panel, 782, 196, 26)
            s.ring(grey, panel, 782, 196, 9)
        }

        let pistons = looks(.pistons)
        for i in 0..<n {
            let cx = geo.boreCenter(i)
            let top = geo.pistonTop(i)
            s.stroke(pistons, cx, top + G.pistonH - 12, cx, geo.pinY(i), 12)
            let piston = geo.piston(i)
            s.frameBox(pistons, Theme.track, piston.x, piston.y, piston.w, piston.h, 4)
            s.line(pistons.color, geo.boreLeft(i) + 8, top + 13, geo.boreLeft(i) + geo.bore - 8, top + 13, 2)
            s.line(pistons.color, geo.boreLeft(i) + 8, top + 23, geo.boreLeft(i) + geo.bore - 8, top + 23, 2)
        }

        let shaft = looks(.crank)
        let crank = geo.crank()
        for i in 0..<(crank.count - 1) { s.stroke(shaft, crank[i].x, crank[i].y, crank[i + 1].x, crank[i + 1].y, 16) }
        if !shaft.dashed { for p in crank { s.disc(shaft.color, p.x, p.y, 8) } }
        s.ring(grey, panel, G.crankLeft, G.crankY, 16)

        let wheel = looks(.flywheel)
        s.frameBox(wheel, Theme.track, G.flywheelX, G.flywheelTop, G.flywheelW, G.flywheelH, 4)
        for dy: CGFloat in [12, 26, G.flywheelH - 26, G.flywheelH - 12] {
            s.line(wheel.color, G.flywheelX + 7, G.flywheelTop + dy, G.flywheelX + G.flywheelW - 7, G.flywheelTop + dy, 3)
        }
        s.dashes(grey, G.flywheelX + G.flywheelW, G.crankY, 776, G.crankY, 18)

        for spot in EngineSpot.allCases {
            let look = looks(spot)
            let m = geo.marker(spot)
            if look.selected { s.ring(look.color, Theme.panel, m.x, m.y, 27) }
            s.disc(look.color, m.x, m.y, 18)
            if look.ready {
                s.disc(Theme.bg, m.x + 18, m.y - 18, 10)
                s.disc(Theme.accent2, m.x + 18, m.y - 18, 7)
            }
            if let number = numbers[spot] { s.label(number, m.x, m.y, Theme.bg) }
        }
    }
}
