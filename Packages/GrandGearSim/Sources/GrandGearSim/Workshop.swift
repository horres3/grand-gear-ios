public enum OrderKind: String, CaseIterable, Equatable {
    case new = "NEW"
    case refine = "REFINE"
    case swap = "SWAP"
}

public enum OrderPhase: Int, Equatable {
    case waiting
    case working
    case ready
}

public enum FitOutcome: Int, CaseIterable, Equatable {
    case red
    case grey
    case blue
    case purple

    public var grade: WorkGrade? {
        switch self {
        case .red: return nil
        case .grey: return .grey
        case .blue: return .blue
        case .purple: return .purple
        }
    }
}

public struct Fit: Equatable {
    public let workId: String
    public let quality: Double

    public init(workId: String, quality: Double) {
        self.workId = workId
        self.quality = quality
    }
}

public struct WorkOrder: Equatable {
    public let number: Int
    public let carId: String
    public let workId: String
    public let kind: OrderKind
    public let tier: PartTier
    public let kits: Int
    public let fee: Int
    public var notBeforeMs: Int64
    public let durationMs: Int64
    public var cutMs: Int64
    public var retryAtMs: Int64

    public init(
        number: Int, carId: String, workId: String, kind: OrderKind, tier: PartTier, kits: Int, fee: Int, notBeforeMs: Int64, durationMs: Int64,
        cutMs: Int64 = 0, retryAtMs: Int64 = 0
    ) {
        self.number = number
        self.carId = carId
        self.workId = workId
        self.kind = kind
        self.tier = tier
        self.kits = kits
        self.fee = fee
        self.notBeforeMs = notBeforeMs
        self.durationMs = durationMs
        self.cutMs = cutMs
        self.retryAtMs = retryAtMs
    }
}

public struct CarEngine: Equatable {
    public let fitted: [String: Double]
    public let shelf: [String: Double]

    public init(fitted: [String: Double] = [:], shelf: [String: Double] = [:]) {
        self.fitted = fitted
        self.shelf = shelf
    }
}

public struct WorkshopSnapshot: Equatable {
    public let cars: [String: CarEngine]
    public let orders: [WorkOrder]
    public let placed: Int
    public let stripped: [String]

    public init(cars: [String: CarEngine] = [:], orders: [WorkOrder] = [], placed: Int = 0, stripped: [String] = []) {
        self.cars = cars
        self.orders = orders
        self.placed = placed
        self.stripped = stripped
    }
}

public struct WorkPrice: Equatable {
    public let kind: OrderKind
    public let kits: Int
    public let fee: Int
    public let durationMs: Int64
}

public enum OrderResult: Equatable {
    case placed(WorkOrder)
    case notEnoughCredits(missing: Int)
    case unknownWork
    case notOwned
    case nodeBusy
    case queueFull
    case noKit
    case needsUpdate
    case alreadyDone
}

public enum CancelResult: Equatable {
    case cancelled(WorkOrder)
    case started
    case unknownOrder
    case alreadyDone
}

public enum InstallResult: Equatable {
    case fitted(Fit, removed: Fit?)
    case failed(retryAtMs: Int64)
    case tooEarly(leftMs: Int64)
    case notReady
    case wrongKind
    case unknownOrder
    case alreadyDone
}

private let workshopMsPerMinute: Int64 = 60_000
private let workshopMaxTimeMs: Int64 = 1 << 52

private func javaRound(_ value: Double) -> Int64 { Int64((value + 0.5).rounded(.down)) }

public final class Workshop {
    public let config: EngineWorksConfig
    private var fittedCars: [String: [String: Double]] = [:]
    private var shelves: [String: [String: Double]] = [:]
    private var orders: [WorkOrder] = []
    private var laterCars: [String: CarEngine] = [:]
    private var strippedNodes: Set<String> = []
    private var done: Set<String> = []
    private var placed = 0

    private let aspirated: Set<String>

    public init(_ config: EngineWorksConfig, aspirated: Set<String> = []) {
        self.config = config
        self.aspirated = aspirated
    }

    private func known(_ workId: String) -> Bool { config.works.contains { $0.id == workId } }

    private func work(_ workId: String) -> EngineWork? { config.works.first { $0.id == workId } }

    private func fits(_ carId: String, _ workId: String) -> Bool { work(workId)?.fits(aspirated: aspirated.contains(carId)) ?? true }

    private func endsMs(_ nowMs: Int64) -> [Int64] {
        var ends: [Int64] = []
        var free = Int64.min
        for order in orders {
            free = Swift.max(free, Swift.min(order.notBeforeMs, nowMs)) + order.durationMs - order.cutMs
            ends.append(free)
        }
        return ends
    }

    private func phases(_ nowMs: Int64) -> [OrderPhase] {
        var busy = false
        return endsMs(nowMs).map { end in
            if end <= nowMs { return .ready }
            if busy { return .waiting }
            busy = true
            return .working
        }
    }

    private func index(_ number: Int) -> Int? { orders.firstIndex { $0.number == number } }

    private func holdsNewerWorks(_ carId: String) -> Bool {
        laterCars[carId]?.fitted.isEmpty == false || orders.contains { $0.carId == carId && !known($0.workId) }
    }

    public var orderList: [WorkOrder] { orders }

    public func check(_ economy: EconomyConfig) throws {
        for system in config.systems {
            guard let kit = system.kit else { continue }
            guard let part = economy.parts.first(where: { $0.id == kit }) else {
                throw SimError("engine works: kit \(kit) of \(system.id) is not in the parts catalogue")
            }
            try require(!part.drops, "engine works: kit \(kit) must not drop from boxes and the daily reward")
        }
    }

    public func phase(_ number: Int, nowMs: Int64) -> OrderPhase? { index(number).map { phases(nowMs)[$0] } }

    public func leftMs(_ number: Int, nowMs: Int64) -> Int64 { index(number).map { Swift.max(endsMs(nowMs)[$0] - nowMs, 0) } ?? 0 }

    public func readyCount(_ nowMs: Int64) -> Int { phases(nowMs).filter { $0 == .ready }.count }

    public func working(_ nowMs: Int64) -> WorkOrder? { phases(nowMs).firstIndex(of: .working).map { orders[$0] } }

    public func retryLeftMs(_ number: Int, nowMs: Int64) -> Int64 {
        index(number).map { Swift.min(Swift.max(orders[$0].retryAtMs - nowMs, 0), config.shop.retryMs) } ?? 0
    }

    public func fitted(_ carId: String) -> [String: Double] { fittedCars[carId] ?? [:] }

    public func shelf(_ carId: String) -> [String: Double] { shelves[carId] ?? [:] }

    public func setup(_ carId: String) throws -> EngineSetup { try EngineSetup(quality: fitted(carId)) }

    public func fitOf(_ carId: String, nodeId: String) -> Fit? {
        fitted(carId).sorted { $0.key < $1.key }.first { (try? config.nodeOf($0.key)) == nodeId }.map { Fit(workId: $0.key, quality: $0.value) }
    }

    public func price(_ carId: String, _ workId: String) -> WorkPrice? {
        guard let work = work(workId), fits(carId, workId) else { return nil }
        let full = Int64(work.minutes) * workshopMsPerMinute
        let share = config.shop.refineShare
        if fitted(carId)[workId] != nil {
            return WorkPrice(kind: .refine, kits: Swift.min(work.kits, config.shop.refineKits), fee: Int(javaRound(Double(work.fee) * share)), durationMs: Swift.max(javaRound(Double(full) * share), 1))
        }
        if shelf(carId)[workId] != nil { return WorkPrice(kind: .swap, kits: 0, fee: 0, durationMs: config.shop.swapMs) }
        return WorkPrice(kind: .new, kits: work.kits, fee: work.fee, durationMs: full)
    }

    public func refusal(_ carId: String, _ workId: String, tier: PartTier, nowMs: Int64, economy: Economy) throws -> OrderResult? {
        guard let price = price(carId, workId) else { return .unknownWork }
        if !economy.owns(carId) { return .notOwned }
        if holdsNewerWorks(carId) { return .needsUpdate }
        let node = try config.nodeOf(workId)
        if orders.contains(where: { $0.carId == carId && (try? config.nodeOf($0.workId)) == node }) { return .nodeBusy }
        if phases(nowMs).filter({ $0 != .ready }).count > config.shop.waiting { return .queueFull }
        if economy.count(try config.kitOf(workId), tier) < price.kits { return .noKit }
        if economy.balance < price.fee { return .notEnoughCredits(missing: price.fee - economy.balance) }
        return nil
    }

    public func order(_ opId: String, carId: String, workId: String, tier: PartTier, nowMs: Int64, economy: Economy) throws -> OrderResult {
        if done.contains(opId) { return .alreadyDone }
        if let refused = try refusal(carId, workId, tier: tier, nowMs: nowMs, economy: economy) { return refused }
        guard let price = price(carId, workId) else { throw SimError("workshop: no price for \(workId)") }
        let kit = try config.kitOf(workId)
        for i in 0..<price.kits {
            guard case .spent = economy.spend("\(opId):kit\(i)", carId, kit, tier) else { throw SimError("workshop: kit \(kit) was not taken") }
        }
        try require(economy.charge("\(opId):fee", price.fee), "workshop: the fee was not charged")
        done.insert(opId)
        placed += 1
        let order = WorkOrder(
            number: placed, carId: carId, workId: workId, kind: price.kind, tier: price.kits == 0 ? .common : tier, kits: price.kits, fee: price.fee, notBeforeMs: nowMs,
            durationMs: price.durationMs
        )
        orders.append(order)
        return .placed(order)
    }

    public func cancel(_ opId: String, number: Int, nowMs: Int64, economy: Economy) throws -> CancelResult {
        if done.contains(opId) { return .alreadyDone }
        guard let at = index(number), known(orders[at].workId) else { return .unknownOrder }
        if phases(nowMs)[at] != .waiting { return .started }
        let order = orders[at]
        let kit = try config.kitOf(order.workId)
        for i in 0..<order.kits { try require(economy.returnPart("\(opId):kit\(i)", kit, order.tier), "workshop: kit \(kit) was not returned") }
        if order.fee > 0 { try require(economy.addCredits("\(opId):fee", order.fee) == order.fee, "workshop: the fee was not returned") }
        done.insert(opId)
        orders.remove(at: at)
        return .cancelled(order)
    }

    private func release(_ at: Int, nowMs: Int64) {
        let end = endsMs(nowMs)[at]
        orders.remove(at: at)
        if at < orders.count { orders[at].notBeforeMs = Swift.max(orders[at].notBeforeMs, end) }
    }

    private func place(_ carId: String, _ fit: Fit) throws -> Fit? {
        let node = try config.nodeOf(fit.workId)
        var onCar = fittedCars[carId] ?? [:]
        var shelf = shelves[carId] ?? [:]
        let removed = onCar.sorted { $0.key < $1.key }.first { (try? config.nodeOf($0.key)) == node && $0.key != fit.workId }
            .map { Fit(workId: $0.key, quality: $0.value) }
        if let removed {
            onCar[removed.workId] = nil
            shelf[removed.workId] = removed.quality
        }
        shelf[fit.workId] = nil
        onCar[fit.workId] = fit.quality
        fittedCars[carId] = onCar
        shelves[carId] = shelf
        return removed
    }

    public func install(_ opId: String, number: Int, outcome: FitOutcome, nowMs: Int64) throws -> InstallResult {
        if done.contains(opId) { return .alreadyDone }
        guard let at = index(number), known(orders[at].workId) else { return .unknownOrder }
        let order = orders[at]
        if order.kind == .swap { return .wrongKind }
        if phases(nowMs)[at] != .ready { return .notReady }
        let wait = retryLeftMs(number, nowMs: nowMs)
        if wait > 0 { return .tooEarly(leftMs: wait) }
        done.insert(opId)
        guard let grade = outcome.grade else {
            let retryAt = nowMs + config.shop.retryMs
            orders[at].retryAtMs = retryAt
            return .failed(retryAtMs: retryAt)
        }
        release(at, nowMs: nowMs)
        let fit = Fit(workId: order.workId, quality: try config.refined(fitted(order.carId)[order.workId] ?? 0.0, grade))
        return .fitted(fit, removed: try place(order.carId, fit))
    }

    public func swap(_ opId: String, number: Int, nowMs: Int64) throws -> InstallResult {
        if done.contains(opId) { return .alreadyDone }
        guard let at = index(number), known(orders[at].workId) else { return .unknownOrder }
        let order = orders[at]
        if order.kind != .swap { return .wrongKind }
        if phases(nowMs)[at] != .ready { return .notReady }
        guard let quality = shelf(order.carId)[order.workId] else { throw SimError("workshop: \(order.workId) is not on the shelf of \(order.carId)") }
        done.insert(opId)
        release(at, nowMs: nowMs)
        let fit = Fit(workId: order.workId, quality: quality)
        return .fitted(fit, removed: try place(order.carId, fit))
    }

    public func raceFinished(_ opId: String, nowMs: Int64) -> Int64 {
        if !done.insert(opId).inserted { return 0 }
        guard let at = phases(nowMs).firstIndex(of: .working) else { return 0 }
        let order = orders[at]
        let limit = javaRound(Double(order.durationMs) * config.shop.raceCutShare)
        let cut = Swift.max(Swift.min(config.shop.raceCutMs, limit - order.cutMs), 0)
        orders[at].cutMs = order.cutMs + cut
        return cut
    }

    public func stripped(_ nodeId: String) -> Bool { strippedNodes.contains(nodeId) }

    public func markStripped(_ nodeId: String) -> Bool { config.nodes.contains { $0.id == nodeId } && strippedNodes.insert(nodeId).inserted }

    public func snapshot() -> WorkshopSnapshot {
        var cars = laterCars
        for carId in Set(fittedCars.keys).union(shelves.keys) {
            let extra = laterCars[carId] ?? CarEngine()
            let car = CarEngine(
                fitted: fitted(carId).merging(extra.fitted) { _, later in later }, shelf: shelf(carId).merging(extra.shelf) { _, later in later }
            )
            if !car.fitted.isEmpty || !car.shelf.isEmpty { cars[carId] = car }
        }
        return WorkshopSnapshot(cars: cars, orders: orders, placed: placed, stripped: strippedNodes.sorted())
    }

    public func restore(_ from: WorkshopSnapshot) throws {
        try require(from.placed >= 0 && from.orders.allSatisfy { $0.number >= 1 && $0.number <= from.placed }, "workshop save: order numbers do not match the counter")
        try require(Set(from.orders.map(\.number)).count == from.orders.count, "workshop save: order numbers repeat")
        try require(from.stripped.allSatisfy(plainId) && Set(from.stripped).count == from.stripped.count, "workshop save: bad list of stripped nodes")
        try require(
            from.orders.allSatisfy {
                (1...WorkLimits.maxMs).contains($0.durationMs) && (0...$0.durationMs).contains($0.cutMs) && (0...workshopMaxTimeMs).contains($0.notBeforeMs)
                    && (0...workshopMaxTimeMs).contains($0.retryAtMs)
            },
            "workshop save: bad order times"
        )
        try require(
            from.orders.allSatisfy {
                (0...WorkLimits.maxKits).contains($0.kits) && (0...WorkLimits.maxFee).contains($0.fee) && ($0.kind != .swap || ($0.kits == 0 && $0.fee == 0))
            },
            "workshop save: bad order price"
        )
        try require(
            from.orders.allSatisfy { plainId($0.carId) && plainId($0.workId) }
                && from.cars.allSatisfy { carId, car in plainId(carId) && (Array(car.fitted.keys) + Array(car.shelf.keys)).allSatisfy(plainId) },
            "workshop save: bad characters in an id"
        )
        for (carId, car) in from.cars {
            try require((Array(car.fitted.values) + Array(car.shelf.values)).allSatisfy { $0 > 0 && $0 <= 1 }, "workshop save: quality of \(carId) must be in (0, 1]")
            try require(!car.fitted.keys.contains { car.shelf[$0] != nil }, "workshop save: \(carId) holds a work both fitted and on the shelf")
            try require((Array(car.fitted.keys) + Array(car.shelf.keys)).allSatisfy { fits(carId, $0) }, "workshop save: \(carId) holds a work that does not fit its engine")
            let nodes = try car.fitted.keys.filter(known).map { try config.nodeOf($0) }
            try require(Set(nodes).count == nodes.count, "workshop save: \(carId) has two works in one node")
        }
        let active = from.orders.filter { known($0.workId) }
        try require(active.allSatisfy { fits($0.carId, $0.workId) }, "workshop save: an order does not fit the engine of its car")
        let pairs = try active.map { "\($0.carId)\u{0}\(try config.nodeOf($0.workId))" }
        try require(Set(pairs).count == active.count, "workshop save: two orders for one node")
        for order in active {
            let car = from.cars[order.carId] ?? CarEngine()
            let holds: Bool
            switch order.kind {
            case .swap: holds = car.shelf[order.workId] != nil
            case .refine: holds = car.fitted[order.workId] != nil
            case .new: holds = car.fitted[order.workId] == nil && car.shelf[order.workId] == nil
            }
            try require(holds, "workshop save: order \(order.number) does not match the parts of \(order.carId)")
        }
        fittedCars = [:]
        shelves = [:]
        laterCars = [:]
        for (carId, car) in from.cars {
            fittedCars[carId] = car.fitted.filter { known($0.key) }
            shelves[carId] = car.shelf.filter { known($0.key) }
            let extra = CarEngine(fitted: car.fitted.filter { !known($0.key) }, shelf: car.shelf.filter { !known($0.key) })
            if !extra.fitted.isEmpty || !extra.shelf.isEmpty { laterCars[carId] = extra }
        }
        orders = from.orders.map {
            $0.kits == 0 ? WorkOrder(
                number: $0.number, carId: $0.carId, workId: $0.workId, kind: $0.kind, tier: .common, kits: $0.kits, fee: $0.fee, notBeforeMs: $0.notBeforeMs,
                durationMs: $0.durationMs, cutMs: $0.cutMs, retryAtMs: $0.retryAtMs
            ) : $0
        }
        placed = from.placed
        strippedNodes = Set(from.stripped)
    }
}

public enum WorkshopSave {
    private static func quoted(_ text: String) throws -> String {
        try require(plainId(text), "workshop save: bad characters in \(text)")
        return "\"\(text)\""
    }

    private static func fits(_ map: [String: Double]) throws -> String {
        try map.sorted { $0.key < $1.key }.map { "\(try quoted($0.key)):\(kotlinDouble($0.value))" }.joined(separator: ",")
    }

    private static func tierName(_ tier: PartTier) -> String {
        switch tier {
        case .common: return "COMMON"
        case .rare: return "RARE"
        case .epic: return "EPIC"
        }
    }

    public static func toJson(_ s: WorkshopSnapshot) throws -> String {
        let cars = try s.cars.sorted { $0.key < $1.key }.map {
            "\(try quoted($0.key)):{\"fitted\":{\(try fits($0.value.fitted))},\"shelf\":{\(try fits($0.value.shelf))}}"
        }.joined(separator: ",")
        let orders = try s.orders.map {
            "{\"n\":\($0.number),\"car\":\(try quoted($0.carId)),\"work\":\(try quoted($0.workId)),\"kind\":\(try quoted($0.kind.rawValue)),"
                + "\"tier\":\(try quoted(tierName($0.tier))),\"kits\":\($0.kits),\"fee\":\($0.fee),\"notBefore\":\($0.notBeforeMs),"
                + "\"duration\":\($0.durationMs),\"cut\":\($0.cutMs),\"retryAt\":\($0.retryAtMs)}"
        }.joined(separator: ",")
        let stripped = s.stripped.isEmpty ? "" : ",\"stripped\":[\(try s.stripped.sorted().map(quoted).joined(separator: ","))]"
        return "{\"cars\":{\(cars)},\"orders\":[\(orders)],\"placed\":\(s.placed)\(stripped)}"
    }

    public static func fromMap(_ root: [String: JsonValue]) throws -> WorkshopSnapshot {
        func obj(_ from: [String: JsonValue], _ name: String) throws -> [String: JsonValue] {
            guard let value = from[name]?.object else { throw SimError("workshop save: \(name) is missing") }
            return value
        }
        func whole(_ from: [String: JsonValue], _ name: String) throws -> Int64 {
            guard let value = from[name]?.number else { throw SimError("workshop save: \(name) is missing") }
            try require(value == value.rounded(.toNearestOrEven), "workshop save: \(name) must be a whole number")
            if value >= 9.223372036854775807e18 { return .max }
            if value <= -9.223372036854775808e18 { return .min }
            return Int64(value)
        }
        func count(_ from: [String: JsonValue], _ name: String) throws -> Int {
            let value = try whole(from, name)
            try require((0...Int64(Int32.max)).contains(value), "workshop save: \(name) is out of range")
            return Int(value)
        }
        func text(_ from: [String: JsonValue], _ name: String) throws -> String {
            guard let value = from[name]?.string else { throw SimError("workshop save: \(name) is missing") }
            return value
        }
        func fits(_ from: [String: JsonValue], _ name: String) throws -> [String: Double] {
            var out: [String: Double] = [:]
            for (key, value) in try obj(from, name) {
                guard let quality = value.number else { throw SimError("workshop save: quality of \(key) must be a number") }
                out[key] = quality
            }
            return out
        }
        let tiers: [String: PartTier] = ["COMMON": .common, "RARE": .rare, "EPIC": .epic]
        var cars: [String: CarEngine] = [:]
        for (carId, value) in try obj(root, "cars") {
            guard let engine = value.object else { throw SimError("workshop save: car \(carId) must be an object") }
            cars[carId] = CarEngine(fitted: try fits(engine, "fitted"), shelf: try fits(engine, "shelf"))
        }
        guard let orders = root["orders"]?.array else { throw SimError("workshop save: orders is missing") }
        var stripped: [String] = []
        if let list = root["stripped"] {
            guard let items = list.array else { throw SimError("workshop save: stripped must be a list") }
            stripped = try items.map { item in
                guard let id = item.string else { throw SimError("workshop save: stripped holds node ids") }
                return id
            }.sorted()
        }
        return WorkshopSnapshot(
            cars: cars,
            orders: try orders.map { item in
                guard let order = item.object else { throw SimError("workshop save: an order must be an object") }
                guard let kind = order["kind"]?.string.flatMap(OrderKind.init(rawValue:)) else { throw SimError("workshop save: unknown order kind") }
                guard let tier = order["tier"]?.string.flatMap({ tiers[$0] }) else { throw SimError("workshop save: unknown kit tier") }
                return WorkOrder(
                    number: try count(order, "n"), carId: try text(order, "car"), workId: try text(order, "work"), kind: kind, tier: tier,
                    kits: try count(order, "kits"), fee: try count(order, "fee"), notBeforeMs: try whole(order, "notBefore"),
                    durationMs: try whole(order, "duration"), cutMs: try whole(order, "cut"), retryAtMs: try whole(order, "retryAt")
                )
            },
            placed: try count(root, "placed"),
            stripped: stripped
        )
    }
}
