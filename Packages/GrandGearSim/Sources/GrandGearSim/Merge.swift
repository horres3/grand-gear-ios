private let placeGrain = 1000
private let stepsLimit = 2_147_483_648.0

public enum MergeZone: Equatable {
    case miss
    case green
    case blue
    case purple
}

public struct MergeConfig: Equatable {
    public let partsNeeded: Int
    public let sweepS: Double
    public let greenWidth: Double
    public let blueWidth: Double
    public let purpleWidth: Double
    public let greenFrom: Double
    public let blueRefund: Int
    public let purpleRefund: Int
    public let cooldownMs: Int64

    public init(
        partsNeeded: Int,
        sweepS: Double,
        greenWidth: Double,
        blueWidth: Double,
        purpleWidth: Double,
        greenFrom: Double,
        blueRefund: Int,
        purpleRefund: Int,
        cooldownMs: Int64
    ) throws {
        try require(partsNeeded >= 2, "merge: partsNeeded must be at least 2")
        try require(sweepS > 0, "merge: sweepS must be positive")
        try require(purpleWidth > 0 && purpleWidth < blueWidth && blueWidth < greenWidth, "merge: zones must nest, purple in blue in green")
        try require(greenFrom >= 0 && greenFrom + greenWidth <= 1, "merge: the green zone must fit the scale")
        try require(blueRefund >= 0 && blueRefund <= purpleRefund && purpleRefund < partsNeeded, "merge: bad refunds")
        try require(cooldownMs >= 0, "merge: cooldownMs must not be negative")
        self.partsNeeded = partsNeeded
        self.sweepS = sweepS
        self.greenWidth = greenWidth
        self.blueWidth = blueWidth
        self.purpleWidth = purpleWidth
        self.greenFrom = greenFrom
        self.blueRefund = blueRefund
        self.purpleRefund = purpleRefund
        self.cooldownMs = cooldownMs
    }

    public var sweepSteps: Int {
        let steps = (sweepS / Sim.dt).rounded(.toNearestOrAwayFromZero)
        return steps < stepsLimit ? max(1, Int(steps)) : 1
    }

    public func refund(_ zone: MergeZone) -> Int {
        switch zone {
        case .blue: return blueRefund
        case .purple: return purpleRefund
        default: return 0
        }
    }
}

public enum MergeResult: Equatable {
    case started
    case merged(partId: String, tier: PartTier, refunded: Int)
    case missed(readyAtMs: Int64)
    case onCooldown(leftMs: Int64)
    case notEnough(have: Int)
    case topTier
    case unknownPart
    case alreadyDone
}

public final class MergeRun {
    private let cfg: MergeConfig
    public let greenStart: Double
    public let blueStart: Double
    public let purpleStart: Double
    public private(set) var steps = 0
    public private(set) var pressed: MergeZone?

    public init(_ cfg: MergeConfig, seed: Int64) {
        self.cfg = cfg
        let random = SeedRandom(seed: seed)
        func place() -> Double {
            Double(random.below(placeGrain + 1)) / Double(placeGrain)
        }
        greenStart = cfg.greenFrom + (1 - cfg.greenFrom - cfg.greenWidth) * place()
        blueStart = greenStart + (cfg.greenWidth - cfg.blueWidth) * place()
        purpleStart = blueStart + (cfg.blueWidth - cfg.purpleWidth) * place()
    }

    public var finished: Bool { pressed != nil }

    public var position: Double { javaMin(1.0, (Double(steps) + 0.5) / Double(cfg.sweepSteps)) }

    public var zone: MergeZone { zoneAt(position) }

    public func zoneAt(_ position: Double) -> MergeZone {
        if position >= purpleStart && position < purpleStart + cfg.purpleWidth { return .purple }
        if position >= blueStart && position < blueStart + cfg.blueWidth { return .blue }
        if position >= greenStart && position < greenStart + cfg.greenWidth { return .green }
        return .miss
    }

    public func step(press: Bool) {
        if finished { return }
        if press {
            pressed = zone
            return
        }
        steps += 1
        if steps >= cfg.sweepSteps { pressed = .miss }
    }

    public static func replay(_ cfg: MergeConfig, seed: Int64, pressAt: Int?) -> MergeZone {
        let run = MergeRun(cfg, seed: seed)
        while !run.finished { run.step(press: run.steps == pressAt) }
        return run.pressed ?? .miss
    }
}
