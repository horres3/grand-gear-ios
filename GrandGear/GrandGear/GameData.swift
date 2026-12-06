import CoreText
import Foundation
import GrandGearSim
import UIKit

struct GameData {
    static let carId = "kaze_sx2"

    let engineSounds: URL
    let texts: Texts
    let car: CarConfig
    let suspension: SuspensionConfig
    let carArt: CarArt
    let cluster: ClusterArt
    let shiftLights: ShiftLights
    let engineProfile: String

    static func load(bundle: Bundle = .main, preferredLanguages: [String] = Locale.preferredLanguages) throws -> GameData {
        guard let assets = bundle.url(forResource: "assets", withExtension: nil) else {
            throw SimError("the assets folder is missing from the app bundle")
        }
        func text(_ path: String) throws -> String {
            let url = assets.appendingPathComponent(path)
            guard let data = FileManager.default.contents(atPath: url.path), let string = String(data: data, encoding: .utf8) else {
                throw SimError("assets/\(path) is missing or is not UTF-8 text")
            }
            return string
        }
        for font in ["Play-Regular", "Play-Bold"] {
            let url = assets.appendingPathComponent("fonts/\(font).ttf")
            guard FileManager.default.fileExists(atPath: url.path) else { throw SimError("assets/fonts/\(font).ttf is missing") }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            guard UIFont(name: font, size: 1) != nil else { throw SimError("assets/fonts/\(font).ttf is not a usable font") }
        }
        let language = Texts.language(preferred: preferredLanguages)
        let english = Texts.parse(try text("i18n/strings.properties"))
        let table = language == "en" ? english : Texts.parse(try text("i18n/strings_\(language).properties"))
        let carJson = try text("cars/\(carId).json")
        return GameData(
            engineSounds: bundle.bundleURL.appendingPathComponent("engine-sounds"),
            texts: Texts(language: language, table: table, fallback: english),
            car: try CarLoader.fromJson(carJson),
            suspension: try SuspensionLoader.fromJson(try text("tune/suspension.json")),
            carArt: try CarArt(json: try text("cars/art/\(carId).json")),
            cluster: try ClusterArt(json: try text("race/cluster.json")),
            shiftLights: try ShiftLights(json: try text("race/shiftlights.json")),
            engineProfile: try engineProfile(carJson: carJson)
        )
    }

    static func engineProfile(carJson: String) throws -> String {
        guard let layout = try Json.parse(carJson).object?["engine"]?.object?["layout"]?.string else {
            throw SimError("car: engine.layout is missing")
        }
        switch layout {
        case "I4": return "four"
        case "I6", "V6": return "six"
        case "V8": return "v8"
        default: throw SimError("car: no engine sound for layout \(layout)")
        }
    }
}
