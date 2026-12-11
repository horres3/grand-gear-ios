import GrandGearSim
import SwiftUI

struct InfobookPageView {
    let spec: InfobookPageSpec
    let name: String
    let lead: String
    let lines: [String]
    let share: String
}

struct InfobookCopy {
    let title: String
    let subtitle: String
    let carChip: String
    let pages: [InfobookPageView]
    let splitNames: [String]
    let splitTimes: [String]
    let splitMarks: [Double]
    let lampsLabel: String
    let lampRpm: [String]
    let limiterText: String
    let halfTitle: String
    let halfAuto: String
    let halfLamps: String
    let halfAutoTime: String
    let halfLampsTime: String
    let autoSlower: String
    let flashZones: [FlashZone]
    let flashLegend: [String]
    let gearLegend: [String]
    let gearbox: GearboxConfig
    let gearBlueStart: Double
    let gearPurpleStart: Double
    let suspensionLabels: [String]
    let sixtyNow: String
    let sixtyAtLimit: String
    let tierWords: [String]
    let partsNeeded: Int
    let mergeText: String
    let kingNames: [String]
    let kingDistances: [String]
    let bosses: [Bool]
    let heatHot: String
    let heatCool: String
    let verdictWords: [String]
    let verdictNotes: [String]

    static let flashLegendZones: [FlashZone] = [.red, .grey, .blue, .purple]
    static let verdicts: [Verdict] = [.driving, .tune, .clean]

    init(data: GameData, campaign: Campaign, carIndex: Int) throws {
        let texts = data.texts
        let index = Swift.min(Swift.max(carIndex, 0), data.cars.count - 1)
        let car = data.built(index)
        let id = car.id
        func percent(_ share: Double) -> String { texts.number(share * 100, digits: 0) }
        func dash(_ v: Double?) -> String { v.map { texts.number($0) } ?? "-" }
        func seconds(_ v: Double?) -> String { v.map { texts.format("grand_gear_race_hud_time", texts.number($0)) } ?? "-" }
        let minute: Int64 = 60_000
        let lamps = InfobookFacts.lamps(car, data.shiftLights)
        let byLamps = try InfobookFacts.byLamps(car, Sim.halfMileM, data.suspension)
        let automatic = try InfobookFacts.automatic(car, Sim.halfMileM, data.suspension)
        var limitCar = car
        limitCar.suspension = try SuspensionCheck.shareSetup(car, data.suspension, share: 1.0)
        let sixtyLimit = try InfobookFacts.sixtyFeet(limitCar, data.suspension)
        let bar = data.flashBar
        let gearbox = data.gearbox
        let merge = data.economy.merge
        let heat = data.campaign.heat
        let config = data.campaign
        let races = try config.racesOfMap(try campaign.targetMap()).map { config.races[$0] }
        let prizeCar = races.last?.prizeCar.flatMap { prize in data.cars.first { $0.config.id == prize }?.config.name } ?? ""
        let flash = data.flashShare[id] ?? 0
        let gear = data.gearShare[id] ?? 0
        let suspensionShare = Swift.min(Swift.max(SuspensionModel.share(car, data.suspension), 0), 1)

        title = texts.get("grand_gear_infobook_title")
        subtitle = texts.get("grand_gear_infobook_subtitle")
        carChip = texts.format("grand_gear_infobook_car", car.name)

        func args(_ page: InfoPage) -> [String] {
            switch page {
            case .start, .breakdown: return []
            case .shifting: return [texts.number(car.transmission.shiftTimeS), texts.number(car.transmission.autoShiftTimeS), String(lamps.auto)]
            case .ecu: return [String(bar.attempts), String(bar.passesPerMove)]
            case .gearbox: return [percent(gearbox.blueShare), percent(gearbox.purpleShare), String(gearbox.purpleMisses), String(gearbox.attempts)]
            case .suspension:
                let launches = data.rig.launches
                return [String(launches[.common] ?? 0), String(launches[.rare] ?? 0), String(launches[.epic] ?? 0), percent(data.suspension.gripGain)]
            case .parts: return [String(merge.partsNeeded), String(merge.blueRefund), String(merge.purpleRefund), String(merge.cooldownMs / minute)]
            case .campaign: return [String(heat.windowMs / minute), String(heat.cooldownMs / minute), prizeCar]
            }
        }
        func story(_ raceId: String?) -> String? {
            switch raceId {
            case "port_boss": return texts.get("grand_gear_infobook_campaign_story_port")
            case "airfield_boss": return texts.get("grand_gear_infobook_campaign_story_airfield")
            case "salt_boss": return texts.get("grand_gear_infobook_campaign_story_salt")
            default: return nil
            }
        }
        func share(_ page: InfoPage) -> String {
            switch page {
            case .ecu: return texts.format("grand_gear_infobook_ecu_share", percent(flash))
            case .gearbox: return texts.format("grand_gear_infobook_gearbox_share", percent(gear), percent(gearbox.purpleShare))
            case .suspension: return texts.format("grand_gear_infobook_suspension_share", percent(suspensionShare))
            default: return ""
            }
        }
        pages = data.infobook.map { spec in
            let a = args(spec.page)
            let told = spec.page == .campaign ? [story(races.last?.id)].compactMap { $0 } : []
            return InfobookPageView(
                spec: spec, name: Texts.apply(texts.get(spec.nameKey), a), lead: Texts.apply(texts.get(spec.leadKey), a),
                lines: spec.lineKeys.map { Texts.apply(texts.get($0), a) } + told, share: share(spec.page)
            )
        }

        splitMarks = [Sim.feet60M, Sim.eighthMileM, Sim.quarterMileM, Sim.halfMileM]
        splitNames = ["start", "eighth", "quarter", "finish"].map { texts.get("grand_gear_breakdown_split_\($0)") }
        splitTimes = [byLamps.time60ft, byLamps.timeEighth, byLamps.timeQuarter, byLamps.timeFinish].map(seconds)

        lampsLabel = texts.get("grand_gear_infobook_lamps")
        lampRpm = lamps.rpm.map(String.init)
        limiterText = texts.format("grand_gear_infobook_limiter", String(lamps.limiter))
        halfTitle = texts.get("grand_gear_menu_button_half_mile")
        halfAuto = texts.get("grand_gear_infobook_half_auto")
        halfLamps = texts.get("grand_gear_infobook_half_lamps")
        halfAutoTime = seconds(automatic.timeFinish)
        halfLampsTime = seconds(byLamps.timeFinish)
        autoSlower = texts.format("grand_gear_infobook_auto_slower", texts.number(Swift.max(0.0, (automatic.timeFinish ?? 0.0) - (byLamps.timeFinish ?? 0.0))))

        var zones = bar.layout
        if let firstBlue = zones.firstIndex(of: .blue) {
            let purple = (firstBlue..<zones.count).first { zones[$0] == .grey } ?? firstBlue
            zones[purple] = .purple
        }
        flashZones = zones
        flashLegend = [
            texts.get("grand_gear_flash_legend_red"),
            texts.get("grand_gear_flash_legend_grey"),
            texts.format("grand_gear_flash_legend_blue", percent(bar.blueShare)),
            texts.format("grand_gear_flash_legend_purple", percent(bar.purpleShare)),
        ]
        gearLegend = ["red", "grey", "blue", "purple"].map { texts.get("grand_gear_gearbox_legend_\($0)") }
        self.gearbox = gearbox
        gearBlueStart = gearbox.blueStartFor(.common)
        gearPurpleStart = gearBlueStart + (gearbox.blueWidth - gearbox.purpleWidth) / 2

        suspensionLabels = ["spring", "damper", "clearance", "bottom"].map { texts.get("grand_gear_garage_suspension_info_\($0)_label") }
        sixtyNow = texts.format("grand_gear_infobook_sixty_now", dash(byLamps.time60ft))
        sixtyAtLimit = texts.format("grand_gear_infobook_sixty_limit", dash(sixtyLimit))

        tierWords = ["common", "rare", "epic"].map { texts.get("grand_gear_stock_tier_\($0)") }
        partsNeeded = merge.partsNeeded
        mergeText = texts.format("grand_gear_infobook_merge", String(merge.partsNeeded))

        kingNames = races.map { CampaignTexts.king(texts, $0.id) }
        kingDistances = races.map { texts.get($0.distance == .half ? "grand_gear_menu_button_half_mile" : "grand_gear_menu_button_mile") }
        bosses = races.map { $0.prizeCar != nil }
        heatHot = texts.format("grand_gear_infobook_heat_hot", String(heat.windowMs / minute))
        heatCool = texts.format("grand_gear_infobook_heat_cool", String(heat.cooldownMs / minute))

        verdictWords = ["driving", "tune", "clean"].map { texts.get("grand_gear_breakdown_verdict_\($0)") }
        verdictNotes = ["driving", "tune", "clean"].map { texts.get("grand_gear_infobook_verdict_\($0)") }
    }
}

private enum Book {
    static let navX: CGFloat = 30
    static let navW: CGFloat = 316
    static let navH: CGFloat = 62
    static let navStep: CGFloat = 70
    static let pageX: CGFloat = 360
    static let pageY: CGFloat = 24
    static let pageW: CGFloat = 890
    static let pageTop: CGFloat = 612
    static let left = pageX + 30
    static let width = pageW - 60
    static let right = left + width
    static let titleTop = pageTop - 22
    static let leadTop = pageTop - 70
    static let figY: CGFloat = 290
    static let figH: CGFloat = 180
    static let figTop = figY + figH
    static let linesTop = figY - 18
    static let bulletIndent: CGFloat = 24
    static let lineGap: CGFloat = 8
    static let chipH: CGFloat = 44
    static let lampR: CGFloat = 28
    static let tile: CGFloat = 64
    static let limiterX = left + 345
}

extension Sketch {
    func suspensionIcon(_ row: Int, _ cx: CGFloat, _ cy: CGFloat) {
        let ink = Theme.accent2.color
        switch row {
        case 0:
            for k in 0..<5 {
                let y = cy - 20 + CGFloat(k) * 8
                line(cx - 14, y, cx + 14, y + 8, 4, ink)
            }
        case 1:
            rect(cx - 9, cy - 22, 18, 26, ink)
            rect(cx - 3, cy + 4, 6, 18, ink)
            rect(cx - 12, cy + 18, 24, 5, ink)
        case 2:
            rect(cx - 22, cy + 6, 44, 10, ink)
            rect(cx - 24, cy - 22, 48, 4, ink)
            rect(cx - 2, cy - 14, 4, 16, ink)
            polygon([(cx - 8, cy - 10), (cx + 8, cy - 10), (cx, cy - 18)], ink)
        default:
            let risk = Theme.stateRisk.color
            rect(cx - 22, cy + 2, 44, 10, risk)
            polygon([(cx - 10, cy - 2), (cx + 10, cy - 2), (cx, cy - 14)], risk)
            rect(cx - 24, cy - 22, 48, 5, risk)
        }
    }
}

struct InfobookView: View {
    let texts: Texts
    let copy: InfobookCopy
    let leave: () -> Void
    @State var current: Int

    init(texts: Texts, copy: InfobookCopy, start: InfoPage, leave: @escaping () -> Void) {
        self.texts = texts
        self.copy = copy
        self.leave = leave
        _current = State(initialValue: Swift.max(copy.pages.firstIndex { $0.spec.page == start } ?? 0, 0))
    }

    var body: some View {
        BoardScreen(covered: false) { k in
            content(k)
        } cover: { _ in
            EmptyView()
        }
    }

    @ViewBuilder
    private func content(_ k: CGFloat) -> some View {
        let page = copy.pages[current]
        let back = texts.get("grand_gear_common_button_back")
        let chipW = Swift.min(CGFloat(copy.carChip.count) * 13 + 64, 420)
        Plate(label: back, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .pressable(id: "infobookBack", label: back, action: leave)
            .at(30, 636, 200, 60, k: k)
        boardText(copy.title, 260, 694, 600, .leading, Theme.text, size: FontSize.ui, id: "infobookTitle", k: k)
        boardText(copy.subtitle, 260, 652, 600, .leading, Theme.muted, id: "infobookSubtitle", k: k)
        ZStack {
            Capsule().fill(Theme.shade2.color)
            Capsule().fill(Theme.panel.color).padding(2 * k)
        }
        .at(Board.w - 30 - chipW, 642, chipW, Book.chipH, k: k)
        Circle().fill(Theme.accent.color).at(Board.w - 30 - chipW + 20, 642 + Book.chipH / 2 - 6, 12, 12, k: k)
        boardText(copy.carChip, Board.w - 30 - chipW + 40, 642 + (Book.chipH + FontSize.small * 0.7) / 2, chipW - 52, .leading, Theme.text, id: "infobookCar", k: k)
        ForEach(Array(copy.pages.enumerated()), id: \.offset) { i, p in
            let y = Book.pageTop - Book.navH - CGFloat(i) * Book.navStep
            let on = i == current
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 12 * k).fill((on ? Theme.accent : Theme.shade2).color)
                if !on { RoundedRectangle(cornerRadius: 10 * k).fill(Theme.panel.color).padding(2 * k) }
                HStack(spacing: 0) {
                    gameText(String(i + 1), FontName.regular, FontSize.small, on ? Theme.bg : Theme.muted, k: k)
                        .frame(width: 28 * k, alignment: .leading)
                    gameText(p.name, FontName.regular, FontSize.small, on ? Theme.bg : Theme.text, k: k)
                }
                .padding(.leading, 18 * k)
                .padding(.trailing, 10 * k)
            }
            .pressable(id: "infobookPage\(i)", label: p.name, selected: on) { current = i }
            .at(Book.navX, y, Book.navW, Book.navH, k: k)
        }
        ZStack {
            RoundedRectangle(cornerRadius: 16 * k).fill(Theme.shade2.color)
            RoundedRectangle(cornerRadius: 14 * k).fill(Theme.panel.color).padding(2 * k)
        }
        .at(Book.pageX, Book.pageY, Book.pageW, Book.pageTop - Book.pageY, k: k)
        boardText(page.name, Book.left, Book.titleTop, Book.width - 300, .leading, Theme.text, size: FontSize.ui, id: "infobookPageTitle", k: k)
        if !page.share.isEmpty {
            boardText(page.share, Book.right - 300, Book.titleTop - 6, 300, .trailing, Theme.accent, id: "infobookShare", k: k)
        }
        Text(page.lead)
            .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
            .foregroundColor(Theme.muted.color)
            .minimumScaleFactor(0.7)
            .accessibilityIdentifier("infobookLead")
            .at(Book.left, Book.figTop + 4, Book.width, Book.leadTop + 6 - Book.figTop - 4, k: k, alignment: .topLeading)
        RoundedRectangle(cornerRadius: 12 * k).fill(Theme.bg.color).at(Book.left, Book.figY, Book.width, Book.figH, k: k)
        figure(page.spec.figure, k)
        VStack(alignment: .leading, spacing: Book.lineGap * k) {
            ForEach(Array(page.lines.enumerated()), id: \.offset) { i, line in
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Rectangle().fill(Theme.accent.color).frame(width: 8 * k, height: 8 * k)
                        .padding(.leading, 4 * k)
                        .frame(width: Book.bulletIndent * k, alignment: .leading)
                        .alignmentGuide(.firstTextBaseline) { d in d[.bottom] + FontSize.small * 0.12 * k }
                    Text(line)
                        .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                        .foregroundColor(Theme.text.color)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("infobookLine\(i)")
                }
            }
        }
        .minimumScaleFactor(0.7)
        .at(Book.left, Book.pageY + 10, Book.width, Book.linesTop + 6 - Book.pageY - 10, k: k, alignment: .topLeading)
    }

    private func splitX(_ i: Int) -> CGFloat {
        Book.left + 30 + (Book.width - 60) * CGFloat(copy.splitMarks[i] / Sim.halfMileM)
    }

    private func lampX(_ i: Int) -> CGFloat { Book.left + 46 + CGFloat(i) * 80 }

    private func suspensionX(_ i: Int) -> CGFloat { Book.left + 20 + (Book.width - 40) / 8 + CGFloat(i) * (Book.width - 40) / 4 }

    private func kingTop(_ i: Int) -> CGFloat { Book.figTop - 22 - CGFloat(i) * 38 }

    private func verdictX(_ i: Int) -> CGFloat { Book.left + 20 + CGFloat(i) * (Book.width / 3) }

    private func legendX(_ i: Int) -> CGFloat { Book.left + 20 + CGFloat(i % 2) * (Book.width / 2) }

    private func legendY(_ i: Int) -> CGFloat { Book.figY + 66 - CGFloat(i / 2) * 48 }

    private func canvas(_ k: CGFloat, _ draw: @escaping (Sketch) -> Void) -> some View {
        Canvas { ctx, _ in draw(Sketch(ctx: ctx, u: k, mid: CGPoint(x: 0, y: Board.h * k))) }
            .frame(width: Board.w * k, height: Board.h * k)
            .allowsHitTesting(false)
    }

    private func fit(_ string: String, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ alignment: Alignment, _ color: UIColor, size: CGFloat = FontSize.small, id: String = "", _ k: CGFloat) -> some View {
        boardText(string, x, top, w, alignment, color, size: size, id: id, k: k)
    }

    private func legend(_ k: CGFloat, _ words: [String]) -> some View {
        ZStack {
            canvas(k) { s in
                for (i, zone) in InfobookCopy.flashLegendZones.enumerated() {
                    s.rect(legendX(i), legendY(i), 30, 30, Theme.flash(zone).color, radius: 6)
                    s.flashMark(zone, legendX(i) + 15, legendY(i) + 15, 7, Theme.bg.color)
                }
            }
            ForEach(Array(words.enumerated()), id: \.offset) { i, word in
                fit(word, legendX(i) + 42, legendY(i) + 15 + FontSize.small * 0.35, Book.width / 2 - 80, .leading, Theme.text, k)
            }
        }
    }

    @ViewBuilder
    private func figure(_ figure: InfoFigure, _ k: CGFloat) -> some View {
        let c = copy
        switch figure {
        case .splits:
            canvas(k) { s in
                s.rect(Book.left + 30, Book.figY + 92, Book.width - 60, 10, Theme.track.color, radius: 5)
                s.rect(Book.left + 28, Book.figY + 70, 4, 54, Theme.text.color)
                for i in c.splitMarks.indices {
                    s.rect(splitX(i) - 2, Book.figY + 80, 4, 34, (i == c.splitMarks.count - 1 ? Theme.accent : Theme.muted).color)
                }
            }
            ForEach(c.splitMarks.indices, id: \.self) { i in
                let x = splitX(i)
                let last = i == c.splitMarks.count - 1
                let w: CGFloat = 220
                let (bx, align): (CGFloat, Alignment) = i == 0 ? (x - 2, .leading) : last ? (x + 2 - w, .trailing) : (x - w / 2, .center)
                fit(c.splitNames[i], bx, Book.figTop - 18, w, align, last ? Theme.accent : Theme.muted, k)
                fit(c.splitTimes[i], bx, Book.figY + 62, w, align, last ? Theme.accent : Theme.text, size: FontSize.ui, id: "infobookSplit\(i)", k)
            }
        case .lamps:
            canvas(k) { s in
                for i in 0..<ShiftLights.lamps { s.circle(lampX(i), Book.figY + 100, Book.lampR, Theme.shiftLamps[i].color) }
                s.star(Book.limiterX, Book.figY + 100, 16, Theme.stateRisk.color)
                s.rect(Book.left + 450, Book.figY + 20, 2, Book.figH - 40, Theme.shade2.color)
            }
            fit(c.lampsLabel, Book.left + 20, Book.figTop - 14, 400, .leading, Theme.muted, k)
            ForEach(0..<ShiftLights.lamps, id: \.self) { i in
                fit(String(i + 1), lampX(i) - 30, Book.figY + 100 + FontSize.ui * 0.35, 60, .center, Theme.bg, size: FontSize.ui, k)
                fit(c.lampRpm[i], lampX(i) - 40, Book.figY + 50, 80, .center, i == ShiftLights.lamps - 1 ? Theme.text : Theme.muted, id: "infobookLamp\(i)", k)
            }
            fit(c.limiterText, Book.limiterX - 90, Book.figY + 50, 180, .center, Theme.stateRisk, id: "infobookLimiter", k)
            let x = Book.left + 474
            fit(c.halfTitle, x, Book.figTop - 14, Book.right - 20 - x, .leading, Theme.muted, k)
            fit(c.halfAuto, x, Book.figTop - 56, 200, .leading, Theme.text, k)
            fit(c.halfAutoTime, Book.right - 160, Book.figTop - 56, 140, .trailing, Theme.text, id: "infobookHalfAuto", k)
            fit(c.halfLamps, x, Book.figTop - 96, 200, .leading, Theme.text, k)
            fit(c.halfLampsTime, Book.right - 160, Book.figTop - 96, 140, .trailing, Theme.text, id: "infobookHalfLamps", k)
            fit(c.autoSlower, x, Book.figTop - 140, Book.right - 20 - x, .leading, Theme.accent2, id: "infobookAutoSlower", k)
        case .flashBar:
            canvas(k) { s in
                let w = (Book.width - 40) / CGFloat(c.flashZones.count)
                for (i, zone) in c.flashZones.enumerated() {
                    let x = Book.left + 20 + CGFloat(i) * w
                    s.rect(x + 2, Book.figTop - 66, w - 4, 46, Theme.flash(zone).color)
                    s.flashMark(zone, x + w / 2, Book.figTop - 43, 8, Theme.bg.color)
                }
            }
            legend(k, c.flashLegend)
        case .gearboxScale:
            canvas(k) { s in
                let g = c.gearbox
                let x0 = Book.left + 20
                let w = Book.width - 40
                let y0 = Book.figTop - 66
                s.rect(x0, y0, w * CGFloat(c.gearBlueStart), 46, Theme.flash(.grey).color)
                s.rect(x0 + w * CGFloat(c.gearBlueStart), y0, w * CGFloat(g.redStart - c.gearBlueStart), 46, Theme.flash(.blue).color)
                s.rect(x0 + w * CGFloat(c.gearPurpleStart), y0, w * CGFloat(g.purpleWidth), 46, Theme.flash(.purple).color)
                s.rect(x0 + w * CGFloat(g.redStart), y0, w * CGFloat(g.redWidth), 46, Theme.flash(.red).color)
                s.flashMark(.grey, x0 + w * CGFloat(c.gearBlueStart / 2), y0 + 23, 10, Theme.bg.color)
                s.flashMark(.blue, x0 + w * CGFloat((c.gearBlueStart + c.gearPurpleStart) / 2), y0 + 23, 10, Theme.bg.color)
                s.flashMark(.purple, x0 + w * CGFloat(c.gearPurpleStart + g.purpleWidth / 2), y0 + 23, 8, Theme.bg.color)
                s.flashMark(.red, x0 + w * CGFloat(g.redStart + g.redWidth / 2), y0 + 23, 9, Theme.bg.color)
            }
            legend(k, c.gearLegend)
        case .suspension:
            canvas(k) { s in
                for i in 0..<4 {
                    let cx = suspensionX(i)
                    s.rect(cx - Book.tile / 2, Book.figTop - 14 - Book.tile, Book.tile, Book.tile, Theme.track.color, radius: 14)
                    s.suspensionIcon(i, cx, Book.figTop - 14 - Book.tile / 2)
                }
                s.rect(Book.left + 20, Book.figY + 62, Book.width - 40, 2, Theme.shade2.color)
            }
            ForEach(0..<4, id: \.self) { i in
                let room = (Book.width - 40) / 4 - 16
                fit(c.suspensionLabels[i], suspensionX(i) - room / 2, Book.figY + 94, room, .center, Theme.muted, k)
            }
            fit(c.sixtyNow, Book.left + 20, Book.figY + 44, Book.width / 2 - 30, .leading, Theme.text, id: "infobookSixtyNow", k)
            fit(c.sixtyAtLimit, Book.left + Book.width / 2, Book.figY + 44, Book.width / 2 - 20, .trailing, Theme.accent, id: "infobookSixtyLimit", k)
        case .tiers:
            canvas(k) { s in
                s.rect(Book.left + 420, Book.figY + 20, 2, Book.figH - 40, Theme.shade2.color)
                for i in 0..<3 {
                    let cx = Book.left + 70 + CGFloat(i) * 130
                    s.rect(cx - Book.tile / 2, Book.figTop - 24 - Book.tile, Book.tile, Book.tile, Theme.track.color, radius: 14)
                }
                s.polygon([(Book.left + 700, Book.figTop - 48), (Book.left + 700, Book.figTop - 72), (Book.left + 716, Book.figTop - 60)], Theme.muted.color)
            }
            ForEach(Array([PartTier.common, .rare, .epic].enumerated()), id: \.offset) { i, tier in
                let cx = Book.left + 70 + CGFloat(i) * 130
                let side = TierMark.side * 1.4
                TierMark(tier: tier).at(cx - side / 2, Book.figTop - 24 - Book.tile / 2 - side / 2, side, side, k: k)
                fit(c.tierWords[i], cx - 65, Book.figY + 50, 130, .center, Theme.tier(tier), k)
            }
            ForEach(0..<Swift.min(c.partsNeeded, 5), id: \.self) { i in
                PartIcon(slot: "ecu", ink: Theme.tierCommon, bg: Theme.bg)
                    .at(Book.left + 480 + CGFloat(i) * 46 - PartIcon.side / 2, Book.figTop - 60 - PartIcon.side / 2, PartIcon.side, PartIcon.side, k: k)
            }
            PartIcon(slot: "ecu", ink: Theme.tierRare, bg: Theme.bg)
                .at(Book.left + 760 - PartIcon.side / 2, Book.figTop - 60 - PartIcon.side / 2, PartIcon.side, PartIcon.side, k: k)
            fit(c.mergeText, Book.left + 520, Book.figY + 50, 200, .center, Theme.text, id: "infobookMerge", k)
        case .campaign:
            canvas(k) { s in
                for i in c.bosses.indices {
                    let cy = kingTop(i) - 12
                    let boss = c.bosses[i]
                    s.circle(Book.left + 34, cy, boss ? 12 : 9, (boss ? Theme.accent2 : Theme.accent).color)
                    if i > 0 { s.rect(Book.left + 33, cy + 12, 2, 14, Theme.shade2.color) }
                }
                s.rect(Book.left + 500, Book.figY + 20, 2, Book.figH - 40, Theme.shade2.color)
                s.thermometer(Book.left + 560, Book.figY + 50, 80, Theme.accent2.color)
            }
            ForEach(c.kingNames.indices, id: \.self) { i in
                fit(c.kingNames[i], Book.left + 60, kingTop(i), 300, .leading, Theme.text, id: "infobookKing\(i)", k)
                fit(c.kingDistances[i], Book.left + 370, kingTop(i), 100, .trailing, Theme.muted, k)
            }
            fit(c.heatHot, Book.left + 610, Book.figTop - 50, Book.right - Book.left - 630, .leading, Theme.accent2, id: "infobookHeatHot", k)
            fit(c.heatCool, Book.left + 610, Book.figTop - 96, Book.right - Book.left - 630, .leading, Theme.muted, k)
        case .verdicts:
            ForEach(Array(InfobookCopy.verdicts.enumerated()), id: \.offset) { i, verdict in
                VerdictIcon(verdict: verdict).at(verdictX(i) + 20 - 15, Book.figY + Book.figH / 2 - 15, 30, 30, k: k)
                fit(c.verdictWords[i], verdictX(i) + 52, Book.figY + Book.figH / 2 + 26, Book.width / 3 - 70, .leading, verdictColor(verdict), k)
                fit(c.verdictNotes[i], verdictX(i) + 52, Book.figY + Book.figH / 2 - 8, Book.width / 3 - 70, .leading, Theme.muted, id: "infobookVerdict\(i)", k)
            }
        }
    }
}

struct HelpKey: View {
    static let x: CGFloat = 250
    static let y: CGFloat = 636
    static let side: CGFloat = 60

    let k: CGFloat
    var id = "help"
    let action: () -> Void

    var body: some View {
        ZStack {
            Capsule().fill(Theme.accent.color)
            Capsule().fill(Theme.track.color).padding(3 * k)
            gameText("?", FontName.bold, FontSize.ui, Theme.accent, k: k)
        }
        .pressable(id: id, label: "?", action: action)
    }
}

struct OpenInfobook {
    var allowed = false
    var shown = false
    let open: (InfoPage, Int?) -> Void

    func callAsFunction(_ page: InfoPage, carIndex: Int? = nil) { open(page, carIndex) }
}

private struct OpenInfobookKey: EnvironmentKey {
    static let defaultValue = OpenInfobook { _, _ in }
}

extension EnvironmentValues {
    var openInfobook: OpenInfobook {
        get { self[OpenInfobookKey.self] }
        set { self[OpenInfobookKey.self] = newValue }
    }
}
