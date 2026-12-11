import Foundation
import GrandGearSim

struct FlashGain {
    let maps: EcuMaps
    let share: Double
}

struct FlashRows {
    let torque: String
    let power: String
    let half: String
}

struct FlashCurvePoint {
    let x: Double
    let was: Double
    let now: Double
}

final class FlashBarGame: ObservableObject {
    static let maxFrameS = 0.1
    static let hitFlashS = 0.5
    static let curveStepRpm = 100.0
    static let letters: [Character: FlashZone] = ["R": .red, "G": .grey, "B": .blue, "P": .purple]

    static func noviceUseful(current: Double, purple: Double) -> Bool {
        (current * 100).rounded() < (purple * 100).rounded()
    }
    private static let legendKeys = [
        "grand_gear_flash_legend_red", "grand_gear_flash_legend_grey", "grand_gear_flash_legend_blue", "grand_gear_flash_legend_purple",
    ]

    let car: CarConfig
    let bar: FlashBarConfig
    let texts: Texts
    let run: FlashBarRun
    let attempts: Int
    let practice: Bool
    let lesson: Bool
    private(set) var practiced = false
    private(set) var practiceText = ""
    private let tune: TuneConfig
    private let suspension: SuspensionConfig
    private let current: Double
    private let words: DynoWords
    private var script: [FlashZone]
    private(set) var frozen = false
    private(set) var leaving = false
    private(set) var hitT = 0.0
    private(set) var hitSector = -1
    private(set) var kept = false
    private(set) var gain: FlashGain?
    private(set) var outcomeText = ""
    private(set) var rows: FlashRows?
    private(set) var curve: [FlashCurvePoint] = []
    private(set) var problem: String?
    let bluePercent: String
    let purplePercent: String
    let blueTick: String
    let purpleTick: String
    let legend: [String]
    let moveText: String
    @Published private(set) var paused = false
    private var pressPending = false
    private var built = false
    private var acc = 0.0
    private var last: Date?

    init(
        car: CarConfig, bar: FlashBarConfig, tune: TuneConfig, suspension: SuspensionConfig, texts: Texts, tier: PartTier, current: Double, seed: Int64,
        hits: [FlashZone] = [], practice: Bool = false, lesson: Bool = false
    ) throws {
        self.practice = practice
        self.lesson = lesson
        var factory = car
        factory.ecu = .neutral
        self.car = factory
        self.bar = bar
        self.tune = tune
        self.suspension = suspension
        self.texts = texts
        self.current = current
        script = hits
        words = DynoWords(texts: texts)
        bluePercent = words.whole(bar.blueShare * 100)
        purplePercent = words.whole(bar.purpleShare * 100)
        blueTick = texts.format("grand_gear_flash_percent", bluePercent)
        purpleTick = texts.format("grand_gear_flash_percent", purplePercent)
        legend = zip(FlashBarGame.legendKeys, ["", "", bluePercent, purplePercent]).map { texts.format($0, $1) }
        moveText = texts.format("grand_gear_flash_purple_note", String(bar.passesPerMove))
        run = try FlashBarRun(bar, seed: seed, tier: tier)
        attempts = run.attemptsLeft
    }

    var covered: Bool { frozen || leaving || run.finished || practiced }

    var helpShown: Bool { !leaving && !frozen && !practiced && (run.finished || run.lastPress == nil) }

    var point: CoachPoint? {
        guard practice, !practiced else { return nil }
        return CoachPoint(target: "flashButton", key: "grand_gear_coach_practice", part: PrologueGuide.part(.flash), left: true)
    }

    var rayText: String {
        guard lesson, run.finished else { return "" }
        let line: String
        switch run.outcome {
        case .blue, .purple: line = kept ? "flash_nothing" : "flash_gain"
        case .burned: line = "flash_burned"
        default: line = "flash_nothing"
        }
        return texts.format("grand_gear_coach_says", texts.get("grand_gear_coach_ray"), texts.get("grand_gear_coach_\(line)"))
    }

    static func practiceLine(_ texts: Texts, _ zone: FlashZone?) -> String {
        switch zone {
        case .blue: return texts.get("grand_gear_coach_practice_blue")
        case .purple: return texts.get("grand_gear_coach_practice_purple")
        case .red: return texts.get("grand_gear_coach_practice_red")
        case .grey: return texts.get("grand_gear_coach_practice_grey")
        case nil: return texts.get("grand_gear_coach_practice_none")
        }
    }


    var attemptsText: String { texts.format("grand_gear_flash_attempts", String(run.attemptsLeft)) }

    var greyHit: Bool { run.attemptsLeft < attempts && !run.finished }


    var cursorText: String { "\(run.sector + 1) / \(bar.sectors)" }

    var lit: Int? { hitT > 0 ? hitSector : nil }

    func press() {
        guard !covered else { return }
        pressPending = true
    }

    func back() {
        guard !covered else { return }
        objectWillChange.send()
        leaving = true
    }

    func stay() {
        objectWillChange.send()
        leaving = false
    }

    func touch() {
        objectWillChange.send()
        frozen = false
    }

    func frame(_ date: Date) {
        defer { last = date }
        guard let last, !paused else { return }
        advance(date.timeIntervalSince(last))
    }

    func advance(_ passed: Double) {
        let delta = Swift.min(Swift.max(passed, 0), FlashBarGame.maxFrameS)
        objectWillChange.send()
        if hitT > 0 { hitT = Swift.max(0, hitT - delta) }
        if covered { return }
        acc += delta
        while acc >= Sim.dt && !run.finished {
            let press = pressPending && (script.first ?? run.zone) == run.zone
            if press {
                hitSector = run.sector
                hitT = FlashBarGame.hitFlashS
                script = Array(script.dropFirst())
            }
            run.step(press: press)
            if press { Sounds.shared.play(MiniGameSounds.flash(run.lastPress)) }
            if press || script.isEmpty { pressPending = false }
            acc -= Sim.dt
            if practice, press {
                practiced = true
                practiceText = FlashBarGame.practiceLine(texts, run.lastPress)
                return
            }
        }
        if practice, run.finished {
            practiced = true
            practiceText = FlashBarGame.practiceLine(texts, run.lastPress)
            return
        }
        if run.finished { build() }
    }

    func setActive(_ active: Bool) {
        paused = !active
        last = nil
        guard !active else { return }
        if !run.finished && !leaving { frozen = true }
        pressPending = false
    }

    private func build() {
        guard !built else { return }
        built = true
        switch run.outcome {
        case .burned: outcomeText = texts.get("grand_gear_flash_result_burned")
        case .nothing: outcomeText = texts.get("grand_gear_flash_result_nothing")
        case .blue: outcomeText = texts.format("grand_gear_flash_result_blue", bluePercent)
        case .purple: outcomeText = texts.format("grand_gear_flash_result_purple", purplePercent)
        case .running: outcomeText = ""
        }
        let share = run.share
        guard share > 0 else { return }
        kept = share <= current
        guard !kept else { return }
        do {
            let tuned = try TuneCheck.withTune(car, tune, try TuneCheck.shareTune(car, tune, share: share))
            let redline = car.engine.redlineRpm
            let idle = car.engine.idleRpm
            let rpm = (0...Int((redline - idle) / FlashBarGame.curveStepRpm)).map { Swift.min(idle + Double($0) * FlashBarGame.curveStepRpm, redline) }
            let was = rpm.map { Dyno.torqueNm(car, rpm: $0) }
            let now = rpm.map { Dyno.torqueNm(tuned, rpm: $0) }
            let low = Swift.min(was.min() ?? 0, now.min() ?? 0) * 0.9
            let span = Swift.max(was.max() ?? 0, now.max() ?? 0) * 1.04 - low
            let torqueWas = Dyno.peakTorque(car).value
            let torqueNow = Dyno.peakTorque(tuned).value
            let powerWas = Dyno.peakPower(car).value * Dyno.kwToHp
            let powerNow = Dyno.peakPower(tuned).value * Dyno.kwToHp
            let halfWas = try simulate(car, RaceInput(), distanceM: Sim.halfMileM, suspension: suspension).timeFinish
            let halfNow = try simulate(tuned, RaceInput(), distanceM: Sim.halfMileM, suspension: suspension).timeFinish
            var half = "-"
            if let halfWas, let halfNow {
                half = texts.format("grand_gear_flash_value_half", texts.number(halfWas), texts.number(halfNow), texts.number(halfWas - halfNow))
            }
            curve = rpm.indices.map { FlashCurvePoint(x: rpm[$0] / redline, was: (was[$0] - low) / span, now: (now[$0] - low) / span) }
            rows = FlashRows(
                torque: texts.format("grand_gear_flash_value_torque", words.whole(torqueWas), words.whole(torqueNow), words.whole(torqueNow - torqueWas)),
                power: texts.format("grand_gear_flash_value_power", words.whole(powerWas), words.whole(powerNow), words.whole(powerNow - powerWas)),
                half: half
            )
            gain = FlashGain(maps: tuned.ecu, share: share)
        } catch {
            problem = "\(error)"
        }
    }
}
