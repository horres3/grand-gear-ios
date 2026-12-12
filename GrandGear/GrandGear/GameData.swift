import CoreText
import Foundation
import GrandGearSim
import UIKit

struct CarEntry {
    let config: CarConfig
    let art: CarArt
    let engineProfile: String
    let turbo: Bool
    let peakTorqueNm: Double
    let shape: EngineShape
}

struct GameData {
    static let carIds = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]

    let engineSounds: URL
    let texts: Texts
    let cars: [CarEntry]
    var carIndex = 0
    let suspension: SuspensionConfig
    let cluster: ClusterArt
    let cockpit: CockpitArt
    let rears: [String: RearArt]
    let shiftLights: ShiftLights
    let economy: EconomyConfig
    let tune: TuneConfig
    let flashBar: FlashBarConfig
    let rig: SuspensionRigConfig
    let gearbox: GearboxConfig
    let campaign: CampaignConfig
    let look: CampaignLook
    let carTop: [ArtLayer]
    let rivals: CampaignRivals
    let works: EngineWorksConfig
    let balance: BalanceConfig
    let infobook: [InfobookPageSpec]
    let achievements: AchievementConfig
    let hub: HubConfig
    let van: CarArt
    private(set) var engines: [String: CarConfig] = [:]
    private(set) var flashed: [String: EcuMaps] = [:]
    var flashShare: [String: Double] = [:]
    private(set) var tuned: [String: Suspension] = [:]
    private(set) var gears: [String: TransmissionSpec] = [:]
    var gearShare: [String: Double] = [:]
    private var lit: [String: CarConfig] = [:]

    var factoryCar: CarConfig { cars[carIndex].config }

    var car: CarConfig { built(carIndex) }

    func built(_ index: Int) -> CarConfig {
        lit[cars[index].config.id] ?? composed(index)
    }

    private func composed(_ index: Int) -> CarConfig {
        var car = engines[cars[index].config.id] ?? cars[index].config
        if let maps = flashed[car.id] { car.ecu = maps }
        if let suspension = tuned[car.id] { car.suspension = suspension }
        if let transmission = gears[car.id] { car.transmission = transmission }
        return car
    }

    private mutating func relight(_ carId: String) throws {
        guard let index = cars.firstIndex(where: { $0.config.id == carId }) else { throw SimError("no car \(carId)") }
        lit[carId] = try ShiftSearch.lit(composed(index), suspension: suspension)
    }

    mutating func fitEngine(_ carId: String, engine: CarConfig?, ecu: EcuMaps) throws {
        var next = self
        next.engines[carId] = engine
        next.flashed[carId] = ecu
        try next.relight(carId)
        self = next
    }

    mutating func flashMaps(_ carId: String, _ maps: EcuMaps) throws {
        var next = self
        next.flashed[carId] = maps
        try next.relight(carId)
        self = next
    }

    mutating func setSuspension(_ carId: String, _ suspension: Suspension) throws {
        var next = self
        next.tuned[carId] = suspension
        try next.relight(carId)
        self = next
    }

    mutating func setGears(_ carId: String, _ transmission: TransmissionSpec) throws {
        var next = self
        next.gears[carId] = transmission
        try next.relight(carId)
        self = next
    }

    var aspirated: Set<String> { Set(cars.map(\.config).filter(\.aspirated).map(\.id)) }

    var carArt: CarArt { cars[carIndex].art }

    func progress(_ owns: (String) -> Bool) -> [CarProgress] {
        cars.indices.map { i in
            let car = built(i)
            return CarProgress(
                carId: car.id, owned: owns(car.id), ecuPercent: ShareBands.percent(flashShare[car.id] ?? 0), gearPercent: ShareBands.percent(gearShare[car.id] ?? 0),
                suspensionPercent: ShareBands.percent(Swift.min(Swift.max(SuspensionModel.share(car, suspension), 0), 1))
            )
        }
    }

    func carSaves() -> [String: CarSave] {
        Dictionary(uniqueKeysWithValues: cars.indices.map { i in
            let car = built(i)
            let s = car.suspension
            return (
                car.id,
                CarSave(
                    flashShare: flashShare[car.id] ?? 0, fuel: car.ecu.fuel.cells, ignition: car.ecu.ignition.cells,
                    suspension: [s.stiffnessNPerM, s.dampingNsPerM, s.clearanceM], gearShare: gearShare[car.id] ?? 0
                )
            )
        })
    }

    mutating func restore(_ saves: [String: CarSave], _ shop: Workshop) throws {
        var next = self
        next.engines = [:]
        next.lit = [:]
        for entry in cars {
            let setup = try shop.setup(entry.config.id)
            let car = setup.factory ? entry.config : try EngineBuild.car(entry.config, works, setup)
            if !setup.factory { next.engines[car.id] = car }
            guard let save = saves[car.id] else { continue }
            let suspension = try Suspension(stiffnessNPerM: save.suspension[0], dampingNsPerM: save.suspension[1], clearanceM: save.suspension[2])
            try self.suspension.check(suspension)
            next.gears[car.id] = try GearboxCheck.shareGears(car, share: save.gearShare)
            next.flashed[car.id] = EcuMaps(fuel: try EcuMap(cells: save.fuel), ignition: try EcuMap(cells: save.ignition))
            next.tuned[car.id] = suspension
            next.flashShare[car.id] = save.flashShare
            next.gearShare[car.id] = save.gearShare
        }
        for entry in cars { try next.relight(entry.config.id) }
        self = next
    }

    var engineProfile: String { cars[carIndex].engineProfile }

    var turbo: Bool { cars[carIndex].turbo }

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
        let cars = try carIds.map { id -> CarEntry in
            let carJson = try text("cars/\(id).json")
            let config = try CarLoader.fromJson(carJson)
            return CarEntry(
                config: config,
                art: try CarArt(json: try text("cars/art/\(id).json")),
                engineProfile: try engineProfile(carJson: carJson),
                turbo: try turbo(carJson: carJson),
                peakTorqueNm: Dyno.peakTorque(config).value,
                shape: try EngineShape.fromCarJson(carJson)
            )
        }
        let economy = try EconomyLoader.fromJson(try text("economy/economy.json"), try text("economy/parts.json"))
        guard economy.daily.count == Days.streak else { throw SimError("the daily table must hold \(Days.streak) days") }
        let campaignText = try text("campaign/campaign.json")
        let campaign = try CampaignLoader.fromJson(campaignText)
        let works = try EngineWorksLoader.fromJson(try text("tune/engineworks.json"))
        for car in cars { try works.check(car.config) }
        guard works.nodes.contains(where: { EngineSpot.of($0.id) != nil }) else { throw SimError("engine works: no node of the engine cutaway") }
        let aspirated = Set(cars.map(\.config).filter(\.aspirated).map(\.id))
        try Workshop(works, aspirated: aspirated).check(economy)
        try campaign.check(cars: Set(carIds), works: works, aspirated: aspirated)
        guard let topRoot = try Json.parse(try text("campaign/car-top.json")).object else { throw SimError("car top: the root must be an object") }
        let look = try CampaignLooks.parse(campaignText).only(campaign)
        let tune = try TuneLoader.fromJson(try text("tune/stage1.json"))
        let suspension = try SuspensionLoader.fromJson(try text("tune/suspension.json"))
        guard let excellent = tune.ratingBounds.last else { throw SimError("tune: rating bounds are missing") }
        let achievements = try AchievementLoader.fromJson(try text("achievements/achievements.json"), masterShare: excellent)
        let unknownKings = achievements.kings.keys.filter { id in !campaign.races.contains { $0.id == id } }.sorted()
        guard unknownKings.isEmpty else { throw SimError("achievements name unknown campaign races: \(unknownKings)") }
        let unknownCars = achievements.records.map(\.carId).filter { !carIds.contains($0) }
        guard unknownCars.isEmpty else { throw SimError("achievement records name unknown cars: \(unknownCars)") }
        return GameData(
            engineSounds: bundle.bundleURL.appendingPathComponent("engine-sounds"),
            texts: Texts(language: language, table: table, fallback: english),
            cars: cars,
            suspension: suspension,
            cluster: try ClusterArt(json: try text("race/cluster.json")),
            cockpit: try CockpitArt(json: try text("race/cockpit.json")),
            rears: Dictionary(uniqueKeysWithValues: try carIds.map { ($0, try RearArts.parse(try text("\(RearArts.dir)/\($0).json"))) }),
            shiftLights: try ShiftLights(json: try text("race/shiftlights.json")),
            economy: economy,
            tune: tune,
            flashBar: try FlashBarLoader.fromJson(try text("tune/flashbar.json")),
            rig: try SuspensionRigLoader.fromJson(try text("tune/suspensionrig.json")),
            gearbox: try GearboxLoader.fromJson(try text("tune/gearbox.json")),
            campaign: campaign,
            look: look,
            carTop: try Art.layers(topRoot["layers"], "car top: layers"),
            rivals: try CampaignRivals(
                races: campaign.races, cars: Dictionary(uniqueKeysWithValues: cars.map { ($0.config.id, $0) }), look: look, tune: tune, suspension: suspension, works: works
            ),
            works: works,
            balance: try BalanceLoader.fromJson(try text("tune/balance.json")),
            infobook: try InfobookLoader.parse(try text("infobook/pages.json")),
            achievements: achievements,
            hub: try HubLoader.fromJson(try text("hub/hub.json")),
            van: try CarArt(json: try text("hub/van.json"))
        )
    }

    static func turbo(carJson: String) throws -> Bool {
        guard let aspiration = try Json.parse(carJson).object?["engine"]?.object?["aspiration"]?.string else {
            throw SimError("car: engine.aspiration is missing")
        }
        return aspiration != "na"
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
