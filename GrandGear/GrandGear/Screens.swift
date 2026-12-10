import GrandGearSim
import SwiftUI

func gameText(_ string: String, _ font: String = FontName.regular, _ size: CGFloat = FontSize.small, _ color: UIColor = Theme.text, k: CGFloat) -> some View {
    Text(string)
        .font(.custom(font, fixedSize: size * k))
        .foregroundColor(color.color)
        .lineLimit(1)
        .minimumScaleFactor(0.4)
}

struct BoardScreen<Content: View, Cover: View>: View {
    let covered: Bool
    @ViewBuilder let content: (CGFloat) -> Content
    @ViewBuilder let cover: (CGFloat) -> Cover

    private func board<Inner: View>(_ k: CGFloat, @ViewBuilder _ inner: () -> Inner) -> some View {
        ZStack { inner() }
            .frame(width: Board.w * k, height: Board.h * k)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea(edges: .vertical)
    }

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let k = (geo.size.height + insets.top + insets.bottom) / Board.h
            ZStack {
                board(k) { content(k) }
                if covered {
                    Theme.bg.color.opacity(0.85).ignoresSafeArea()
                    board(k) { cover(k) }
                }
            }
        }
        .background(
            LinearGradient(colors: [Theme.bg.color, Theme.panel.color], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        )
    }
}

struct ScreenHead: View {
    let texts: Texts
    let title: String
    let backId: String
    let k: CGFloat
    var backEnabled = true
    let back: () -> Void

    var body: some View {
        let label = texts.get("grand_gear_common_button_back")
        Plate(label: label, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .pressable(id: backId, label: label) { if backEnabled { back() } }
            .at(30, 636, 200, 60, k: k)
        gameText(title, FontName.bold, FontSize.title, Theme.text, k: k)
            .at(340, 636, 600, 64, k: k)
    }
}

struct Sketch {
    let ctx: GraphicsContext
    let u: CGFloat
    let mid: CGPoint

    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: mid.x + x * u, y: mid.y - y * u)
    }

    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color, radius: CGFloat = 0) {
        let area = CGRect(x: mid.x + x * u, y: mid.y - (y + h) * u, width: w * u, height: h * u)
        ctx.fill(Path(roundedRect: area, cornerRadius: Swift.min(radius, w / 2, h / 2) * u), with: .color(color))
    }

    func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x: mid.x + (x - r) * u, y: mid.y - (y + r) * u, width: r * 2 * u, height: r * 2 * u)), with: .color(color))
    }

    func polygon(_ corners: [(CGFloat, CGFloat)], _ color: Color) {
        var path = Path()
        path.addLines(corners.map { point($0.0, $0.1) })
        path.closeSubpath()
        ctx.fill(path, with: .color(color))
    }

    func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ width: CGFloat, _ color: Color) {
        var path = Path()
        path.move(to: point(x1, y1))
        path.addLine(to: point(x2, y2))
        ctx.stroke(path, with: .color(color), lineWidth: width * u)
    }

    func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ width: CGFloat, _ fromDeg: CGFloat, _ sweepDeg: CGFloat, _ color: Color) {
        let count = Swift.max(Int((abs(sweepDeg) / 6).rounded(.up)), 1)
        var path = Path()
        path.addLines(
            (0...count).map { step in
                let angle = (fromDeg + sweepDeg * CGFloat(step) / CGFloat(count)) * .pi / 180
                return point(x + cos(angle) * r, y + sin(angle) * r)
            }
        )
        ctx.stroke(path, with: .color(color), lineWidth: width * u)
    }

    func diamond(_ halfW: CGFloat, _ halfH: CGFloat, _ color: Color) {
        polygon([(-halfW, 0), (0, halfH), (halfW, 0), (0, -halfH)], color)
    }

    func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        polygon(
            (0..<8).map { corner in
                let reach = corner % 2 == 0 ? r : r * 0.3
                let angle = CGFloat(corner) * .pi / 4
                return (x + cos(angle) * reach, y + sin(angle) * reach)
            },
            color
        )
    }

    func label(_ string: String, _ x: CGFloat, _ top: CGFloat, _ anchor: UnitPoint, _ color: UIColor, size: CGFloat = FontSize.small) {
        let font = size == FontSize.small ? FontName.regular : FontName.bold
        ctx.draw(Text(string).font(.custom(font, fixedSize: size * u)).foregroundColor(color.color), at: point(x, top - size * capPart), anchor: anchor)
    }
}

let capPart: CGFloat = 0.35

func boardText(
    _ string: String, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ alignment: Alignment, _ color: UIColor, size: CGFloat = FontSize.small,
    id: String, k: CGFloat
) -> some View {
    gameText(string, size == FontSize.small ? FontName.regular : FontName.bold, size, color, k: k)
        .accessibilityIdentifier(id)
        .at(x, top - size * (capPart + 0.6), w, size * 1.2, k: k, alignment: alignment)
}

func boardKey(
    _ label: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, primary: Bool = false, size: CGFloat = FontSize.ui, id: String, k: CGFloat,
    action: @escaping () -> Void
) -> some View {
    Plate(label: label, primary: primary, fontName: FontName.bold, fontSize: size, k: k)
        .pressable(id: id, label: label, selected: primary, action: action)
        .at(x, y, w, h, k: k)
}

func boardSheet(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, edge: UIColor = Theme.shade2, k: CGFloat) -> some View {
    ZStack {
        RoundedRectangle(cornerRadius: 24 * k).fill(edge.color)
        RoundedRectangle(cornerRadius: 22 * k).fill(Theme.panel.color).padding(2 * k)
    }
    .at(x - 2, y - 2, w + 4, h + 4, k: k)
}

struct PausedCover: View {
    let texts: Texts
    let prefix: String
    let k: CGFloat
    let resume: () -> Void

    var body: some View {
        let label = texts.get("grand_gear_tune_paused")
        Color.clear
            .contentShape(Rectangle())
            .modifier(OnPress { if $0 { resume() } })
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("\(prefix)Resume")
            .at(-640, 0, Board.w + 1280, Board.h, k: k)
        boardText(label, 240, 300, 800, .center, Theme.accent2, size: FontSize.ui, id: "\(prefix)Paused", k: k)
            .allowsHitTesting(false)
    }
}

struct KnockStar: View {
    var body: some View {
        Drawing(side: 2) { $0.star(0, 0, 1, Theme.stateRisk.color) }
    }
}

struct Drawing: View {
    let side: CGFloat
    let draw: (Sketch) -> Void

    var body: some View {
        Canvas { ctx, size in
            draw(Sketch(ctx: ctx, u: size.width / side, mid: CGPoint(x: size.width / 2, y: size.height / 2)))
        }
    }
}

struct TierMark: View {
    static let side: CGFloat = 28

    let tier: PartTier

    var body: some View {
        Drawing(side: TierMark.side) { s in
            let r: CGFloat = 10
            let color = Theme.tier(tier).color
            switch tier {
            case .common: s.rect(-r, -r * 0.25, r * 2, r * 0.5, color)
            case .rare: s.circle(0, 0, r, color)
            case .epic: s.diamond(r * 1.1, r * 1.4, color)
            }
        }
    }
}

struct ZoneMark: View {
    static let side: CGFloat = 40

    let zone: MergeZone
    var framed = true

    var body: some View {
        Drawing(side: ZoneMark.side) { s in
            let r: CGFloat = 11
            let ink = (zone == .miss ? Theme.muted : Theme.bg).color
            if framed { s.rect(-20, -20, 40, 40, Theme.zone(zone).color, radius: 8) }
            switch zone {
            case .miss: s.rect(-r, -r * 0.22, r * 2, r * 0.45, ink)
            case .green: s.rect(-r * 0.8, -r * 0.8, r * 1.6, r * 1.6, ink)
            case .blue: s.circle(0, 0, r, ink)
            case .purple: s.diamond(r, r * 1.3, ink)
            }
        }
    }
}

struct LootBox: View {
    static let side: CGFloat = 2

    let tint: UIColor
    var open: CGFloat = 0

    private var dark: Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        tint.getRed(&r, green: &g, blue: &b, alpha: &a)
        return Color(red: r * 0.6, green: g * 0.6, blue: b * 0.6)
    }

    var body: some View {
        Drawing(side: LootBox.side) { s in
            let bodyTop: CGFloat = 0.12
            if open > 0 { s.rect(-0.42, bodyTop - 0.04, 0.84, 0.12, Theme.sand.color.opacity(open), radius: 0.05) }
            s.rect(-0.5, -0.5, 1, 0.62, dark, radius: 0.12)
            s.rect(-0.09, -0.5, 0.18, 0.62, tint.color)
            let lidY = bodyTop + open * 0.5
            s.rect(-0.56, lidY, 1.12, 0.3, tint.color, radius: 0.1)
            s.rect(-0.09, lidY, 0.18, 0.3, dark)
            if open < 0.3 { s.rect(-0.07, bodyTop - 0.08, 0.14, 0.2, Theme.text.color, radius: 0.04) }
        }
    }
}

struct BoxIcon: View {
    static let side: CGFloat = 2

    let ink: UIColor
    let cut: UIColor

    var body: some View {
        Drawing(side: BoxIcon.side) { s in
            s.rect(-0.9, -0.85, 1.8, 1.1, ink.color, radius: 0.2)
            s.rect(-1, 0.2, 2, 0.65, ink.color, radius: 0.2)
            s.rect(-1, 0.16, 2, 0.08, cut.color)
            s.rect(-0.1, -0.85, 0.2, 0.9, cut.color)
        }
    }
}

struct CheckMark: View {
    static let side: CGFloat = 1.2

    var body: some View {
        Drawing(side: CheckMark.side) { s in
            s.line(-0.5, 0, -0.12, -0.4, 8.0 / 46, Theme.accent.color)
            s.line(-0.12, -0.4, 0.55, 0.45, 8.0 / 46, Theme.accent.color)
        }
    }
}

struct Rays: View {
    let inner: CGFloat
    let outer: CGFloat
    let count: Int
    let spin: CGFloat
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let s = Sketch(ctx: ctx, u: size.width / (outer * 2), mid: CGPoint(x: size.width / 2, y: size.height / 2))
            for ray in 0..<count {
                let angle = (spin + CGFloat(ray) * 360 / CGFloat(count)) * .pi / 180
                s.line(cos(angle) * inner, sin(angle) * inner, cos(angle) * outer, sin(angle) * outer, 10, color)
            }
        }
    }
}

struct ProgressRing: View {
    let fraction: CGFloat
    let thickness: CGFloat

    var body: some View {
        ZStack {
            Circle().strokeBorder(Theme.track.color, lineWidth: thickness)
            Circle().inset(by: thickness / 2)
                .trim(from: 0, to: Swift.min(Swift.max(fraction, 0), 1))
                .stroke(Theme.accent.color, lineWidth: thickness)
                .rotationEffect(.degrees(-90))
        }
    }
}

@ViewBuilder
func practiceCover(_ texts: Texts, zone: FlashZone?, badge: Bool, line: String, done: String, go: String, k: CGFloat, action: @escaping () -> Void) -> some View {
    let r = CGRect(x: 260, y: 240, width: 760, height: 240)
    let top = r.maxY
    let textX = badge ? r.minX + 100 : r.minX + 40
    boardSheet(r.minX, r.minY, r.width, r.height, k: k)
    if badge, let zone {
        Canvas { ctx, size in
            Sketch(ctx: ctx, u: size.height / Board.h, mid: CGPoint(x: 0, y: size.height)).flashBadge(zone, r.minX + 40, top - 86)
        }
        .allowsHitTesting(false)
        .at(0, 0, Board.w, Board.h, k: k)
    }
    boardText(texts.get("grand_gear_coach_practice_title"), r.minX, top - 16, r.width, .center, Theme.text, size: FontSize.ui, id: "practiceTitle", k: k)
    boardText(line, textX, top - 54, r.maxX - 40 - textX, .leading, Theme.text, id: "practiceText", k: k)
    boardText(
        texts.format("grand_gear_coach_says", texts.get("grand_gear_coach_ray"), texts.get(done)), r.minX + 40, top - 110, r.width - 80, .leading, Theme.accent,
        id: "practiceDone", k: k
    )
    boardKey(texts.get(go), 440, 270, 400, 60, primary: true, id: "practiceGo", k: k, action: action)
}

func coachSpot(_ id: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, k: CGFloat) -> some View {
    Color.clear.allowsHitTesting(false).coachTarget(id).at(x, y, w, h, k: k)
}
