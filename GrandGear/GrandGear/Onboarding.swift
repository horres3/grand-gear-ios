import GrandGearSim

enum PrologueStep: String, CaseIterable {
    case keys, race, plan, buy, flash, dyno, rematch, done
}

enum OnboardingMark: String, CaseIterable {
    case docksScene = "docks_scene"
    case gearGift = "gear_gift"
    case gearboxLesson = "gearbox_lesson"
    case docksWin = "docks_win"
    case ringScene = "ring_scene"
    case rigLesson = "rig_lesson"
    case ringWin = "ring_win"
    case bossScene = "boss_scene"
    case finalScene = "final_scene"
    case boxLine = "box_line"
    case stockLine = "stock_line"
    case mergeLine = "merge_line"
    case heatLine = "heat_line"
    case engineOrderLine = "engine_order_line"
    case engineStripLine = "engine_strip_line"
    case engineLesson = "engine_lesson"
    case engineFitLine = "engine_fit_line"
    case engineRedLine = "engine_red_line"
    case engineShortLine = "engine_short_line"
    case engineScene = "engine_scene"
    case beginSent = "begin_sent"
    case portScene = "port_scene"
    case portWin = "port_win"
    case airfieldScene = "airfield_scene"
    case airfieldWin = "airfield_win"
    case saltScene = "salt_scene"
    case saltWin = "salt_win"
    case clubLine = "club_line"

    var story: Bool { [.portScene, .portWin, .airfieldScene, .airfieldWin, .saltScene, .saltWin, .clubLine].contains(self) }
}

struct Onboarding: Equatable {
    static let start = Onboarding(step: .keys)
    static let veteran = Onboarding(step: .done, marks: Set(OnboardingMark.allCases.filter { !$0.story }))
    static let told = Onboarding(step: .done)

    var step: PrologueStep
    var marks: Set<OnboardingMark> = []

    var inPrologue: Bool { step != .done }

    func seen(_ mark: OnboardingMark) -> Bool { marks.contains(mark) }

    func mark(_ mark: OnboardingMark) -> Onboarding {
        var out = self
        out.marks.insert(mark)
        return out
    }
}

enum OnboardingSave {
    static func toJson(_ state: Onboarding) -> String {
        let marks = OnboardingMark.allCases.filter { state.marks.contains($0) }.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
        return "{\"step\":\"\(state.step.rawValue)\",\"marks\":[\(marks)]}"
    }

    static func fromMap(_ map: [String: JsonValue]) throws -> Onboarding {
        guard let step = map["step"]?.string else { throw SimError("save: onboarding step must be text") }
        guard let list = map["marks"]?.array else { throw SimError("save: onboarding marks must be a list") }
        let marks = try list.map { value -> String in
            guard let text = value.string else { throw SimError("save: onboarding marks must be text") }
            return text
        }
        return Onboarding(step: PrologueStep(rawValue: step) ?? .done, marks: Set(marks.compactMap { OnboardingMark(rawValue: $0) }))
    }
}

enum CoachSpeaker {
    case ray, yardKing, docksKing, ringKing, cityBoss, portBoss, airfieldBoss, saltBoss

    var raceId: String? {
        switch self {
        case .ray: return nil
        case .yardKing: return "yard"
        case .docksKing: return "docks"
        case .ringKing: return "ring"
        case .cityBoss: return "boss"
        case .portBoss: return "port_boss"
        case .airfieldBoss: return "airfield_boss"
        case .saltBoss: return "salt_boss"
        }
    }
}

struct CoachSay: Equatable {
    let speaker: CoachSpeaker
    let line: String

    init(_ speaker: CoachSpeaker, _ line: String) {
        self.speaker = speaker
        self.line = line
    }

    var key: String { "grand_gear_coach_\(line)" }
}

enum CoachScene: CaseIterable {
    case chapter1, docksWin, chapter2, ringWin, chapter3, finale, heat, club, clubLostDyno, clubLostKing
    case port, portWin, airfield, airfieldWin, salt, saltWin

    var lines: [CoachSay] {
        switch self {
        case .chapter1: return [CoachSay(.docksKing, "chapter1_king"), CoachSay(.ray, "chapter1_ray")]
        case .docksWin: return [CoachSay(.ray, "docks_won")]
        case .chapter2: return [CoachSay(.ringKing, "chapter2_king"), CoachSay(.ray, "chapter2_ray")]
        case .ringWin: return [CoachSay(.ray, "ring_won")]
        case .chapter3: return [CoachSay(.cityBoss, "chapter3_king"), CoachSay(.ray, "chapter3_ray")]
        case .finale: return [CoachSay(.ray, "final")]
        case .heat: return [CoachSay(.ray, "heat_first")]
        case .club: return [CoachSay(.ray, "club_open")]
        case .clubLostDyno: return [CoachSay(.ray, "club_lost_dyno")]
        case .clubLostKing: return [CoachSay(.ray, "club_lost_king")]
        case .port: return [CoachSay(.portBoss, "port_boss"), CoachSay(.ray, "port_story"), CoachSay(.ray, "port_advice")]
        case .portWin: return [CoachSay(.ray, "port_won")]
        case .airfield: return [CoachSay(.airfieldBoss, "airfield_boss"), CoachSay(.ray, "airfield_story"), CoachSay(.ray, "airfield_advice")]
        case .airfieldWin: return [CoachSay(.ray, "airfield_won")]
        case .salt: return [CoachSay(.saltBoss, "salt_boss"), CoachSay(.ray, "salt_story"), CoachSay(.ray, "salt_advice")]
        case .saltWin: return [CoachSay(.ray, "salt_won")]
        }
    }

    var chapter: Int {
        switch self {
        case .chapter1, .docksWin: return 1
        case .chapter2, .ringWin: return 2
        case .chapter3, .finale: return 3
        default: return 0
        }
    }

    var giftCard: Bool { self == .chapter1 }
}

struct MapStory {
    let boss: String
    let scene: CoachScene
    let sceneMark: OnboardingMark
    let win: CoachScene
    let winMark: OnboardingMark
}

enum MapStories {
    static let all = [
        MapStory(boss: "port_boss", scene: .port, sceneMark: .portScene, win: .portWin, winMark: .portWin),
        MapStory(boss: "airfield_boss", scene: .airfield, sceneMark: .airfieldScene, win: .airfieldWin, winMark: .airfieldWin),
        MapStory(boss: "salt_boss", scene: .salt, sceneMark: .saltScene, win: .saltWin, winMark: .saltWin),
    ]

    private static func told(_ state: Onboarding?) -> Bool { state?.inPrologue != true }

    static func mapScene(_ state: Onboarding?, _ campaign: Campaign) throws -> CoachScene? {
        guard told(state) else { return nil }
        let config = campaign.config
        for story in all {
            guard let boss = config.races.firstIndex(where: { $0.id == story.boss }) else { continue }
            guard let first = try config.racesOfMap(try config.mapOfRace(boss)).first else { continue }
            if try campaign.state(first) == .locked || campaign.state(boss) == .won { continue }
            if state?.seen(story.sceneMark) != true { return story.scene }
        }
        return nil
    }

    static func resultScene(_ state: Onboarding?, raceId: String, firstWin: Bool) -> CoachScene? {
        guard told(state), firstWin, let story = all.first(where: { $0.boss == raceId }) else { return nil }
        return state?.seen(story.winMark) == true ? nil : story.win
    }

    static func seen(_ state: Onboarding?, _ scene: CoachScene) -> Onboarding? {
        guard let story = all.first(where: { $0.scene == scene || $0.win == scene }) else { return state }
        return (state ?? .veteran).mark(story.scene == scene ? story.sceneMark : story.winMark)
    }
}

enum ClubGuide {
    static func fresh(_ state: Onboarding?, _ campaign: Campaign, map: Int) throws -> Bool {
        try campaign.config.maps[map].side && campaign.mapState(map) != .locked && state?.inPrologue != true && state?.seen(.clubLine) != true
    }

    static func seen(_ state: Onboarding?) -> Onboarding { (state ?? .veteran).mark(.clubLine) }

    static func lostScene(raceId: String, lost: Bool) -> CoachScene? {
        guard lost else { return nil }
        return ["club_dyno": CoachScene.clubLostDyno, "club_king": .clubLostKing][raceId]
    }
}

enum ChapterGuide {
    static let chapters = 3
    private static let mapScenes: [(CoachScene, OnboardingMark)] = [(.chapter1, .docksScene), (.chapter2, .ringScene), (.chapter3, .bossScene)]
    private static let resultScenes: [String: (CoachScene, OnboardingMark)] = [
        "docks": (.docksWin, .docksWin), "ring": (.ringWin, .ringWin), "boss": (.finale, .finalScene),
    ]

    static func mapScene(_ state: Onboarding?, wins: Int) -> CoachScene? {
        guard let state, !state.inPrologue, mapScenes.indices.contains(wins - 1) else { return nil }
        let (scene, mark) = mapScenes[wins - 1]
        return state.seen(mark) ? nil : scene
    }

    static func seenOnMap(_ state: Onboarding, _ scene: CoachScene) -> Onboarding {
        guard let upTo = mapScenes.firstIndex(where: { $0.0 == scene }) else { return state }
        return mapScenes.prefix(upTo + 1).reduce(state) { $0.mark($1.1) }
    }

    static func resultScene(_ state: Onboarding?, raceId: String, won: Bool) -> CoachScene? {
        guard let state, !state.inPrologue, won, let (scene, mark) = resultScenes[raceId] else { return nil }
        return state.seen(mark) ? nil : scene
    }

    static func seenOnResult(_ state: Onboarding, _ scene: CoachScene) -> Onboarding {
        guard let mark = resultScenes.values.first(where: { $0.0 == scene })?.1 else { return state }
        return state.mark(mark)
    }

    static func lessonDue(_ state: Onboarding?, _ lesson: OnboardingMark) -> Bool {
        guard let state else { return false }
        return !state.inPrologue && !state.seen(lesson)
    }

    static func giftDue(_ state: Onboarding?, _ scene: CoachScene) -> Bool {
        guard let state else { return false }
        return scene.giftCard && !state.seen(.gearGift)
    }
}

struct CoachShow: Equatable {
    static let armSeconds = 0.35

    let scene: CoachScene
    let arg: String
    let note: String
    private(set) var index = 0

    init(_ scene: CoachScene, arg: String = "", note: String = "") {
        self.scene = scene
        self.arg = arg
        self.note = note
    }

    var say: CoachSay { scene.lines[index] }

    mutating func next() -> Bool {
        guard index + 1 < scene.lines.count else { return true }
        index += 1
        return false
    }

    func name(_ texts: Texts) -> String {
        say.speaker.raceId.map { CampaignTexts.king(texts, $0) } ?? texts.get("grand_gear_coach_ray")
    }

    func text(_ texts: Texts) -> String { texts.format(say.key, arg) }

    func part(_ texts: Texts) -> String {
        scene.chapter > 0 ? texts.format("grand_gear_coach_chapter", String(scene.chapter), String(ChapterGuide.chapters)) : ""
    }

    var gift: Bool { scene.giftCard && say.speaker == .ray && !note.isEmpty }
}
