public struct DynoPoint: Equatable {
    public let t: Double
    public let rpm: Double
    public let speedKmh: Double
    public let gear: Int
    public let torqueNm: Double
    public let powerKw: Double
    public let forceN: Double
}

public struct DynoShift: Equatable {
    public let from: Int
    public let rpm: Double
    public let speedKmh: Double
}

public struct DynoPeak: Equatable {
    public let value: Double
    public let rpm: Double

    public init(value: Double, rpm: Double) {
        self.value = value
        self.rpm = rpm
    }
}

public enum Dyno {
    public static let startRpm = 1500.0
    public static let maxTimeS = 90.0
    public static let kwToHp = 1.34102
    static let wheelsInertiaKgM2 = 4.0
    static let pointEverySteps = 4
    private static let rpmStep = 10.0

    private static func totalRatio(_ car: CarConfig, _ gear: Int) -> Double {
        car.transmission.gearRatios[gear] * car.transmission.finalDrive
    }

    public static func torqueNm(_ car: CarConfig, rpm: Double) -> Double {
        EngineModel.torqueNm(car, rpm: rpm, load: 1.0, risk: EngineModel.knockRisk(car, rpm: rpm, load: 1.0))
    }

    public static func powerKw(_ car: CarConfig, rpm: Double) -> Double {
        torqueNm(car, rpm: rpm) * rpm * 2 * Double.pi / 60.0 / 1000.0
    }

    public static func forceN(_ car: CarConfig, gear: Int, rpm: Double) -> Double {
        torqueNm(car, rpm: rpm) * totalRatio(car, gear) * car.transmission.efficiency / car.body.wheelRadiusM
    }

    public static func speedKmh(_ car: CarConfig, gear: Int, rpm: Double) -> Double {
        rpm * 2 * Double.pi / 60.0 * car.body.wheelRadiusM / totalRatio(car, gear) * 3.6
    }

    private static func peak(_ car: CarConfig, _ value: (Double) -> Double) -> DynoPeak {
        var best = DynoPeak(value: -Double.infinity, rpm: 0.0)
        var r = car.engine.idleRpm
        while r <= car.engine.redlineRpm {
            let v = value(r)
            if v > best.value { best = DynoPeak(value: v, rpm: r) }
            r += rpmStep
        }
        return best
    }

    public static func peakTorque(_ car: CarConfig) -> DynoPeak {
        peak(car) { torqueNm(car, rpm: $0) }
    }

    public static func peakPower(_ car: CarConfig) -> DynoPeak {
        peak(car) { powerKw(car, rpm: $0) }
    }

    public static func bestShiftRpm(_ car: CarConfig, gear: Int) throws -> Double {
        try require(gear >= 0 && gear < car.transmission.gearRatios.count - 1, "no gear after \(gear)")
        let redline = car.engine.redlineRpm
        let k = totalRatio(car, gear + 1) / totalRatio(car, gear)
        var r = car.engine.peakTorqueRpm
        while r < redline {
            if forceN(car, gear: gear + 1, rpm: r * k) >= forceN(car, gear: gear, rpm: r) { return r }
            r += rpmStep
        }
        return redline
    }
}

public final class DynoRun {
    private let car: CarConfig
    public var auto: Bool
    public private(set) var time = 0.0
    public private(set) var rpm: Double
    public private(set) var gear = 0
    public private(set) var finished = false
    public private(set) var aborted = false
    public private(set) var points: [DynoPoint] = []
    public private(set) var shifts: [DynoShift] = []
    private var speed: Double
    private var shiftTimer = 0.0
    private var steps = 0

    public var shifting: Bool { shiftTimer > 0 }
    public var gearCount: Int { car.transmission.gearRatios.count }
    public var speedKmh: Double { speed * 3.6 }

    public init(_ car: CarConfig, auto: Bool = false) {
        self.car = car
        self.auto = auto
        rpm = coerce(Dyno.startRpm, car.engine.idleRpm, car.engine.redlineRpm)
        speed = rpm * 2 * Double.pi / 60.0 * car.body.wheelRadiusM / (car.transmission.gearRatios[0] * car.transmission.finalDrive)
    }

    private func totalRatio(_ gear: Int) -> Double {
        car.transmission.gearRatios[gear] * car.transmission.finalDrive
    }

    public func step(throttle: Double, shift: Int) {
        if finished { return }
        let b = car.body
        let tr = car.transmission
        let e = car.engine
        let thr = coerce(throttle, 0.0, 1.0)

        if shiftTimer > 0 { shiftTimer = javaMax(0.0, shiftTimer - Sim.dt) }
        var up = shift > 0
        if auto && thr > 0.5 && rpm >= car.autoShiftRpm { up = true }
        if shiftTimer == 0.0 && up && gear < gearCount - 1 {
            shifts.append(DynoShift(from: gear + 1, rpm: rpm, speedKmh: speed * 3.6))
            gear += 1
            shiftTimer = tr.shiftTimeS
        }

        let ratio = totalRatio(gear)
        let declutched = shiftTimer > 0
        rpm = coerceAtMost(javaMax(speed / b.wheelRadiusM * ratio * 60.0 / (2 * Double.pi), e.idleRpm), e.redlineRpm)

        let cut = rpm >= e.redlineRpm
        let torque = cut ? 0.0 : EngineModel.torqueNm(car, rpm: rpm, load: thr, risk: EngineModel.knockRisk(car, rpm: rpm, load: thr))
        let force = declutched ? 0.0 : torque * ratio * tr.efficiency / b.wheelRadiusM
        let reflected = Dyno.wheelsInertiaKgM2 + (declutched ? 0.0 : e.flywheelInertiaKgM2 * ratio * ratio)
        let mEff = b.massKg + reflected / (b.wheelRadiusM * b.wheelRadiusM)

        if thr > 0.5 && !declutched && steps % Dyno.pointEverySteps == 0 { addPoint() }
        steps += 1
        speed = javaMax(0.0, speed + force / mEff * Sim.dt)
        time += Sim.dt

        if gear == gearCount - 1 && cut {
            addPoint()
            finished = true
        } else if time >= Dyno.maxTimeS {
            finished = true
            aborted = true
        }
    }

    private func addPoint() {
        points.append(
            DynoPoint(
                t: time,
                rpm: rpm,
                speedKmh: speed * 3.6,
                gear: gear,
                torqueNm: Dyno.torqueNm(car, rpm: rpm),
                powerKw: Dyno.powerKw(car, rpm: rpm),
                forceN: Dyno.forceN(car, gear: gear, rpm: rpm)
            )
        )
    }
}
