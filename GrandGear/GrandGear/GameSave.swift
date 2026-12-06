import Foundation
import GrandGearSim

struct SaveState: Equatable {
    var opSeq: Int
    var economy: EconomySnapshot
}

enum GameSave {
    static let version = 1

    static func encode(_ state: SaveState) throws -> String {
        "{\"version\":\(version),\"opSeq\":\(state.opSeq),\"economy\":\(try EconomySave.toJson(state.economy)),\"cars\":{}}"
    }

    static func decode(_ text: String) throws -> SaveState {
        guard let root = try Json.parse(text).object else { throw SimError("save: the root must be an object") }
        guard let version = root["version"]?.number else { throw SimError("save: version is missing") }
        guard version == Double(GameSave.version) else { throw SimError("save: unknown version \(version)") }
        guard let seq = root["opSeq"]?.number else { throw SimError("save: opSeq is missing") }
        guard seq >= 0, let opSeq = Int(exactly: seq) else { throw SimError("save: bad opSeq") }
        guard let economy = root["economy"]?.object else { throw SimError("save: economy is missing") }
        return SaveState(opSeq: opSeq, economy: try EconomySave.fromMap(economy))
    }
}
