import GrandGearSim
import SwiftUI

struct BoxReveal: Equatable {
    let kind: BoxKind
    let title: String
    let lines: [String]
    let since: Date
}

struct RewardsView: View {
    private static let dayW: CGFloat = 140
    private static let dayH: CGFloat = 230
    private static let dayGap: CGFloat = 14
    private static let dayY: CGFloat = 240
    private static let slotW: CGFloat = 250
    private static let slotH: CGFloat = 320
    private static let slotGap: CGFloat = 20
    private static let slotY: CGFloat = 190
    private static let shakeS = 1.1
    private static let burstS = 0.5
    private static let revealX: CGFloat = 420
    private static let revealY: CGFloat = 305
    private static let revealSize: CGFloat = 220
    private static let revealListX: CGFloat = 700
    private static let revealListW: CGFloat = 520
    private static let revealLine: CGFloat = 50
    private static let oddsX: CGFloat = 140
    private static let oddsY: CGFloat = 150
    private static let oddsW: CGFloat = 1000
    private static let oddsH: CGFloat = 500
    private static let oddsRowTop: CGFloat = 560
    private static let oddsRow: CGFloat = 112
    private static let toastNs: UInt64 = 1_200_000_000
    private static let rewardToastNs: UInt64 = 2_500_000_000

    let texts: Texts
    @ObservedObject var wallet: Wallet
    let back: () -> Void
    @State private var boxesTab = false
    @State private var oddsOpen = false
    @State private var reveal: BoxReveal?
    @State private var revealSettled = false
    @State private var rewardToast = ""
    @State private var rewarded = 0
    @State private var soon = 0
    @State private var soonShown = false
    private let second = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var words: RewardTexts { RewardTexts(texts: texts, config: wallet.economy.config) }

    private var economy: Economy { wallet.economy }

    private func dayX(_ i: Int) -> CGFloat {
        let days = CGFloat(economy.config.daily.count)
        return (Board.w - (days * RewardsView.dayW + (days - 1) * RewardsView.dayGap)) / 2 + CGFloat(i) * (RewardsView.dayW + RewardsView.dayGap)
    }

    private func slotX(_ i: Int) -> CGFloat {
        let slots = CGFloat(economy.config.boxes.slots)
        return (Board.w - (slots * RewardsView.slotW + (slots - 1) * RewardsView.slotGap)) / 2 + CGFloat(i) * (RewardsView.slotW + RewardsView.slotGap)
    }

    static let rewardSoundS = 0.7

    private func claim() {
        rewardToast = words.daily(wallet.claimDaily())
        if !rewardToast.isEmpty { Sounds.shared.play(.rewardCommon) }
        rewarded += 1
    }

    private func tapSlot(_ slot: Int) {
        switch economy.boxPhase(slot, wallet.now) {
        case .ready:
            if case .opened(let kind, let given, let stockCredits) = wallet.openBox(slot) {
                Sounds.shared.play(.boxOpen)
                Sounds.shared.play(.reward(given.parts.map(\.tier).max { $0.rawValue < $1.rawValue } ?? .common), after: RewardsView.rewardSoundS)
                revealSettled = false
                reveal = BoxReveal(kind: kind, title: words.revealTitle(kind), lines: words.reveal(given, stockCredits: stockCredits), since: Date())
            }
        case .empty:
            break
        case .waiting, .opening:
            soonShown = true
            soon += 1
        }
    }

    @ViewBuilder
    private func daily(k: CGFloat) -> some View {
        let claimed = economy.claimedDaily(wallet.today)
        let streak = Streak(economy: economy, claimedNow: claimed)
        let days = economy.config.daily
        let claimLabel = texts.get(claimed ? "grand_gear_box_button_claim_done" : "grand_gear_box_button_claim")

        gameText(texts.format("grand_gear_box_streak", String(streak.inWeek), String(days.count)), FontName.bold, FontSize.ui, Theme.text, k: k)
            .accessibilityIdentifier("streak")
            .at(340, 476, 600, 44, k: k)
        ForEach(days.indices, id: \.self) { i in
            let x = dayX(i)
            let done = i < streak.inWeek
            let today = i == streak.inWeek && !claimed
            let big = i == days.count - 1
            let face = today ? Theme.track : Theme.panel
            let ink = done ? Theme.shade2 : today ? Theme.accent : big ? Theme.accent2 : Theme.muted
            let r: CGFloat = big ? 42 : 32
            let words = self.words
            RoundedRectangle(cornerRadius: 18 * k).fill((today ? Theme.accent : big ? Theme.accent2 : Theme.shade2).color)
                .at(x, RewardsView.dayY, RewardsView.dayW, RewardsView.dayH, k: k)
            RoundedRectangle(cornerRadius: 15 * k).fill(face.color)
                .at(x + 3, RewardsView.dayY + 3, RewardsView.dayW - 6, RewardsView.dayH - 6, k: k)
            if days[i] == .box {
                BoxIcon(ink: ink, cut: face).at(x + RewardsView.dayW / 2 - r, RewardsView.dayY + 118 - r, r * 2, r * 2, k: k)
            } else {
                PartIcon(slot: "gearbox", ink: ink, bg: face)
                    .at(x + RewardsView.dayW / 2 - r, RewardsView.dayY + 118 - r, r * 2, r * 2, k: k)
            }
            if done {
                CheckMark().at(x + RewardsView.dayW / 2 - 27.6, RewardsView.dayY + 118 - 27.6, 55.2, 55.2, k: k)
            }
            gameText(texts.format("grand_gear_box_day_label", String(i + 1)), FontName.regular, FontSize.small, done ? Theme.muted : Theme.text, k: k)
                .at(x + 6, RewardsView.dayY + RewardsView.dayH - 48, RewardsView.dayW - 12, 32, k: k)
            gameText(words.dayCaption(days[i], week: streak.week), FontName.regular, FontSize.small, big ? Theme.accent2 : done ? Theme.muted : Theme.text, k: k)
                .accessibilityIdentifier("day\(i)")
                .at(x + 6, RewardsView.dayY + 20, RewardsView.dayW - 12, 32, k: k)
        }
        Plate(label: claimLabel, primary: !claimed, fontName: FontName.bold, fontSize: FontSize.ui, k: k, enabled: !claimed)
            .pressable(id: "claim", label: claimLabel, selected: !claimed) { if !claimed { claim() } }
            .at(460, 110, 360, 84, k: k)
        if claimed {
            gameText(texts.format("grand_gear_box_day_left", Days.clock(Days.msToNext(wallet.now) / 1000)), FontName.regular, FontSize.small, Theme.muted, k: k)
                .accessibilityIdentifier("dayLeft")
                .at(340, 66, 600, 32, k: k)
        }
        if !rewardToast.isEmpty {
            gameText(rewardToast, FontName.bold, FontSize.ui, Theme.accent2, k: k)
                .at(140, 196, 1000, 40, k: k)
        }
    }

    @ViewBuilder
    private func slot(_ i: Int, k: CGFloat) -> some View {
        let now = wallet.now
        let x = slotX(i)
        let cx = x + RewardsView.slotW / 2
        let phase = economy.boxPhase(i, now)
        let box = economy.box(i)
        let openLabel = texts.get("grand_gear_box_button_open")

        RoundedRectangle(cornerRadius: 20 * k).fill((phase == .ready ? Theme.accent : Theme.shade2).color)
            .at(x, RewardsView.slotY, RewardsView.slotW, RewardsView.slotH, k: k)
        RoundedRectangle(cornerRadius: 17 * k).fill(Theme.panel.color)
            .pressable(id: "slot\(i)", label: box.map { words.kind($0.kind) } ?? texts.get("grand_gear_box_slot_empty"), selected: phase == .ready) { tapSlot(i) }
            .at(x + 3, RewardsView.slotY + 3, RewardsView.slotW - 6, RewardsView.slotH - 6, k: k)
        Group {
            if let box {
                let tint = Theme.box(box.kind)
                switch phase {
                case .opening:
                    let timer = economy.config.boxes.of(box.kind).timerMs
                    let left = economy.boxLeftMs(i, now)
                    ProgressRing(fraction: 1 - CGFloat(left) / CGFloat(timer), thickness: 12 * k).at(cx - 90, 295, 180, 180, k: k)
                    LootBox(tint: tint).at(cx - 94, 385 - 94, 188, 188, k: k)
                    gameText(texts.get("grand_gear_box_slot_opening"), FontName.regular, FontSize.small, Theme.muted, k: k)
                        .at(x + 10, 250, RewardsView.slotW - 20, 32, k: k)
                    gameText(Days.clock((left + 999) / 1000), FontName.bold, FontSize.ui, Theme.text, k: k)
                        .accessibilityIdentifier("slotTimer\(i)")
                        .at(x + 10, 208, RewardsView.slotW - 20, 40, k: k)
                case .ready:
                    Circle().fill(Theme.accent2.color.opacity(0.15)).at(cx - 90, 295, 180, 180, k: k)
                    LootBox(tint: tint, open: 0.15).at(cx - 120, 385 - 120, 240, 240, k: k)
                    Plate(label: openLabel, primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                        .at(x + 25, 205, 200, 56, k: k)
                case .waiting, .empty:
                    LootBox(tint: tint).at(cx - 110, 385 - 110, 220, 220, k: k)
                    gameText(texts.get("grand_gear_box_slot_waiting"), FontName.regular, FontSize.small, Theme.muted, k: k)
                        .at(x + 10, 238, RewardsView.slotW - 20, 32, k: k)
                }
                gameText(words.kind(box.kind), FontName.regular, FontSize.small, tint, k: k)
                    .accessibilityIdentifier("slotKind\(i)")
                    .at(x + 10, RewardsView.slotY + RewardsView.slotH - 36, RewardsView.slotW - 20, 30, k: k)
            } else {
                Theme.shade2.color.at(cx - 4, 370, 8, 60, k: k)
                Theme.shade2.color.at(cx - 30, 396, 60, 8, k: k)
                gameText(texts.get("grand_gear_box_slot_empty"), FontName.regular, FontSize.small, Theme.muted, k: k)
                    .accessibilityIdentifier("slotEmpty\(i)")
                    .at(x + 10, 258, RewardsView.slotW - 20, 32, k: k)
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func boxes(k: CGFloat) -> some View {
        let queued = economy.queuedBoxes
        let oddsLabel = texts.get("grand_gear_box_button_odds")
        gameText(
            queued > 0 ? texts.format("grand_gear_box_queue", String(queued)) : texts.get("grand_gear_box_boxes_hint"),
            FontName.regular,
            FontSize.small,
            queued > 0 ? Theme.accent2 : Theme.muted,
            k: k
        )
        .accessibilityIdentifier("boxesHint")
        .at(240, 514, 800, 30, k: k)
        Plate(label: oddsLabel, primary: false, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .pressable(id: "odds", label: oddsLabel) { oddsOpen = true }
            .at(1040, 548, 180, 60, k: k)
        ForEach(0..<economy.config.boxes.slots, id: \.self) { i in slot(i, k: k) }
        if soonShown {
            ZStack {
                RoundedRectangle(cornerRadius: 16 * k).fill(Theme.shade2.color)
                gameText(texts.get("grand_gear_common_soon"), FontName.bold, FontSize.ui, Theme.accent2, k: k)
            }
            .at(Board.w / 2 - 110, 8, 220, 52, k: k)
        }
    }

    @ViewBuilder
    private func board(k: CGFloat) -> some View {
        ScreenHead(texts: texts, title: texts.get("grand_gear_box_title"), backId: "rewardsBack", k: k, back: back)
        ForEach(0..<2, id: \.self) { i in
            let on = boxesTab == (i == 1)
            let label = texts.get(i == 0 ? "grand_gear_box_tab_entry" : "grand_gear_box_tab_boxes")
            Plate(label: label, primary: on, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                .pressable(id: i == 0 ? "tabEntry" : "tabBoxes", label: label, selected: on) { boxesTab = i == 1 }
                .at(412 + CGFloat(i) * 236, 548, 220, 60, k: k)
        }
        if boxesTab { boxes(k: k) } else { daily(k: k) }
    }

    @ViewBuilder
    private func odds(k: CGFloat) -> some View {
        let close = texts.get("grand_gear_box_button_close")
        let x = RewardsView.oddsX + 140
        let w = RewardsView.oddsW - 170
        RoundedRectangle(cornerRadius: 20 * k).fill(Theme.shade2.color).at(RewardsView.oddsX, RewardsView.oddsY, RewardsView.oddsW, RewardsView.oddsH, k: k)
        RoundedRectangle(cornerRadius: 17 * k).fill(Theme.panel.color)
            .at(RewardsView.oddsX + 3, RewardsView.oddsY + 3, RewardsView.oddsW - 6, RewardsView.oddsH - 6, k: k)
        gameText(texts.get("grand_gear_box_odds_title"), FontName.bold, FontSize.ui, Theme.text, k: k)
            .accessibilityIdentifier("oddsTitle")
            .at(RewardsView.oddsX + 30, RewardsView.oddsY + RewardsView.oddsH - 66, RewardsView.oddsW - 60, 44, k: k)
        ForEach(BoxKind.allCases.indices, id: \.self) { i in
            let kind = BoxKind.allCases[i]
            let top = RewardsView.oddsRowTop - CGFloat(i) * RewardsView.oddsRow
            LootBox(tint: Theme.box(kind)).at(RewardsView.oddsX + 70 - 70, top - 50 - 70, 140, 140, k: k)
            gameText(words.kind(kind), FontName.regular, FontSize.small, Theme.box(kind), k: k)
                .at(x, top - 32, 220, 32, k: k, alignment: .leading)
            gameText(words.oddsHead(kind), FontName.regular, FontSize.small, Theme.muted, k: k)
                .at(x + 230, top - 32, w - 230, 32, k: k, alignment: .leading)
            gameText(words.oddsAlways(kind), FontName.regular, FontSize.small, Theme.text, k: k)
                .accessibilityIdentifier("oddsAlways\(i)")
                .at(x, top - 66, w, 32, k: k, alignment: .leading)
            gameText(words.oddsBonus(kind), FontName.regular, FontSize.small, Theme.accent2, k: k)
                .accessibilityIdentifier("oddsBonus\(i)")
                .at(x, top - 100, w, 32, k: k, alignment: .leading)
        }
        gameText(texts.get("grand_gear_box_odds_note"), FontName.regular, FontSize.small, Theme.muted, k: k)
            .at(RewardsView.oddsX + 30, RewardsView.oddsY + 16, RewardsView.oddsW - 60, 32, k: k, alignment: .leading)
        Plate(label: close, primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
            .pressable(id: "oddsClose", label: close) { oddsOpen = false }
            .at(Board.w / 2 - 120, 60, 240, 70, k: k)
    }

    private func revealed(_ reveal: BoxReveal, k: CGFloat) -> some View {
        TimelineView(.animation(paused: revealSettled)) { frame in
            let t = frame.date.timeIntervalSince(reveal.since)
            let shake = Swift.min(t, RewardsView.shakeS)
            let burst = Swift.min(Swift.max((t - RewardsView.shakeS) / RewardsView.burstS, 0), 1)
            let open = CGFloat(1 - (1 - burst) * (1 - burst))
            let offset = burst > 0 ? 0 : CGFloat(sin(t * 60) * (3 + 14 * shake / RewardsView.shakeS))
            let done = t >= RewardsView.shakeS + RewardsView.burstS
            let close = texts.get("grand_gear_box_button_close")
            let size = RewardsView.revealSize
            ZStack {
                if open > 0 {
                    let outer = 120 + 360 * open
                    Group {
                        if revealSettled {
                            TimelineView(.animation) { spin in
                                Rays(inner: 120, outer: outer, count: 14, spin: CGFloat(spin.date.timeIntervalSince(reveal.since) * 20), color: Theme.sand.color.opacity(0.35 * open))
                            }
                        } else {
                            Rays(inner: 120, outer: outer, count: 14, spin: CGFloat(t * 20), color: Theme.sand.color.opacity(0.35 * open))
                        }
                    }
                    .at(RewardsView.revealX - outer, RewardsView.revealY + 60 - outer, outer * 2, outer * 2, k: k)
                    let glow = 90 + 200 * open
                    Circle().fill(Theme.sand.color.opacity(0.22 * open))
                        .at(RewardsView.revealX - glow, RewardsView.revealY + 60 - glow, glow * 2, glow * 2, k: k)
                }
                LootBox(tint: Theme.box(reveal.kind), open: open)
                    .at(RewardsView.revealX + offset - size, RewardsView.revealY - size, size * 2, size * 2, k: k)
                if done {
                    gameText(reveal.title, FontName.bold, FontSize.ui, Theme.box(reveal.kind), k: k)
                        .accessibilityIdentifier("revealTitle")
                        .at(RewardsView.revealListX, 476, RewardsView.revealListW, 44, k: k, alignment: .leading)
                    ForEach(reveal.lines.indices, id: \.self) { i in
                        gameText(reveal.lines[i], FontName.bold, FontSize.ui, Theme.text, k: k)
                            .accessibilityIdentifier("revealLine\(i)")
                            .at(RewardsView.revealListX, 406 - CGFloat(i) * RewardsView.revealLine, RewardsView.revealListW, 44, k: k, alignment: .leading)
                    }
                    Plate(label: close, primary: true, fontName: FontName.bold, fontSize: FontSize.ui, k: k)
                        .pressable(id: "revealClose", label: close) { self.reveal = nil; revealSettled = false }
                        .at(Board.w / 2 - 120, 60, 240, 70, k: k)
                }
            }
            .frame(width: Board.w * k, height: Board.h * k)
        }
        .task(id: reveal.since) {
            revealSettled = false
            try? await Task.sleep(nanoseconds: UInt64((RewardsView.shakeS + RewardsView.burstS + 0.05) * 1e9))
            if !Task.isCancelled { revealSettled = true }
        }
    }

    var body: some View {
        BoardScreen(covered: oddsOpen || reveal != nil, content: board) { k in
            if let reveal { revealed(reveal, k: k) } else { odds(k: k) }
        }
        .onReceive(second) { _ in wallet.tick() }
        .rayOnce(.box, .boxLine, wallet: wallet, texts: texts)
        .task(id: rewarded) {
            guard !rewardToast.isEmpty else { return }
            try? await Task.sleep(nanoseconds: RewardsView.rewardToastNs)
            if !Task.isCancelled { rewardToast = "" }
        }
        .task(id: soon) {
            guard soonShown else { return }
            try? await Task.sleep(nanoseconds: RewardsView.toastNs)
            if !Task.isCancelled { soonShown = false }
        }
    }
}
