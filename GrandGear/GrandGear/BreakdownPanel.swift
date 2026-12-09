import GrandGearSim
import SwiftUI

struct BreakdownShares {
    let ecu: Int
    let gearbox: Int
    let suspension: Int
    let gearboxLimit: Int
}

struct BreakdownTextLine {
    let loss: Loss?
    let label: String
    let value: String
    let tenths: Int
}

struct BreakdownTextSection {
    let title: String
    let span: String
    let total: String
    let color: UIColor
    let lines: [BreakdownTextLine]
    let empty: String
}

struct BreakdownCompareRow {
    let label: String
    let before: String
    let now: String
    let diff: String
    let sign: Int
    let finish: Bool
    let higherIsBetter: Bool
}

func verdictColor(_ verdict: Verdict) -> UIColor {
    switch verdict {
    case .driving: return Theme.accent2
    case .tune: return Theme.accent
    case .clean: return Theme.text
    }
}

struct BreakdownCopy {
    let view: BreakdownView
    let tint: UIColor
    let word: String
    let stripMain: String
    let stripBiggest: String
    let say: String
    let cells: [(mark: TimeMark, name: String, time: String)]
    let sections: [BreakdownTextSection]
    let barScale: Int
    let hasBefore: Bool
    let chips: [String]
    let rows: [BreakdownCompareRow]
    let compareNote: String

    init(texts: Texts, view: BreakdownView, before: RunSnapshot?, now: RunSnapshot, shiftLightRpm: Double, shares: BreakdownShares, note: String) {
        self.view = view
        let run = view.run
        func tenths(_ t: Int) -> String { texts.number(Double(t) / 10, digits: 1) }
        func signed(_ t: Int) -> String { t > 0 ? "-" + tenths(t) : t < 0 ? "+" + tenths(-t) : tenths(0) }
        func seconds(_ t: Int) -> String { texts.format("grand_gear_breakdown_seconds", signed(t)) }
        func rpmText(_ rpm: Double) -> String { String(javaRound(rpm / 10.0) * 10) }
        func label(_ loss: Loss) -> String {
            switch loss {
            case .gas: return texts.get("grand_gear_breakdown_row_gas")
            case let .downshift(_, count): return texts.format("grand_gear_breakdown_row_down", String(count))
            case let .shift(s, gear, rpm, limiterS, _):
                let from = String(gear + 1)
                let to = String(gear + 2)
                guard let rpm else { return texts.format("grand_gear_breakdown_row_missed", from, to) }
                if s < 0 { return texts.format("grand_gear_breakdown_row_faster", from, to) }
                if limiterS > 0 { return texts.format("grand_gear_breakdown_row_limiter", from, to, texts.number(limiterS)) }
                return texts.format(rpm < shiftLightRpm ? "grand_gear_breakdown_row_early" : "grand_gear_breakdown_row_late", from, to, rpmText(rpm))
            case let .auto(_, shifts): return texts.plural("grand_gear_breakdown_row_auto", shifts)
            case .knock: return texts.get("grand_gear_race_result_knock")
            case let .part(_, part, from, to):
                switch part {
                case .ecu: return texts.format("grand_gear_breakdown_row_ecu", String(shares.ecu), "100")
                case .gearbox: return texts.format("grand_gear_breakdown_row_gearbox", String(shares.gearbox), String(shares.gearboxLimit))
                case .suspension: return texts.format("grand_gear_breakdown_row_suspension", texts.number(from ?? 0), texts.number(to ?? 0))
                }
            }
        }
        func section(_ title: String, _ span: String, _ color: UIColor, _ section: BreakdownSection, _ empty: String) -> BreakdownTextSection {
            var lines = section.lines.map { l in
                BreakdownTextLine(loss: l.loss, label: l.loss.map(label) ?? "", value: seconds(l.tenths), tenths: l.tenths)
            }
            if let r = section.rest {
                lines.append(
                    r.tenths == 0
                        ? BreakdownTextLine(loss: nil, label: texts.get("grand_gear_breakdown_row_rest_small"), value: "", tenths: 0)
                        : BreakdownTextLine(loss: nil, label: texts.get("grand_gear_breakdown_row_rest"), value: seconds(r.tenths), tenths: r.tenths)
                )
            }
            return BreakdownTextSection(title: title, span: span, total: lines.isEmpty ? "" : seconds(section.tenths), color: color, lines: lines, empty: empty)
        }
        tint = verdictColor(view.verdict)
        switch view.verdict {
        case .driving: word = texts.get("grand_gear_breakdown_verdict_driving")
        case .tune: word = texts.get("grand_gear_breakdown_verdict_tune")
        case .clean: word = texts.get("grand_gear_breakdown_verdict_clean")
        }
        let reserve = (tenths(Swift.max(0, view.driving.tenths)), tenths(Swift.max(0, view.machine.tenths)))
        if view.lost, let rival = view.rivalTime {
            stripMain = run.reference < rival
                ? texts.format("grand_gear_breakdown_strip_win", texts.number(run.reference), texts.number(rival - run.reference))
                : texts.format("grand_gear_breakdown_strip_short", texts.number(run.reference), texts.number(run.reference - rival))
        } else if view.verdict == .clean {
            stripMain = texts.get("grand_gear_breakdown_strip_clean")
        } else {
            stripMain = texts.format("grand_gear_breakdown_strip_reserve", reserve.0, reserve.1)
        }
        if !note.isEmpty {
            stripBiggest = note
        } else if let b = view.biggest, let loss = b.loss {
            stripBiggest = texts.format("grand_gear_breakdown_strip_biggest", label(loss), signed(b.tenths))
        } else {
            stripBiggest = ""
        }
        if view.lost, let rival = view.rivalTime, view.verdict == .driving {
            say = texts.format("grand_gear_breakdown_say_driving", texts.number(run.reference), texts.number(rival))
        } else if view.lost, let rival = view.rivalTime {
            say = texts.format("grand_gear_breakdown_say_tune", texts.number(run.reference), texts.number(rival))
        } else if view.verdict == .clean {
            say = texts.get("grand_gear_breakdown_say_clean")
        } else {
            say = texts.format("grand_gear_breakdown_say_reserve", reserve.0, reserve.1)
        }
        cells = view.times.map { mark, time in
            let key: String
            switch mark {
            case .limit: key = "grand_gear_breakdown_time_limit"
            case .rival: key = "grand_gear_breakdown_time_rival"
            case .lamps: key = "grand_gear_breakdown_time_lamps"
            case .run: key = "grand_gear_breakdown_time_run"
            }
            return (mark, texts.get(key), texts.format("grand_gear_race_hud_time", texts.number(time)))
        }
        sections = [
            section(
                texts.get("grand_gear_breakdown_verdict_driving"),
                texts.format("grand_gear_breakdown_driving_span", texts.number(run.time), texts.number(run.reference)),
                Theme.accent2, view.driving, texts.get("grand_gear_breakdown_none_driving")
            ),
            section(
                texts.get("grand_gear_breakdown_verdict_tune"),
                texts.format("grand_gear_breakdown_tune_span", texts.number(run.reference), texts.number(run.ceiling)),
                Theme.accent, view.machine, texts.get("grand_gear_breakdown_none_tune")
            ),
        ]
        barScale = Swift.max(1, sections.flatMap { $0.lines.map { abs($0.tenths) } }.max() ?? 1)
        hasBefore = before != nil
        func mode(_ automatic: Int) -> String { texts.get(automatic == 1 ? "grand_gear_breakdown_mode_auto" : "grand_gear_breakdown_mode_manual") }
        chips = before.map { b in
            RunCompare.changes(b, now).map { c in
                switch c.piece {
                case .ecu: return texts.format("grand_gear_breakdown_change_ecu", String(c.from), String(c.to))
                case .gearbox: return texts.format("grand_gear_breakdown_change_gearbox", String(c.from), String(c.to))
                case .suspension: return texts.format("grand_gear_breakdown_change_suspension", String(c.from), String(c.to))
                case .engine: return texts.get("grand_gear_breakdown_change_engine")
                case .shifting: return texts.format("grand_gear_breakdown_change_shifting", mode(c.from), mode(c.to))
                }
            }
        } ?? []
        rows = before.map { b in
            Split.allCases.map { split in
                let name: String
                switch split {
                case .start: name = texts.get("grand_gear_breakdown_split_start")
                case .eighth: name = texts.get("grand_gear_breakdown_split_eighth")
                case .quarter: name = texts.get("grand_gear_breakdown_split_quarter")
                case .finish: name = texts.get("grand_gear_breakdown_split_finish")
                case .speed: name = texts.get("grand_gear_breakdown_split_speed")
                }
                func shown(_ r: RunSnapshot) -> String {
                    guard let v = RunCompare.shown(split, r.result) else { return "-" }
                    return split == .speed ? String(v) : texts.number(Double(v) / 100)
                }
                let d = RunCompare.difference(split, b.result, now.result)
                let size = d.map { split == .speed ? String(abs($0)) : texts.number(Double(abs($0)) / 100) } ?? ""
                let diff: String
                if let d {
                    if d == 0 {
                        diff = texts.get("grand_gear_breakdown_same")
                    } else if split == .speed {
                        diff = texts.format(d > 0 ? "grand_gear_breakdown_higher" : "grand_gear_breakdown_lower", size)
                    } else {
                        diff = texts.format(d < 0 ? "grand_gear_breakdown_faster" : "grand_gear_breakdown_slower", size)
                    }
                } else {
                    diff = "-"
                }
                return BreakdownCompareRow(
                    label: name, before: shown(b), now: shown(now), diff: diff, sign: d.map { $0.signum() } ?? 0, finish: split == .finish,
                    higherIsBetter: split == .speed
                )
            }
        } ?? []
        compareNote = texts.get(before == nil ? "grand_gear_breakdown_compare_none" : "grand_gear_breakdown_compare_note")
    }

    func lineColor(_ section: BreakdownTextSection, _ line: BreakdownTextLine) -> UIColor {
        if case .knock = line.loss { return Theme.stateRisk }
        if line.loss == nil { return Theme.muted }
        if line.tenths < 0 { return Theme.accent }
        return section.color
    }

    func diffColor(_ row: BreakdownCompareRow) -> UIColor {
        if row.sign == 0 { return Theme.muted }
        return (row.sign > 0) == row.higherIsBetter ? Theme.accent : Theme.accent2
    }
}

private enum PanelBox {
    static let w: CGFloat = 820
    static let h: CGFloat = 680
    static let pad: CGFloat = 28
    static let headH: CGFloat = 64
    static let left = pad
    static let width = w - 2 * pad
    static let bodyTop = h - headH
    static let lineH: CGFloat = 34
    static let cellH: CGFloat = 64
    static let gap: CGFloat = 12
    static let barX: CGFloat = 450
    static let barW: CGFloat = 170
    static let helpW: CGFloat = 44
    static let helpD: CGFloat = 30
    static let rowH: CGFloat = 46
    static let chipH: CGFloat = 40
    static let tri: CGFloat = 8
    static let tabW: CGFloat = 210
    static let stripY: CGFloat = 106
    static let stripH: CGFloat = 76
    static let openW: CGFloat = 150
}

private extension View {
    func inPanel(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, k: CGFloat, alignment: Alignment = .center) -> some View {
        frame(width: w * k, height: h * k, alignment: alignment)
            .position(x: (x + w / 2) * k, y: (PanelBox.h - y - h / 2) * k)
    }
}

private func panelText(
    _ string: String, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ alignment: Alignment, _ color: UIColor, size: CGFloat = FontSize.small, id: String? = nil,
    k: CGFloat
) -> some View {
    gameText(string, size == FontSize.small ? FontName.regular : FontName.bold, size, color, k: k)
        .accessibilityIdentifier(id ?? "")
        .inPanel(x, top - size * (capPart + 0.6), w, size * 1.2, k: k, alignment: alignment)
}

private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ edge: UIColor?, _ fill: UIColor, radius: CGFloat, k: CGFloat) -> some View {
    ZStack {
        if let edge {
            RoundedRectangle(cornerRadius: radius * k).fill(edge.color)
            RoundedRectangle(cornerRadius: (radius - 2) * k).fill(fill.color).padding(2 * k)
        } else {
            RoundedRectangle(cornerRadius: radius * k).fill(fill.color)
        }
    }
    .inPanel(x, y, w, h, k: k)
}

struct VerdictIcon: View {
    let verdict: Verdict

    var body: some View {
        Drawing(side: 30) { s in
            let tint = verdictColor(verdict).color
            switch verdict {
            case .driving:
                s.circle(0, 0, 13, tint)
                s.circle(0, 0, 9, Theme.bg.color)
                s.circle(0, 0, 3.5, tint)
                s.line(-11, 1, 11, 1, 3, tint)
                s.line(0, 0, 0, -11, 3, tint)
            case .tune:
                s.line(-11, -11, 3, 3, 6, tint)
                s.circle(5, 5, 8, tint)
                s.circle(9, 9, 4.5, Theme.bg.color)
            case .clean:
                s.line(-10, 0, -3, -8, 5, tint)
                s.line(-3, -8, 11, 9, 5, tint)
            }
        }
    }
}

struct BreakdownStrip: View {
    let copy: BreakdownCopy
    let texts: Texts
    let k: CGFloat
    let open: () -> Void

    var body: some View {
        let x0 = PanelBox.left
        let y0 = PanelBox.stripY
        let openX = x0 + PanelBox.width - 10 - PanelBox.openW
        let x = x0 + 20 + 44
        let room = openX - 14 - x
        let lineTop = copy.stripBiggest.isEmpty ? y0 + 48 : y0 + 64
        let openLabel = texts.get("grand_gear_breakdown_button_open")
        ZStack {
            box(x0, y0, PanelBox.width, PanelBox.stripH, copy.tint, Theme.bg, radius: 12, k: k)
            VerdictIcon(verdict: copy.view.verdict).inPanel(x0 + 10, y0 + 23, 44, 30, k: k)
            HStack(spacing: 14 * k) {
                gameText(copy.word, FontName.regular, FontSize.small, copy.tint, k: k).fixedSize()
                gameText(copy.stripMain, FontName.regular, FontSize.small, Theme.text, k: k)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("breakdownMain")
            .inPanel(x, lineTop - FontSize.small * (capPart + 0.6), room, FontSize.small * 1.2, k: k, alignment: .leading)
            if !copy.stripBiggest.isEmpty {
                panelText(copy.stripBiggest, x, y0 + 32, room, .leading, Theme.muted, id: "breakdownBiggest", k: k)
            }
            box(openX, y0 + 12, PanelBox.openW, PanelBox.stripH - 24, Theme.accent, Theme.bg, radius: 10, k: k)
            panelText(openLabel, openX + 8, y0 + 12 + (PanelBox.stripH - 24) / 2 + 10, PanelBox.openW - 16, .center, Theme.accent, k: k)
            Color.clear
                .contentShape(Rectangle())
                .pressable(id: "breakdownOpen", label: openLabel, action: open)
                .inPanel(x0, y0, PanelBox.width, PanelBox.stripH, k: k)
        }
        .frame(width: PanelBox.w * k, height: PanelBox.h * k)
    }
}

struct BreakdownPanelView: View {
    @Environment(\.openInfobook) private var openInfobook
    let copy: BreakdownCopy
    let texts: Texts
    let carIndex: Int
    let k: CGFloat
    let close: () -> Void
    @State private var comparing = false

    private var left: CGFloat { PanelBox.left }
    private var width: CGFloat { PanelBox.width }
    private var bodyTop: CGFloat { PanelBox.bodyTop }

    var body: some View {
        let compareX = PanelBox.w - 14 - PanelBox.tabW
        let lossesX = compareX - 8 - PanelBox.tabW
        let titleX: CGFloat = 14 + 160 + 14
        let losses = texts.get("grand_gear_breakdown_tab_losses")
        let compare = texts.get("grand_gear_breakdown_tab_compare")
        let back = texts.get("grand_gear_breakdown_button_result")
        ZStack {
            box(0, 0, PanelBox.w, PanelBox.h, Theme.shade2, Theme.panel, radius: 16, k: k)
            Theme.track.color.inPanel(2, bodyTop - 2, PanelBox.w - 4, PanelBox.headH, k: k)
            Plate(label: back, primary: false, fontName: FontName.bold, fontSize: FontSize.small, k: k)
                .pressable(id: "breakdownBack", label: back, action: close)
                .inPanel(14, bodyTop + 8, 160, 48, k: k)
            panelText(texts.get("grand_gear_breakdown_title"), titleX, bodyTop + 44, lossesX - 14 - titleX, .leading, Theme.muted, k: k)
            Plate(label: losses, primary: !comparing, fontName: FontName.bold, fontSize: FontSize.small, k: k)
                .pressable(id: "breakdownLosses", label: losses, selected: !comparing) { comparing = false }
                .inPanel(lossesX, bodyTop + 8, PanelBox.tabW, 48, k: k)
            Plate(label: compare, primary: comparing, fontName: FontName.bold, fontSize: FontSize.small, k: k, enabled: copy.hasBefore || comparing)
                .pressable(id: "breakdownCompare", label: compare, selected: comparing) { comparing = true }
                .inPanel(compareX, bodyTop + 8, PanelBox.tabW, 48, k: k)
            if comparing { compareBody } else { lossesBody }
        }
        .frame(width: PanelBox.w * k, height: PanelBox.h * k)
        .clipShape(RoundedRectangle(cornerRadius: 16 * k))
    }

    private var lossesBody: some View {
        let cellsTop = bodyTop - 116
        let count = CGFloat(copy.cells.count)
        let cellW = (width - (count - 1) * PanelBox.gap) / count
        return ZStack {
            VerdictIcon(verdict: copy.view.verdict).inPanel(left + 1, bodyTop - 43, 30, 30, k: k)
            panelText(copy.word, left + 40, bodyTop - 16, 300, .leading, copy.tint, id: "breakdownVerdict", k: k)
            Text(copy.say)
                .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                .foregroundColor(Theme.text.color)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .accessibilityIdentifier("breakdownSay")
                .inPanel(left, bodyTop - 50 - 62, width, 66, k: k, alignment: .topLeading)
            ForEach(Array(copy.cells.enumerated()), id: \.offset) { i, cell in
                let x = left + CGFloat(i) * (cellW + PanelBox.gap)
                let labelX = cell.mark == .rival ? x + 34 : x + 14
                box(x, cellsTop - PanelBox.cellH, cellW, PanelBox.cellH, cell.mark == .run ? Theme.text : nil, Theme.track, radius: 10, k: k)
                if cell.mark == .rival {
                    Drawing(side: 14) { $0.diamond(7, 7, Theme.accent2.color) }.inPanel(x + 15, cellsTop - 26, 14, 14, k: k)
                }
                panelText(cell.name, labelX, cellsTop - 8, cellW - (labelX - x) - 10, .leading, Theme.muted, k: k)
                panelText(cell.time, x + 14, cellsTop - 30, cellW - 24, .leading, Theme.text, size: FontSize.ui, id: "breakdownTime\(i)", k: k)
            }
            ForEach(Array(sectionRows().enumerated()), id: \.offset) { _, row in row }
            panelText(texts.get("grand_gear_breakdown_note"), left, 44, width, .leading, Theme.muted, k: k)
        }
    }

    private func sectionRows() -> [AnyView] {
        var out: [AnyView] = []
        var y = bodyTop - 116 - PanelBox.cellH - 14
        let lineH = PanelBox.lineH
        for (si, section) in copy.sections.enumerated() {
            let head = HStack(spacing: 14 * k) {
                gameText(section.title, FontName.regular, FontSize.small, section.color, k: k).fixedSize()
                gameText(section.span, FontName.regular, FontSize.small, Theme.muted, k: k)
                Spacer(minLength: 0)
                gameText(section.total, FontName.regular, FontSize.small, section.color, k: k).fixedSize()
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("breakdownSection\(si)")
            out.append(AnyView(head.inPanel(left, y - 4 - FontSize.small * (capPart + 0.6), width - PanelBox.helpW - 8, FontSize.small * 1.2, k: k)))
            y -= lineH
            for (li, line) in section.lines.enumerated() {
                let cy = y - lineH / 2
                let color = copy.lineColor(section, line)
                var knock = false
                if case .knock = line.loss { knock = true }
                out.append(AnyView(box(left, y - lineH + 2, width, lineH - 4, nil, Theme.bg, radius: 8, k: k)))
                if knock { out.append(AnyView(KnockStar().inPanel(left + 11, cy - 11, 22, 22, k: k))) }
                if line.loss != nil {
                    out.append(AnyView(box(left + PanelBox.barX, cy - 5, PanelBox.barW, 10, nil, Theme.track, radius: 5, k: k)))
                    let fill = PanelBox.barW * CGFloat(abs(line.tenths)) / CGFloat(copy.barScale)
                    if fill > 0 { out.append(AnyView(box(left + PanelBox.barX, cy - 5, Swift.max(fill, 10), 10, nil, color, radius: 5, k: k))) }
                }
                let labelX = knock ? left + 40 : left + 12
                out.append(AnyView(panelText(line.label, labelX, y - 7, PanelBox.barX - 12 - (labelX - left), .leading, line.loss == nil ? Theme.muted : knock ? Theme.stateRisk : Theme.text, id: "breakdownLine\(si)_\(li)", k: k)))
                if !line.value.isEmpty {
                    out.append(AnyView(panelText(line.value, left + PanelBox.barX + PanelBox.barW, y - 7, width - PanelBox.barX - PanelBox.barW - PanelBox.helpW - 8, .trailing, color, id: "breakdownValue\(si)_\(li)", k: k)))
                }
                if openInfobook.allowed {
                    let hx = left + width - PanelBox.helpW / 2
                    let d = PanelBox.helpD
                    out.append(AnyView(box(hx - d / 2, cy - d / 2, d, d, Theme.accent, Theme.track, radius: d / 2, k: k)))
                    out.append(AnyView(panelText("?", hx - d / 2, cy + FontSize.small * 0.35, d, .center, Theme.accent, k: k)))
                    let page = InfobookFacts.pageOf(line.loss)
                    out.append(AnyView(
                        Color.clear.contentShape(Rectangle())
                            .pressable(id: "breakdownHelp\(si)_\(li)", label: "?") { openInfobook(page, carIndex: carIndex) }
                            .inPanel(left, y - lineH, width, lineH, k: k)
                    ))
                }
                y -= lineH
            }
            if section.lines.isEmpty {
                out.append(AnyView(panelText(section.empty, left + 12, y - 7, width - 24, .leading, Theme.muted, id: "breakdownEmpty\(si)", k: k)))
                y -= lineH
            }
            y -= 10
        }
        return out
    }

    private var compareBody: some View {
        ZStack {
            if copy.rows.isEmpty {
                Text(copy.compareNote)
                    .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                    .foregroundColor(Theme.muted.color)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("breakdownCompareNote")
                    .inPanel(left, bodyTop - 200 - 70, width, 80, k: k, alignment: .top)
            } else {
                HStack(spacing: 8 * k) {
                    gameText(texts.get("grand_gear_breakdown_changed"), FontName.regular, FontSize.small, Theme.muted, k: k).fixedSize()
                    if copy.chips.isEmpty {
                        gameText(texts.get("grand_gear_breakdown_same_setup"), FontName.regular, FontSize.small, Theme.text, k: k)
                    }
                    ForEach(Array(copy.chips.enumerated()), id: \.offset) { _, chip in
                        gameText(chip, FontName.regular, FontSize.small, Theme.text, k: k)
                            .padding(.horizontal, 14 * k)
                            .frame(height: PanelBox.chipH * k)
                            .background(Capsule().fill(Theme.bg.color))
                            .overlay(Capsule().stroke(Theme.accent.color, lineWidth: 2 * k))
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("breakdownChanged")
                .inPanel(left, bodyTop - 18 - PanelBox.chipH, width, PanelBox.chipH, k: k)
                let headTop = bodyTop - 76
                let cols = ["grand_gear_breakdown_col_split", "grand_gear_breakdown_col_before", "grand_gear_breakdown_col_now", "grand_gear_breakdown_col_diff"].map(texts.get)
                panelText(cols[0], left + 14, headTop, 200, .leading, Theme.muted, k: k)
                panelText(cols[1], left + 220, headTop, 110, .trailing, Theme.muted, k: k)
                panelText(cols[2], left + 340, headTop, 110, .trailing, Theme.muted, k: k)
                panelText(cols[3], left + 470, headTop, width - 470, .leading, Theme.muted, k: k)
                ForEach(Array(copy.rows.enumerated()), id: \.offset) { i, row in
                    let y = bodyTop - 106 - CGFloat(i) * PanelBox.rowH
                    let cy = y - PanelBox.rowH / 2
                    let tx = left + 470
                    let color = copy.diffColor(row).color
                    let tri = PanelBox.tri
                    box(left, y - PanelBox.rowH + 3, width, PanelBox.rowH - 6, row.finish ? Theme.accent : nil, Theme.bg, radius: 8, k: k)
                    Drawing(side: 2 * tri) { s in
                        if row.sign < 0 {
                            s.polygon([(-tri, tri), (tri, tri), (0, -tri)], color)
                        } else if row.sign > 0 {
                            s.polygon([(-tri, -tri), (tri, -tri), (0, tri)], color)
                        } else if !row.diff.isEmpty {
                            s.rect(-tri, 2, 2 * tri, 3, Theme.muted.color)
                            s.rect(-tri, -5, 2 * tri, 3, Theme.muted.color)
                        }
                    }
                    .inPanel(tx, cy - tri, 2 * tri, 2 * tri, k: k)
                    panelText(row.label, left + 14, y - 10, 200, .leading, Theme.text, k: k)
                    panelText(row.before, left + 220, y - 10, 110, .trailing, Theme.muted, id: "breakdownBefore\(i)", k: k)
                    panelText(row.now, left + 340, y - 10, 110, .trailing, Theme.text, id: "breakdownNow\(i)", k: k)
                    panelText(row.diff, tx + 2 * tri + 10, y - 10, width - 470 - 2 * tri - 24, .leading, copy.diffColor(row), id: "breakdownDiff\(i)", k: k)
                }
                Text(copy.compareNote)
                    .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                    .foregroundColor(Theme.muted.color)
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
                    .inPanel(left, bodyTop - 106 - 5 * PanelBox.rowH - 16 - 100, width, 100, k: k, alignment: .topLeading)
            }
        }
    }
}
