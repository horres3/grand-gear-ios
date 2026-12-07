private let tuneRpmStep = 10.0
private let sensorEverySteps = 4
private let shareSearchSteps = 40

public struct HapticsSpec: Equatable {
    public let pulseMs: Int
    public let slowestMs: Double
    public let fastestMs: Double
    public let minAmplitude: Int
    public let maxAmplitude: Int

    public init(pulseMs: Int, slowestMs: Double, fastestMs: Double, minAmplitude: Int, maxAmplitude: Int) throws {
        try require(pulseMs > 0 && fastestMs > 0 && slowestMs >= fastestMs, "bad vibration timing")
        try require(
            (1...255).contains(minAmplitude) && maxAmplitude >= minAmplitude && maxAmplitude <= 255,
            "vibration amplitude must be 1..255"
        )
        self.pulseMs = pulseMs
        self.slowestMs = slowestMs
        self.fastestMs = fastestMs
        self.minAmplitude = minAmplitude
        self.maxAmplitude = maxAmplitude
    }
}

public struct TuneConfig: Equatable {
    public let zones: [ClosedRange<Int>]
    public let loadRows: ClosedRange<Int>
    public let min: Double
    public let max: Double
    public let degPerUnit: Double
    public let probeStartRpm: Double
    public let probeRamp: Double
    public let probeFailWindowS: Double
    public let ratingBounds: [Double]
    public let fuelStep: Double
    public let ignitionStep: Double
    public let afrAtFactory: Double
    public let checkSpeedup: Int
    public let bestFuelStep: Double
    public let haptics: HapticsSpec
    public let probeTimeScale: Double
    public let countdownS: Int
    public let warmupS: Double
    public let onboardingRuns: Int
    public let afrLeanAbove: Double
    public let afrRichBelow: Double
    public let countUpS: Double

    public init(
        zones: [ClosedRange<Int>],
        loadRows: ClosedRange<Int>,
        min: Double,
        max: Double,
        degPerUnit: Double,
        probeStartRpm: Double,
        probeRamp: Double,
        probeFailWindowS: Double,
        ratingBounds: [Double],
        fuelStep: Double,
        ignitionStep: Double,
        afrAtFactory: Double,
        checkSpeedup: Int,
        bestFuelStep: Double,
        haptics: HapticsSpec,
        probeTimeScale: Double,
        countdownS: Int,
        warmupS: Double,
        onboardingRuns: Int,
        afrLeanAbove: Double,
        afrRichBelow: Double,
        countUpS: Double
    ) throws {
        try require(zones.count == 3 && zones.allSatisfy { $0.lowerBound >= 0 && $0.upperBound < Ecu.size }, "bad tune zones")
        try require(zip(zones, zones.dropFirst()).allSatisfy { $0.upperBound < $1.lowerBound }, "tune zones must not overlap")
        try require(loadRows.lowerBound >= 0 && loadRows.upperBound < Ecu.size, "bad load rows")
        try require(min >= Ecu.min && max <= Ecu.max && min < max, "tune range must sit inside the ECU window")
        try require(min <= 1.0 && max >= 1.0, "tune range must contain the factory value 1.0")
        try require(degPerUnit > 0 && probeRamp > 0 && probeFailWindowS >= Sim.dt, "bad probe numbers")
        try require(probeRamp <= Ecu.max - 1.0 && probeStartRpm > 0, "the probe ramp must fit the ECU window")
        try require(ratingBounds.count == 3 && zip(ratingBounds, ratingBounds.dropFirst()).allSatisfy { $0 < $1 }, "rating bounds must grow")
        try require(
            fuelStep > 0 && ignitionStep > 0 && bestFuelStep > 0 && afrAtFactory > 0 && checkSpeedup >= 1,
            "bad tuning steps"
        )
        try require(probeTimeScale > 0 && probeTimeScale <= 1, "probe time scale must be in (0, 1]")
        try require(countdownS >= 0 && warmupS >= 0 && onboardingRuns >= 0 && countUpS > 0, "bad intro numbers")
        try require(afrRichBelow < afrLeanAbove, "the rich AFR must be below the lean AFR")
        self.zones = zones
        self.loadRows = loadRows
        self.min = min
        self.max = max
        self.degPerUnit = degPerUnit
        self.probeStartRpm = probeStartRpm
        self.probeRamp = probeRamp
        self.probeFailWindowS = probeFailWindowS
        self.ratingBounds = ratingBounds
        self.fuelStep = fuelStep
        self.ignitionStep = ignitionStep
        self.afrAtFactory = afrAtFactory
        self.checkSpeedup = checkSpeedup
        self.bestFuelStep = bestFuelStep
        self.haptics = haptics
        self.probeTimeScale = probeTimeScale
        self.countdownS = countdownS
        self.warmupS = warmupS
        self.onboardingRuns = onboardingRuns
        self.afrLeanAbove = afrLeanAbove
        self.afrRichBelow = afrRichBelow
        self.countUpS = countUpS
    }

    public var failSteps: Int {
        Swift.max(Int((probeFailWindowS / Sim.dt + 0.5).rounded(.down)), 1)
    }

    public func columnRpm(_ car: CarConfig, _ col: Int) -> Double {
        car.engine.idleRpm + (car.engine.redlineRpm - car.engine.idleRpm) * Double(col) / Double(Ecu.size - 1)
    }

    public func zoneRpm(_ car: CarConfig, _ zone: Int) -> ClosedRange<Double> {
        columnRpm(car, zones[zone].lowerBound)...columnRpm(car, zones[zone].upperBound)
    }

    public func clamp(_ k: Double) -> Double {
        coerce(k, min, max)
    }

    public func maps(_ tune: Tune) throws -> EcuMaps {
        var fuel = Array(repeating: 1.0, count: Ecu.size * Ecu.size)
        var ign = Array(repeating: 1.0, count: Ecu.size * Ecu.size)
        for z in zones.indices {
            for col in zones[z] {
                for row in loadRows {
                    fuel[row * Ecu.size + col] = clamp(tune.fuel[z])
                    ign[row * Ecu.size + col] = clamp(tune.ignition[z])
                }
            }
        }
        return EcuMaps(fuel: try EcuMap(cells: fuel), ignition: try EcuMap(cells: ign))
    }

    public func fits(_ car: CarConfig) -> Bool {
        probeStartRpm < car.engine.redlineRpm
    }

    public func probeMaps(_ car: CarConfig) throws -> EcuMaps {
        let e = car.engine
        try require(fits(car), "probe start rpm is above the redline of \(car.id)")
        let ign = try EcuMap.build { col, _ in
            let k = coerce((columnRpm(car, col) - probeStartRpm) / (e.redlineRpm - probeStartRpm), 0.0, 1.0)
            return 1.0 + probeRamp * k
        }
        return EcuMaps(fuel: .stock, ignition: ign)
    }
}

public struct Tune: Equatable {
    public let fuel: [Double]
    public let ignition: [Double]

    public init(fuel: [Double], ignition: [Double]) throws {
        try require(fuel.count == 3 && ignition.count == 3, "a tune has three zones")
        self.fuel = fuel
        self.ignition = ignition
    }

    private init(unchecked value: Double) {
        fuel = Array(repeating: value, count: 3)
        ignition = Array(repeating: value, count: 3)
    }

    public static let factory = Tune(unchecked: 1.0)
}

public enum TuneLoader {
    public static func fromJson(_ text: String) throws -> TuneConfig {
        guard let root = try Json.parse(text).object else { throw SimError("tune: the root must be an object") }
        func obj(_ key: String) throws -> [String: JsonValue] {
            guard let value = root[key]?.object else { throw SimError("tune: \(key) must be an object") }
            return value
        }
        func num(_ m: [String: JsonValue], _ key: String) throws -> Double {
            guard let value = m[key]?.number else { throw SimError("tune: \(key) is missing") }
            return value
        }
        func int(_ m: [String: JsonValue], _ key: String) throws -> Int {
            guard let value = Int(exactly: try num(m, key)) else { throw SimError("tune: \(key) must be a whole number") }
            return value
        }
        func range(_ a: JsonValue?) throws -> ClosedRange<Int> {
            guard let l = a?.array, l.count == 2,
                let first = l[0].number.flatMap(Int.init(exactly:)),
                let last = l[1].number.flatMap(Int.init(exactly:)),
                first <= last
            else { throw SimError("tune: a zone must be [first, last]") }
            return first...last
        }
        let probe = try obj("probe")
        let rating = try obj("rating")
        let ui = try obj("ui")
        let vib = try obj("vibration")
        guard let zones = root["zones"]?.array else { throw SimError("tune: zones must be a list") }
        return try TuneConfig(
            zones: zones.map(range),
            loadRows: range(root["loadRows"]),
            min: num(root, "min"),
            max: num(root, "max"),
            degPerUnit: num(root, "degPerUnit"),
            probeStartRpm: num(probe, "startRpm"),
            probeRamp: num(probe, "ramp"),
            probeFailWindowS: num(probe, "failWindowS"),
            ratingBounds: [num(rating, "normal"), num(rating, "good"), num(rating, "excellent")],
            fuelStep: num(ui, "fuelStep"),
            ignitionStep: num(ui, "ignitionStep"),
            afrAtFactory: num(ui, "afrAtFactory"),
            checkSpeedup: int(ui, "checkSpeedup"),
            bestFuelStep: num(root, "bestFuelStep"),
            haptics: HapticsSpec(
                pulseMs: int(vib, "pulseMs"),
                slowestMs: num(vib, "slowestMs"),
                fastestMs: num(vib, "fastestMs"),
                minAmplitude: int(vib, "minAmplitude"),
                maxAmplitude: int(vib, "maxAmplitude")
            ),
            probeTimeScale: num(probe, "timeScale"),
            countdownS: int(ui, "countdownS"),
            warmupS: num(ui, "warmupS"),
            onboardingRuns: int(ui, "onboardingRuns"),
            afrLeanAbove: num(ui, "afrLeanAbove"),
            afrRichBelow: num(ui, "afrRichBelow"),
            countUpS: num(ui, "countUpS")
        )
    }
}

public enum ProbeOutcome: Equatable {
    case running
    case rolledBack
    case failed
    case noKnock
}

public struct SensorSample: Equatable {
    public let step: Int
    public let rpm: Double
    public let ignition: Double
    public let noise: Double
}

public final class ProbeRun {
    private let car: CarConfig
    private let cfg: TuneConfig
    private let stand: CarConfig
    private let run: DynoRun
    public private(set) var sensor: [SensorSample] = []
    public private(set) var steps = 0
    public private(set) var outcome = ProbeOutcome.running
    public private(set) var onsetStep: Int?
    private var knockSince = -1
    public private(set) var rollbackStep: Int?
    public private(set) var rollbackRpm = 0.0
    public private(set) var rollbackIgnition = 1.0

    public init(_ car: CarConfig, _ cfg: TuneConfig) throws {
        self.car = car
        self.cfg = cfg
        var stand = car
        stand.ecu = try cfg.probeMaps(car)
        self.stand = stand
        run = DynoRun(stand, auto: true)
    }

    public var finished: Bool { outcome != .running }
    public var rpm: Double { run.rpm }
    public var gear: Int { run.gear }
    public var time: Double { Double(steps) * Sim.dt }
    public var points: [DynoPoint] { run.points }

    public var ignition: Double {
        stand.ecu.ignition.sample(rpmFraction: EngineModel.rpmFraction(car.engine, rpm: run.rpm), load: 1.0)
    }

    private func risk() -> Double {
        EngineModel.knockRisk(stand, rpm: run.rpm, load: 1.0)
    }

    public var knocking: Bool { !finished && risk() > 0.0 }

    public var severity: Double {
        if finished || knockSince < 0 || !knocking { return 0.0 }
        return coerce(Double(steps - knockSince) / Double(cfg.failSteps), 0.0, 1.0)
    }

    public func step(rollback: Bool) {
        if finished { return }
        if rollback {
            rollbackStep = steps
            rollbackRpm = run.rpm
            rollbackIgnition = ignition
            outcome = .rolledBack
            return
        }
        let r = risk()
        if r > 0.0 && onsetStep == nil { onsetStep = steps }
        if r > 0.0 {
            if knockSince < 0 { knockSince = steps }
        } else {
            knockSince = -1
        }
        if steps % sensorEverySteps == 0 { sensor.append(SensorSample(step: steps, rpm: run.rpm, ignition: ignition, noise: r)) }
        if knockSince >= 0 && steps - knockSince >= cfg.failSteps {
            outcome = .failed
            return
        }
        run.step(throttle: 1.0, shift: 0)
        steps += 1
        if run.finished { outcome = onsetStep != nil ? .failed : .noKnock }
    }

    public static func replay(_ car: CarConfig, _ cfg: TuneConfig, rollbackStep: Int?) throws -> ProbeRun {
        let p = try ProbeRun(car, cfg)
        while !p.finished { p.step(rollback: rollbackStep != nil && p.steps == rollbackStep) }
        return p
    }
}

public enum TuneRating: Int, Comparable {
    case weak
    case normal
    case good
    case excellent

    public static func < (a: TuneRating, b: TuneRating) -> Bool { a.rawValue < b.rawValue }
}

public struct ZoneResult: Equatable {
    public let fromRpm: Double
    public let toRpm: Double
    public let margin: Double
    public let knock: Bool
}

public struct TuneResult: Equatable {
    public let peakTorque: DynoPeak
    public let peakPower: DynoPeak
    public let stockPeakTorque: DynoPeak
    public let stockPeakPower: DynoPeak
    public let gain: Double
    public let score: Double
    public let rating: TuneRating
    public let zones: [ZoneResult]

    public var knock: Bool { zones.contains { $0.knock } }
}

public enum TuneCheck {
    public static func withTune(_ car: CarConfig, _ cfg: TuneConfig, _ tune: Tune) throws -> CarConfig {
        var tuned = car
        tuned.ecu = try cfg.maps(tune)
        return tuned
    }

    private static func factory(_ car: CarConfig) -> CarConfig {
        var stock = car
        stock.ecu = .neutral
        return stock
    }

    private static func meanTorque(_ car: CarConfig, _ cfg: TuneConfig) -> Double {
        let from = cfg.columnRpm(car, cfg.zones[0].lowerBound)
        let to = car.engine.redlineRpm
        var sum = 0.0
        var n = 0
        var r = from
        while r <= to {
            sum += Dyno.torqueNm(car, rpm: r)
            n += 1
            r += tuneRpmStep
        }
        return sum / Double(n)
    }

    private static func zoneResult(_ car: CarConfig, _ cfg: TuneConfig, _ tune: Tune, _ z: Int) -> ZoneResult {
        let e = car.engine
        var margin = Double.greatestFiniteMagnitude
        var knock = false
        for col in cfg.zones[z] {
            let f = Double(col) / Double(Ecu.size - 1)
            let fuel = cfg.clamp(tune.fuel[z])
            let ign = cfg.clamp(tune.ignition[z])
            margin = javaMin(margin, EcuSafety.ignitionMax(rpmFraction: f, load: 1.0, fuel: fuel, margin: e.knockMargin) - ign)
            if EcuSafety.risk(rpmFraction: f, load: 1.0, fuel: fuel, ignition: ign, margin: e.knockMargin) > 0.0 { knock = true }
        }
        let r = cfg.zoneRpm(car, z)
        return ZoneResult(fromRpm: r.lowerBound, toRpm: r.upperBound, margin: margin, knock: knock)
    }

    public static func bestTune(_ car: CarConfig, _ cfg: TuneConfig) throws -> Tune {
        let e = car.engine
        var fuel: [Double] = []
        var ign: [Double] = []
        for z in cfg.zones.indices {
            let f0 = Double(cfg.zones[z].lowerBound) / Double(Ecu.size - 1)
            var bestK = 1.0
            var bestIgn = 1.0
            var bestGain = -Double.infinity
            var k = 1.0
            while k <= cfg.max + 1e-9 {
                let limit = javaMin(EcuSafety.ignitionMax(rpmFraction: f0, load: 1.0, fuel: k, margin: e.knockMargin), cfg.max)
                let gain = fuelTorqueFactor(k) * limit
                if gain > bestGain {
                    bestGain = gain
                    bestK = k
                    bestIgn = limit
                }
                k += cfg.bestFuelStep
            }
            fuel.append(bestK)
            ign.append(bestIgn)
        }
        return try Tune(fuel: fuel, ignition: ign)
    }

    public static func shareTune(_ car: CarConfig, _ cfg: TuneConfig, share: Double) throws -> Tune {
        try require(share >= 0.0 && share <= 1.0, "share must be 0..1")
        let best = try bestTune(car, cfg)
        func blend(_ t: Double) throws -> Tune {
            try Tune(fuel: best.fuel.map { 1.0 + t * ($0 - 1.0) }, ignition: best.ignition.map { 1.0 + t * ($0 - 1.0) })
        }
        if share == 0.0 || share == 1.0 { return try blend(share) }
        let stockMean = meanTorque(factory(car), cfg)
        let target = stockMean + share * (meanTorque(try withTune(car, cfg, best), cfg) - stockMean)
        var low = 0.0
        var high = 1.0
        for _ in 0..<shareSearchSteps {
            let mid = (low + high) / 2
            if meanTorque(try withTune(car, cfg, try blend(mid)), cfg) < target { low = mid } else { high = mid }
        }
        return try blend((low + high) / 2)
    }

    public static func check(_ car: CarConfig, _ cfg: TuneConfig, _ tune: Tune) throws -> TuneResult {
        let stock = factory(car)
        let tuned = try withTune(car, cfg, tune)
        let stockMean = meanTorque(stock, cfg)
        let gain = meanTorque(tuned, cfg) / stockMean - 1.0
        let bestGain = meanTorque(try withTune(car, cfg, try bestTune(car, cfg)), cfg) / stockMean - 1.0
        let score = bestGain > 0.0 ? coerce(gain / bestGain, 0.0, 1.0) : 0.0
        let zones = cfg.zones.indices.map { zoneResult(car, cfg, tune, $0) }
        let b = cfg.ratingBounds
        var rating: TuneRating =
            score >= b[2] ? .excellent : score >= b[1] ? .good : score >= b[0] ? .normal : .weak
        if zones.contains(where: { $0.knock }) || gain <= 0.0 { rating = .weak }
        return TuneResult(
            peakTorque: Dyno.peakTorque(tuned),
            peakPower: Dyno.peakPower(tuned),
            stockPeakTorque: Dyno.peakTorque(stock),
            stockPeakPower: Dyno.peakPower(stock),
            gain: gain,
            score: score,
            rating: rating,
            zones: zones
        )
    }
}
