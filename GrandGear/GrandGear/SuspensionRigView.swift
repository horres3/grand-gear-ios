import GrandGearSim
import SwiftUI

struct SuspensionRigView: View {
    @Environment(\.openInfobook) private var openInfobook
    private static let floorY: CGFloat = 300
    private static let carX: CGFloat = 190
    private static let carScale: CGFloat = 1.2
    private static let gaugeX: CGFloat = 62
    private static let gaugeY: CGFloat = 330
    private static let gaugeH: CGFloat = 110
    private static let read = CGRect(x: 760, y: 250, width: 490, height: 370)
    private static let sliderY: CGFloat = 30
    private static let sliderW: CGFloat = 290
    private static let sliderH: CGFloat = 190
    private static let trackPad: CGFloat = 26
    private static let trackY = sliderY + 92
    private static let knob: CGFloat = 19
    private static let resultPanel = CGRect(x: 260, y: 130, width: 760, height: 470)

    @ObservedObject var game: SuspensionRigGame
    let art: CarArt
    let leave: () -> Void
    var practiceGo: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase
    @State private var dragging: Int?

    private var texts: Texts { game.texts }

    private static func sliderX(_ i: Int) -> CGFloat { 30 + CGFloat(i) * (sliderW + 20) }

    private func potentialBar(_ s: Sketch, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ share: Double) {
        s.rect(x, y, w, 20, Theme.track.color, radius: 8)
        if share > 0.005 { s.rect(x, y, w * CGFloat(share), 20, SuspensionRigGame.shareColor(share).color, radius: 8) }
        s.rect(x + w * CGFloat(SuspensionRigGame.blueMark) - 1.5, y - 6, 3, 32, Theme.text.color)
        s.rect(x + w * CGFloat(SuspensionRigGame.purpleMark) - 1.5, y - 6, 3, 32, Theme.text.color)
    }

    private func hintMark(_ s: Sketch, _ hint: RigHint, _ cx: CGFloat, _ cy: CGFloat) {
        let color = SuspensionRigGame.hintColor(hint).color
        if hint.size == .onPoint {
            s.circle(cx, cy, 10, color)
            return
        }
        let d = CGFloat(hint.direction)
        s.polygon([(cx - 9 * d, cy + 11), (cx - 9 * d, cy - 11), (cx + 7 * d, cy)], color)
        if hint.size == .far { s.polygon([(cx + 5 * d, cy + 11), (cx + 5 * d, cy - 11), (cx + 21 * d, cy)], color) }
    }

    private func stopMark(_ s: Sketch, _ cx: CGFloat, _ cy: CGFloat) {
        if !game.bottomed {
            s.circle(cx, cy, 10, Theme.accent.color)
            return
        }
        s.line(cx - 9, cy - 9, cx + 9, cy + 9, 5, Theme.stateRisk.color)
        s.line(cx - 9, cy + 9, cx + 9, cy - 9, 5, Theme.stateRisk.color)
    }

    private func draw(_ s: Sketch) {
        let floor = SuspensionRigView.floorY
        let carX = SuspensionRigView.carX
        let scale = SuspensionRigView.carScale
        s.rect(30, floor - 4, 700, 4, Theme.shade2.color)
        s.rect(carX + 40, floor - 12, 150, 8, Theme.muted.color, radius: 4)
        s.rect(carX + CarArt.length * scale - 190, floor - 12, 150, 8, Theme.muted.color, radius: 4)
        let origin = s.point(carX, floor)
        let pitch = CGFloat(game.pitch)
        s.ctx.withCGContext { cg in
            cg.translateBy(x: origin.x, y: origin.y)
            cg.scaleBy(x: scale * s.u, y: -scale * s.u)
            art.draw(in: cg, pitchDeg: pitch)
        }
        let gx = SuspensionRigView.gaugeX
        let gy = SuspensionRigView.gaugeY
        let gh = SuspensionRigView.gaugeH
        s.rect(gx, gy, 18, gh, Theme.track.color, radius: 6)
        let shown = CGFloat(game.travel)
        if shown > 0.01 {
            s.rect(gx, gy + gh * (1 - shown), 18, gh * shown, (game.bottomed && shown > 0.95 ? Theme.stateRisk : Theme.accent).color, radius: 6)
        }
        s.rect(gx - 8, gy - 4, 34, 4, Theme.stateRisk.color)

        let r = SuspensionRigView.read
        s.rect(r.minX, r.minY, r.width, r.height, Theme.panel.color, radius: 20)
        s.rect(r.minX, r.maxY - 46, 6, 28, Theme.accent.color)
        if game.hasReading {
            let mx = r.maxX - 44
            hintMark(s, game.springHint, mx, r.minY + 286)
            hintMark(s, game.damperHint, mx, r.minY + 240)
            stopMark(s, mx, r.minY + 194)
        }
        potentialBar(s, r.minX + 28, r.minY + 84, r.width - 56, game.hasReading ? game.shownShare : 0)

        let pad = SuspensionRigView.trackPad
        let trackY = SuspensionRigView.trackY
        let knob = SuspensionRigView.knob
        for i in 0..<3 {
            let x = SuspensionRigView.sliderX(i)
            s.rect(x, SuspensionRigView.sliderY, SuspensionRigView.sliderW, SuspensionRigView.sliderH, Theme.panel.color, radius: 18)
            let from = x + pad
            let w = SuspensionRigView.sliderW - 2 * pad
            let value = CGFloat(game.values[i])
            s.rect(from, trackY - 6, w, 12, Theme.track.color, radius: 6)
            s.rect(from, trackY - 6, w * value, 12, Theme.shade2.color, radius: 6)
            s.circle(from + w * value, trackY, knob + 3, Theme.bg.color)
            s.circle(from + w * value, trackY, knob, (dragging == i ? Theme.text : Theme.accent).color)
        }
    }

    private func drawResult(_ s: Sketch) {
        let r = SuspensionRigView.resultPanel
        potentialBar(s, r.minX + 40, r.minY + 330, r.width - 80, game.shownShare)
    }

    private func canvas(_ k: CGFloat, _ draw: @escaping (Sketch) -> Void) -> some View {
        Canvas { ctx, size in
            draw(Sketch(ctx: ctx, u: size.height / Board.h, mid: CGPoint(x: 0, y: size.height)))
        }
        .allowsHitTesting(false)
        .at(0, 0, Board.w, Board.h, k: k)
    }

    private func right(_ string: String, _ x: CGFloat, _ top: CGFloat, _ color: UIColor, size: CGFloat = FontSize.small, id: String, k: CGFloat) -> some View {
        boardText(string, x - 300, top, 300, .trailing, color, size: size, id: id, k: k)
    }

    private func slider(_ i: Int, k: CGFloat) -> some View {
        let w = SuspensionRigView.sliderW - 2 * SuspensionRigView.trackPad
        return Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard !game.animating, !game.covered else { return }
                        dragging = i
                        game.set(i, Double((drag.location.x / k - SuspensionRigView.trackPad) / w))
                    }
                    .onEnded { _ in dragging = nil }
            )
            .accessibilityElement()
            .accessibilityLabel(texts.get(["grand_gear_rig_slider_spring", "grand_gear_rig_slider_damper", "grand_gear_rig_slider_clearance"][i]))
            .accessibilityValue("\(SuspensionRigGame.percent(game.values[i]))")
            .accessibilityIdentifier("rigSlider\(i)")
            .at(SuspensionRigView.sliderX(i), SuspensionRigView.sliderY, SuspensionRigView.sliderW, SuspensionRigView.sliderH, k: k)
    }

    @ViewBuilder private func board(_ k: CGFloat) -> some View {
        let r = SuspensionRigView.read
        let lx = r.minX + 28
        let rx = r.maxX - 70
        let bw = r.width - 56
        canvas(k, draw)
        boardText(
            game.practice ? texts.get("grand_gear_coach_practice_title") : texts.format("grand_gear_rig_title", game.car.name), 300, 686, 600, .center, Theme.text,
            size: FontSize.ui, id: "rigTitle", k: k
        )
        boardKey(texts.get("grand_gear_common_button_back"), 30, 636, 200, 60, id: "rigBack", k: k, action: game.practice ? leave : game.back)
        if game.practice && !game.covered {
            boardKey(texts.get("grand_gear_coach_skip_lesson"), 860, 640, 310, 56, size: FontSize.small, id: "skipLesson", k: k, action: practiceGo)
        }
        if !game.practice {
            right(texts.get("grand_gear_rig_launches"), 1150, 676, Theme.muted, id: "rigLaunchesLabel", k: k)
            right(game.launchesText, 1246, 682, Theme.accent2, size: FontSize.ui, id: "rigLaunches", k: k)
        }
        boardText(texts.get("grand_gear_rig_travel"), SuspensionRigView.gaugeX - 91, SuspensionRigView.gaugeY + SuspensionRigView.gaugeH + 30, 200, .center, Theme.muted, id: "rigTravel", k: k)
        boardText(texts.get("grand_gear_rig_stop_mark"), 34, SuspensionRigView.gaugeY - 8, 300, .leading, Theme.stateRisk, id: "rigStopMark", k: k)
        boardText(game.message, 40, SuspensionRigView.floorY - 26, 690, .leading, game.bottomed && game.hasReading ? Theme.stateRisk : Theme.text, id: "rigMessage", k: k)

        boardText(texts.get("grand_gear_rig_read_title"), lx, r.maxY - 22, bw, .leading, Theme.muted, id: "rigReadTitle", k: k)
        boardText(texts.get("grand_gear_rig_row_spring"), lx, r.minY + 296, 200, .leading, Theme.muted, id: "rigRowSpring", k: k)
        boardText(texts.get("grand_gear_rig_row_damper"), lx, r.minY + 250, 200, .leading, Theme.muted, id: "rigRowDamper", k: k)
        boardText(texts.get("grand_gear_rig_row_stop"), lx, r.minY + 204, 200, .leading, Theme.muted, id: "rigRowStop", k: k)
        if game.hasReading {
            right(game.springWord, rx, r.minY + 300, SuspensionRigGame.hintColor(game.springHint), size: FontSize.ui, id: "rigSpring", k: k)
            right(game.damperWord, rx, r.minY + 254, SuspensionRigGame.hintColor(game.damperHint), size: FontSize.ui, id: "rigDamper", k: k)
            right(
                texts.get(game.bottomed ? "grand_gear_rig_stop_bottom" : "grand_gear_rig_stop_ok"), rx, r.minY + 208,
                game.bottomed ? Theme.stateRisk : Theme.accent, size: FontSize.ui, id: "rigStop", k: k
            )
            right(game.shareText, r.maxX - 28, r.minY + 152, SuspensionRigGame.shareColor(game.shownShare), size: FontSize.ui, id: "rigShare", k: k)
            boardText(game.timesText, lx, r.minY + 44, bw, .leading, Theme.text, id: "rigTimes", k: k)
        } else {
            ForEach(0..<3, id: \.self) { row in
                right(texts.get("grand_gear_rig_no_data"), r.maxX - 28, r.minY + 296 - CGFloat(row) * 46, Theme.muted, id: "rigNoData\(row)", k: k)
            }
        }
        boardText(texts.get("grand_gear_rig_potential"), lx, r.minY + 146, 260, .leading, Theme.muted, id: "rigPotential", k: k)
        boardText(texts.format("grand_gear_flash_percent", "30"), lx + bw * 0.3 - 60, r.minY + 76, 120, .center, Theme.muted, id: "rigBlueTick", k: k)
        boardText(texts.format("grand_gear_flash_percent", "50"), lx + bw * 0.5 - 60, r.minY + 76, 120, .center, Theme.muted, id: "rigPurpleTick", k: k)

        ForEach(0..<3, id: \.self) { i in
            let x = SuspensionRigView.sliderX(i)
            let low = ["grand_gear_rig_end_softer", "grand_gear_rig_end_weaker", "grand_gear_rig_end_lower"][i]
            let high = ["grand_gear_rig_end_stiffer", "grand_gear_rig_end_stronger", "grand_gear_rig_end_higher"][i]
            let name = ["grand_gear_rig_slider_spring", "grand_gear_rig_slider_damper", "grand_gear_rig_slider_clearance"][i]
            boardText(texts.get(name), x + 22, SuspensionRigView.sliderY + SuspensionRigView.sliderH - 18, 160, .leading, Theme.text, size: FontSize.ui, id: "rigSliderName\(i)", k: k)
            boardText(texts.get(low), x + 22, SuspensionRigView.sliderY + 62, 200, .leading, Theme.muted, id: "rigLow\(i)", k: k)
            right(texts.get(high), x + SuspensionRigView.sliderW - 22, SuspensionRigView.sliderY + 34, Theme.muted, id: "rigHigh\(i)", k: k)
        }
        right(game.clearanceText, SuspensionRigView.sliderX(2) + SuspensionRigView.sliderW - 22, SuspensionRigView.sliderY + SuspensionRigView.sliderH - 24, Theme.accent, id: "rigClearance", k: k)
        ForEach(0..<3, id: \.self) { slider($0, k: k) }

        let launchLabel = texts.get("grand_gear_rig_button_launch")
        Plate(label: launchLabel, primary: game.canLaunch, fontName: FontName.bold, fontSize: FontSize.ui, k: k, enabled: game.canLaunch)
            .pressable(id: "rigLaunch", label: launchLabel, selected: game.canLaunch, action: game.launch)
            .at(960, 104, 290, 116, k: k)
        coachSpot("rigLaunch", 960, 104, 290, 116, k: k)
        if !game.practice {
            boardKey(texts.get("grand_gear_rig_button_install"), 960, 30, 290, 64, primary: game.installMain, id: "rigInstall", k: k, action: game.install)
        }
        if !game.covered { help(k) }
    }

    @ViewBuilder private func leaving(_ k: CGFloat) -> some View {
        boardSheet(300, 230, 680, 260, k: k)
        boardText(texts.get("grand_gear_tune_leave_title"), 300, 454, 680, .center, Theme.text, size: FontSize.ui, id: "rigLeaveTitle", k: k)
        boardText(texts.get("grand_gear_rig_leave_text"), 340, 390, 600, .leading, Theme.muted, id: "rigLeaveText", k: k)
        boardKey(texts.get("grand_gear_tune_leave_stay"), 340, 260, 290, 64, primary: true, id: "rigStay", k: k, action: game.stay)
        boardKey(texts.get("grand_gear_tune_leave_go"), 650, 260, 290, 64, id: "rigGo", k: k, action: leave)
    }

    @ViewBuilder private func result(_ k: CGFloat) -> some View {
        let r = SuspensionRigView.resultPanel
        let left = r.minX + 40
        let right = r.maxX - 40
        let w = r.width - 80
        boardSheet(r.minX, r.minY, r.width, r.height, k: k)
        canvas(k, drawResult)
        boardText(texts.get("grand_gear_rig_result_title"), r.minX, r.maxY - 22, r.width, .center, Theme.text, size: FontSize.ui, id: "rigResultTitle", k: k)
        boardText(texts.get("grand_gear_rig_potential"), left, r.maxY - 72, 400, .leading, Theme.muted, id: "rigResultPotential", k: k)
        self.right(game.shareText, right, r.maxY - 66, SuspensionRigGame.shareColor(game.shownShare), size: FontSize.ui, id: "rigResultShare", k: k)
        boardText(texts.format("grand_gear_flash_percent", "30"), left + w * 0.3 - 60, r.minY + 322, 120, .center, Theme.muted, id: "rigResultBlueTick", k: k)
        boardText(texts.format("grand_gear_flash_percent", "50"), left + w * 0.5 - 60, r.minY + 322, 120, .center, Theme.muted, id: "rigResultPurpleTick", k: k)
        if let problem = game.problem {
            boardText(problem, left, r.minY + 280, w, .leading, Theme.stateRisk, id: "problem", k: k)
        } else if let rows = game.rows {
            boardText(
                game.kept ? texts.get("grand_gear_rig_result_kept") : rows.line, left, r.minY + 280, w, .leading,
                game.kept ? Theme.accent2 : game.bottomed ? Theme.stateRisk : Theme.accent, id: "rigResultLine", k: k
            )
            boardText(texts.get("grand_gear_rig_row_60ft"), left, r.minY + 240, 300, .leading, Theme.muted, id: "rig60Label", k: k)
            self.right(rows.sixty, right, r.minY + 240, Theme.text, id: "rig60", k: k)
            boardText(texts.get("grand_gear_rig_row_half"), left, r.minY + 206, 300, .leading, Theme.muted, id: "rigHalfLabel", k: k)
            self.right(rows.half, right, r.minY + 206, Theme.text, id: "rigHalf", k: k)
            boardText(texts.get("grand_gear_rig_row_mile"), left, r.minY + 172, 300, .leading, Theme.muted, id: "rigMileLabel", k: k)
            self.right(rows.mile, right, r.minY + 172, Theme.text, id: "rigMile", k: k)
            if game.awd {
                boardText(texts.get("grand_gear_rig_result_awd"), left, r.minY + 122, w, .leading, Theme.muted, id: "rigAwd", k: k)
            }
        }
        boardKey(texts.get("grand_gear_tune_fail_button"), 440, 156, 400, 60, primary: true, id: "rigExit", k: k, action: leave)
    }

    @ViewBuilder private func help(_ k: CGFloat) -> some View {
        if openInfobook.allowed && game.helpShown {
            HelpKey(k: k) { openInfobook(.suspension) }.at(HelpKey.x, HelpKey.y, HelpKey.side, HelpKey.side, k: k)
        }
    }

    @ViewBuilder private func cover(_ k: CGFloat) -> some View {
        if game.frozen {
            PausedCover(texts: texts, prefix: "rig", k: k, resume: game.touch)
            help(k)
        } else if game.leaving {
            leaving(k)
        } else if game.practiced {
            practiceCover(texts, zone: nil, badge: false, line: game.practiceText, done: "grand_gear_coach_rig_done", go: "grand_gear_coach_rig_go", k: k, action: practiceGo)
        } else {
            result(k)
            help(k)
        }
    }

    var body: some View {
        TimelineView(.animation(paused: game.paused || !game.animating)) { frame in
            BoardScreen(covered: game.covered, content: board, cover: cover)
                .onChange(of: frame.date) { game.frame($0) }
        }
        .coachPoint(game.point, texts: texts) {}
        .onChange(of: scenePhase) { game.setActive($0 == .active) }
        .defersSystemGestures(on: .bottom)
    }
}
