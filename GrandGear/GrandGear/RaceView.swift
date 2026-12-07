import GrandGearSim
import SpriteKit
import SwiftUI

struct RaceView: View {
    @ObservedObject var game: RaceGame
    let leave: () -> Void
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
                    ResultPanel(game: game, result: result, k: k, leave: leave)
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
        .background(Theme.bg.color.ignoresSafeArea())
        .onChange(of: scenePhase) { game.setActive($0 == .active) }
        .defersSystemGestures(on: .bottom)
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
            .pressable(id: id, label: game.data.texts.get(textKey), selected: primary) { if game.keysArmed { action() } }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: (cabin ? 14 : 20) * k) {
            key("grand_gear_race_button_down", id: "shiftDown") { game.pendingShift = -1 }
            key("grand_gear_race_button_up", id: "shiftUp") { game.pendingShift = 1 }
            key("grand_gear_race_button_auto", primary: game.autoShift, id: "auto") { game.autoShift.toggle() }
            Spacer(minLength: 0)
            Plate(label: game.data.texts.get("grand_gear_race_button_gas"), primary: game.gasHeld, fontName: FontName.bold, fontSize: FontSize.title, k: k)
                .frame(width: (cabin ? 240 : 360) * k, height: height)
                .modifier(OnPress { game.gasHeld = $0 })
                .accessibilityElement()
                .accessibilityLabel(game.data.texts.get("grand_gear_race_button_gas"))
                .accessibilityAddTraits(game.gasHeld ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("gas")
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
        let line = RewardLine(texts: texts, amount: game.reward, limitKey: game.crossedLine ? "grand_gear_race_result_limit" : "grand_gear_race_result_no_reward")
        return VStack(alignment: .leading, spacing: 8 * k) {
            small(texts.get("grand_gear_race_result_reward_label"), Theme.muted)
            Text(line.text)
                .font(.custom(line.paid ? FontName.bold : FontName.regular, fixedSize: (line.paid ? FontSize.ui : FontSize.small) * k))
                .foregroundColor((line.paid ? Theme.accent2 : Theme.muted).color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("resultReward")
            small(texts.format("grand_gear_race_result_balance", texts.integer(game.wallet.balance)), Theme.muted)
                .accessibilityIdentifier("resultBalance")
            if !game.boxLine.isEmpty {
                small(game.boxLine, Theme.text).accessibilityIdentifier("resultBox")
            }
            small(texts.format("grand_gear_race_result_full_rewards_left", String(game.wallet.raceRewardsLeft)), Theme.muted)
                .accessibilityIdentifier("resultRewardsLeft")
        }
        .frame(width: 274 * k, alignment: .leading)
        .padding(.leading, 518 * k)
        .padding(.top, 92 * k)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16 * k) {
                Text(texts.get("grand_gear_race_result_title"))
                    .font(.custom(FontName.bold, fixedSize: FontSize.title * k))
                    .foregroundColor(Theme.bg.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Spacer(minLength: 0)
                small(texts.format("grand_gear_race_result_run", game.data.car.name, texts.get(game.distanceM == Sim.mileM ? "grand_gear_menu_button_mile" : "grand_gear_menu_button_half_mile")), Theme.bg)
            }
            .padding(.horizontal, 28 * k)
            .frame(height: 64 * k)
            .background(Theme.accent.color)

            VStack(alignment: .leading, spacing: 12 * k) {
                small(texts.get("grand_gear_race_hud_time_label"), Theme.muted)
                Text(texts.format("grand_gear_race_hud_time", seconds(result.timeFinish)))
                    .font(.custom(FontName.bold, fixedSize: FontSize.title * k))
                    .foregroundColor(Theme.text.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityIdentifier("resultTime")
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

            HStack(spacing: 16 * k) {
                Button(action: { if armed { game.retry() } }) {
                    Plate(label: texts.get("grand_gear_race_button_retry"), primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                }
                .buttonStyle(.plain)
                .frame(width: 374 * k, height: 76 * k)
                .accessibilityIdentifier("retry")
                Button(action: { if armed { leave() } }) {
                    Plate(label: texts.get("grand_gear_race_button_menu"), primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                }
                .buttonStyle(.plain)
                .frame(width: 374 * k, height: 76 * k)
                .accessibilityIdentifier("toMenu")
            }
            .padding(.leading, 28 * k)
            .padding(.bottom, 24 * k)
        }
        .frame(width: 820 * k, height: 680 * k)
        .overlay(alignment: .topLeading) { rewardBlock }
        .background(Theme.panel.color)
        .clipShape(RoundedRectangle(cornerRadius: 14 * k))
        .overlay(RoundedRectangle(cornerRadius: 14 * k).stroke(Theme.shade2.color, lineWidth: 2 * k))
        .task {
            try? await Task.sleep(nanoseconds: ResultPanel.graceNs)
            armed = true
        }
    }
}
