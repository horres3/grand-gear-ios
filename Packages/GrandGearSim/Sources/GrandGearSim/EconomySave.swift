public enum EconomySave {
    private static func quoted(_ text: String) throws -> String {
        try require(
            text.unicodeScalars.allSatisfy { $0 != "\"" && $0 != "\\" && $0.value >= 32 },
            "economy save: bad characters in \(text)"
        )
        return "\"\(text)\""
    }

    private static func joined<T>(_ items: [T], _ item: (T) throws -> String) rethrows -> String {
        try items.map(item).joined(separator: ",")
    }

    public static func toJson(_ s: EconomySnapshot) throws -> String {
        let parts = try joined(s.parts.sorted { $0.key < $1.key }) { "\(try quoted($0.key)):[\(joined($0.value) { String($0) })]" }
        let shards = try joined(s.shards.sorted { $0.key < $1.key }) { "\(try quoted($0.key)):\($0.value)" }
        let consumables = try joined(s.consumables.sorted { $0.key.rawValue < $1.key.rawValue }) { "\(try quoted($0.key.rawValue)):\($0.value)" }
        let owned = try joined(s.owned) { try quoted($0) }
        let boxes = try joined(s.boxes) { box -> String in
            guard let box else { return "null" }
            return "{\"kind\":\(try quoted(box.kind.rawValue)),\"seed\":\(try quoted(String(box.seed))),\"grantedAt\":\(box.grantedAtMs),\"readyAt\":\(box.readyAtMs)}"
        }
        let queue = try joined(s.boxQueue) { "{\"kind\":\(try quoted($0.kind.rawValue)),\"seed\":\(try quoted(String($0.seed)))}" }
        return "{\"balance\":\(s.balance),\"parts\":{\(parts)},\"shards\":{\(shards)},\"consumables\":{\(consumables)},"
            + "\"owned\":[\(owned)],\"seed\":\(try quoted(String(s.seed ?? 0))),\"dailyClaims\":\(s.dailyClaims),\"claimedDay\":\(s.claimedDay),"
            + "\"shardsGiven\":\(s.shardsGiven),\"raceDay\":\(s.raceDay),\"racesToday\":\(s.racesToday),\"mergeReadyAtMs\":\(s.mergeReadyAtMs),"
            + "\"boxes\":[\(boxes)],\"boxQueue\":[\(queue)],\"boxesGranted\":\(s.boxesGranted),\"bronzeDay\":\(s.bronzeDay)}"
    }

    public static func fromMap(_ root: [String: JsonValue]) throws -> EconomySnapshot {
        func given(_ name: String) -> JsonValue? {
            guard let value = root[name], !value.isNull else { return nil }
            return value
        }
        func int(_ value: JsonValue?, _ name: String) throws -> Int {
            guard let v = value?.number else { throw SimError("economy save: \(name) is missing") }
            guard let whole = Int(exactly: v) else { throw SimError("economy save: \(name) must be a whole number") }
            return whole
        }
        func long(_ value: JsonValue?, _ name: String) throws -> Int64 {
            guard let v = value?.number else { throw SimError("economy save: \(name) must be a number") }
            guard let whole = Int64(exactly: v) else { throw SimError("economy save: \(name) must be a whole number") }
            return whole
        }
        func obj(_ name: String) throws -> [String: JsonValue] {
            guard let value = root[name]?.object else { throw SimError("economy save: \(name) is missing") }
            return value
        }
        func optionalInt(_ name: String, _ otherwise: Int) throws -> Int {
            guard let value = given(name) else { return otherwise }
            return try int(value, name)
        }
        func list(_ name: String) throws -> [JsonValue] {
            guard let value = given(name) else { return [] }
            guard let items = value.array else { throw SimError("economy save: \(name) must be a list") }
            return items
        }
        func boxKind(_ from: [String: JsonValue]) throws -> BoxKind {
            guard let kind = from["kind"]?.string.flatMap(BoxKind.init(rawValue:)) else { throw SimError("economy save: unknown box kind") }
            return kind
        }
        func boxSeed(_ from: [String: JsonValue]) throws -> Int64 {
            guard let seed = from["seed"]?.string.flatMap({ Int64($0) }) else { throw SimError("economy save: bad box seed") }
            return seed
        }
        var seed: Int64?
        if let value = given("seed") {
            guard let saved = value.string.flatMap({ Int64($0) }) else { throw SimError("economy save: bad seed") }
            seed = saved
        }
        var consumables: [Consumable: Int] = [:]
        for (name, value) in try obj("consumables") {
            if let kind = Consumable(rawValue: name) { consumables[kind] = try int(value, name) }
        }
        guard let owned = root["owned"]?.array else { throw SimError("economy save: owned is missing") }
        return EconomySnapshot(
            balance: try int(root["balance"], "balance"),
            parts: try obj("parts").mapValues { tiers in
                guard let items = tiers.array else { throw SimError("economy save: bad part counts") }
                return try items.map { try int($0, "part counts") }
            },
            shards: try obj("shards").mapValues { try int($0, "shards") },
            consumables: consumables,
            owned: try owned.map { item -> String in
                guard let car = item.string else { throw SimError("economy save: owned must hold car ids") }
                return car
            },
            seed: seed,
            dailyClaims: try optionalInt("dailyClaims", 0),
            claimedDay: Int64(try optionalInt("claimedDay", Int(EconomyRules.neverDay))),
            shardsGiven: try optionalInt("shardsGiven", 0),
            raceDay: Int64(try optionalInt("raceDay", Int(EconomyRules.neverDay))),
            racesToday: try optionalInt("racesToday", 0),
            mergeReadyAtMs: try long(given("mergeReadyAtMs") ?? .number(0), "mergeReadyAtMs"),
            boxes: try list("boxes").map { item -> BoxSlot? in
                if item.isNull { return nil }
                guard let box = item.object else { throw SimError("economy save: a box must be an object") }
                return BoxSlot(
                    kind: try boxKind(box),
                    seed: try boxSeed(box),
                    grantedAtMs: try long(box["grantedAt"], "grantedAt"),
                    readyAtMs: try long(box["readyAt"], "readyAt")
                )
            },
            boxQueue: try list("boxQueue").map { item -> QueuedBox in
                guard let box = item.object else { throw SimError("economy save: a queued box must be an object") }
                return QueuedBox(kind: try boxKind(box), seed: try boxSeed(box))
            },
            boxesGranted: try optionalInt("boxesGranted", 0),
            bronzeDay: Int64(try optionalInt("bronzeDay", Int(EconomyRules.neverDay)))
        )
    }
}
