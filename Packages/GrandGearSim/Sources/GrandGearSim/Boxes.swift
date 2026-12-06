private let percent = 100

public enum BoxKind: String, CaseIterable, Equatable {
    case bronze = "BRONZE"
    case silver = "SILVER"
    case gold = "GOLD"
}

public struct BoxKindConfig: Equatable {
    public let timerMs: Int64
    public let creditsMin: Int
    public let creditsMax: Int
    public let shards: Int
    public let consumables: Int
    public let commonParts: Int
    public let bonusChancePercent: Int
    public let bonusTier: PartTier
    public let waitsForSlot: Bool

    public init(
        timerMs: Int64,
        creditsMin: Int,
        creditsMax: Int,
        shards: Int,
        consumables: Int,
        commonParts: Int,
        bonusChancePercent: Int,
        bonusTier: PartTier,
        waitsForSlot: Bool
    ) throws {
        try require(timerMs > 0, "economy: a box timer must be positive")
        try require(creditsMin >= 0 && creditsMin <= creditsMax, "economy: box credits must go from low to high")
        try require(shards >= 0 && consumables >= 0 && commonParts >= 0, "economy: box contents must not be negative")
        try require(bonusChancePercent >= 0 && bonusChancePercent <= percent, "economy: a box chance must be 0 to 100")
        self.timerMs = timerMs
        self.creditsMin = creditsMin
        self.creditsMax = creditsMax
        self.shards = shards
        self.consumables = consumables
        self.commonParts = commonParts
        self.bonusChancePercent = bonusChancePercent
        self.bonusTier = bonusTier
        self.waitsForSlot = waitsForSlot
    }
}

public struct BoxConfig: Equatable {
    public let slots: Int
    public let kinds: [BoxKind: BoxKindConfig]

    public init(slots: Int, kinds: [BoxKind: BoxKindConfig]) throws {
        try require(slots >= 1, "economy: at least one box slot is needed")
        try require(BoxKind.allCases.allSatisfy { kinds[$0] != nil }, "economy: every box kind needs its numbers")
        self.slots = slots
        self.kinds = kinds
    }

    public func of(_ kind: BoxKind) -> BoxKindConfig {
        kinds[kind]!
    }
}

public struct BoxContents: Hashable {
    public let credits: Int
    public let shards: [String]
    public let consumables: [Consumable]
    public var parts: [DailyGift]

    public init(credits: Int, shards: [String], consumables: [Consumable], parts: [DailyGift]) {
        self.credits = credits
        self.shards = shards
        self.consumables = consumables
        self.parts = parts
    }
}

public struct BoxSlot: Equatable {
    public let kind: BoxKind
    public let seed: Int64
    public let grantedAtMs: Int64
    public var readyAtMs: Int64

    public init(kind: BoxKind, seed: Int64, grantedAtMs: Int64, readyAtMs: Int64 = 0) {
        self.kind = kind
        self.seed = seed
        self.grantedAtMs = grantedAtMs
        self.readyAtMs = readyAtMs
    }
}

public struct QueuedBox: Equatable {
    public let kind: BoxKind
    public let seed: Int64

    public init(kind: BoxKind, seed: Int64) {
        self.kind = kind
        self.seed = seed
    }
}

public enum BoxPhase: Equatable {
    case empty
    case waiting
    case opening
    case ready
}

public enum RaceBoxOutlook: Equatable {
    case waits
    case usedToday
    case noSlot
}

public enum BoxGrant: Hashable {
    case placed(slot: Int)
    case queued
    case noSlot
    case alreadyToday
    case alreadyDone
}

public enum BoxOpenResult: Equatable {
    case opened(kind: BoxKind, given: BoxContents, stockCredits: Int)
    case notReady
    case empty
    case alreadyDone
}

public enum BoxRoll {
    public static func contents(_ config: BoxKindConfig, _ parts: [PartDef], seed: Int64) -> BoxContents {
        let random = SeedRandom(seed: seed)
        let credits = config.creditsMax == 0 ? 0 : config.creditsMin + random.below(config.creditsMax - config.creditsMin + 1)
        let shards = (0..<config.shards).map { _ in parts[random.below(parts.count)].id }
        let kinds = Consumable.allCases
        let consumables = (0..<config.consumables).map { _ in kinds[random.below(kinds.count)] }
        var given: [DailyGift] = []
        for _ in 0..<config.commonParts {
            given.append(DailyGift(partId: parts[random.below(parts.count)].id, tier: .common))
        }
        if random.below(percent) < config.bonusChancePercent {
            given.append(DailyGift(partId: parts[random.below(parts.count)].id, tier: config.bonusTier))
        }
        return BoxContents(credits: credits, shards: shards, consumables: consumables, parts: given)
    }
}
