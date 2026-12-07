import Foundation

public enum RigHintSize: Int, Hashable {
    case onPoint
    case near
    case far
}

public struct RigHint: Equatable {
    public let size: RigHintSize
    public let direction: Int

    public init(size: RigHintSize, direction: Int) {
        self.size = size
        self.direction = direction
    }
}

public struct RigReading: Equatable {
    public let spring: RigHint
    public let damper: RigHint
    public let share: Double
}

public struct RigLaunch: Equatable {
    public let spring: Double
    public let damper: Double

    public init(spring: Double, damper: Double) {
        self.spring = spring
        self.damper = damper
    }
}

public struct SuspensionRigConfig: Equatable {
    public let launches: [PartTier: Int]
    public let springTarget: ClosedRange<Double>
    public let damperTarget: ClosedRange<Double>
    public let springWidth: Double
    public let damperWidth: Double
    public let wideShare: Double
    public let wideWidth: Double
    public let onPoint: Double
    public let near: Double

    public init(
        launches: [PartTier: Int], springTarget: ClosedRange<Double>, damperTarget: ClosedRange<Double>, springWidth: Double, damperWidth: Double,
        wideShare: Double, wideWidth: Double, onPoint: Double, near: Double
    ) throws {
        self.launches = launches
        self.springTarget = springTarget
        self.damperTarget = damperTarget
        self.springWidth = springWidth
        self.damperWidth = damperWidth
        self.wideShare = wideShare
        self.wideWidth = wideWidth
        self.onPoint = onPoint
        self.near = near
        try require(Set(launches.keys) == Set(PartTier.allCases), "rig: every tier needs a number of launches")
        try require(launches.values.allSatisfy { $0 >= 1 }, "rig: a tier needs at least one launch")
        try require(
            zip(PartTier.allCases, PartTier.allCases.dropFirst()).allSatisfy { launches[$0.0]! < launches[$0.1]! }, "rig: a rarer part must give more launches"
        )
        for r in [springTarget, damperTarget] {
            try require(r.lowerBound >= 0 && r.upperBound <= 1 && r.lowerBound < r.upperBound, "rig: a target range must sit inside 0..1")
        }
        try require(springWidth > 0 && damperWidth > 0, "rig: widths must be positive")
        try require(wideShare >= 0 && wideShare < 1, "rig: the wide share must be in 0..1")
        try require(wideWidth > springWidth && wideWidth > damperWidth, "rig: the wide zone must be wider than the precise one")
        try require(onPoint > 0 && onPoint <= near && near <= 1, "rig: hint bounds must grow from on point to near")
    }

    public func launchesFor(_ tier: PartTier) -> Int { launches[tier]! }
}

public enum SuspensionRigLoader {
    public static func fromJson(_ text: String) throws -> SuspensionRigConfig {
        guard let root = try Json.parse(text).object else { throw SimError("rig: the root must be an object") }
        func num(_ from: [String: JsonValue], _ key: String) throws -> Double {
            guard let value = from[key]?.number else { throw SimError("rig: \(key) is missing") }
            return value
        }
        func range(_ key: String) throws -> ClosedRange<Double> {
            guard let l = root[key]?.array, l.count == 2, let low = l[0].number, let high = l[1].number else {
                throw SimError("rig: \(key) must be [min, max]")
            }
            try require(low <= high, "rig: \(key) must be [min, max]")
            return low...high
        }
        guard let launches = root["launches"]?.object else { throw SimError("rig: launches is missing") }
        var counts: [PartTier: Int] = [:]
        for tier in PartTier.allCases {
            let v = try num(launches, "\(tier)")
            guard let whole = Int(exactly: v) else { throw SimError("rig: launches must be whole numbers") }
            counts[tier] = whole
        }
        return try SuspensionRigConfig(
            launches: counts,
            springTarget: range("springTarget"),
            damperTarget: range("damperTarget"),
            springWidth: num(root, "springWidth"),
            damperWidth: num(root, "damperWidth"),
            wideShare: num(root, "wideShare"),
            wideWidth: num(root, "wideWidth"),
            onPoint: num(root, "onPoint"),
            near: num(root, "near")
        )
    }
}

public final class SuspensionRigRun {
    static let targetGrain = 10_000

    public let tier: PartTier
    public let launchesTotal: Int
    private let cfg: SuspensionRigConfig
    private let springTarget: Double
    private let damperTarget: Double
    public private(set) var launches: [RigLaunch] = []

    public var launchesLeft: Int { launchesTotal - launches.count }

    public init(_ cfg: SuspensionRigConfig, seed: Int64, tier: PartTier, extraLaunches: Int = 0) {
        let random = SeedRandom(seed: seed)
        func pick(_ r: ClosedRange<Double>) -> Double {
            r.lowerBound + (r.upperBound - r.lowerBound) * Double(random.below(SuspensionRigRun.targetGrain + 1)) / Double(SuspensionRigRun.targetGrain)
        }
        self.cfg = cfg
        self.tier = tier
        springTarget = pick(cfg.springTarget)
        damperTarget = pick(cfg.damperTarget)
        launchesTotal = cfg.launchesFor(tier) + extraLaunches
    }

    private func bell(_ error: Double, _ width: Double) -> Double {
        exp(-error * error / (2 * width * width))
    }

    private func hint(_ value: Double, _ target: Double) -> RigHint {
        let miss = abs(value - target)
        let size: RigHintSize = miss < cfg.onPoint ? .onPoint : miss < cfg.near ? .near : .far
        return RigHint(size: size, direction: size == .onPoint ? 0 : value > target ? -1 : 1)
    }

    public func share(spring: Double, damper: Double) throws -> Double {
        try require((0.0...1.0).contains(spring) && (0.0...1.0).contains(damper), "rig: sliders must be 0..1")
        let s = spring - springTarget
        let d = damper - damperTarget
        let precise = bell(s, cfg.springWidth) * bell(d, cfg.damperWidth)
        let wide = bell(s, cfg.wideWidth) * bell(d, cfg.wideWidth)
        return cfg.wideShare * wide + (1 - cfg.wideShare) * precise
    }

    public func launch(spring: Double, damper: Double) throws -> RigReading {
        try require(launchesLeft > 0, "rig: no test launches left")
        let reading = RigReading(spring: hint(spring, springTarget), damper: hint(damper, damperTarget), share: try share(spring: spring, damper: damper))
        launches.append(RigLaunch(spring: spring, damper: damper))
        return reading
    }

    public static func replay(
        _ cfg: SuspensionRigConfig, seed: Int64, tier: PartTier, launches: [RigLaunch], installed: RigLaunch, extraLaunches: Int = 0
    ) throws -> Double {
        let run = SuspensionRigRun(cfg, seed: seed, tier: tier, extraLaunches: extraLaunches)
        for l in launches { _ = try run.launch(spring: l.spring, damper: l.damper) }
        return try run.share(spring: installed.spring, damper: installed.damper)
    }
}

public enum SuspensionRig {
    public static func setup(_ car: CarConfig, _ cfg: SuspensionConfig, share: Double, clearanceM: Double) throws -> Suspension {
        let s = try SuspensionCheck.shareSetup(car, cfg, share: share)
        return try Suspension(stiffnessNPerM: s.stiffnessNPerM, dampingNsPerM: s.dampingNsPerM, clearanceM: clearanceM)
    }

    public static func totalTime(_ car: CarConfig, _ cfg: SuspensionConfig) throws -> Double {
        let half = try simulate(car, RaceInput(), distanceM: Sim.halfMileM, suspension: cfg).timeFinish
        let mile = try simulate(car, RaceInput(), distanceM: Sim.mileM, suspension: cfg).timeFinish
        guard let half, let mile else { return .greatestFiniteMagnitude }
        return half + mile
    }

    public static func better(_ car: CarConfig, _ cfg: SuspensionConfig, candidate: Suspension) throws -> Bool {
        var tuned = car
        tuned.suspension = candidate
        return try totalTime(tuned, cfg) < totalTime(car, cfg)
    }
}
