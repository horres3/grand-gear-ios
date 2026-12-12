import Foundation

enum MoonPhase {
    static let synodicDays = 29.530588853
    static let referenceNewMoonMs: Int64 = 947_182_440_000
    private static let dayMs = 86_400_000.0

    static func ageDays(_ utcMs: Int64) -> Double {
        let d = (Double(utcMs - referenceNewMoonMs) / dayMs).truncatingRemainder(dividingBy: synodicDays)
        return d < 0 ? d + synodicDays : d
    }

    static func illumination(_ utcMs: Int64) -> Double { (1 - cos(2 * Double.pi * ageDays(utcMs) / synodicDays)) / 2 }

    static func waxing(_ utcMs: Int64) -> Bool { ageDays(utcMs) < synodicDays / 2 }

    static func litOnRight(_ utcMs: Int64, northern: Bool) -> Bool { waxing(utcMs) == northern }
}
