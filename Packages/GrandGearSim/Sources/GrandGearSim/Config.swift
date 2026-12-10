public enum Sim {
    public static let dt = 1.0 / 120.0
    public static let knockMarginMin = -0.02
    public static let knockMarginMax = 0.04
    public static let autoShare = 0.97
    public static let feet60M = 18.288
    public static let eighthMileM = 201.168
    public static let quarterMileM = 402.336
    public static let halfMileM = 804.672
    public static let mileM = 1609.344
    public static let torqueCurveMinPoints = 8
}

public enum Drivetrain: String, Equatable {
    case rwd = "RWD"
    case fwd = "FWD"
    case awd = "AWD"
}

public struct TorquePoint: Equatable {
    public let rpm: Double
    public let nm: Double

    public init(rpm: Double, nm: Double) {
        self.rpm = rpm
        self.nm = nm
    }
}

public func torqueAt(_ curve: [TorquePoint], rpm: Double) -> Double {
    let first = curve[0]
    let last = curve[curve.count - 1]
    if rpm <= first.rpm { return first.nm }
    if rpm >= last.rpm { return last.nm }
    let i = curve.lastIndex { $0.rpm <= rpm }!
    let a = curve[i]
    let b = curve[i + 1]
    return a.nm + (b.nm - a.nm) * (rpm - a.rpm) / (b.rpm - a.rpm)
}

public struct EngineSpec: Equatable {
    public let idleRpm: Double
    public let redlineRpm: Double
    public let flywheelInertiaKgM2: Double
    public let torqueCurve: [TorquePoint]
    public let knockMargin: Double
    public let launchGripFactor: Double
    public let launchRpmFactor: Double

    public init(
        idleRpm: Double,
        redlineRpm: Double,
        flywheelInertiaKgM2: Double,
        torqueCurve: [TorquePoint],
        knockMargin: Double = 0.0,
        launchGripFactor: Double = 1.0,
        launchRpmFactor: Double = 1.0
    ) throws {
        try require(
            knockMargin >= Sim.knockMarginMin && knockMargin <= Sim.knockMarginMax,
            "knockMargin \(knockMargin) must be in \(Sim.knockMarginMin)..\(Sim.knockMarginMax)"
        )
        try require(
            launchGripFactor > 0 && launchGripFactor <= 1 && launchRpmFactor > 0 && launchRpmFactor <= 1,
            "launch factors must be in (0, 1]"
        )
        try require(torqueCurve.count >= Sim.torqueCurveMinPoints, "torque curve needs at least \(Sim.torqueCurveMinPoints) points")
        try require(zip(torqueCurve, torqueCurve.dropFirst()).allSatisfy { $0.rpm < $1.rpm }, "torque curve rpm must increase")
        try require(idleRpm >= 1.0 && idleRpm <= redlineRpm, "bad idle/redline")
        self.idleRpm = idleRpm
        self.redlineRpm = redlineRpm
        self.flywheelInertiaKgM2 = flywheelInertiaKgM2
        self.torqueCurve = torqueCurve
        self.knockMargin = knockMargin
        self.launchGripFactor = launchGripFactor
        self.launchRpmFactor = launchRpmFactor
    }

    public func baseTorque(rpm: Double) -> Double {
        torqueAt(torqueCurve, rpm: rpm)
    }

    public var peakTorqueRpm: Double {
        var best = torqueCurve[0]
        for point in torqueCurve.dropFirst() where point.nm > best.nm { best = point }
        return best.rpm
    }
}

public struct BodySpec: Equatable {
    public var massKg: Double
    public var dragCoefficient: Double
    public var frontalAreaM2: Double
    public var rollingResistance: Double
    public var wheelRadiusM: Double
    public var tireGrip: Double
    public var drivetrain: Drivetrain
    public var frontWeightFraction: Double
    public var cgHeightM: Double
    public var wheelbaseM: Double

    public init(
        massKg: Double,
        dragCoefficient: Double,
        frontalAreaM2: Double,
        rollingResistance: Double,
        wheelRadiusM: Double,
        tireGrip: Double,
        drivetrain: Drivetrain,
        frontWeightFraction: Double,
        cgHeightM: Double = 0.5,
        wheelbaseM: Double = 2.6
    ) {
        self.massKg = massKg
        self.dragCoefficient = dragCoefficient
        self.frontalAreaM2 = frontalAreaM2
        self.rollingResistance = rollingResistance
        self.wheelRadiusM = wheelRadiusM
        self.tireGrip = tireGrip
        self.drivetrain = drivetrain
        self.frontWeightFraction = frontWeightFraction
        self.cgHeightM = cgHeightM
        self.wheelbaseM = wheelbaseM
    }
}

public struct TransmissionSpec: Equatable {
    public let gearRatios: [Double]
    public let finalDrive: Double
    public let efficiency: Double
    public let shiftTimeS: Double
    public let autoShiftTimeS: Double

    public init(
        gearRatios: [Double],
        finalDrive: Double,
        efficiency: Double,
        shiftTimeS: Double = 0.15,
        autoShiftTimeS: Double = 0.30
    ) throws {
        try require(!gearRatios.isEmpty, "no gears")
        try require(shiftTimeS > 0 && autoShiftTimeS >= shiftTimeS, "the automatic cannot shift faster than the hand")
        self.gearRatios = gearRatios
        self.finalDrive = finalDrive
        self.efficiency = efficiency
        self.shiftTimeS = shiftTimeS
        self.autoShiftTimeS = autoShiftTimeS
    }
}

public struct Suspension: Equatable {
    public let stiffnessNPerM: Double
    public let dampingNsPerM: Double
    public let clearanceM: Double

    public static let standard = Suspension(unchecked: 30_000.0, 3_000.0, 0.12)

    private init(unchecked stiffnessNPerM: Double, _ dampingNsPerM: Double, _ clearanceM: Double) {
        self.stiffnessNPerM = stiffnessNPerM
        self.dampingNsPerM = dampingNsPerM
        self.clearanceM = clearanceM
    }

    public init(stiffnessNPerM: Double, dampingNsPerM: Double, clearanceM: Double) throws {
        try require(stiffnessNPerM > 0 && dampingNsPerM > 0 && clearanceM > 0, "suspension values must be positive")
        self.init(unchecked: stiffnessNPerM, dampingNsPerM, clearanceM)
    }
}

public struct GearSet: Equatable {
    public let gearRatios: [Double]
    public let finalDrive: Double

    public init(gearRatios: [Double], finalDrive: Double) {
        self.gearRatios = gearRatios
        self.finalDrive = finalDrive
    }
}

public struct CarConfig: Equatable {
    public let id: String
    public let name: String
    public var body: BodySpec
    public private(set) var engine: EngineSpec
    public var transmission: TransmissionSpec
    public var ecu: EcuMaps
    public var suspension: Suspension
    public private(set) var shiftRpm: Double?
    public let factorySuspension: Suspension
    public let factoryTransmission: TransmissionSpec
    public let bestGears: GearSet
    public private(set) var shiftLightRpm: Double
    public let factoryEngine: EngineSpec
    public let factoryShiftLightRpm: Double
    public let factoryShiftRpm: Double?
    public let aspirated: Bool

    public init(
        id: String,
        name: String,
        body: BodySpec,
        engine: EngineSpec,
        transmission: TransmissionSpec,
        ecu: EcuMaps = .neutral,
        suspension: Suspension = .standard,
        shiftRpm: Double? = nil,
        bestGears: GearSet? = nil,
        shiftLightRpm: Double? = nil,
        aspirated: Bool = false
    ) throws {
        let light = shiftLightRpm ?? engine.redlineRpm
        try require(light > engine.idleRpm && light <= engine.redlineRpm, "car \(id): shiftLightRpm must be between idle and the redline")
        self.id = id
        self.name = name
        self.body = body
        self.engine = engine
        self.transmission = transmission
        self.ecu = ecu
        self.suspension = suspension
        self.shiftRpm = shiftRpm
        self.factorySuspension = suspension
        self.factoryTransmission = transmission
        self.bestGears = bestGears ?? GearSet(gearRatios: transmission.gearRatios, finalDrive: transmission.finalDrive)
        self.shiftLightRpm = light
        self.factoryEngine = engine
        self.factoryShiftLightRpm = light
        self.factoryShiftRpm = shiftRpm
        self.aspirated = aspirated
    }

    public var autoShiftRpm: Double {
        shiftRpm ?? (engine.redlineRpm * Sim.autoShare)
    }

    public var stockCar: CarConfig {
        var stock = self
        stock.engine = factoryEngine
        stock.ecu = .neutral
        stock.shiftLightRpm = factoryShiftLightRpm
        stock.shiftRpm = factoryShiftRpm
        return stock
    }

    public func withEngine(_ engine: EngineSpec, shiftLightRpm: Double, shiftRpm: Double?) throws -> CarConfig {
        try require(shiftLightRpm > engine.idleRpm && shiftLightRpm <= engine.redlineRpm, "car \(id): shiftLightRpm must be between idle and the redline")
        var built = self
        built.engine = engine
        built.shiftLightRpm = shiftLightRpm
        built.shiftRpm = shiftRpm
        return built
    }
}

public enum RaceAction: Equatable {
    case throttle(t: Double, value: Double)
    case shift(t: Double, delta: Int)

    public var t: Double {
        switch self {
        case .throttle(let t, _): return t
        case .shift(let t, _): return t
        }
    }
}

public struct RaceInput: Equatable {
    public let actions: [RaceAction]
    public let autoShift: Bool
    public let launchRpm: Double?

    public init(actions: [RaceAction] = [.throttle(t: 0.0, value: 1.0)], autoShift: Bool = true, launchRpm: Double? = nil) {
        self.actions = actions.enumerated().sorted { a, b in
            a.element.t < b.element.t || (a.element.t == b.element.t && a.offset < b.offset)
        }.map { $0.element }
        self.autoShift = autoShift
        self.launchRpm = launchRpm
    }
}

public struct RaceResult: Equatable {
    public let time60ft: Double?
    public let timeEighth: Double?
    public let timeQuarter: Double?
    public let timeFinish: Double?
    public let finishSpeedMs: Double
    public let maxRpm: Double
    public let detonation: Bool
    public let engineWear: Double
    public let bottomedOut: Bool
}
