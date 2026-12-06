import GrandGearSim
import SpriteKit
import SwiftUI

struct RaceView: View {
    @ObservedObject var game: RaceGame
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
                    ResultPanel(game: game, result: result, k: k)
                } else {
                    Controls(game: game, k: k, bottomInset: insets.bottom)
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
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .bottom)
    }
}

struct Plate: View {
    let label: String
    let primary: Bool
    let fontName: String
    let fontSize: CGFloat
    let k: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16 * k).fill((primary ? Theme.accent : Theme.shade2).color)
            RoundedRectangle(cornerRadius: 13 * k).fill((primary ? Theme.accent : Theme.track).color).padding(3 * k)
            Text(label)
                .font(.custom(fontName, fixedSize: fontSize * k))
                .foregroundColor((primary ? Theme.bg : Theme.text).color)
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

    private var bottom: CGFloat { Swift.max(30 * k, bottomInset) }

    private var height: CGFloat { 190 * k - bottom }

    private func key(_ textKey: String, primary: Bool = false, id: String, action: @escaping () -> Void) -> some View {
        Plate(label: game.data.texts.get(textKey), primary: primary, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .frame(width: 150 * k, height: height)
            .modifier(OnPress { if $0 { action() } })
            .accessibilityElement()
            .accessibilityLabel(game.data.texts.get(textKey))
            .accessibilityAddTraits(primary ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
            .accessibilityIdentifier(id)
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 20 * k) {
            key("grand_gear_race_button_down", id: "shiftDown") { game.pendingShift = -1 }
            key("grand_gear_race_button_up", id: "shiftUp") { game.pendingShift = 1 }
            key("grand_gear_race_button_auto", primary: game.autoShift, id: "auto") { game.autoShift.toggle() }
            Spacer(minLength: 0)
            Plate(label: game.data.texts.get("grand_gear_race_button_gas"), primary: game.gasHeld, fontName: FontName.bold, fontSize: FontSize.title, k: k)
                .frame(width: 360 * k, height: height)
                .modifier(OnPress { game.gasHeld = $0 })
                .accessibilityElement()
                .accessibilityLabel(game.data.texts.get("grand_gear_race_button_gas"))
                .accessibilityAddTraits(game.gasHeld ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("gas")
        }
        .padding(.horizontal, 20 * k)
        .padding(.bottom, bottom - bottomInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16 * k) {
                Text(texts.get("grand_gear_race_result_title"))
                    .font(.custom(FontName.bold, fixedSize: FontSize.title * k))
                    .foregroundColor(Theme.bg.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Spacer(minLength: 0)
                small(texts.format("grand_gear_race_result_run", game.data.car.name, texts.get("grand_gear_menu_button_half_mile")), Theme.bg)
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

            Button(action: { if armed { game.retry() } }) {
                Plate(label: texts.get("grand_gear_race_button_retry"), primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            }
            .buttonStyle(.plain)
            .frame(width: 374 * k, height: 76 * k)
            .padding(.leading, 28 * k)
            .padding(.bottom, 24 * k)
            .accessibilityIdentifier("retry")
        }
        .frame(width: 820 * k, height: 680 * k)
        .background(Theme.panel.color)
        .clipShape(RoundedRectangle(cornerRadius: 14 * k))
        .overlay(RoundedRectangle(cornerRadius: 14 * k).stroke(Theme.shade2.color, lineWidth: 2 * k))
        .task {
            try? await Task.sleep(nanoseconds: ResultPanel.graceNs)
            armed = true
        }
    }
}
