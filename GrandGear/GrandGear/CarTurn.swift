import Foundation

enum CarTurn {
    static let puffs = 9
    private static let brakeEnd: Float = 0.34
    private static let swingEnd: Float = 0.66
    private static let diveDeg: Float = 3.2
    private static let squatDeg: Float = 2.6
    private static let hop: Float = 5
    private static let smokeStart: Float = 0.1
    private static let smokeStagger: Float = 0.025
    private static let smokeSpan: Float = 0.68
    private static let smokeAlpha: Float = 0.8
    private static let puffSpread: Float = 230
    private static let puffDrift: Float = 26
    private static let puffRise: Float = 30

    private static func clamp(_ v: Float, _ lo: Float, _ hi: Float) -> Float { Swift.min(Swift.max(v, lo), hi) }

    static func progress(_ turn: Float, _ target: Float) -> Float { 1 - clamp((1 - turn * target) / 2, 0, 1) }

    static func nextTarget(_ turn: Float, _ target: Float, _ wanted: Float) -> Float { turn == target ? wanted : target }

    private static func swing(_ u: Float) -> Float { clamp((u - brakeEnd) / (swingEnd - brakeEnd), 0, 1) }

    static func facing(_ u: Float, _ target: Float) -> Float { -target * cos(Float.pi * swing(u)) }

    static func pitch(_ u: Float) -> Float {
        if u < brakeEnd { return -diveDeg * sin(Float.pi * u / brakeEnd) }
        if u > swingEnd {
            let left = (1 - u) / (1 - swingEnd)
            return squatDeg * sin(Float.pi * left) * left
        }
        return 0
    }

    static func lift(_ u: Float) -> Float { Swift.max(hop * sin(Float.pi * swing(u)), 0) }

    private static func noise(_ i: Int, _ salt: Int) -> Float {
        let v = sin(Float(i) * 12.9898 + Float(salt) * 78.233) * 43758.547
        return v - v.rounded(.down)
    }

    private static func age(_ i: Int, _ u: Float) -> Float { clamp((u - smokeStart - smokeStagger * Float((i * 5) % puffs)) / smokeSpan, 0, 1) }

    static func puffAlpha(_ i: Int, _ u: Float) -> Float {
        let a = age(i, u)
        return a <= 0 || a >= 1 ? 0 : smokeAlpha * sin(Float.pi * a) * (0.7 + 0.3 * noise(i, 3))
    }

    static func puffX(_ i: Int, _ u: Float, _ target: Float) -> Float {
        (Float(i) / (Float(puffs) - 1) - 0.5) * puffSpread + target * puffDrift * age(i, u) * (0.4 + noise(i, 1))
    }

    static func puffY(_ i: Int, _ u: Float) -> Float { 12 + 44 * noise(i, 2) + puffRise * age(i, u) * (0.5 + 0.5 * noise(i, 4)) }

    static func puffRadius(_ i: Int, _ u: Float) -> Float { (20 + 14 * noise(i, 5)) * (0.45 + 1.25 * age(i, u)) }
}
