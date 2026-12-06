import Foundation
import GrandGearSim
import XCTest

enum SharedData {
    private static let checkout: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("shared/grand-gear")

    private static let bundled: URL? = Bundle(for: GoldenRacesTests.self).resourceURL
        .map { $0.appendingPathComponent("grand-gear") }
        .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }

    static let root: URL = bundled ?? checkout

    static func text(_ path: String) throws -> String {
        let url = root.appendingPathComponent(path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SimError("\(url.path) is missing: run git submodule update --init")
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    static func car(_ id: String) throws -> CarConfig {
        try CarLoader.fromJson(try text("assets/cars/\(id).json"))
    }

    static func suspension() throws -> SuspensionConfig {
        try SuspensionLoader.fromJson(try text("assets/tune/suspension.json"))
    }
}

func double(_ value: JsonValue?, _ what: String) throws -> Double {
    guard let hex = value?.string, hex.count == 16, let bits = UInt64(hex, radix: 16) else {
        throw SimError("golden: \(what) must be 16 hex digits")
    }
    return Double(bitPattern: bits)
}

func optionalDouble(_ value: JsonValue?, _ what: String) throws -> Double? {
    guard let value, !value.isNull else { return nil }
    return try double(value, what)
}

func ulps(_ a: Double, _ b: Double) -> String {
    if a.isNaN || b.isNaN || a.sign != b.sign { return "different" }
    let x = a.bitPattern
    let y = b.bitPattern
    return "\(x > y ? x - y : y - x) ulp"
}
