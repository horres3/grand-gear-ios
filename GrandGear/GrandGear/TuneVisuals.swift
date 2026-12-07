import Foundation
import GrandGearSim

enum AfrZone: Int {
    case lean
    case normal
    case rich
}

enum TuneVisuals {
    static let shakeMax = 4.0
    static let shakeFallS = 0.3
    static let factoryAdvanceDeg = 12.0
    private static let shakeRisePerS = 40.0
    private static let flameSpan = 0.3
    private static let sparkSpan = 0.04

    private static func wrap(_ value: Double) -> Double {
        (value.truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0)
    }

    static func pistonPos(_ phase: Double) -> Double { 0.5 - 0.5 * cos(2 * Double.pi * phase) }

    static func sparkPhase(_ advanceDeg: Double) -> Double { 1.0 - (factoryAdvanceDeg + advanceDeg) / 360.0 }

    static func flame(_ phase: Double, _ advanceDeg: Double) -> Double {
        let d = wrap(phase - sparkPhase(advanceDeg))
        return d < flameSpan ? d / flameSpan : 0.0
    }

    static func sparkOn(_ phase: Double, _ advanceDeg: Double) -> Bool {
        wrap(phase - sparkPhase(advanceDeg)) < sparkSpan
    }

    static func shockRing(_ t: Double, _ k: Int, _ rings: Int) -> Double { wrap(t * 1.8 + Double(k) / Double(rings)) }

    static func afrZone(_ afr: Double, leanAbove: Double, richBelow: Double) -> AfrZone {
        afr > leanAbove ? .lean : afr < richBelow ? .rich : .normal
    }

    static func countUp(_ t: Double, _ duration: Double, _ target: Double) -> Double {
        let inv = 1.0 - Swift.min(Swift.max(t / duration, 0.0), 1.0)
        return target * (1.0 - inv * inv * inv)
    }

    static func stars(_ rating: TuneRating) -> Int { rating.rawValue + 1 }

    static func shakeTarget(knocking: Bool, severity: Double) -> Double {
        knocking ? shakeMax * (0.35 + 0.65 * Swift.min(Swift.max(severity, 0.0), 1.0)) : 0.0
    }

    static func shakeStep(_ current: Double, _ target: Double, _ dt: Double) -> Double {
        target > current ? Swift.min(target, current + shakeRisePerS * dt) : Swift.max(target, current - shakeMax / shakeFallS * dt)
    }
}
