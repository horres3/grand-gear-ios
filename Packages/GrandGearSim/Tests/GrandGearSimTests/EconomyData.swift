import GrandGearSim
import XCTest

enum EconomyData {
    static let dayMs: Int64 = 86_400_000
    static let hourMs: Int64 = 3_600_000
    static let nowMs: Int64 = 1_794_000_000_000
    static let today: Int64 = nowMs / dayMs

    static func economyText() throws -> String {
        try SharedData.text("assets/economy/economy.json")
    }

    static func partsText() throws -> String {
        try SharedData.text("assets/economy/parts.json")
    }

    static func config() throws -> EconomyConfig {
        try EconomyLoader.fromJson(try economyText(), try partsText())
    }

    static func saved(_ text: String) throws -> EconomySnapshot {
        try EconomySave.fromMap(try Json.parse(text).object ?? [:])
    }

    static func resaved(_ economy: Economy) throws -> EconomySnapshot {
        try saved(try EconomySave.toJson(economy.snapshot()))
    }

    static func claim(_ economy: Economy, _ opId: String, _ day: Int64) -> DailyResult {
        economy.claimDaily(opId, day, day * dayMs)
    }
}
