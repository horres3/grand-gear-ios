import Foundation
import GrandGearSim

enum Units {
    static let msToKmh = 3.6
    static let msToMph = 2.2369362920544
}

enum Gauges {
    private static let minTachRpm = 8000
    private static let rpmStep = 1000.0
    private static let minSpeedKmh = 240
    private static let labelStepKmh = 40
    private static let roomyMaxKmh = 360
    private static let sparseLabelStepKmh = 80

    static func angle(value: Double, max: Double, zeroDeg: Double, sweepDeg: Double) -> Double {
        zeroDeg - sweepDeg * Swift.min(1, Swift.max(0, value / max))
    }

    static func tachMaxRpm(redlineRpm: Double) -> Int {
        Swift.max(minTachRpm, (Int((redlineRpm / rpmStep).rounded(.down)) + 1) * Int(rpmStep))
    }

    static func topSpeedKmh(_ car: CarConfig) -> Double {
        let top = car.transmission.gearRatios[car.transmission.gearRatios.count - 1] * car.transmission.finalDrive
        return car.engine.redlineRpm * 2 * Double.pi / 60.0 * car.body.wheelRadiusM / top * Units.msToKmh
    }

    private static func above(_ value: Double, _ step: Int) -> Int {
        (Int((value / Double(step)).rounded(.down)) + 1) * step
    }

    static func speedMaxKmh(topSpeedKmh: Double) -> Int {
        let roomy = above(topSpeedKmh, labelStepKmh)
        if roomy <= minSpeedKmh { return minSpeedKmh }
        if roomy <= roomyMaxKmh { return roomy }
        return above(topSpeedKmh, sparseLabelStepKmh)
    }

    static func speedLabelStepKmh(maxKmh: Int) -> Int {
        maxKmh <= roomyMaxKmh ? labelStepKmh : sparseLabelStepKmh
    }
}

struct ShiftLights {
    static let lamps = 3
    let stepsBelow: [Double]
    let blinkAbove: Double
    let blinkHz: Double

    init(json text: String) throws {
        guard let root = try Json.parse(text).object else { throw SimError("shift lights: the root must be an object") }
        guard let list = root["stepsBelow"]?.array else { throw SimError("shift lights: stepsBelow is missing") }
        let steps = try list.map { item -> Double in
            guard let step = item.number else { throw SimError("shift lights: stepsBelow must hold numbers") }
            return step
        }
        guard steps.count == ShiftLights.lamps - 1 else {
            throw SimError("shift lights: there must be \(ShiftLights.lamps - 1) steps below the shift light")
        }
        guard zip(steps, steps.dropFirst()).allSatisfy({ $0 > $1 }), steps[steps.count - 1] > 0, steps[0] < 0.5 else {
            throw SimError("shift lights: steps must fall towards the shift light")
        }
        guard let above = root["blinkAbove"]?.number, above > 0, above < 0.5 else { throw SimError("shift lights: blinkAbove is missing or out of range") }
        guard let hz = root["blinkHz"]?.number, hz > 0 else { throw SimError("shift lights: blinkHz is missing or not positive") }
        stepsBelow = steps
        blinkAbove = above
        blinkHz = hz
    }

    func steady(car: CarConfig, rpm: Double) -> Bool {
        rpm >= car.shiftLightRpm && rpm < Swift.min(car.shiftLightRpm + blinkAbove * car.engine.redlineRpm, car.engine.redlineRpm)
    }

    func shown(car: CarConfig, rpm: Double, seconds: Double) -> Int {
        let redline = car.engine.redlineRpm
        let light = car.shiftLightRpm
        let blinkFrom = Swift.min(light + blinkAbove * redline, redline)
        if rpm >= blinkFrom { return Int(seconds * blinkHz * 2) % 2 == 0 ? ShiftLights.lamps : 0 }
        if rpm >= light { return ShiftLights.lamps }
        return stepsBelow.filter { rpm >= light - $0 * redline }.count
    }
}

enum CarSquat {
    static let pivot = 0.5
    private static let degPerMs2 = 0.8
    private static let maxSquatDeg = 5.0
    private static let maxDiveDeg = 3.0
    private static let followPerS = 9.0
    private static let maxAccelMs2 = 40.0

    static func pitch(accelMs2: Double) -> Double {
        Swift.min(maxSquatDeg, Swift.max(-maxDiveDeg, accelMs2 * degPerMs2))
    }

    static func accel(speedBefore: Double, speedNow: Double, simSeconds: Double) -> Double {
        simSeconds <= 0 ? 0 : Swift.min(maxAccelMs2, Swift.max(-maxAccelMs2, (speedNow - speedBefore) / simSeconds))
    }

    static func follow(shown: Double, accel: Double, delta: Double) -> Double {
        delta <= 0 ? shown : shown + (accel - shown) * Swift.min(1, followPerS * delta)
    }
}

struct EngineMix {
    static let bands = 3
    private static let midBand = 1.9
    private static let highBand = 3.2
    private static let redlinePitch = 1.85
    private static let minPitch = 0.5
    private static let maxPitch = 2.0

    let natives: [Double]
    private(set) var weights = [Double](repeating: 0, count: EngineMix.bands)
    private(set) var pitches = [Double](repeating: 1, count: EngineMix.bands)

    init(redlineRpm: Double) {
        let low = redlineRpm / (EngineMix.highBand * EngineMix.redlinePitch)
        natives = [low, low * EngineMix.midBand, low * EngineMix.highBand]
    }

    mutating func at(rpm: Double) {
        for i in 0..<EngineMix.bands {
            weights[i] = 0
            pitches[i] = Swift.min(EngineMix.maxPitch, Swift.max(EngineMix.minPitch, rpm / natives[i]))
        }
        if rpm <= natives[0] {
            weights[0] = 1
        } else if rpm >= natives[EngineMix.bands - 1] {
            weights[EngineMix.bands - 1] = 1
        } else {
            let i = rpm < natives[1] ? 0 : 1
            let t = log(rpm / natives[i]) / log(natives[i + 1] / natives[i])
            weights[i] = cos(t * Double.pi / 2)
            weights[i + 1] = sin(t * Double.pi / 2)
        }
    }
}

enum EngineRpm {
    private static let settleS = 0.8

    static func settle(shown: Double, idleRpm: Double, delta: Double) -> Double {
        shown + (idleRpm - shown) * Swift.min(1, delta / settleS)
    }
}
