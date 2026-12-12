import GrandGearSim
import SwiftUI

enum CampaignLayout {
    static let mapX: CGFloat = 40
    static let mapY: CGFloat = 30
    static let mapW: CGFloat = 760
    static let mapSourceH: CGFloat = 590
    static let stripH: CGFloat = 150
    static let stripGap: CGFloat = 10
    static let mapH = mapSourceH - stripH - stripGap
    static let mapScale = mapH / mapSourceH
    static let mapLeft = mapX + 12
    static let sideX = mapLeft + mapW * mapScale + 6
    static let sideW = mapX + mapW - 10 - sideX
    static let prizeY = mapY + 12
    static let prizeH: CGFloat = 160
    static let prizeCarScale: CGFloat = 0.34
    static let switchLeft: CGFloat = 250
    static let switchRight: CGFloat = 744
    static let arrow: CGFloat = 52
    static let arrowY: CGFloat = 644
    static let switchCx = (switchLeft + switchRight) / 2
    static let switchRoom = switchRight - switchLeft - 2 * arrow - 16
    static let pip: CGFloat = 16
    static let pipGap: CGFloat = 10
    static let pipY: CGFloat = 691
    static let bannerW: CGFloat = 600
    static let bannerH: CGFloat = 72
    static let stripY = mapY + mapH + stripGap
    static let stripPad: CGFloat = 16
    static let stripSplit: CGFloat = 330
    static let stripRow: CGFloat = 30
    static let stripMark: CGFloat = 22
    static let stripMarkGap: CGFloat = 16
    static let free = CGRect(x: 764, y: 640, width: 280, height: 56)
    static let cardX: CGFloat = 828
    static let cardY: CGFloat = 30
    static let cardW: CGFloat = 412
    static let cardH: CGFloat = 590
    static let cardHead: CGFloat = 44
    static let roadWidth: CGFloat = 38
    static let traveledWidth: CGFloat = 6
    static let dash: Float = 14
    static let dashGap: Float = 12
    static let touchSlack: CGFloat = 14
    static let chipPad: CGFloat = 12
    static let chipGap: CGFloat = 8
    static let cardCarScale: CGFloat = 0.72
    static let cardCarScaleBuilt: CGFloat = 0.6
    static let oneMakeMark: CGFloat = 30
    static let swapGap: CGFloat = 14
    static let barW: CGFloat = 190
    static let barX: CGFloat = 130
    static let barGap: CGFloat = 10
    static let tuneLabelX: CGFloat = 30
    static let start = CGRect(x: cardX + 18, y: cardY + 16, width: cardW - 36, height: 68)
}

enum Measure {
    static func width(_ string: String, _ font: String = FontName.regular, _ size: CGFloat = FontSize.small) -> CGFloat {
        guard let face = UIFont(name: font, size: size) else { return 0 }
        return (string as NSString).size(withAttributes: [.font: face]).width
    }
}

struct TuneBarSpan: Equatable {
    let x: CGFloat
    let width: CGFloat

    static func span(labelLeft: CGFloat, labelWidths: [CGFloat], valueRight: CGFloat, valueWidth: CGFloat, gap: CGFloat, minX: CGFloat, maxWidth: CGFloat) -> TuneBarSpan {
        let x = Swift.max(minX, labelLeft + (labelWidths.max() ?? 0) + gap)
        let right = valueRight - valueWidth - gap
        return TuneBarSpan(x: x, width: Swift.min(Swift.max(right - x, 0), maxWidth))
    }
}

extension Sketch {
    func check(_ cx: CGFloat, _ cy: CGFloat, _ size: CGFloat, _ color: Color, _ width: CGFloat) {
        line(cx - size * 0.5, cy, cx - size * 0.12, cy - size * 0.4, width, color)
        line(cx - size * 0.12, cy - size * 0.4, cx + size * 0.55, cy + size * 0.45, width, color)
    }

    func oneMake(_ cx: CGFloat, _ cy: CGFloat) {
        circle(cx, cy, 11, Theme.accent2.color)
        rect(cx - 6, cy + 1.5, 12, 3, Theme.bg.color)
        rect(cx - 6, cy - 4.5, 12, 3, Theme.bg.color)
    }

    func lock(_ cx: CGFloat, _ cy: CGFloat, _ k: CGFloat, _ color: Color) {
        rect(cx - 9 * k, cy - 10 * k, 18 * k, 13 * k, color)
        rect(cx - 7 * k, cy + 3 * k, 3 * k, 6 * k, color)
        rect(cx + 4 * k, cy + 3 * k, 3 * k, 6 * k, color)
        rect(cx - 7 * k, cy + 7 * k, 14 * k, 3 * k, color)
    }

    func thermometer(_ cx: CGFloat, _ bottom: CGFloat, _ size: CGFloat, _ color: Color) {
        let bulb = size * 0.2
        let stem = size * 0.17
        circle(cx, bottom + bulb, bulb, color)
        rect(cx - stem / 2, bottom + bulb, stem, size - bulb - stem / 2, color)
        circle(cx, bottom + size - stem / 2, stem / 2, color)
        rect(cx + stem, bottom + size * 0.62, size * 0.2, size * 0.06, color)
        rect(cx + stem, bottom + size * 0.8, size * 0.2, size * 0.06, color)
    }

    func clockFace(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ color: Color, _ face: Color) {
        circle(cx, cy, r, color)
        circle(cx, cy, r - 3, face)
        line(cx, cy, cx, cy + r - 5, 2.5, color)
        line(cx, cy, cx + r - 6, cy - 3, 2.5, color)
    }

    func layers(_ layers: [ArtLayer], at x: CGFloat, _ y: CGFloat, scale: CGFloat, angleDeg: CGFloat = 0) {
        let origin = point(x, y)
        ctx.withCGContext { cg in
            cg.translateBy(x: origin.x, y: origin.y)
            cg.rotate(by: -angleDeg * .pi / 180)
            cg.scaleBy(x: u * scale, y: -u * scale)
            Art.draw(layers, in: cg)
        }
    }

    func car(_ art: CarArt, at x: CGFloat, _ y: CGFloat, scale: CGFloat) {
        let origin = point(x, y)
        ctx.withCGContext { cg in
            cg.translateBy(x: origin.x, y: origin.y)
            cg.scaleBy(x: u * scale, y: -u * scale)
            art.draw(in: cg)
        }
    }
}

struct BoardCanvas: View {
    let k: CGFloat
    let draw: (Sketch) -> Void

    var body: some View {
        Canvas { ctx, _ in
            draw(Sketch(ctx: ctx, u: k, mid: CGPoint(x: 0, y: Board.h * k)))
        }
        .allowsHitTesting(false)
        .frame(width: Board.w * k, height: Board.h * k)
    }
}

struct HeatDialog: View {
    private static let panel = CGRect(x: 240, y: 144, width: 800, height: 432)

    let texts: Texts
    let cooldownMs: Int64
    let hotLeftMs: () -> Int64
    let k: CGFloat
    let wait: () -> Void
    let race: () -> Void

    var body: some View {
        let p = HeatDialog.panel
        let top = p.maxY
        let template = texts.get("grand_gear_heat_wait")
        let parts = template.components(separatedBy: "{0}")
        ZStack {
            BoardCanvas(k: k) { s in
                s.rect(p.minX, p.minY, p.width, p.height, Theme.shade2.color, radius: 16)
                s.rect(p.minX + 2, p.minY + 2, p.width - 4, p.height - 4, Theme.panel.color, radius: 14)
                s.rect(640 - 32, top - 24 - 64, 64, 64, Theme.track.color, radius: 12)
                s.thermometer(636, top - 24 - 64 + 10, 44, Theme.accent2.color)
                s.rect(p.minX + 40, top - 246, p.width - 80, 2, Theme.shade2.color)
            }
            boardText(texts.get("grand_gear_heat_title"), p.minX, top - 102, p.width, .center, Theme.text, size: FontSize.title, id: "heatTitle", k: k)
            boardText(
                texts.format("grand_gear_heat_body", String(cooldownMs / 60_000)), p.minX + 40, top - 166, p.width - 80, .center, Theme.muted, id: "heatBody", k: k
            )
            boardText(texts.get("grand_gear_heat_unpaid_note"), p.minX + 40, top - 202, p.width - 80, .center, Theme.text, id: "heatUnpaid", k: k)
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                HStack(spacing: 0) {
                    Drawing(side: 24) { $0.clockFace(0, 0, 12, Theme.accent2.color, Theme.panel.color) }
                        .frame(width: 24 * k, height: 24 * k)
                        .padding(.trailing, 14 * k)
                    gameText(parts.first ?? "", k: k)
                    gameText(HeatClock.text(hotLeftMs()), FontName.regular, FontSize.small, Theme.accent2, k: k).accessibilityIdentifier("heatWait")
                    gameText(parts.count > 1 ? parts[1] : "", k: k)
                }
                .at(p.minX + 40, top - 290, p.width - 80, 40, k: k)
            }
            boardKey(texts.get("grand_gear_heat_button_wait"), 382, p.minY + 30, 230, 60, id: "heatWaitButton", k: k, action: wait)
            boardKey(texts.get("grand_gear_heat_button_race"), 628, p.minY + 30, 270, 60, primary: true, id: "heatRace", k: k, action: race)
        }
        .frame(width: Board.w * k, height: Board.h * k)
    }
}

struct CoolingPlate: View {
    let label: String
    let leftMs: Int64
    let texts: Texts
    let k: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16 * k).fill(Theme.accent2.color)
            RoundedRectangle(cornerRadius: 13 * k).fill(Theme.track.color).padding(3 * k)
            VStack(spacing: 6 * k) {
                gameText(label, FontName.bold, FontSize.ui, Theme.text, k: k)
                gameText(texts.format("grand_gear_heat_unpaid", HeatClock.text(leftMs)), FontName.regular, FontSize.small, Theme.accent2, k: k)
                    .accessibilityIdentifier("coolingCaption")
            }
            .padding(.horizontal, 14 * k)
        }
    }
}

struct CampaignView: View {
    @ObservedObject var game: CampaignGame
    let back: () -> Void
    let free: () -> Void
    let start: () -> Void
    @State private var problem: String?

    private var texts: Texts { game.data.texts }

    private typealias L = CampaignLayout

    private func act(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            problem = "\(error)"
        }
    }

    private func tapStart() {
        guard !game.driving, game.sheet.card.state != .locked else { return }
        act { if try game.needsWarning() { game.asking = true } else { start() } }
    }

    private func drawMap(_ s: Sketch, _ m: Sketch, now: Date) {
        let sheet = game.sheet
        s.rect(L.mapX, L.mapY, L.mapW, L.mapH, Theme.shade2.color, radius: 14)
        s.rect(L.mapX + 2, L.mapY + 2, L.mapW - 4, L.mapH - 4, Theme.panel.color, radius: 12)
        let road = sheet.road
        let half = L.roadWidth / 2
        for i in 1..<road.points {
            m.line(CGFloat(road.x(i - 1)), CGFloat(road.y(i - 1)), CGFloat(road.x(i)), CGFloat(road.y(i)), L.roadWidth, Theme.track.color)
            m.circle(CGFloat(road.x(i)), CGFloat(road.y(i)), half, Theme.track.color)
        }
        m.circle(CGFloat(road.x(0)), CGFloat(road.y(0)), half, Theme.track.color)
        let traveled = game.traveled(at: now)
        for i in 1..<road.points {
            if road.at(i - 1) >= traveled { break }
            if road.at(i) <= traveled {
                m.line(CGFloat(road.x(i - 1)), CGFloat(road.y(i - 1)), CGFloat(road.x(i)), CGFloat(road.y(i)), L.traveledWidth, Theme.accent.color)
            } else {
                let p = road.pointAt(traveled)
                m.line(CGFloat(road.x(i - 1)), CGFloat(road.y(i - 1)), CGFloat(p.x), CGFloat(p.y), L.traveledWidth, Theme.accent.color)
            }
        }
        var d = traveled + L.dashGap
        while d < road.length {
            let a = road.pointAt(d)
            let b = road.pointAt(Swift.min(d + L.dash, road.length))
            m.line(CGFloat(a.x), CGFloat(a.y), CGFloat(b.x), CGFloat(b.y), 3, Theme.shade2.color)
            d += L.dash + L.dashGap
        }
        if game.carShown {
            let distance = game.carDistance(at: now)
            let p = road.pointAt(distance)
            m.layers(game.data.carTop, at: CGFloat(p.x), CGFloat(p.y), scale: CGFloat(game.data.look.sizes.carScale), angleDeg: CGFloat(road.angleAt(distance)))
        }
        for (k, stop) in sheet.stops.enumerated() { drawNode(m, stop, race: sheet.first + k, now: now) }
    }

    private func drawNode(_ m: Sketch, _ stop: CampaignStop, race: Int, now: Date) {
        let r = CGFloat(stop.radius * game.pop(race, at: now))
        let cx = CGFloat(stop.x)
        let cy = CGFloat(stop.y)
        if race == game.sheet.card.race {
            m.circle(cx, cy, r + 8, Theme.text.color)
            m.circle(cx, cy, r + 5, Theme.bg.color)
        }
        m.circle(cx, cy, r, (stop.state == .locked ? Theme.shade2 : Theme.accent).color)
        m.circle(cx, cy, r - 3, (stop.state == .won ? Theme.accent : Theme.panel).color)
        let k = r / CGFloat(game.data.look.sizes.nodeRadius)
        switch stop.state {
        case .won:
            m.line(cx - 11 * k, cy, cx - 3 * k, cy - 8 * k, 5 * k, Theme.bg.color)
            m.line(cx - 3 * k, cy - 8 * k, cx + 11 * k, cy + 9 * k, 5 * k, Theme.bg.color)
        case .open:
            m.polygon([(cx - 6 * k, cy - 9 * k), (cx - 6 * k, cy + 9 * k), (cx + 10 * k, cy)], Theme.accent.color)
        case .locked:
            m.lock(cx, cy, k, Theme.muted.color)
        }
    }

    private var pipsWidth: CGFloat {
        let n = CGFloat(game.sheet.pips.count)
        return n * L.pip + (n - 1) * L.pipGap
    }

    private var mapNameWidth: CGFloat {
        Swift.min(Measure.width(game.sheet.mapName, FontName.bold, FontSize.ui), L.switchRoom - pipsWidth - L.pipGap * 2)
    }

    private var pipsX: CGFloat { L.switchCx - (pipsWidth + L.pipGap * 2 + mapNameWidth) / 2 }

    private func drawChrome(_ s: Sketch) {
        let sheet = game.sheet
        var cx = pipsX + L.pip / 2
        let y = L.pipY
        for (m, state) in sheet.pips.enumerated() {
            switch state {
            case .won: s.check(cx, y, L.pip, Theme.accent.color, 3)
            case .open: s.polygon([(cx - 5, y - 7), (cx - 5, y + 7), (cx + 7, y)], Theme.accent.color)
            case .locked: s.lock(cx, y, 0.7, Theme.muted.color)
            }
            if m == sheet.view {
                s.rect(cx - L.pip / 2, y - 14, L.pip, 3, Theme.text.color)
            } else if game.clubFresh(m) {
                s.circle(cx + L.pip / 2, y + L.pip / 2, 5, Theme.accent2.color)
            }
            cx += L.pip + L.pipGap
        }
        s.rect(1060, 640, 190, 52, Theme.shade2.color, radius: 26)
        s.rect(1062, 642, 186, 48, Theme.panel.color, radius: 24)
        s.circle(1090, 666, 13, Theme.accent2.color)
        s.circle(1090, 666, 6.5, Theme.bg.color)
        s.circle(1090, 666, 2.86, Theme.accent2.color)
        s.rect(L.mapX, L.stripY, L.mapW, L.stripH, Theme.accent.color, radius: 14)
        s.rect(L.mapX + 2, L.stripY + 2, L.mapW - 4, L.stripH - 4, Theme.panel.color, radius: 12)
        drawStrip(s)
    }

    private var stripTop: CGFloat { L.stripY + L.stripH - L.stripPad }

    private var stripX: CGFloat { L.mapX + L.stripSplit + L.stripPad }

    private var stripRight: CGFloat { L.mapX + L.mapW - L.stripPad }

    private var chipWidth: CGFloat { Measure.width(texts.get("grand_gear_task_chip")) }

    private func gapColor(_ m: Double) -> UIColor {
        if m >= KingStrip.levelM { return Theme.accent }
        if m <= -KingStrip.levelM { return Theme.stateRisk }
        return Theme.muted
    }

    private func drawStrip(_ s: Sketch) {
        let strip = game.sheet.strip
        s.rect(L.mapX + L.stripSplit, L.stripY + L.stripPad, 2, L.stripH - 2 * L.stripPad, Theme.shade2.color)
        if strip.task { s.rect(stripX, stripTop - 30, chipWidth + 16, 28, Theme.accent.color, radius: 6) }
        for r in strip.gaps.indices where r > 0 || !strip.noAuto {
            let cy = stripTop - 50 - CGFloat(r) * L.stripRow
            let cx = stripRight - Measure.width(strip.values[r]) - L.stripMark
            let m = strip.gaps[r]
            if m >= KingStrip.levelM {
                s.check(cx, cy, 16, Theme.accent.color, 3)
            } else if m <= -KingStrip.levelM {
                s.line(cx - 6, cy - 6, cx + 6, cy + 6, 3, Theme.stateRisk.color)
                s.line(cx - 6, cy + 6, cx + 6, cy - 6, 3, Theme.stateRisk.color)
            } else {
                s.rect(cx - 6, cy - 1.5, 12, 3, Theme.muted.color)
            }
        }
    }

    private func stripTexts(k: CGFloat) -> some View {
        let strip = game.sheet.strip
        let chip = chipWidth
        return ZStack {
            if strip.task {
                boardText(texts.get("grand_gear_task_chip"), stripX + 8, stripTop - 4, chip, .leading, Theme.bg, id: "stripChip", k: k)
                boardText(strip.head, stripX + chip + 26, stripTop - 4, stripRight - stripX - chip - 26, .leading, Theme.text, id: "stripHead", k: k)
            } else {
                boardText(strip.head, stripX, stripTop - 4, stripRight - stripX, .leading, Theme.muted, id: "stripHead", k: k)
            }
            ForEach(strip.gaps.indices, id: \.self) { r in
                let y = stripTop - 40 - CGFloat(r) * L.stripRow
                let markX = stripRight - Measure.width(strip.values[r]) - L.stripMark
                boardText(strip.labels[r], stripX, y, Swift.max(markX - L.stripMarkGap - stripX, 1), .leading, Theme.muted, id: "stripLabel\(r)", k: k)
                boardText(strip.values[r], stripX, y, stripRight - stripX, .trailing, gapColor(strip.gaps[r]), id: "stripValue\(r)", k: k)
            }
        }
    }

    private func drawPrize(_ s: Sketch) {
        let sheet = game.sheet
        s.rect(L.sideX, L.prizeY, L.sideW, L.prizeH, Theme.shade2.color, radius: 12)
        s.rect(L.sideX + 2, L.prizeY + 2, L.sideW - 4, L.prizeH - 4, Theme.bg.color, radius: 10)
        s.car(sheet.prizeArt, at: L.sideX + (L.sideW - CarArt.length * L.prizeCarScale) / 2, L.prizeY + 78, scale: L.prizeCarScale)
        if sheet.prizeWon { s.check(L.sideX + 20, L.prizeY + 24, 14, Theme.accent.color, 3) }
        if sheet.side { s.oneMake(L.sideX + 22, L.prizeY + L.prizeH - 20) }
    }

    private func bars() -> TuneBarSpan {
        let labels = ["grand_gear_campaign_tune_ecu", "grand_gear_campaign_tune_gearbox", "grand_gear_campaign_tune_suspension"]
        return TuneBarSpan.span(
            labelLeft: L.cardX + L.tuneLabelX, labelWidths: labels.map { Measure.width(texts.get($0)) }, valueRight: L.cardX + L.cardW - 30,
            valueWidth: Measure.width(texts.format("grand_gear_campaign_percent", "100")), gap: L.barGap, minX: L.cardX + L.barX, maxWidth: L.barW
        )
    }

    private func chipWidths() -> [CGFloat] {
        ChipRow.fit(game.sheet.card.chips.map { Measure.width($0) + L.chipPad * 2 }, gap: L.chipGap, room: L.cardW - 36)
    }

    private func swapWidth() -> CGFloat {
        let card = game.sheet.card
        let right = L.cardX + L.cardW - 30
        let room = right - (L.cardX + 30 + Measure.width(card.yourCar) + L.swapGap) - (card.oneMake ? L.oneMakeMark : 0)
        return Swift.min(Measure.width(card.swapHint), Swift.max(room, 0))
    }

    private func drawCard(_ s: Sketch) {
        let card = game.sheet.card
        let x = L.cardX
        let top = L.cardY + L.cardH
        s.rect(x, L.cardY, L.cardW, L.cardH, Theme.shade2.color, radius: 14)
        s.rect(x + 2, L.cardY + 2, L.cardW - 4, L.cardH - 4, Theme.panel.color, radius: 12)
        s.rect(x + 2, top - L.cardHead - 2, L.cardW - 4, L.cardHead, Theme.track.color, radius: 12)
        s.rect(x + 2, top - L.cardHead - 2, L.cardW - 4, 14, Theme.track.color)
        s.rect(x + 50, 398, L.cardW - 100, 10, Theme.bg.color)
        let artScale = card.engine.isEmpty ? L.cardCarScale : L.cardCarScaleBuilt
        s.car(card.art, at: x + (L.cardW - CarArt.length * artScale) / 2, 402, scale: artScale)
        var chipX = x + 18
        for w in chipWidths() {
            s.rect(chipX, 342, w, 34, Theme.track.color, radius: 17)
            chipX += w + L.chipGap
        }
        for r in 0..<3 { s.rect(x + 18, 330 - CGFloat(r) * 30, L.cardW - 36, 2, Theme.track.color) }
        s.rect(x + 18, 122, L.cardW - 36, 110, Theme.bg.color, radius: 10)
        let span = bars()
        for (r, share) in card.shares.enumerated() {
            let y = 182 - CGFloat(r) * 24
            s.rect(span.x, y, span.width, 10, Theme.track.color, radius: 5)
            if share > 0 { s.rect(span.x, y, Swift.max(span.width * CGFloat(share), 10), 10, ShareBands.color(share).color, radius: 5) }
            s.rect(span.x + span.width * CGFloat(ShareBands.bluePercent) / 100 - 1, y - 3, 2, 16, Theme.muted.color)
            s.rect(span.x + span.width * CGFloat(ShareBands.purplePercent) / 100 - 1, y - 3, 2, 16, Theme.muted.color)
        }
        if card.oneMake { s.oneMake(x + L.cardW - 30 - swapWidth() - 16, 217) }
        if card.state == .locked { s.rect(L.start.minX, L.start.minY, L.start.width, L.start.height, Theme.track.color, radius: 12) }
    }

    private func mapLabels(_ m: Sketch) {
        for stop in game.sheet.stops {
            let anchor: UnitPoint = stop.label.right ? .trailing : .leading
            let x = CGFloat(stop.label.x)
            let top = CGFloat(stop.label.top)
            m.label(stop.name, x, top, anchor, Theme.text)
            m.label(stop.line, x, top - 28, anchor, CampaignTexts.stateColor(stop.state))
        }
    }

    private func mapSketch(_ s: Sketch) -> Sketch {
        Sketch(ctx: s.ctx, u: s.u * L.mapScale, mid: CGPoint(x: L.mapLeft * s.u, y: (Board.h - L.mapY) * s.u))
    }

    private func cardTexts(k: CGFloat) -> some View {
        let card = game.sheet.card
        let x = L.cardX
        let top = L.cardY + L.cardH
        let widths = chipWidths()
        let swapW = swapWidth()
        return ZStack {
            boardText(card.head, x + 18, top - 12, L.cardW / 2, .leading, Theme.muted, id: "cardHead", k: k)
            boardText(
                CampaignTexts.stateWord(texts, card.state), x + L.cardW / 2, top - 12, L.cardW / 2 - 18, .trailing, CampaignTexts.stateColor(card.state),
                id: "cardState", k: k
            )
            boardText(card.king, x + 18, top - L.cardHead - 14, L.cardW - 36, .leading, Theme.text, size: FontSize.ui, id: "cardKing", k: k)
            boardText(card.car, x + 18, top - L.cardHead - 54, L.cardW - 36, .leading, Theme.muted, id: "cardCar", k: k)
            if !card.engine.isEmpty {
                boardText(card.engine, x + 18, top - L.cardHead - 82, L.cardW - 36, .leading, Theme.accent2, id: "cardEngine", k: k)
            }
            ForEach(Array(card.chips.enumerated()), id: \.offset) { i, chip in
                let chipX = x + 18 + widths[0..<i].reduce(0, +) + CGFloat(i) * L.chipGap
                gameText(chip, k: k).at(chipX + L.chipPad, 342, Swift.max(widths[i] - L.chipPad * 2, 1), 34, k: k)
            }
            ForEach(0..<3, id: \.self) { r in
                let y = 326 - CGFloat(r) * 30
                boardText(card.labels[r], x + 18, y, L.cardW / 2, .leading, Theme.muted, id: "cardLabel\(r)", k: k)
                boardText(card.rows[r], x + L.cardW / 2 - 18, y, L.cardW / 2, .trailing, r == 2 ? Theme.accent2 : Theme.text, id: "cardRow\(r)", k: k)
            }
            boardText(card.yourCar, x + 30, 228, L.cardW - 60, .leading, Theme.muted, id: "yourCar", k: k)
            if !card.swapHint.isEmpty {
                boardText(card.swapHint, x + L.cardW - 30 - swapW, 228, swapW, .trailing, card.oneMake ? Theme.accent2 : Theme.muted, id: "swapHint", k: k)
            }
            ForEach(0..<3, id: \.self) { r in
                let y = 200 - CGFloat(r) * 24
                boardText(texts.get(["grand_gear_campaign_tune_ecu", "grand_gear_campaign_tune_gearbox", "grand_gear_campaign_tune_suspension"][r]), x + L.tuneLabelX, y, 120, .leading, Theme.text, id: "tuneLabel\(r)", k: k)
                boardText(
                    texts.format("grand_gear_campaign_percent", String(ShareBands.percent(card.shares[r]))), x + L.cardW - 130, y, 100, .trailing,
                    ShareBands.color(card.shares[r]), id: "tuneShare\(r)", k: k
                )
            }
        }
    }

    private func startArea(k: CGFloat) -> some View {
        let card = game.sheet.card
        let r = L.start
        return TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let cooling = Result { try game.coolLeftMs() }
            let left = (try? cooling.get()) ?? 0
            Group {
                if case .failure(let error) = cooling {
                    gameText("\(error)", FontName.regular, FontSize.small, Theme.stateRisk, k: k)
                        .accessibilityIdentifier("problem")
                        .at(r.minX + 12, r.minY, r.width - 24, r.height, k: k)
                } else if card.state == .locked {
                    gameText(card.lockedText, FontName.regular, FontSize.small, Theme.muted, k: k)
                        .accessibilityIdentifier("lockedText")
                        .at(r.minX + 12, r.minY, r.width - 24, r.height, k: k)
                } else if left > 0 {
                    CoolingPlate(label: texts.get("grand_gear_campaign_start"), leftMs: left, texts: texts, k: k)
                        .pressable(id: "campaignStart", label: texts.get("grand_gear_campaign_start"), action: tapStart)
                        .at(r.minX, r.minY, r.width, r.height, k: k)
                } else {
                    Plate(label: texts.get("grand_gear_campaign_start"), primary: true, fontName: FontName.bold, fontSize: FontSize.title, k: k)
                        .pressable(id: "campaignStart", label: texts.get("grand_gear_campaign_start"), selected: true, action: tapStart)
                        .at(r.minX, r.minY, r.width, r.height, k: k)
                }
            }
        }
    }

    private func stopKeys(k: CGFloat) -> some View {
        let sheet = game.sheet
        return ForEach(Array(sheet.stops.enumerated()), id: \.offset) { i, stop in
            let r = CGFloat(stop.radius) * L.mapScale + L.touchSlack
            Color.clear
                .contentShape(Circle())
                .pressable(id: "stop\(i)", label: stop.name, selected: sheet.first + i == sheet.card.race) { act { try game.select(sheet.first + i) } }
                .at(L.mapLeft + CGFloat(stop.x) * L.mapScale - r, L.mapY + CGFloat(stop.y) * L.mapScale - r, r * 2, r * 2, k: k)
        }
    }

    private func board(k: CGFloat) -> some View {
        let sheet = game.sheet
        return ZStack {
            TimelineView(.animation(paused: !game.animating)) { frame in
                BoardCanvas(k: k) { s in
                    drawChrome(s)
                    drawMap(s, mapSketch(s), now: frame.date)
                    mapLabels(mapSketch(s))
                    drawPrize(s)
                    drawCard(s)
                }
            }
            boardKey(texts.get("grand_gear_common_button_back"), 30, 636, 200, 60, id: "back", k: k, action: back)
            boardKey(texts.get("grand_gear_campaign_free_race"), L.free.minX, L.free.minY, L.free.width, L.free.height, size: FontSize.small, id: "freeRace", k: k, action: free)
            Plate(label: "<", primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k, enabled: sheet.view > 0)
                .pressable(id: "mapPrev", label: "<") { act { try game.browse(-1) } }
                .at(L.switchLeft, L.arrowY, L.arrow, L.arrow, k: k)
            Plate(label: ">", primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k, enabled: sheet.view < sheet.pips.count - 1)
                .pressable(id: "mapNext", label: ">") { act { try game.browse(1) } }
                .at(L.switchRight - L.arrow, L.arrowY, L.arrow, L.arrow, k: k)
            boardText(sheet.mapName, pipsX + pipsWidth + L.pipGap * 2, 704, mapNameWidth, .leading, Theme.text, size: FontSize.ui, id: "mapName", k: k)
            boardText(sheet.mapLine, L.switchCx - L.switchRoom / 2, 668, L.switchRoom, .center, Theme.muted, id: "mapLine", k: k)
            Text(texts.integer(game.wallet.balance))
                .font(.custom(FontName.bold, fixedSize: FontSize.ui * k))
                .foregroundColor(Theme.text.color)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .accessibilityIdentifier("balance")
                .at(1112, 644, 130, 44, k: k, alignment: .leading)
            if sheet.side {
                boardText(sheet.prizeTitle, L.sideX + 40, L.prizeY + L.prizeH - 8, L.sideW - 50, .leading, Theme.accent2, id: "prizeTitle", k: k)
            } else {
                boardText(sheet.prizeTitle, L.sideX + 10, L.prizeY + L.prizeH - 8, L.sideW - 20, .leading, Theme.muted, id: "prizeTitle", k: k)
            }
            if !sheet.card.garageNote.isEmpty {
                boardText(sheet.card.garageNote, L.mapX + 20, L.mapY + L.mapH - 14, L.mapW - 150, .leading, Theme.accent2, id: "garageNote", k: k)
            }
            boardText(sheet.prizeName, L.sideX + 10, L.prizeY + 70, L.sideW - 20, .leading, Theme.text, id: "prizeName", k: k)
            if sheet.prizeWon {
                boardText(sheet.prizeState, L.sideX + 34, L.prizeY + 36, L.sideW - 44, .leading, Theme.accent, id: "prizeState", k: k)
            } else {
                boardText(sheet.prizeState, L.sideX + 10, L.prizeY + 36, L.sideW - 20, .leading, Theme.muted, id: "prizeState", k: k)
            }
            boardText(
                CampaignTexts.king(texts, game.data.campaign.races[sheet.card.race].id).uppercased(with: texts.locale), L.mapX + L.stripPad,
                L.stripY + L.stripH - L.stripPad, L.stripSplit - 2 * L.stripPad, .leading, Theme.accent2, id: "stripKing", k: k
            )
            gameText(sheet.card.challenge, k: k)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .accessibilityIdentifier("stripLine")
                .at(L.mapX + L.stripPad, L.stripY + L.stripPad, L.stripSplit - 2 * L.stripPad, L.stripH - 2 * L.stripPad - 34, k: k, alignment: .topLeading)
            stripTexts(k: k)
            stopKeys(k: k)
            cardTexts(k: k)
            startArea(k: k)
            if game.driving {
                if !game.banner.isEmpty {
                    let x = L.mapX + (L.mapW - L.bannerW) / 2
                    let y = L.mapY + (L.mapH - L.bannerH) / 2
                    ZStack {
                        RoundedRectangle(cornerRadius: 14 * k).fill(Theme.accent.color)
                        RoundedRectangle(cornerRadius: 12 * k).fill(Theme.panel.color).padding(2 * k)
                        gameText(game.banner, FontName.bold, FontSize.ui, Theme.text, k: k).padding(.horizontal, 20 * k)
                    }
                    .accessibilityIdentifier("newMap")
                    .at(x, y, L.bannerW, L.bannerH, k: k)
                }
                Color.clear
                    .contentShape(Rectangle())
                    .pressable(id: "skipDrive", label: game.banner) { act { try game.arrive() } }
                    .at(-640, 0, Board.w + 1280, Board.h, k: k)
            }
            if let problem {
                boardText(problem, 40, 40, 1200, .leading, Theme.stateRisk, id: "problem", k: k)
            }
        }
    }

    var body: some View {
        ZStack {
            screen
            if let show = game.coach {
                CoachLayer(show: show, texts: texts) { game.coachNext() }
            }
        }
    }

    private var screen: some View {
        BoardScreen(covered: game.asking) { k in
            board(k: k)
        } cover: { k in
            HeatDialog(
                texts: texts, cooldownMs: game.wallet.campaign.heat.config.cooldownMs, hotLeftMs: game.hotLeftMs, k: k,
                wait: { game.asking = false },
                race: {
                    game.wallet.acceptHot(game.playerCarId)
                    game.asking = false
                    start()
                }
            )
        }
        .onAppear { game.wallet.tick() }
    }
}
