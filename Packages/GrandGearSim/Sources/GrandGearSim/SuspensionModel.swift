import Foundation

public struct SuspensionConfig: Equatable {
    public let gripGain: Double
    public let gripLoss: Double
    public let bottomOutGrip: Double
    public let bottomOutHoldS: Double
    public let bestFrequencyHz: Double
    public let bestDampingRatio: Double
    public let frequencyWidth: Double
    public let dampingWidth: Double
    public let aeroPerM: Double
    public let stopGapM: Double
    public let stiffnessNPerM: ClosedRange<Double>
    public let dampingNsPerM: ClosedRange<Double>
    public let clearanceM: ClosedRange<Double>

    public init(
        gripGain: Double,
        gripLoss: Double,
        bottomOutGrip: Double,
        bottomOutHoldS: Double,
        bestFrequencyHz: Double,
        bestDampingRatio: Double,
        frequencyWidth: Double,
        dampingWidth: Double,
        aeroPerM: Double,
        stopGapM: Double,
        stiffnessNPerM: ClosedRange<Double>,
        dampingNsPerM: ClosedRange<Double>,
        clearanceM: ClosedRange<Double>
    ) throws {
        try require(gripGain > 0 && gripGain < 1 && gripLoss > 0 && gripLoss < 1, "suspension: grip gain and loss must be in (0, 1)")
        try require(bottomOutGrip > 0 && bottomOutGrip < 1 && bottomOutHoldS >= Sim.dt, "suspension: bad bottom out numbers")
        try require(bestFrequencyHz > 0 && bestDampingRatio > 0 && bestDampingRatio < 1, "suspension: bad best frequency or damping ratio")
        try require(frequencyWidth > 0 && dampingWidth > 0 && aeroPerM >= 0, "suspension: widths must be positive")
        try require(stiffnessNPerM.lowerBound > 0 && dampingNsPerM.lowerBound > 0, "suspension: ranges must be positive")
        try require(
            stiffnessNPerM.lowerBound < stiffnessNPerM.upperBound && dampingNsPerM.lowerBound < dampingNsPerM.upperBound,
            "suspension: empty range"
        )
        try require(
            stopGapM > 0 && stopGapM < clearanceM.lowerBound && clearanceM.lowerBound < clearanceM.upperBound,
            "suspension: the stop gap must be below the lowest clearance"
        )
        self.gripGain = gripGain
        self.gripLoss = gripLoss
        self.bottomOutGrip = bottomOutGrip
        self.bottomOutHoldS = bottomOutHoldS
        self.bestFrequencyHz = bestFrequencyHz
        self.bestDampingRatio = bestDampingRatio
        self.frequencyWidth = frequencyWidth
        self.dampingWidth = dampingWidth
        self.aeroPerM = aeroPerM
        self.stopGapM = stopGapM
        self.stiffnessNPerM = stiffnessNPerM
        self.dampingNsPerM = dampingNsPerM
        self.clearanceM = clearanceM
    }

    public func check(_ s: Suspension) throws {
        try require(stiffnessNPerM.contains(s.stiffnessNPerM), "suspension: stiffness \(s.stiffnessNPerM) is outside \(stiffnessNPerM)")
        try require(dampingNsPerM.contains(s.dampingNsPerM), "suspension: damping \(s.dampingNsPerM) is outside \(dampingNsPerM)")
        try require(clearanceM.contains(s.clearanceM), "suspension: clearance \(s.clearanceM) is outside \(clearanceM)")
    }
}

public enum SuspensionLoader {
    public static func fromJson(_ text: String) throws -> SuspensionConfig {
        guard let root = try Json.parse(text).object else { throw SimError("suspension: the root must be an object") }
        func num(_ key: String) throws -> Double {
            guard let value = root[key]?.number else { throw SimError("suspension: \(key) is missing") }
            return value
        }
        func range(_ key: String) throws -> ClosedRange<Double> {
            guard let list = root[key]?.array, list.count == 2, let low = list[0].number, let high = list[1].number, low <= high else {
                throw SimError("suspension: \(key) must be [min, max]")
            }
            return low...high
        }
        return try SuspensionConfig(
            gripGain: num("gripGain"),
            gripLoss: num("gripLoss"),
            bottomOutGrip: num("bottomOutGrip"),
            bottomOutHoldS: num("bottomOutHoldS"),
            bestFrequencyHz: num("bestFrequencyHz"),
            bestDampingRatio: num("bestDampingRatio"),
            frequencyWidth: num("frequencyWidth"),
            dampingWidth: num("dampingWidth"),
            aeroPerM: num("aeroPerM"),
            stopGapM: num("stopGapM"),
            stiffnessNPerM: range("stiffnessNPerM"),
            dampingNsPerM: range("dampingNsPerM"),
            clearanceM: range("clearanceM")
        )
    }
}

public struct SuspensionEffect: Equatable {
    public let share: Double
    public let gripFactor: Double
    public let cgHeightM: Double
    public let dragFactor: Double
    public let squatMPerMs2: Double
    public let travelM: Double
}

public enum SuspensionModel {
    private static func cornerMassKg(_ car: CarConfig) -> Double {
        car.body.massKg / 4
    }

    public static func frequencyHz(_ car: CarConfig, _ s: Suspension) -> Double {
        (s.stiffnessNPerM / cornerMassKg(car)).squareRoot() / (2 * Double.pi)
    }

    public static func dampingRatio(_ car: CarConfig, _ s: Suspension) -> Double {
        s.dampingNsPerM / (2 * (s.stiffnessNPerM * cornerMassKg(car)).squareRoot())
    }

    private static func bell(_ value: Double, best: Double, width: Double) -> Double {
        let d = log(value / best)
        return exp(-d * d / (2 * width * width))
    }

    public static func quality(_ car: CarConfig, _ cfg: SuspensionConfig, _ s: Suspension) -> Double {
        bell(frequencyHz(car, s), best: cfg.bestFrequencyHz, width: cfg.frequencyWidth) *
            bell(dampingRatio(car, s), best: cfg.bestDampingRatio, width: cfg.dampingWidth)
    }

    public static func share(_ car: CarConfig, _ cfg: SuspensionConfig, _ s: Suspension? = nil) -> Double {
        let factory = quality(car, cfg, car.factorySuspension)
        return coerce((quality(car, cfg, s ?? car.suspension) - factory) / (1 - factory), -1.0, 1.0)
    }

    public static func overshoot(dampingRatio: Double) -> Double {
        dampingRatio >= 1 ? 0.0 : exp(-Double.pi * dampingRatio / (1 - dampingRatio * dampingRatio).squareRoot())
    }

    public static func effect(_ car: CarConfig, _ cfg: SuspensionConfig) throws -> SuspensionEffect {
        let s = car.suspension
        try cfg.check(s)
        let b = car.body
        let lift = s.clearanceM - car.factorySuspension.clearanceM
        let share = share(car, cfg)
        let cg = b.cgHeightM + lift
        let squat = b.drivetrain == .fwd
            ? 0.0
            : b.massKg * cg / b.wheelbaseM / (2 * s.stiffnessNPerM) * (1 + overshoot(dampingRatio: dampingRatio(car, s)))
        return SuspensionEffect(
            share: share,
            gripFactor: 1 + share * (share >= 0 ? cfg.gripGain : cfg.gripLoss),
            cgHeightM: cg,
            dragFactor: 1 + cfg.aeroPerM * lift,
            squatMPerMs2: squat,
            travelM: s.clearanceM - cfg.stopGapM
        )
    }
}

public enum SuspensionCheck {
    static let shareSearchSteps = 40
    static let bestStiffnessSteps = 30
    static let bestClearanceStepM = 0.01

    private static func bestStiffness(_ car: CarConfig, _ cfg: SuspensionConfig) -> Double {
        let w = 2 * Double.pi * cfg.bestFrequencyHz
        return coerce(car.body.massKg / 4 * w * w, cfg.stiffnessNPerM.lowerBound, cfg.stiffnessNPerM.upperBound)
    }

    private static func bestDamping(_ car: CarConfig, _ cfg: SuspensionConfig, _ stiffness: Double) -> Double {
        coerce(2 * cfg.bestDampingRatio * (stiffness * car.body.massKg / 4).squareRoot(), cfg.dampingNsPerM.lowerBound, cfg.dampingNsPerM.upperBound)
    }

    public static func shareSetup(_ car: CarConfig, _ cfg: SuspensionConfig, share: Double) throws -> Suspension {
        try require(share >= 0.0 && share <= 1.0, "share must be 0..1")
        let from = car.factorySuspension
        let k = bestStiffness(car, cfg)
        let c = bestDamping(car, cfg, k)
        func blend(_ t: Double) throws -> Suspension {
            try Suspension(
                stiffnessNPerM: from.stiffnessNPerM * pow(k / from.stiffnessNPerM, t),
                dampingNsPerM: from.dampingNsPerM * pow(c / from.dampingNsPerM, t),
                clearanceM: from.clearanceM
            )
        }
        if share == 0.0 || share == 1.0 { return try blend(share) }
        var low = 0.0
        var high = 1.0
        for _ in 0..<shareSearchSteps {
            let mid = (low + high) / 2
            if SuspensionModel.share(car, cfg, try blend(mid)) < share { low = mid } else { high = mid }
        }
        return try blend((low + high) / 2)
    }

    public static func bestSetup(_ car: CarConfig, _ cfg: SuspensionConfig, distanceM: Double) throws -> Suspension {
        var best = car.factorySuspension
        var bestTime = Double.greatestFiniteMagnitude
        let range = cfg.stiffnessNPerM
        let ratio = pow(range.upperBound / range.lowerBound, 1.0 / Double(bestStiffnessSteps))
        let stiffness = (0...bestStiffnessSteps).map { coerce(range.lowerBound * pow(ratio, Double($0)), range.lowerBound, range.upperBound) }
            + [bestStiffness(car, cfg)]
        var clearance = cfg.clearanceM.lowerBound
        while clearance <= cfg.clearanceM.upperBound + 1e-9 {
            for k in stiffness {
                let s = try Suspension(stiffnessNPerM: k, dampingNsPerM: bestDamping(car, cfg, k), clearanceM: javaMin(clearance, cfg.clearanceM.upperBound))
                var tuned = car
                tuned.suspension = s
                guard let time = try simulate(tuned, RaceInput(), distanceM: distanceM, suspension: cfg).timeFinish else { continue }
                if time < bestTime {
                    bestTime = time
                    best = s
                }
            }
            clearance += bestClearanceStepM
        }
        return best
    }
}
