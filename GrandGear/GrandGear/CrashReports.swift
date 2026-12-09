protocol CrashReports: AnyObject {
    func setEnabled(_ enabled: Bool)
    func key(_ name: String, _ value: String)
    func nonFatal(_ message: String)
}

final class NoCrashReports: CrashReports {
    func setEnabled(_ enabled: Bool) {}
    func key(_ name: String, _ value: String) {}
    func nonFatal(_ message: String) {}
}

enum ReportKeys {
    static let screen = "screen"
    static let car = "car"
    static let distance = "distance_m"
    static let view = "view"
    static let campaignRace = "campaign_race"
}
