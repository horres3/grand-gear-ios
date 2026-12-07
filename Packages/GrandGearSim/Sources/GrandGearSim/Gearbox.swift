import Foundation

public struct GearboxConfig: Equatable {
    static let rounding = 5e-4

    public let span: Double
    public let minGap: Double
    public let sweepS: Double
    public let sweepFactor: Double
    public let attempts: Int
    public let blueWidth: Double
    public let purpleWidth: Double
    public let rareBlueWidth: Double
    public let epicPurpleWidth: Double
    public let redWidth: Double
    public let purpleMisses: Int
    public let blueShare: Double
    public let purpleShare: Double

    public var redStart: Double { 1 - redWidth }

    public func blueWidthFor(_ tier: PartTier) -> Double { tier == .rare ? rareBlueWidth : blueWidth }

    public func purpleWidthFor(_ tier: PartTier) -> Double { tier == .epic ? epicPurpleWidth : purpleWidth }

    public func blueStartFor(_ tier: PartTier) -> Double { redStart - blueWidthFor(tier) }

    public init(
        span: Double, minGap: Double, sweepS: Double, sweepFactor: Double, attempts: Int, blueWidth: Double, purpleWidth: Double, rareBlueWidth: Double,
        epicPurpleWidth: Double, redWidth: Double, purpleMisses: Int, blueShare: Double, purpleShare: Double
    ) throws {
        self.span = span
        self.minGap = minGap
        self.sweepS = sweepS
        self.sweepFactor = sweepFactor
        self.attempts = attempts
        self.blueWidth = blueWidth
        self.purpleWidth = purpleWidth
        self.rareBlueWidth = rareBlueWidth
        self.epicPurpleWidth = epicPurpleWidth
        self.redWidth = redWidth
        self.purpleMisses = purpleMisses
        self.blueShare = blueShare
        self.purpleShare = purpleShare
        try require(span > 0 && span < 1 && minGap >= 1, "gearbox: bad span or gap")
        try require(sweepS > 0 && sweepFactor > 0 && sweepFactor <= 1, "gearbox: bad sweep numbers")
        try require(attempts >= 1 && purpleMisses >= 0, "gearbox: bad attempts or purple misses")
        try require(redWidth > 0 && purpleWidth > 0 && purpleWidth < blueWidth && blueWidth + redWidth < 1, "gearbox: zones must fit the scale")
        try require(rareBlueWidth > blueWidth && rareBlueWidth + redWidth < 1, "gearbox: the rare blue zone must be wider and fit the scale")
        try require(epicPurpleWidth > purpleWidth && epicPurpleWidth < blueWidth, "gearbox: the epic purple band must be wider and fit the blue zone")
        try require(blueShare > 0 && blueShare < purpleShare && purpleShare <= 1, "gearbox: shares must grow from blue to purple and stay within 1")
    }

    public func sweepSteps(_ shift: Int) -> Int {
        Swift.max(1, Int((sweepS * pow(sweepFactor, Double(shift)) / Sim.dt + 0.5).rounded(.down)))
    }

    public func check(_ car: CarConfig) throws {
        let factory = car.factoryTransmission
        let best = car.bestGears
        try require(best.gearRatios.count == factory.gearRatios.count, "gearbox: \(car.id) best gears must match the number of gears")
        func inSpan(_ value: Double, _ from: Double) -> Bool { abs(value / from - 1) <= span + GearboxConfig.rounding }
        try require(inSpan(best.finalDrive, factory.finalDrive), "gearbox: \(car.id) best final drive is outside the span")
        try require(zip(best.gearRatios, factory.gearRatios).allSatisfy { inSpan($0, $1) }, "gearbox: \(car.id) best gears are outside the span")
        try require(zip(best.gearRatios, best.gearRatios.dropFirst()).allSatisfy { $0 >= $1 * minGap - 1e-9 }, "gearbox: \(car.id) best gears are too close")
    }
}

public enum GearboxLoader {
    public static func fromJson(_ text: String) throws -> GearboxConfig {
        guard let root = try Json.parse(text).object else { throw SimError("gearbox: the root must be an object") }
        func num(_ key: String) throws -> Double {
            guard let value = root[key]?.number else { throw SimError("gearbox: \(key) is missing") }
            return value
        }
        func int(_ key: String) throws -> Int {
            guard let value = Int(exactly: try num(key)) else { throw SimError("gearbox: \(key) must be a whole number") }
            return value
        }
        return try GearboxConfig(
            span: num("span"),
            minGap: num("minGap"),
            sweepS: num("sweepS"),
            sweepFactor: num("sweepFactor"),
            attempts: int("attempts"),
            blueWidth: num("blueWidth"),
            purpleWidth: num("purpleWidth"),
            rareBlueWidth: num("rareBlueWidth"),
            epicPurpleWidth: num("epicPurpleWidth"),
            redWidth: num("redWidth"),
            purpleMisses: int("purpleMisses"),
            blueShare: num("blueShare"),
            purpleShare: num("purpleShare")
        )
    }
}

public enum GearboxCheck {
    public static func shareGears(_ car: CarConfig, share: Double) throws -> TransmissionSpec {
        try require((0.0...1.0).contains(share), "share must be 0..1")
        let from = car.factoryTransmission
        let to = car.bestGears
        return try TransmissionSpec(
            gearRatios: zip(from.gearRatios, to.gearRatios).map { a, b in a + (b - a) * share },
            finalDrive: from.finalDrive + (to.finalDrive - from.finalDrive) * share,
            efficiency: from.efficiency,
            shiftTimeS: from.shiftTimeS,
            autoShiftTimeS: from.autoShiftTimeS
        )
    }

    public static func withShare(_ car: CarConfig, share: Double) throws -> CarConfig {
        var tuned = car
        tuned.transmission = try shareGears(car, share: share)
        return tuned
    }
}

public final class GearboxRun {
    static let placeGrain = 10_000

    public let shifts: Int
    public let tier: PartTier
    public let blueStart: Double
    public let purpleWidth: Double
    private let cfg: GearboxConfig
    private let purpleStarts: [Double]
    public private(set) var hits: [FlashZone] = []
    public private(set) var shift = 0
    public private(set) var steps = 0
    public private(set) var totalSteps = 0
    public private(set) var attemptsLeft: Int
    public private(set) var outcome = FlashOutcome.running
    public private(set) var lastPress: FlashZone?

    public init(_ cfg: GearboxConfig, seed: Int64, shifts: Int, tier: PartTier = .common, extraAttempts: Int = 0) throws {
        try require(shifts >= 1 && extraAttempts >= 0, "gearbox: at least one shift and no negative attempts")
        let random = SeedRandom(seed: seed)
        let blueStart = cfg.blueStartFor(tier)
        let purpleWidth = cfg.purpleWidthFor(tier)
        let room = cfg.blueWidthFor(tier) - purpleWidth
        purpleStarts = (0..<shifts).map { _ in
            blueStart + room * Double(random.below(GearboxRun.placeGrain + 1)) / Double(GearboxRun.placeGrain)
        }
        self.cfg = cfg
        self.shifts = shifts
        self.tier = tier
        self.blueStart = blueStart
        self.purpleWidth = purpleWidth
        attemptsLeft = cfg.attempts + extraAttempts
    }

    public var finished: Bool { outcome != .running }

    public var position: Double { (Double(steps) + 0.5) / Double(cfg.sweepSteps(Swift.min(shift, shifts - 1))) }

    public var zone: FlashZone { zoneAt(position) }

    public var share: Double {
        switch outcome {
        case .blue: return cfg.blueShare
        case .purple: return cfg.purpleShare
        default: return 0.0
        }
    }

    public func purpleStart(_ shift: Int) -> Double { purpleStarts[shift] }

    public func zoneAt(_ position: Double) -> FlashZone {
        let purple = purpleStarts[Swift.min(shift, shifts - 1)]
        if position >= cfg.redStart { return .red }
        if position >= purple && position < purple + purpleWidth { return .purple }
        if position >= blueStart { return .blue }
        return .grey
    }

    public func step(press: Bool) {
        if finished { return }
        totalSteps += 1
        if !press {
            steps += 1
            if steps >= cfg.sweepSteps(shift) {
                lastPress = .red
                outcome = .burned
            }
            return
        }
        let hit = zone
        lastPress = hit
        switch hit {
        case .red: outcome = .burned
        case .grey:
            attemptsLeft -= 1
            steps = 0
            if attemptsLeft == 0 { outcome = .nothing }
        case .blue, .purple:
            hits.append(hit)
            steps = 0
            shift += 1
            if shift == shifts {
                let blue = hits.filter { $0 == .blue }.count
                outcome = blue <= cfg.purpleMisses ? .purple : .blue
            }
        }
    }

    public static func replay(
        _ cfg: GearboxConfig, seed: Int64, shifts: Int, presses: [Int], maxSteps: Int, tier: PartTier = .common, extraAttempts: Int = 0
    ) throws -> GearboxRun {
        let run = try GearboxRun(cfg, seed: seed, shifts: shifts, tier: tier, extraAttempts: extraAttempts)
        while !run.finished && run.totalSteps < maxSteps { run.step(press: presses.contains(run.totalSteps)) }
        return run
    }
}
