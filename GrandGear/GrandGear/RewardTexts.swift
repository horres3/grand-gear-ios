import Foundation
import GrandGearSim

struct Streak: Equatable {
    let inWeek: Int
    let week: Int

    init(economy: Economy, claimedNow: Bool) {
        let weekJustDone = claimedNow && economy.dailyClaims > 0 && economy.dailyDay == 1
        inWeek = weekJustDone ? economy.config.daily.count : economy.dailyDay - 1
        week = weekJustDone ? economy.dailyWeek - 1 : economy.dailyWeek
    }
}

struct RewardTexts {
    static let msPerHour: Int64 = 3_600_000
    static let msPerMinute: Int64 = 60_000

    let texts: Texts
    let config: EconomyConfig

    func tier(_ tier: PartTier) -> String {
        switch tier {
        case .common: return texts.get("grand_gear_stock_tier_common")
        case .rare: return texts.get("grand_gear_stock_tier_rare")
        case .epic: return texts.get("grand_gear_stock_tier_epic")
        }
    }

    func kind(_ kind: BoxKind) -> String {
        texts.get("grand_gear_box_kind_\(kind.rawValue.lowercased())")
    }

    func consumable(_ kind: Consumable) -> String {
        texts.get(kind == .insurance ? "grand_gear_stock_insurance_name" : "grand_gear_stock_extra_try_name")
    }

    func consumableNote(_ kind: Consumable) -> String {
        texts.get(kind == .insurance ? "grand_gear_stock_insurance_text" : "grand_gear_stock_extra_try_text")
    }

    func part(_ partId: String) -> String {
        config.parts.first { $0.id == partId }.map { texts.get($0.nameKey) } ?? partId
    }

    func gift(_ gift: DailyGift) -> String {
        texts.format("grand_gear_box_daily_gift", part(gift.partId), tier(gift.tier))
    }

    func daily(_ result: DailyResult) -> String {
        switch result {
        case .shard(let partId):
            return texts.format("grand_gear_box_daily_shard", part(partId))
        case .parts(let parts, let credits):
            let list = parts.map(gift).joined(separator: ", ")
            let paid = credits > 0 ? texts.format("grand_gear_box_daily_stock_credits", String(credits)) : ""
            if list.isEmpty { return paid }
            let received = texts.format("grand_gear_box_daily_parts", list)
            return paid.isEmpty ? received : received + ". " + paid
        case .box(let grant):
            return texts.get(grant == .queued ? "grand_gear_box_daily_box_queued" : "grand_gear_box_daily_box")
        case .alreadyToday, .alreadyDone:
            return ""
        }
    }

    func dayCaption(_ reward: DailyReward, week: Int) -> String {
        switch reward {
        case .shard: return texts.get("grand_gear_box_day_shard")
        case .part: return texts.get("grand_gear_box_day_part")
        case .box: return texts.get("grand_gear_box_day_box")
        case .weekEnd:
            return week == 0
                ? texts.format("grand_gear_box_day_parts", String(config.weekEndFirstCommonParts))
                : texts.get("grand_gear_box_day_rare")
        }
    }

    func revealTitle(_ kind: BoxKind) -> String {
        texts.format("grand_gear_box_reveal_title", self.kind(kind))
    }

    func reveal(_ given: BoxContents, stockCredits: Int) -> [String] {
        var lines: [String] = []
        if given.credits > 0 { lines.append(texts.format("grand_gear_box_reveal_credits", String(given.credits))) }
        lines += given.shards.map { texts.format("grand_gear_box_reveal_shard", part($0)) }
        lines += given.parts.map(gift)
        lines += given.consumables.map(consumable)
        if stockCredits > 0 { lines.append(texts.format("grand_gear_box_daily_stock_credits", String(stockCredits))) }
        return lines
    }

    func oddsHead(_ kind: BoxKind) -> String {
        texts.format(
            "grand_gear_box_odds_head",
            texts.get("grand_gear_box_odds_source_\(kind.rawValue.lowercased())"),
            String(config.boxes.of(kind).timerMs / RewardTexts.msPerHour)
        )
    }

    func oddsAlways(_ kind: BoxKind) -> String {
        let box = config.boxes.of(kind)
        var items: [String] = []
        if box.creditsMax > 0 { items.append(texts.format("grand_gear_box_odds_credits", String(box.creditsMin), String(box.creditsMax))) }
        if box.shards > 0 { items.append(texts.format("grand_gear_box_odds_shards", String(box.shards))) }
        if box.commonParts > 0 { items.append(texts.format("grand_gear_box_odds_parts", String(box.commonParts))) }
        if box.consumables > 0 { items.append(texts.format("grand_gear_box_odds_consumables", String(box.consumables))) }
        return texts.format("grand_gear_box_odds_always", items.joined(separator: ", "))
    }

    func oddsBonus(_ kind: BoxKind) -> String {
        let box = config.boxes.of(kind)
        return box.bonusChancePercent == 0
            ? texts.get("grand_gear_box_odds_no_bonus")
            : texts.format("grand_gear_box_odds_bonus", String(box.bonusChancePercent), tier(box.bonusTier))
    }

    func raceBox(_ grant: BoxGrant) -> String {
        switch grant {
        case .placed: return texts.get("grand_gear_race_result_box")
        case .noSlot: return texts.get("grand_gear_race_result_box_full")
        case .queued, .alreadyToday, .alreadyDone: return ""
        }
    }

    func outlook(_ outlook: RaceBoxOutlook) -> String {
        switch outlook {
        case .waits: return texts.get("grand_gear_menu_box_first")
        case .usedToday: return texts.get("grand_gear_menu_box_tomorrow")
        case .noSlot: return texts.get("grand_gear_menu_box_no_slot")
        }
    }

    func mergeGoal(_ partId: String, _ tier: PartTier) -> String {
        texts.format(
            "grand_gear_merge_goal",
            part(partId),
            String(config.merge.partsNeeded),
            self.tier(tier),
            self.tier(PartTier.allCases[Swift.min(tier.rawValue + 1, PartTier.allCases.count - 1)])
        )
    }

    func mergeLegend(_ zone: MergeZone) -> String {
        switch zone {
        case .green: return texts.get("grand_gear_merge_legend_green")
        case .blue: return texts.format("grand_gear_merge_legend_blue", String(config.merge.blueRefund))
        case .purple: return texts.format("grand_gear_merge_legend_purple", String(config.merge.purpleRefund))
        case .miss: return texts.format("grand_gear_merge_legend_miss", String(config.merge.cooldownMs / RewardTexts.msPerMinute))
        }
    }

    func mergeResult(_ result: MergeResult) -> (text: String, refund: String) {
        switch result {
        case .merged(_, let tier, let refunded):
            return (
                texts.format("grand_gear_merge_result_merged", self.tier(tier)),
                refunded > 0 ? texts.format("grand_gear_merge_result_refund", String(refunded)) : ""
            )
        case .missed:
            return (texts.format("grand_gear_merge_result_missed", String(config.merge.cooldownMs / RewardTexts.msPerMinute)), "")
        default:
            return (texts.get("grand_gear_merge_result_refused"), "")
        }
    }
}

final class MergeGame: ObservableObject {
    static let maxFrameS = 0.1

    let wallet: Wallet
    let part: PartDef
    let tier: PartTier
    let run: MergeRun
    @Published private(set) var started = false
    @Published private(set) var position: Double
    private(set) var result: MergeResult?
    private(set) var zone = MergeZone.miss
    private var acc = 0.0
    private var press = false
    private var last: Date?

    init(wallet: Wallet, part: PartDef, tier: PartTier, seed: Int64) {
        self.wallet = wallet
        self.part = part
        self.tier = tier
        run = MergeRun(wallet.economy.config.merge, seed: seed)
        position = run.position
    }

    var sweeping: Bool { started && !run.finished }

    func start() -> Bool {
        guard wallet.startMerge(part.id, tier) == .started else { return false }
        last = nil
        started = true
        return true
    }

    func stop() {
        if sweeping { press = true }
    }

    func frame(_ date: Date) {
        defer { last = date }
        guard let last else { return }
        advance(date.timeIntervalSince(last))
    }

    func advance(_ delta: Double) {
        guard sweeping else { return }
        acc += Swift.min(Swift.max(delta, 0), MergeGame.maxFrameS)
        while acc >= Sim.dt && !run.finished {
            run.step(press: press)
            press = false
            acc -= Sim.dt
        }
        if run.finished {
            zone = run.pressed ?? .miss
            result = wallet.merge(part.id, tier, zone)
            switch result {
            case .merged: Sounds.shared.play(.mergeUp)
            case .missed: Sounds.shared.play(.mergeMiss)
            default: break
            }
        }
        position = run.position
    }
}
