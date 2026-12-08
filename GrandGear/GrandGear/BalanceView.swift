import GrandGearSim
import SwiftUI

struct BalanceView: View {
    private static let dialX: CGFloat = 440
    private static let dialY: CGFloat = 315
    private static let ringR: CGFloat = 235
    private static let ringW: CGFloat = 24
    private static let discR: CGFloat = 208
    private static let sideX: CGFloat = 864
    private static let sideW: CGFloat = 386
    private static let sideTop: CGFloat = 606
    private static let headH: CGFloat = 190
    private static let runoutH: CGFloat = 84
    private static let legendRow: CGFloat = 32
    private static let space: CGFloat = 10
    private static let tryBox: CGFloat = 36
    private static let shortPanel = CGRect(x: 260, y: 240, width: 760, height: 240)
    private static let resultPanel = CGRect(x: 260, y: 220, width: 760, height: 280)
    private static let legendZones: [FlashZone] = [.purple, .blue, .grey, .red]
    private static let resultHead: CGFloat = 124
    private static let resultRow: CGFloat = 38
    private static let resultFoot: CGFloat = 104

    @ObservedObject var game: BalanceGame
    let data: GameData
    @ObservedObject var wallet: Wallet
    let was: Double
    let before: CarConfig
    let after: CarConfig?
    let toDyno: (DynoCompare) -> Void
    let leave: () -> Void
    var practiceGo: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase
    @State private var lines: [CompareLine] = []

    private var texts: Texts { data.texts }
    private var words: EngineTexts { EngineTexts(texts: texts) }
    private var cfg: BalanceConfig { game.cfg }
    private var retryMinutes: String { String(data.works.shop.retryMs / 60_000) }
    private var runoutY: CGFloat { BalanceView.sideTop - BalanceView.headH - BalanceView.space - BalanceView.runoutH }
    private var legendH: CGFloat { CGFloat(BalanceView.legendZones.count) * BalanceView.legendRow + 20 }

    private func percent(_ share: Double) -> String { texts.format("grand_gear_balance_quality", texts.number(share * 100, digits: 0)) }

    private func chipX(_ i: Int) -> CGFloat { BalanceView.sideX + 14 + CGFloat(i) * (BalanceView.sideW - 28 + 8) / CGFloat(cfg.weights) }

    private var chipW: CGFloat { (BalanceView.sideW - 28 + 8) / CGFloat(cfg.weights) - 8 }

    private var subtitle: String {
        let order = game.order
        let car = data.cars.first { $0.config.id == order.carId }?.config.name ?? order.carId
        let line = texts.format(order.kind == .refine ? "grand_gear_strip_refine" : "grand_gear_strip_fit", car, words.work(order.workId))
        return texts.format("grand_gear_balance_subtitle", line, words.tier(order.tier))
    }

    private func canvas(_ k: CGFloat, _ draw: @escaping (Sketch) -> Void) -> some View {
        Canvas { ctx, size in
            draw(Sketch(ctx: ctx, u: size.height / Board.h, mid: CGPoint(x: 0, y: size.height)))
        }
        .allowsHitTesting(false)
        .at(0, 0, Board.w, Board.h, k: k)
    }

    private func onRing(_ s: Sketch, _ zone: FlashZone, _ deg: Double, _ r: CGFloat) {
        let a = deg * .pi / 180
        s.flashMark(zone, BalanceView.dialX + cos(a) * r, BalanceView.dialY + sin(a) * r, 7, Theme.bg.color)
    }

    private func sector(_ s: Sketch, _ arc: DialArc, _ r: CGFloat) {
        let count = Swift.max(Int((abs(arc.sweepDeg) / 4).rounded(.up)), 1)
        let corners = (0...count).map { step -> (CGFloat, CGFloat) in
            let a = (arc.fromDeg + arc.sweepDeg * Double(step) / Double(count)) * .pi / 180
            return (BalanceView.dialX + cos(a) * r, BalanceView.dialY + sin(a) * r)
        }
        s.polygon([(BalanceView.dialX, BalanceView.dialY)] + corners, Theme.flash(arc.zone).color)
    }

    private func around(_ deg: Double, _ r: CGFloat) -> (CGFloat, CGFloat) {
        let a = deg * .pi / 180
        return (BalanceView.dialX + cos(a) * r, BalanceView.dialY + sin(a) * r)
    }

    private func dial(_ s: Sketch) {
        let run = game.run
        let x = BalanceView.dialX
        let y = BalanceView.dialY
        let weight = game.weightNow
        let purple = game.purpleArcs[weight]
        let outer = BalanceView.ringR + BalanceView.ringW / 2
        s.circle(x, y, outer, Theme.shade2.color)
        sector(s, game.redArc, outer)
        sector(s, game.blueArc, outer)
        sector(s, purple, outer)
        s.circle(x, y, BalanceView.ringR - BalanceView.ringW / 2, Theme.panel.color)
        onRing(s, .red, game.redArc.midDeg, BalanceView.ringR)
        onRing(s, .blue, game.blueMarks[weight], BalanceView.ringR)
        onRing(s, .purple, purple.midDeg, BalanceView.ringR)
        let top = y + outer
        s.polygon([(x - 16, top + 30), (x + 16, top + 30), (x, top + 4)], Theme.text.color)

        let spot = game.spotDeg
        s.circle(x, y, BalanceView.discR, Theme.track.color)
        s.circle(x, y, 150, Theme.shade2.color)
        s.circle(x, y, 147, Theme.panel.color)
        for i in 0..<3 {
            let p = around(spot + 60 + Double(i) * 120, 110)
            s.circle(p.0, p.1, 15, Theme.shade2.color)
            s.circle(p.0, p.1, 12, Theme.bg.color)
        }
        s.circle(x, y, 40, Theme.shade2.color)
        s.circle(x, y, 37, Theme.bg.color)
        for (i, hit) in run.hits.enumerated() {
            let p = around(spot + 180 + Double(i - 1) * 24, BalanceView.discR - 26)
            s.circle(p.0, p.1, 15, Theme.bg.color)
            s.circle(p.0, p.1, 12, Theme.flash(hit).color)
        }
        s.ring(x, y, BalanceView.discR - 22, 6, CGFloat(spot) - 9, 18, Theme.accent2.color)
        let dot = around(spot, BalanceView.discR - 22)
        let flash = game.flashT > 0 ? run.lastPress.map(Theme.flash) : nil
        s.circle(dot.0, dot.1, 16, (flash ?? Theme.accent2).color)
        s.circle(dot.0, dot.1, 6, Theme.bg.color)
    }

    private func side(_ s: Sketch) {
        let run = game.run
        let chipY = BalanceView.sideTop - 96
        for i in 0..<cfg.weights {
            let x = chipX(i)
            if i < run.hits.count {
                s.rect(x, chipY, chipW, 40, Theme.track.color, radius: 10)
                s.flashMark(run.hits[i], x + 18, chipY + 20, 7, Theme.flash(run.hits[i]).color)
            } else {
                let edge = i == run.weight && !game.concluded ? Theme.accent2 : Theme.shade2
                s.rect(x, chipY, chipW, 40, edge.color, radius: 10)
                s.rect(x + 2, chipY + 2, chipW - 4, 36, Theme.panel.color, radius: 8)
            }
        }
        let sx = BalanceView.sideX
        if game.extraTry.offered {
            let on = game.extraTry.picked
            let boxY = runoutY + (BalanceView.runoutH - BalanceView.tryBox) / 2
            s.rect(sx + 16, boxY, BalanceView.tryBox, BalanceView.tryBox, (on ? Theme.accent : Theme.muted).color, radius: 8)
            s.rect(sx + 18, boxY + 2, BalanceView.tryBox - 4, BalanceView.tryBox - 4, Theme.panel.color, radius: 6)
            if on {
                let cx = sx + 16 + BalanceView.tryBox / 2
                let cy = boxY + BalanceView.tryBox / 2
                s.line(cx - 10, cy, cx - 3, cy - 7, 5, Theme.accent.color)
                s.line(cx - 3, cy - 7, cx + 10, cy + 8, 5, Theme.accent.color)
            }
        } else {
            let level = BalanceDial.runout(run.hits.count)
            for i in 0..<6 {
                let wobble = game.started && !game.waiting && !game.concluded ? 0.88 + 0.12 * sin(game.clock * 9 + Double(i) * 1.7) : 1
                let h = 6 + 46 * CGFloat(level * wobble)
                s.rect(sx + 150 + CGFloat(i) * 36, runoutY + 14, 26, h, (level > 0.3 ? Theme.accent2 : Theme.accent).color, radius: 4)
            }
        }
        let legendY = runoutY - BalanceView.space - legendH
        for (i, zone) in BalanceView.legendZones.enumerated() {
            s.flashMark(zone, sx + 26, legendY + legendH - 10 - BalanceView.legendRow * (CGFloat(i) + 0.5), 8, Theme.flash(zone).color)
        }
    }

    @ViewBuilder private func board(_ k: CGFloat) -> some View {
        let run = game.run
        let sx = BalanceView.sideX
        let sw = BalanceView.sideW
        let top = BalanceView.sideTop
        boardKey(texts.get("grand_gear_common_button_back"), 30, 636, 200, 60, id: "balanceBack", k: k) { if !game.back() { leave() } }
        engineLine(texts.get(game.practice ? "grand_gear_coach_practice_title" : "grand_gear_balance_title"), 250, 702, 680, .leading, Theme.text, size: FontSize.title, k: k)
            .accessibilityIdentifier("balanceTitle")
        if game.practice && !game.covered {
            boardKey(texts.get("grand_gear_coach_skip_lesson"), 930, 640, 320, 56, size: FontSize.small, id: "skipLesson", k: k, action: practiceGo)
        }
        engineLine(subtitle, 250, 644, 980, .leading, Theme.muted, k: k).accessibilityIdentifier("balanceSubtitle")
        enginePlate(Theme.shade2, 30, 24, 820, 582, k: k)
        enginePlate(Theme.shade2, sx, top - BalanceView.headH, sw, BalanceView.headH, k: k)
        let tryOn = game.extraTry.offered
        enginePlate(tryOn && game.extraTry.picked ? Theme.accent : Theme.shade2, sx, runoutY, sw, BalanceView.runoutH, k: k)
        let legendY = runoutY - BalanceView.space - legendH
        enginePlate(Theme.shade2, sx, legendY, sw, legendH, k: k)
        canvas(k, dial)
        canvas(k, side)
        Color.clear
            .accessibilityElement()
            .accessibilityLabel(texts.get("grand_gear_balance_hint"))
            .accessibilityValue(String(format: "%.0f", game.spotDeg))
            .accessibilityIdentifier("balanceDial")
            .allowsHitTesting(false)
            .at(BalanceView.dialX - 250, BalanceView.dialY - 250, 500, 500, k: k)
        engineLine(texts.format("grand_gear_balance_weight", String(game.weightNow + 1), String(cfg.weights)), sx + 16, top - 14, 220, .leading, Theme.text, size: FontSize.ui, k: k)
            .accessibilityIdentifier("balanceWeight")
        let picked = tryOn && game.extraTry.picked
        let attempts = texts.format("grand_gear_balance_attempts", String(picked ? cfg.attempts + 1 : run.attemptsLeft))
        engineLine(attempts, sx + 200, top - 20, sw - 216, .trailing, picked ? Theme.accent : Theme.accent2, k: k).accessibilityIdentifier("balanceAttempts")
        let chipTop = top - 96 + 40 - 11
        ForEach(0..<cfg.weights, id: \.self) { i in
            let x = chipX(i)
            if i < run.hits.count {
                engineLine(texts.get(run.hits[i] == .purple ? "grand_gear_balance_chip_purple" : "grand_gear_balance_chip_blue"), x + 32, chipTop, chipW - 38, .leading, Theme.text, k: k)
                    .accessibilityIdentifier("balanceChip\(i)")
            } else if i == run.weight && !game.concluded {
                engineLine(texts.get("grand_gear_balance_chip_now"), x, chipTop, chipW, .center, Theme.accent2, k: k).accessibilityIdentifier("balanceChip\(i)")
            } else {
                engineLine(texts.get("grand_gear_strip_state_wait"), x, chipTop, chipW, .center, Theme.muted, k: k).accessibilityIdentifier("balanceChip\(i)")
            }
        }
        if game.greyNote && !game.concluded {
            engineLine(texts.get("grand_gear_balance_grey_hit"), sx + 16, top - 108, sw - 32, .leading, Theme.accent2, k: k).accessibilityIdentifier("balanceGrey")
        } else {
            Text(texts.get("grand_gear_balance_hint"))
                .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                .foregroundColor(Theme.muted.color)
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
                .at(sx + 16, top - 108 - 70, sw - 32, 70, k: k, alignment: .topLeading)
        }
        if tryOn {
            let have = wallet.economy.consumables(.extraTry)
            let state = texts.format(picked ? "grand_gear_balance_try_taken" : "grand_gear_balance_try_take", String(have))
            let textX = sx + 16 + BalanceView.tryBox + 14
            let right = sx + sw - 16
            Color.clear
                .pressable(id: "balanceTry", label: texts.get("grand_gear_stock_extra_try_name"), selected: picked, action: game.toggleTry)
                .at(sx, runoutY, sw, BalanceView.runoutH, k: k)
            engineLine(state, right - 120, runoutY + BalanceView.runoutH - 16, 120, .trailing, picked ? Theme.accent : Theme.text, k: k).accessibilityIdentifier("balanceTryState")
            engineLine(texts.get("grand_gear_stock_extra_try_name"), textX, runoutY + BalanceView.runoutH - 16, right - textX - 132, .leading, Theme.text, k: k)
            engineLine(texts.get("grand_gear_balance_try_text"), textX, runoutY + BalanceView.runoutH - 48, right - textX, .leading, Theme.muted, k: k)
        } else {
            engineLine(texts.get("grand_gear_balance_runout"), sx + 16, runoutY + BalanceView.runoutH - 14, 130, .leading, Theme.muted, k: k)
        }
        let values = [
            percent(data.works.share(.purple)), percent(data.works.share(.blue)), percent(data.works.share(.grey)), texts.format("grand_gear_balance_retry", retryMinutes),
        ]
        let labels = [
            texts.format("grand_gear_balance_legend_purple", String(cfg.purpleHits), String(cfg.weights)), texts.get("grand_gear_balance_legend_blue"),
            texts.get("grand_gear_balance_legend_grey"), texts.get("grand_gear_balance_legend_red"),
        ]
        ForEach(labels.indices, id: \.self) { i in
            let rowTop = legendY + legendH - 10 - BalanceView.legendRow * CGFloat(i) - 6
            engineLine(labels[i], sx + 46, rowTop, sw - 46 - 110, .leading, Theme.text, k: k)
            engineLine(values[i], sx + sw - 116, rowTop, 100, .trailing, Theme.text, k: k).accessibilityIdentifier("balanceLegend\(i)")
        }
        let key = texts.get(game.started ? "grand_gear_balance_button" : "grand_gear_gearbox_button_start")
        Plate(label: key, primary: true, fontName: FontName.bold, fontSize: FontSize.title, k: k)
            .pressable(id: "balancePress", label: key, selected: true, action: game.press)
            .at(sx, 24, sw, 104, k: k)
        coachSpot("balancePress", sx, 24, sw, 104, k: k)
    }

    @ViewBuilder private func leaving(_ k: CGFloat) -> some View {
        boardSheet(300, 230, 680, 260, k: k)
        boardText(texts.get("grand_gear_balance_leave_title"), 300, 454, 680, .center, Theme.text, size: FontSize.ui, id: "balanceLeaveTitle", k: k)
        Text(texts.format("grand_gear_balance_leave_text", retryMinutes))
            .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
            .foregroundColor(Theme.muted.color)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("balanceLeaveText")
            .at(340, 330, 600, 70, k: k, alignment: .topLeading)
        boardKey(texts.get("grand_gear_tune_leave_stay"), 340, 260, 290, 64, primary: true, id: "balanceStay", k: k, action: game.stay)
        boardKey(texts.get("grand_gear_tune_leave_go"), 650, 260, 290, 64, id: "balanceGo", k: k, action: game.leave)
    }

    private var practiceLine: String {
        switch game.run.lastPress {
        case .blue: return texts.get("grand_gear_coach_practice_blue")
        case .purple: return texts.get("grand_gear_coach_practice_purple")
        case .grey: return texts.get("grand_gear_coach_practice_grey")
        default: return texts.format("grand_gear_coach_balance_practice_red", retryMinutes)
        }
    }

    private var outcomeText: String {
        guard game.fitted else { return texts.format("grand_gear_balance_result_red", retryMinutes) }
        switch game.run.outcome {
        case .purple: return texts.get("grand_gear_balance_result_purple")
        case .blue: return texts.get("grand_gear_balance_result_blue")
        default: return texts.get("grand_gear_balance_result_grey")
        }
    }

    private var zone: FlashZone {
        guard game.fitted else { return .red }
        switch game.run.outcome {
        case .purple: return .purple
        case .blue: return .blue
        default: return .grey
        }
    }

    @ViewBuilder private func result(_ k: CGFloat) -> some View {
        if game.assembly > 0 {
            let r = BalanceView.shortPanel
            boardSheet(r.minX, r.minY, r.width, r.height, k: k)
            boardText(texts.get("grand_gear_balance_assembling"), r.minX, r.minY + 160, r.width, .center, Theme.text, size: FontSize.ui, id: "balanceAssembling", k: k)
            let w = r.width - 120
            let share = 1 - game.assembly / BalanceGame.assemblyS
            canvas(k) { s in
                s.rect(r.minX + 60, r.minY + 80, w, 22, Theme.track.color, radius: 8)
                s.rect(r.minX + 60, r.minY + 80, Swift.max(16, w * CGFloat(share)), 22, Theme.accent.color, radius: 8)
            }
        } else {
            let r = game.fitted ? fittedPanel : BalanceView.shortPanel
            let top = r.maxY
            let left = r.minX + 40
            let right = r.maxX - 40
            let mark = zone
            boardSheet(r.minX, r.minY, r.width, r.height, k: k)
            canvas(k) { $0.flashBadge(mark, r.minX + 40, top - 86) }
            boardText(texts.get("grand_gear_flash_result_title"), r.minX, top - 16, r.width, .center, Theme.text, size: FontSize.ui, id: "balanceResultTitle", k: k)
            boardText(outcomeText, left + 60, top - 54, r.width - 140, .leading, Theme.text, id: "balanceOutcome", k: k)
            if game.fitted, case let .fitted(fit, _) = game.result {
                boardText(texts.get("grand_gear_balance_result_quality"), left, top - 124, 300, .leading, Theme.muted, id: "balanceQualityLabel", k: k)
                let change = texts.format("grand_gear_balance_quality_change", texts.number(was * 100, digits: 0), texts.number(fit.quality * 100, digits: 0))
                boardText(change, right - 300, top - 124, 300, .trailing, Theme.text, id: "balanceQuality", k: k)
                compare(lines, top: top, left: left, right: right, k: k)
            }
            if game.fitted && !lines.isEmpty {
                let compare = DynoCompare(before: before, lines: lines)
                boardKey(texts.get("grand_gear_compare_to_dyno"), r.minX + 40, r.minY + 24, 330, 60, primary: false, id: "balanceToDyno", k: k) { toDyno(compare) }
                boardKey(texts.get("grand_gear_balance_result_button"), r.maxX - 370, r.minY + 24, 330, 60, primary: true, id: "balanceDone", k: k, action: leave)
            } else {
                boardKey(texts.get("grand_gear_balance_result_button"), 440, r.minY + 24, 400, 60, primary: true, id: "balanceDone", k: k, action: leave)
            }
        }
    }

    private var fittedPanel: CGRect {
        guard !lines.isEmpty else { return BalanceView.resultPanel }
        let height = BalanceView.resultHead + CGFloat(lines.count + 1) * BalanceView.resultRow + BalanceView.resultFoot
        return CGRect(x: 260, y: (Board.h - height) / 2, width: 760, height: height)
    }

    @ViewBuilder private func compare(_ lines: [CompareLine], top: CGFloat, left: CGFloat, right: CGFloat, k: CGFloat) -> some View {
        let rowTop = { (i: Int) in top - BalanceView.resultHead - CGFloat(i + 1) * BalanceView.resultRow }
        canvas(k) { s in
            for (i, line) in lines.enumerated() { s.trendMark(line.trend, right - Measure.width(line.value) - 18, rowTop(i) - 9, 7) }
        }
        ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
            boardText(line.label, left, rowTop(i), 380, .leading, Theme.muted, id: "balanceCompareLabel\(i)", k: k)
            boardText(line.value, right - 300, rowTop(i), 300, .trailing, line.trend.color, id: "balanceCompare\(i)", k: k)
        }
    }

    @ViewBuilder private func cover(_ k: CGFloat) -> some View {
        if game.leaving {
            leaving(k)
        } else if game.practiced {
            practiceCover(
                texts, zone: game.run.lastPress, badge: true, line: practiceLine, done: "grand_gear_coach_balance_done", go: "grand_gear_coach_balance_go", k: k,
                action: practiceGo
            )
        } else if game.concluded {
            result(k)
        } else {
            PausedCover(texts: texts, prefix: "balance", k: k, resume: game.resume)
        }
    }

    var body: some View {
        TimelineView(.animation(paused: game.paused)) { frame in
            BoardScreen(covered: game.covered, content: board, cover: cover)
                .onChange(of: frame.date) { game.frame($0) }
        }
        .coachPoint(game.point, texts: texts) {}
        .onChange(of: scenePhase) { game.setActive($0 == .active) }
        .defersSystemGestures(on: .bottom)
        .task(id: game.fitted ? after : nil) {
            guard game.fitted, let after else { return }
            let before = before
            let suspension = data.suspension
            let rows = await Task.detached(priority: .userInitiated) { () -> [CompareRow]? in
                do {
                    return try EngineCompare.rows(before, after, suspension: suspension)
                } catch {
                    NSLog("Engine: the balance compare is not made: %@", "\(error)")
                    return nil
                }
            }.value
            lines = CompareLines.of(rows ?? [], texts)
        }
        .rayOnce(.engineFitted, .engineFitLine, wallet: wallet, texts: texts, active: game.resultShown && game.fitted)
        .rayOnce(.engineRed, .engineRedLine, wallet: wallet, texts: texts, active: game.resultShown && !game.fitted)
    }
}

extension CompareTrend {
    var color: UIColor {
        switch self {
        case .better: return Theme.accent
        case .worse: return Theme.stateRisk
        case .same: return Theme.text
        }
    }
}

extension Sketch {
    func trendMark(_ trend: CompareTrend, _ cx: CGFloat, _ cy: CGFloat, _ half: CGFloat) {
        guard trend != .same else { return }
        let tip = trend == .better ? cy + half : cy - half
        let base = trend == .better ? cy - half : cy + half
        polygon([(cx - half, base), (cx + half, base), (cx, tip)], trend.color.color)
    }
}
