import GrandGearSim

enum InfoPage: String, CaseIterable {
    case start
    case shifting
    case ecu
    case gearbox
    case suspension
    case parts
    case campaign
    case breakdown
}

enum InfoFigure: String, CaseIterable {
    case splits
    case lamps
    case flashBar = "flash_bar"
    case gearboxScale = "gearbox_scale"
    case suspension
    case tiers
    case campaign
    case verdicts
}

struct InfobookPageSpec {
    static let maxLines = 4

    let page: InfoPage
    let figure: InfoFigure
    let nameKey: String
    let leadKey: String
    let lineKeys: [String]
}

enum InfobookLoader {
    static func parse(_ text: String) throws -> [InfobookPageSpec] {
        guard let root = try Json.parse(text).object else { throw SimError("infobook: the root must be an object") }
        guard let items = root["pages"]?.array else { throw SimError("infobook: pages is missing") }
        let specs = try items.map { item -> InfobookPageSpec in
            guard let p = item.object else { throw SimError("infobook: a page must be an object") }
            func text(_ name: String) throws -> String {
                guard let value = p[name]?.string else { throw SimError("infobook: \(name) is missing") }
                return value
            }
            let id = try text("id")
            guard let list = p["lines"]?.array else { throw SimError("infobook \(id): lines is missing") }
            let lines = try list.map { line -> String in
                guard let key = line.string else { throw SimError("infobook \(id): a line must be a text key") }
                return key
            }
            guard (1...InfobookPageSpec.maxLines).contains(lines.count) else {
                throw SimError("infobook \(id): a page holds 1 to \(InfobookPageSpec.maxLines) lines")
            }
            guard let page = InfoPage(rawValue: id) else { throw SimError("infobook: unknown page \(id)") }
            guard let figure = InfoFigure(rawValue: try text("figure")) else { throw SimError("infobook \(id): unknown figure") }
            return InfobookPageSpec(page: page, figure: figure, nameKey: try text("name"), leadKey: try text("lead"), lineKeys: lines)
        }
        guard Set(specs.map(\.page)) == Set(InfoPage.allCases), specs.count == InfoPage.allCases.count else {
            throw SimError("infobook: every page exactly once")
        }
        return specs
    }
}

struct ShiftLamps: Equatable {
    let rpm: [Int]
    let limiter: Int
    let auto: Int
}

enum InfobookFacts {
    private static let lampRoundRpm = 50.0

    static func lamps(_ car: CarConfig, _ lights: ShiftLights) -> ShiftLamps {
        let redline = car.engine.redlineRpm
        let light = car.shiftLightRpm
        let below = lights.stepsBelow.map { javaRound((light - $0 * redline) / lampRoundRpm) * Int(lampRoundRpm) }
        return ShiftLamps(rpm: below + [javaRound(light)], limiter: javaRound(redline), auto: javaRound(car.autoShiftRpm))
    }

    static func byLamps(_ car: CarConfig, _ distanceM: Double, _ suspension: SuspensionConfig?) throws -> RaceResult {
        try drive(car, distanceM, suspension, auto: false)
    }

    static func automatic(_ car: CarConfig, _ distanceM: Double, _ suspension: SuspensionConfig?) throws -> RaceResult {
        try drive(car, distanceM, suspension, auto: true)
    }

    static func sixtyFeet(_ car: CarConfig, _ suspension: SuspensionConfig?) throws -> Double? {
        try drive(car, Sim.feet60M, suspension, auto: false).timeFinish
    }

    private static func drive(_ car: CarConfig, _ distanceM: Double, _ suspension: SuspensionConfig?, auto: Bool) throws -> RaceResult {
        let race = try Race(car: car, distanceM: distanceM, input: RaceInput(autoShift: auto), suspension: suspension)
        while !race.finished {
            let up = !auto && !race.shifting && race.gear < race.gearCount - 1 && race.rpm >= car.shiftLightRpm
            race.step(throttle: 1.0, shift: up ? 1 : 0)
        }
        return race.result()
    }

    static func pageOf(_ loss: Loss?) -> InfoPage {
        switch loss {
        case nil: return .breakdown
        case .knock?: return .ecu
        case let .part(_, part, _, _)?:
            switch part {
            case .ecu: return .ecu
            case .gearbox: return .gearbox
            case .suspension: return .suspension
            }
        case .gas?: return .start
        default: return .shifting
        }
    }
}
