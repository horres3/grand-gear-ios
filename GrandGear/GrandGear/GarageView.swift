import GrandGearSim
import SwiftUI

struct Coin: View {
    private static let rings: [CGFloat] = [1, 0.5, 0.22]

    var face = Theme.accent2
    var hole = Theme.bg

    var body: some View {
        Canvas { ctx, size in
            let radius = Swift.min(size.width, size.height) / 2
            for (index, share) in Coin.rings.enumerated() {
                let r = radius * share
                let ring = CGRect(x: size.width / 2 - r, y: size.height / 2 - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: ring), with: .color((index == 1 ? hole : face).color))
            }
        }
    }
}

struct PartIcon: View {
    static let side: CGFloat = 44

    let slot: String
    let ink: UIColor
    let bg: UIColor

    var body: some View {
        Canvas { ctx, size in
            let u = size.width / PartIcon.side
            let centre = PartIcon.side / 2
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: (centre + x) * u, y: (centre - y) * u)
            }
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UIColor) {
                ctx.fill(Path(CGRect(x: (centre + x) * u, y: (centre - y - h) * u, width: w * u, height: h * u)), with: .color(color.color))
            }
            func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: UIColor) {
                let disc = CGRect(x: (centre + x - r) * u, y: (centre - y - r) * u, width: r * 2 * u, height: r * 2 * u)
                ctx.fill(Path(ellipseIn: disc), with: .color(color.color))
            }
            switch slot {
            case "ecu":
                rect(-14, -14, 28, 28, ink)
                for pin in [-1, 0, 1] as [CGFloat] {
                    rect(pin * 9 - 1.5, 14, 3, 7, ink)
                    rect(pin * 9 - 1.5, -21, 3, 7, ink)
                    rect(14, pin * 9 - 1.5, 7, 3, ink)
                    rect(-21, pin * 9 - 1.5, 7, 3, ink)
                }
                rect(-10, -10, 20, 20, bg)
                rect(-5, -5, 10, 10, ink)
            case "gearbox":
                circle(0, 0, 15, ink)
                for tooth in 0..<8 {
                    let angle = CGFloat(tooth) * .pi / 4
                    circle(cos(angle) * 17, sin(angle) * 17, 4, ink)
                }
                circle(0, 0, 9, bg)
                circle(0, 0, 4, ink)
            default:
                var coil = Path()
                var y: CGFloat = -18
                var left = true
                while y < 18 {
                    coil.move(to: point(left ? -13 : 13, y))
                    coil.addLine(to: point(left ? 13 : -13, y + 7))
                    left.toggle()
                    y += 7
                }
                ctx.stroke(coil, with: .color(ink.color), lineWidth: 4 * u)
            }
        }
    }
}

struct GarageStage: View {
    static let floorY: CGFloat = 250
    static let carX: CGFloat = 100
    static let carScale: CGFloat = 1.5
    static let carW = CarArt.length * carScale
    private static let pillars = -2..<11
    private static let pillarStep: CGFloat = 150
    private static let pillarX: CGFloat = 40
    private static let pillarH: CGFloat = 330

    let art: CarArt

    var body: some View {
        Canvas { ctx, size in
            let k = size.height / Board.h
            let left = (size.width - Board.w * k) / 2
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: left + x * k, y: size.height - (y + h) * k, width: w * k, height: h * k)
            }
            func band(_ y: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: 0, y: size.height - (y + h) * k, width: size.width, height: h * k)
            }
            func fade(_ area: CGRect, bottom: UIColor, top: UIColor) {
                ctx.fill(
                    Path(area),
                    with: .linearGradient(
                        Gradient(colors: [top.color, bottom.color]),
                        startPoint: CGPoint(x: area.midX, y: area.minY),
                        endPoint: CGPoint(x: area.midX, y: area.maxY)
                    )
                )
            }
            fade(band(GarageStage.floorY, Board.h - GarageStage.floorY), bottom: Theme.sky2, top: Theme.bg)
            for pillar in GarageStage.pillars {
                let x = GarageStage.pillarX + CGFloat(pillar) * GarageStage.pillarStep
                ctx.fill(Path(rect(x, GarageStage.floorY, 3, GarageStage.pillarH)), with: .color(Theme.sky3.color))
            }
            fade(band(0, GarageStage.floorY), bottom: Theme.shade1, top: Theme.panel)
            ctx.fill(Path(band(GarageStage.floorY, 4)), with: .color(Theme.shade2.color))
            ctx.fill(
                Path(ellipseIn: rect(GarageStage.carX - 20, GarageStage.floorY - 14, GarageStage.carW + 40, 34)),
                with: .color(Theme.bg.color)
            )
            let origin = CGPoint(x: left + GarageStage.carX * k, y: size.height - GarageStage.floorY * k)
            ctx.withCGContext { cg in
                cg.translateBy(x: origin.x, y: origin.y)
                cg.scaleBy(x: GarageStage.carScale * k, y: -GarageStage.carScale * k)
                art.draw(in: cg, fillWells: false)
            }
        }
    }
}

struct BalancePill: View {
    let texts: Texts
    let balance: Int
    let x: CGFloat
    let w: CGFloat
    let k: CGFloat

    var body: some View {
        ZStack {
            Capsule().fill(Theme.shade2.color).at(x, 640, w, 52, k: k)
            Capsule().fill(Theme.panel.color).at(x + 2, 642, w - 4, 48, k: k)
            Coin().at(x + 16, 652, 28, 28, k: k)
            Text(texts.integer(balance))
                .font(.custom(FontName.bold, fixedSize: FontSize.ui * k))
                .foregroundColor(Theme.text.color)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .accessibilityIdentifier("balance")
                .at(x + 54, 644, w - 160, 44, k: k, alignment: .leading)
            Text(texts.get("grand_gear_garage_credits_label"))
                .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                .foregroundColor(Theme.muted.color)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .at(x + w - 106, 648, 90, 34, k: k, alignment: .trailing)
        }
    }
}

struct GarageView: View {
    private static let cardX: CGFloat = 20
    private static let cardY: CGFloat = 20
    private static let cardW: CGFloat = 330
    private static let cardH: CGFloat = 112
    private static let cardGap: CGFloat = 10
    private static let pillW: CGFloat = 112
    private static let pillH: CGFloat = 44
    private static let dialogX: CGFloat = 380
    private static let dialogY: CGFloat = 150
    private static let dialogW: CGFloat = 520
    private static let dialogH: CGFloat = 450
    private static let dialogTop = dialogY + dialogH
    private static let deltaNs: UInt64 = 2_000_000_000

    let data: GameData
    @ObservedObject var wallet: Wallet
    @Binding var carIndex: Int
    let stock: () -> Void
    let dyno: () -> Void
    let tune: (PartDef) -> Bool
    let flash: (PartDef) -> Bool
    let rig: (PartDef) -> Bool
    let gearbox: (PartDef) -> Bool
    let engine: () -> Void
    let back: () -> Void
    @State private var offer: BuyOffer?
    @State private var entry: PartDef?
    @State private var spent = 0
    @State private var spentText = ""
    @State private var plan: CoachShow?
    @State private var ironCue = false
    private let second = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var texts: Texts { data.texts }

    private var car: CarConfig { data.cars[carIndex].config }

    private func text(_ string: String, _ font: String, _ size: CGFloat, _ color: UIColor, k: CGFloat) -> some View {
        Text(string)
            .font(.custom(font, fixedSize: size * k))
            .foregroundColor(color.color)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
    }

    private func small(_ string: String, _ color: UIColor, k: CGFloat) -> some View {
        text(string, FontName.regular, FontSize.small, color, k: k)
    }

    private func tap(_ part: PartDef, onPill: Bool) {
        let economy = wallet.economy
        guard economy.owns(car.id) else { return }
        let have = economy.count(car.id, part.id)
        if onPill {
            if have < economy.config.maxStock { offer = BuyOffer(texts: texts, wallet: wallet, carId: car.id, part: part, hint: false) }
        } else if have > 0 {
            entry = part
        } else {
            offer = BuyOffer(texts: texts, wallet: wallet, carId: car.id, part: part, hint: true)
        }
    }

    private func confirm(_ offer: BuyOffer) {
        if case .bought(_, let price) = wallet.buy(offer.opId, carId: car.id, partId: offer.part.id) {
            Sounds.shared.play(.coins)
            spentText = "-" + texts.integer(price)
            spent += 1
        }
        self.offer = nil
        syncPrologue()
    }

    private var ecuIndex: Int { Garage.parts(wallet.economy.config).firstIndex { $0.slot == "ecu" } ?? 0 }

    private var ecuPart: PartDef { Garage.parts(wallet.economy.config)[ecuIndex] }

    private var haveConnector: Bool { wallet.economy.count(car.id, ecuPart.id) > 0 }

    private var spot: GarageSpot {
        if offer != nil { return .buyDialog }
        if let entry { return entry.slot == "ecu" ? .ecuDialog : .otherDialog }
        return .street
    }

    private var ironDue: Bool { EngineGate.open(wallet.campaign) && wallet.prologueStep == nil && spot == .street }

    private var cue: CoachPoint? {
        if wallet.prologueStep == nil {
            guard ironCue, spot == .street, wallet.economy.owns(car.id) else { return nil }
            return CoachPoint(target: "engine", key: "grand_gear_coach_engine_iron_go", part: 0, mode: .hint, skip: false)
        }
        guard let step = wallet.prologueStep, step != .plan, let cue = PrologueGuide.garage(step, spot, haveConnector: haveConnector) else { return nil }
        let target: String
        switch cue.target {
        case .connector: target = "part\(ecuIndex)"
        case .dialog: target = "garageDialog"
        case .novice: target = "enterNovice"
        case .dyno: target = "dyno"
        default: target = "garageBack"
        }
        let left = cue.target == .dialog || cue.target == .novice
        return CoachPoint(target: target, key: cue.key, arg: texts.integer(ecuPart.price), part: PrologueGuide.part(step), left: left)
    }

    private func syncPrologue() {
        guard let step = wallet.prologueStep else { return }
        if step == .buy, haveConnector { wallet.onboardingEvent(.connectorReady) }
        if let now = wallet.prologueStep, PrologueGuide.connectorLost(now, haveConnector: haveConnector, canAfford: wallet.economy.balance >= ecuPart.price) {
            wallet.onboardingEvent(.flashDone)
        }
    }

    private func nextPlan() {
        guard var show = plan else { return }
        if show.next() { wallet.onboardingEvent(.sceneDone) } else { plan = show }
    }

    private var noviceUseful: Bool { FlashBarGame.noviceUseful(current: data.flashShare[car.id] ?? 0, purple: data.flashBar.purpleShare) }

    private func enter(_ part: PartDef, master: Bool = true) {
        entry = nil
        let opened: Bool
        switch part.slot {
        case "ecu": opened = master ? tune(part) : flash(part)
        case "suspension": opened = rig(part)
        default: opened = gearbox(part)
        }
        if !opened { offer = BuyOffer(texts: texts, wallet: wallet, carId: car.id, part: part, hint: true) }
    }

    private func arrow(_ glyph: String, x: CGFloat, id: String, k: CGFloat, step: Int) -> some View {
        let count = data.cars.count
        return Plate(label: glyph, primary: false, fontName: FontName.bold, fontSize: FontSize.title, k: k)
            .pressable(id: id, label: glyph) { carIndex = (carIndex + count + step) % count }
            .at(x, 142, 110, 72, k: k)
    }

    @ViewBuilder
    private func card(_ index: Int, _ part: PartDef, k: CGFloat) -> some View {
        let economy = wallet.economy
        let x = GarageView.cardX + CGFloat(index) * (GarageView.cardW + GarageView.cardGap)
        let y = GarageView.cardY
        let owned = economy.owns(car.id)
        let have = economy.count(car.id, part.id)
        let full = have >= economy.config.maxStock
        let afford = owned && !full && economy.balance >= part.price
        let lit = owned && have > 0
        let name = texts.get(part.nameKey)
        let textX = x + 112
        let textW = GarageView.cardW - 124

        RoundedRectangle(cornerRadius: 20 * k).fill((lit ? Theme.accent : Theme.shade2).color)
            .at(x - 2, y - 2, GarageView.cardW + 4, GarageView.cardH + 4, k: k)
        RoundedRectangle(cornerRadius: 18 * k).fill(Theme.panel.color)
            .pressable(id: "part\(index)", label: name) { tap(part, onPill: false) }
            .at(x, y, GarageView.cardW, GarageView.cardH, k: k)
        Group {
            RoundedRectangle(cornerRadius: 14 * k).fill(Theme.track.color).at(x + 14, y + 24, 64, 64, k: k)
            PartIcon(slot: part.slot, ink: owned ? (have > 0 ? Theme.accent : Theme.muted) : Theme.shade2, bg: Theme.track)
                .at(x + 46 - PartIcon.side / 2, y + 56 - PartIcon.side / 2, PartIcon.side, PartIcon.side, k: k)
            Circle().fill(Theme.panel.color).at(x + 55, y + 65, 34, 34, k: k)
            Circle().fill((lit ? Theme.accent : Theme.shade2).color).at(x + 58, y + 68, 28, 28, k: k)
            small(name, owned ? Theme.text : Theme.muted, k: k)
                .at(textX, y + GarageView.cardH - 48, textW, 30, k: k, alignment: .leading)
            if owned {
                small("x\(Garage.shown(have))", have > 0 ? Theme.bg : Theme.text, k: k).at(x + 60, y + 72, 24, 20, k: k)
                small(texts.format("grand_gear_garage_stock", Garage.shown(have)), have > 0 ? Theme.accent : Theme.muted, k: k)
                    .accessibilityIdentifier("stock\(index)")
                    .at(textX, y + 24, textW - GarageView.pillW - 8, 30, k: k, alignment: .leading)
            } else {
                small(texts.get("grand_gear_garage_locked"), Theme.muted, k: k)
                    .accessibilityIdentifier("locked\(index)")
                    .at(textX, y + 24, textW, 30, k: k, alignment: .leading)
            }
        }
        .allowsHitTesting(false)
        if owned {
            let pillX = x + GarageView.cardW - GarageView.pillW - 12
            ZStack {
                RoundedRectangle(cornerRadius: 14 * k).fill((afford ? Theme.accent2 : Theme.shade2).color)
                if !afford { RoundedRectangle(cornerRadius: 12 * k).fill(Theme.track.color).padding(2 * k) }
                if full {
                    small(texts.get("grand_gear_garage_stock_max"), Theme.muted, k: k).padding(.horizontal, 10 * k)
                } else {
                    HStack(spacing: 6 * k) {
                        Coin(face: afford ? Theme.bg : Theme.muted, hole: afford ? Theme.accent2 : Theme.track)
                            .frame(width: 18 * k, height: 18 * k)
                        small(texts.integer(part.price), afford ? Theme.bg : Theme.muted, k: k)
                    }
                    .padding(.horizontal, 10 * k)
                }
            }
            .pressable(id: "buy\(index)", label: texts.integer(part.price), selected: afford) { tap(part, onPill: true) }
            .at(pillX, y + 12, GarageView.pillW, GarageView.pillH, k: k)
        }
    }

    private func row(_ key: String, _ value: String, top: CGFloat, big: Bool, color: UIColor, id: String, k: CGFloat) -> some View {
        let leftX = GarageView.dialogX + 40
        let width = GarageView.dialogW - 80
        return ZStack {
            small(texts.get(key), Theme.muted, k: k).at(leftX, top - 30, width / 2, 30, k: k, alignment: .leading)
            text(value, big ? FontName.bold : FontName.regular, big ? FontSize.ui : FontSize.small, color, k: k)
                .accessibilityIdentifier(id)
                .at(leftX + width / 2, top - 36, width / 2, 40, k: k, alignment: .trailing)
        }
    }

    @ViewBuilder
    private func dialogHead(_ part: PartDef, levels: Bool = false, k: CGFloat) -> some View {
        let x = GarageView.dialogX
        let y = GarageView.dialogY
        let top = GarageView.dialogTop
        let centre = x + GarageView.dialogW / 2
        let wide = GarageView.dialogW - 60

        RoundedRectangle(cornerRadius: 24 * k).fill(Theme.shade2.color).at(x - 2, y - 2, GarageView.dialogW + 4, GarageView.dialogH + 4, k: k)
        RoundedRectangle(cornerRadius: 22 * k).fill(Theme.panel.color).at(x, y, GarageView.dialogW, GarageView.dialogH, k: k)
        RoundedRectangle(cornerRadius: 16 * k).fill(Theme.track.color).at(centre - 36, top - 94, 72, 72, k: k)
        PartIcon(slot: part.slot, ink: Theme.accent2, bg: Theme.track)
            .at(centre - PartIcon.side / 2, top - 58 - PartIcon.side / 2, PartIcon.side, PartIcon.side, k: k)
        text(texts.get(part.nameKey), FontName.bold, FontSize.ui, Theme.text, k: k)
            .accessibilityIdentifier("offerName")
            .at(x + 30, top - 146, wide, 40, k: k)
        small(texts.get(part.descKey), Theme.muted, k: k).at(x + 30, top - 176, wide, 30, k: k, alignment: .leading)
        Theme.track.color.at(x + 30, top - 184, wide, 2, k: k)
        Plate(
            label: texts.get("grand_gear_garage_buy_cancel"), primary: false, fontName: levels ? FontName.regular : FontName.bold,
            fontSize: levels ? FontSize.small : FontSize.ui, k: k
        )
            .pressable(id: "buyCancel", label: texts.get("grand_gear_garage_buy_cancel")) {
                offer = nil
                entry = nil
            }
            .at(x + (levels ? 150 : 30), y + (levels ? 16 : 26), levels ? 220 : 210, levels ? 48 : 56, k: k)
        coachSpot("garageDialog", x - 2, y - 2, GarageView.dialogW + 4, GarageView.dialogH + 4, k: k)
    }

    @ViewBuilder
    private func levelDialog(_ part: PartDef, k: CGFloat) -> some View {
        let x = GarageView.dialogX
        let y = GarageView.dialogY
        let top = GarageView.dialogTop
        let novice = texts.get("grand_gear_garage_enter_novice")
        let master = texts.get("grand_gear_garage_enter_master")
        let useful = noviceUseful

        dialogHead(part, levels: true, k: k)
        text(texts.get("grand_gear_garage_enter_text"), FontName.bold, FontSize.ui, Theme.accent2, k: k)
            .accessibilityIdentifier("enterText")
            .at(x + 30, top - 245, GarageView.dialogW - 60, 40, k: k)
        row("grand_gear_garage_buy_stock", Garage.spending(wallet.economy.count(car.id, part.id)), top: top - 246, big: false, color: Theme.accent, id: "enterStock", k: k)
        boardText(
            useful ? texts.format("grand_gear_garage_enter_limit", DynoWords(texts: texts).whole(data.flashBar.purpleShare * 100)) : texts.get("grand_gear_garage_enter_no_gain"),
            x + 30, y + 164, 220, .center, useful ? Theme.accent : Theme.muted, id: "enterNoviceNote", k: k
        )
        boardText(texts.format("grand_gear_garage_enter_limit", "100"), x + 270, y + 164, 220, .center, Theme.accent, id: "enterMasterNote", k: k)
        if useful {
            boardKey(novice, x + 30, y + 76, 220, 60, primary: true, id: "enterNovice", k: k) { enter(part, master: false) }
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 16 * k).fill(Theme.panel.color)
                text(novice, FontName.bold, FontSize.ui, Theme.muted, k: k)
            }
            .accessibilityElement()
            .accessibilityLabel(novice)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("enterNovice")
            .at(x + 30, y + 76, 220, 60, k: k)
        }
        Plate(label: master, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .pressable(id: "enterMaster", label: master) { enter(part) }
            .at(x + 270, y + 76, 220, 60, k: k)
        coachSpot("enterNovice", x + 30, y + 76, 220, 60, k: k)
    }

    @ViewBuilder
    private func enterDialog(_ part: PartDef, k: CGFloat) -> some View {
        let x = GarageView.dialogX
        let top = GarageView.dialogTop
        let enter = texts.get("grand_gear_garage_enter_confirm")

        dialogHead(part, k: k)
        text(texts.get("grand_gear_garage_enter_text"), FontName.bold, FontSize.ui, Theme.accent2, k: k)
            .accessibilityIdentifier("enterText")
            .at(x + 30, top - 255, GarageView.dialogW - 60, 40, k: k)
        row("grand_gear_garage_buy_stock", Garage.spending(wallet.economy.count(car.id, part.id)), top: top - 281, big: false, color: Theme.accent, id: "enterStock", k: k)
        Plate(label: enter, primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .pressable(id: "enterConfirm", label: enter, selected: true) { self.enter(part) }
            .at(x + 260, GarageView.dialogY + 26, 230, 56, k: k)
    }

    @ViewBuilder
    private func dialog(_ offer: BuyOffer, k: CGFloat) -> some View {
        let x = GarageView.dialogX
        let y = GarageView.dialogY
        let top = GarageView.dialogTop

        dialogHead(offer.part, k: k)
        Coin().at(x + GarageView.dialogW - 181, top - 226, 22, 22, k: k)
        row("grand_gear_garage_buy_price", offer.price, top: top - 203, big: true, color: Theme.text, id: "offerPrice", k: k)
        row("grand_gear_garage_buy_balance", offer.balance, top: top - 243, big: false, color: Theme.text, id: "offerBalance", k: k)
        if let after = offer.after {
            row("grand_gear_garage_buy_after", after, top: top - 279, big: true, color: Theme.accent, id: "offerAfter", k: k)
        }
        if let missing = offer.missing {
            Warning().fill(Theme.stateEdge.color, style: FillStyle(eoFill: true)).at(x + 35, top - 304, 26, 23, k: k)
            small(missing, Theme.stateEdge, k: k)
                .accessibilityIdentifier("offerMissing")
                .at(x + 80, top - 311, GarageView.dialogW - 120, 30, k: k, alignment: .leading)
        }
        row("grand_gear_garage_buy_stock", offer.stock, top: top - 319, big: false, color: offer.canBuy ? Theme.accent : Theme.text, id: "offerStock", k: k)
        if offer.hint {
            small(texts.get("grand_gear_garage_buy_hint"), Theme.accent2, k: k)
                .at(x + 40, top - 375, GarageView.dialogW - 80, 30, k: k, alignment: .leading)
        }
        let buy = texts.get("grand_gear_garage_buy_confirm")
        if offer.canBuy {
            Plate(label: buy, primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .pressable(id: "buyConfirm", label: buy, selected: true) { confirm(offer) }
                .at(x + 260, y + 26, 230, 56, k: k)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 16 * k).fill(Theme.panel.color)
                text(buy, FontName.bold, FontSize.ui, Theme.muted, k: k)
            }
            .accessibilityElement()
            .accessibilityLabel(buy)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("buyConfirm")
            .at(x + 260, y + 26, 230, 56, k: k)
        }
    }

    @ViewBuilder
    private func specs(k: CGFloat) -> some View {
        let rows = Garage.specs(texts, data.built(carIndex))
        RoundedRectangle(cornerRadius: 20 * k).fill(Theme.panel.color).at(830, 330, 420, 290, k: k)
        Theme.accent.color.at(830, 590, 6, 30, k: k)
        text(texts.get("grand_gear_garage_stats_title"), FontName.bold, FontSize.ui, Theme.muted, k: k)
            .at(856, 574, 370, 40, k: k, alignment: .leading)
        ForEach(rows.indices, id: \.self) { i in
            let y = 560 - CGFloat(i) * 48
            small(rows[i].label, Theme.muted, k: k).at(856, y - 30, 180, 30, k: k, alignment: .leading)
            text(rows[i].value, FontName.bold, FontSize.ui, Theme.text, k: k)
                .accessibilityIdentifier("spec\(i)")
                .at(1036, y - 34, 190, 40, k: k, alignment: .trailing)
        }
    }

    @ViewBuilder
    private func engineButton(k: CGFloat) -> some View {
        let open = EngineGate.open(wallet.campaign)
        let owned = wallet.economy.owns(car.id)
        let badge = EngineGate.badge(open, wallet.workshop, nowMs: wallet.now)
        let enabled = open && owned
        let title = texts.get("grand_gear_engine_title")
        let note = !open ? texts.get("grand_gear_garage_engine_locked") : !owned ? "" : badge.leftMs.map(ShopClock.text) ?? (badge.ready ? texts.get("grand_gear_garage_engine_ready") : "")
        Plate(label: note.isEmpty ? title : "", primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k, enabled: enabled)
            .pressable(id: "engine", label: title) { if enabled { engine() } }
            .at(1090, 200, 160, 90, k: k)
        coachSpot("engine", 1090, 200, 160, 90, k: k)
        if !note.isEmpty {
            text(title, FontName.bold, FontSize.ui, enabled ? Theme.text : Theme.muted, k: k).allowsHitTesting(false).at(1098, 238, 144, 41, k: k)
            small(note, open ? Theme.accent2 : Theme.muted, k: k).accessibilityIdentifier("engineNote").allowsHitTesting(false).at(1098, 209, 144, 31, k: k)
        }
        if badge.ready && owned {
            Circle().fill(Theme.bg.color).allowsHitTesting(false).at(1229, 271, 34, 34, k: k)
            Circle().fill(Theme.accent2.color).accessibilityIdentifier("engineBadge").allowsHitTesting(false).at(1234, 276, 24, 24, k: k)
        }
    }

    private func board(k: CGFloat) -> some View {
        let parts = Garage.parts(wallet.economy.config)
        let middle = GarageStage.carX + GarageStage.carW / 2
        let backLabel = texts.get("grand_gear_common_button_back")
        return ZStack {
            Plate(label: backLabel, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .pressable(id: "garageBack", label: backLabel, action: back)
                .at(30, 636, 200, 60, k: k)
            coachSpot("garageBack", 30, 636, 200, 60, k: k)
            text(car.name, FontName.bold, FontSize.title, Theme.text, k: k)
                .accessibilityIdentifier("garageCar")
                .at(middle - 190, 634, 380, 64, k: k)
            arrow("<", x: GarageStage.carX, id: "garagePrev", k: k, step: -1)
            arrow(">", x: GarageStage.carX + GarageStage.carW - 110, id: "garageNext", k: k, step: 1)
            ForEach(data.cars.indices, id: \.self) { i in
                let on = i == carIndex
                let r: CGFloat = on ? 9 : 7
                Circle().fill((on ? Theme.accent : Theme.track).color)
                    .at(middle + (CGFloat(i) - CGFloat(data.cars.count - 1) / 2) * 34 - r, 178 - r, r * 2, r * 2, k: k)
            }
            BalancePill(texts: texts, balance: wallet.balance, x: 1000, w: 250, k: k)
            if !spentText.isEmpty {
                text(spentText, FontName.bold, FontSize.ui, Theme.accent2, k: k)
                    .at(790, 644, 200, 44, k: k, alignment: .trailing)
            }
            ForEach(parts.indices, id: \.self) { i in
                card(i, parts[i], k: k)
                coachSpot("part\(i)", GarageView.cardX + CGFloat(i) * (GarageView.cardW + GarageView.cardGap), GarageView.cardY, GarageView.cardW, GarageView.cardH, k: k)
            }
            Plate(label: texts.get("grand_gear_garage_button_stock"), primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .pressable(id: "stock", label: texts.get("grand_gear_garage_button_stock"), action: stock)
                .at(1050, GarageView.cardY, 210, GarageView.cardH, k: k)
            specs(k: k)
            let dynoLabel = texts.get("grand_gear_garage_button_dyno")
            Plate(label: dynoLabel, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .pressable(id: "dyno", label: dynoLabel) { if wallet.economy.owns(car.id) { dyno() } }
                .at(830, 200, 250, 90, k: k)
            coachSpot("dyno", 830, 200, 250, 90, k: k)
            engineButton(k: k)
        }
        .frame(width: Board.w * k, height: Board.h * k)
    }

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let k = (geo.size.height + insets.top + insets.bottom) / Board.h
            ZStack {
                GarageStage(art: data.cars[carIndex].art).ignoresSafeArea()
                board(k: k)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(edges: .vertical)
                if offer != nil || entry != nil {
                    Theme.dim.color.ignoresSafeArea()
                    ZStack {
                        if let offer { dialog(offer, k: k) }
                        if let entry {
                            if entry.slot == "ecu" { levelDialog(entry, k: k) } else { enterDialog(entry, k: k) }
                        }
                    }
                        .frame(width: Board.w * k, height: Board.h * k)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .ignoresSafeArea(edges: .vertical)
                }
            }
        }
        .coachPoint(cue, texts: texts) { wallet.onboardingEvent(.skip) }
        .rayOnce(.engineIron, .engineScene, wallet: wallet, texts: texts, active: ironDue) { ironCue = true }
        .overlay {
            if wallet.prologueStep == .plan, let plan {
                CoachLayer(show: plan, texts: texts, skip: { wallet.onboardingEvent(.skip) }, next: nextPlan)
            }
        }
        .background(Theme.bg.color.ignoresSafeArea())
        .onAppear {
            guard let step = wallet.prologueStep else { return }
            if let i = GameData.carIds.firstIndex(of: wallet.campaign.config.playerCar) { carIndex = i }
            if step == .plan { plan = CoachShow(.plan, arg: texts.integer(ecuPart.price), prologuePart: PrologueGuide.part(.plan), skip: true) }
            syncPrologue()
        }
        .onReceive(second) { _ in if EngineGate.open(wallet.campaign) { wallet.tick() } }
        .task(id: spent) {
            guard !spentText.isEmpty else { return }
            try? await Task.sleep(nanoseconds: GarageView.deltaNs)
            if !Task.isCancelled { spentText = "" }
        }
    }
}

struct Warning: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        path.addRect(CGRect(x: rect.midX - rect.width * 0.06, y: rect.minY + rect.height * 0.3, width: rect.width * 0.12, height: rect.height * 0.42))
        path.addEllipse(in: CGRect(x: rect.midX - rect.width * 0.07, y: rect.minY + rect.height * 0.78, width: rect.width * 0.14, height: rect.width * 0.14))
        return path
    }
}
