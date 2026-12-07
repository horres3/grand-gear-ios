public enum EconomyRules {
    public static let shardsPerPart = 3
    public static let neverDay: Int64 = -1
}

private let clockBackDays: Int64 = 1
private let dailySeedStep: Int64 = 0x632B_E59B_D9B4_E019
private let boxSeedStep: Int64 = 0x2545_F491_4F6C_DD1D

public enum PartTier: Int, CaseIterable, Hashable {
    case common
    case rare
    case epic
}

public enum Consumable: String, CaseIterable, Hashable {
    case insurance = "INSURANCE"
    case extraTry = "EXTRA_TRY"
}

public enum AssembleResult: Equatable {
    case assembled(partId: String, shardsLeft: Int)
    case notEnoughShards(have: Int)
    case unknownPart
    case stockFull
    case alreadyDone
}

public struct EconomySnapshot: Equatable {
    public var balance: Int
    public var parts: [String: [Int]]
    public var shards: [String: Int]
    public var consumables: [Consumable: Int]
    public var owned: [String]
    public var seed: Int64?
    public var dailyClaims: Int
    public var claimedDay: Int64
    public var shardsGiven: Int
    public var raceDay: Int64
    public var racesToday: Int
    public var mergeReadyAtMs: Int64
    public var boxes: [BoxSlot?]
    public var boxQueue: [QueuedBox]
    public var boxesGranted: Int
    public var bronzeDay: Int64

    public init(
        balance: Int,
        parts: [String: [Int]],
        shards: [String: Int],
        consumables: [Consumable: Int],
        owned: [String],
        seed: Int64? = nil,
        dailyClaims: Int = 0,
        claimedDay: Int64 = EconomyRules.neverDay,
        shardsGiven: Int = 0,
        raceDay: Int64 = EconomyRules.neverDay,
        racesToday: Int = 0,
        mergeReadyAtMs: Int64 = 0,
        boxes: [BoxSlot?] = [],
        boxQueue: [QueuedBox] = [],
        boxesGranted: Int = 0,
        bronzeDay: Int64 = EconomyRules.neverDay
    ) {
        self.balance = balance
        self.parts = parts
        self.shards = shards
        self.consumables = consumables
        self.owned = owned
        self.seed = seed
        self.dailyClaims = dailyClaims
        self.claimedDay = claimedDay
        self.shardsGiven = shardsGiven
        self.raceDay = raceDay
        self.racesToday = racesToday
        self.mergeReadyAtMs = mergeReadyAtMs
        self.boxes = boxes
        self.boxQueue = boxQueue
        self.boxesGranted = boxesGranted
        self.bronzeDay = bronzeDay
    }
}

public struct PartDef: Equatable {
    public let id: String
    public let slot: String
    public let price: Int
    public let nameKey: String
    public let descKey: String
    public let drops: Bool

    public init(id: String, slot: String, price: Int, nameKey: String, descKey: String, drops: Bool = true) {
        self.id = id
        self.slot = slot
        self.price = price
        self.nameKey = nameKey
        self.descKey = descKey
        self.drops = drops
    }
}

public enum DailyReward: Equatable {
    case shard
    case part
    case box
    case weekEnd
}

public struct EconomyConfig: Equatable {
    public var startBalance: Int
    public var firstWinReward: Int
    public var freeRaceReward: Int
    public var raceRewardsPerDay: Int
    public var raceRewardAfterLimit: Int
    public var boxes: BoxConfig
    public var daily: [DailyReward]
    public var weekEndFirstCommonParts: Int
    public var weekEndLaterRareParts: Int
    public let parts: [PartDef]
    public let dropParts: [PartDef]
    public var startCars: [String]
    public var maxStock: Int
    public var merge: MergeConfig

    public init(
        startBalance: Int,
        firstWinReward: Int,
        freeRaceReward: Int,
        raceRewardsPerDay: Int,
        raceRewardAfterLimit: Int,
        boxes: BoxConfig,
        daily: [DailyReward],
        weekEndFirstCommonParts: Int,
        weekEndLaterRareParts: Int,
        parts: [PartDef],
        startCars: [String],
        maxStock: Int,
        merge: MergeConfig
    ) throws {
        let dropParts = parts.filter { $0.drops }
        try require(!dropParts.isEmpty, "economy: at least one part must drop from boxes and the daily reward")
        self.startBalance = startBalance
        self.firstWinReward = firstWinReward
        self.freeRaceReward = freeRaceReward
        self.raceRewardsPerDay = raceRewardsPerDay
        self.raceRewardAfterLimit = raceRewardAfterLimit
        self.boxes = boxes
        self.daily = daily
        self.weekEndFirstCommonParts = weekEndFirstCommonParts
        self.weekEndLaterRareParts = weekEndLaterRareParts
        self.parts = parts
        self.dropParts = dropParts
        self.startCars = startCars
        self.maxStock = maxStock
        self.merge = merge
    }
}

public enum GiftResult: Equatable {
    case placed(partId: String, tier: PartTier)
    case paid(credits: Int)
    case unknownPart
    case alreadyDone
}

public enum BuyResult: Equatable {
    case bought(partId: String, price: Int)
    case notEnoughCredits(missing: Int)
    case unknownPart
    case notOwned
    case stockFull
    case alreadyDone
}

public enum SpendResult: Equatable {
    case spent(left: Int, tier: PartTier = .common)
    case noPart
    case notOwned
    case unknownPart
    case alreadyDone
}

public struct DailyGift: Hashable {
    public let partId: String
    public let tier: PartTier

    public init(partId: String, tier: PartTier) {
        self.partId = partId
        self.tier = tier
    }
}

public enum DailyResult: Hashable {
    case shard(partId: String)
    case parts(parts: [DailyGift], credits: Int)
    case box(grant: BoxGrant)
    case alreadyToday
    case alreadyDone
}

public final class Economy {
    public let config: EconomyConfig
    public private(set) var balance: Int
    public private(set) var dailyClaims = 0

    private var counts: [String: [Int]] = [:]
    private var shardCounts: [String: Int] = [:]
    private var consumableCounts: [Consumable: Int] = [:]
    private var owned: [String]
    private var done: Set<String> = []
    private var seed: Int64
    private var shardOrder: [Int]
    private var shardsGiven = 0
    private var claimedDay = EconomyRules.neverDay
    private var raceDay = EconomyRules.neverDay
    private var racesToday = 0
    private var mergeReadyAtMs: Int64 = 0
    private var boxSlots: [BoxSlot?]
    private var boxQueue: [QueuedBox] = []
    private var boxesGranted = 0
    private var bronzeDay = EconomyRules.neverDay
    private var mergeStarted = false

    public init(_ config: EconomyConfig, seed: Int64 = 0) {
        self.config = config
        self.seed = seed
        balance = config.startBalance
        owned = []
        shardOrder = Economy.buildShardOrder(config, seed)
        boxSlots = Array(repeating: nil, count: config.boxes.slots)
        own(config.startCars)
    }

    private func own(_ cars: [String]) {
        for car in cars where !owned.contains(car) { owned.append(car) }
    }

    public var queuedBoxes: Int { boxQueue.count }

    public func box(_ slot: Int) -> BoxSlot? {
        boxSlots[slot]
    }

    public func boxLeftMs(_ slot: Int, _ nowMs: Int64) -> Int64 {
        guard let box = boxSlots[slot] else { return 0 }
        let timer = config.boxes.of(box.kind).timerMs
        return box.readyAtMs == 0 ? timer : min(max(box.readyAtMs &- nowMs, 0), timer)
    }

    public func boxPhase(_ slot: Int, _ nowMs: Int64) -> BoxPhase {
        guard let box = boxSlots[slot] else { return .empty }
        if box.readyAtMs == 0 { return .waiting }
        return box.readyAtMs > nowMs ? .opening : .ready
    }

    public func boxReady(_ nowMs: Int64) -> Bool {
        boxSlots.indices.contains { boxPhase($0, nowMs) == .ready }
    }

    private func nextWaitingBox() -> Int? {
        var next: Int?
        var oldest: Int64 = 0
        for i in boxSlots.indices {
            guard let box = boxSlots[i], box.readyAtMs == 0 else { continue }
            if next == nil || box.grantedAtMs < oldest {
                next = i
                oldest = box.grantedAtMs
            }
        }
        return next
    }

    private func freeSlot() -> Int? {
        boxSlots.firstIndex { $0 == nil }
    }

    public func tickBoxes(_ nowMs: Int64) {
        var opening = false
        var chain: Int64 = 0
        for i in boxSlots.indices {
            guard let box = boxSlots[i] else { continue }
            let timer = config.boxes.of(box.kind).timerMs
            let readyAt = box.readyAtMs &- nowMs > timer ? nowMs &+ timer : box.readyAtMs
            if readyAt != box.readyAtMs { boxSlots[i]?.readyAtMs = readyAt }
            if readyAt > nowMs { opening = true }
            if readyAt > chain { chain = readyAt }
        }
        while !boxQueue.isEmpty {
            guard let free = freeSlot() else { break }
            let queued = boxQueue.removeFirst()
            boxSlots[free] = BoxSlot(kind: queued.kind, seed: queued.seed, grantedAtMs: nowMs)
        }
        while !opening {
            guard let next = nextWaitingBox(), var box = boxSlots[next] else { return }
            let readyAt = max(min(box.grantedAtMs, nowMs), chain) &+ config.boxes.of(box.kind).timerMs
            box.readyAtMs = readyAt
            boxSlots[next] = box
            chain = readyAt
            opening = readyAt > nowMs
        }
    }

    private func placeBox(_ kind: BoxKind, _ nowMs: Int64) -> BoxGrant {
        tickBoxes(nowMs)
        let free = freeSlot()
        if free == nil && !config.boxes.of(kind).waitsForSlot { return .noSlot }
        boxesGranted += 1
        let boxSeed = seed &+ Int64(boxesGranted) &* boxSeedStep
        guard let free else {
            boxQueue.append(QueuedBox(kind: kind, seed: boxSeed))
            return .queued
        }
        boxSlots[free] = BoxSlot(kind: kind, seed: boxSeed, grantedAtMs: nowMs)
        tickBoxes(nowMs)
        return .placed(slot: free)
    }

    public func raceBoxOutlook(_ today: Int64) -> RaceBoxOutlook {
        if stillCounts(bronzeDay, today) { return .usedToday }
        if freeSlot() == nil && !config.boxes.of(.bronze).waitsForSlot { return .noSlot }
        return .waits
    }

    public func nextRaceReward(_ today: Int64, _ amount: Int) -> Int {
        raceRewardsLeft(today) > 0 ? max(amount, 0) : config.raceRewardAfterLimit
    }

    public func grantBox(_ opId: String, _ kind: BoxKind, _ nowMs: Int64) -> BoxGrant {
        if !done.insert(opId).inserted { return .alreadyDone }
        return placeBox(kind, nowMs)
    }

    public func grantRaceBox(_ opId: String, _ today: Int64, _ nowMs: Int64) -> BoxGrant {
        if done.contains(opId) { return .alreadyDone }
        if stillCounts(bronzeDay, today) { return .alreadyToday }
        done.insert(opId)
        bronzeDay = today
        return placeBox(.bronze, nowMs)
    }

    public func openBox(_ opId: String, _ slot: Int, _ nowMs: Int64) -> BoxOpenResult {
        if done.contains(opId) { return .alreadyDone }
        tickBoxes(nowMs)
        guard boxSlots.indices.contains(slot), let box = boxSlots[slot] else { return .empty }
        if boxPhase(slot, nowMs) != .ready { return .notReady }
        done.insert(opId)
        var rolled = BoxRoll.contents(config.boxes.of(box.kind), config.dropParts, seed: box.seed)
        for id in rolled.shards { shardCounts[id] = shards(id) + 1 }
        for kind in rolled.consumables { consumableCounts[kind] = consumables(kind) + 1 }
        var given: [DailyGift] = []
        var stockCredits = 0
        for gift in rolled.parts {
            if total(gift.partId) >= config.maxStock {
                stockCredits += part(gift.partId)?.price ?? 0
            } else {
                change(gift.partId, gift.tier, 1)
                given.append(gift)
            }
        }
        balance += rolled.credits + stockCredits
        boxSlots[slot] = nil
        tickBoxes(nowMs)
        rolled.parts = given
        return .opened(kind: box.kind, given: rolled, stockCredits: stockCredits)
    }

    public func mergeCooldownLeftMs(_ nowMs: Int64) -> Int64 {
        min(max(mergeReadyAtMs &- nowMs, 0), config.merge.cooldownMs)
    }

    public func tick(_ nowMs: Int64) {
        if mergeReadyAtMs &- nowMs > config.merge.cooldownMs { mergeReadyAtMs = nowMs &+ config.merge.cooldownMs }
        tickBoxes(nowMs)
    }

    private func mergeRefusal(_ opId: String, _ partId: String, _ tier: PartTier, _ nowMs: Int64) -> MergeResult? {
        if part(partId) == nil { return .unknownPart }
        if done.contains(opId) { return .alreadyDone }
        if tier == .epic { return .topTier }
        let have = count(partId, tier)
        if have < config.merge.partsNeeded { return .notEnough(have: have) }
        let left = mergeStarted ? 0 : mergeCooldownLeftMs(nowMs)
        return left > 0 ? .onCooldown(leftMs: left) : nil
    }

    public func startMerge(_ opId: String, _ partId: String, _ tier: PartTier, _ nowMs: Int64) -> MergeResult {
        mergeStarted = false
        if let refusal = mergeRefusal(opId, partId, tier, nowMs) { return refusal }
        done.insert(opId)
        mergeStarted = true
        mergeReadyAtMs = nowMs &+ config.merge.cooldownMs
        return .started
    }

    public func canMerge(_ partId: String, _ tier: PartTier, _ nowMs: Int64) -> Bool {
        tier != .epic && count(partId, tier) >= config.merge.partsNeeded && mergeCooldownLeftMs(nowMs) == 0
    }

    public func merge(_ opId: String, _ partId: String, _ tier: PartTier, _ zone: MergeZone, _ nowMs: Int64) -> MergeResult {
        if let refusal = mergeRefusal(opId, partId, tier, nowMs) { return refusal }
        done.insert(opId)
        let started = mergeStarted
        mergeStarted = false
        if started { mergeReadyAtMs = 0 }
        if zone == .miss {
            mergeReadyAtMs = nowMs &+ config.merge.cooldownMs
            return .missed(readyAtMs: mergeReadyAtMs)
        }
        let refunded = config.merge.refund(zone)
        let next = PartTier.allCases[tier.rawValue + 1]
        change(partId, tier, refunded - config.merge.partsNeeded)
        change(partId, next, 1)
        return .merged(partId: partId, tier: next, refunded: refunded)
    }

    public var dailyDay: Int { dailyClaims % config.daily.count + 1 }

    public var dailyWeek: Int { dailyClaims / config.daily.count }

    private func stillCounts(_ savedDay: Int64, _ today: Int64) -> Bool {
        today <= savedDay && savedDay &- today <= clockBackDays
    }

    public func claimedDaily(_ today: Int64) -> Bool {
        stillCounts(claimedDay, today)
    }

    public func raceRewardsLeft(_ today: Int64) -> Int {
        stillCounts(raceDay, today) ? max(config.raceRewardsPerDay - racesToday, 0) : config.raceRewardsPerDay
    }

    private static func buildShardOrder(_ config: EconomyConfig, _ seed: Int64) -> [Int] {
        let kinds = config.dropParts.count
        var order = (0..<(kinds * EconomyRules.shardsPerPart)).map { $0 % kinds }
        let random = SeedRandom(seed: seed)
        for i in stride(from: order.count - 1, through: 1, by: -1) {
            order.swapAt(i, random.below(i + 1))
        }
        return order
    }

    public func owns(_ carId: String) -> Bool {
        owned.contains(carId)
    }

    public func grantCar(_ opId: String, _ carId: String) -> Bool {
        if owned.contains(carId) || !done.insert(opId).inserted { return false }
        owned.append(carId)
        return true
    }

    public func count(_ partId: String, _ tier: PartTier) -> Int {
        counts[partId]?[tier.rawValue] ?? 0
    }

    public func count(_ carId: String, _ partId: String) -> Int {
        total(partId)
    }

    public func shards(_ partId: String) -> Int {
        shardCounts[partId] ?? 0
    }

    public func consumables(_ kind: Consumable) -> Int {
        consumableCounts[kind] ?? 0
    }

    private func total(_ partId: String) -> Int {
        counts[partId]?.reduce(0, +) ?? 0
    }

    private func change(_ partId: String, _ tier: PartTier, _ by: Int) {
        counts[partId, default: Array(repeating: 0, count: PartTier.allCases.count)][tier.rawValue] += by
    }

    public func addPart(_ opId: String, _ partId: String, _ tier: PartTier) -> Bool {
        if part(partId) == nil || done.contains(opId) || total(partId) >= config.maxStock { return false }
        done.insert(opId)
        change(partId, tier, 1)
        return true
    }

    public func returnPart(_ opId: String, _ partId: String, _ tier: PartTier) -> Bool {
        if part(partId) == nil || !done.insert(opId).inserted { return false }
        change(partId, tier, 1)
        return true
    }

    public func giftPart(_ opId: String, _ partId: String, _ tier: PartTier) -> GiftResult {
        guard let part = part(partId) else { return .unknownPart }
        if !done.insert(opId).inserted { return .alreadyDone }
        if total(partId) >= config.maxStock {
            balance += part.price
            return .paid(credits: part.price)
        }
        change(partId, tier, 1)
        return .placed(partId: partId, tier: tier)
    }

    public func addShard(_ opId: String, _ partId: String) -> Bool {
        if part(partId) == nil || !done.insert(opId).inserted { return false }
        shardCounts[partId] = shards(partId) + 1
        return true
    }

    public func assemble(_ opId: String, _ partId: String) -> AssembleResult {
        if part(partId) == nil { return .unknownPart }
        if done.contains(opId) { return .alreadyDone }
        let have = shards(partId)
        if have < EconomyRules.shardsPerPart { return .notEnoughShards(have: have) }
        if total(partId) >= config.maxStock { return .stockFull }
        done.insert(opId)
        shardCounts[partId] = have - EconomyRules.shardsPerPart
        change(partId, .common, 1)
        return .assembled(partId: partId, shardsLeft: have - EconomyRules.shardsPerPart)
    }

    public func addConsumable(_ opId: String, _ kind: Consumable) -> Bool {
        if !done.insert(opId).inserted { return false }
        consumableCounts[kind] = consumables(kind) + 1
        return true
    }

    public func useConsumable(_ opId: String, _ kind: Consumable) -> Bool {
        if done.contains(opId) || consumables(kind) <= 0 { return false }
        done.insert(opId)
        consumableCounts[kind] = consumables(kind) - 1
        return true
    }

    public func insure(_ opId: String, _ partId: String, _ tier: PartTier) -> Bool {
        if part(partId) == nil || done.contains(opId) || consumables(.insurance) <= 0 { return false }
        done.insert(opId)
        consumableCounts[.insurance] = consumables(.insurance) - 1
        change(partId, tier, 1)
        return true
    }

    public func snapshot() -> EconomySnapshot {
        EconomySnapshot(
            balance: balance,
            parts: counts.filter { $0.value.reduce(0, +) > 0 },
            shards: shardCounts.filter { $0.value > 0 },
            consumables: Dictionary(uniqueKeysWithValues: Consumable.allCases.map { ($0, consumables($0)) }),
            owned: owned,
            seed: seed,
            dailyClaims: dailyClaims,
            claimedDay: claimedDay,
            shardsGiven: shardsGiven,
            raceDay: raceDay,
            racesToday: racesToday,
            mergeReadyAtMs: mergeReadyAtMs,
            boxes: boxSlots,
            boxQueue: boxQueue,
            boxesGranted: boxesGranted,
            bronzeDay: bronzeDay
        )
    }

    public func restore(_ from: EconomySnapshot) throws {
        try require(
            from.balance >= 0 && from.dailyClaims >= 0 && from.shardsGiven >= 0 && from.racesToday >= 0 && from.mergeReadyAtMs >= 0,
            "economy save: negative numbers"
        )
        let tierCount = PartTier.allCases.count
        try require(from.parts.values.allSatisfy { $0.count == tierCount && $0.allSatisfy { $0 >= 0 } }, "economy save: bad part counts")
        try require(from.shards.values.allSatisfy { $0 >= 0 }, "economy save: bad shard count")
        try require(from.consumables.values.allSatisfy { $0 >= 0 }, "economy save: bad consumable count")
        try require(from.boxesGranted >= 0, "economy save: bad box count")
        try require(from.boxes.allSatisfy { $0 == nil || ($0!.readyAtMs >= 0 && $0!.grantedAtMs >= 0) }, "economy save: bad box times")
        counts = from.parts.filter { part($0.key) != nil }
        shardCounts = from.shards.filter { part($0.key) != nil }
        consumableCounts = from.consumables
        balance = from.balance
        owned = []
        own(config.startCars)
        own(from.owned)
        if let saved = from.seed, saved != seed {
            seed = saved
            shardOrder = Economy.buildShardOrder(config, seed)
        }
        dailyClaims = from.dailyClaims
        claimedDay = from.claimedDay
        shardsGiven = from.shardsGiven
        raceDay = from.raceDay
        racesToday = from.racesToday
        mergeReadyAtMs = from.mergeReadyAtMs
        for i in boxSlots.indices { boxSlots[i] = i < from.boxes.count ? from.boxes[i] : nil }
        boxQueue = from.boxes.dropFirst(boxSlots.count).compactMap { $0 }.map { QueuedBox(kind: $0.kind, seed: $0.seed) }
        boxQueue.append(contentsOf: from.boxQueue)
        boxesGranted = from.boxesGranted
        bronzeDay = from.bronzeDay
        mergeStarted = false
    }

    public func part(_ partId: String) -> PartDef? {
        config.parts.first { $0.id == partId }
    }

    public func buy(_ opId: String, _ carId: String, _ partId: String) -> BuyResult {
        guard let def = part(partId) else { return .unknownPart }
        if done.contains(opId) { return .alreadyDone }
        if !owns(carId) { return .notOwned }
        if count(carId, partId) >= config.maxStock { return .stockFull }
        if balance < def.price { return .notEnoughCredits(missing: def.price - balance) }
        done.insert(opId)
        balance -= def.price
        change(partId, .common, 1)
        return .bought(partId: partId, price: def.price)
    }

    public func spend(_ opId: String, _ carId: String, _ partId: String, _ tier: PartTier? = nil) -> SpendResult {
        if part(partId) == nil { return .unknownPart }
        if done.contains(opId) { return .alreadyDone }
        if !owns(carId) { return .notOwned }
        guard let used = tier ?? PartTier.allCases.first(where: { count(partId, $0) > 0 }) else { return .noPart }
        if count(partId, used) <= 0 { return .noPart }
        done.insert(opId)
        change(partId, used, -1)
        return .spent(left: total(partId), tier: used)
    }

    public func charge(_ opId: String, _ amount: Int) -> Bool {
        if amount < 0 || done.contains(opId) || balance < amount { return false }
        done.insert(opId)
        balance -= amount
        return true
    }

    public func rewardRace(_ opId: String, _ amount: Int, _ today: Int64) -> Int {
        if done.contains(opId) { return 0 }
        let paid = nextRaceReward(today, amount)
        if !stillCounts(raceDay, today) {
            raceDay = today
            racesToday = 0
        }
        racesToday += 1
        return pay(opId, paid)
    }

    public func rewardFirstWin(_ opId: String) -> Int {
        pay(opId, config.firstWinReward)
    }

    public func addCredits(_ opId: String, _ amount: Int) -> Int {
        amount > 0 ? pay(opId, amount) : 0
    }

    public func claimDaily(_ opId: String, _ today: Int64, _ nowMs: Int64) -> DailyResult {
        if done.contains(opId) { return .alreadyDone }
        if claimedDaily(today) { return .alreadyToday }
        let reward = config.daily[dailyClaims % config.daily.count]
        let firstWeek = dailyWeek == 0
        let random = SeedRandom(seed: seed &+ Int64(dailyClaims + 1) &* dailySeedStep)
        done.insert(opId)
        dailyClaims += 1
        claimedDay = today
        switch reward {
        case .shard:
            let part = config.dropParts[shardOrder[shardsGiven % shardOrder.count]]
            shardsGiven += 1
            shardCounts[part.id] = shards(part.id) + 1
            return .shard(partId: part.id)
        case .part:
            return giveParts(random, 1, .common)
        case .weekEnd:
            return firstWeek
                ? giveParts(random, config.weekEndFirstCommonParts, .common)
                : giveParts(random, config.weekEndLaterRareParts, .rare)
        case .box:
            return .box(grant: placeBox(.silver, nowMs))
        }
    }

    private func giveParts(_ random: SeedRandom, _ howMany: Int, _ tier: PartTier) -> DailyResult {
        var given: [DailyGift] = []
        var credits = 0
        for _ in 0..<howMany {
            let part = config.dropParts[random.below(config.dropParts.count)]
            if total(part.id) >= config.maxStock {
                credits += part.price
            } else {
                change(part.id, tier, 1)
                given.append(DailyGift(partId: part.id, tier: tier))
            }
        }
        balance += credits
        return .parts(parts: given, credits: credits)
    }

    private func pay(_ opId: String, _ amount: Int) -> Int {
        if !done.insert(opId).inserted { return 0 }
        balance += amount
        return amount
    }
}
