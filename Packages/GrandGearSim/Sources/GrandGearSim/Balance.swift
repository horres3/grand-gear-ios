import Foundation

public struct BalanceConfig: Equatable {
    public let weights: Int
    public let turnS: Double
    public let turnFactor: Double
    public let attempts: Int
    public let blueWidth: Double
    public let rareBlueWidth: Double
    public let purpleWidth: Double
    public let epicPurpleWidth: Double
    public let redWidth: Double
    public let purpleHits: Int

    public var redFrom: Double { 0.5 - redWidth / 2 }

    public init(
        weights: Int, turnS: Double, turnFactor: Double, attempts: Int, blueWidth: Double, rareBlueWidth: Double, purpleWidth: Double, epicPurpleWidth: Double,
        redWidth: Double, purpleHits: Int
    ) throws {
        self.weights = weights
        self.turnS = turnS
        self.turnFactor = turnFactor
        self.attempts = attempts
        self.blueWidth = blueWidth
        self.rareBlueWidth = rareBlueWidth
        self.purpleWidth = purpleWidth
        self.epicPurpleWidth = epicPurpleWidth
        self.redWidth = redWidth
        self.purpleHits = purpleHits
        try require(weights >= 1 && attempts >= 1, "balance: at least one weight and one attempt")
        try require((1...weights).contains(purpleHits), "balance: purple hits must be between 1 and the number of weights")
        try require(turnS > 0 && turnFactor > 0 && turnFactor <= 1, "balance: bad turn numbers")
        try require(turnS / Sim.dt < Double(Int32.max), "balance: the turn time is too long")
        try require(purpleWidth > 0 && purpleWidth < blueWidth, "balance: the purple band must fit the blue zone")
        try require(rareBlueWidth > blueWidth, "balance: the rare blue zone must be wider")
        try require(epicPurpleWidth > purpleWidth && epicPurpleWidth < blueWidth, "balance: the epic purple band must be wider and fit the blue zone")
        try require(redWidth > 0 && rareBlueWidth + redWidth < 1, "balance: zones must fit the circle")
        try require(purpleWidth * Double(turnSteps(weights - 1)) >= 1, "balance: the purple band must last at least one step on the fastest turn")
    }

    public func blueWidthFor(_ tier: PartTier) -> Double { tier == .rare ? rareBlueWidth : blueWidth }

    public func purpleWidthFor(_ tier: PartTier) -> Double { tier == .epic ? epicPurpleWidth : purpleWidth }

    public func turnSteps(_ weight: Int) -> Int {
        Swift.max(1, Int((turnS * pow(turnFactor, Double(weight)) / Sim.dt + 0.5).rounded(.down)))
    }
}

public enum BalanceLoader {
    public static func fromJson(_ text: String) throws -> BalanceConfig {
        guard let root = try Json.parse(text).object else { throw SimError("balance: the root must be an object") }
        func num(_ key: String) throws -> Double {
            guard let value = root[key]?.number else { throw SimError("balance: \(key) is missing") }
            return value
        }
        func int(_ key: String) throws -> Int {
            guard let value = Int(exactly: try num(key)) else { throw SimError("balance: \(key) must be a whole number") }
            return value
        }
        return try BalanceConfig(
            weights: int("weights"),
            turnS: num("turnS"),
            turnFactor: num("turnFactor"),
            attempts: int("attempts"),
            blueWidth: num("blueWidth"),
            rareBlueWidth: num("rareBlueWidth"),
            purpleWidth: num("purpleWidth"),
            epicPurpleWidth: num("epicPurpleWidth"),
            redWidth: num("redWidth"),
            purpleHits: int("purpleHits")
        )
    }
}

public final class BalanceRun {
    static let placeGrain = 10_000

    public let tier: PartTier
    public let blueWidth: Double
    public let purpleWidth: Double
    private let cfg: BalanceConfig
    private let purpleStarts: [Double]
    private let starts: [Double]
    public private(set) var hits: [FlashZone] = []
    public private(set) var weight = 0
    public private(set) var steps = 0
    public private(set) var totalSteps = 0
    public private(set) var attemptsLeft: Int
    public private(set) var outcome: FitOutcome?
    public private(set) var lastPress: FlashZone?

    public init(_ cfg: BalanceConfig, seed: Int64, tier: PartTier = .common, extraAttempts: Int = 0) throws {
        try require(extraAttempts >= 0, "balance: no negative attempts")
        let random = SeedRandom(seed: seed)
        let blueWidth = cfg.blueWidthFor(tier)
        let purpleWidth = cfg.purpleWidthFor(tier)
        var purples: [Double] = []
        var starts: [Double] = []
        for _ in 0..<cfg.weights {
            purples.append(-blueWidth / 2 + (blueWidth - purpleWidth) * (Double(random.below(BalanceRun.placeGrain + 1)) / Double(BalanceRun.placeGrain)))
            starts.append(blueWidth / 2 + (cfg.redFrom - blueWidth / 2) * Double(random.below(BalanceRun.placeGrain)) / Double(BalanceRun.placeGrain))
        }
        self.cfg = cfg
        self.tier = tier
        self.blueWidth = blueWidth
        self.purpleWidth = purpleWidth
        purpleStarts = purples
        self.starts = starts
        attemptsLeft = cfg.attempts + extraAttempts
    }

    private var current: Int { Swift.min(weight, cfg.weights - 1) }

    public var finished: Bool { outcome != nil }

    public var zone: FlashZone { zoneAt(offset) }

    public var offset: Double {
        let travelled = starts[current] + Double(steps) / Double(cfg.turnSteps(current))
        return travelled - (travelled + 0.5).rounded(.down)
    }

    public func purpleStart(_ weight: Int) -> Double { purpleStarts[weight] }

    public func start(_ weight: Int) -> Double { starts[weight] }

    public func zoneAt(_ offset: Double) -> FlashZone {
        let purple = purpleStarts[current]
        if offset >= cfg.redFrom || offset < -cfg.redFrom { return .red }
        if offset >= purple && offset < purple + purpleWidth { return .purple }
        if offset >= -blueWidth / 2 && offset < blueWidth / 2 { return .blue }
        return .grey
    }

    public func step(press: Bool) {
        if finished { return }
        totalSteps += 1
        if !press {
            steps += 1
            return
        }
        let hit = zone
        lastPress = hit
        switch hit {
        case .red: outcome = .red
        case .grey:
            attemptsLeft -= 1
            steps += 1
            if attemptsLeft == 0 { outcome = .grey }
        case .blue, .purple:
            hits.append(hit)
            steps = 0
            weight += 1
            if weight == cfg.weights {
                outcome = hits.filter { $0 == .purple }.count >= cfg.purpleHits ? .purple : .blue
            }
        }
    }

    public static func replay(
        _ cfg: BalanceConfig, seed: Int64, presses: [Int], maxSteps: Int, tier: PartTier = .common, extraAttempts: Int = 0
    ) throws -> BalanceRun {
        let run = try BalanceRun(cfg, seed: seed, tier: tier, extraAttempts: extraAttempts)
        let pressed = Set(presses)
        while !run.finished && run.totalSteps < maxSteps { run.step(press: pressed.contains(run.totalSteps)) }
        return run
    }
}
