import Foundation
import GrandGearSim

struct SaveState: Equatable {
    var opSeq: Int
    var economy: EconomySnapshot
    var cars: [String: CarSave] = [:]
    var campaign: CampaignSnapshot? = nil
    var onboarding: Onboarding? = nil
    var achievements: AchievementState? = nil
    var workshop: WorkshopSnapshot? = nil
}

enum GameSave {
    static let version = 1

    static func encode(_ state: SaveState) throws -> String {
        let campaign = try state.campaign.map { ",\"campaign\":\(try CampaignSave.toJson($0))" } ?? ""
        let onboarding = state.onboarding.map { ",\"onboarding\":\(OnboardingSave.toJson($0))" } ?? ""
        let achievements = state.achievements.flatMap { $0.isEmpty ? nil : ",\"achievements\":\(AchievementSave.toJson($0))" } ?? ""
        let workshop = try state.workshop.flatMap { $0 == WorkshopSnapshot() ? nil : ",\"workshop\":\(try WorkshopSave.toJson($0))" } ?? ""
        return "{\"version\":\(version),\"opSeq\":\(state.opSeq),\"economy\":\(try EconomySave.toJson(state.economy)),\"cars\":\(try CarSaves.toJson(state.cars))\(campaign)\(onboarding)\(achievements)\(workshop)}"
    }

    static func decode(_ text: String) throws -> SaveState {
        guard let root = try Json.parse(text).object else { throw SimError("save: the root must be an object") }
        guard let version = root["version"]?.number else { throw SimError("save: version is missing") }
        guard version == Double(GameSave.version) else { throw SimError("save: unknown version \(version)") }
        guard let seq = root["opSeq"]?.number else { throw SimError("save: opSeq is missing") }
        guard seq >= 0, let opSeq = Int(exactly: seq) else { throw SimError("save: bad opSeq") }
        guard let economy = root["economy"]?.object else { throw SimError("save: economy is missing") }
        guard let cars = root["cars"]?.object else { throw SimError("save: cars is missing") }
        let campaign = try root["campaign"].flatMap { value -> CampaignSnapshot? in
            if case .null = value { return nil }
            guard let map = value.object else { throw SimError("save: campaign must be an object") }
            return try CampaignSave.fromMap(map)
        }
        let onboarding = try root["onboarding"].flatMap { value -> Onboarding? in
            if case .null = value { return nil }
            guard let map = value.object else { throw SimError("save: onboarding must be an object") }
            return try OnboardingSave.fromMap(map)
        }
        let achievements = try root["achievements"].flatMap { value -> AchievementState? in
            if case .null = value { return nil }
            guard let map = value.object else { throw SimError("save: achievements must be an object") }
            return try AchievementSave.fromMap(map)
        }
        let workshop = try root["workshop"].flatMap { value -> WorkshopSnapshot? in
            if case .null = value { return nil }
            guard let map = value.object else { throw SimError("save: workshop must be an object") }
            return try WorkshopSave.fromMap(map)
        }
        return SaveState(
            opSeq: opSeq, economy: try EconomySave.fromMap(economy), cars: try CarSaves.fromMap(cars), campaign: campaign, onboarding: onboarding,
            achievements: achievements.flatMap { $0.isEmpty ? nil : $0 },
            workshop: workshop == WorkshopSnapshot() ? nil : workshop
        )
    }
}
