import GrandGearSim
import SpriteKit
import SwiftUI

final class StreetHolder: ObservableObject {
    let scene: StreetScene?
    let problem: String?
    @Published private(set) var camX: CGFloat = 0

    init(data: GameData, wallet: Wallet) {
        let screen = UIScreen.main
        let landscape = CGSize(width: Swift.max(screen.bounds.width, screen.bounds.height), height: Swift.min(screen.bounds.width, screen.bounds.height))
        do {
            let made = try StreetScene(data: data, wallet: wallet, size: landscape, pixelsPerUnit: landscape.height / StreetScene.viewH * screen.scale, lightTheme: HubState.lightTheme)
            scene = made
            problem = nil
            camX = made.state.camX
        } catch {
            scene = nil
            problem = "\(error)"
        }
        scene?.moved = { [weak self] x in
            guard let self, abs(x - self.camX) >= 0.5 else { return }
            self.camX = x
        }
    }
}

struct HubView: View {
    let data: GameData
    @ObservedObject var wallet: Wallet
    let open: (HubSpot) -> Void
    let task: (RayTask) -> Void
    @StateObject private var holder: StreetHolder
    @State private var keys = CoachShow(.keys, prologuePart: PrologueGuide.part(.keys), top: true, skip: true)
    @State private var tasksOpen = false

    init(data: GameData, wallet: Wallet, open: @escaping (HubSpot) -> Void, task: @escaping (RayTask) -> Void) {
        self.data = data
        self.wallet = wallet
        self.open = open
        self.task = task
        _holder = StateObject(wrappedValue: StreetHolder(data: data, wallet: wallet))
    }

    private var texts: Texts { data.texts }

    private var cue: CoachPoint? {
        guard let step = wallet.prologueStep, let hub = PrologueGuide.hub(step) else { return nil }
        return CoachPoint(target: hub.target == .track ? "track" : "garage", key: hub.key, part: PrologueGuide.part(step))
    }

    private var currentTask: RayTask? {
        guard RayTasks.shown(wallet.onboarding) else { return nil }
        let i = GameData.carIds.firstIndex(of: data.campaign.playerCar) ?? 0
        let shares = CampaignGame.shares(data, i)
        return RayTasks.current(wins: wallet.campaign.wins, ecu: shares[0], gearbox: shares[1], suspension: shares[2], purple: Double(ShareBands.purplePercent) / 100)
    }

    private func nextKeys() {
        var show = keys
        if show.next() { wallet.onboardingEvent(.sceneDone) } else { keys = show }
    }

    private func spotId(_ spot: HubSpot) -> String {
        switch spot {
        case .garage: return "garage"
        case .box: return "rewards"
        case .track: return "track"
        case .settings: return "hubSettings"
        }
    }

    private func wire(_ scene: StreetScene) {
        scene.open = open
        scene.tapsBlocked = { [wallet] in wallet.prologueStep == .keys }
        scene.cueTarget = { [wallet] in
            guard let step = wallet.prologueStep else { return nil }
            if step == .keys { return .garage }
            guard let hub = PrologueGuide.hub(step) else { return nil }
            return hub.target == .track ? .track : .garage
        }
        scene.showKeys = { true }
    }

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let height = geo.size.height + insets.top + insets.bottom
            let width = geo.size.width + insets.leading + insets.trailing
            let k = height / StreetScene.viewH
            ZStack(alignment: .topLeading) {
                if let scene = holder.scene {
                    SpriteView(scene: scene, preferredFramesPerSecond: 60)
                        .frame(width: width, height: height)
                        .onAppear { wire(scene) }
                    ForEach(scene.plaques, id: \.spot) { plaque in
                        Color.clear
                            .frame(width: plaque.w * k, height: (plaque.plaqueY + StreetScene.plaqueH - StreetScene.ground) * k)
                            .position(x: (plaque.cx - holder.camX) * k, y: (StreetScene.viewH - (StreetScene.ground + plaque.plaqueY + StreetScene.plaqueH) / 2) * k)
                            .allowsHitTesting(false)
                            .accessibilityElement()
                            .accessibilityLabel(plaque.label)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction(.default) { open(plaque.spot) }
                            .accessibilityIdentifier(spotId(plaque.spot))
                        Color.clear
                            .frame(width: plaque.plaqueW * k, height: StreetScene.plaqueH * k)
                            .position(x: (plaque.cx - holder.camX) * k, y: (StreetScene.viewH - plaque.plaqueY - StreetScene.plaqueH / 2) * k)
                            .allowsHitTesting(false)
                            .coachTarget(spotId(plaque.spot))
                    }
                    let gear = scene.settingsButtonRect()
                    Color.clear
                        .frame(width: gear.width * k, height: gear.height * k)
                        .position(x: (gear.midX - holder.camX) * k, y: (StreetScene.viewH - gear.midY) * k)
                        .allowsHitTesting(false)
                        .accessibilityElement()
                        .accessibilityLabel(texts.get("grand_gear_settings_title"))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction(.default) { open(.settings) }
                        .accessibilityIdentifier("settings")
                    if let now = currentTask {
                        TaskBoardView(texts: texts, now: now, open: $tasksOpen, springPrice: springPrice, visible: width / k, k: k) {
                            tasksOpen = false
                            task(now)
                        }
                    }
                } else {
                    FailureText(text: holder.problem ?? "")
                }
            }
            .frame(width: width, height: height)
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
        .coachPoint(cue, texts: texts) { wallet.onboardingEvent(.skip) }
        .overlay {
            if wallet.prologueStep == .keys {
                CoachLayer(show: keys, texts: texts, skip: { wallet.onboardingEvent(.skip) }, next: nextKeys)
            }
        }
        .background(Theme.bg.color.ignoresSafeArea())
        .onAppear { wallet.tick() }
        .onDisappear { HubState.shared.save() }
    }

    private var springPrice: String {
        texts.integer(data.economy.parts.first { $0.slot == "suspension" }?.price ?? 0)
    }
}

struct TaskBoardView: View {
    private static let edge: CGFloat = 16
    private static let plaqueH: CGFloat = 60
    private static let chipPad: CGFloat = 12
    private static let panelW: CGFloat = 620
    private static let rowH: CGFloat = 50
    private static let headH: CGFloat = 84
    private static let nowExtra: CGFloat = 112
    private static let footH: CGFloat = 50
    private static let pad: CGFloat = 20
    private static let showW: CGFloat = 220
    private static let showH: CGFloat = 50
    private static let chapters = 3

    let texts: Texts
    let now: RayTask
    @Binding var open: Bool
    let springPrice: String
    let visible: CGFloat
    let k: CGFloat
    let go: () -> Void

    private func title(_ t: RayTask) -> String { texts.get(t.titleKey) }

    private func note(_ t: RayTask) -> String {
        t == .suspension ? texts.format("grand_gear_task_suspension_note", springPrice) : texts.get("\(t.titleKey)_note")
    }

    private func tag(_ t: RayTask) -> String {
        t.chapter == 0 ? texts.get("grand_gear_task_prologue") : texts.format("grand_gear_task_chapter", String(t.chapter))
    }

    private var chip: String { texts.get("grand_gear_task_chip") }

    private var plaque: CGRect {
        let w = Measure.width(chip) + TaskBoardView.chipPad * 3 + 8 + Measure.width(title(now), FontName.bold, FontSize.ui) + 52
        return CGRect(x: TaskBoardView.edge, y: Board.h - TaskBoardView.edge - TaskBoardView.plaqueH, width: w, height: TaskBoardView.plaqueH)
    }

    private var panel: CGRect {
        let h = TaskBoardView.headH + TaskBoardView.rowH * CGFloat(RayTask.allCases.count) + TaskBoardView.nowExtra + TaskBoardView.footH
        return CGRect(x: TaskBoardView.edge, y: plaque.minY - 12 - h, width: TaskBoardView.panelW, height: h)
    }

    private var show: CGRect {
        let rowTop = panel.maxY - TaskBoardView.headH - TaskBoardView.rowH * CGFloat(now.rawValue)
        return CGRect(x: panel.maxX - TaskBoardView.pad - TaskBoardView.showW, y: rowTop - TaskBoardView.rowH - TaskBoardView.nowExtra + 14, width: TaskBoardView.showW, height: TaskBoardView.showH)
    }

    var body: some View {
        let p = plaque
        let chipW = Measure.width(chip)
        ZStack(alignment: .topLeading) {
            if open {
                Theme.dim.color
                    .frame(width: (visible + 8) * k, height: (Board.h + 8) * k)
                    .position(x: visible / 2 * k, y: Board.h / 2 * k)
                    .onTapGesture { open = false }
                    .accessibilityHidden(true)
            }
            Canvas { ctx, _ in
                let s = Sketch(ctx: ctx, u: k, mid: CGPoint(x: 0, y: Board.h * k))
                s.rect(p.minX, p.minY, p.width, p.height, Theme.accent.color, radius: 14)
                s.rect(p.minX + 2, p.minY + 2, p.width - 4, p.height - 4, Theme.panel.color, radius: 12)
                s.rect(p.minX + TaskBoardView.chipPad, p.minY + 12, chipW + TaskBoardView.chipPad * 2, p.height - 24, Theme.accent.color, radius: 8)
                let cx = p.maxX - 22
                let cy = p.midY
                if open {
                    s.line(cx - 8, cy + 4, cx, cy - 4, 3, Theme.muted.color)
                    s.line(cx, cy - 4, cx + 8, cy + 4, 3, Theme.muted.color)
                } else {
                    s.line(cx - 8, cy - 4, cx, cy + 4, 3, Theme.muted.color)
                    s.line(cx, cy + 4, cx + 8, cy - 4, 3, Theme.muted.color)
                }
                guard open else { return }
                let r = panel
                s.rect(r.minX - 2, r.minY - 2, r.width + 4, r.height + 4, Theme.shade2.color, radius: 18)
                s.rect(r.minX, r.minY, r.width, r.height, Theme.panel.color, radius: 16)
                s.rayBust(r.minX + TaskBoardView.pad, r.maxY - TaskBoardView.headH + 10, TaskBoardView.headH - 20)
                var rowTop = r.maxY - TaskBoardView.headH
                for task in RayTask.allCases {
                    let state = RayTasks.state(task, now: now)
                    let h = state == .now ? TaskBoardView.rowH + TaskBoardView.nowExtra : TaskBoardView.rowH
                    if state == .now {
                        s.rect(r.minX + TaskBoardView.pad - 8, rowTop - h + 4, r.width - 2 * TaskBoardView.pad + 16, h - 8, Theme.accent.color, radius: 12)
                        s.rect(r.minX + TaskBoardView.pad - 6, rowTop - h + 6, r.width - 2 * TaskBoardView.pad + 12, h - 12, Theme.bg.color, radius: 10)
                    }
                    let mx = r.minX + TaskBoardView.pad + 14
                    let my = rowTop - TaskBoardView.rowH / 2
                    switch state {
                    case .done: s.check(mx, my, 20, Theme.accent.color, 4)
                    case .now: s.circle(mx, my, 10, Theme.accent.color)
                    case .later:
                        s.circle(mx, my, 10, Theme.muted.color)
                        s.circle(mx, my, 7, Theme.panel.color)
                    }
                    rowTop -= h
                }
            }
            .allowsHitTesting(false)
            boardText(chip, p.minX + TaskBoardView.chipPad * 2, p.minY + (p.height + FontSize.small * 0.7) / 2, chipW + 4, .leading, Theme.bg, id: "taskChip", k: k)
                .allowsHitTesting(false)
            boardText(title(now), p.minX + TaskBoardView.chipPad * 3 + chipW + 8, p.minY + (p.height + FontSize.ui * 0.7) / 2, p.width - chipW - 80, .leading, Theme.text, size: FontSize.ui, id: "taskTitle", k: k)
                .allowsHitTesting(false)
            Color.clear
                .contentShape(Rectangle())
                .modifier(OnPress { if $0 { Sounds.shared.play(.click); open.toggle() } })
                .accessibilityElement()
                .accessibilityLabel(title(now))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default) { open.toggle() }
                .accessibilityIdentifier("taskPlaque")
                .at(p.minX, p.minY, p.width, p.height, k: k)
            if open { panelTexts }
        }
    }

    @ViewBuilder private var panelTexts: some View {
        let r = panel
        let headX = r.minX + TaskBoardView.pad + 100
        let chapter = now.chapter == 0 ? tag(.yard).lowercased(with: texts.locale) : texts.format("grand_gear_task_progress", String(now.chapter), String(TaskBoardView.chapters))
        boardText(texts.get("grand_gear_task_title"), headX, r.maxY - TaskBoardView.pad, r.width - 140, .leading, Theme.text, size: FontSize.ui, id: "taskHead", k: k)
        boardText(chapter, headX, r.maxY - TaskBoardView.pad - 42, r.width - 140, .leading, Theme.muted, id: "taskChapter", k: k)
        ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
            let task = RayTask.allCases[i]
            let state = RayTasks.state(task, now: now)
            let ink = state == .done ? Theme.muted : Theme.text
            boardText(title(task), r.minX + TaskBoardView.pad + 40, row.top - (state == .now ? 12 : 12), r.width - 2 * TaskBoardView.pad - 180, .leading, ink, size: state == .now ? FontSize.ui : FontSize.small, id: "task\(i)", k: k)
            boardText(tag(task), r.minX + r.width / 2, row.top - 12, r.width / 2 - TaskBoardView.pad, .trailing, state == .now ? Theme.accent : Theme.muted, id: "taskTag\(i)", k: k)
            if state == .now {
                Text(note(task))
                    .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                    .foregroundColor(Theme.muted.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: (r.width - 2 * TaskBoardView.pad - 40) * k, height: TaskBoardView.nowExtra * k, alignment: .topLeading)
                    .accessibilityIdentifier("taskNote")
                    .position(x: (r.minX + TaskBoardView.pad + 40 + (r.width - 2 * TaskBoardView.pad - 40) / 2) * k, y: (Board.h - (row.top - TaskBoardView.rowH + 4) + TaskBoardView.nowExtra / 2) * k)
            }
        }
        boardKey(texts.get("grand_gear_task_show"), show.minX, show.minY, show.width, show.height, primary: true, id: "taskShow", k: k, action: go)
        boardText(texts.get("grand_gear_task_no_reward"), r.minX + TaskBoardView.pad, r.minY + TaskBoardView.pad + FontSize.small * 0.7, r.width - 2 * TaskBoardView.pad, .leading, Theme.muted, id: "taskFoot", k: k)
    }

    private var rows: [(top: CGFloat, height: CGFloat)] {
        var rowTop = panel.maxY - TaskBoardView.headH
        return RayTask.allCases.map { task in
            let h = RayTasks.state(task, now: now) == .now ? TaskBoardView.rowH + TaskBoardView.nowExtra : TaskBoardView.rowH
            defer { rowTop -= h }
            return (rowTop, h)
        }
    }
}
