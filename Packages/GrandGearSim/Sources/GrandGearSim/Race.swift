private let gravity = 9.81
private let airDensity = 1.2
private let wheelsInertiaKgM2 = 4.0
private let riskRiseS = 0.3
private let riskFallS = 1.0
private let wearPerS = 0.01
private let detonationRisk = 0.3
private let maxTimeS = 180.0

public final class Race {
    private let car: CarConfig
    public let distanceM: Double
    private let input: RaceInput

    public private(set) var time = 0.0
    public private(set) var x = 0.0
    public private(set) var speed = 0.0
    public private(set) var rpm: Double
    public private(set) var gear = 0
    public private(set) var knockRisk = 0.0
    public private(set) var wear = 0.0
    public private(set) var maxRpm: Double
    public private(set) var detonation = false
    public private(set) var finished = false
    public var autoShift: Bool
    public private(set) var bottomedOut = false

    private let effect: SuspensionEffect?
    private let bottomOutGrip: Double
    private let bottomOutHoldS: Double
    private let cgHeightM: Double
    private let dragCoefficient: Double
    private var bottomTimer = 0.0
    private var shiftTimer = 0.0
    private var accel = 0.0
    private let launchRpm: Double
    private var times = [Double.nan, Double.nan, Double.nan]
    private let marks = [Sim.feet60M, Sim.eighthMileM, Sim.quarterMileM]
    private var finishTime = Double.nan

    public init(car: CarConfig, distanceM: Double, input: RaceInput, suspension: SuspensionConfig? = nil) throws {
        self.car = car
        self.distanceM = distanceM
        self.input = input
        rpm = car.engine.idleRpm
        maxRpm = car.engine.idleRpm
        autoShift = input.autoShift
        let effect = try suspension.map { try SuspensionModel.effect(car, $0) }
        self.effect = effect
        bottomOutGrip = suspension?.bottomOutGrip ?? 1.0
        bottomOutHoldS = suspension?.bottomOutHoldS ?? 0.0
        cgHeightM = effect?.cgHeightM ?? car.body.cgHeightM
        dragCoefficient = car.body.dragCoefficient * (effect?.dragFactor ?? 1.0)
        launchRpm = coerce(
            (input.launchRpm ?? car.engine.peakTorqueRpm) * car.engine.launchRpmFactor,
            car.engine.idleRpm,
            car.engine.redlineRpm
        )
    }

    public var shifting: Bool { shiftTimer > 0 }

    public var gearCount: Int { car.transmission.gearRatios.count }

    private func totalRatio(_ g: Int) -> Double {
        car.transmission.gearRatios[g] * car.transmission.finalDrive
    }

    public func step(throttle: Double, shift: Int) {
        if finished { return }
        let b = car.body
        let tr = car.transmission
        let e = car.engine
        let thr = coerce(throttle, 0.0, 1.0)

        if shiftTimer > 0 { shiftTimer = javaMax(0.0, shiftTimer - Sim.dt) }

        let automatic = autoShift && shift == 0 && shiftTimer == 0.0 && thr > 0.5 &&
            rpm >= car.autoShiftRpm && gear < gearCount - 1
        let req = automatic ? 1 : shift
        if shiftTimer == 0.0 && req != 0 {
            let next = gear + req
            if next >= 0 && next < gearCount {
                gear = next
                shiftTimer = automatic ? tr.autoShiftTimeS : tr.shiftTimeS
            }
        }

        let ratio = totalRatio(gear)
        let kinRpm = speed / b.wheelRadiusM * ratio * 60.0 / (2 * Double.pi)
        let declutched = shiftTimer > 0
        let slipping = !declutched && gear == 0 && thr > 0 && kinRpm < launchRpm
        rpm = coerceAtMost(slipping ? launchRpm : javaMax(kinRpm, e.idleRpm), e.redlineRpm)
        if rpm > maxRpm { maxRpm = rpm }

        let target = EngineModel.knockRisk(car, rpm: rpm, load: thr)
        let tau = target > knockRisk ? riskRiseS : riskFallS
        knockRisk += (target - knockRisk) * javaMin(1.0, Sim.dt / tau)
        wear += knockRisk * knockRisk * wearPerS * Sim.dt
        if knockRisk >= detonationRisk { detonation = true }

        let cut = rpm >= e.redlineRpm && !slipping
        let torque = cut ? 0.0 : EngineModel.torqueNm(car, rpm: rpm, load: thr, risk: knockRisk)

        if bottomTimer > 0 { bottomTimer = javaMax(0.0, bottomTimer - Sim.dt) }
        if let effect, accel > 0 && effect.squatMPerMs2 * accel > effect.travelM {
            bottomTimer = bottomOutHoldS
            bottomedOut = true
        }
        var force = 0.0
        if !declutched {
            force = torque * ratio * tr.efficiency / b.wheelRadiusM
            var grip = b.tireGrip * b.massKg * gravity * drivenLoadFraction()
            if let effect { grip *= effect.gripFactor }
            if bottomTimer > 0 && b.drivetrain != .awd { grip *= bottomOutGrip }
            if slipping { grip *= e.launchGripFactor }
            if force > grip { force = grip }
        }
        let rolling = speed > 0 ? b.rollingResistance * b.massKg * gravity : 0.0
        let resist = 0.5 * airDensity * dragCoefficient * b.frontalAreaM2 * speed * speed + rolling
        let flywheel = (declutched || slipping) ? 0.0 : e.flywheelInertiaKgM2 * ratio * ratio
        let reflected = wheelsInertiaKgM2 + flywheel
        let mEff = b.massKg + reflected / (b.wheelRadiusM * b.wheelRadiusM)

        accel = (force - resist) / mEff
        let vNew = javaMax(0.0, speed + accel * Sim.dt)
        let dx = (speed + vNew) / 2 * Sim.dt
        let xNew = x + dx
        let tNew = time + Sim.dt

        for i in marks.indices where times[i].isNaN && x < marks[i] && xNew >= marks[i] {
            times[i] = time + Sim.dt * (marks[i] - x) / dx
        }
        if xNew >= distanceM {
            finishTime = time + Sim.dt * (distanceM - x) / dx
            finished = true
            speed = vNew
            x = distanceM
            time = finishTime
            return
        }
        x = xNew
        speed = vNew
        time = tNew
        if time > maxTimeS { finished = true }
    }

    private func drivenLoadFraction() -> Double {
        let b = car.body
        let transfer = coerce(cgHeightM / b.wheelbaseM * accel / gravity, -0.3, 0.3)
        switch b.drivetrain {
        case .rwd: return coerce(1 - b.frontWeightFraction + transfer, 0.1, 1.0)
        case .fwd: return coerce(b.frontWeightFraction - transfer, 0.1, 1.0)
        case .awd: return 1.0
        }
    }

    public func result() -> RaceResult {
        func split(_ value: Double, _ mark: Double) -> Double? {
            distanceM >= mark && !value.isNaN ? value : nil
        }
        return RaceResult(
            time60ft: split(times[0], marks[0]),
            timeEighth: split(times[1], marks[1]),
            timeQuarter: split(times[2], marks[2]),
            timeFinish: finishTime.isNaN ? nil : finishTime,
            finishSpeedMs: speed,
            maxRpm: maxRpm,
            detonation: detonation,
            engineWear: wear,
            bottomedOut: bottomedOut
        )
    }
}

public struct RaceScript {
    private let actions: [RaceAction]
    private var next = 0
    private var throttle = 0.0

    public init(_ input: RaceInput) {
        actions = input.actions
    }

    public mutating func advance(_ race: Race) {
        var shift = 0
        while next < actions.count && actions[next].t <= race.time + 1e-9 {
            switch actions[next] {
            case .throttle(_, let value): throttle = value
            case .shift(_, let delta): shift += delta
            }
            next += 1
        }
        race.step(throttle: throttle, shift: Swift.min(1, Swift.max(-1, shift)))
    }
}

public func simulate(_ car: CarConfig, _ input: RaceInput, distanceM: Double, suspension: SuspensionConfig? = nil) throws -> RaceResult {
    let race = try Race(car: car, distanceM: distanceM, input: input, suspension: suspension)
    var script = RaceScript(input)
    while !race.finished { script.advance(race) }
    return race.result()
}
