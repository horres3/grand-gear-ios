import GrandGearSim
import SwiftUI

private let noteNs: UInt64 = 2_000_000_000

private func percent(_ quality: Double) -> String { String(Int((quality * 100 + 0.5).rounded(.down))) }

func enginePlate(_ edge: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, fill: UIColor = Theme.panel, k: CGFloat) -> some View {
    ZStack {
        RoundedRectangle(cornerRadius: 16 * k).fill(edge.color)
        RoundedRectangle(cornerRadius: 13 * k).fill(fill.color).padding(3 * k)
    }
    .at(x, y, w, h, k: k)
}

func engineLine(_ string: String, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ alignment: Alignment, _ color: UIColor, size: CGFloat = FontSize.small, k: CGFloat) -> some View {
    gameText(string, size <= FontSize.small ? FontName.regular : FontName.bold, size, color, k: k)
        .allowsHitTesting(false)
        .at(x, top - size * (capPart + 0.6), w, size * 1.2, k: k, alignment: alignment)
}

private struct ArtLabel {
    let text: String
    let x: CGFloat
    let y: CGFloat
    var below = ""
}

private enum NodeAction { case choose, refine, swap, cancel, install }

struct EngineView: View {
    private static let colX: CGFloat = 864
    private static let colW: CGFloat = 386
    private static let colTop: CGFloat = 606
    private static let cardH: CGFloat = 86
    private static let openH: CGFloat = 156
    private static let buildH: CGFloat = 112
    private static let tabW: CGFloat = 800
    private static let tabGap: CGFloat = 6

    let data: GameData
    @ObservedObject var wallet: Wallet
    let carIndex: Int
    @Binding var selected: Int
    let back: () -> Void
    let order: (String, String?) -> Void
    let shop: () -> Void
    let swap: (Int) throws -> InstallResult
    let strip: (WorkOrder) -> Bool
    @State private var note = ""
    @State private var noted = 0
    @State private var half = ""
    @State private var mile = ""
    private let second = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var texts: Texts { data.texts }
    private var words: EngineTexts { EngineTexts(texts: texts) }
    private var nodes: [EngineNode] { data.works.nodes.filter { EngineSpot.of($0.id) != nil } }
    private var carId: String { data.cars[carIndex].config.id }
    private var open: Int { Swift.min(Swift.max(selected, 0), nodes.count - 1) }

    private func cardTop(_ i: Int) -> CGFloat {
        EngineView.colTop - (0..<i).reduce(0) { $0 + ($1 == open ? EngineView.openH : EngineView.cardH) + 8 }
    }

    private func say(_ text: String) {
        note = text
        noted += 1
    }

    private func swapped(_ number: Int) {
        do {
            if case .fitted = try swap(number) { say(texts.get("grand_gear_engine_swapped")) } else { say(texts.get("grand_gear_common_soon")) }
        } catch {
            say("\(error)")
        }
    }

    private func color(_ view: NodeView) -> UIColor {
        switch view.state {
        case .inQueue, .inShop: return Theme.accent2
        default: return view.fit.map { Theme.tier(EngineNodes.tier(data.works, $0.quality)) } ?? Theme.accent
        }
    }

    private func statusColor(_ view: NodeView) -> UIColor {
        switch view.state {
        case .factory: return Theme.muted
        case .fitted: return color(view)
        default: return Theme.accent2
        }
    }

    private func status(_ view: NodeView) -> String {
        let work = view.workId.map(words.work) ?? ""
        switch view.state {
        case .factory: return texts.get("grand_gear_engine_state_factory")
        case .fitted:
            let quality = view.fit?.quality ?? 0
            return texts.format("grand_gear_engine_state_fitted", work, words.tier(EngineNodes.tier(data.works, quality)), percent(quality))
        case .inQueue: return texts.format("grand_gear_engine_state_queue", work)
        case .inShop: return texts.format("grand_gear_engine_state_shop", work, ShopClock.text(view.leftMs))
        case .ready: return texts.format("grand_gear_engine_state_ready", work)
        }
    }

    private func actions(_ view: NodeView, _ variants: Int) -> [NodeAction] {
        switch view.state {
        case .factory: return [.choose]
        case .fitted: return variants > 1 ? [.refine, .swap] : [.refine]
        case .inQueue: return [.cancel]
        case .inShop: return []
        case .ready: return [.install]
        }
    }

    private func label(_ action: NodeAction) -> String {
        switch action {
        case .choose: return texts.get("grand_gear_engine_action_choose")
        case .refine: return texts.get("grand_gear_engine_action_refine")
        case .swap: return texts.get("grand_gear_engine_action_swap")
        case .cancel: return texts.get("grand_gear_engine_action_cancel")
        case .install: return texts.get("grand_gear_engine_action_install")
        }
    }

    private func act(_ action: NodeAction, _ view: NodeView, _ node: EngineNode) {
        let fitted = view.fit?.workId
        switch action {
        case .choose: order(node.id, nil)
        case .refine: order(node.id, fitted)
        case .swap: order(node.id, EngineNodes.swapChoice(EngineNodes.variants(data, carIndex, node.id).map(\.id), fitted, Set(wallet.workshop.shelf(carId).keys)))
        case .cancel:
            guard let number = view.order?.number else { return }
            if case .cancelled = wallet.cancelWork(number) { say(texts.get("grand_gear_engine_cancelled")) } else { say(texts.get("grand_gear_shop_started")) }
        case .install:
            guard let ready = view.order else { return }
            let wait = wallet.workshop.retryLeftMs(ready.number, nowMs: wallet.now)
            if wait > 0 { return say(words.retry(wait)) }
            guard ready.kind == .swap else { return strip(ready) ? () : say(texts.get("grand_gear_common_soon")) }
            swapped(ready.number)
        }
    }

    private func layoutText(_ layout: String) -> String {
        let key = "grand_gear_engine_layout_\(layout.lowercased())"
        let text = texts.get(key)
        return text == key ? layout : text
    }

    private func aspirationText(_ turbines: Int) -> String {
        texts.get(turbines == 0 ? "grand_gear_engine_aspiration_na" : turbines == 1 ? "grand_gear_engine_aspiration_turbo" : "grand_gear_engine_aspiration_twin")
    }

    private var labels: [ArtLabel] {
        let soon = texts.get("grand_gear_engine_soon")
        let later = { (tab: String) in texts.format("grand_gear_engine_soon_label", words.tab(tab), soon) }
        return [
            ArtLabel(text: later("valvetrain"), x: -24, y: 30), ArtLabel(text: later("air"), x: 664, y: 30), ArtLabel(text: later("fuel"), x: 664, y: 62),
            ArtLabel(text: words.tab("cooling"), x: -24, y: 290, below: soon), ArtLabel(text: later("exhaust"), x: 664, y: 250),
            ArtLabel(text: later("oil"), x: 20, y: 486), ArtLabel(text: texts.get("grand_gear_engine_to_gearbox"), x: 740, y: 446),
        ]
    }

    @ViewBuilder
    private func head(k: CGFloat) -> some View {
        let shopWorks = wallet.workshop
        let now = wallet.now
        let shape = data.cars[carIndex].shape
        let working = shopWorks.working(now)
        let shelf = EngineNodes.shelfReady(shopWorks, nowMs: now)
        let busy = working != nil || shelf > 0
        let shopText = texts.get("grand_gear_engine_shop")
        let shopStatus = working.map {
            texts.format("grand_gear_engine_shop_busy", ShopClock.text(shopWorks.leftMs($0.number, nowMs: now)), String(shelf))
        } ?? texts.format("grand_gear_engine_shop_idle", String(shelf))
        boardKey(texts.get("grand_gear_common_button_back"), 30, 636, 200, 60, id: "engineBack", k: k, action: back)
        engineLine(texts.get("grand_gear_engine_title"), 250, 702, 520, .leading, Theme.text, size: FontSize.title, k: k)
        engineLine(
            texts.format(
                "grand_gear_engine_subtitle", data.cars[carIndex].config.name, shape.name, texts.number(shape.displacementL, digits: 1), layoutText(shape.layout),
                aspirationText(shape.turbines)
            ), 250, 644, 520, .leading, Theme.muted, k: k
        )
        .accessibilityIdentifier("engineSubtitle")
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 16 * k).fill((busy ? Theme.accent2 : Theme.shade2).color)
            RoundedRectangle(cornerRadius: 13 * k).fill(Theme.track.color).padding(3 * k)
            HStack(spacing: 14 * k) {
                gameText(shopText, FontName.bold, FontSize.ui, Theme.text, k: k).fixedSize()
                gameText(shopStatus, FontName.regular, FontSize.small, busy ? Theme.accent2 : Theme.muted, k: k).accessibilityIdentifier("engineShopStatus")
            }
            .padding(.horizontal, 18 * k)
        }
        .pressable(id: "engineShop", label: shopText, action: shop)
        .at(790, 636, 300, 60, k: k)
        engineLine(texts.integer(wallet.balance), 1100, 694, 150, .trailing, Theme.accent, size: FontSize.ui, k: k).accessibilityIdentifier("engineBalance")
        engineLine(texts.get("grand_gear_garage_credits_label"), 1100, 656, 150, .trailing, Theme.muted, k: k)
    }

    @ViewBuilder
    private func art(_ views: [NodeView], k: CGFloat) -> some View {
        let shape = data.cars[carIndex].shape
        let geo = EngineGeometry(cylinders: shape.cylinders, turbines: shape.turbines)
        let frame = EngineFrame.fit(EngineArtSize.area)
        let spots = nodes.compactMap { EngineSpot.of($0.id) }
        let looks = Dictionary(uniqueKeysWithValues: views.indices.map { i in
            (spots[i], SpotLook(color: color(views[i]), dashed: views[i].state == .inShop || views[i].state == .inQueue, ready: views[i].state == .ready, selected: i == open))
        })
        let numbers = Dictionary(uniqueKeysWithValues: spots.indices.map { (spots[$0], String($0 + 1)) })
        let whole = frame.rect(ArtBox(x: EngineArtSize.left, y: 0, w: EngineArtSize.w, h: EngineArtSize.h))
        let soon = texts.get("grand_gear_common_soon")
        enginePlate(Theme.shade2, 30, 96, 820, 510, k: k)
        Canvas { ctx, _ in
            EngineArt(geo: geo).draw(
                EnginePen(ctx: ctx, frame: frame, k: k), { looks[$0] ?? SpotLook(color: Theme.shade2, dashed: false, ready: false, selected: false) }, numbers: numbers
            )
        }
        .allowsHitTesting(false)
        .at(0, 0, Board.w, Board.h, k: k)
        ForEach(labels.indices, id: \.self) { i in
            let l = labels[i]
            let size = FontSize.small * 0.8
            engineLine(l.text, frame.x(l.x), frame.y(l.y), 230, .leading, Theme.muted, size: size, k: k)
            if !l.below.isEmpty { engineLine(l.below, frame.x(l.x), frame.y(l.y + 30), 230, .leading, Theme.muted, size: size, k: k) }
        }
        Color.clear.pressable(id: "engineArt", label: soon) { say(soon) }.at(whole.minX, whole.minY, whole.width, whole.height, k: k)
        ForEach(spots.indices, id: \.self) { i in
            let r = frame.rect(geo.zone(spots[i]))
            Color.clear.pressable(id: "engineSpot\(i)", label: words.node(spots[i].nodeId), selected: i == open) { selected = i }
                .at(r.minX, r.minY, r.width, r.height, k: k)
        }
        let tabs = data.works.systems
        let tabW = (EngineView.tabW - EngineView.tabGap * CGFloat(tabs.count - 1)) / CGFloat(tabs.count)
        ForEach(tabs.indices, id: \.self) { i in
            let active = !tabs[i].nodes.isEmpty
            let x = 40 + CGFloat(i) * (tabW + EngineView.tabGap)
            ZStack {
                RoundedRectangle(cornerRadius: 12 * k).fill((active ? Theme.accent : Theme.shade2).color)
                RoundedRectangle(cornerRadius: 9 * k).fill(Theme.panel.color).padding(3 * k)
                gameText(words.tab(tabs[i].id), FontName.regular, FontSize.small, active ? Theme.text : Theme.muted, k: k).padding(.horizontal, 7 * k)
            }
            .pressable(id: "engineTab\(i)", label: words.tab(tabs[i].id), selected: active) { if !active { say(soon) } }
            .at(x, 106, tabW, 44, k: k)
        }
    }

    @ViewBuilder
    private func column(_ views: [NodeView], k: CGFloat) -> some View {
        let x = EngineView.colX
        let w = EngineView.colW
        ForEach(nodes.indices, id: \.self) { i in
            let top = cardTop(i)
            let h = i == open ? EngineView.openH : EngineView.cardH
            ZStack {
                RoundedRectangle(cornerRadius: 16 * k).fill((i == open ? Theme.accent : Theme.shade2).color)
                RoundedRectangle(cornerRadius: 13 * k).fill(Theme.panel.color).padding(3 * k)
            }
            .pressable(id: "engineNode\(i)", label: words.node(nodes[i].id), selected: i == open) { selected = i }
            .at(x, top - h, w, h, k: k)
            Circle().fill(color(views[i]).color).allowsHitTesting(false).at(x + 16, top - 63, 40, 40, k: k)
            engineLine(String(i + 1), x + 16, top - 30, 40, .center, Theme.bg, k: k)
            engineLine(words.node(nodes[i].id), x + 68, top - 14, w - 82, .leading, Theme.text, size: FontSize.ui, k: k)
            engineLine(status(views[i]), x + 68, top - 52, w - 82, .leading, statusColor(views[i]), k: k).accessibilityIdentifier("engineStatus\(i)")
        }
        let view = views[open]
        let kinds = actions(view, EngineNodes.variants(data, carIndex, nodes[open].id).count)
        let bottom = cardTop(open) - EngineView.openH + 12
        let width = (w - 28 - CGFloat(kinds.count - 1) * 10) / CGFloat(Swift.max(kinds.count, 1))
        ForEach(kinds.indices, id: \.self) { j in
            boardKey(
                label(kinds[j]), x + 14 + CGFloat(j) * (width + 10), bottom, width, 54, primary: j == 0 && view.state != .inQueue,
                size: kinds.count > 1 ? FontSize.small : FontSize.ui, id: "engineAction\(j)", k: k
            ) { act(kinds[j], view, nodes[open]) }
        }
        let buildTop = cardTop(nodes.count)
        enginePlate(Theme.shade2, x, buildTop - EngineView.buildH, w, EngineView.buildH, k: k)
        engineLine(texts.get("grand_gear_engine_build_title"), x + 16, buildTop - 12, w - 32, .leading, Theme.accent, k: k)
        engineLine(texts.get("grand_gear_engine_build_half"), x + 16, buildTop - 44, 150, .leading, Theme.muted, k: k)
        engineLine(half, x + 160, buildTop - 44, w - 176, .trailing, Theme.text, k: k).accessibilityIdentifier("engineHalf")
        engineLine(texts.get("grand_gear_engine_build_mile"), x + 16, buildTop - 76, 150, .leading, Theme.muted, k: k)
        engineLine(mile, x + 160, buildTop - 76, w - 176, .trailing, Theme.text, k: k).accessibilityIdentifier("engineMile")
        engineLine(texts.get("grand_gear_engine_hint"), x, 124, w, .leading, Theme.muted, k: k)
    }

    @ViewBuilder
    private func board(k: CGFloat) -> some View {
        let views = nodes.map { EngineNodes.view(wallet.workshop, carId: carId, nodeId: $0.id, nowMs: wallet.now) }
        head(k: k)
        art(views, k: k)
        column(views, k: k)
        if !note.isEmpty {
            enginePlate(Theme.shade2, 340, 22, 600, 56, k: k).allowsHitTesting(false)
            gameText(note, FontName.regular, FontSize.small, Theme.text, k: k).accessibilityIdentifier("engineNote").allowsHitTesting(false).at(350, 22, 580, 56, k: k)
        }
    }

    var body: some View {
        BoardScreen(covered: false, content: board, cover: { _ in EmptyView() })
            .onReceive(second) { _ in wallet.tick() }
            .rayOnce(.engineOrder, .engineOrderLine, wallet: wallet, texts: texts, active: !wallet.workshop.orderList.isEmpty, arg: String(data.works.shop.raceCutMs / 60_000))
            .task(id: noted) {
                guard !note.isEmpty else { return }
                try? await Task.sleep(nanoseconds: noteNs)
                if !Task.isCancelled { note = "" }
            }
            .task(id: data.built(carIndex)) {
                let car = data.built(carIndex)
                let works = data.works
                let tune = data.tune
                let share = data.flashShare[car.id] ?? 0
                let suspension = data.suspension
                let texts = texts
                let measured = await Task.detached(priority: .userInitiated) { () -> [String] in
                    guard let stock = try? EngineFit.built(car, works, .factorySetup, tune, share) else { return ["-", "-"] }
                    return [Sim.halfMileM, Sim.mileM].map { distance in
                        guard let now = try? EngineCompare.byLights(car, distanceM: distance, suspension: suspension).timeFinish else { return "-" }
                        if stock.engine == car.engine { return texts.format("grand_gear_engine_build_same", texts.number(now)) }
                        guard let before = try? EngineCompare.byLights(stock, distanceM: distance, suspension: suspension).timeFinish else { return "-" }
                        return texts.format("grand_gear_engine_build_change", texts.number(before), texts.number(now))
                    }
                }.value
                half = measured[0]
                mile = measured[1]
            }
    }
}

struct EngineOrderView: View {
    static let shortKit = "pistons_short"
    private static let cardsX: CGFloat = 30
    private static let cardsW: CGFloat = 1220
    private static let cardsTop: CGFloat = 610
    private static let cardH: CGFloat = 360
    private static let chipX: CGFloat = 50
    private static let chipW: CGFloat = 150

    let data: GameData
    @ObservedObject var wallet: Wallet
    let carIndex: Int
    let nodeId: String
    let back: () -> Void
    @State private var selected: Int
    @State private var tier: PartTier
    @State private var note = ""
    @State private var halves: [Double?]?
    @State private var miles: [Double?]?
    private let second = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(data: GameData, wallet: Wallet, carIndex: Int, nodeId: String, preselect: String?, back: @escaping () -> Void) {
        self.data = data
        self.wallet = wallet
        self.carIndex = carIndex
        self.nodeId = nodeId
        self.back = back
        let variants = EngineNodes.variants(data, carIndex, nodeId)
        _selected = State(initialValue: Swift.max(variants.firstIndex { $0.id == preselect } ?? 0, 0))
        let kit = variants.first.flatMap { try? data.works.kitOf($0.id) } ?? ""
        _tier = State(initialValue: EngineOrders.firstTier(wallet.economy, kit))
    }

    private var texts: Texts { data.texts }
    private var words: EngineTexts { EngineTexts(texts: texts) }
    private var variants: [EngineWork] { EngineNodes.variants(data, carIndex, nodeId) }
    private var kit: String { variants.first.flatMap { try? data.works.kitOf($0.id) } ?? "" }
    private var kitPrice: Int { wallet.economy.config.parts.first { $0.id == kit }?.price ?? 0 }
    private var carId: String { data.cars[carIndex].config.id }
    private var noKits: Bool { PartTier.allCases.allSatisfy { wallet.economy.count(kit, $0) == 0 } }

    private var cardW: CGFloat { (EngineOrderView.cardsW - 20 * CGFloat(variants.count - 1)) / CGFloat(variants.count) }

    private func cardX(_ i: Int) -> CGFloat { EngineOrderView.cardsX + CGFloat(i) * (cardW + 20) }

    private func refusal() -> OrderResult? {
        do {
            return try wallet.workshop.refusal(carId, variants[selected].id, tier: tier, nowMs: wallet.now, economy: wallet.economy)
        } catch {
            return .needsUpdate
        }
    }

    private func reason(_ stop: OrderResult?) -> String {
        switch stop {
        case nil: return ""
        case .nodeBusy: return texts.get("grand_gear_order_block_busy")
        case .queueFull: return texts.get("grand_gear_order_block_queue")
        case .noKit: return texts.get(noKits ? "grand_gear_order_block_none" : "grand_gear_order_block_kit")
        case let .notEnoughCredits(missing): return texts.format("grand_gear_order_block_credits", texts.integer(missing))
        default: return texts.get("grand_gear_order_block_update")
        }
    }

    private func press(_ stop: OrderResult?, offersKit: Bool) {
        if offersKit {
            switch wallet.buy(wallet.nextOp("buy-kit"), carId: carId, partId: kit) {
            case .bought:
                Sounds.shared.play(.coins)
                tier = .common
                note = ""
            case let .notEnoughCredits(missing): note = texts.format("grand_gear_order_block_credits", texts.integer(missing))
            case .stockFull: note = texts.get("grand_gear_order_block_stock")
            default: note = texts.get("grand_gear_order_block_update")
            }
            return
        }
        guard stop == nil else { return }
        if case .placed = wallet.orderWork(carId: carId, workId: variants[selected].id, tier: tier) { back() }
    }

    private func gain(_ key: String, _ all: [Double?]?, _ i: Int) -> (String, UIColor) {
        guard let all else { return (texts.get("grand_gear_order_counting"), Theme.muted) }
        guard let g = all[i] else { return ("-", Theme.muted) }
        let hundredths = (g * 100 + 0.5).rounded(.down)
        return (words.gain(key, g), hundredths == 0 ? Theme.muted : g < 0 ? Theme.accent : Theme.accent2)
    }

    @ViewBuilder
    private func card(_ i: Int, k: CGFloat) -> some View {
        let shop = wallet.workshop
        let work = variants[i]
        let x = cardX(i)
        let w = cardW
        let top = EngineOrderView.cardsTop
        let fitted = shop.fitted(carId)[work.id]
        let shelf = shop.shelf(carId)[work.id]
        let state = fitted.map { texts.format("grand_gear_order_fitted", percent($0)) } ?? shelf.map { texts.format("grand_gear_order_shelf", percent($0)) } ?? ""
        let stateColor = (fitted ?? shelf).map { Theme.tier(EngineNodes.tier(data.works, $0)) } ?? Theme.muted
        let rows = (try? EngineOrders.rows(work)) ?? []
        let chipW = (w - 52) / 2
        ZStack {
            RoundedRectangle(cornerRadius: 16 * k).fill((i == selected ? Theme.accent : Theme.shade2).color)
            RoundedRectangle(cornerRadius: 13 * k).fill(Theme.panel.color).padding(3 * k)
        }
        .pressable(id: "orderCard\(i)", label: words.work(work.id), selected: i == selected) {
            selected = i
            note = ""
        }
        .at(x, top - EngineOrderView.cardH, w, EngineOrderView.cardH, k: k)
        HStack(spacing: 10 * k) {
            gameText(words.work(work.id), FontName.bold, FontSize.ui, Theme.text, k: k)
            Spacer(minLength: 0)
            gameText(state, FontName.regular, FontSize.small, stateColor, k: k).fixedSize().accessibilityIdentifier("orderState\(i)")
        }
        .allowsHitTesting(false)
        .at(x + 20, top - 60, w - 40, 44, k: k)
        Text(words.about(work.id))
            .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
            .foregroundColor(Theme.muted.color)
            .lineLimit(3)
            .minimumScaleFactor(0.6)
            .allowsHitTesting(false)
            .at(x + 20, top - 130, w - 40, 72, k: k, alignment: .topLeading)
        ForEach(rows.indices, id: \.self) { r in
            let rowTop = top - 136 - CGFloat(r) * 30
            engineLine(words.row(rows[r].kind), x + 20, rowTop, w - 40, .leading, Theme.text, k: k)
            engineLine(words.value(rows[r]), x + 20, rowTop, w - 40, .trailing, rows[r].good ? Theme.accent : Theme.accent2, k: k).accessibilityIdentifier("orderRow\(i)\(r)")
        }
        engineLine(
            shelf.map { texts.format("grand_gear_order_for_shelf", percent($0)) } ?? texts.get("grand_gear_order_for_car"), x + 20, top - 262, w - 40, .leading, Theme.muted,
            k: k
        )
        let halfGain = gain("grand_gear_order_half", halves, i)
        let mileGain = gain("grand_gear_order_mile", miles, i)
        RoundedRectangle(cornerRadius: 10 * k).fill(Theme.track.color).allowsHitTesting(false).at(x + 20, top - EngineOrderView.cardH + 16, chipW, 52, k: k)
        RoundedRectangle(cornerRadius: 10 * k).fill(Theme.track.color).allowsHitTesting(false).at(x + 32 + chipW, top - EngineOrderView.cardH + 16, chipW, 52, k: k)
        gameText(halfGain.0, FontName.regular, FontSize.small, halfGain.1, k: k).accessibilityIdentifier("orderHalf\(i)").allowsHitTesting(false)
            .at(x + 26, top - EngineOrderView.cardH + 16, chipW - 12, 52, k: k)
        gameText(mileGain.0, FontName.regular, FontSize.small, mileGain.1, k: k).accessibilityIdentifier("orderMile\(i)").allowsHitTesting(false)
            .at(x + 38 + chipW, top - EngineOrderView.cardH + 16, chipW - 12, 52, k: k)
    }

    @ViewBuilder
    private func board(k: CGFloat) -> some View {
        let shop = wallet.workshop
        let economy = wallet.economy
        let car = data.cars[carIndex].config
        let p = shop.price(carId, variants[selected].id)
        let stop = refusal()
        let offersKit = stop == .noKit && noKits
        let takesKit = (p?.kits ?? 1) > 0
        let priceText = p.map {
            $0.kind == .swap
                ? texts.get("grand_gear_order_price_free")
                : $0.kits == 0 ? texts.format("grand_gear_order_price_fee", texts.integer($0.fee)) : texts.format("grand_gear_order_price", String($0.kits), texts.integer($0.fee))
        } ?? ""
        let label = offersKit
            ? texts.format("grand_gear_order_buy_kit", texts.integer(kitPrice))
            : texts.get(p?.kind == .refine ? "grand_gear_order_button_refine" : p?.kind == .swap ? "grand_gear_order_button_swap" : "grand_gear_order_button_new")
        let enabled = stop == nil || (offersKit && economy.balance >= kitPrice)
        boardKey(texts.get("grand_gear_common_button_back"), 30, 636, 200, 60, id: "orderBack", k: k, action: back)
        engineLine(words.node(nodeId), 250, 702, 980, .leading, Theme.text, size: FontSize.title, k: k)
        engineLine(texts.format("grand_gear_order_subtitle", car.name), 250, 644, 980, .leading, Theme.muted, k: k)
        ForEach(variants.indices, id: \.self) { i in card(i, k: k) }
        enginePlate(Theme.shade2, 30, 96, 1220, 140, k: k)
        if takesKit {
            engineLine(texts.get("grand_gear_order_price_label"), EngineOrderView.chipX, 224, 400, .leading, Theme.muted, k: k)
        }
        ForEach(takesKit ? Array(PartTier.allCases.indices) : [], id: \.self) { i in
            let t = PartTier.allCases[i]
            let x = EngineOrderView.chipX + CGFloat(i) * (EngineOrderView.chipW + 10)
            ZStack {
                RoundedRectangle(cornerRadius: 12 * k).fill((t == tier ? Theme.accent : Theme.shade2).color)
                RoundedRectangle(cornerRadius: 9 * k).fill(Theme.track.color).padding(3 * k)
            }
            .pressable(id: "orderTier\(i)", label: words.tier(t), selected: t == tier) {
                tier = t
                note = ""
            }
            .at(x, 112, EngineOrderView.chipW, 56, k: k)
            TierMark(tier: t).allowsHitTesting(false).at(x + 34 - TierMark.side / 2, 140 - TierMark.side / 2, TierMark.side, TierMark.side, k: k)
            gameText("x\(economy.count(kit, t))", FontName.bold, FontSize.ui, t == tier ? Theme.text : Theme.muted, k: k)
                .accessibilityIdentifier("orderCount\(i)")
                .allowsHitTesting(false)
                .at(x + 56, 112, EngineOrderView.chipW - 72, 56, k: k, alignment: .trailing)
        }
        engineLine(priceText, 550, 202, 330, .leading, Theme.text, size: FontSize.ui, k: k).accessibilityIdentifier("orderPrice")
        engineLine(p.map { texts.format("grand_gear_order_time", words.duration($0.durationMs)) } ?? "", 550, 140, 330, .leading, Theme.accent2, k: k)
            .accessibilityIdentifier("orderTime")
        engineLine(note.isEmpty ? reason(stop) : note, 900, 226, 340, .leading, Theme.accent2, k: k).accessibilityIdentifier("orderReason")
        Plate(label: label, primary: stop == nil, fontName: FontName.bold, fontSize: FontSize.ui, k: k, enabled: enabled)
            .pressable(id: "orderGo", label: label, selected: stop == nil) { press(stop, offersKit: offersKit) }
            .at(900, 108, 340, 72, k: k)
        engineLine(texts.get("grand_gear_order_hint"), 30, 74, 1220, .leading, Theme.muted, k: k)
    }

    var body: some View {
        BoardScreen(covered: false, content: board, cover: { _ in EmptyView() })
            .onReceive(second) { _ in wallet.tick() }
            .rayOnce(.engineShort, .engineShortLine, wallet: wallet, texts: texts, active: variants.contains { $0.id == EngineOrderView.shortKit })
            .task {
                let car = data.built(carIndex)
                let works = data.works
                let tune = data.tune
                let share = data.flashShare[car.id] ?? 0
                let suspension = data.suspension
                let ids = variants.map(\.id)
                let setup = (try? wallet.workshop.setup(car.id)) ?? .factorySetup
                let shelf = wallet.workshop.shelf(car.id)
                let gains = await Task.detached(priority: .userInitiated) { () -> [[Double?]] in
                    [Sim.halfMileM, Sim.mileM].map { distance in
                        let now = try? ShiftSearch.bestTime(car, distanceM: distance, suspension: suspension)
                        return ids.map { id in
                            guard let now else { return nil }
                            return try? EngineOrders.gain(car, works, setup, id, tune, share, suspension, distanceM: distance, quality: shelf[id] ?? 1, nowTime: now)
                        }
                    }
                }.value
                halves = gains[0]
                miles = gains[1]
            }
    }
}

struct EngineShopView: View {
    private static let left: CGFloat = 30
    private static let width: CGFloat = 1220
    private static let postY: CGFloat = 430
    private static let postH: CGFloat = 176
    private static let queueY: CGFloat = 270
    private static let queueH: CGFloat = 148
    private static let shelfY: CGFloat = 96
    private static let shelfH: CGFloat = 162
    private static let shelfRows = 2

    let data: GameData
    @ObservedObject var wallet: Wallet
    let back: () -> Void
    let swap: (Int) throws -> InstallResult
    let strip: (WorkOrder) -> Bool
    @State private var note = ""
    @State private var noted = 0
    private let second = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var texts: Texts { data.texts }
    private var words: EngineTexts { EngineTexts(texts: texts) }
    private var rules: ShopRules { data.works.shop }

    private func say(_ text: String) {
        note = text
        noted += 1
    }

    private func swapped(_ number: Int) {
        do {
            if case .fitted = try swap(number) { say(texts.get("grand_gear_engine_swapped")) } else { say(texts.get("grand_gear_common_soon")) }
        } catch {
            say("\(error)")
        }
    }

    private func name(_ order: WorkOrder) -> String { words.orderName(data.cars, data.works, carId: order.carId, workId: order.workId) }

    private func cancel(_ order: WorkOrder) {
        guard EngineNodes.known(wallet.workshop, order) else { return say(texts.get("grand_gear_order_block_update")) }
        if case .cancelled = wallet.cancelWork(order.number) { say(texts.get("grand_gear_engine_cancelled")) } else { say(texts.get("grand_gear_shop_started")) }
    }

    private func install(_ order: WorkOrder) {
        let wait = wallet.workshop.retryLeftMs(order.number, nowMs: wallet.now)
        if wait > 0 { return say(words.retry(wait)) }
        guard order.kind == .swap else { return strip(order) ? () : say(texts.get("grand_gear_common_soon")) }
        swapped(order.number)
    }

    @ViewBuilder
    private func post(_ working: WorkOrder?, now: Int64, k: CGFloat) -> some View {
        let x = EngineShopView.left
        let w = EngineShopView.width
        let y = EngineShopView.postY
        let top = y + EngineShopView.postH
        let busy = working != nil
        enginePlate(busy ? Theme.accent2 : Theme.shade2, x, y, w, EngineShopView.postH, k: k)
        engineLine(texts.get("grand_gear_shop_working"), x + 20, top - 14, 400, .leading, busy ? Theme.accent2 : Theme.muted, k: k)
        engineLine(working.map(name) ?? texts.get("grand_gear_shop_free"), x + 20, top - 50, w - 300, .leading, busy ? Theme.text : Theme.muted, size: FontSize.ui, k: k)
            .accessibilityIdentifier("shopWorking")
        if let working {
            let left = wallet.workshop.leftMs(working.number, nowMs: now)
            let cap = Int64((Double(working.durationMs) * rules.raceCutShare).rounded())
            let progress = Swift.min(Swift.max(1 - CGFloat(left) / CGFloat(Swift.max(working.durationMs - working.cutMs, 1)), 0), 1)
            engineLine(ShopClock.text(left), x + w - 320, top - 22, 300, .trailing, Theme.accent2, size: FontSize.title, k: k).accessibilityIdentifier("shopClock")
            Capsule().fill(Theme.bg.color).at(x + 20, y + 52, w - 40, 16, k: k)
            if progress > 0.02 { Capsule().fill(Theme.accent2.color).at(x + 20, y + 52, (w - 40) * progress, 16, k: k) }
            engineLine(
                texts.format("grand_gear_shop_progress", words.duration(working.durationMs), words.duration(working.cutMs), words.duration(cap)), x + 20, y + 40, w - 40,
                .leading, Theme.muted, k: k
            )
            .accessibilityIdentifier("shopProgress")
        }
    }

    @ViewBuilder
    private func board(k: CGFloat) -> some View {
        let shop = wallet.workshop
        let now = wallet.now
        let all = shop.orderList
        let working = all.first { shop.phase($0.number, nowMs: now) == .working }
        let waiting = Array(all.filter { shop.phase($0.number, nowMs: now) == .waiting }.prefix(rules.waiting))
        let ready = all.filter { EngineNodes.known(shop, $0) && shop.phase($0.number, nowMs: now) == .ready }
        let slots = Swift.max(rules.waiting, 1)
        let slotW = (EngineShopView.width - 12 * CGFloat(slots - 1)) / CGFloat(slots)
        let x = EngineShopView.left
        let w = EngineShopView.width
        boardKey(texts.get("grand_gear_common_button_back"), 30, 636, 200, 60, id: "shopBack", k: k, action: back)
        engineLine(texts.get("grand_gear_engine_shop"), 250, 702, 520, .leading, Theme.text, size: FontSize.title, k: k)
        engineLine(texts.format("grand_gear_shop_subtitle", String(rules.waiting + 1)), 250, 644, 700, .leading, Theme.muted, k: k)
        if !note.isEmpty { engineLine(note, 550, 696, 700, .trailing, Theme.accent2, k: k).accessibilityIdentifier("shopNote") }
        post(working, now: now, k: k)
        ForEach(0..<rules.waiting, id: \.self) { i in
            let sx = x + CGFloat(i) * (slotW + 12)
            let top = EngineShopView.queueY + EngineShopView.queueH
            enginePlate(Theme.shade2, sx, EngineShopView.queueY, slotW, EngineShopView.queueH, k: k)
            engineLine(texts.format("grand_gear_shop_queue", String(i + 2)), sx + 16, top - 12, slotW - 32, .leading, Theme.muted, k: k)
            if i < waiting.count {
                engineLine(name(waiting[i]), sx + 16, top - 46, slotW - 32, .leading, Theme.text, k: k).accessibilityIdentifier("shopQueue\(i)")
                engineLine(words.duration(waiting[i].durationMs), sx + 16, EngineShopView.queueY + 46, slotW - 32, .trailing, Theme.accent2, k: k)
                boardKey(texts.get("grand_gear_engine_action_cancel"), sx + 16, EngineShopView.queueY + 12, 220, 48, size: FontSize.small, id: "shopCancel\(i)", k: k) {
                    cancel(waiting[i])
                }
            } else {
                engineLine(texts.get("grand_gear_shop_empty"), sx + 16, top - 46, slotW - 32, .leading, Theme.muted, k: k)
            }
        }
        let shelfTop = EngineShopView.shelfY + EngineShopView.shelfH
        enginePlate(ready.isEmpty ? Theme.shade2 : Theme.accent, x, EngineShopView.shelfY, w, EngineShopView.shelfH, k: k)
        engineLine(texts.format("grand_gear_shop_shelf", String(ready.count)), x + 20, shelfTop - 12, 500, .leading, ready.isEmpty ? Theme.muted : Theme.accent, k: k)
            .accessibilityIdentifier("shopShelf")
        if ready.count > EngineShopView.shelfRows {
            engineLine(texts.format("grand_gear_shop_more", String(ready.count - EngineShopView.shelfRows)), x + w - 420, shelfTop - 12, 400, .trailing, Theme.muted, k: k)
        }
        if ready.isEmpty { engineLine(texts.get("grand_gear_shop_shelf_empty"), x + 20, shelfTop - 60, 600, .leading, Theme.muted, k: k) }
        ForEach(Array(ready.prefix(EngineShopView.shelfRows).enumerated()), id: \.offset) { i, order in
            let rowY = shelfTop - 50 - CGFloat(i + 1) * 58
            engineLine(name(order), x + 20, rowY + 44, w - 310, .leading, Theme.text, size: FontSize.ui, k: k).accessibilityIdentifier("shopReady\(i)")
            boardKey(texts.get("grand_gear_engine_action_install"), x + w - 260, rowY + 5, 244, 48, primary: true, size: FontSize.small, id: "shopInstall\(i)", k: k) {
                install(order)
            }
        }
    }

    var body: some View {
        BoardScreen(covered: false, content: board, cover: { _ in EmptyView() })
            .onReceive(second) { _ in wallet.tick() }
            .task(id: noted) {
                guard !note.isEmpty else { return }
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                if !Task.isCancelled { note = "" }
            }
    }
}
