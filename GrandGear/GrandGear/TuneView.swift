import GrandGearSim
import SwiftUI

struct TuneView: View {
    private static let stand = CGRect(x: 40, y: 300, width: 800, height: 320)
    private static let ground: CGFloat = 372
    private static let carScale: CGFloat = 1.1
    private static let carX = stand.minX + (stand.width - CarArt.length * carScale) / 2
    private static let sensor = Plot(40, 150, 800, 130, left: 70, right: 20, bottom: 14, top: 34)
    private static let tuneChart = Plot(40, 480, 1200, 148, left: 70, right: 70, bottom: 34, top: 38)
    private static let checkChart = Plot(40, 150, 1200, 470, left: 70, right: 70, bottom: 40, top: 54)
    private static let curveW: CGFloat = 4

    @ObservedObject var game: TuneGame
    let art: CarArt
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

    private func cylinder(_ s: Sketch, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, phase: Double, advance: Double, live: Bool = true, knocking: Bool) {
        let piston = live ? CGFloat(TuneVisuals.pistonPos(phase)) : 0
        let flame = live ? CGFloat(TuneVisuals.flame(phase, advance)) : 0
        let spark = live && TuneVisuals.sparkOn(phase, advance)
        let head = h * 0.14
        let pistonH = h * 0.16
        let spaceTop = y + h - head
        let pistonTop = spaceTop - piston * h * 0.5
        let cx = x + w / 2
        s.rect(x - 3, y - 3, w + 6, h + 6, (knocking ? Theme.stateRisk : Theme.shade2).color, radius: 8)
        s.rect(x, y, w, h, Theme.track.color)
        if flame > 0 {
            let space = spaceTop - pistonTop
            s.circle(cx, spaceTop - space / 2, Swift.min(flame * w * 0.45, space / 2), Theme.accent2.color)
        }
        s.rect(cx - 4, y, 8, pistonTop - pistonH - y, Theme.shade2.color)
        s.rect(x + 4, pistonTop - pistonH, w - 8, pistonH, Theme.muted.color)
        s.rect(x + 4, pistonTop - pistonH * 0.3, w - 8, pistonH * 0.3, Theme.text.color)
        s.rect(x, spaceTop, w, head, Theme.panel.color)
        s.rect(cx - 3, spaceTop, 6, head, Theme.muted.color)
        s.circle(cx, spaceTop, spark ? 7 : 4, (spark ? Theme.stateEdge : Theme.shade2).color)
        if knocking {
            let sx = x + w * 0.78
            let sy = spaceTop - (spaceTop - pistonTop) / 2
            for ring in 0..<3 {
                s.ring(sx, sy, 4 + CGFloat(TuneVisuals.shockRing(game.animT, ring, 3)) * w * 0.36, 3, 0, 360, Theme.stateRisk.color)
            }
            s.star(sx, sy, w * 0.14, Theme.stateRisk.color)
        }
    }

    private func gauge(_ s: Sketch, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ width: CGFloat, part: CGFloat, redFrom: CGFloat) {
        let start: CGFloat = 210
        let sweep: CGFloat = -240
        let shown = Swift.min(Swift.max(part, 0), 1)
        s.ring(x, y, r, width, start, sweep, Theme.track.color)
        s.ring(x, y, r, width, start + sweep * redFrom, sweep * (1 - redFrom), Theme.stateRisk.color)
        if shown > 0 { s.ring(x, y, r, width, start, sweep * shown, (shown > redFrom ? Theme.stateRisk : Theme.accent).color) }
        let angle = (start + sweep * shown) * .pi / 180
        s.line(x, y, x + cos(angle) * (r - width), y + sin(angle) * (r - width), 4, Theme.text.color)
        s.circle(x, y, 7, Theme.text.color)
    }

    private func roller(_ s: Sketch, _ x: CGFloat) {
        let y = TuneView.ground - 30
        let angle = CGFloat(game.wheelAngle) * 0.7 * .pi / 180
        s.circle(x, y, 26, Theme.shade2.color)
        s.line(x, y, x + cos(angle) * 22, y + sin(angle) * 22, 3, Theme.muted.color)
    }

    private func drawIntro(_ s: Sketch) {
        panel(s, 140, 100, 1000, 540)
        let turn = game.animT.truncatingRemainder(dividingBy: 2.4) / 2.4
        switch game.card {
        case 0:
            cylinder(s, 250, 215, 170, 280, phase: turn, advance: 4, knocking: false)
        case 1:
            cylinder(s, 250, 215, 170, 280, phase: turn, advance: 4, knocking: turn > 0.1)
        default:
            let pulse: CGFloat = game.animT.truncatingRemainder(dividingBy: 1.2) < 0.6 ? 0 : 4
            s.star(350, 520, 40, Theme.stateRisk.color)
            s.line(350, 470, 350, 415, 5, Theme.stateRisk.color)
            s.polygon([(335, 422), (365, 422), (350, 400)], Theme.stateRisk.color)
            s.rect(220 - pulse, 290 - pulse, 260 + 2 * pulse, 100 + 2 * pulse, Theme.accent.color, radius: 18)
            s.label(texts.get("grand_gear_tune_rollback"), 350, 352, .center, Theme.bg, size: FontSize.ui)
            s.rect(220, 240, 260, 14, Theme.track.color)
            s.rect(220, 240, 260 * CGFloat(turn), 14, Theme.stateRisk.color)
        }
    }

    private func drawScene(_ s: Sketch) {
        let stand = TuneView.stand
        let sensor = TuneView.sensor
        let probe = game.probe
        let redline = game.scales.redline
        let part = CGFloat(game.visualRpm / redline)
        let carX = TuneView.carX
        let ground = TuneView.ground
        let length = CarArt.length * TuneView.carScale
        if game.knocking { s.rect(stand.minX - 4, stand.minY - 4, stand.width + 8, stand.height + 8, Theme.stateRisk.color, radius: 22) }
        panel(s, stand.minX, stand.minY, stand.width, stand.height, edge: game.knocking ? Theme.stateRisk : Theme.shade2)
        s.rect(stand.minX + 30, ground - 62, stand.width - 60, 62, Theme.track.color)
        roller(s, carX + length * 0.2)
        roller(s, carX + length * 0.8)
        s.circle(carX - 10, ground + 36, 5 + 10 * part, Theme.accent2.color)
        s.circle(carX - 8, ground + 36, 2 + 4 * part, Theme.stateEdge.color)
        let origin = s.point(carX, ground)
        s.ctx.withCGContext { cg in
            cg.translateBy(x: origin.x, y: origin.y)
            cg.scaleBy(x: TuneView.carScale * s.u, y: -TuneView.carScale * s.u)
            art.draw(in: cg, wheelAngleDeg: CGFloat(game.wheelAngle))
        }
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

        panel(s, 870, 430, 370, 190)
        gauge(s, 1055, 515, 78, 14, part: part, redFrom: 0.88)
        panel(s, 870, 200, 370, 215)
        cylinder(s, 900, 225, 110, 150, phase: game.cycle, advance: game.advanceDeg, live: game.live, knocking: game.knocking)
        if game.knocking {
            s.star(1052, 298, 22, Theme.stateRisk.color)
            if game.onboarding { s.polygon([(1040, 198), (1070, 198), (1055, 183)], Theme.stateRisk.color) }
        }
    }

    private func drawTune(_ s: Sketch) {
        let chart = TuneView.tuneChart
        panel(s, chart)
        bands(s, chart, knock: false)
        grid(s, chart)
        factory(s, chart, torque: Theme.accent, power: Theme.accent2)
        units(s, chart, drop: 2)
        axes(s, chart, power: true, every: 2)
        let cfg = game.cfg
        func along(_ k: Double) -> CGFloat { 340 * CGFloat(Swift.min(Swift.max((k - cfg.min) / (cfg.max - cfg.min), 0), 1)) }
        let lean = along(cfg.afrAtFactory / cfg.afrLeanAbove)
        let rich = along(cfg.afrAtFactory / cfg.afrRichBelow)
        for zone in 0..<3 {
            let x = columnX(zone)
            s.label(String(zone + 1), chart.sx(game.scales.zoneMid(zone)), chart.y + chart.h - 4, .center, Theme.muted)
            panel(s, x, 124, 380, 346)
            s.rect(x + 20, 378, lean, 12, Theme.shade2.color)
            s.rect(x + 20 + lean, 378, rich - lean, 12, Theme.accent.color)
            s.rect(x + 20 + rich, 378, 340 - rich, 12, Theme.accent2.color)
            s.circle(x + 20 + along(game.fuel[zone]), 384, 10, Theme.text.color)
            cylinder(
                s, x + 155, 196, 70, 64, phase: game.cycle.truncatingRemainder(dividingBy: 1.0),
                advance: (game.ignition[zone] - 1.0) * cfg.degPerUnit, knocking: false
            )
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
        case .intro: drawIntro(s)
        case .countdown, .warmup, .probe, .probeDone, .fail: drawScene(s)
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
        boardText(card.title, 520, 590, 580, .leading, Theme.text, size: FontSize.title, id: "tuneIntroTitle", k: k)
        VStack(alignment: .leading, spacing: 24 * k) {
            paragraph(card.first, Theme.text, id: "tuneIntroFirst", k: k)
            paragraph(card.second, Theme.muted, id: "tuneIntroSecond", k: k)
        }
        .at(520, 200, 560, 310, k: k, alignment: .topLeading)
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
        boardText(texts.get("grand_gear_dyno_read_rpm"), 955, 466, 200, .center, Theme.muted, id: "tuneRpmLabel", k: k)
        boardText(game.rpmText, 955, 500, 200, .center, Theme.text, size: FontSize.ui, id: "tuneRpm", k: k)
        boardText(texts.get("grand_gear_tune_cylinder"), 890, 408, 330, .leading, Theme.muted, id: "tuneCylinder", k: k)
        boardText(texts.get("grand_gear_tune_read_ign"), 1030, 380, 200, .leading, Theme.muted, id: "tuneIgnLabel", k: k)
        boardText(game.liveIgnition, 1030, 350, 200, .leading, Theme.accent2, size: FontSize.ui, id: "tuneIgn", k: k)
        if game.quiet {
            boardText(texts.get("grand_gear_tune_sensor_quiet"), 240, 235, 400, .center, Theme.muted, id: "tuneQuiet", k: k)
        }
        if game.knocking {
            boardText(knock, 674, 596, 160, .leading, Theme.stateRisk, size: FontSize.ui, id: "tuneKnock", k: k)
            boardText(knock, 1080, 310, 150, .leading, Theme.stateRisk, id: "tuneKnockSide", k: k)
        }
        if game.coached {
            boardText(texts.get("grand_gear_tune_coach_1"), 1030, 268, 200, .leading, Theme.text, size: FontSize.ui, id: "tuneCoach1", k: k)
            boardText(texts.get("grand_gear_tune_coach_2"), 1030, 234, 200, .leading, Theme.stateRisk, size: FontSize.ui, id: "tuneCoach2", k: k)
        }
        if game.phase == .probeDone {
            let lines = game.probeLines
            boardText(lines[0], 40, 118, 800, .leading, lines.count == 1 ? Theme.accent2 : Theme.text, id: "tunePress", k: k)
            if lines.count > 1 { boardText(lines[1], 40, 86, 800, .leading, Theme.accent2, id: "tunePressNote", k: k) }
            boardText(texts.get("grand_gear_tune_probe_note"), 40, 54, 800, .leading, Theme.muted, id: "tuneProbeNote", k: k)
            key("grand_gear_tune_probe_next", 870, 30, 370, 150, primary: true, id: "tuneToTune", k: k, action: game.toTune)
        } else {
            if game.phase == .warmup {
                boardText(texts.get("grand_gear_tune_warmup"), 40, 118, 800, .leading, Theme.muted, id: "tuneWarmup", k: k)
            } else if game.phase != .countdown {
                boardText(texts.get("grand_gear_tune_probe_quiet"), 40, 118, 800, .leading, Theme.muted, id: "tuneHint", k: k)
            }
            key("grand_gear_tune_rollback", 870, 30, 370, 150, primary: true, size: FontSize.title, id: "tuneRollback", k: k, action: game.rollback)
        }
        if game.phase == .countdown {
            Theme.dim.color.at(0, 0, Board.w, Board.h, k: k).allowsHitTesting(false)
            boardText(game.countdownText, 240, 470, 800, .center, Theme.text, size: FontSize.title * 3.2, id: "tuneCount", k: k)
            boardText(texts.get("grand_gear_tune_count_hint"), 40, 120, 800, .leading, Theme.text, size: FontSize.ui, id: "tuneCountHint", k: k)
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
            boardText(texts.get("grand_gear_tune_fuel"), x + 20, 424, 200, .leading, Theme.muted, id: "tuneFuelLabel\(zone)", k: k)
            boardText(game.afrText(zone), x + 220, 424, 140, .trailing, Theme.muted, id: "tuneAfr\(zone)", k: k)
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
        case .countdown, .warmup, .probe, .probeDone, .fail: scene(k)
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
        ForEach(0..<TuneGame.markCount, id: \.self) { mark in
            Circle().fill((mark < game.marks ? Theme.accent : Theme.shade2).color).at(574 + CGFloat(mark) * 56, 408, 32, 32, k: k)
        }
        Color.clear
            .accessibilityElement()
            .accessibilityLabel("\(game.marks) / \(TuneGame.markCount)")
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier("tuneResultMarks")
            .at(574, 408, 200, 32, k: k)
        if let word = rows.rating {
            boardText(
                word, 780, 440, 200, .trailing, rating >= .good ? Theme.accent : rating == .normal ? Theme.accent2 : Theme.muted,
                size: FontSize.ui, id: "tuneResultRating", k: k
            )
        }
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
            BoardScreen(
                covered: game.covered,
                content: { k in Group { board(k) }.offset(x: CGFloat(game.shakeOffset.x) * k, y: -CGFloat(game.shakeOffset.y) * k) },
                cover: cover
            )
                .onChange(of: frame.date) { game.frame($0) }
        }
        .onChange(of: scenePhase) { game.setActive($0 == .active) }
        .defersSystemGestures(on: .bottom)
    }
}
