private let minuteMs: Int64 = 60_000

public enum EconomyLoader {
    public static func fromJson(_ economyText: String, _ partsText: String) throws -> EconomyConfig {
        guard let root = try Json.parse(economyText).object else { throw SimError("economy: the file must hold an object") }
        guard let dailyItems = root["daily"]?.array else { throw SimError("economy: daily is missing") }
        let daily = try dailyItems.map { item -> DailyReward in
            let fields = item.object ?? [:]
            if fields["shard"] == .bool(true) { return .shard }
            if fields["part"] == .bool(true) { return .part }
            if fields["box"] == .bool(true) { return .box }
            if fields["weekEnd"] == .bool(true) { return .weekEnd }
            throw SimError("economy: unknown daily reward")
        }
        try require(!daily.isEmpty, "daily is empty")
        guard let weekEnd = root["weekEnd"]?.object else { throw SimError("weekEnd is missing") }
        guard let mergeRoot = root["merge"]?.object else { throw SimError("economy: merge is missing") }
        let merge = try MergeConfig(
            partsNeeded: try int(mergeRoot, "partsNeeded"),
            sweepS: try num(mergeRoot, "sweepS"),
            greenWidth: try num(mergeRoot, "greenWidth"),
            blueWidth: try num(mergeRoot, "blueWidth"),
            purpleWidth: try num(mergeRoot, "purpleWidth"),
            greenFrom: try num(mergeRoot, "greenFrom"),
            blueRefund: try int(mergeRoot, "blueRefund"),
            purpleRefund: try int(mergeRoot, "purpleRefund"),
            cooldownMs: Int64(try int(mergeRoot, "cooldownMinutes")) &* minuteMs
        )
        guard let boxesRoot = root["boxes"]?.object else { throw SimError("economy: boxes is missing") }
        let tiers: [String: PartTier] = ["common": .common, "rare": .rare, "epic": .epic]
        var kinds: [BoxKind: BoxKindConfig] = [:]
        for kind in BoxKind.allCases {
            let name = kind.rawValue.lowercased()
            guard let box = boxesRoot[name]?.object else { throw SimError("economy: boxes.\(name) is missing") }
            guard let bonusTier = box["bonusTier"]?.string.flatMap({ tiers[$0] }) else {
                throw SimError("economy: boxes.\(name).bonusTier is unknown")
            }
            guard let waitsForSlot = box["waitsForSlot"]?.bool else { throw SimError("economy: boxes.\(name).waitsForSlot is missing") }
            kinds[kind] = try BoxKindConfig(
                timerMs: Int64(try int(box, "timerMinutes")) &* minuteMs,
                creditsMin: try int(box, "creditsMin"),
                creditsMax: try int(box, "creditsMax"),
                shards: try int(box, "shards"),
                consumables: try int(box, "consumables"),
                commonParts: try int(box, "commonParts"),
                bonusChancePercent: try int(box, "bonusChancePercent"),
                bonusTier: bonusTier,
                waitsForSlot: waitsForSlot
            )
        }
        let boxes = try BoxConfig(slots: try int(boxesRoot, "slots"), kinds: kinds)
        func notNegative(_ key: String) throws -> Int {
            let value = try int(root, key)
            try require(value >= 0, "economy: \(key) must not be negative")
            return value
        }
        guard let partItems = try Json.parse(partsText).object?["parts"]?.array else { throw SimError("economy: parts is missing") }
        let parts = try partItems.map { item -> PartDef in
            let fields = item.object ?? [:]
            func text(_ key: String) throws -> String {
                guard let value = fields[key]?.string else { throw SimError("economy: \(key) of a part is missing") }
                return value
            }
            let id = try text("id")
            var drops = true
            if let value = fields["drops"] {
                guard let flag = value.bool else { throw SimError("economy: drops of \(id) must be true or false") }
                drops = flag
            }
            return PartDef(
                id: id,
                slot: try text("slot"),
                price: try int(fields, "price"),
                nameKey: try text("nameKey"),
                descKey: try text("descKey"),
                drops: drops
            )
        }
        try require(!parts.isEmpty, "no parts in the catalog")
        try require(Set(parts.map { $0.id }).count == parts.count, "part ids must be unique")
        try require(parts.allSatisfy { $0.price > 0 }, "part prices must be positive")
        guard let carItems = root["startCars"]?.array else { throw SimError("startCars is missing or not a list") }
        let startCars = try carItems.map { item -> String in
            guard let car = item.string else { throw SimError("startCars must hold car ids as strings") }
            return car
        }
        try require(!startCars.isEmpty, "startCars is empty")
        try require(Set(startCars).count == startCars.count, "startCars must not repeat a car")
        let maxStock = try int(root, "maxStock")
        try require(maxStock > 0, "maxStock must be positive")
        let firstWeekCommonParts = try int(weekEnd, "firstWeekCommonParts")
        try require(firstWeekCommonParts >= 1, "economy: firstWeekCommonParts must be at least 1")
        let laterRareParts = try int(weekEnd, "laterRareParts")
        try require(laterRareParts >= 1, "economy: laterRareParts must be at least 1")
        return try EconomyConfig(
            startBalance: try int(root, "startBalance"),
            firstWinReward: try notNegative("firstWinReward"),
            freeRaceReward: try notNegative("freeRaceReward"),
            raceRewardsPerDay: try notNegative("raceRewardsPerDay"),
            raceRewardAfterLimit: try notNegative("raceRewardAfterLimit"),
            boxes: boxes,
            daily: daily,
            weekEndFirstCommonParts: firstWeekCommonParts,
            weekEndLaterRareParts: laterRareParts,
            parts: parts,
            startCars: startCars,
            maxStock: maxStock,
            merge: merge
        )
    }

    private static func num(_ from: [String: JsonValue], _ key: String) throws -> Double {
        guard let value = from[key]?.number else { throw SimError("economy: \(key) is missing or not a number") }
        return value
    }

    private static func int(_ from: [String: JsonValue], _ key: String) throws -> Int {
        guard let whole = Int(exactly: try num(from, key)) else { throw SimError("economy: \(key) must be a whole number") }
        return whole
    }
}
