import Foundation

public enum CompareKind: CaseIterable, Equatable {
    case redline
    case topPower
    case spinUp
    case knockMargin
    case sixtyFeet
    case mile

    public var lowerIsBetter: Bool { self == .spinUp || self == .sixtyFeet || self == .mile }

    public var digits: Int {
        switch self {
        case .redline: return 0
        case .topPower, .knockMargin: return 1
        case .spinUp, .mile: return 2
        case .sixtyFeet: return 3
        }
    }

    public var relative: Bool { self == .topPower || self == .knockMargin }
}

private func roundToLong(_ value: Double) -> Int64 {
    let rounded = (value + 0.5).rounded(.down)
    if rounded.isNaN { return 0 }
    if rounded >= 0x1p63 { return .max }
    if rounded < -0x1p63 { return .min }
    return Int64(rounded)
}

public struct CompareRow: Equatable {
    public let kind: CompareKind
    public let was: Double
    public let now: Double

    public init(kind: CompareKind, was: Double, now: Double) {
        self.kind = kind
        self.was = was
        self.now = now
    }

    public var delta: Double {
        switch kind {
        case .topPower: return was == 0.0 ? 0.0 : (now / was - 1.0) * 100.0
        case .knockMargin: return (now - was) * 100.0
        default: return now - was
        }
    }

    public var changed: Bool {
        let scale = pow(10.0, Double(kind.digits))
        return kind.relative ? roundToLong(delta * scale) != 0 : roundToLong(was * scale) != roundToLong(now * scale)
    }

    public func checkedChanged() throws -> Bool {
        let unrounded = kind.relative ? [delta] : [was, now]
        try require(!unrounded.contains { $0.isNaN }, "engine compare: \(kind) is not a number")
        return changed
    }

    public var better: Bool { kind.lowerIsBetter ? delta < 0 : delta > 0 }
}

public enum EngineCompare {
    static let spinFromRpm = 3000.0
    static let spinGear = 1
    static let spinMaxS = 60.0

    public static func byLights(_ car: CarConfig, distanceM: Double, suspension: SuspensionConfig?) throws -> RaceResult {
        let race = try Race(car: car, distanceM: distanceM, input: RaceInput(autoShift: false), suspension: suspension)
        while !race.finished {
            let up = !race.shifting && race.gear < race.gearCount - 1 && race.rpm >= car.shiftLightRpm
            race.step(throttle: 1.0, shift: up ? 1 : 0)
        }
        return race.result()
    }

    public static func spinUpS(_ car: CarConfig, toRpm: Double) -> Double? {
        let gear = Swift.min(spinGear, car.transmission.gearRatios.count - 1)
        let ratio = car.transmission.gearRatios[gear] * car.transmission.finalDrive
        let radius = car.body.wheelRadiusM
        let reflected = Dyno.wheelsInertiaKgM2 + car.engine.flywheelInertiaKgM2 * ratio * ratio
        let mass = car.body.massKg + reflected / (radius * radius)
        let perRpm = 2 * Double.pi / 60.0 * radius / ratio
        var speed = spinFromRpm * perRpm
        let target = toRpm * perRpm
        var time = 0.0
        while speed < target {
            if time >= spinMaxS { return nil }
            let force = Dyno.torqueNm(car, rpm: speed / perRpm) * ratio * car.transmission.efficiency / radius
            let gain = force / mass * Sim.dt
            if gain > 0.0 && speed + gain >= target { return time + Sim.dt * (target - speed) / gain }
            speed = javaMax(0.0, speed + gain)
            time += Sim.dt
        }
        return time
    }

    public static func rows(_ before: CarConfig, _ after: CarConfig, suspension: SuspensionConfig?) throws -> [CompareRow] {
        let spinTo = javaMin(javaMin(before.factoryEngine.redlineRpm, before.engine.redlineRpm), after.engine.redlineRpm)
        try require(!before.engine.redlineRpm.isNaN && !after.engine.redlineRpm.isNaN, "engine compare: the redline is not a number")
        let wasRun = try byLights(before, distanceM: Sim.mileM, suspension: suspension)
        let nowRun = try byLights(after, distanceM: Sim.mileM, suspension: suspension)
        let all: [CompareRow?] = [
            CompareRow(kind: .redline, was: Double(roundToLong(before.engine.redlineRpm)), now: Double(roundToLong(after.engine.redlineRpm))),
            CompareRow(kind: .topPower, was: Dyno.peakPower(before).value, now: Dyno.peakPower(after).value),
            pair(.spinUp, spinUpS(before, toRpm: spinTo), spinUpS(after, toRpm: spinTo)),
            CompareRow(kind: .knockMargin, was: before.engine.knockMargin, now: after.engine.knockMargin),
            pair(.sixtyFeet, wasRun.time60ft, nowRun.time60ft),
            pair(.mile, wasRun.timeFinish, nowRun.timeFinish),
        ]
        return try all.compactMap { $0 }.filter { try $0.kind == .mile || $0.checkedChanged() }
    }

    public static func sameCurve(_ before: CarConfig, _ after: CarConfig, stepRpm: Double) throws -> Bool {
        try require(stepRpm > 0.0, "stepRpm \(stepRpm) must be positive")
        if before.engine.redlineRpm != after.engine.redlineRpm { return false }
        var rpm = after.engine.idleRpm
        while rpm <= after.engine.redlineRpm {
            if abs(Dyno.torqueNm(before, rpm: rpm) - Dyno.torqueNm(after, rpm: rpm)) > 1e-9 { return false }
            rpm += stepRpm
        }
        return true
    }

    private static func pair(_ kind: CompareKind, _ was: Double?, _ now: Double?) -> CompareRow? {
        guard let was, let now else { return nil }
        return CompareRow(kind: kind, was: was, now: now)
    }
}
