import Foundation
import GrandGearSim

struct GearboxRows {
    let half: String
    let mile: String
}

final class GearboxRunGame: ObservableObject {
    static let maxFrameS = 0.1
    static let flashS = 0.4
    static let ticks = 5

    let car: CarConfig
    let cfg: GearboxConfig
    let texts: Texts
    let run: GearboxRun
    let shifts: Int
    let tickTexts: [String]
    private let suspension: SuspensionConfig
    private let current: Double
    private var script: [FlashZone]
    private(set) var started = false
    private(set) var frozen = false
    private(set) var leaving = false
    private(set) var flashT = 0.0
    private(set) var greyNote = false
    private(set) var kept = false
    private(set) var gain: Double?
    private(set) var gears: TransmissionSpec?
    private(set) var outcomeText = ""
    private(set) var rows: GearboxRows?
    private(set) var problem: String?
    let practice: Bool
    private(set) var practiced = false
    private(set) var practiceText = ""
    @Published private(set) var paused = false
    private var pressPending = false
    private var built = false
    private var acc = 0.0
    private var last: Date?

    init(
        car: CarConfig, cfg: GearboxConfig, suspension: SuspensionConfig, texts: Texts, tier: PartTier, current: Double, seed: Int64, hits: [FlashZone] = [],
        practice: Bool = false
    ) throws {
        self.car = car
        self.practice = practice
        self.cfg = cfg
        self.suspension = suspension
        self.texts = texts
        self.current = current
        script = hits
        shifts = car.transmission.gearRatios.count - 1
        run = try GearboxRun(cfg, seed: seed, shifts: shifts, tier: tier)
        let idle = car.engine.idleRpm
        let red = car.engine.redlineRpm
        tickTexts = (0..<GearboxRunGame.ticks).map {
            texts.integer(Int((idle + (red - idle) * Double($0) / Double(GearboxRunGame.ticks - 1) + 0.5).rounded(.down)))
        }
    }

    var covered: Bool { frozen || leaving || run.finished || practiced }

    var helpShown: Bool { !leaving && !practiced && (run.finished || !started || frozen) }

    var point: CoachPoint? {
        guard practice, !covered else { return nil }
        return CoachPoint(target: "gearboxButton", key: "grand_gear_coach_gearbox_practice", part: 0, mode: .hint, skip: false, left: true)
    }

    static func practiceLine(_ texts: Texts, _ zone: FlashZone?) -> String {
        switch zone {
        case .blue: return texts.get("grand_gear_coach_practice_blue")
        case .purple: return texts.get("grand_gear_coach_practice_purple")
        case .grey: return texts.get("grand_gear_coach_practice_grey")
        default: return texts.get("grand_gear_coach_practice_red")
        }
    }

    var bluePercent: String { texts.number(cfg.blueShare * 100, digits: 0) }

    var purplePercent: String { texts.number(cfg.purpleShare * 100, digits: 0) }

    var ruleText: String { texts.format("grand_gear_gearbox_rule", bluePercent, String(cfg.purpleMisses), purplePercent) }

    var attemptsText: String { texts.format("grand_gear_flash_attempts", String(run.attemptsLeft)) }

    var gearText: String {
        let i = Swift.min(run.shift, shifts - 1)
        return texts.format("grand_gear_gearbox_gear", String(i + 1), String(i + 2))
    }

    var purpleStart: Double { run.purpleStart(Swift.min(run.shift, shifts - 1)) }

    var needle: Double { run.finished || !started ? 0 : run.position }

    var needleZone: FlashZone? { flashT > 0 ? run.lastPress : nil }

    var awd: Bool { car.body.drivetrain == .awd }

    func press() {
        guard !covered else { return }
        objectWillChange.send()
        if started { pressPending = true } else { started = true }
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
        let delta = Swift.min(Swift.max(passed, 0), GearboxRunGame.maxFrameS)
        objectWillChange.send()
        if flashT > 0 { flashT = Swift.max(0, flashT - delta) }
        if covered || !started { return }
        acc += delta
        while acc >= Sim.dt && !run.finished {
            let press = pressPending && (script.first ?? run.zone) == run.zone
            let left = run.attemptsLeft
            if press { script = Array(script.dropFirst()) }
            run.step(press: press)
            if press {
                flashT = GearboxRunGame.flashS
                greyNote = run.attemptsLeft < left
                Sounds.shared.play(MiniGameSounds.gearbox(run.lastPress, wasted: greyNote))
            }
            if script.isEmpty { pressPending = false }
            acc -= Sim.dt
            if practice && (press || run.finished) {
                practiced = true
                practiceText = GearboxRunGame.practiceLine(texts, run.lastPress)
                return
            }
        }
        if run.finished && !practice { build() }
    }

    func setActive(_ active: Bool) {
        paused = !active
        last = nil
        guard !active else { return }
        if started && !run.finished && !leaving { frozen = true }
        pressPending = false
    }

    private func change(_ was: Double?, _ now: Double?) -> String {
        guard let was, let now else { return "-" }
        return texts.format("grand_gear_rig_value_change", texts.number(was), texts.number(now))
    }

    private func build() {
        guard !built else { return }
        built = true
        switch run.outcome {
        case .burned: outcomeText = texts.get("grand_gear_gearbox_result_burned")
        case .nothing: outcomeText = texts.get("grand_gear_gearbox_result_nothing")
        case .blue: outcomeText = texts.format("grand_gear_gearbox_result_blue", bluePercent)
        case .purple: outcomeText = texts.format("grand_gear_gearbox_result_purple", purplePercent)
        case .running: outcomeText = ""
        }
        let share = run.share
        guard share > 0 else { return }
        kept = share <= current
        guard !kept else { return }
        do {
            let tuned = try GearboxCheck.withShare(car, share: share)
            func time(_ c: CarConfig, _ m: Double) throws -> Double? { try simulate(c, RaceInput(), distanceM: m, suspension: suspension).timeFinish }
            rows = GearboxRows(
                half: change(try time(car, Sim.halfMileM), try time(tuned, Sim.halfMileM)),
                mile: change(try time(car, Sim.mileM), try time(tuned, Sim.mileM))
            )
            gears = tuned.transmission
            gain = share
        } catch {
            problem = "\(error)"
        }
    }
}
