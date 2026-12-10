import GrandGearSim
import SwiftUI

struct DynoView: View {
    private static let readX: [CGFloat] = [70, 270, 470, 670, 870]
    private static let readIds = ["dynoGear", "dynoRpm", "dynoSpeed", "dynoTorque", "dynoPower"]
    private static let readKeys = [
        "grand_gear_dyno_read_gear", "grand_gear_dyno_read_rpm", "grand_gear_dyno_read_speed", "grand_gear_dyno_read_torque",
        "grand_gear_dyno_read_power",
    ]
    private static let unitTop = DynoChart.panelY + DynoChart.panelH - 46
    private static let capPart: CGFloat = 0.35
    private static let compareRow: CGFloat = 36

    @ObservedObject var game: DynoGame
    let leave: () -> Void
    var skip: () -> Void = {}
    var plain: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase

    private struct Trace {
        var path = Path()
        private var open = false

        mutating func add(_ from: CGPoint, _ to: CGPoint, joined: Bool) {
            guard joined else {
                open = false
                return
            }
            if !open { path.move(to: from) }
            path.addLine(to: to)
            open = true
        }
    }

    private var texts: Texts { game.texts }

    private func stroke(_ s: Sketch, _ path: Path, _ color: UIColor, _ width: CGFloat, dash: [CGFloat] = []) {
        s.ctx.stroke(path, with: .color(color.color), style: StrokeStyle(lineWidth: width * s.u, dash: dash.map { $0 * s.u }))
    }

    private func label(_ s: Sketch, _ string: String, _ x: CGFloat, _ top: CGFloat, _ anchor: UnitPoint, _ color: UIColor, bold: Bool = false) {
        let size = bold ? FontSize.ui : FontSize.small
        let text = Text(string).font(.custom(bold ? FontName.bold : FontName.regular, fixedSize: size * s.u)).foregroundColor(color.color)
        s.ctx.draw(text, at: s.point(x, top - size * DynoView.capPart), anchor: anchor)
    }

    private func grid(_ s: Sketch, _ chart: DynoChart) {
        for line in 1...DynoScales.gridLines {
            s.rect(chart.x, chart.y + chart.h * CGFloat(line) / CGFloat(DynoScales.gridLines) - 1, chart.w, 2, Theme.track.color)
        }
        s.rect(chart.x, chart.y - 1, chart.w, 3, Theme.shade2.color)
        s.rect(chart.x - 1, chart.y, 3, chart.h, Theme.shade2.color)
    }

    private func marks(_ s: Sketch, _ chart: DynoChart, _ parts: [Double], _ color: UIColor) {
        var path = Path()
        for part in parts {
            path.move(to: s.point(chart.sx(part), chart.y))
            path.addLine(to: s.point(chart.sx(part), chart.y + chart.h))
        }
        stroke(s, path, color, 3, dash: [8, 6])
    }

    private func curves(_ s: Sketch) {
        let a = DynoChart.engine
        let b = DynoChart.traction
        let scales = game.scales
        let run = game.run
        let compared = scales.compared
        if compared {
            solid(s, scales.now, Theme.accent, Theme.accent2, 4)
            solid(s, scales.before, Theme.tierCommon, Theme.tierCommon, 2)
            compareMarks(s)
        } else {
            var thin = Path()
            for curve in scales.gearCurves {
                thin.addLines(curve.map { s.point(b.sx($0.speed), b.sy($0.force)) })
            }
            stroke(s, thin, Theme.shade2, 2)
        }

        var stock = Path()
        for index in stride(from: 1, to: scales.factory.count, by: 2) {
            let p0 = scales.factory[index - 1]
            let p1 = scales.factory[index]
            stock.move(to: s.point(a.sx(p0.rpm / scales.axisRpm), a.sy(p0.torque / scales.torqueMax)))
            stock.addLine(to: s.point(a.sx(p1.rpm / scales.axisRpm), a.sy(p1.torque / scales.torqueMax)))
            stock.move(to: s.point(a.sx(p0.rpm / scales.axisRpm), a.sy(p0.power / scales.powerMax)))
            stock.addLine(to: s.point(a.sx(p1.rpm / scales.axisRpm), a.sy(p1.power / scales.powerMax)))
        }
        if scales.factoryShown { stroke(s, stock, Theme.muted, 3) }
        if scales.stockShown {
            for p in scales.stock.curve {
                s.circle(a.sx(p.rpm / scales.axisRpm), a.sy(p.torque / scales.torqueMax), 2.5, Theme.text.color)
                s.circle(a.sx(p.rpm / scales.axisRpm), a.sy(p.power / scales.powerMax), 2.5, Theme.text.color)
            }
        }

        var torque = Trace()
        var power = Trace()
        var force = Trace()
        let points = run.points
        for (p0, p1) in zip(points, points.dropFirst()) {
            let rising = p1.rpm >= p0.rpm
            let x0 = a.sx(p0.rpm / scales.axisRpm)
            let x1 = a.sx(p1.rpm / scales.axisRpm)
            torque.add(s.point(x0, a.sy(p0.torqueNm / scales.torqueMax)), s.point(x1, a.sy(p1.torqueNm / scales.torqueMax)), joined: rising)
            power.add(s.point(x0, a.sy(p0.powerKw / scales.powerMax)), s.point(x1, a.sy(p1.powerKw / scales.powerMax)), joined: rising)
            force.add(
                s.point(b.sx(p0.speedKmh / scales.speedMax), b.sy(p0.forceN / 1000 / scales.forceMax)),
                s.point(b.sx(p1.speedKmh / scales.speedMax), b.sy(p1.forceN / 1000 / scales.forceMax)),
                joined: p0.gear == p1.gear && p1.speedKmh >= p0.speedKmh
            )
        }
        stroke(s, torque.path, Theme.accent, 4)
        stroke(s, power.path, Theme.accent2, 4)
        if !compared { stroke(s, force.path, Theme.accent, 4) }
        if let last = points.last {
            s.circle(a.sx(last.rpm / scales.axisRpm), a.sy(last.torqueNm / scales.torqueMax), 6, Theme.text.color)
            if !compared { s.circle(b.sx(last.speedKmh / scales.speedMax), b.sy(last.forceN / 1000 / scales.forceMax), 6, Theme.text.color) }
        }
        marks(s, a, run.shifts.map { $0.rpm / scales.axisRpm }, Theme.text)
        if compared { return }
        marks(s, b, run.shifts.map { $0.speedKmh / scales.speedMax }, Theme.text)
        if run.finished { marks(s, b, game.rows.map { $0.bestSpeedKmh / scales.speedMax }, Theme.stateEdge) }
    }

    private func solid(_ s: Sketch, _ curve: [(rpm: Double, torque: Double, power: Double)], _ torqueColor: UIColor, _ power: UIColor, _ width: CGFloat) {
        let a = DynoChart.engine
        let scales = game.scales
        stroke(s, Path { $0.addLines(curve.map { s.point(a.sx($0.rpm / scales.axisRpm), a.sy($0.torque / scales.torqueMax)) }) }, torqueColor, width)
        stroke(s, Path { $0.addLines(curve.map { s.point(a.sx($0.rpm / scales.axisRpm), a.sy($0.power / scales.powerMax)) }) }, power, width)
    }

    private static func compareTop(_ i: Int) -> CGFloat { DynoChart.panelY + DynoChart.panelH - 60 - CGFloat(i) * compareRow }

    private func compareMarks(_ s: Sketch) {
        guard let compare = game.compare else { return }
        let right = DynoChart.traction.panelX + DynoChart.panelW - 24
        for (i, line) in compare.lines.enumerated() {
            s.trendMark(line.trend, right - Measure.width(line.value) - 18, DynoView.compareTop(i) - 9, 7)
        }
    }

    private func axes(_ s: Sketch) {
        let a = DynoChart.engine
        let b = DynoChart.traction
        let scales = game.scales
        let words = game.words
        let titleTop = DynoChart.panelY + DynoChart.panelH - 12
        label(s, texts.get("grand_gear_dyno_chart_engine"), a.panelX + 20, titleTop, .leading, Theme.muted, bold: true)
        let compared = scales.compared
        if !compared {
            label(s, texts.get("grand_gear_dyno_chart_traction"), b.panelX + 20, titleTop, .leading, Theme.muted, bold: true)
            label(s, texts.get("grand_gear_dyno_unit_kn"), b.panelX + 16, DynoView.unitTop, .leading, Theme.accent)
        }
        label(s, texts.get("grand_gear_dyno_unit_nm"), a.panelX + 16, DynoView.unitTop, .leading, Theme.accent)
        label(s, texts.get("grand_gear_dyno_unit_kw"), a.panelX + DynoChart.panelW - 16, DynoView.unitTop, .trailing, Theme.accent2)
        let torque = DynoScales.ticks(scales.torqueMax)
        let power = DynoScales.ticks(scales.powerMax)
        let force = DynoScales.ticks(scales.forceMax)
        let speed = DynoScales.ticks(scales.speedMax)
        for line in 0...DynoScales.gridLines {
            let part = CGFloat(line) / CGFloat(DynoScales.gridLines)
            let top = a.y + a.h * part + 9
            label(s, words.whole(torque[line]), a.x - 8, top, .trailing, Theme.accent)
            label(s, words.whole(power[line]), a.x + a.w + 8, top, .leading, Theme.accent2)
            if compared { continue }
            label(s, words.whole(force[line]), b.x - 8, top, .trailing, Theme.muted)
            label(s, words.whole(speed[line]), b.x + b.w * part, b.y - 6, .center, Theme.muted)
        }
        for tick in 0...scales.rpmTicks {
            label(s, String(tick), a.sx(Double(tick) * 1000 / scales.axisRpm), a.y - 6, .center, Theme.muted)
        }
        label(s, texts.get("grand_gear_dyno_axis_krpm"), a.x, a.y - 34, .leading, Theme.muted)
        if !compared { label(s, texts.get("grand_gear_dyno_unit_kmh"), b.x + b.w / 2, b.y - 34, .center, Theme.muted) }
    }

    private func draw(_ s: Sketch) {
        for chart in [DynoChart.engine, DynoChart.traction] {
            s.rect(chart.panelX - 2, DynoChart.panelY - 2, DynoChart.panelW + 4, DynoChart.panelH + 4, Theme.shade2.color, radius: 20)
            s.rect(chart.panelX, DynoChart.panelY, DynoChart.panelW, DynoChart.panelH, Theme.panel.color, radius: 18)
            if chart.panelX == DynoChart.engine.panelX || !game.scales.compared { grid(s, chart) }
        }
        curves(s)
        axes(s)
        s.rect(38, 198, 1204, 74, Theme.shade2.color, radius: 16)
        s.rect(40, 200, 1200, 70, Theme.panel.color, radius: 14)
    }

    private func put(
        _ string: String, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ alignment: Alignment, _ color: UIColor, bold: Bool = false, id: String, k: CGFloat
    ) -> some View {
        let size = bold ? FontSize.ui : FontSize.small
        return gameText(string, bold ? FontName.bold : FontName.regular, size, color, k: k)
            .accessibilityIdentifier(id)
            .at(x, top - size * (DynoView.capPart + 0.6), w, size * 1.2, k: k, alignment: alignment)
    }

    @ViewBuilder private func readouts(_ k: CGFloat) -> some View {
        let values = game.readouts
        ForEach(0..<values.count, id: \.self) { index in
            put(texts.get(DynoView.readKeys[index]), DynoView.readX[index], 266, 195, .leading, Theme.muted, id: "\(DynoView.readIds[index])Label", k: k)
            put(values[index], DynoView.readX[index], 238, 195, .leading, Theme.text, bold: true, id: DynoView.readIds[index], k: k)
        }
        if game.onLimiter {
            ZStack {
                RoundedRectangle(cornerRadius: 12 * k).fill(Theme.stateEdge.color)
                gameText(texts.get("grand_gear_dyno_limiter"), FontName.regular, FontSize.small, Theme.bg, k: k)
                    .accessibilityIdentifier("dynoLimiter")
            }
            .at(1070, 210, 150, 50, k: k)
        }
    }

    @ViewBuilder private func keys(_ k: CGFloat) -> some View {
        let up = texts.get("grand_gear_dyno_button_up")
        let upOn = game.upEnabled
        ZStack {
            RoundedRectangle(cornerRadius: 16 * k).fill(Theme.shade2.color)
            RoundedRectangle(cornerRadius: 13 * k).fill((upOn ? Theme.track : Theme.panel).color).padding(3 * k)
            gameText(up, FontName.bold, FontSize.ui, upOn ? Theme.text : Theme.muted, k: k)
        }
        .pressable(id: "dynoUp", label: up, silent: true, action: game.up)
        .disabled(!upOn)
        .at(40, 30, 260, 150, k: k)

        let auto = texts.get("grand_gear_dyno_button_auto")
        let autoOn = game.run.auto
        let state = texts.get(autoOn ? "grand_gear_dyno_button_on" : "grand_gear_dyno_button_off")
        ZStack {
            RoundedRectangle(cornerRadius: 18 * k).fill((autoOn ? Theme.accent : Theme.shade2).color)
            RoundedRectangle(cornerRadius: 15 * k).fill((autoOn ? Theme.accent : Theme.track).color).padding(3 * k)
            VStack(spacing: 4 * k) {
                gameText(auto, FontName.bold, FontSize.ui, autoOn ? Theme.bg : Theme.text, k: k)
                gameText(state, FontName.regular, FontSize.small, autoOn ? Theme.bg : Theme.muted, k: k)
            }
        }
        .pressable(id: "dynoAuto", label: "\(auto) \(state)", selected: autoOn, action: game.toggleAuto)
        .at(320, 30, 190, 150, k: k)

        let gas = texts.get("grand_gear_dyno_button_gas")
        ZStack {
            RoundedRectangle(cornerRadius: 18 * k).fill((game.gasHeld ? Theme.accent2 : Theme.accent).color)
            gameText(gas, FontName.bold, FontSize.title, Theme.bg, k: k)
        }
        .modifier(OnPress { game.gas($0) })
        .accessibilityElement()
        .accessibilityLabel(gas)
        .accessibilityAddTraits(game.gasHeld ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("dynoGas")
        .coachTarget("dynoGas")
        .at(820, 30, 420, 150, k: k)

        let status = game.status
        put(status.line, 515, 128, 300, .center, Theme.text, bold: true, id: "dynoStatus", k: k)
        if !status.hint.isEmpty {
            put(status.hint, 515, 88, 300, .center, Theme.muted, id: "dynoHint", k: k)
        }
    }

    @ViewBuilder private func board(_ k: CGFloat) -> some View {
        Canvas { ctx, size in
            draw(Sketch(ctx: ctx, u: size.height / Board.h, mid: CGPoint(x: 0, y: size.height)))
        }
        .at(0, 0, Board.w, Board.h, k: k)
        let back = texts.get("grand_gear_common_button_back")
        Plate(label: back, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .pressable(id: "dynoBack", label: back, action: leave)
            .at(30, 636, 200, 60, k: k)
        put(texts.format("grand_gear_dyno_title", game.car.name), 340, 690, 600, .center, Theme.text, bold: true, id: "dynoTitle", k: k)
        if game.peakTorque.value > 0 {
            let a = DynoChart.engine
            put(game.words.chartTorque(game.peakTorque), a.x, DynoView.unitTop, 300, .leading, Theme.accent, id: "dynoPeakTorque", k: k)
            put(game.words.chartPower(game.peakPower), a.x + a.w - 340, DynoView.unitTop - 28, 340, .trailing, Theme.accent2, id: "dynoPeakPower", k: k)
        }
        if game.scales.factoryShown {
            let a = DynoChart.engine
            put(texts.get("grand_gear_dyno_legend_factory"), a.x + a.w - 380, a.y - 34, 380, .trailing, Theme.muted, id: "dynoFactory", k: k)
        }
        stockNotes(k)
        if let compare = game.compare { comparePanel(compare, k) }
        readouts(k)
        keys(k)
        if let problem = game.problem {
            put(problem, 950, 680, 310, .trailing, Theme.text, id: "problem", k: k)
        }
    }

    @ViewBuilder private func stockNotes(_ k: CGFloat) -> some View {
        let a = DynoChart.engine
        let scales = game.scales
        if scales.stockShown {
            put(texts.get("grand_gear_dyno_legend_stock"), a.panelX + DynoChart.panelW - 320, DynoChart.panelY + DynoChart.panelH - 14, 300, .trailing, Theme.text, id: "dynoStock", k: k)
        }
        let redline = game.car.engine.redlineRpm
        let note = game.words.redline(redline, moved: scales.redlineMove)
        if !note.isEmpty {
            put(note, a.sx(Swift.min(redline, scales.redlineFrom) / scales.axisRpm) - 312, a.y + 30, 300, .trailing, Theme.muted, id: "dynoRedline", k: k)
        }
    }

    @ViewBuilder private func comparePanel(_ compare: DynoCompare, _ k: CGFloat) -> some View {
        let a = DynoChart.engine
        let b = DynoChart.traction
        let left = b.panelX + 24
        let right = b.panelX + DynoChart.panelW - 24
        let top = DynoChart.panelY + DynoChart.panelH
        put(texts.get("grand_gear_compare_title"), left, top - 12, DynoChart.panelW - 48, .leading, Theme.accent2, bold: true, id: "dynoCompareTitle", k: k)
        ForEach(Array(compare.lines.enumerated()), id: \.offset) { i, line in
            put(line.label, left, DynoView.compareTop(i), 260, .leading, Theme.muted, id: "dynoCompareLabel\(i)", k: k)
            put(line.value, right - 260, DynoView.compareTop(i), 260, .trailing, line.trend.color, id: "dynoCompare\(i)", k: k)
        }
        let same = game.sameCurve
        put(
            texts.get(same ? "grand_gear_compare_same_curve" : "grand_gear_compare_legend_before"), a.panelX + 250, top - 14, DynoChart.panelW - 270, .trailing,
            same ? Theme.accent2 : Theme.tierCommon, id: "dynoCompareLegend", k: k
        )
        if !game.started {
            let plainLabel = texts.get("grand_gear_compare_plain_view")
            Plate(label: plainLabel, primary: false, fontName: FontName.regular, fontSize: FontSize.small, k: k)
                .pressable(id: "dynoPlain", label: plainLabel, action: plain)
                .at(Board.w - 320, 644, 280, 56, k: k)
            let doneLabel = texts.get("grand_gear_balance_result_button")
            Plate(label: doneLabel, primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .pressable(id: "dynoCompareDone", label: doneLabel, action: leave)
                .at(right - 220, DynoChart.panelY + 16, 220, 52, k: k)
        }
    }

    @ViewBuilder private func result(_ k: CGFloat) -> some View {
        let words = game.words
        RoundedRectangle(cornerRadius: 24 * k).fill(Theme.shade2.color).at(288, 138, 704, 444, k: k)
        RoundedRectangle(cornerRadius: 22 * k).fill(Theme.panel.color).at(290, 140, 700, 440, k: k)
        Theme.track.color.at(320, 434, 640, 2, k: k)
        put(
            texts.get(game.run.aborted ? "grand_gear_dyno_result_aborted" : "grand_gear_dyno_result_title"),
            290, 566, 700, .center, Theme.text, bold: true, id: "dynoResultTitle", k: k
        )
        put(texts.get("grand_gear_dyno_result_peak_torque"), 330, 516, 200, .leading, Theme.muted, id: "dynoResultTorqueLabel", k: k)
        put(words.resultTorque(game.peakTorque), 530, 516, 420, .trailing, Theme.accent, id: "dynoResultTorque", k: k)
        put(texts.get("grand_gear_dyno_result_peak_power"), 330, 482, 200, .leading, Theme.muted, id: "dynoResultPowerLabel", k: k)
        put(words.resultPower(game.peakPower), 530, 482, 420, .trailing, Theme.accent2, id: "dynoResultPower", k: k)
        put(texts.get("grand_gear_dyno_result_head_shift"), 330, 424, 190, .leading, Theme.muted, id: "dynoHeadShift", k: k)
        put(texts.get("grand_gear_dyno_result_head_yours"), 520, 424, 80, .trailing, Theme.muted, id: "dynoHeadYours", k: k)
        put(texts.get("grand_gear_dyno_result_head_best"), 610, 424, 250, .trailing, Theme.muted, id: "dynoHeadBest", k: k)
        put(texts.get("grand_gear_dyno_result_head_diff"), 868, 424, 82, .trailing, Theme.muted, id: "dynoHeadDiff", k: k)
        ForEach(Array(game.rows.enumerated()), id: \.offset) { index, row in
            let top = 392 - CGFloat(index) * 28
            put(row.shift, 330, top, 190, .leading, Theme.text, id: "dynoShift\(index)", k: k)
            put(row.yours, 520, top, 80, .trailing, Theme.text, id: "dynoYours\(index)", k: k)
            put(row.best, 610, top, 250, .trailing, Theme.stateEdge, id: "dynoBest\(index)", k: k)
            put(row.diff, 868, top, 82, .trailing, row.close ? Theme.accent : Theme.muted, id: "dynoDiff\(index)", k: k)
        }
        let ray = game.rayText
        put(ray.isEmpty ? texts.get("grand_gear_dyno_result_note") : ray, 310, 224, 660, .center, ray.isEmpty ? Theme.muted : Theme.accent, id: "dynoNote", k: k)
        let again = texts.get("grand_gear_dyno_button_again")
        Plate(label: again, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .pressable(id: "dynoAgain", label: again, action: game.again)
            .at(330, 150, 290, 46, k: k)
        let close = texts.get("grand_gear_common_button_back")
        Plate(label: close, primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .pressable(id: "dynoClose", label: close, action: leave)
            .at(660, 150, 290, 46, k: k)
    }

    var body: some View {
        TimelineView(.animation(paused: game.paused || game.still)) { frame in
            BoardScreen(covered: game.run.finished, content: board, cover: result)
                .onChange(of: frame.date) { game.frame($0) }
        }
        .coachPoint(game.point, texts: texts, skip: skip)
        .onChange(of: scenePhase) { game.setActive($0 == .active) }
        .defersSystemGestures(on: .bottom)
    }
}
