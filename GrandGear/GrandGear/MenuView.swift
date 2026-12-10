import GrandGearSim
import SwiftUI

struct MenuCard {
    static let minShare = 0.04

    let name: String
    let specs: String
    let values: [String]
    let shares: [Double]

    init(data: GameData, index: Int) {
        let entry = data.cars[index]
        let car = entry.config
        let texts = data.texts
        name = car.name
        specs = texts.format(
            "grand_gear_menu_car_specs",
            String(Int(car.body.massKg)),
            car.body.drivetrain.rawValue,
            texts.plural("grand_gear_menu_car_gears", car.transmission.gearRatios.count)
        )
        values = [
            texts.format("grand_gear_garage_stats_torque_value", String(Int(entry.peakTorqueNm.rounded()))),
            texts.format("grand_gear_garage_stats_mass_value", String(Int(car.body.massKg))),
            texts.format("grand_gear_garage_stats_redline_value", String(Int(car.engine.redlineRpm))),
        ]
        let bestTorque = data.cars.map(\.peakTorqueNm).max() ?? 1
        let bestMass = data.cars.map(\.config.body.massKg).max() ?? 1
        let bestRedline = data.cars.map(\.config.engine.redlineRpm).max() ?? 1
        shares = [entry.peakTorqueNm / bestTorque, car.body.massKg / bestMass, car.engine.redlineRpm / bestRedline]
            .map { Swift.min(1, Swift.max(MenuCard.minShare, $0)) }
    }

    static func metres(_ texts: Texts, _ distanceM: Double) -> String {
        texts.format("grand_gear_menu_distance_m", String(Int(distanceM.rounded())))
    }
}

enum Board {
    static let w: CGFloat = 1280
    static let h: CGFloat = 720
}

extension View {
    func at(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, k: CGFloat, alignment: Alignment = .center) -> some View {
        frame(width: w * k, height: h * k, alignment: alignment)
            .position(x: (x + w / 2) * k, y: (Board.h - y - h / 2) * k)
    }

    func pressable(id: String, label: String, selected: Bool = false, silent: Bool = false, action: @escaping () -> Void) -> some View {
        let press = {
            if !silent { Sounds.shared.play(.click) }
            action()
        }
        return modifier(OnPress { if $0 { press() } })
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, press)
            .accessibilityIdentifier(id)
    }
}

struct Panel: View {
    let k: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: 12 * k)
            .fill(Theme.panel.color)
            .overlay(RoundedRectangle(cornerRadius: 12 * k).strokeBorder(Theme.track.color, lineWidth: 2 * k))
    }
}

struct CarStage: View {
    static let w: CGFloat = 708
    static let h: CGFloat = 448
    private static let floorH: CGFloat = 122
    private static let stripeW: CGFloat = 44
    private static let stripeLean: CGFloat = 56
    private static let carW: CGFloat = 600
    private static let carY: CGFloat = 50
    private static let shadow = CGRect(x: 38, y: 38, width: 632, height: 30)

    let art: CarArt

    var body: some View {
        Canvas { ctx, size in
            let u = size.width / CarStage.w
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: x * u, y: size.height - (y + h) * u, width: w * u, height: h * u)
            }
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * u, y: size.height - y * u)
            }
            let wall = rect(0, CarStage.floorH, CarStage.w, CarStage.h - CarStage.floorH)
            ctx.fill(
                Path(wall),
                with: .linearGradient(
                    Gradient(colors: [Theme.panel.color, Theme.bg.color]),
                    startPoint: CGPoint(x: wall.midX, y: wall.minY),
                    endPoint: CGPoint(x: wall.midX, y: wall.maxY)
                )
            )
            ctx.fill(Path(rect(0, 0, CarStage.w, CarStage.floorH)), with: .color(Theme.shade1.color))
            var x: CGFloat = 0
            while x < CarStage.w {
                var stripe = Path()
                stripe.move(to: point(x, 0))
                stripe.addLine(to: point(x + CarStage.stripeW, 0))
                stripe.addLine(to: point(x + CarStage.stripeW + CarStage.stripeLean, CarStage.floorH))
                stripe.addLine(to: point(x + CarStage.stripeLean, CarStage.floorH))
                stripe.closeSubpath()
                ctx.fill(stripe, with: .color(Theme.track.color))
                x += CarStage.stripeW * 2
            }
            let shadow = CarStage.shadow
            ctx.fill(Path(ellipseIn: rect(shadow.minX, shadow.minY, shadow.width, shadow.height)), with: .color(Theme.bg.color))
            let scale = CarStage.carW / CarArt.length * u
            let origin = point((CarStage.w - CarStage.carW) / 2, CarStage.carY)
            ctx.withCGContext { cg in
                cg.translateBy(x: origin.x, y: origin.y)
                cg.scaleBy(x: scale, y: -scale)
                art.draw(in: cg)
            }
        }
    }
}

struct MenuView: View {
    private static let leftX: CGFloat = 40
    private static let leftW: CGFloat = 460
    private static let headH: CGFloat = 36
    private static let carPanelY: CGFloat = 500
    private static let carPanelH: CGFloat = 116
    private static let distancePanelY: CGFloat = 316
    private static let rewardPanelY: CGFloat = 196
    private static let rewardPanelH: CGFloat = 104
    private static let rowH: CGFloat = 66
    private static let stageX: CGFloat = 532
    private static let stageY: CGFloat = 168
    private static let statY: CGFloat = 40
    private static let statH: CGFloat = 112
    private static let statGap: CGFloat = 16
    private static let stats = 3
    private static let mark: CGFloat = 16
    private static let statLabels = ["grand_gear_menu_stat_torque", "grand_gear_menu_stat_mass", "grand_gear_menu_stat_redline"]

    let data: GameData
    @ObservedObject var wallet: Wallet
    @Binding var carIndex: Int
    @Binding var mile: Bool
    let garage: () -> Void
    let rewards: () -> Void
    let settings: () -> Void
    let track: () -> Void
    let start: () -> Void
    @State private var keys = CoachShow(.keys, prologuePart: PrologueGuide.part(.keys), top: true, skip: true)

    private var texts: Texts { data.texts }

    private var cue: CoachPoint? {
        guard let step = wallet.prologueStep, let hub = PrologueGuide.hub(step) else { return nil }
        return CoachPoint(target: hub.target == .track ? "track" : "garage", key: hub.key, part: PrologueGuide.part(step))
    }

    private func nextKeys() {
        var show = keys
        if show.next() { wallet.onboardingEvent(.sceneDone) } else { keys = show }
    }

    private func text(_ string: String, _ font: String, _ size: CGFloat, _ color: UIColor, k: CGFloat) -> some View {
        Text(string)
            .font(.custom(font, fixedSize: size * k))
            .foregroundColor(color.color)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
    }

    private func head(_ key: String, top: CGFloat, k: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Theme.track.color
            text(texts.get(key), FontName.regular, FontSize.small, Theme.muted, k: k).padding(.leading, 16 * k)
        }
        .at(MenuView.leftX + 2, top - MenuView.headH, MenuView.leftW - 4, MenuView.headH - 2, k: k)
    }

    private func row(_ key: String, _ distanceM: Double, y: CGFloat, on: Bool, id: String, k: CGFloat, pick: @escaping () -> Void) -> some View {
        HStack(spacing: 16 * k) {
            ZStack {
                Rectangle().fill((on ? Theme.bg : Theme.muted).color)
                if !on { Rectangle().fill(Theme.panel.color).padding(3 * k) }
            }
            .frame(width: MenuView.mark * k, height: MenuView.mark * k)
            text(texts.get(key), FontName.bold, FontSize.ui, on ? Theme.bg : Theme.text, k: k)
            Spacer(minLength: 8 * k)
            text(MenuCard.metres(texts, distanceM), FontName.regular, FontSize.small, on ? Theme.bg : Theme.muted, k: k)
        }
        .padding(.horizontal, 20 * k)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background((on ? Theme.accent : Theme.panel).color)
        .pressable(id: id, label: texts.get(key), selected: on, action: pick)
        .at(MenuView.leftX + 2, y + 2, MenuView.leftW - 4, MenuView.rowH - 2, k: k)
    }

    private func arrow(_ glyph: String, x: CGFloat, id: String, k: CGFloat, step: Int) -> some View {
        let count = data.cars.count
        return ZStack(alignment: step < 0 ? .bottomLeading : .bottomTrailing) {
            Color.clear
            Plate(label: glyph, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .frame(width: 60 * k, height: 56 * k)
                .padding(12 * k)
        }
        .pressable(id: id, label: glyph) { carIndex = (carIndex + count + step) % count }
        .at(x, MenuView.carPanelY, MenuView.leftW / 2, MenuView.carPanelH - MenuView.headH, k: k)
    }

    private func rewardRow(_ key: String, _ value: String, _ color: UIColor, y: CGFloat, id: String, k: CGFloat) -> some View {
        HStack(spacing: 12 * k) {
            text(texts.get(key), FontName.regular, FontSize.small, Theme.muted, k: k)
            Spacer(minLength: 0)
            text(value, FontName.regular, FontSize.small, color, k: k).accessibilityIdentifier(id)
        }
        .at(MenuView.leftX + 18, y, MenuView.leftW - 36, 32, k: k)
    }

    private func board(k: CGFloat) -> some View {
        let card = MenuCard(data: data, index: carIndex)
        let reward = RewardLine(texts: texts, amount: wallet.nextRaceReward, limitKey: "grand_gear_common_reward_limit")
        let garageLabel = texts.get("grand_gear_hub_spot_garage")
        let rewardsLabel = texts.get("grand_gear_hub_spot_box")
        let trackLabel = texts.get("grand_gear_hub_spot_track")
        let outlook = RewardTexts(texts: texts, config: wallet.economy.config).outlook(wallet.economy.raceBoxOutlook(wallet.today))
        let statW = (CarStage.w - MenuView.statGap * CGFloat(MenuView.stats - 1)) / CGFloat(MenuView.stats)
        return ZStack {
            text(texts.get("grand_gear_menu_title"), FontName.bold, FontSize.title, Theme.text, k: k)
                .at(MenuView.leftX, 632, MenuView.leftW, 64, k: k, alignment: .leading)
            GearKey(k: k, label: texts.get("grand_gear_settings_title"), action: settings)
                .at(MenuView.leftX + MenuView.leftW - HelpKey.side, 636, HelpKey.side, HelpKey.side, k: k)

            Panel(k: k).at(MenuView.leftX, MenuView.carPanelY, MenuView.leftW, MenuView.carPanelH, k: k)
            head("grand_gear_menu_section_car", top: MenuView.carPanelY + MenuView.carPanelH, k: k)
            text(card.name, FontName.bold, FontSize.ui, Theme.text, k: k)
                .accessibilityIdentifier("carName")
                .at(MenuView.leftX + 84, MenuView.carPanelY + 12, MenuView.leftW - 168, 56, k: k)
            arrow("<", x: MenuView.leftX, id: "carPrev", k: k, step: -1)
            arrow(">", x: MenuView.leftX + MenuView.leftW / 2, id: "carNext", k: k, step: 1)

            Panel(k: k).at(MenuView.leftX, MenuView.distancePanelY, MenuView.leftW, MenuView.rowH * 2 + MenuView.headH, k: k)
            head("grand_gear_menu_section_distance", top: MenuView.distancePanelY + MenuView.rowH * 2 + MenuView.headH, k: k)
            row("grand_gear_menu_button_half_mile", Sim.halfMileM, y: MenuView.distancePanelY + MenuView.rowH, on: !mile, id: "distanceHalf", k: k) { mile = false }
            row("grand_gear_menu_button_mile", Sim.mileM, y: MenuView.distancePanelY, on: mile, id: "distanceMile", k: k) { mile = true }

            Plate(label: trackLabel, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .pressable(id: "track", label: trackLabel, action: track)
                .coachTarget("track")
                .at(MenuView.stageX, 636, 150, 60, k: k)
            Plate(label: garageLabel, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .pressable(id: "garage", label: garageLabel, action: garage)
                .coachTarget("garage")
                .at(MenuView.stageX + 162, 636, 150, 60, k: k)
            Plate(label: rewardsLabel, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .pressable(id: "rewards", label: rewardsLabel, action: rewards)
                .at(MenuView.stageX + 324, 636, 130, 60, k: k)
            BalancePill(texts: texts, balance: wallet.balance, x: 1000, w: 250, k: k)

            Panel(k: k).at(MenuView.leftX, MenuView.rewardPanelY, MenuView.leftW, MenuView.rewardPanelH, k: k)
            rewardRow("grand_gear_menu_reward", reward.text, reward.paid ? Theme.accent2 : Theme.muted, y: MenuView.rewardPanelY + 62, id: "menuReward", k: k)
            rewardRow(
                "grand_gear_menu_full_rewards",
                texts.format("grand_gear_menu_of", String(wallet.raceRewardsLeft), String(wallet.economy.config.raceRewardsPerDay)),
                Theme.text,
                y: MenuView.rewardPanelY + 34,
                id: "menuRewardsLeft",
                k: k
            )
            rewardRow("grand_gear_race_result_box", outlook, Theme.text, y: MenuView.rewardPanelY + 6, id: "menuBox", k: k)

            Plate(label: texts.get("grand_gear_menu_button_start"), primary: true, fontName: FontName.bold, fontSize: FontSize.title, k: k)
                .pressable(id: "start", label: texts.get("grand_gear_menu_button_start"), action: start)
                .at(MenuView.leftX, 40, MenuView.leftW, 140, k: k)

            CarStage(art: data.cars[carIndex].art)
                .clipShape(RoundedRectangle(cornerRadius: 12 * k))
                .overlay(RoundedRectangle(cornerRadius: 12 * k).strokeBorder(Theme.track.color, lineWidth: 2 * k))
                .at(MenuView.stageX, MenuView.stageY, CarStage.w, CarStage.h, k: k)
            text(card.name, FontName.bold, FontSize.title, Theme.text, k: k)
                .at(MenuView.stageX + 24, MenuView.stageY + CarStage.h - 78, CarStage.w - 48, 60, k: k, alignment: .leading)
            text(card.specs, FontName.regular, FontSize.small, Theme.muted, k: k)
                .accessibilityIdentifier("carSpecs")
                .at(MenuView.stageX + 24, MenuView.stageY + CarStage.h - 112, CarStage.w - 48, 32, k: k, alignment: .leading)

            ForEach(0..<MenuView.stats, id: \.self) { i in
                let x = MenuView.stageX + CGFloat(i) * (statW + MenuView.statGap)
                Panel(k: k).at(x, MenuView.statY, statW, MenuView.statH, k: k)
                text(texts.get(MenuView.statLabels[i]), FontName.regular, FontSize.small, Theme.muted, k: k)
                    .at(x + 16, MenuView.statY + MenuView.statH - 44, statW - 32, 32, k: k, alignment: .leading)
                text(card.values[i], FontName.bold, FontSize.ui, Theme.text, k: k)
                    .accessibilityIdentifier("stat\(i)")
                    .at(x + 16, MenuView.statY + 34, statW - 32, 40, k: k, alignment: .leading)
                Capsule().fill(Theme.track.color).at(x + 16, MenuView.statY + 18, statW - 32, 12, k: k)
                Capsule().fill(Theme.accent.color)
                    .at(x + 16, MenuView.statY + 18, (statW - 32) * CGFloat(card.shares[i]), 12, k: k)
            }
        }
        .frame(width: Board.w * k, height: Board.h * k)
    }

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            board(k: (geo.size.height + insets.top + insets.bottom) / Board.h)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(edges: .vertical)
        }
        .coachPoint(cue, texts: texts) { wallet.onboardingEvent(.skip) }
        .overlay {
            if wallet.prologueStep == .keys {
                CoachLayer(show: keys, texts: texts, skip: { wallet.onboardingEvent(.skip) }, next: nextKeys)
            }
        }
        .background(Theme.bg.color.ignoresSafeArea())
        .onAppear {
            wallet.tick()
            if wallet.prologueStep != nil, let i = GameData.carIds.firstIndex(of: wallet.campaign.config.playerCar) { carIndex = i }
        }
    }
}
