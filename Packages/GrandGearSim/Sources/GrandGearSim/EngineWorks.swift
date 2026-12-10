import Foundation

private let curveStepRpm = 100.0
private let boundEps = 1e-9
private let msPerMinute: Int64 = 60_000
private let workKeys: Set<String> = ["id", "kits", "fee", "minutes", "scaled", "fixed", "strip", "aspiratedOnly"]
private let stripKeys: Set<String> = ["id", "taps", "perCylinder", "after"]
private let effectKeys: Set<String> = ["inertia", "redlineRpm", "highTorque", "torque", "knockMargin", "launchGrip", "launchRpm"]

public enum WorkLimits {
    public static let maxKits = 9
    public static let maxFee = 1_000_000
    public static let maxMs: Int64 = 30 * 24 * 60 * 60_000
}

private func requirePlain(_ id: String) throws {
    try require(plainId(id), "engine works: id '\(id)' must not hold quotes, backslashes or control characters")
}

public struct WorkEffect: Equatable {
    public let inertia: Double
    public let redlineRpm: Double
    public let highTorque: Double
    public let torque: Double
    public let knockMargin: Double
    public let launchGrip: Double
    public let launchRpm: Double

    public static let none = WorkEffect(unchecked: 0, 0, 0, 0, 0, 0, 0)

    private init(unchecked inertia: Double, _ redlineRpm: Double, _ highTorque: Double, _ torque: Double, _ knockMargin: Double, _ launchGrip: Double, _ launchRpm: Double) {
        self.inertia = inertia
        self.redlineRpm = redlineRpm
        self.highTorque = highTorque
        self.torque = torque
        self.knockMargin = knockMargin
        self.launchGrip = launchGrip
        self.launchRpm = launchRpm
    }

    public init(
        inertia: Double = 0, redlineRpm: Double = 0, highTorque: Double = 0, torque: Double = 0,
        knockMargin: Double = 0, launchGrip: Double = 0, launchRpm: Double = 0
    ) throws {
        try require(inertia > -1 && highTorque > -1 && torque > -1, "engine works: a work cannot remove all inertia or torque")
        try require(
            launchGrip > -1 && launchGrip <= 0 && launchRpm > -1 && launchRpm <= 0,
            "engine works: launch grip and launch rpm can only drop, and not to zero"
        )
        self.init(unchecked: inertia, redlineRpm, highTorque, torque, knockMargin, launchGrip, launchRpm)
    }

    public func times(_ k: Double) throws -> WorkEffect {
        try WorkEffect(
            inertia: inertia * k, redlineRpm: redlineRpm * k, highTorque: highTorque * k, torque: torque * k,
            knockMargin: knockMargin * k, launchGrip: launchGrip * k, launchRpm: launchRpm * k
        )
    }

    public func plus(_ o: WorkEffect) throws -> WorkEffect {
        try WorkEffect(
            inertia: inertia + o.inertia, redlineRpm: redlineRpm + o.redlineRpm, highTorque: highTorque + o.highTorque, torque: torque + o.torque,
            knockMargin: knockMargin + o.knockMargin, launchGrip: launchGrip + o.launchGrip, launchRpm: launchRpm + o.launchRpm
        )
    }
}

public struct EngineChange: Equatable {
    public var inertiaFactor = 1.0
    public var redlineRpm = 0.0
    public var highTorqueFactor = 1.0
    public var torqueFactor = 1.0
    public var knockMargin = 0.0
    public var launchGripFactor = 1.0
    public var launchRpmFactor = 1.0

    public init() {}

    public func with(_ e: WorkEffect) -> EngineChange {
        var c = self
        c.inertiaFactor = inertiaFactor * (1 + e.inertia)
        c.redlineRpm = redlineRpm + e.redlineRpm
        c.highTorqueFactor = highTorqueFactor * (1 + e.highTorque)
        c.torqueFactor = torqueFactor * (1 + e.torque)
        c.knockMargin = knockMargin + e.knockMargin
        c.launchGripFactor = launchGripFactor * (1 + e.launchGrip)
        c.launchRpmFactor = launchRpmFactor * (1 + e.launchRpm)
        return c
    }
}

public struct EngineWork: Equatable {
    public let id: String
    public let kits: Int
    public let fee: Int
    public let minutes: Int
    public let scaled: WorkEffect
    public let fixed: WorkEffect
    public let strip: StripPlan?
    public let aspiratedOnly: Bool

    public init(id: String, kits: Int, fee: Int, minutes: Int, scaled: WorkEffect, fixed: WorkEffect = .none, strip: StripPlan? = nil, aspiratedOnly: Bool = false) throws {
        try require(!id.trimmingCharacters(in: .whitespaces).isEmpty, "engine works: a work needs an id")
        try requirePlain(id)
        try require(kits >= 0 && fee >= 0 && minutes > 0, "engine works: \(id) has a negative price or no duration")
        try require(
            kits <= WorkLimits.maxKits && fee <= WorkLimits.maxFee && Int64(minutes) * msPerMinute <= WorkLimits.maxMs,
            "engine works: \(id) is over the limits of the save: \(WorkLimits.maxKits) kits, \(WorkLimits.maxFee) credits, \(WorkLimits.maxMs / msPerMinute) minutes"
        )
        self.id = id
        self.kits = kits
        self.fee = fee
        self.minutes = minutes
        self.scaled = scaled
        self.fixed = fixed
        self.strip = strip
        self.aspiratedOnly = aspiratedOnly
        _ = try effect(quality: 1.0)
    }

    public func effect(quality: Double) throws -> WorkEffect {
        try scaled.times(quality).plus(fixed)
    }

    public func fits(aspirated: Bool) -> Bool {
        aspirated || !aspiratedOnly
    }
}

public struct EngineNode: Equatable {
    public let id: String
    public let works: [EngineWork]

    public init(id: String, works: [EngineWork]) throws {
        try require(!id.trimmingCharacters(in: .whitespaces).isEmpty && !works.isEmpty, "engine works: node '\(id)' needs an id and at least one work")
        var plans: [StripPlan] = []
        for plan in works.compactMap(\.strip) where !plans.contains(plan) { plans.append(plan) }
        try require(plans.count <= 1, "engine works: the works of node \(id) have different strip plans")
        try requirePlain(id)
        self.id = id
        self.works = works
    }
}

public struct EngineSystem: Equatable {
    public let id: String
    public let nodes: [EngineNode]
    public let kit: String?

    public init(id: String, nodes: [EngineNode], kit: String? = nil) throws {
        try require(!id.trimmingCharacters(in: .whitespaces).isEmpty, "engine works: a system needs an id")
        try require(nodes.isEmpty || !(kit ?? "").trimmingCharacters(in: .whitespaces).isEmpty, "engine works: system \(id) sells works and needs a kit")
        try requirePlain(id)
        if let kit { try requirePlain(kit) }
        self.id = id
        self.nodes = nodes
        self.kit = kit
    }
}

public struct ShopRules: Equatable {
    public let waiting: Int
    public let refineShare: Double
    public let swapMs: Int64
    public let retryMs: Int64
    public let raceCutMs: Int64
    public let raceCutShare: Double
    public let refineKits: Int

    public init(waiting: Int, refineShare: Double, swapMs: Int64, retryMs: Int64, raceCutMs: Int64, raceCutShare: Double, refineKits: Int) throws {
        try require(waiting >= 0, "engine works: the queue cannot be negative")
        try require(refineKits >= 0, "engine works: a refinement cannot take a negative number of kits")
        try require(refineShare > 0 && refineShare <= 1, "engine works: the refine share must be in (0, 1]")
        try require(swapMs > 0 && retryMs >= 0 && raceCutMs >= 0, "engine works: shop times must not be negative")
        try require(swapMs <= WorkLimits.maxMs, "engine works: the swap is over the limits of the save: \(WorkLimits.maxMs / msPerMinute) minutes")
        try require(raceCutShare >= 0 && raceCutShare < 1, "engine works: races cannot cut a whole job")
        self.waiting = waiting
        self.refineShare = refineShare
        self.swapMs = swapMs
        self.retryMs = retryMs
        self.raceCutMs = raceCutMs
        self.raceCutShare = raceCutShare
        self.refineKits = refineKits
    }
}

public enum WorkGrade: CaseIterable, Equatable {
    case grey
    case blue
    case purple
}

public struct EngineWorksConfig: Equatable {
    public let systems: [EngineSystem]
    public let highFrom: Double
    public let highFull: Double
    public let tailFloor: Double
    public let greyShare: Double
    public let blueShare: Double
    public let purpleShare: Double
    public let shop: ShopRules
    public let nodes: [EngineNode]
    public let works: [EngineWork]
    private let kitOfWork: [String: String]
    private let nodeOfWork: [String: String]

    public init(
        systems: [EngineSystem], highFrom: Double, highFull: Double, tailFloor: Double,
        greyShare: Double, blueShare: Double, purpleShare: Double, shop: ShopRules
    ) throws {
        let nodes = systems.flatMap(\.nodes)
        let works = nodes.flatMap(\.works)
        var kitOfWork: [String: String] = [:]
        for system in systems { for node in system.nodes { for work in node.works { kitOfWork[work.id] = system.kit ?? "" } } }
        var nodeOfWork: [String: String] = [:]
        for node in nodes { for work in node.works { nodeOfWork[work.id] = node.id } }
        try require(Set(systems.map(\.id)).count == systems.count, "engine works: system ids must be unique")
        try require(Set(nodes.map(\.id)).count == nodes.count, "engine works: node ids must be unique")
        try require(nodeOfWork.count == works.count, "engine works: work ids must be unique")
        try require(highFrom >= 0 && highFrom < highFull && highFull <= 1, "engine works: the high band must sit inside the rev range")
        try require(tailFloor > 0 && tailFloor < 1, "engine works: the tail floor must be in (0, 1)")
        try require(
            greyShare > 0 && greyShare < blueShare && blueShare < purpleShare && purpleShare < 1,
            "engine works: quality shares must grow from grey to purple and stay below 1"
        )
        self.systems = systems
        self.highFrom = highFrom
        self.highFull = highFull
        self.tailFloor = tailFloor
        self.greyShare = greyShare
        self.blueShare = blueShare
        self.purpleShare = purpleShare
        self.shop = shop
        self.nodes = nodes
        self.works = works
        self.kitOfWork = kitOfWork
        self.nodeOfWork = nodeOfWork
    }

    public func work(_ id: String) throws -> EngineWork {
        guard let work = works.first(where: { $0.id == id }) else { throw SimError("engine works: unknown work \(id)") }
        return work
    }

    public func nodeOf(_ workId: String) throws -> String {
        guard let node = nodeOfWork[workId] else { throw SimError("engine works: unknown work \(workId)") }
        return node
    }

    public func variants(_ nodeId: String, aspirated: Bool) throws -> [EngineWork] {
        guard let node = nodes.first(where: { $0.id == nodeId }) else { throw SimError("engine works: unknown node \(nodeId)") }
        return node.works.filter { $0.fits(aspirated: aspirated) }
    }

    public func kitOf(_ workId: String) throws -> String {
        guard let kit = kitOfWork[workId] else { throw SimError("engine works: unknown work \(workId)") }
        return kit
    }

    public func share(_ grade: WorkGrade) -> Double {
        switch grade {
        case .grey: return greyShare
        case .blue: return blueShare
        case .purple: return purpleShare
        }
    }

    public func refined(_ quality: Double, _ grade: WorkGrade) throws -> Double {
        try require(quality >= 0.0 && quality <= 1.0, "engine works: quality must be 0..1")
        return quality + (1 - quality) * share(grade)
    }

    public func change(_ setup: EngineSetup) throws -> EngineChange {
        let unknown = setup.quality.keys.filter { nodeOfWork[$0] == nil }.sorted()
        try require(unknown.isEmpty, "engine setup: unknown works \(kotlinList(unknown))")
        var change = EngineChange()
        for node in nodes {
            let fitted = node.works.filter { setup.quality[$0.id] != nil }
            try require(fitted.count <= 1, "engine setup: node \(node.id) holds \(kotlinList(fitted.map(\.id))), only one work fits")
            for work in fitted { change = change.with(try work.effect(quality: setup.quality[work.id]!)) }
        }
        return change
    }

    public func check(_ car: CarConfig) throws {
        let e = car.factoryEngine
        var lowMargin = e.knockMargin
        var highMargin = e.knockMargin
        var lowRedline = e.redlineRpm
        for node in nodes {
            var ends = try node.works.filter { $0.fits(aspirated: car.aspirated) }.flatMap { [try $0.effect(quality: 0.0), try $0.effect(quality: 1.0)] }
            ends.append(.none)
            lowMargin += ends.map(\.knockMargin).min()!
            highMargin += ends.map(\.knockMargin).max()!
            lowRedline += ends.map(\.redlineRpm).min()!
        }
        try require(
            lowMargin >= Sim.knockMarginMin - boundEps && highMargin <= Sim.knockMarginMax + boundEps,
            "engine works: the knock margin of \(car.id) can leave \(Sim.knockMarginMin)..\(Sim.knockMarginMax)"
        )
        try require(lowRedline > e.peakTorqueRpm, "engine works: the redline of \(car.id) can drop to its torque peak")
        try require(e.torqueCurve.last!.rpm == e.redlineRpm, "engine works: the torque curve of \(car.id) must end at the redline")
    }
}

public enum EngineBuild {
    public static func engine(_ factory: EngineSpec, _ cfg: EngineWorksConfig, _ setup: EngineSetup) throws -> EngineSpec {
        if setup.factory { return factory }
        try require(factory.torqueCurve.last!.rpm == factory.redlineRpm, "engine setup: the factory torque curve must end at the redline")
        let change = try cfg.change(setup)
        let redline = factory.redlineRpm + change.redlineRpm
        let margin = factory.knockMargin + change.knockMargin
        try require(
            margin >= Sim.knockMarginMin - boundEps && margin <= Sim.knockMarginMax + boundEps,
            "engine setup: knock margin \(margin) leaves \(Sim.knockMarginMin)..\(Sim.knockMarginMax)"
        )
        try require(redline > factory.peakTorqueRpm, "engine setup: the redline \(redline) drops to the torque peak")
        return try EngineSpec(
            idleRpm: factory.idleRpm,
            redlineRpm: redline,
            flywheelInertiaKgM2: factory.flywheelInertiaKgM2 * change.inertiaFactor,
            torqueCurve: curve(factory, cfg, change, redline),
            knockMargin: coerce(margin, Sim.knockMarginMin, Sim.knockMarginMax),
            launchGripFactor: factory.launchGripFactor * change.launchGripFactor,
            launchRpmFactor: factory.launchRpmFactor * change.launchRpmFactor
        )
    }

    public static func car(_ car: CarConfig, _ cfg: EngineWorksConfig, _ setup: EngineSetup) throws -> CarConfig {
        let alien = setup.quality.keys.filter { id in cfg.works.contains { $0.id == id && !$0.fits(aspirated: car.aspirated) } }.sorted()
        try require(alien.isEmpty, "engine setup: \(kotlinList(alien)) do not fit the engine of \(car.id)")
        let engine = try engine(car.factoryEngine, cfg, setup)
        let moved = engine.redlineRpm - car.factoryEngine.redlineRpm
        return try car.withEngine(engine, shiftLightRpm: car.factoryShiftLightRpm + moved, shiftRpm: car.factoryShiftRpm.map { $0 + moved })
    }

    private static func reshaped(_ factory: EngineSpec, _ tailFloor: Double, _ redline: Double) -> [TorquePoint] {
        let points = factory.torqueCurve
        let end = factory.redlineRpm
        if redline < end { return points.filter { $0.rpm < redline } + [TorquePoint(rpm: redline, nm: factory.baseTorque(rpm: redline))] }
        if redline == end { return points }
        let endNm = factory.baseTorque(rpm: end)
        let a = points[points.count - 2]
        let b = points[points.count - 1]
        let slope = javaMin(0.0, (b.nm - a.nm) / (b.rpm - a.rpm))
        let floorNm = endNm * tailFloor
        let straight = endNm + slope * (redline - end)
        let kept = points.filter { $0.rpm < end } + [TorquePoint(rpm: end, nm: endNm)]
        if straight >= floorNm { return kept + [TorquePoint(rpm: redline, nm: straight)] }
        return kept + [TorquePoint(rpm: end + (floorNm - endNm) / slope, nm: floorNm), TorquePoint(rpm: redline, nm: floorNm)]
    }

    private static func curve(_ factory: EngineSpec, _ cfg: EngineWorksConfig, _ change: EngineChange, _ redline: Double) -> [TorquePoint] {
        let shape = reshaped(factory, cfg.tailFloor, redline)
        let gained = change.highTorqueFactor != 1.0 || change.torqueFactor != 1.0
        if !gained && shape.count >= Sim.torqueCurveMinPoints { return shape }
        var rpms = Set(shape.map(\.rpm))
        var rpm = shape[0].rpm
        while rpm < redline {
            rpms.insert(rpm)
            rpm += curveStepRpm
        }
        let span = factory.redlineRpm - factory.idleRpm
        return rpms.sorted().map {
            let rise = coerce((($0 - factory.idleRpm) / span - cfg.highFrom) / (cfg.highFull - cfg.highFrom), 0.0, 1.0)
            return TorquePoint(rpm: $0, nm: torqueAt(shape, rpm: $0) * (1.0 + (change.highTorqueFactor - 1.0) * rise) * change.torqueFactor)
        }
    }
}

public enum EngineWorksLoader {
    public static func fromJson(_ text: String) throws -> EngineWorksConfig {
        guard let root = try Json.parse(text).object else { throw SimError("engine works: the root must be an object") }
        func obj(_ m: [String: JsonValue], _ key: String) throws -> [String: JsonValue] {
            guard let value = m[key]?.object else { throw SimError("engine works: \(key) must be an object") }
            return value
        }
        func list(_ m: [String: JsonValue], _ key: String) throws -> [[String: JsonValue]] {
            guard let value = m[key]?.array else { throw SimError("engine works: \(key) must be a list") }
            return try value.map {
                guard let item = $0.object else { throw SimError("engine works: \(key) holds objects") }
                return item
            }
        }
        func num(_ m: [String: JsonValue], _ key: String) throws -> Double {
            guard let value = m[key]?.number else { throw SimError("engine works: \(key) is missing") }
            return value
        }
        func str(_ m: [String: JsonValue], _ key: String) throws -> String {
            guard let value = m[key]?.string else { throw SimError("engine works: \(key) is missing") }
            return value
        }
        func int(_ m: [String: JsonValue], _ key: String) throws -> Int {
            let v = try num(m, key)
            try require(v == v.rounded(.toNearestOrEven), "engine works: \(key) must be a whole number")
            return javaInt(v)
        }
        func flag(_ m: [String: JsonValue], _ key: String) throws -> Bool {
            guard let value = m[key] else { return false }
            guard let flag = value.bool else { throw SimError("engine works: \(key) must be true or false") }
            return flag
        }
        func label(_ work: [String: JsonValue]) -> String {
            work["id"]?.string ?? "null"
        }
        func effect(_ work: [String: JsonValue], _ key: String) throws -> WorkEffect {
            let stray = work.keys.filter { !workKeys.contains($0) }.sorted()
            try require(stray.isEmpty, "engine works: \(label(work)) has unknown fields \(kotlinList(stray))")
            if work[key] == nil { return .none }
            let m = try obj(work, key)
            let unknown = m.keys.filter { !effectKeys.contains($0) }.sorted()
            try require(unknown.isEmpty, "engine works: \(label(work)) has unknown effects \(kotlinList(unknown))")
            func v(_ name: String) throws -> Double { m[name] == nil ? 0.0 : try num(m, name) }
            return try WorkEffect(
                inertia: v("inertia"), redlineRpm: v("redlineRpm"), highTorque: v("highTorque"), torque: v("torque"),
                knockMargin: v("knockMargin"), launchGrip: v("launchGrip"), launchRpm: v("launchRpm")
            )
        }
        func strip(_ work: [String: JsonValue]) throws -> StripPlan? {
            if work["strip"] == nil { return nil }
            return try StripPlan(steps: try list(work, "strip").map { step in
                let stray = step.keys.filter { !stripKeys.contains($0) }.sorted()
                try require(stray.isEmpty, "engine works: a strip step of \(label(work)) has unknown fields \(kotlinList(stray))")
                var after: [String] = []
                if let value = step["after"] {
                    guard let items = value.array else { throw SimError("engine works: after must be a list") }
                    after = try items.map {
                        guard let id = $0.string else { throw SimError("engine works: after holds step ids") }
                        return id
                    }
                }
                return try StripStep(
                    id: str(step, "id"),
                    taps: step["taps"] == nil ? 0 : int(step, "taps"),
                    perCylinder: step["perCylinder"] == nil ? 0 : int(step, "perCylinder"),
                    after: after
                )
            })
        }
        let quality = try obj(root, "quality")
        let curve = try obj(root, "curve")
        let shop = try obj(root, "shop")
        return try EngineWorksConfig(
            systems: try list(root, "systems").map { system in
                try EngineSystem(
                    id: str(system, "id"),
                    nodes: try list(system, "nodes").map { node in
                        try EngineNode(
                            id: str(node, "id"),
                            works: try list(node, "works").map { work in
                                try EngineWork(
                                    id: str(work, "id"), kits: int(work, "kits"), fee: int(work, "fee"), minutes: int(work, "minutes"),
                                    scaled: effect(work, "scaled"), fixed: effect(work, "fixed"), strip: strip(work), aspiratedOnly: flag(work, "aspiratedOnly")
                                )
                            }
                        )
                    },
                    kit: system["kit"]?.string
                )
            },
            highFrom: num(curve, "highFrom"),
            highFull: num(curve, "highFull"),
            tailFloor: num(curve, "tailFloor"),
            greyShare: num(quality, "grey"),
            blueShare: num(quality, "blue"),
            purpleShare: num(quality, "purple"),
            shop: ShopRules(
                waiting: int(shop, "waiting"),
                refineShare: num(shop, "refineShare"),
                swapMs: Int64(try int(shop, "swapMinutes")) * msPerMinute,
                retryMs: Int64(try int(shop, "retryMinutes")) * msPerMinute,
                raceCutMs: Int64(try int(shop, "raceCutMinutes")) * msPerMinute,
                raceCutShare: num(shop, "raceCutShare"),
                refineKits: int(shop, "refineKits")
            )
        )
    }
}

public enum ShiftSearch {
    private static let shareFrom = 0.80
    private static let shareStep = 0.005
    private static let shareSteps = 40
    private static let launchGuardS = 0.05
    private static let autoShareMax = 0.995
    private static let lampGapRpm = 50.0

    public static func handTime(_ car: CarConfig, distanceM: Double, shiftRpm: Double, suspension: SuspensionConfig? = nil) throws -> Double? {
        let race = try Race(car: car, distanceM: distanceM, input: RaceInput(autoShift: false), suspension: suspension)
        while !race.finished {
            let up = !race.shifting && race.rpm >= shiftRpm && race.gear < race.gearCount - 1 && race.time > launchGuardS
            race.step(throttle: 1.0, shift: up ? 1 : 0)
        }
        return race.result().timeFinish
    }

    public static func bestTime(_ car: CarConfig, distanceM: Double, suspension: SuspensionConfig? = nil) throws -> Double? {
        try best(car, distanceM, suspension)?.time
    }

    public static func bestRpm(_ car: CarConfig, distanceM: Double, suspension: SuspensionConfig? = nil) throws -> Double? {
        try best(car, distanceM, suspension)?.rpm
    }

    private static func best(_ car: CarConfig, _ distanceM: Double, _ suspension: SuspensionConfig?) throws -> (rpm: Double, time: Double)? {
        var best: (rpm: Double, time: Double)?
        for i in 0...shareSteps {
            let rpm = car.engine.redlineRpm * (shareFrom + Double(i) * shareStep)
            guard let time = try handTime(car, distanceM: distanceM, shiftRpm: rpm, suspension: suspension) else { continue }
            if best == nil || time < best!.time { best = (rpm, time) }
        }
        return best
    }

    public static func lit(_ car: CarConfig, suspension: SuspensionConfig? = nil) throws -> CarConfig {
        if car.engine == car.factoryEngine { return try car.withEngine(car.engine, shiftLightRpm: car.factoryShiftLightRpm, shiftRpm: car.factoryShiftRpm) }
        let gap = javaMin(car.factoryEngine.redlineRpm - car.factoryShiftLightRpm, lampGapRpm)
        guard let bestRpm = try bestRpm(car, distanceM: Sim.mileM, suspension: suspension) else { return car }
        let lamp = try coerceIn(bestRpm, car.engine.idleRpm + 1.0, car.engine.redlineRpm - gap)
        let factoryAuto = car.factoryShiftRpm ?? (car.factoryEngine.redlineRpm * Sim.autoShare)
        let auto = try coerceIn(factoryAuto + lamp - car.factoryShiftLightRpm, car.engine.idleRpm + 1.0, car.engine.redlineRpm * autoShareMax)
        return try car.withEngine(car.engine, shiftLightRpm: lamp, shiftRpm: auto)
    }

    private static func coerceIn(_ value: Double, _ low: Double, _ high: Double) throws -> Double {
        try require(low <= high, "Cannot coerce value to an empty range: maximum \(high) is less than minimum \(low).")
        return coerce(value, low, high)
    }
}
