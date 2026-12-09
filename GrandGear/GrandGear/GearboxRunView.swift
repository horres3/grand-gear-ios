import GrandGearSim
import SwiftUI

struct GearboxRunView: View {
    @Environment(\.openInfobook) private var openInfobook
    private static let tachX: CGFloat = 40
    private static let tachY: CGFloat = 300
    private static let tachW: CGFloat = 1200
    private static let tachH: CGFloat = 96
    private static let mark: CGFloat = 12
    private static let legendY: CGFloat = 500
    private static let legendStep: CGFloat = 300
    private static let hitY: CGFloat = 220
    private static let hitSize: CGFloat = 44
    private static let wide = CGRect(x: 260, y: 120, width: 760, height: 480)
    private static let short = CGRect(x: 260, y: 240, width: 760, height: 240)
    private static let legendKeys = [
        "grand_gear_gearbox_legend_red", "grand_gear_gearbox_legend_grey", "grand_gear_gearbox_legend_blue", "grand_gear_gearbox_legend_purple",
    ]

    @ObservedObject var game: GearboxRunGame
    let leave: () -> Void
    var practiceGo: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase

    private var texts: Texts { game.texts }

    private var panel: CGRect { game.gain != nil ? GearboxRunView.wide : GearboxRunView.short }

    private func x(_ part: Double) -> CGFloat { GearboxRunView.tachX + GearboxRunView.tachW * CGFloat(part) }

    private func block(_ s: Sketch, _ zone: FlashZone, _ from: Double, _ to: Double) {
        let w = x(to) - x(from)
        s.rect(x(from), GearboxRunView.tachY, w, GearboxRunView.tachH, Theme.flash(zone).color)
        s.flashMark(zone, x(from) + w / 2, GearboxRunView.tachY + GearboxRunView.tachH / 2, GearboxRunView.mark, Theme.bg.color)
    }

    private func draw(_ s: Sketch) {
        let run = game.run
        let cfg = game.cfg
        let y = GearboxRunView.tachY
        let h = GearboxRunView.tachH
        for (index, zone) in FlashZone.allCases.enumerated() {
            s.flashBadge(zone, GearboxRunView.tachX + CGFloat(index) * GearboxRunView.legendStep, GearboxRunView.legendY)
        }
        s.rect(GearboxRunView.tachX - 6, y - 6, GearboxRunView.tachW + 12, h + 12, Theme.shade2.color, radius: 14)
        let purple = game.purpleStart
        block(s, .grey, 0, run.blueStart)
        s.rect(x(run.blueStart), y, x(cfg.redStart) - x(run.blueStart), h, Theme.flash(.blue).color)
        block(s, .purple, purple, purple + run.purpleWidth)
        let leftRoom = purple - run.blueStart
        let rightRoom = cfg.redStart - purple - run.purpleWidth
        let blueMark = leftRoom > rightRoom ? run.blueStart + leftRoom / 2 : cfg.redStart - rightRoom / 2
        s.flashMark(.blue, x(blueMark), y + h / 2, GearboxRunView.mark, Theme.bg.color)
        block(s, .red, cfg.redStart, 1)
        for i in 0..<GearboxRunGame.ticks {
            s.rect(x(Double(i) / Double(GearboxRunGame.ticks - 1)) - 1.5, y - 18, 3, 12, Theme.muted.color)
        }
        let cx = x(game.needle)
        s.rect(cx - 3, y - 14, 6, h + 28, (game.needleZone.map(Theme.flash) ?? Theme.text).color)
        s.polygon([(cx - 16, y + h + 34), (cx + 16, y + h + 34), (cx, y + h + 8)], Theme.text.color)
        let size = GearboxRunView.hitSize
        for i in 0..<game.shifts {
            let hx = GearboxRunView.tachX + CGFloat(i) * (size + 12)
            s.rect(hx, GearboxRunView.hitY - size, size, size, Theme.track.color, radius: 8)
            if i < run.hits.count {
                s.rect(hx, GearboxRunView.hitY - size, size, size, Theme.flash(run.hits[i]).color, radius: 8)
                s.flashMark(run.hits[i], hx + size / 2, GearboxRunView.hitY - size / 2, 10, Theme.bg.color)
            }
        }
    }

    private func drawResult(_ s: Sketch) {
        let r = panel
        if let zone = game.run.lastPress { s.flashBadge(zone, r.minX + 40, r.maxY - 86) }
        guard game.gain != nil else { return }
        let x = r.minX + 40
        let y = r.minY + 310
        let w = r.width - 80
        let cfg = game.cfg
        s.rect(x, y, w, 22, Theme.track.color, radius: 8)
        s.rect(x, y, w * CGFloat(game.run.share), 22, Theme.flash(game.run.outcome == .purple ? .purple : .blue).color, radius: 8)
        s.rect(x + w * CGFloat(cfg.blueShare) - 1.5, y - 6, 3, 34, Theme.text.color)
        s.rect(x + w * CGFloat(cfg.purpleShare) - 1.5, y - 6, 3, 34, Theme.text.color)
    }

    private func canvas(_ k: CGFloat, _ draw: @escaping (Sketch) -> Void) -> some View {
        Canvas { ctx, size in
            draw(Sketch(ctx: ctx, u: size.height / Board.h, mid: CGPoint(x: 0, y: size.height)))
        }
        .allowsHitTesting(false)
        .at(0, 0, Board.w, Board.h, k: k)
    }

    @ViewBuilder private func board(_ k: CGFloat) -> some View {
        let tachX = GearboxRunView.tachX
        canvas(k, draw)
        boardText(
            game.practice ? texts.get("grand_gear_coach_practice_title") : texts.format("grand_gear_gearbox_title", game.car.name), 240, 686, 800, .center, Theme.text,
            size: FontSize.ui, id: "gearboxTitle", k: k
        )
        boardKey(texts.get("grand_gear_common_button_back"), 30, 636, 200, 60, id: "gearboxBack", k: k, action: game.practice ? leave : game.back)
        if game.practice && !game.covered {
            boardKey(texts.get("grand_gear_coach_skip_lesson"), 930, 640, 320, 56, size: FontSize.small, id: "skipLesson", k: k, action: practiceGo)
        }
        boardText(texts.get("grand_gear_gearbox_hint"), tachX, 610, GearboxRunView.tachW, .leading, Theme.text, id: "gearboxHint", k: k)
        ForEach(GearboxRunView.legendKeys.indices, id: \.self) { index in
            boardText(
                texts.get(GearboxRunView.legendKeys[index]), tachX + CGFloat(index) * GearboxRunView.legendStep + 56, GearboxRunView.legendY + 32, 236,
                .leading, Theme.text, id: "gearboxLegend\(index)", k: k
            )
        }
        boardText(game.gearText, tachX, 470, 700, .leading, Theme.accent, size: FontSize.title, id: "gearboxGear", k: k)
        ForEach(game.tickTexts.indices, id: \.self) { index in
            boardText(
                game.tickTexts[index], x(Double(index) / Double(GearboxRunGame.ticks - 1)) - 60, GearboxRunView.tachY - 24, 120, .center, Theme.muted,
                id: "gearboxTick\(index)", k: k
            )
        }
        Color.clear
            .accessibilityElement()
            .accessibilityLabel("\(game.run.hits.count) / \(game.shifts)")
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier("gearboxHits")
            .allowsHitTesting(false)
            .at(tachX, GearboxRunView.hitY - GearboxRunView.hitSize, CGFloat(game.shifts) * (GearboxRunView.hitSize + 12), GearboxRunView.hitSize, k: k)
        boardText(game.attemptsText, tachX, 140, 700, .leading, Theme.accent2, size: FontSize.ui, id: "gearboxAttempts", k: k)
        if game.greyNote && !game.run.finished {
            boardText(texts.get("grand_gear_gearbox_grey_hit"), tachX, 96, 760, .leading, Theme.muted, id: "gearboxGreyHit", k: k)
        }
        boardText(game.ruleText, tachX, 52, 760, .leading, Theme.muted, id: "gearboxRule", k: k)
        boardKey(
            texts.get(game.started ? "grand_gear_gearbox_button_shift" : "grand_gear_gearbox_button_start"), 820, 30, 420, 150, primary: true,
            size: FontSize.title, id: "gearboxButton", k: k, action: game.press
        )
        coachSpot("gearboxButton", 820, 30, 420, 150, k: k)
        if !game.covered { help(k) }
    }

    @ViewBuilder private func leaving(_ k: CGFloat) -> some View {
        boardSheet(300, 230, 680, 260, k: k)
        boardText(texts.get("grand_gear_tune_leave_title"), 300, 454, 680, .center, Theme.text, size: FontSize.ui, id: "gearboxLeaveTitle", k: k)
        boardText(texts.get("grand_gear_gearbox_leave_text"), 340, 390, 600, .leading, Theme.muted, id: "gearboxLeaveText", k: k)
        boardKey(texts.get("grand_gear_tune_leave_stay"), 340, 260, 290, 64, primary: true, id: "gearboxStay", k: k, action: game.stay)
        boardKey(texts.get("grand_gear_tune_leave_go"), 650, 260, 290, 64, id: "gearboxGo", k: k, action: leave)
    }

    @ViewBuilder private func result(_ k: CGFloat) -> some View {
        let r = panel
        let left = r.minX + 40
        let w = r.width - 80
        boardSheet(r.minX, r.minY, r.width, r.height, k: k)
        canvas(k, drawResult)
        boardText(texts.get("grand_gear_flash_result_title"), r.minX, r.maxY - 16, r.width, .center, Theme.text, size: FontSize.ui, id: "gearboxResultTitle", k: k)
        boardText(game.outcomeText, left + 60, r.maxY - 54, r.width - 140, .leading, Theme.text, id: "gearboxOutcome", k: k)
        if game.kept {
            boardText(texts.get("grand_gear_gearbox_result_kept"), left, r.maxY - 100, w, .leading, Theme.accent2, id: "gearboxKept", k: k)
        }
        if let problem = game.problem {
            boardText(problem, left, r.maxY - 100, w, .leading, Theme.stateRisk, id: "problem", k: k)
        }
        if let rows = game.rows, game.gain != nil {
            let cfg = game.cfg
            boardText(texts.get("grand_gear_gearbox_potential"), left, r.minY + 372, w, .leading, Theme.muted, id: "gearboxPotential", k: k)
            boardText(
                texts.format("grand_gear_flash_percent", game.bluePercent), left + w * CGFloat(cfg.blueShare) - 60, r.minY + 298, 120, .center, Theme.muted,
                id: "gearboxBlueTick", k: k
            )
            boardText(
                texts.format("grand_gear_flash_percent", game.purplePercent), left + w * CGFloat(cfg.purpleShare) - 60, r.minY + 298, 120, .center,
                Theme.muted, id: "gearboxPurpleTick", k: k
            )
            boardText(texts.get("grand_gear_rig_row_half"), left, r.minY + 258, 250, .leading, Theme.muted, id: "gearboxHalfLabel", k: k)
            boardText(rows.half, left + 250, r.minY + 258, w - 250, .trailing, Theme.text, id: "gearboxHalf", k: k)
            boardText(texts.get("grand_gear_rig_row_mile"), left, r.minY + 224, 250, .leading, Theme.muted, id: "gearboxMileLabel", k: k)
            boardText(rows.mile, left + 250, r.minY + 224, w - 250, .trailing, Theme.text, id: "gearboxMile", k: k)
            if game.awd {
                boardText(texts.get("grand_gear_gearbox_result_awd"), left, r.minY + 140, w, .leading, Theme.muted, id: "gearboxAwd", k: k)
            }
            boardKey(texts.get("grand_gear_tune_fail_button"), 440, 150, 400, 60, primary: true, id: "gearboxExit", k: k, action: leave)
        } else {
            boardKey(texts.get("grand_gear_tune_fail_button"), 440, 270, 400, 60, primary: true, id: "gearboxExit", k: k, action: leave)
        }
    }

    @ViewBuilder private func help(_ k: CGFloat) -> some View {
        if openInfobook.allowed && game.helpShown {
            HelpKey(k: k) { openInfobook(.gearbox) }.at(HelpKey.x, HelpKey.y, HelpKey.side, HelpKey.side, k: k)
        }
    }

    @ViewBuilder private func cover(_ k: CGFloat) -> some View {
        if game.frozen {
            PausedCover(texts: texts, prefix: "gearbox", k: k, resume: game.touch)
            help(k)
        } else if game.leaving {
            leaving(k)
        } else if game.practiced {
            practiceCover(
                texts, zone: game.run.lastPress, badge: true, line: game.practiceText, done: "grand_gear_coach_gearbox_done", go: "grand_gear_coach_gearbox_go", k: k,
                action: practiceGo
            )
        } else {
            result(k)
            help(k)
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
    }
}
