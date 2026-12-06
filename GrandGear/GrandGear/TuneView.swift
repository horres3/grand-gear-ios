import GrandGearSim
import SwiftUI

struct TuneView: View {
    private static let stand = Plot(40, 300, 800, 320, left: 70, right: 20, bottom: 40, top: 70)
    private static let sensor = Plot(40, 150, 800, 130, left: 70, right: 20, bottom: 14, top: 34)
    private static let tuneChart = Plot(40, 480, 1200, 148, left: 70, right: 70, bottom: 34, top: 38)
    private static let checkChart = Plot(40, 150, 1200, 470, left: 70, right: 70, bottom: 40, top: 54)
    private static let curveW: CGFloat = 4

    @ObservedObject var game: TuneGame
    let leave: (EcuMaps?) -> Void
    @Environment(\.scenePhase) private var scenePhase

    private var texts: Texts { game.texts }

    private func columnX(_ zone: Int) -> CGFloat { 40 + CGFloat(zone) * 410 }

    private func panel(_ s: Sketch, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, edge: UIColor = Theme.shade2) {
        s.rect(x - 2, y - 2, w + 4, h + 4, edge.color, radius: 20)
        s.rect(x, y, w, h, Theme.panel.color, radius: 18)
    }

    private func panel(_ s: Sketch, _ plot: Plot, edge: UIColor = Theme.shade2) {
        panel(s, plot.panelX, plot.panelY, plot.panelW, plot.panelH, edge: edge)
    }

    private func stroke(_ s: Sketch, _ path: Path, _ color: UIColor, _ width: CGFloat) {
        s.ctx.stroke(path, with: .color(color.color), lineWidth: width * s.u)
    }

    private func grid(_ s: Sketch, _ plot: Plot) {
        for line in 1...TuneScales.gridLines {
            s.rect(plot.x, plot.y + plot.h * CGFloat(line) / CGFloat(TuneScales.gridLines) - 1, plot.w, 2, Theme.track.color)
        }
        s.rect(plot.x, plot.y - 1, plot.w, 3, Theme.shade2.color)
        s.rect(plot.x - 1, plot.y, 3, plot.h, Theme.shade2.color)
    }

    private func bands(_ s: Sketch, _ plot: Plot, knock: Bool) {
        let scales = game.scales
        for zone in scales.zones.indices {
            let x0 = plot.sx(scales.zones[zone].lowerBound / scales.redline)
            let x1 = plot.sx(scales.zones[zone].upperBound / scales.redline)
            s.rect(x0, plot.y, x1 - x0, plot.h, Theme.track.color)
            if knock && game.knock(zone) { s.rect(x0, plot.y, x1 - x0, plot.h, Theme.riskBand.color) }
        }
    }

    private func factory(_ s: Sketch, _ plot: Plot, torque: UIColor, power: UIColor) {
        let scales = game.scales
        var torquePath = Path()
        var powerPath = Path()
        for index in stride(from: 1, to: scales.factory.count, by: 2) {
            let a = scales.factory[index - 1]
            let b = scales.factory[index]
            torquePath.move(to: s.point(plot.sx(a.rpm / scales.redline), plot.sy(a.torque / scales.torqueMax)))
            torquePath.addLine(to: s.point(plot.sx(b.rpm / scales.redline), plot.sy(b.torque / scales.torqueMax)))
            powerPath.move(to: s.point(plot.sx(a.rpm / scales.redline), plot.sy(a.power / scales.powerMax)))
            powerPath.addLine(to: s.point(plot.sx(b.rpm / scales.redline), plot.sy(b.power / scales.powerMax)))
        }
        stroke(s, torquePath, torque, 3)
        stroke(s, powerPath, power, 3)
    }

    private func pull(_ s: Sketch, _ plot: Plot, _ points: [DynoPoint], power: Bool) {
        let scales = game.scales
        var torquePath = Path()
        var powerPath = Path()
        var open = false
        for (a, b) in zip(points, points.dropFirst()) {
            guard b.rpm >= a.rpm else {
                open = false
                continue
            }
            let x0 = plot.sx(a.rpm / scales.redline)
            let x1 = plot.sx(b.rpm / scales.redline)
            if !open {
                torquePath.move(to: s.point(x0, plot.sy(a.torqueNm / scales.torqueMax)))
                powerPath.move(to: s.point(x0, plot.sy(a.powerKw / scales.powerMax)))
            }
            torquePath.addLine(to: s.point(x1, plot.sy(b.torqueNm / scales.torqueMax)))
            powerPath.addLine(to: s.point(x1, plot.sy(b.powerKw / scales.powerMax)))
            open = true
        }
        stroke(s, torquePath, Theme.accent, TuneView.curveW)
        if power { stroke(s, powerPath, Theme.accent2, TuneView.curveW) }
        if let last = points.last {
            s.circle(plot.sx(last.rpm / scales.redline), plot.sy(last.torqueNm / scales.torqueMax), 6, Theme.text.color)
        }
    }

    private func axes(_ s: Sketch, _ plot: Plot, power: Bool, every: Int = 1) {
        let scales = game.scales
        let torque = game.tickTexts(scales.torqueMax)
        let powers = game.tickTexts(scales.powerMax)
        for line in stride(from: 0, through: TuneScales.gridLines, by: every) {
            let top = plot.y + plot.h * CGFloat(line) / CGFloat(TuneScales.gridLines) + 9
            s.label(torque[line], plot.x - 8, top, .trailing, Theme.accent)
            if power { s.label(powers[line], plot.x + plot.w + 8, top, .leading, Theme.accent2) }
        }
        for tick in 0...scales.rpmTicks {
            s.label(String(tick), plot.sx(Double(tick) * 1000 / scales.redline), plot.y - 6, .center, Theme.muted)
        }
    }

    private func units(_ s: Sketch, _ plot: Plot, drop: CGFloat) {
        let top = plot.panelY + plot.panelH - drop
        s.label(texts.get("grand_gear_dyno_unit_nm"), plot.panelX + plot.panelW - 90, top, .trailing, Theme.accent)
        s.label(texts.get("grand_gear_dyno_unit_kw"), plot.panelX + plot.panelW - 16, top, .trailing, Theme.accent2)
    }

    private func drawScene(_ s: Sketch) {
        let stand = TuneView.stand
        let sensor = TuneView.sensor
        let probe = game.probe
        let redline = game.scales.redline
        if game.knocking { s.rect(stand.panelX - 4, stand.panelY - 4, stand.panelW + 8, stand.panelH + 8, Theme.stateRisk.color, radius: 22) }
        panel(s, stand, edge: game.knocking ? Theme.stateRisk : Theme.shade2)
        grid(s, stand)
        pull(s, stand, probe.points, power: false)
        axes(s, stand, power: false, every: 2)
        if game.knocking { s.star(640, 578, 22, Theme.stateRisk.color) }

        panel(s, sensor)
        s.rect(sensor.x, sensor.y - 1, sensor.w, 3, Theme.shade2.color)
        for sample in probe.sensor where sample.noise > 0.0 {
            s.rect(sensor.sx(sample.rpm / redline) - 1.5, sensor.y, 3, sensor.h * CGFloat(0.2 + 0.8 * sample.noise.squareRoot()), Theme.stateRisk.color)
        }
        if probe.rollbackStep != nil {
            var mark = Path()
            mark.move(to: s.point(sensor.sx(probe.rollbackRpm / redline), sensor.y))
            mark.addLine(to: s.point(sensor.sx(probe.rollbackRpm / redline), sensor.y + sensor.h))
            s.ctx.stroke(mark, with: .color(Theme.text.color), style: StrokeStyle(lineWidth: 3 * s.u, dash: [8 * s.u, 6 * s.u]))
        }

        panel(s, 870, 200, 370, 420)
        if game.knocking { s.star(912, 298, 22, Theme.stateRisk.color) }
    }

    private func drawTune(_ s: Sketch) {
        let chart = TuneView.tuneChart
        panel(s, chart)
        bands(s, chart, knock: false)
        grid(s, chart)
        factory(s, chart, torque: Theme.accent, power: Theme.accent2)
        units(s, chart, drop: 2)
        axes(s, chart, power: true, every: 2)
        for zone in 0..<3 {
            s.label(String(zone + 1), chart.sx(game.scales.zoneMid(zone)), chart.y + chart.h - 4, .center, Theme.muted)
            panel(s, columnX(zone), 124, 380, 346)
        }
    }

    private func drawCheck(_ s: Sketch) {
        let chart = TuneView.checkChart
        panel(s, chart)
        bands(s, chart, knock: game.checked)
        grid(s, chart)
        factory(s, chart, torque: Theme.muted, power: Theme.muted)
        pull(s, chart, game.run?.points ?? [], power: true)
        if game.checked {
            for zone in 0..<3 where game.knock(zone) {
                s.star(chart.sx(game.scales.zoneMid(zone)), chart.y + chart.h - 24, 16, Theme.stateRisk.color)
            }
        }
        units(s, chart, drop: 16)
        axes(s, chart, power: true)
        s.label(texts.get("grand_gear_dyno_legend_factory"), chart.x + chart.w, chart.y - 34, .trailing, Theme.muted)
        s.label(texts.get("grand_gear_tune_legend_new"), chart.x, chart.y - 34, .leading, Theme.accent)
    }

    private func draw(_ s: Sketch) {
        switch game.phase {
        case .intro: panel(s, 140, 100, 1000, 540)
        case .probe, .probeDone, .fail: drawScene(s)
        case .tune: drawTune(s)
        case .check: drawCheck(s)
        }
    }

    private func key(_ textKey: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, primary: Bool = false, size: CGFloat = FontSize.ui, id: String, k: CGFloat, action: @escaping () -> Void) -> some View {
        let label = texts.get(textKey)
        return Plate(label: label, primary: primary, fontName: FontName.bold, fontSize: size, k: k)
            .pressable(id: id, label: label, selected: primary, action: action)
            .at(x, y, w, h, k: k)
    }

    private func paragraph(_ string: String, _ color: UIColor, id: String, k: CGFloat) -> some View {
        Text(string)
            .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
            .foregroundColor(color.color)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(id)
    }

    @ViewBuilder private func intro(_ k: CGFloat) -> some View {
        let card = game.cardTexts
        boardText(game.counter, 180, 620, 300, .leading, Theme.muted, id: "tuneCard", k: k)
        boardText(card.title, 200, 590, 880, .leading, Theme.text, size: FontSize.title, id: "tuneIntroTitle", k: k)
        VStack(alignment: .leading, spacing: 24 * k) {
            paragraph(card.first, Theme.text, id: "tuneIntroFirst", k: k)
            paragraph(card.second, Theme.muted, id: "tuneIntroSecond", k: k)
        }
        .at(200, 200, 880, 310, k: k, alignment: .topLeading)
        key("grand_gear_tune_intro_skip", 180, 120, 260, 64, id: "tuneSkip", k: k, action: game.start)
        if game.card < TuneGame.cards - 1 {
            key("grand_gear_tune_intro_next", 840, 120, 260, 64, primary: true, id: "tuneNext", k: k, action: game.next)
        } else {
            key("grand_gear_tune_intro_start", 660, 120, 440, 64, primary: true, id: "tuneStart", k: k, action: game.start)
        }
    }

    @ViewBuilder private func scene(_ k: CGFloat) -> some View {
        let knock = texts.get("grand_gear_tune_knock")
        boardText(texts.get("grand_gear_tune_probe_title"), 60, 608, 500, .leading, Theme.muted, size: FontSize.ui, id: "tuneProbeTitle", k: k)
        boardText(texts.get("grand_gear_tune_sensor"), 60, 270, 500, .leading, Theme.muted, id: "tuneSensor", k: k)
        boardText(texts.get("grand_gear_dyno_read_rpm"), 890, 596, 330, .leading, Theme.muted, id: "tuneRpmLabel", k: k)
        boardText(game.rpmText, 890, 562, 330, .leading, Theme.text, size: FontSize.ui, id: "tuneRpm", k: k)
        boardText(texts.get("grand_gear_tune_read_ign"), 890, 480, 330, .leading, Theme.muted, id: "tuneIgnLabel", k: k)
        boardText(game.liveIgnition, 890, 446, 330, .leading, Theme.accent2, size: FontSize.ui, id: "tuneIgn", k: k)
        if game.knocking {
            boardText(knock, 674, 596, 160, .leading, Theme.stateRisk, size: FontSize.ui, id: "tuneKnock", k: k)
            boardText(knock, 946, 310, 280, .leading, Theme.stateRisk, id: "tuneKnockSide", k: k)
        }
        if game.phase == .probeDone {
            let lines = game.probeLines
            boardText(lines[0], 40, 118, 800, .leading, lines.count == 1 ? Theme.accent2 : Theme.text, id: "tunePress", k: k)
            if lines.count > 1 { boardText(lines[1], 40, 86, 800, .leading, Theme.accent2, id: "tunePressNote", k: k) }
            boardText(texts.get("grand_gear_tune_probe_note"), 40, 54, 800, .leading, Theme.muted, id: "tuneProbeNote", k: k)
            key("grand_gear_tune_probe_next", 870, 30, 370, 150, primary: true, id: "tuneToTune", k: k, action: game.toTune)
        } else {
            boardText(texts.get("grand_gear_tune_probe_quiet"), 40, 118, 800, .leading, Theme.muted, id: "tuneHint", k: k)
            key("grand_gear_tune_rollback", 870, 30, 370, 150, primary: true, size: FontSize.title, id: "tuneRollback", k: k, action: game.rollback)
        }
    }

    private func stepper(_ zone: Int, fuel: Bool, up: Bool, k: CGFloat) -> some View {
        let sign = up ? "+" : "-"
        let name = texts.get(fuel ? "grand_gear_tune_fuel" : "grand_gear_tune_ign")
        return Plate(label: sign, primary: false, fontName: FontName.bold, fontSize: FontSize.title, k: k)
            .modifier(OnPress { game.hold($0 ? TuneGame.Step(zone: zone, fuel: fuel, up: up) : nil) })
            .accessibilityElement()
            .accessibilityLabel("\(game.zoneName(zone)) \(name) \(sign)")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("tune\(fuel ? "Fuel" : "Ign")\(up ? "Plus" : "Minus")\(zone)")
            .at(columnX(zone) + (up ? 280 : 20), fuel ? 306 : 130, 80, 62, k: k)
    }

    @ViewBuilder private func tune(_ k: CGFloat) -> some View {
        ForEach(0..<3, id: \.self) { zone in
            let x = columnX(zone)
            boardText(game.zoneName(zone), x + 20, 464, 340, .leading, Theme.text, size: FontSize.ui, id: "tuneZone\(zone)", k: k)
            boardText(texts.get("grand_gear_tune_fuel"), x + 20, 424, 340, .leading, Theme.muted, id: "tuneFuelLabel\(zone)", k: k)
            boardText(game.fuelText(zone), x + 100, 349, 180, .center, Theme.accent, size: FontSize.ui, id: "tuneFuel\(zone)", k: k)
            boardText(texts.get("grand_gear_tune_ign"), x + 20, 296, 340, .leading, Theme.muted, id: "tuneIgnLabel\(zone)", k: k)
            boardText(game.ignitionText(zone), x + 100, 173, 180, .center, Theme.accent2, size: FontSize.ui, id: "tuneIgn\(zone)", k: k)
            stepper(zone, fuel: true, up: false, k: k)
            stepper(zone, fuel: true, up: true, k: k)
            stepper(zone, fuel: false, up: false, k: k)
            stepper(zone, fuel: false, up: true, k: k)
        }
        boardText(texts.get("grand_gear_tune_tune_hint"), 330, 96, 470, .leading, Theme.muted, id: "tuneTuneHint", k: k)
        boardText(texts.get("grand_gear_tune_runs_left"), 330, 60, 470, .leading, Theme.muted, id: "tuneRunsLeft", k: k)
        key("grand_gear_tune_reset", 40, 20, 260, 80, id: "tuneReset", k: k, action: game.reset)
        key("grand_gear_tune_run2", 820, 20, 420, 90, primary: true, id: "tuneRun2", k: k, action: game.check)
    }

    @ViewBuilder private func check(_ k: CGFloat) -> some View {
        let chart = TuneView.checkChart
        boardText(texts.get("grand_gear_tune_check_title"), 60, 610, 500, .leading, Theme.muted, size: FontSize.ui, id: "tuneCheckTitle", k: k)
        boardText(texts.get("grand_gear_tune_check_run"), 240, 118, 800, .center, Theme.text, size: FontSize.ui, id: "tuneCheckRun", k: k)
        if game.checked {
            ForEach(0..<3, id: \.self) { zone in
                if game.knock(zone) {
                    boardText(
                        texts.get("grand_gear_tune_knock"), chart.sx(game.scales.zoneMid(zone)) - 120, chart.y + chart.h - 46, 240, .center,
                        Theme.stateRisk, id: "tuneCheckKnock\(zone)", k: k
                    )
                }
            }
        }
    }

    @ViewBuilder private func board(_ k: CGFloat) -> some View {
        Canvas { ctx, size in
            draw(Sketch(ctx: ctx, u: size.height / Board.h, mid: CGPoint(x: 0, y: size.height)))
        }
        .at(0, 0, Board.w, Board.h, k: k)
        boardText(texts.get("grand_gear_tune_title"), 240, 700, 800, .center, Theme.text, size: FontSize.title, id: "tuneTitle", k: k)
        if game.backShown {
            key("grand_gear_common_button_back", 30, 636, 200, 60, id: "tuneBack", k: k, action: game.back)
        }
        switch game.phase {
        case .intro: intro(k)
        case .probe, .probeDone, .fail: scene(k)
        case .tune: tune(k)
        case .check: check(k)
        }
        if let problem = game.problem {
            boardText(problem, 950, 680, 310, .trailing, Theme.text, id: "problem", k: k)
        }
    }

    private func sheet(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, edge: UIColor = Theme.shade2, k: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24 * k).fill(edge.color)
            RoundedRectangle(cornerRadius: 22 * k).fill(Theme.panel.color).padding(2 * k)
        }
        .at(x - 2, y - 2, w + 4, h + 4, k: k)
    }

    @ViewBuilder private func frozen(_ k: CGFloat) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .modifier(OnPress { if $0 { game.touch() } })
            .accessibilityElement()
            .accessibilityLabel(texts.get("grand_gear_tune_paused"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("tuneResume")
            .at(-640, 0, Board.w + 1280, Board.h, k: k)
        boardText(texts.get("grand_gear_tune_paused"), 240, 300, 800, .center, Theme.accent2, size: FontSize.ui, id: "tunePaused", k: k)
            .allowsHitTesting(false)
    }

    @ViewBuilder private func leaving(_ k: CGFloat) -> some View {
        sheet(300, 230, 680, 260, k: k)
        boardText(texts.get("grand_gear_tune_leave_title"), 300, 454, 680, .center, Theme.text, size: FontSize.ui, id: "tuneLeaveTitle", k: k)
        boardText(texts.get("grand_gear_tune_leave_text"), 340, 390, 600, .leading, Theme.muted, id: "tuneLeaveText", k: k)
        key("grand_gear_tune_leave_stay", 340, 260, 290, 64, primary: true, id: "tuneStay", k: k, action: game.stay)
        key("grand_gear_tune_leave_go", 650, 260, 290, 64, id: "tuneGo", k: k) { leave(nil) }
    }

    @ViewBuilder private func failed(_ k: CGFloat) -> some View {
        sheet(300, 170, 680, 380, edge: Theme.stateRisk, k: k)
        KnockStar().at(500 - 26, 480 - 26, 52, 52, k: k)
        boardText(texts.get("grand_gear_tune_fail_title"), 540, 520, 420, .leading, Theme.stateRisk, size: FontSize.title, id: "tuneFailTitle", k: k)
        boardText(texts.get("grand_gear_tune_fail_text_1"), 320, 430, 640, .center, Theme.text, id: "tuneFailText1", k: k)
        boardText(texts.get("grand_gear_tune_fail_text_2"), 320, 390, 640, .center, Theme.muted, id: "tuneFailText2", k: k)
        key("grand_gear_tune_fail_button", 440, 190, 400, 72, primary: true, id: "tuneFailExit", k: k) { leave(nil) }
    }

    @ViewBuilder private func result(_ k: CGFloat) -> some View {
        let rows = game.resultRows
        let rating = game.result?.rating ?? .weak
        sheet(260, 70, 760, 540, k: k)
        Theme.track.color.at(290, 400, 700, 2, k: k)
        boardText(texts.get("grand_gear_tune_result_title"), 260, 590, 760, .center, Theme.text, size: FontSize.ui, id: "tuneResultTitle", k: k)
        boardText(texts.get("grand_gear_dyno_result_peak_torque"), 300, 538, 250, .leading, Theme.muted, id: "tuneResultTorqueLabel", k: k)
        boardText(rows.torque, 550, 538, 430, .trailing, Theme.accent, id: "tuneResultTorque", k: k)
        boardText(texts.get("grand_gear_dyno_result_peak_power"), 300, 504, 250, .leading, Theme.muted, id: "tuneResultPowerLabel", k: k)
        boardText(rows.power, 550, 504, 430, .trailing, Theme.accent2, id: "tuneResultPower", k: k)
        boardText(texts.get("grand_gear_tune_result_gain"), 300, 470, 250, .leading, Theme.muted, id: "tuneResultGainLabel", k: k)
        boardText(rows.gain, 550, 470, 430, .trailing, (game.result?.gain ?? 0) > 0 ? Theme.accent : Theme.muted, id: "tuneResultGain", k: k)
        boardText(texts.get("grand_gear_tune_result_rating"), 300, 436, 250, .leading, Theme.muted, id: "tuneResultRatingLabel", k: k)
        boardText(
            rows.rating, 550, 440, 430, .trailing, rating >= .good ? Theme.accent : rating == .normal ? Theme.accent2 : Theme.muted,
            size: FontSize.ui, id: "tuneResultRating", k: k
        )
        ForEach(0..<3, id: \.self) { zone in
            let top = 372 - CGFloat(zone) * 34
            let knock = game.knock(zone)
            boardText(game.zoneName(zone), 300, top, 300, .leading, Theme.text, id: "tuneResultZoneName\(zone)", k: k)
            if knock { KnockStar().at(800 - 11, top - 10 - 11, 22, 22, k: k) }
            boardText(game.marginText(zone), 820, top, 160, .trailing, knock ? Theme.stateRisk : Theme.accent, id: "tuneResultZone\(zone)", k: k)
        }
        if game.result?.knock == true {
            boardText(texts.get("grand_gear_tune_result_warn"), 300, 262, 680, .leading, Theme.stateRisk, id: "tuneResultWarn", k: k)
        }
        key("grand_gear_tune_result_cancel", 300, 90, 330, 64, id: "tuneCancel", k: k) { leave(nil) }
        key("grand_gear_tune_result_flash", 650, 90, 330, 64, primary: true, id: "tuneFlash", k: k) { leave(game.maps()) }
    }

    @ViewBuilder private func cover(_ k: CGFloat) -> some View {
        if game.frozen {
            frozen(k)
        } else if game.leaving {
            leaving(k)
        } else if game.phase == .fail {
            failed(k)
        } else {
            result(k)
        }
    }

    var body: some View {
        TimelineView(.animation(paused: game.paused)) { frame in
            BoardScreen(covered: game.covered, content: board, cover: cover)
                .onChange(of: frame.date) { game.frame($0) }
        }
        .onChange(of: scenePhase) { game.setActive($0 == .active) }
        .defersSystemGestures(on: .bottom)
    }
}
