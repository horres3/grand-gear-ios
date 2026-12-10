import UIKit
import GrandGearSim

struct RigRows {
    let line: String
    let sixty: String
    let half: String
    let mile: String
}

final class SuspensionRigGame: ObservableObject {
    static let animS = 1.5
    static let maxFrameS = 0.1
    static let squatDeg = 2.6
    static let launchG = 9.81 * 0.55
    static let maxSquat = 0.92
    static let restPart = 0.35

    let car: CarConfig
    let cfg: SuspensionConfig
    let texts: Texts
    let run: SuspensionRigRun
    @Published var values: [Double]
    private(set) var animT = 0.0
    private(set) var squat = 0.0
    private(set) var swings = 2
    private(set) var hasReading = false
    private(set) var springHint = RigHint(size: .onPoint, direction: 0)
    private(set) var damperHint = RigHint(size: .onPoint, direction: 0)
    private(set) var bottomed = false
    private(set) var shownShare = 0.0
    private(set) var springWord = ""
    private(set) var damperWord = ""
    private(set) var shareText = ""
    private(set) var timesText = ""
    private(set) var message: String
    private(set) var leaving = false
    private(set) var frozen = false
    private(set) var done = false
    private(set) var kept = false
    private(set) var rows: RigRows?
    private(set) var installed: Suspension?
    private(set) var problem: String?
    @Published private(set) var paused = false
    let practice: Bool
    private(set) var practiced = false
    private(set) var practiceText = ""
    private var last: Date?

    init(car: CarConfig, cfg: SuspensionConfig, rig: SuspensionRigConfig, texts: Texts, tier: PartTier, seed: Int64, practice: Bool = false) {
        self.car = car
        self.practice = practice
        self.cfg = cfg
        self.texts = texts
        run = SuspensionRigRun(rig, seed: seed, tier: tier)
        let range = cfg.clearanceM
        values = [0.5, 0.5, (car.factorySuspension.clearanceM - range.lowerBound) / (range.upperBound - range.lowerBound)]
        message = texts.get("grand_gear_rig_msg_start")
    }

    var animating: Bool { animT > 0 }

    var covered: Bool { frozen || leaving || done || practiced }

    var helpShown: Bool { !leaving && !practiced && !animating }

    var canLaunch: Bool { run.launchesLeft > 0 && !animating && !(practice && !run.launches.isEmpty) }

    var point: CoachPoint? {
        guard practice, !covered, !animating else { return nil }
        return CoachPoint(target: "rigLaunch", key: "grand_gear_coach_rig_practice", arg: texts.get("grand_gear_rig_button_launch"), part: 0, mode: .hint, skip: false)
    }

    var installMain: Bool { run.launchesLeft == 0 && !animating }

    var launchesText: String { "\(run.launchesLeft) / \(run.launchesTotal)" }

    var clearanceM: Double {
        let range = cfg.clearanceM
        return range.lowerBound + (range.upperBound - range.lowerBound) * values[2]
    }

    var clearanceText: String { texts.format("grand_gear_rig_clearance_value", String(Int((clearanceM * 100).rounded(.toNearestOrAwayFromZero)))) }

    var awd: Bool { car.body.drivetrain == .awd }

    static let blueMark = 0.3
    static let purpleMark = 0.5

    static func percent(_ share: Double) -> Int { Int((share * 100).rounded(.toNearestOrAwayFromZero)) }

    static func shareColor(_ share: Double) -> UIColor {
        let shown = percent(share)
        if shown >= percent(purpleMark) { return Theme.tierEpic }
        if shown >= percent(blueMark) { return Theme.tierRare }
        return Theme.tierCommon
    }

    static func hintColor(_ hint: RigHint) -> UIColor {
        switch hint.size {
        case .onPoint: return Theme.accent
        case .near: return Theme.stateEdge
        case .far: return Theme.accent2
        }
    }

    var pitch: Double {
        guard animating else { return hasReading ? SuspensionRigGame.squatDeg * squat * SuspensionRigGame.restPart : 0 }
        let u = 1 - animT / SuspensionRigGame.animS
        let settle = 1 - exp(-9 * u)
        let rock = exp(-3.2 * u) * sin(2 * Double.pi * Double(swings) * u) * 0.45
        let rest = SuspensionRigGame.restPart + (1 - SuspensionRigGame.restPart) * exp(-2.5 * u)
        return SuspensionRigGame.squatDeg * squat * (settle * rest + rock)
    }

    var travel: Double {
        if animating { return Swift.min(Swift.max(pitch / SuspensionRigGame.squatDeg, 0), 1) }
        return hasReading ? squat * SuspensionRigGame.restPart : 0
    }

    func set(_ slider: Int, _ value: Double) {
        guard !animating, !covered else { return }
        values[slider] = Swift.min(Swift.max(value, 0), 1)
    }

    private func candidate(_ share: Double) throws -> CarConfig {
        var tuned = car
        tuned.suspension = try SuspensionRig.setup(car, cfg, share: share, clearanceM: clearanceM)
        return tuned
    }

    private func seconds(_ r: RaceResult) -> String { r.timeFinish.map { texts.number($0) } ?? "-" }

    private func hintWord(_ hint: RigHint, _ lower: String, _ higher: String) -> String {
        if hint.size == .onPoint { return texts.get("grand_gear_rig_hint_on_point") }
        let word = hint.direction < 0 ? texts.get(lower) : texts.get(higher)
        return hint.size == .near ? texts.format("grand_gear_rig_hint_slightly", word) : word
    }

    static let thumpSoundS = 0.35

    func launch() {
        guard canLaunch, !covered else { return }
        do {
            let reading = try run.launch(spring: values[0], damper: values[1])
            Sounds.shared.play(.tires)
            Sounds.shared.play(.thump, after: SuspensionRigGame.thumpSoundS)
            let tuned = try candidate(reading.share)
            let half = try simulate(tuned, RaceInput(), distanceM: Sim.halfMileM, suspension: cfg)
            let mile = try simulate(tuned, RaceInput(), distanceM: Sim.mileM, suspension: cfg)
            springHint = reading.spring
            damperHint = reading.damper
            springWord = hintWord(reading.spring, "grand_gear_rig_end_softer", "grand_gear_rig_end_stiffer")
            damperWord = hintWord(reading.damper, "grand_gear_rig_end_weaker", "grand_gear_rig_end_stronger")
            bottomed = half.bottomedOut || mile.bottomedOut
            shownShare = reading.share
            shareText = texts.format("grand_gear_flash_percent", String(SuspensionRigGame.percent(reading.share)))
            timesText = texts.format("grand_gear_rig_times", seconds(half), seconds(mile))
            let effect = try SuspensionModel.effect(tuned, cfg)
            let ratio = effect.squatMPerMs2 * SuspensionRigGame.launchG * car.body.tireGrip / effect.travelM
            squat = bottomed ? 1 : Swift.min(ratio, SuspensionRigGame.maxSquat)
            swings = reading.damper.direction > 0 ? 4 : reading.damper.direction < 0 ? 1 : 2
            hasReading = false
            animT = SuspensionRigGame.animS
            last = nil
            message = ""
            objectWillChange.send()
        } catch {
            problem = "\(error)"
            objectWillChange.send()
        }
    }

    private func reveal() {
        hasReading = true
        if practice {
            practiced = true
            practiceText = texts.format("grand_gear_coach_rig_reading", springWord, damperWord)
        }
        if bottomed {
            message = texts.get("grand_gear_rig_msg_bottom")
        } else if run.launchesLeft > 0 {
            message = texts.get("grand_gear_rig_msg_adjust")
        } else {
            message = texts.get("grand_gear_rig_msg_blind")
        }
    }

    private func change(_ was: Double?, _ now: Double?) -> String {
        guard let was, let now else { return "-" }
        return texts.format("grand_gear_rig_value_change", texts.number(was), texts.number(now))
    }

    func install() {
        guard !animating, !covered else { return }
        do {
            let share = try run.share(spring: values[0], damper: values[1])
            let tuned = try candidate(share)
            let better = try SuspensionRig.better(car, cfg, candidate: tuned.suspension)
            let was = try simulate(car, RaceInput(), distanceM: Sim.mileM, suspension: cfg)
            let now = try simulate(tuned, RaceInput(), distanceM: Sim.mileM, suspension: cfg)
            let halfWas = try simulate(car, RaceInput(), distanceM: Sim.halfMileM, suspension: cfg)
            let halfNow = try simulate(tuned, RaceInput(), distanceM: Sim.halfMileM, suspension: cfg)
            shownShare = share
            shareText = texts.format("grand_gear_flash_percent", String(SuspensionRigGame.percent(share)))
            bottomed = now.bottomedOut || halfNow.bottomedOut
            let grip = (try SuspensionModel.effect(tuned, cfg).gripFactor - 1) * 100
            rows = RigRows(
                line: bottomed ? texts.get("grand_gear_rig_result_bottom") : texts.format("grand_gear_rig_result_grip", texts.number(grip, digits: 1)),
                sixty: change(halfWas.time60ft, halfNow.time60ft),
                half: change(halfWas.timeFinish, halfNow.timeFinish),
                mile: change(was.timeFinish, now.timeFinish)
            )
            kept = !better
            if better { installed = tuned.suspension }
        } catch {
            problem = "\(error)"
        }
        done = true
        objectWillChange.send()
    }

    func back() {
        guard !covered else { return }
        leaving = true
        objectWillChange.send()
    }

    func stay() {
        leaving = false
        objectWillChange.send()
    }

    func touch() {
        frozen = false
        objectWillChange.send()
    }

    func frame(_ date: Date) {
        defer { last = date }
        guard let last, !paused else { return }
        advance(date.timeIntervalSince(last))
    }

    func advance(_ passed: Double) {
        guard animating else { return }
        animT = Swift.max(0, animT - Swift.min(Swift.max(passed, 0), SuspensionRigGame.maxFrameS))
        if animT == 0 { reveal() }
        objectWillChange.send()
    }

    func setActive(_ active: Bool) {
        paused = !active
        last = nil
        if !active && !leaving && !done { frozen = true }
    }
}
