import GrandGearSim
import SpriteKit
import SwiftUI

struct RaceView: View {
    @ObservedObject var game: RaceGame
    let leave: () -> Void
    var toGarage: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let k = (geo.size.height + insets.top + insets.bottom) / RaceScene.viewH
            ZStack {
                SpriteView(scene: game.scene, isPaused: game.paused, preferredFramesPerSecond: 60)
                    .ignoresSafeArea()
                if let result = game.result {
                    Theme.dim.color.ignoresSafeArea()
                    ResultPanel(game: game, result: result, k: k, leave: leave, toGarage: toGarage)
                        .opacity(game.breakdownOpen ? 0 : 1)
                        .allowsHitTesting(!game.breakdownOpen)
                        .accessibilityHidden(game.breakdownOpen)
                    if game.breakdownOpen, let copy = game.breakdown {
                        BreakdownPanelView(copy: copy, texts: game.data.texts, carIndex: game.data.carIndex, k: k) { game.breakdownOpen = false }
                    }
                    if game.asking {
                        Theme.dim.color.ignoresSafeArea()
                        HeatDialog(
                            texts: game.data.texts, cooldownMs: game.wallet.campaign.heat.config.cooldownMs, hotLeftMs: game.hotLeftMs, k: k,
                            wait: { game.asking = false }, race: game.acceptHeat
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if let show = game.coach {
                        CoachLayer(show: show, texts: game.data.texts) { game.coachNext() }
                    }
                } else {
                    Controls(game: game, k: k, bottomInset: insets.bottom)
                    BackKey(game: game, k: k, leave: leave)
                    ViewKey(game: game, k: k)
                }
                if let problem = game.problem {
                    Text(problem)
                        .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                        .foregroundColor(Theme.text.color)
                        .padding(8 * k)
                        .background(Theme.panel.color)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .accessibilityIdentifier("problem")
                }
            }
            .onAppear { game.scene.setInsets(left: insets.leading, right: insets.trailing) }
            .onChange(of: insets) { game.scene.setInsets(left: $0.leading, right: $0.trailing) }
        }
        .coachPoint(game.point, texts: game.data.texts) {}
        .background(Theme.bg.color.ignoresSafeArea())
        .onChange(of: scenePhase) { game.setActive($0 == .active) }
        .defersSystemGestures(on: .bottom)
    }
}

struct Ticking<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in content() }
    }
}

struct Plate: View {
    let label: String
    let primary: Bool
    let fontName: String
    let fontSize: CGFloat
    let k: CGFloat
    var enabled = true

    var body: some View {
        let face = primary ? Theme.accent : enabled ? Theme.track : Theme.panel
        return ZStack {
            RoundedRectangle(cornerRadius: 16 * k).fill((enabled && !primary ? Theme.shade2 : face).color)
            RoundedRectangle(cornerRadius: 13 * k).fill(face.color).padding(3 * k)
            Text(label)
                .font(.custom(fontName, fixedSize: fontSize * k))
                .foregroundColor((primary ? Theme.bg : enabled ? Theme.text : Theme.muted).color)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .padding(.horizontal, 10 * k)
        }
    }
}

struct OnPress: ViewModifier {
    let change: (Bool) -> Void
    @GestureState private var pressing = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($pressing) { _, state, _ in state = true })
            .onChange(of: pressing, perform: change)
    }
}

struct Controls: View {
    @ObservedObject var game: RaceGame
    let k: CGFloat
    let bottomInset: CGFloat

    private var cabin: Bool { game.cockpitView }

    private var edge: CGFloat { (cabin ? 24 : 20) * k }

    private var bottom: CGFloat { Swift.max((cabin ? 24 : 30) * k, bottomInset) }

    private var height: CGFloat { (cabin ? 144 : 190) * k - bottom }

    private func key(_ textKey: String, primary: Bool = false, id: String, action: @escaping () -> Void) -> some View {
        Plate(label: game.data.texts.get(textKey), primary: primary, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .frame(width: (cabin ? 140 : 150) * k, height: height)
            .pressable(id: id, label: game.data.texts.get(textKey), selected: primary, silent: id == "shiftUp" || id == "shiftDown") { if game.keysArmed { action() } }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: (cabin ? 14 : 20) * k) {
            if game.gearsShown {
                key("grand_gear_race_button_down", id: "shiftDown") { game.pendingShift = -1 }
                key("grand_gear_race_button_up", id: "shiftUp") { game.pendingShift = 1 }
                    .coachTarget("shiftUp")
            }
            if game.autoShown, game.duel?.manualOnly == true {
                Plate(label: game.data.texts.get("grand_gear_race_button_manual"), primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k, enabled: false)
                    .frame(width: (cabin ? 140 : 150) * k, height: height)
                    .accessibilityElement()
                    .accessibilityLabel(game.data.texts.get("grand_gear_race_button_manual"))
                    .accessibilityIdentifier("manual")
            } else if game.autoShown {
                key("grand_gear_race_button_auto", primary: game.autoShift, id: "auto") { game.autoShift.toggle() }
            }
            Spacer(minLength: 0)
            Plate(label: game.data.texts.get("grand_gear_race_button_gas"), primary: game.gasHeld, fontName: FontName.bold, fontSize: FontSize.title, k: k)
                .frame(width: (cabin ? 240 : 360) * k, height: height)
                .modifier(OnPress { game.gasHeld = $0 })
                .accessibilityElement()
                .accessibilityLabel(game.data.texts.get("grand_gear_race_button_gas"))
                .accessibilityAddTraits(game.gasHeld ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("gas")
                .coachTarget("gas")
        }
        .padding(.horizontal, edge)
        .padding(.bottom, bottom - bottomInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

struct BackKey: View {
    private static let askNs: UInt64 = 2_000_000_000

    @ObservedObject var game: RaceGame
    let k: CGFloat
    let leave: () -> Void
    @State private var asking = false

    var body: some View {
        let label = game.data.texts.get(asking ? "grand_gear_race_button_leave" : "grand_gear_common_button_back")
        Plate(label: label, primary: asking, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .frame(width: 200 * k, height: 60 * k)
            .pressable(id: "back", label: label, selected: asking) {
                if game.raceInProgress, !asking {
                    asking = true
                } else {
                    leave()
                }
            }
            .padding(.top, 24 * k)
            .padding(.trailing, 30 * k)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .task(id: asking) {
                guard asking else { return }
                try? await Task.sleep(nanoseconds: BackKey.askNs)
                if !Task.isCancelled { asking = false }
            }
    }
}

struct ViewKey: View {
    @ObservedObject var game: RaceGame
    let k: CGFloat

    var body: some View {
        let label = game.data.texts.get(game.cockpitView ? "grand_gear_race_button_view_side" : "grand_gear_race_button_view_cockpit")
        Plate(label: label, primary: false, fontName: FontName.regular, fontSize: FontSize.small, k: k)
            .frame(width: 200 * k, height: 60 * k)
            .pressable(id: "view", label: label, selected: game.cockpitView) { if game.keysArmed { game.cockpitView.toggle() } }
            .padding(.top, 98 * k)
            .padding(.trailing, 30 * k)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }
}

struct Star4: Shape {
    func path(in rect: CGRect) -> Path {
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        let outer = Swift.min(rect.width, rect.height) / 2
        var path = Path()
        for i in 0..<8 {
            let radius = i % 2 == 0 ? outer : outer * 0.3
            let angle = CGFloat(i) * .pi / 4
            let point = CGPoint(x: centre.x + cos(angle) * radius, y: centre.y + sin(angle) * radius)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

struct ResultPanel: View {
    private static let graceNs: UInt64 = 600_000_000

    @ObservedObject var game: RaceGame
    let result: RaceResult
    let k: CGFloat
    let leave: () -> Void
    let toGarage: () -> Void
    @State private var armed = false

    private var texts: Texts { game.data.texts }

    private func small(_ text: String, _ color: UIColor = Theme.text) -> some View {
        Text(text)
            .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
            .foregroundColor(color.color)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    private func seconds(_ value: Double?) -> String {
        value.map { texts.number($0) } ?? "-"
    }

    private var rewardBlock: some View {
        let line = RewardLine(texts: texts, amount: game.reward, limitKey: game.rewardLimitKey)
        let duel = game.duelResult
        return VStack(alignment: .leading, spacing: 8 * k) {
            small(texts.get("grand_gear_race_result_reward_label"), Theme.muted)
            Text(line.text)
                .font(.custom(line.paid ? FontName.bold : FontName.regular, fixedSize: (line.paid ? FontSize.ui : FontSize.small) * k))
                .foregroundColor((line.paid ? Theme.accent2 : Theme.muted).color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("resultReward")
            if let duel, !duel.bonus.isEmpty {
                small(duel.bonus, Theme.accent2).accessibilityIdentifier("resultBonus")
            }
            small(texts.format("grand_gear_race_result_balance", texts.integer(game.wallet.balance)), Theme.muted)
                .accessibilityIdentifier("resultBalance")
            if !game.boxLine.isEmpty {
                small(game.boxLine, Theme.text).accessibilityIdentifier("resultBox")
            }
            small(texts.format("grand_gear_race_result_full_rewards_left", String(game.wallet.raceRewardsLeft)), Theme.muted)
                .accessibilityIdentifier("resultRewardsLeft")
            if let duel, !duel.prize.isEmpty {
                small(duel.prize, Theme.accent).accessibilityIdentifier("resultPrize")
            }
            if let duel, duel.cooled {
                Ticking {
                    let cooling = Result { try game.coolLeftMs() }
                    let left = (try? cooling.get()) ?? 0
                    if case .failure(let error) = cooling {
                        small("\(error)", Theme.stateRisk).accessibilityIdentifier("problem")
                    } else if left > 0 {
                        HStack(spacing: 12 * k) {
                            Drawing(side: 56) { $0.thermometer(0, -28, 56, Theme.accent2.color) }
                                .frame(width: 40 * k, height: 56 * k)
                            VStack(alignment: .leading, spacing: 4 * k) {
                                small(texts.get("grand_gear_heat_result"), Theme.muted)
                                Text(HeatClock.text(left))
                                    .font(.custom(FontName.bold, fixedSize: FontSize.ui * k))
                                    .foregroundColor(Theme.accent2.color)
                                    .accessibilityIdentifier("coolingClock")
                            }
                        }
                        .padding(10 * k)
                        .frame(width: 274 * k, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10 * k).fill(Theme.track.color))
                        .overlay(RoundedRectangle(cornerRadius: 12 * k).stroke(Theme.accent2.color, lineWidth: 2 * k))
                    }
                }
            }
        }
        .frame(width: 274 * k, alignment: .leading)
        .padding(.leading, 518 * k)
        .padding(.top, 92 * k)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16 * k) {
                if let duel = game.duelResult {
                    Drawing(side: 32) { s in
                        if duel.won {
                            s.line(-12, 0, -4, -9, 5, Theme.bg.color)
                            s.line(-4, -9, 12, 10, 5, Theme.bg.color)
                        } else {
                            s.line(-10, -10, 10, 10, 5, Theme.bg.color)
                            s.line(-10, 10, 10, -10, 5, Theme.bg.color)
                        }
                    }
                    .frame(width: 32 * k, height: 32 * k)
                }
                Text(game.duelResult?.title ?? texts.get("grand_gear_race_result_title"))
                    .font(.custom(FontName.bold, fixedSize: FontSize.title * k))
                    .foregroundColor(Theme.bg.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Spacer(minLength: 0)
                small(texts.format("grand_gear_race_result_run", game.duel?.name ?? game.data.car.name, texts.get(game.distanceM == Sim.mileM ? "grand_gear_menu_button_mile" : "grand_gear_menu_button_half_mile")), Theme.bg)
            }
            .padding(.horizontal, 28 * k)
            .frame(height: 64 * k)
            .background((game.duelResult.map { $0.won } == false ? Theme.stateRisk : Theme.accent).color)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("resultTitle")

            VStack(alignment: .leading, spacing: 12 * k) {
                small(texts.get("grand_gear_race_hud_time_label"), Theme.muted)
                Text(texts.format("grand_gear_race_hud_time", seconds(result.timeFinish)))
                    .font(.custom(FontName.bold, fixedSize: FontSize.title * k))
                    .foregroundColor(Theme.text.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityIdentifier("resultTime")
                if let duel = game.duelResult {
                    small(duel.opponentLine, Theme.muted).accessibilityIdentifier("resultOpponent")
                    Text(duel.gapLine)
                        .font(.custom(FontName.bold, fixedSize: FontSize.ui * k))
                        .foregroundColor((duel.won ? Theme.accent : Theme.stateRisk).color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityIdentifier("resultGap")
                }
                small(texts.format("grand_gear_race_result_eighth", seconds(result.timeEighth)))
                small(texts.format("grand_gear_race_result_quarter", seconds(result.timeQuarter)))
                small(texts.format(
                    "grand_gear_race_result_speed",
                    texts.number(result.finishSpeedMs * Units.msToKmh, digits: 0),
                    texts.number(result.finishSpeedMs * Units.msToMph, digits: 0)
                ))
                .accessibilityIdentifier("resultSpeed")
                small(texts.format("grand_gear_race_result_max_rpm", String(Int(result.maxRpm))))
                if result.detonation {
                    HStack(spacing: 8 * k) {
                        Star4().fill(Theme.stateRisk.color).frame(width: 28 * k, height: 28 * k)
                        small(texts.get("grand_gear_race_result_knock"), Theme.stateRisk)
                    }
                    .accessibilityIdentifier("knock")
                }
                if !game.frames.isEmpty {
                    small(game.frames, Theme.muted).accessibilityIdentifier("frameStats")
                }
            }
            .padding(28 * k)

            Spacer(minLength: 0)

            if !game.hintLine.isEmpty {
                Text(game.hintLine)
                    .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                    .foregroundColor(Theme.text.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16 * k)
                    .frame(width: (820 - 60) * k, height: 66 * k, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10 * k).fill(Theme.bg.color))
                    .overlay(RoundedRectangle(cornerRadius: 11 * k).stroke(Theme.stateEdge.color, lineWidth: 2 * k))
                    .accessibilityIdentifier("hintLine")
                    .padding(.leading, 30 * k)
                    .padding(.bottom, 8 * k)
            }

            if game.garageNext {
                Button(action: { if armed { toGarage() } }) {
                    Plate(label: texts.get("grand_gear_coach_to_garage"), primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                }
                .buttonStyle(.plain)
                .frame(width: 374 * k, height: 76 * k)
                .accessibilityIdentifier("toGarage")
                .padding(.leading, (28 + 374 + 16) * k)
                .padding(.bottom, 24 * k)
            } else {
                HStack(spacing: 16 * k) {
                    Ticking {
                        let left = (try? game.coolLeftMs()) ?? 0
                        Button(action: { if armed { game.again() } }) {
                            if left > 0 {
                                CoolingPlate(label: texts.get("grand_gear_race_button_retry"), leftMs: left, texts: texts, k: k)
                            } else {
                                Plate(label: texts.get("grand_gear_race_button_retry"), primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("retry")
                    }
                    .frame(width: 374 * k, height: 76 * k)
                    Ticking {
                        Button(action: { if armed { leave() } }) {
                            Plate(
                                label: texts.get(game.duel == nil ? "grand_gear_race_button_menu" : "grand_gear_campaign_button_map"),
                                primary: ((try? game.coolLeftMs()) ?? 0) > 0, fontName: FontName.bold, fontSize: FontSize.ui, k: k
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("toMenu")
                    }
                    .frame(width: 374 * k, height: 76 * k)
                }
                .padding(.leading, 28 * k)
                .padding(.bottom, 24 * k)
            }
        }
        .frame(width: 820 * k, height: 680 * k)
        .overlay(alignment: .topLeading) { rewardBlock }
        .overlay {
            if let copy = game.breakdown, game.hintLine.isEmpty {
                BreakdownStrip(copy: copy, texts: texts, k: k) { if armed { game.breakdownOpen = true } }
            }
        }
        .background(Theme.panel.color)
        .clipShape(RoundedRectangle(cornerRadius: 14 * k))
        .overlay(RoundedRectangle(cornerRadius: 14 * k).stroke(Theme.shade2.color, lineWidth: 2 * k))
        .task {
            try? await Task.sleep(nanoseconds: ResultPanel.graceNs)
            armed = true
        }
    }
}
