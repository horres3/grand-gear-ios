public let limiterBandRpm = 5.0

public enum TunePart: Int {
    case ecu
    case gearbox
    case suspension
}

public enum Loss: Equatable {
    case gas(seconds: Double)
    case downshift(seconds: Double, count: Int)
    case shift(seconds: Double, fromGear: Int, rpm: Double?, limiterS: Double, reachedGear: Bool)
    case auto(seconds: Double, shifts: Int)
    case knock(seconds: Double)
    case part(seconds: Double, part: TunePart, time60From: Double?, time60To: Double?)

    public var seconds: Double {
        switch self {
        case let .gas(s), let .downshift(s, _), let .shift(s, _, _, _, _), let .auto(s, _), let .knock(s), let .part(s, _, _, _): return s
        }
    }
}

public enum Verdict: Int {
    case driving
    case tune
    case clean
}

public struct RunBreakdown: Equatable {
    public let time: Double
    public let reference: Double
    public let ceiling: Double
    public let driving: [Loss]
    public let machine: [Loss]

    public var drivingS: Double { driving.reduce(0.0) { $0 + $1.seconds } }

    public var machineS: Double { machine.reduce(0.0) { $0 + $1.seconds } }

    public func verdict(rivalTime: Double?, cleanBelowS: Double) -> Verdict {
        if let rivalTime, time >= rivalTime { return reference < rivalTime ? .driving : .tune }
        if drivingS < cleanBelowS && machineS < cleanBelowS { return .clean }
        return drivingS >= machineS ? .driving : .tune
    }
}

public struct TuneCeiling: Equatable {
    public let ecu: EcuMaps
    public let transmission: TransmissionSpec
    public let suspension: Suspension

    public static func of(_ car: CarConfig, tune: TuneConfig, gearbox: GearboxConfig, suspension: SuspensionConfig) throws -> TuneCeiling {
        TuneCeiling(
            ecu: try tune.maps(try TuneCheck.bestTune(car, tune)),
            transmission: try GearboxCheck.shareGears(car, share: gearbox.purpleShare),
            suspension: try SuspensionCheck.shareSetup(car, suspension, share: 1.0)
        )
    }
}

public enum EcuClip {
    public static func safe(_ car: CarConfig) throws -> EcuMaps {
        let margin = car.engine.knockMargin
        var fuel: [Double] = []
        var ignition: [Double] = []
        for load in 0..<Ecu.size {
            for rpm in 0..<Ecu.size {
                let rpmFraction = Double(rpm) / Double(Ecu.size - 1)
                let loadFraction = Double(load) / Double(Ecu.size - 1)
                let k = coerce(car.ecu.fuel.cell(load: load, rpm: rpm), EcuSafety.leanMin(load: loadFraction), EcuSafety.richMax)
                fuel.append(k)
                ignition.append(
                    javaMin(
                        car.ecu.ignition.cell(load: load, rpm: rpm),
                        EcuSafety.ignitionMax(rpmFraction: rpmFraction, load: loadFraction, fuel: k, margin: margin)
                    )
                )
            }
        }
        return EcuMaps(fuel: try EcuMap(cells: fuel), ignition: try EcuMap(cells: ignition))
    }
}

private struct PlannedShift {
    let fromGear: Int
    let up: Bool
    let rpm: Double
    let stepsAtRpm: Int
    let automatic: Bool
    let pressRpm: Double
}

public enum RunBreakdowns {
    public static func of(
        _ car: CarConfig,
        distanceM: Double,
        suspension: SuspensionConfig?,
        log: RunLog,
        ceiling: TuneCeiling,
        expectedTime: Double? = nil
    ) throws -> RunBreakdown? {
        let (recorded, recordedPlan, limiterStepsInLastGear) = try record(car, distanceM, suspension, log)
        guard let time = recorded.result().timeFinish else { return nil }
        if let expectedTime, expectedTime.bitPattern != time.bitPattern { return nil }
        var driving: [Loss] = []
        var plan = recordedPlan
        var reference = try drive(car, distanceM, suspension, plan)
        var before = time
        guard var after = reference.result().timeFinish else { return nil }
        driving.append(.gas(seconds: before - after))
        let downshifts = plan.filter { !$0.up }.count
        if downshifts > 0 {
            plan = withoutDownshifts(plan)
            reference = try drive(car, distanceM, suspension, plan)
            before = after
            guard let t = reference.result().timeFinish else { return nil }
            after = t
            driving.append(.downshift(seconds: before - after, count: downshifts))
        }
        let limiter = limiterRpm(car)
        var autoSeconds = 0.0
        var autoShifts = 0
        for gear in 0..<(car.transmission.gearRatios.count - 1) {
            let was = plan.first { $0.fromGear == gear }
            plan = atLamp(plan, gear, car)
            reference = try drive(car, distanceM, suspension, plan)
            before = after
            guard let t = reference.result().timeFinish else { return nil }
            after = t
            let lost = before - after
            if let was {
                if was.automatic {
                    autoSeconds += lost
                    autoShifts += 1
                } else if was.rpm >= limiter && was.stepsAtRpm > 1 {
                    driving.append(.shift(seconds: lost, fromGear: gear, rpm: car.engine.redlineRpm, limiterS: Double(was.stepsAtRpm) * Sim.dt, reachedGear: true))
                } else {
                    driving.append(.shift(seconds: lost, fromGear: gear, rpm: was.pressRpm, limiterS: 0.0, reachedGear: true))
                }
            } else {
                let stuck = gear == recorded.gear ? Double(limiterStepsInLastGear) * Sim.dt : 0.0
                driving.append(.shift(seconds: lost, fromGear: gear, rpm: nil, limiterS: stuck, reachedGear: gear <= recorded.gear))
            }
        }
        if autoShifts > 0 { driving.append(.auto(seconds: autoSeconds, shifts: autoShifts)) }
        var machine: [Loss] = []
        var best = car
        var bestRun = reference
        var bestTime = after
        func tryCar(_ candidate: CarConfig) throws -> Double {
            let run = try drive(candidate, distanceM, suspension, plan)
            guard let t = run.result().timeFinish else { return 0.0 }
            if t >= bestTime { return 0.0 }
            let gain = bestTime - t
            best = candidate
            bestRun = run
            bestTime = t
            return gain
        }
        if recorded.detonation || reference.detonation {
            var safe = best
            safe.ecu = try EcuClip.safe(best)
            machine.append(.knock(seconds: try tryCar(safe)))
        }
        var flashed = best
        flashed.ecu = ceiling.ecu
        machine.append(.part(seconds: try tryCar(flashed), part: .ecu, time60From: nil, time60To: nil))
        var geared = best
        geared.transmission = ceiling.transmission
        machine.append(.part(seconds: try tryCar(geared), part: .gearbox, time60From: nil, time60To: nil))
        if suspension != nil {
            let from = bestRun.result().time60ft
            var sprung = best
            sprung.suspension = ceiling.suspension
            let gain = try tryCar(sprung)
            machine.append(.part(seconds: gain, part: .suspension, time60From: from, time60To: bestRun.result().time60ft))
        }
        return RunBreakdown(time: time, reference: after, ceiling: bestTime, driving: driving, machine: machine)
    }

    private static func record(_ car: CarConfig, _ distanceM: Double, _ suspension: SuspensionConfig?, _ log: RunLog) throws -> (Race, [PlannedShift], Int) {
        let race = try Race(car: car, distanceM: distanceM, input: RaceInput(autoShift: log.size > 0 && log.autoShift(0)), suspension: suspension)
        var plan: [PlannedShift] = []
        var trail: [Double] = []
        let limiter = limiterRpm(car)
        var step = 0
        while step < log.size && !race.finished {
            let gear = race.gear
            let rpm = race.rpm
            trail.append(rpm)
            race.autoShift = log.autoShift(step)
            race.step(throttle: log.throttle(step), shift: log.shift(step))
            if race.gear != gear {
                let trigger = javaMin(rpm, limiter)
                plan.append(
                    PlannedShift(
                        fromGear: gear, up: race.gear > gear, rpm: trigger, stepsAtRpm: stepsAtOrAbove(trail, trigger),
                        automatic: log.shift(step) == 0, pressRpm: rpm
                    )
                )
                trail.removeAll(keepingCapacity: true)
            }
            step += 1
        }
        return (race, plan, stepsAtOrAbove(trail, limiter))
    }

    private static func stepsAtOrAbove(_ trail: [Double], _ rpm: Double) -> Int {
        trail.filter { $0 >= rpm }.count
    }

    private static func drive(_ car: CarConfig, _ distanceM: Double, _ suspension: SuspensionConfig?, _ plan: [PlannedShift]) throws -> Race {
        let race = try Race(car: car, distanceM: distanceM, input: RaceInput(autoShift: false), suspension: suspension)
        var next = 0
        var gear = race.gear
        var stepsAtRpm = 0
        while !race.finished {
            var shift = 0
            var auto = false
            if next < plan.count, plan[next].fromGear == race.gear {
                let planned = plan[next]
                if race.rpm >= planned.rpm { stepsAtRpm += 1 }
                if stepsAtRpm >= planned.stepsAtRpm {
                    if planned.automatic { auto = true } else { shift = planned.up ? 1 : -1 }
                }
            }
            race.autoShift = auto
            race.step(throttle: 1.0, shift: shift)
            if race.gear != gear {
                gear = race.gear
                stepsAtRpm = 0
                next += 1
            }
        }
        return race
    }

    private static func limiterRpm(_ car: CarConfig) -> Double { car.engine.redlineRpm - limiterBandRpm }

    private static func withoutDownshifts(_ plan: [PlannedShift]) -> [PlannedShift] {
        var kept: [PlannedShift] = []
        var top = -1
        for p in plan where p.up && p.fromGear > top {
            kept.append(p)
            top = p.fromGear
        }
        return kept
    }

    private static func atLamp(_ plan: [PlannedShift], _ gear: Int, _ car: CarConfig) -> [PlannedShift] {
        let lamp = PlannedShift(fromGear: gear, up: true, rpm: car.shiftLightRpm, stepsAtRpm: 1, automatic: false, pressRpm: car.shiftLightRpm)
        var out = plan.filter { $0.fromGear != gear }
        let at = out.firstIndex { $0.fromGear > gear } ?? out.count
        out.insert(lamp, at: at)
        return out
    }
}
