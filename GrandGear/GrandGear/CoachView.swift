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
    static let bubbleW: CGFloat = 600
    static let skipW: CGFloat = 230
    static let skipH: CGFloat = 48
    static let pointer: CGFloat = 22
    static let ring: CGFloat = 4
    static let ringGap: CGFloat = 6
    static let minSideW: CGFloat = 300
    static let cardW: CGFloat = 470
    static let cardRow: CGFloat = 48
    static let cardHead: CGFloat = 56
    static let dialogW: CGFloat = 660
    static let dialogH: CGFloat = 440
    static let dialogIcon: CGFloat = 60
    static let checkStep: CGFloat = 38

    static func bubble(hole: CGRect?, left: Bool, width: CGFloat, height: CGFloat, measure: (CGFloat) -> CGFloat) -> CGRect {
        guard let hole else {
            let w = Swift.min(bubbleW, width - 2 * edge)
            return CGRect(x: (width - w) / 2, y: edge, width: w, height: measure(w))
        }
        let room = hole.minX - edge - pointer - ringGap
        if left, room >= minSideW {
            let w = Swift.min(bubbleW, room)
            let h = measure(w)
            return CGRect(x: edge + room - w, y: Swift.min(Swift.max(hole.maxY - h, edge), height - edge - h), width: w, height: h)
        }
        let w = Swift.min(bubbleW, width - 2 * edge)
        let h = measure(w)
        let x = Swift.min(Swift.max(hole.midX - w / 2, edge), width - edge - w)
        let above = hole.minY - pointer - ringGap - h
        let below = hole.maxY + pointer + ringGap
        let y: CGFloat
        if above >= edge {
            y = above
        } else if below + h <= height - edge {
            y = below
        } else if hole.minY > height - hole.maxY {
            y = edge
        } else {
            y = height - edge - h
        }
        return CGRect(x: x, y: y, width: w, height: h)
    }
}

struct CoachTargets: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] = [:]

    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    func coachTarget(_ id: String) -> some View {
        anchorPreference(key: CoachTargets.self, value: .bounds) { [id: $0] }
    }

    func coachPoint(_ point: CoachPoint?, texts: Texts, skip: @escaping () -> Void) -> some View {
        overlayPreferenceValue(CoachTargets.self) { anchors in
            GeometryReader { proxy in
                if let point {
                    CoachPointLayer(point: point, hole: anchors[point.target].map { proxy[$0] }, size: proxy.size, texts: texts, skip: skip)
                }
            }
            .ignoresSafeArea()
        }
    }
}

extension Measure {
    static func height(_ string: String, width: CGFloat, _ font: String = FontName.regular, _ size: CGFloat = FontSize.small) -> CGFloat {
        guard let face = UIFont(name: font, size: size) else { return 0 }
        let box = (string as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: face], context: nil
        )
        return ceil(box.height)
    }
}

private extension View {
    func box(_ r: CGRect, _ k: CGFloat, alignment: Alignment = .center) -> some View {
        frame(width: r.width * k, height: r.height * k, alignment: alignment).position(x: r.midX * k, y: r.midY * k)
    }
}

struct SkipDialog: View {
    let texts: Texts
    let k: CGFloat
    let yes: () -> Void
    let no: () -> Void

    private typealias L = CoachLayout

    var body: some View {
        let d = CGRect(x: (Board.w - L.dialogW) / 2, y: (Board.h - L.dialogH) / 2, width: L.dialogW, height: L.dialogH)
        let top = d.maxY
        let cx = d.midX
        let iconY = top - 22 - L.dialogIcon
        let points = ["grand_gear_coach_skip_car", "grand_gear_coach_skip_king", "grand_gear_coach_skip_parts"]
        let yesW: CGFloat = 250
        let noW: CGFloat = 270
        let yesX = cx - (yesW + 16 + noW) / 2
        ZStack {
            Theme.dim.color.ignoresSafeArea().contentShape(Rectangle()).onTapGesture {}
            ZStack {
                BoardCanvas(k: k) { s in
                    s.rect(d.minX - 2, d.minY - 2, d.width + 4, d.height + 4, Theme.shade2.color, radius: 18)
                    s.rect(d.minX, d.minY, d.width, d.height, Theme.panel.color, radius: 16)
                    s.rect(cx - L.dialogIcon / 2, iconY, L.dialogIcon, L.dialogIcon, Theme.track.color, radius: 12)
                    for dx in [-12, 4] as [CGFloat] {
                        s.line(cx + dx - 6, iconY + 44, cx + dx + 6, iconY + 30, 4, Theme.accent2.color)
                        s.line(cx + dx + 6, iconY + 30, cx + dx - 6, iconY + 16, 4, Theme.accent2.color)
                    }
                    s.rect(d.minX + 40, top - 214, d.width - 80, 2, Theme.shade2.color)
                    for i in points.indices { s.check(d.minX + 56, top - 244 - CGFloat(i) * L.checkStep, 20, Theme.accent.color, 4) }
                }
                boardText(texts.get("grand_gear_coach_skip_title"), d.minX, iconY - 14, d.width, .center, Theme.text, size: FontSize.ui, id: "skipTitle", k: k)
                Text(texts.get("grand_gear_coach_skip_body"))
                    .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                    .foregroundColor(Theme.muted.color)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .at(d.minX + 40, top - 210, d.width - 80, 70, k: k, alignment: .top)
                ForEach(points.indices, id: \.self) { i in
                    boardText(texts.get(points[i]), d.minX + 80, top - 232 - CGFloat(i) * L.checkStep, d.width - 120, .leading, Theme.text, id: "skipPoint\(i)", k: k)
                }
                boardKey(texts.get("grand_gear_coach_skip_yes"), yesX, d.minY + 28, yesW, 62, id: "skipYes", k: k, action: yes)
                boardKey(texts.get("grand_gear_coach_skip_no"), yesX + yesW + 16, d.minY + 28, noW, 62, primary: true, id: "skipNo", k: k, action: no)
            }
            .frame(width: Board.w * k, height: Board.h * k)
        }
    }
}

struct CoachPointLayer: View {
    let point: CoachPoint
    let hole: CGRect?
    let size: CGSize
    let texts: Texts
    let skip: () -> Void
    @State private var asking = false
    @State private var shownAt = Date()

    private typealias L = CoachLayout

    var body: some View {
        let k = size.height / Board.h
        let width = size.width / k
        let height = Board.h
        let h = hole.map { CGRect(x: $0.minX / k, y: $0.minY / k, width: $0.width / k, height: $0.height / k) }
        let text = point.text(texts)
        let bubble = L.bubble(hole: h, left: point.left, width: width, height: height) { w in
            L.pad + L.nameH + Measure.height(text, width: w - 2 * L.pad) + L.pad + (point.skip ? L.skipH + 12 : 0)
        }
        let frame = point.mode == .frame
        let dim = Theme.bg.color.opacity(L.dim)
        ZStack(alignment: .topLeading) {
            if frame, let h {
                let g = h.insetBy(dx: -L.ringGap, dy: -L.ringGap)
                let blocked = dim.contentShape(Rectangle()).onTapGesture {}
                blocked.box(CGRect(x: -4, y: -4, width: g.minX + 4, height: height + 8), k)
                blocked.box(CGRect(x: g.maxX, y: -4, width: width - g.maxX + 4, height: height + 8), k)
                blocked.box(CGRect(x: g.minX, y: -4, width: g.width, height: g.minY + 4), k)
                blocked.box(CGRect(x: g.minX, y: g.maxY, width: g.width, height: height - g.maxY + 4), k)
            }
            if let h {
                let g = h.insetBy(dx: -L.ringGap, dy: -L.ringGap)
                RoundedRectangle(cornerRadius: 6 * k).strokeBorder(Theme.accent.color.opacity(0.35), lineWidth: L.ring * k)
                    .box(g.insetBy(dx: -L.ring * 2, dy: -L.ring * 2), k)
                    .allowsHitTesting(false)
                RoundedRectangle(cornerRadius: 4 * k).strokeBorder(Theme.accent.color, lineWidth: L.ring * k)
                    .box(g, k)
                    .allowsHitTesting(false)
            }
            Group {
                RoundedRectangle(cornerRadius: 16 * k).fill(Theme.shade2.color).box(bubble.insetBy(dx: -2, dy: -2), k)
                RoundedRectangle(cornerRadius: 14 * k).fill(Theme.panel.color).box(bubble, k)
                gameText(texts.get("grand_gear_coach_ray"), FontName.bold, FontSize.ui, Theme.accent, k: k)
                    .box(CGRect(x: bubble.minX + L.pad, y: bubble.minY + L.pad - 4, width: bubble.width - 2 * L.pad, height: L.nameH), k, alignment: .leading)
                Text(text)
                    .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                    .foregroundColor(Theme.text.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("coachHint")
                    .box(CGRect(x: bubble.minX + L.pad, y: bubble.minY + L.pad + L.nameH, width: bubble.width - 2 * L.pad, height: bubble.height - 2 * L.pad - L.nameH - (point.skip ? L.skipH + 12 : 0)), k, alignment: .topLeading)
                if point.skip {
                    gameText(point.partText(texts), FontName.regular, FontSize.small, Theme.muted, k: k)
                        .accessibilityIdentifier("coachPart")
                        .box(CGRect(x: bubble.minX + L.pad, y: bubble.maxY - L.pad - L.skipH, width: bubble.width - 3 * L.pad - L.skipW, height: L.skipH), k, alignment: .leading)
                }
            }
            .allowsHitTesting(frame)
            if point.skip {
                Plate(label: texts.get("grand_gear_coach_skip"), primary: false, fontName: FontName.bold, fontSize: FontSize.small, k: k)
                    .pressable(id: "coachSkip", label: texts.get("grand_gear_coach_skip")) {
                        if Date().timeIntervalSince(shownAt) >= CoachShow.armSeconds { asking = true }
                    }
                    .box(CGRect(x: bubble.maxX - L.pad - L.skipW, y: bubble.maxY - L.pad - L.skipH, width: L.skipW, height: L.skipH), k)
            }
            if asking {
                SkipDialog(texts: texts, k: k, yes: {
                    asking = false
                    skip()
                }, no: { asking = false })
                .frame(width: size.width, height: size.height)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .onChange(of: point) { _ in shownAt = Date() }
    }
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
    var skip: () -> Void = {}
    let next: () -> Void
    @State private var shownAt = Date()
    @State private var asking = false

    private typealias L = CoachLayout

    private static let planRows = [
        "grand_gear_coach_plan_lost", "grand_gear_coach_plan_now", "grand_gear_coach_plan_gearbox", "grand_gear_coach_plan_suspension", "grand_gear_coach_plan_purple",
    ]

    private var panel: CGRect {
        CGRect(x: L.edge, y: show.top ? Board.h - L.edge - L.sceneH : L.edge, width: Board.w - 2 * L.edge, height: L.sceneH)
    }

    private var plan: CGRect {
        let h = L.cardHead + L.cardRow * CGFloat(CoachLayer.planRows.count) + L.pad
        return CGRect(x: Board.w - L.edge - L.cardW, y: panel.maxY + 20, width: L.cardW, height: h)
    }

    private func planRowY(_ i: Int) -> CGFloat { plan.maxY - L.cardHead - L.cardRow * CGFloat(i) - L.cardRow / 2 }

    @ViewBuilder
    private func planTexts(_ k: CGFloat) -> some View {
        let c = plan
        boardText(texts.get("grand_gear_coach_plan_title"), c.minX + L.pad, c.maxY - L.pad, c.width - 2 * L.pad, .leading, Theme.muted, id: "planTitle", k: k)
        ForEach(CoachLayer.planRows.indices, id: \.self) { i in
            let ink = i == 0 ? Theme.stateRisk : i == 1 ? Theme.text : Theme.muted
            let top = planRowY(i) + FontSize.small * 0.36
            boardText(texts.get(CoachLayer.planRows[i]), c.minX + L.pad + 36, top, c.width - 2 * L.pad - 160, .leading, ink, id: "planRow\(i)", k: k)
            if i > 0 {
                let tag = i == 1 ? texts.get("grand_gear_coach_plan_now_tag") : texts.format("grand_gear_coach_plan_chapter", String(i - 1))
                boardText(tag, c.maxX - L.pad - 120, top, 120, .trailing, i == 1 ? Theme.accent : Theme.muted, id: "planTag\(i)", k: k)
            }
        }
    }

    private func planShapes(_ s: Sketch) {
        let c = plan
        s.rect(c.minX - 2, c.minY - 2, c.width + 4, c.height + 4, Theme.shade2.color, radius: 16)
        s.rect(c.minX, c.minY, c.width, c.height, Theme.bg.color, radius: 14)
        for i in CoachLayer.planRows.indices {
            let cy = planRowY(i)
            let cx = c.minX + L.pad + 12
            switch i {
            case 0:
                s.line(cx - 9, cy - 9, cx + 9, cy + 9, 4, Theme.stateRisk.color)
                s.line(cx - 9, cy + 9, cx + 9, cy - 9, 4, Theme.stateRisk.color)
            case 1:
                s.circle(cx, cy, 10, Theme.accent.color)
            default:
                s.circle(cx, cy, 10, Theme.muted.color)
                s.circle(cx, cy, 7, Theme.bg.color)
            }
        }
    }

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
                if show.scene.planCard { planShapes(s) }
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
            let partRight = show.skip ? p.maxX - L.pad - L.skipW - 16 : p.maxX - L.pad
            boardText(show.part(texts), partRight - 300, nameTop - 4, 300, .trailing, Theme.muted, id: "coachPart", k: k)
            if show.scene.planCard { planTexts(k) }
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
            if show.skip {
                let skipLabel = texts.get("grand_gear_coach_skip")
                Plate(label: skipLabel, primary: false, fontName: FontName.bold, fontSize: FontSize.small, k: k)
                    .pressable(id: "coachSkip", label: skipLabel) {
                        if Date().timeIntervalSince(shownAt) >= CoachShow.armSeconds { asking = true }
                    }
                    .at(p.maxX - L.pad - L.skipW, p.maxY - L.pad - L.skipH, L.skipW, L.skipH, k: k)
            }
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
                if asking {
                    SkipDialog(texts: texts, k: k, yes: {
                        asking = false
                        skip()
                    }, no: { asking = false })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(edges: .vertical)
                }
            }
        }
        .onChange(of: show) { _ in shownAt = Date() }
    }
}

struct RayOnce: ViewModifier {
    let scene: CoachScene
    let mark: OnboardingMark
    @ObservedObject var wallet: Wallet
    let texts: Texts
    let active: Bool
    let arg: String
    let done: () -> Void
    @State private var show: CoachShow?

    func body(content: Content) -> some View {
        content
            .overlay {
                if active, ChapterGuide.lessonDue(wallet.onboarding, mark), let show {
                    CoachLayer(show: show, texts: texts) { next(show) }
                }
            }
            .onAppear { show = CoachShow(scene, arg: arg) }
    }

    private func next(_ now: CoachShow) {
        var after = now
        guard after.next() else { return show = after }
        wallet.onboardingSeen { $0.mark(mark) }
        done()
    }
}

extension View {
    func rayOnce(_ scene: CoachScene, _ mark: OnboardingMark, wallet: Wallet, texts: Texts, active: Bool = true, arg: String = "", done: @escaping () -> Void = {}) -> some View {
        modifier(RayOnce(scene: scene, mark: mark, wallet: wallet, texts: texts, active: active, arg: arg, done: done))
    }
}
