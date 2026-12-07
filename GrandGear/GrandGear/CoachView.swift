import GrandGearSim
import SwiftUI

enum CoachLayout {
    static let edge: CGFloat = 16
    static let pad: CGFloat = 20
    static let sceneH: CGFloat = 190
    static let portraitX: CGFloat = 14
    static let textFromPortrait: CGFloat = 206
    static let textFromEdge: CGFloat = 30
    static let nextW: CGFloat = 230
    static let nextH: CGFloat = 60
    static let nameH: CGFloat = 34
    static let giftW: CGFloat = 470
    static let giftH: CGFloat = 100
    static let giftIcon: CGFloat = 64
    static let bustW: CGFloat = 170
    static let bustH: CGFloat = 200
    static let dim: CGFloat = 0.5
}

extension Sketch {
    func ellipse(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x: mid.x + x * u, y: mid.y - (y + h) * u, width: w * u, height: h * u)), with: .color(color))
    }

    func pie(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ fromDeg: CGFloat, _ sweepDeg: CGFloat, _ color: Color) {
        let steps = 32
        let rim = (0...steps).map { step -> (CGFloat, CGFloat) in
            let angle = (fromDeg + sweepDeg * CGFloat(step) / CGFloat(steps)) * .pi / 180
            return (x + cos(angle) * r, y + sin(angle) * r)
        }
        polygon([(x, y)] + rim, color)
    }

    func rayBust(_ left: CGFloat, _ bottom: CGFloat, _ height: CGFloat) {
        let k = height / CoachLayout.bustH
        func x(_ svg: CGFloat) -> CGFloat { left + svg * k }
        func y(_ svg: CGFloat) -> CGFloat { bottom + (CoachLayout.bustH - svg) * k }
        let overalls = Theme.mentorOveralls.color
        let skin = Theme.mentorSkin.color
        let shade = Theme.mentorSkinShade.color
        let beard = Theme.mentorBeard.color
        rect(x(10), y(200), 150 * k, 60 * k, overalls, radius: 30 * k)
        rect(x(10), y(200), 150 * k, 30 * k, overalls)
        line(x(52), y(146), x(62), y(200), 8 * k, Theme.shade2.color)
        line(x(118), y(146), x(108), y(200), 8 * k, Theme.shade2.color)
        polygon([(x(118), y(150)), (x(150), y(190)), (x(134), y(196))], beard)
        polygon([(x(118), y(150)), (x(134), y(196)), (x(112), y(158))], beard)
        rect(x(72), y(144), 26 * k, 32 * k, shade, radius: 8 * k)
        ellipse(x(42), y(97), 14 * k, 22 * k, shade)
        ellipse(x(49), y(124), 72 * k, 84 * k, skin)
        ellipse(x(51), y(128), 68 * k, 34 * k, beard)
        ellipse(x(56), y(113), 58 * k, 20 * k, skin)
        line(x(74), y(104), x(85), y(107), 3 * k, Theme.mentorMouth.color)
        line(x(85), y(107), x(96), y(104), 3 * k, Theme.mentorMouth.color)
        ellipse(x(68), y(87), 8 * k, 10 * k, Theme.bg.color)
        ellipse(x(94), y(87), 8 * k, 10 * k, Theme.bg.color)
        line(x(63), y(70), x(80), y(72), 4 * k, Theme.muted.color)
        line(x(90), y(72), x(107), y(70), 4 * k, Theme.muted.color)
        pie(x(85.5), y(64), 38.5 * k, 0, 180, Theme.mentorCap.color)
        rect(x(47), y(66), 77 * k, 4 * k, Theme.mentorCap.color)
        polygon([(x(118), y(62)), (x(146), y(66)), (x(120), y(70))], Theme.mentorCap.color)
        rect(x(47), y(64), 77 * k, 6 * k, Theme.accent.color)
    }
}

struct CoachLayer: View {
    let show: CoachShow
    let texts: Texts
    let next: () -> Void
    @State private var shownAt = Date()

    private typealias L = CoachLayout

    private var panel: CGRect { CGRect(x: L.edge, y: L.edge, width: Board.w - 2 * L.edge, height: L.sceneH) }

    private func content(_ k: CGFloat) -> some View {
        let p = panel
        let ray = show.say.speaker == .ray
        let textX = p.minX + (ray ? L.textFromPortrait : L.textFromEdge)
        let nextX = p.maxX - L.pad - L.nextW
        let nameTop = p.maxY - L.pad - 4
        let name = show.name(texts)
        let nameW = Measure.width(name, FontName.bold, FontSize.ui)
        let gift = CGRect(x: Board.w - L.edge - L.giftW, y: p.maxY + 20, width: L.giftW, height: L.giftH)
        let nextLabel = texts.get("grand_gear_coach_next")
        return ZStack {
            BoardCanvas(k: k) { s in
                s.rect(p.minX - 2, p.minY - 2, p.width + 4, p.height + 4, Theme.shade2.color, radius: 18)
                s.rect(p.minX, p.minY, p.width, p.height, Theme.panel.color, radius: 16)
                if ray { s.rayBust(p.minX + L.portraitX, p.minY + 4, p.height - 8) }
                if show.gift {
                    s.rect(gift.minX - 2, gift.minY - 2, gift.width + 4, gift.height + 4, Theme.accent.color, radius: 16)
                    s.rect(gift.minX, gift.minY, gift.width, gift.height, Theme.bg.color, radius: 14)
                    s.rect(gift.minX + L.pad, gift.minY + (L.giftH - L.giftIcon) / 2, L.giftIcon, L.giftIcon, Theme.track.color, radius: 12)
                }
            }
            if show.gift {
                PartIcon(slot: "gearbox", ink: Theme.tierCommon, bg: Theme.track)
                    .at(gift.minX + L.pad, gift.minY + (L.giftH - L.giftIcon) / 2, L.giftIcon, L.giftIcon, k: k)
                let giftX = gift.minX + L.pad * 2 + L.giftIcon
                boardText(texts.get("grand_gear_coach_gift_title"), giftX, gift.maxY - L.pad - 4, gift.maxX - L.pad - giftX, .leading, Theme.accent, id: "coachGiftTitle", k: k)
                boardText(show.note, giftX, gift.minY + L.pad + 26, gift.maxX - L.pad - giftX, .leading, Theme.muted, id: "coachGiftNote", k: k)
            }
            boardText(name, textX, nameTop, nextX - textX, .leading, ray ? Theme.accent : Theme.accent2, size: FontSize.ui, id: "coachName", k: k)
            if ray {
                boardText(texts.get("grand_gear_coach_ray_about"), textX + nameW + 16, nameTop - 4, p.maxX - L.pad - textX - nameW - 16, .leading, Theme.muted, id: "coachAbout", k: k)
            }
            boardText(show.part(texts), p.maxX - L.pad - 300, nameTop - 4, 300, .trailing, Theme.muted, id: "coachPart", k: k)
            Text(show.text(texts))
                .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                .foregroundColor(Theme.text.color)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("coachText")
                .at(textX, p.minY + L.pad, nextX - 24 - textX, nameTop - L.nameH - 14 - p.minY - L.pad, k: k, alignment: .topLeading)
            Plate(label: nextLabel, primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .at(nextX, p.minY + L.pad, L.nextW, L.nextH, k: k)
            Color.clear
                .contentShape(Rectangle())
                .pressable(id: "coachNext", label: nextLabel) {
                    if Date().timeIntervalSince(shownAt) >= CoachShow.armSeconds { next() }
                }
                .at(-640, 0, Board.w + 1280, Board.h, k: k)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let k = (geo.size.height + insets.top + insets.bottom) / Board.h
            ZStack {
                Theme.bg.color.opacity(L.dim).ignoresSafeArea()
                ZStack { content(k) }
                    .frame(width: Board.w * k, height: Board.h * k)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(edges: .vertical)
            }
        }
        .onChange(of: show) { _ in shownAt = Date() }
    }
}
