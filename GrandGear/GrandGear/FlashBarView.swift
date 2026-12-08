import GrandGearSim
import SwiftUI

extension Sketch {
    func flashMark(_ zone: FlashZone, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        switch zone {
        case .red:
            line(x - r, y - r, x + r, y + r, r * 0.45, color)
            line(x - r, y + r, x + r, y - r, r * 0.45, color)
        case .grey: rect(x - r, y - r * 0.22, r * 2, r * 0.45, color)
        case .blue: circle(x, y, r, color)
        case .purple: polygon([(x - r * 1.2, y), (x, y + r * 1.5), (x + r * 1.2, y), (x, y - r * 1.5)], color)
        }
    }

    func flashBadge(_ zone: FlashZone, _ x: CGFloat, _ y: CGFloat) {
        rect(x, y, 44, 44, Theme.flash(zone).color, radius: 8)
        flashMark(zone, x + 22, y + 22, FlashBarView.mark, Theme.bg.color)
    }
}

struct FlashBarView: View {
    static let mark: CGFloat = 11
    private static let barX: CGFloat = 40
    private static let barY: CGFloat = 330
    private static let barW: CGFloat = 1200
    private static let barH: CGFloat = 96
    private static let sectorGap: CGFloat = 4
    private static let legendY: CGFloat = 500
    private static let legendStep: CGFloat = 300
    private static let wide = CGRect(x: 260, y: 56, width: 760, height: 590)
    private static let short = CGRect(x: 260, y: 240, width: 760, height: 240)
    private static let chart = Plot(300, 150, 680, 150, left: 10, right: 10, bottom: 10, top: 10)

    @ObservedObject var game: FlashBarGame
    let leave: () -> Void
    var practiceGo: () -> Void = {}
    var skip: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase

    private var texts: Texts { game.texts }

    private var panel: CGRect { game.gain != nil ? FlashBarView.wide : FlashBarView.short }

    private func draw(_ s: Sketch) {
        let run = game.run
        let sectorW = FlashBarView.barW / CGFloat(game.bar.sectors)
        let y = FlashBarView.barY
        let h = FlashBarView.barH
        for (index, zone) in FlashZone.allCases.enumerated() {
            s.flashBadge(zone, FlashBarView.barX + CGFloat(index) * FlashBarView.legendStep, FlashBarView.legendY)
        }
        s.rect(FlashBarView.barX - 6, y - 6, FlashBarView.barW + 12, h + 12, Theme.shade2.color, radius: 14)
        for sector in 0..<game.bar.sectors {
            let zone = run.zoneAt(sector)
            let x = FlashBarView.barX + CGFloat(sector) * sectorW
            s.rect(x + FlashBarView.sectorGap / 2, y, sectorW - FlashBarView.sectorGap, h, (game.lit == sector ? Theme.text : Theme.flash(zone)).color)
            s.flashMark(zone, x + sectorW / 2, y + h / 2, FlashBarView.mark, Theme.bg.color)
        }
        let cx = FlashBarView.barX + CGFloat(run.position) * FlashBarView.barW
        s.rect(cx - 3, y - 14, 6, h + 28, Theme.text.color)
        s.polygon([(cx - 16, y + h + 34), (cx + 16, y + h + 34), (cx, y + h + 8)], Theme.text.color)
        s.polygon([(cx - 16, y - 34), (cx + 16, y - 34), (cx, y - 8)], Theme.text.color)
    }

    private func drawResult(_ s: Sketch) {
        let r = panel
        if let zone = game.run.lastPress { s.flashBadge(zone, r.minX + 40, r.maxY - 86) }
        guard game.gain != nil else { return }
        let x = r.minX + 40
        let w = r.width - 80
        let bar = game.bar
        s.rect(x, 470, w, 22, Theme.track.color, radius: 8)
        s.rect(x, 470, w * CGFloat(game.run.share), 22, Theme.flash(game.run.outcome == .purple ? .purple : .blue).color, radius: 8)
        s.rect(x + w * CGFloat(bar.blueShare) - 1.5, 464, 3, 34, Theme.text.color)
        s.rect(x + w * CGFloat(bar.purpleShare) - 1.5, 464, 3, 34, Theme.text.color)
        s.rect(x + w - 3, 464, 3, 34, Theme.accent.color)
        s.rect(x, 322, w, 2, Theme.track.color)
        let plot = FlashBarView.chart
        let points = game.curve
        for index in stride(from: 1, to: points.count, by: 2) {
            s.line(plot.sx(points[index - 1].x), plot.sy(points[index - 1].was), plot.sx(points[index].x), plot.sy(points[index].was), 3, Theme.muted.color)
        }
        var path = Path()
        path.addLines(points.map { s.point(plot.sx($0.x), plot.sy($0.now)) })
        s.ctx.stroke(path, with: .color(Theme.accent.color), lineWidth: 4 * s.u)
    }

    private func canvas(_ k: CGFloat, _ draw: @escaping (Sketch) -> Void) -> some View {
        Canvas { ctx, size in
            draw(Sketch(ctx: ctx, u: size.height / Board.h, mid: CGPoint(x: 0, y: size.height)))
        }
        .allowsHitTesting(false)
        .at(0, 0, Board.w, Board.h, k: k)
    }

    @ViewBuilder private func board(_ k: CGFloat) -> some View {
        let legend = game.legend
        canvas(k, draw)
        boardText(texts.get(game.practice ? "grand_gear_coach_practice_title" : "grand_gear_flash_title"), 240, 700, 800, .center, Theme.text, size: FontSize.title, id: "flashTitle", k: k)
        boardKey(texts.get("grand_gear_common_button_back"), 30, 636, 200, 60, id: "flashBack", k: k, action: game.back)
        boardText(texts.get("grand_gear_flash_hint"), FlashBarView.barX, 610, FlashBarView.barW, .leading, Theme.text, size: FontSize.ui, id: "flashHint", k: k)
        ForEach(legend.indices, id: \.self) { index in
            boardText(
                legend[index], FlashBarView.barX + CGFloat(index) * FlashBarView.legendStep + 56, FlashBarView.legendY + 32, 236, .leading, Theme.text,
                id: "flashLegend\(index)", k: k
            )
        }
        Color.clear
            .accessibilityElement()
            .accessibilityLabel(game.cursorText)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier("flashCursor")
            .allowsHitTesting(false)
            .at(FlashBarView.barX, FlashBarView.barY, FlashBarView.barW, FlashBarView.barH, k: k)
        boardText(game.attemptsText, FlashBarView.barX, 250, 700, .leading, Theme.accent2, size: FontSize.ui, id: "flashAttempts", k: k)
        if game.greyHit {
            boardText(texts.get("grand_gear_flash_grey_hit"), FlashBarView.barX, 206, 700, .leading, Theme.muted, id: "flashGreyHit", k: k)
        }
        boardText(game.moveText, FlashBarView.barX, 120, 740, .leading, Theme.muted, id: "flashMove", k: k)
        Plate(label: texts.get("grand_gear_flash_button"), primary: true, fontName: FontName.bold, fontSize: FontSize.title, k: k)
            .pressable(id: "flashButton", label: texts.get("grand_gear_flash_button"), selected: true, action: game.press)
            .coachTarget("flashButton")
            .at(820, 30, 420, 150, k: k)
    }

    @ViewBuilder private func practiced(_ k: CGFloat) -> some View {
        let r = FlashBarView.short
        let top = r.maxY
        boardSheet(r.minX, r.minY, r.width, r.height, k: k)
        canvas(k) { s in
            if let zone = game.run.lastPress { s.flashBadge(zone, r.minX + 40, top - 86) }
        }
        boardText(texts.get("grand_gear_coach_practice_title"), r.minX, top - 16, r.width, .center, Theme.text, size: FontSize.ui, id: "practiceTitle", k: k)
        boardText(game.practiceText, r.minX + 100, top - 54, r.width - 140, .leading, Theme.text, id: "practiceText", k: k)
        boardText(
            texts.format("grand_gear_coach_says", texts.get("grand_gear_coach_ray"), texts.get("grand_gear_coach_practice_done")), r.minX + 40, top - 110, r.width - 80, .leading,
            Theme.accent, id: "practiceDone", k: k
        )
        boardKey(texts.get("grand_gear_coach_practice_go"), 440, 270, 400, 60, primary: true, id: "practiceGo", k: k, action: practiceGo)
    }

    @ViewBuilder private func leaving(_ k: CGFloat) -> some View {
        boardSheet(300, 230, 680, 260, k: k)
        boardText(texts.get("grand_gear_tune_leave_title"), 300, 454, 680, .center, Theme.text, size: FontSize.ui, id: "flashLeaveTitle", k: k)
        boardText(texts.get("grand_gear_flash_leave_text"), 340, 390, 600, .leading, Theme.muted, id: "flashLeaveText", k: k)
        boardKey(texts.get("grand_gear_tune_leave_stay"), 340, 260, 290, 64, primary: true, id: "flashStay", k: k, action: game.stay)
        boardKey(texts.get("grand_gear_tune_leave_go"), 650, 260, 290, 64, id: "flashGo", k: k, action: leave)
    }

    @ViewBuilder private func result(_ k: CGFloat) -> some View {
        let r = panel
        let left = r.minX + 40
        let right = r.maxX - 40
        let w = r.width - 80
        boardSheet(r.minX, r.minY, r.width, r.height, k: k)
        canvas(k, drawResult)
        boardText(texts.get("grand_gear_flash_result_title"), r.minX, r.maxY - 16, r.width, .center, Theme.text, size: FontSize.ui, id: "flashResultTitle", k: k)
        boardText(game.outcomeText, left + 60, r.maxY - 54, r.width - 140, .leading, Theme.text, id: "flashOutcome", k: k)
        if game.kept {
            boardText(texts.get("grand_gear_flash_result_kept"), left, r.maxY - 100, w, .leading, Theme.accent2, id: "flashKept", k: k)
        }
        if !game.rayText.isEmpty {
            boardText(game.rayText, left, r.maxY - (game.kept ? 130 : 82), w, .leading, Theme.accent, id: "flashRay", k: k)
        }
        if let problem = game.problem {
            boardText(problem, left, r.maxY - 100, w, .leading, Theme.stateRisk, id: "problem", k: k)
        }
        if let rows = game.rows, game.gain != nil {
            let bar = game.bar
            boardText(texts.get("grand_gear_flash_potential"), left, 536, w, .leading, Theme.muted, id: "flashPotential", k: k)
            boardText(texts.format("grand_gear_flash_percent", game.bluePercent), left + w * CGFloat(bar.blueShare) - 60, 458, 120, .center, Theme.muted, id: "flashBlueTick", k: k)
            boardText(texts.format("grand_gear_flash_percent", game.purplePercent), left + w * CGFloat(bar.purpleShare) - 60, 458, 120, .center, Theme.muted, id: "flashPurpleTick", k: k)
            boardText(texts.get("grand_gear_flash_master_mark"), right - 240, 458, 240, .trailing, Theme.accent, id: "flashMasterMark", k: k)
            boardText(texts.get("grand_gear_flash_row_torque"), left, 420, 250, .leading, Theme.muted, id: "flashTorqueLabel", k: k)
            boardText(rows.torque, left + 250, 420, w - 250, .trailing, Theme.accent, id: "flashTorque", k: k)
            boardText(texts.get("grand_gear_flash_row_power"), left, 388, 250, .leading, Theme.muted, id: "flashPowerLabel", k: k)
            boardText(rows.power, left + 250, 388, w - 250, .trailing, Theme.accent2, id: "flashPower", k: k)
            boardText(texts.get("grand_gear_flash_row_half"), left, 356, 250, .leading, Theme.muted, id: "flashHalfLabel", k: k)
            boardText(rows.half, left + 250, 356, w - 250, .trailing, Theme.text, id: "flashHalf", k: k)
            boardKey(texts.get("grand_gear_tune_fail_button"), 440, 76, 400, 60, primary: true, id: "flashExit", k: k, action: leave)
        } else {
            boardKey(texts.get("grand_gear_tune_fail_button"), 440, 270, 400, 60, primary: true, id: "flashExit", k: k, action: leave)
        }
    }

    @ViewBuilder private func cover(_ k: CGFloat) -> some View {
        if game.frozen {
            PausedCover(texts: texts, prefix: "flash", k: k, resume: game.touch)
        } else if game.practiced {
            practiced(k)
        } else if game.leaving {
            leaving(k)
        } else {
            result(k)
        }
    }

    var body: some View {
        TimelineView(.animation(paused: game.paused)) { frame in
            BoardScreen(covered: game.covered, content: board, cover: cover)
                .onChange(of: frame.date) { game.frame($0) }
        }
        .coachPoint(game.point, texts: texts, skip: skip)
        .onChange(of: scenePhase) { game.setActive($0 == .active) }
        .defersSystemGestures(on: .bottom)
    }
}
