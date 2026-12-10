import GrandGearSim
import SwiftUI

struct MergeView: View {
    @Environment(\.openInfobook) private var openInfobook
    private static let scaleX: CGFloat = 140
    private static let scaleW: CGFloat = 1000
    private static let scaleY: CGFloat = 300
    private static let scaleH: CGFloat = 96
    private static let legendY: CGFloat = 470
    private static let legendW: CGFloat = 250
    private static let legend: [MergeZone] = [.green, .blue, .purple, .miss]

    let texts: Texts
    @StateObject private var game: MergeGame
    let back: () -> Void

    init(texts: Texts, wallet: Wallet, part: PartDef, tier: PartTier, back: @escaping () -> Void) {
        self.texts = texts
        self.back = back
        _game = StateObject(wrappedValue: MergeGame(wallet: wallet, part: part, tier: tier, seed: .random(in: .min ... .max)))
    }

    private var words: RewardTexts { RewardTexts(texts: texts, config: game.wallet.economy.config) }

    private func act() {
        if game.run.finished {
            back()
        } else if game.started {
            game.stop()
        } else if !game.start() {
            back()
        }
    }

    private func zone(_ zone: MergeZone, from: Double, width: Double, k: CGFloat) -> some View {
        Theme.zone(zone).color
            .at(MergeView.scaleX + MergeView.scaleW * CGFloat(from), MergeView.scaleY, MergeView.scaleW * CGFloat(width), MergeView.scaleH, k: k)
    }

    @ViewBuilder
    private func board(k: CGFloat) -> some View {
        let config = game.wallet.economy.config.merge
        let run = game.run
        let cursor = MergeView.scaleX + MergeView.scaleW * CGFloat(game.position)
        let action = texts.get(run.finished ? "grand_gear_merge_button_done" : game.started ? "grand_gear_merge_button_stop" : "grand_gear_merge_button_start")

        ScreenHead(texts: texts, title: texts.get("grand_gear_merge_title"), backId: "mergeBack", k: k, backEnabled: !game.sweeping, back: back)
        gameText(words.mergeGoal(game.part.id, game.tier), FontName.bold, FontSize.ui, Theme.accent2, k: k)
            .accessibilityIdentifier("mergeGoal")
            .at(MergeView.scaleX, 566, MergeView.scaleW, 44, k: k)
        gameText(texts.get("grand_gear_merge_hint"), FontName.regular, FontSize.small, Theme.muted, k: k)
            .at(MergeView.scaleX, 530, MergeView.scaleW, 32, k: k)
        ForEach(MergeView.legend.indices, id: \.self) { i in
            let x = MergeView.scaleX + CGFloat(i) * MergeView.legendW
            ZoneMark(zone: MergeView.legend[i]).at(x, MergeView.legendY, ZoneMark.side, ZoneMark.side, k: k)
            gameText(words.mergeLegend(MergeView.legend[i]), k: k)
                .at(x + 50, MergeView.legendY + 4, MergeView.legendW - 60, 32, k: k, alignment: .leading)
        }
        RoundedRectangle(cornerRadius: 14 * k).fill(Theme.shade2.color)
            .at(MergeView.scaleX - 6, MergeView.scaleY - 6, MergeView.scaleW + 12, MergeView.scaleH + 12, k: k)
        Theme.track.color.at(MergeView.scaleX, MergeView.scaleY, MergeView.scaleW, MergeView.scaleH, k: k)
        zone(.green, from: run.greenStart, width: config.greenWidth, k: k)
        zone(.blue, from: run.blueStart, width: config.blueWidth, k: k)
        zone(.purple, from: run.purpleStart, width: config.purpleWidth, k: k)
        ZoneMark(zone: .purple, framed: false)
            .at(
                MergeView.scaleX + MergeView.scaleW * CGFloat(run.purpleStart + config.purpleWidth / 2) - ZoneMark.side / 2,
                MergeView.scaleY + MergeView.scaleH / 2 - ZoneMark.side / 2,
                ZoneMark.side,
                ZoneMark.side,
                k: k
            )
        Theme.text.color.at(cursor - 3, MergeView.scaleY - 22, 6, MergeView.scaleH + 44, k: k)
        Drawing(side: 28) { s in s.polygon([(-14, 12), (14, 12), (0, -12)], Theme.text.color) }
            .at(cursor - 14, MergeView.scaleY + MergeView.scaleH + 8, 28, 28, k: k)
        Plate(label: action, primary: true, fontName: FontName.bold, fontSize: FontSize.title, k: k)
            .pressable(id: "mergeAction", label: action, action: act)
            .at(830, 60, 400, 130, k: k)
        if openInfobook.allowed && (!game.started || run.finished) {
            HelpKey(k: k) { openInfobook(.parts) }.at(HelpKey.x, HelpKey.y, HelpKey.side, HelpKey.side, k: k)
        }
        if let result = game.result {
            let lines = words.mergeResult(result)
            ZoneMark(zone: game.zone).at(MergeView.scaleX, 150, ZoneMark.side, ZoneMark.side, k: k)
            gameText(lines.text, FontName.bold, FontSize.ui, game.zone == .miss ? Theme.text : Theme.accent, k: k)
                .accessibilityIdentifier("mergeResult")
                .at(MergeView.scaleX + 56, 144, 590, 44, k: k, alignment: .leading)
            if !lines.refund.isEmpty {
                gameText(lines.refund, FontName.regular, FontSize.small, Theme.accent2, k: k)
                    .accessibilityIdentifier("mergeRefund")
                    .at(MergeView.scaleX + 56, 104, 590, 32, k: k, alignment: .leading)
            }
        }
    }

    var body: some View {
        TimelineView(.animation(paused: !game.sweeping)) { frame in
            BoardScreen(covered: false, content: board, cover: { _ in EmptyView() })
                .onChange(of: frame.date) { game.frame($0) }
        }
    }
}

struct StockView: View {
    private static let rowX: CGFloat = 40
    private static let rowW: CGFloat = 1200
    private static let rowH: CGFloat = 118
    private static let rowTop: CGFloat = 600
    private static let rowGap: CGFloat = 12
    private static let chipX: CGFloat = 400
    private static let chipW: CGFloat = 130
    private static let chipY: CGFloat = 20
    private static let chipH: CGFloat = 78
    private static let shardX: CGFloat = 800
    private static let tileY: CGFloat = 40
    private static let tileH: CGFloat = 128
    private static let noteNs: UInt64 = 1_600_000_000

    let texts: Texts
    @ObservedObject var wallet: Wallet
    let back: () -> Void
    @State private var note = ""
    @State private var noted = 0
    @State private var merging: (part: PartDef, tier: PartTier)?
    private let second = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var words: RewardTexts { RewardTexts(texts: texts, config: wallet.economy.config) }

    private func rowY(_ i: Int) -> CGFloat {
        StockView.rowTop - StockView.rowH - CGFloat(i) * (StockView.rowH + StockView.rowGap)
    }

    private func assemble(_ part: PartDef) {
        switch wallet.assemble(part.id) {
        case .assembled: note = texts.get("grand_gear_stock_assembled")
        case .stockFull: note = texts.get("grand_gear_stock_full")
        default: note = ""
        }
        noted += 1
    }

    @ViewBuilder
    private func noteLine(k: CGFloat) -> some View {
        let economy = wallet.economy
        let waitS = (economy.mergeCooldownLeftMs(wallet.now) + 999) / 1000
        let line = !note.isEmpty
            ? note
            : waitS > 0
                ? texts.format("grand_gear_stock_merge_wait", Days.minutes(waitS))
                : texts.format("grand_gear_stock_merge_hint", String(economy.config.merge.partsNeeded))
        gameText(line, FontName.regular, FontSize.small, note.isEmpty ? Theme.muted : Theme.accent2, k: k)
            .accessibilityIdentifier("stockNote")
            .at(StockView.rowX + StockView.rowW - 700, 606, 700, 32, k: k, alignment: .trailing)
    }

    @ViewBuilder
    private func row(_ i: Int, _ part: PartDef, k: CGFloat) -> some View {
        let economy = wallet.economy
        let y = rowY(i)
        let have = economy.shards(part.id)
        let ready = have >= EconomyRules.shardsPerPart
        let name = texts.get(part.nameKey)
        let assembleLabel = texts.get("grand_gear_stock_assemble")

        RoundedRectangle(cornerRadius: 18 * k).fill(Theme.panel.color).at(StockView.rowX, y, StockView.rowW, StockView.rowH, k: k)
        RoundedRectangle(cornerRadius: 14 * k).fill(Theme.track.color).at(StockView.rowX + 18, y + 24, 70, 70, k: k)
        PartIcon(slot: part.slot, ink: Theme.accent2, bg: Theme.track)
            .at(StockView.rowX + 53 - PartIcon.side / 2, y + 59 - PartIcon.side / 2, PartIcon.side, PartIcon.side, k: k)
        gameText(name, FontName.bold, FontSize.ui, Theme.text, k: k)
            .at(StockView.rowX + 104, y + 30, StockView.chipX - StockView.rowX - 120, 44, k: k, alignment: .leading)
        ForEach(PartTier.allCases, id: \.self) { tier in
            let t = CGFloat(tier.rawValue)
            let x = StockView.chipX + t * StockView.chipW
            let n = economy.count(part.id, tier)
            let merge = economy.canMerge(part.id, tier, wallet.now)
            if merge {
                RoundedRectangle(cornerRadius: 14 * k).fill(Theme.accent.color)
                    .at(x - 3, y + StockView.chipY - 3, StockView.chipW - 8, StockView.chipH + 6, k: k)
            }
            RoundedRectangle(cornerRadius: 12 * k).fill(Theme.track.color)
                .pressable(id: "chip\(i)\(tier.rawValue)", label: words.tier(tier), selected: merge) {
                    if merge { merging = (part, tier) }
                }
                .at(x, y + StockView.chipY, StockView.chipW - 14, StockView.chipH, k: k)
            TierMark(tier: tier).at(x + 26 - TierMark.side / 2, y + 70 - TierMark.side / 2, TierMark.side, TierMark.side, k: k)
                .allowsHitTesting(false)
            gameText("x\(n)", FontName.bold, FontSize.ui, n > 0 ? Theme.text : Theme.muted, k: k)
                .accessibilityIdentifier("count\(i)\(tier.rawValue)")
                .allowsHitTesting(false)
                .at(x + 40, y + 46, StockView.chipW - 66, 40, k: k, alignment: .trailing)
            gameText(merge ? texts.get("grand_gear_stock_merge") : words.tier(tier), FontName.regular, FontSize.small, merge ? Theme.accent : Theme.muted, k: k)
                .allowsHitTesting(false)
                .at(x + 10, y + 16, StockView.chipW - 30, 30, k: k, alignment: .leading)
        }
        gameText(texts.get("grand_gear_stock_shards"), FontName.regular, FontSize.small, Theme.muted, k: k)
            .at(StockView.shardX, y + 70, 220, 30, k: k, alignment: .leading)
        ForEach(0..<EconomyRules.shardsPerPart, id: \.self) { dot in
            Circle().fill((dot < have ? Theme.accent : Theme.track).color)
                .at(StockView.shardX + 2 + CGFloat(dot) * 40, y + 32, 28, 28, k: k)
        }
        gameText("\(have) / \(EconomyRules.shardsPerPart)", FontName.bold, FontSize.ui, ready ? Theme.accent : Theme.text, k: k)
            .accessibilityIdentifier("shards\(i)")
            .at(StockView.shardX + 130, y + 20, 100, 40, k: k, alignment: .leading)
        Plate(label: assembleLabel, primary: ready, fontName: FontName.bold, fontSize: FontSize.ui, k: k, enabled: ready)
            .pressable(id: "assemble\(i)", label: assembleLabel, selected: ready) { if ready { assemble(part) } }
            .at(StockView.rowX + StockView.rowW - 200, y + 28, 180, 62, k: k)
    }

    @ViewBuilder
    private func tile(_ index: Int, _ kind: Consumable, k: CGFloat) -> some View {
        let x = StockView.rowX + CGFloat(index) * (StockView.rowW / 2 + 6)
        let w = StockView.rowW / 2 - 6
        let n = wallet.economy.consumables(kind)
        RoundedRectangle(cornerRadius: 18 * k).fill(Theme.panel.color).at(x, StockView.tileY, w, StockView.tileH, k: k)
        Theme.accent.color.at(x, StockView.tileY + StockView.tileH - 48, 6, 28, k: k)
        gameText(words.consumable(kind), FontName.bold, FontSize.ui, Theme.text, k: k)
            .at(x + 24, StockView.tileY + StockView.tileH - 62, w - 160, 44, k: k, alignment: .leading)
        gameText("x\(n)", FontName.bold, FontSize.ui, n > 0 ? Theme.accent : Theme.muted, k: k)
            .accessibilityIdentifier("consumable\(index)")
            .at(x + w - 130, StockView.tileY + StockView.tileH - 62, 106, 44, k: k, alignment: .trailing)
        gameText(words.consumableNote(kind), FontName.regular, FontSize.small, Theme.muted, k: k)
            .at(x + 24, StockView.tileY + 18, w - 54, 32, k: k, alignment: .leading)
    }

    @ViewBuilder
    private func board(k: CGFloat) -> some View {
        let parts = Garage.parts(wallet.economy.config)
        ScreenHead(texts: texts, title: texts.get("grand_gear_stock_title"), backId: "stockBack", k: k, back: back)
        noteLine(k: k)
        ForEach(parts.indices, id: \.self) { i in row(i, parts[i], k: k) }
        ForEach(Consumable.allCases.indices, id: \.self) { i in tile(i, Consumable.allCases[i], k: k) }
    }

    var body: some View {
        if let merging {
            MergeView(texts: texts, wallet: wallet, part: merging.part, tier: merging.tier) { self.merging = nil }
                .rayOnce(.merge, .mergeLine, wallet: wallet, texts: texts)
        } else {
            BoardScreen(covered: false, content: board, cover: { _ in EmptyView() })
                .onReceive(second) { _ in wallet.tick() }
                .rayOnce(.stock, .stockLine, wallet: wallet, texts: texts)
                .task(id: noted) {
                    guard !note.isEmpty else { return }
                    try? await Task.sleep(nanoseconds: StockView.noteNs)
                    if !Task.isCancelled { note = "" }
                }
        }
    }
}
