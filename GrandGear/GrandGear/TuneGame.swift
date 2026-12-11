import GrandGearSim
import SwiftUI
import UIKit

struct KnockHaptics {
    let spec: HapticsSpec

    private func part(_ severity: Double) -> Double { Swift.min(Swift.max(severity, 0), 1) }

    func intervalMs(_ severity: Double) -> Double {
        spec.slowestMs + (spec.fastestMs - spec.slowestMs) * part(severity)
    }

    func amplitude(_ severity: Double) -> Int {
        Int((Double(spec.minAmplitude) + Double(spec.maxAmplitude - spec.minAmplitude) * part(severity) + 0.5).rounded(.down))
    }
}

struct PulseTimer {
    let haptics: KnockHaptics
    private var sinceMs = 0.0
    private var knocking = false

    init(_ haptics: KnockHaptics) {
        self.haptics = haptics
    }

    mutating func tick(_ dtMs: Double, _ severity: Double) -> Int {
        if severity <= 0.0 {
            knocking = false
            return 0
        }
        if !knocking {
            knocking = true
            sinceMs = 0.0
            return haptics.amplitude(severity)
        }
        sinceMs += dtMs
        if sinceMs < haptics.intervalMs(severity) { return 0 }
        sinceMs = 0.0
        return haptics.amplitude(severity)
    }

    mutating func reset() {
        knocking = false
        sinceMs = 0.0
    }
}

struct Plot {
    let panelX: CGFloat
    let panelY: CGFloat
    let panelW: CGFloat
    let panelH: CGFloat
    let x: CGFloat
    let y: CGFloat
    let w: CGFloat
    let h: CGFloat

    init(_ panelX: CGFloat, _ panelY: CGFloat, _ panelW: CGFloat, _ panelH: CGFloat, left: CGFloat, right: CGFloat, bottom: CGFloat, top: CGFloat) {
        self.panelX = panelX
        self.panelY = panelY
        self.panelW = panelW
        self.panelH = panelH
        x = panelX + left
        y = panelY + bottom
        w = panelW - left - right
        h = panelH - bottom - top
    }

    func sx(_ part: Double) -> CGFloat { x + CGFloat(part) * w }

    func sy(_ part: Double) -> CGFloat { y + CGFloat(part) * h }
}

struct TuneScales {
    static let stepRpm = 100.0
    static let gridLines = 4

    let redline: Double
    let torqueMax: Double
    let powerMax: Double
    let factory: [(rpm: Double, torque: Double, power: Double)]
    let zones: [ClosedRange<Double>]

    init(_ car: CarConfig, _ cfg: TuneConfig) {
        let idle = car.engine.idleRpm
        redline = car.engine.redlineRpm
        torqueMax = DynoScales.niceCeil(Dyno.peakTorque(car).value * 1.25, 50)
        powerMax = DynoScales.niceCeil(Dyno.peakPower(car).value * 1.25, 50)
        factory = (0...Int((redline - idle) / TuneScales.stepRpm)).map { index in
            let rpm = Swift.min(idle + Double(index) * TuneScales.stepRpm, car.engine.redlineRpm)
            return (rpm, Dyno.torqueNm(car, rpm: rpm), Dyno.powerKw(car, rpm: rpm))
        }
        zones = cfg.zones.indices.map { cfg.zoneRpm(car, $0) }
    }

    var rpmTicks: Int { Int(redline / 1000) }

    func zoneMid(_ zone: Int) -> Double { (zones[zone].lowerBound + zones[zone].upperBound) / 2 / redline }
}

enum TuneEntry {
    static let key = "tuneRuns"

    static func runs(_ defaults: UserDefaults) -> Int { Swift.max(defaults.integer(forKey: key), 0) }

    static func count(_ defaults: UserDefaults) { defaults.set(runs(defaults) + 1, forKey: key) }
}

final class TuneGame: ObservableObject {
    enum Phase {
        case intro
        case countdown
        case warmup
        case probe
        case probeDone
        case fail
        case tune
        case check
    }

    struct Step: Equatable {
        let zone: Int
        let fuel: Bool
        let up: Bool
    }

    static let cards = 3
    static let holdDelayS = 0.4
    static let holdRepeatS = 0.07
    static let maxFrameS = 0.1
    static let markCount = 4
    static let markDelayS = 0.25
    static let visualCyclesPerS = 3.0
    static let wheelDegPerS = 540.0
    private static let afrKeys = ["grand_gear_tune_afr_lean", "grand_gear_tune_afr_normal", "grand_gear_tune_afr_rich"]
    private static let ratingKeys = [
        "grand_gear_tune_rating_weak", "grand_gear_tune_rating_normal", "grand_gear_tune_rating_good", "grand_gear_tune_rating_excellent",
    ]
    private static let motor = UIImpactFeedbackGenerator(style: .heavy)

    let car: CarConfig
    let cfg: TuneConfig
    let texts: Texts
    let scales: TuneScales
    let probe: ProbeRun
    let onboarding: Bool
    private let words: DynoWords
    private let pulse: (Int) -> Void
    private var pulses: PulseTimer
    private(set) var phase: Phase
    private(set) var animT = 0.0
    private(set) var phaseT = 0.0
    private(set) var cycle = 0.0
    private(set) var wheelAngle = 0.0
    private(set) var visualRpm: Double
    private(set) var shake = 0.0
    private(set) var resultT = 0.0
    private(set) var card = 0
    private(set) var frozen = false
    private(set) var leaving = false
    private(set) var fuel = [1.0, 1.0, 1.0]
    private(set) var ignition = [1.0, 1.0, 1.0]
    private(set) var run: DynoRun?
    private(set) var result: TuneResult?
    private(set) var problem: String?
    @Published private(set) var paused = false
    private var rollbackPending = false
    private var held: Step?
    private var holdT = 0.0
    private var repeatT = 0.0
    private var acc = 0.0
    private var last: Date?

    init(car: CarConfig, cfg: TuneConfig, texts: Texts, onboarding: Bool = true, pulse: @escaping (Int) -> Void = TuneGame.vibrate) throws {
        var factory = car
        factory.ecu = .neutral
        self.car = factory
        self.cfg = cfg
        self.texts = texts
        self.pulse = pulse
        self.onboarding = onboarding
        phase = onboarding ? .intro : .countdown
        visualRpm = factory.engine.idleRpm
        words = DynoWords(texts: texts)
        scales = TuneScales(factory, cfg)
        probe = try ProbeRun(factory, cfg)
        pulses = PulseTimer(KnockHaptics(spec: cfg.haptics))
    }

    static func vibrate(_ amplitude: Int) {
        guard Preferences.vibration else { return }
        motor.impactOccurred(intensity: CGFloat(amplitude) / 255)
    }

    var checked: Bool { phase == .check && run?.finished == true }

    var backShown: Bool { phase != .fail && !checked }

    var covered: Bool { frozen || leaving || phase == .fail || checked }

    var helpShown: Bool {
        guard !leaving, !frozen else { return false }
        switch phase {
        case .intro, .probeDone, .fail, .tune: return true
        case .check: return run?.finished == true
        case .countdown, .warmup, .probe: return false
        }
    }

    var knocking: Bool { phase == .probe && probe.knocking }

    var live: Bool { phase == .countdown || phase == .warmup || phase == .probe }

    var coached: Bool { onboarding && knocking }

    var quiet: Bool { onboarding && phase == .probe && probe.onsetStep == nil }

    var advanceDeg: Double { phase == .probe ? (probe.ignition - 1.0) * cfg.degPerUnit : 0.0 }

    var shakeOffset: (x: Double, y: Double) { (sin(animT * 61.0) * shake, cos(animT * 47.0) * shake) }

    var countdownText: String { String(Swift.max(Int(Swift.max(Double(cfg.countdownS) - phaseT, 0).rounded(.up)), 1)) }

    var still: Bool {
        guard shake == 0 else { return false }
        switch phase {
        case .probeDone, .fail: return true
        case .check:
            guard checked, let result else { return false }
            return resultT > cfg.countUpS + Double(TuneVisuals.stars(result.rating) + 1) * TuneGame.markDelayS
        default: return false
        }
    }

    var marks: Int {
        guard let result else { return 0 }
        return (0..<TuneVisuals.stars(result.rating)).filter { resultT > cfg.countUpS + Double($0 + 1) * TuneGame.markDelayS }.count
    }

    private func one(_ value: Double) -> String {
        texts.number((value * 10).rounded(.toNearestOrAwayFromZero) / 10, digits: 1)
    }

    private func degrees(_ k: Double) -> String {
        let d = (k - 1.0) * cfg.degPerUnit
        return (d > 0.04 ? "+" : "") + one(d)
    }

    var counter: String { texts.format("grand_gear_tune_intro_counter", String(card + 1), String(TuneGame.cards)) }

    var cardTexts: (title: String, first: String, second: String) {
        let key = "grand_gear_tune_intro_\(card + 1)"
        return (texts.get(key + "_title"), texts.get(key + "_a"), texts.get(key + "_b"))
    }

    var rpmText: String { words.whole(visualRpm) }

    var liveIgnition: String {
        texts.format("grand_gear_tune_ign_value", degrees(phase == .probe ? probe.ignition : 1.0))
    }

    var probeLines: [String] {
        if probe.outcome == .noKnock { return [texts.get("grand_gear_tune_probe_none")] }
        return [
            texts.format(
                "grand_gear_tune_probe_press",
                words.whole(probe.rollbackRpm),
                (probe.rollbackIgnition > 1.0 ? "+" : "") + one((probe.rollbackIgnition - 1.0) * cfg.degPerUnit)
            ),
            texts.get(probe.onsetStep != nil ? "grand_gear_tune_probe_late" : "grand_gear_tune_probe_early"),
        ]
    }

    func zoneName(_ zone: Int) -> String {
        texts.format("grand_gear_tune_zone_range", words.whole(scales.zones[zone].lowerBound), words.whole(scales.zones[zone].upperBound))
    }

    func fuelText(_ zone: Int) -> String { one(cfg.afrAtFactory / fuel[zone]) }

    func afrZone(_ zone: Int) -> AfrZone {
        TuneVisuals.afrZone(cfg.afrAtFactory / fuel[zone], leanAbove: cfg.afrLeanAbove, richBelow: cfg.afrRichBelow)
    }

    func afrText(_ zone: Int) -> String { texts.get(TuneGame.afrKeys[afrZone(zone).rawValue]) }

    func ignitionText(_ zone: Int) -> String { degrees(ignition[zone]) }

    func tickTexts(_ top: Double) -> [String] { DynoScales.ticks(top).map(words.whole) }

    var resultRows: (torque: String, power: String, gain: String, rating: String?) {
        guard let result else { return ("", "", "", nil) }
        let torque = TuneVisuals.countUp(resultT, cfg.countUpS, result.peakTorque.value)
        let power = TuneVisuals.countUp(resultT, cfg.countUpS, result.peakPower.value)
        let gain = TuneVisuals.countUp(resultT, cfg.countUpS, result.gain * 100)
        return (
            texts.format("grand_gear_dyno_result_peak_torque_value", words.whole(torque), words.whole(result.peakTorque.rpm)),
            texts.format(
                "grand_gear_dyno_result_peak_power_value", words.whole(power), words.whole(power * Dyno.kwToHp), words.whole(result.peakPower.rpm)
            ),
            (gain > 0 ? "+" : "") + one(gain) + " %",
            resultT > cfg.countUpS + TuneGame.markDelayS ? texts.get(TuneGame.ratingKeys[result.rating.rawValue]) : nil
        )
    }

    func knock(_ zone: Int) -> Bool { result?.zones[zone].knock == true }

    func marginText(_ zone: Int) -> String {
        guard let result else { return "" }
        return knock(zone)
            ? texts.get("grand_gear_tune_knock")
            : texts.format("grand_gear_tune_result_margin", one(result.zones[zone].margin * cfg.degPerUnit))
    }

    private func change(_ apply: () -> Void) {
        guard !frozen && !leaving else { return }
        objectWillChange.send()
        apply()
    }

    func next() {
        change { if phase == .intro && card < TuneGame.cards - 1 { card += 1 } }
    }

    func start() {
        change {
            guard phase == .intro else { return }
            phase = .countdown
            phaseT = 0
        }
    }

    func rollback() {
        change { if phase == .probe { rollbackPending = true } }
    }

    func toTune() {
        change { if phase == .probeDone { phase = .tune } }
    }

    private func nudge(_ step: Step) {
        let size = (step.up ? 1.0 : -1.0) * (step.fuel ? cfg.fuelStep : cfg.ignitionStep)
        let old = step.fuel ? fuel[step.zone] : ignition[step.zone]
        let value = (Swift.min(Swift.max(old + size, cfg.min), cfg.max) * 10000.0 + 0.5).rounded(.down) / 10000.0
        if step.fuel { fuel[step.zone] = value } else { ignition[step.zone] = value }
    }

    func hold(_ step: Step?) {
        guard let step else {
            held = nil
            return
        }
        change {
            guard phase == .tune else { return }
            held = step
            holdT = 0
            repeatT = 0
            nudge(step)
        }
    }

    func reset() {
        change {
            guard phase == .tune else { return }
            fuel = [1.0, 1.0, 1.0]
            ignition = [1.0, 1.0, 1.0]
        }
    }

    private func tune() throws -> Tune { try Tune(fuel: fuel, ignition: ignition) }

    func check() {
        change {
            guard phase == .tune else { return }
            do {
                let tune = try tune()
                result = try TuneCheck.check(car, cfg, tune)
                run = DynoRun(try TuneCheck.withTune(car, cfg, tune), auto: true)
                held = nil
                acc = 0
                resultT = 0
                phase = .check
            } catch {
                problem = "\(error)"
            }
        }
    }

    func maps() -> EcuMaps? {
        guard checked else { return nil }
        do {
            return try cfg.maps(try tune())
        } catch {
            problem = "\(error)"
            return nil
        }
    }

    func back() {
        guard backShown && !frozen else { return }
        objectWillChange.send()
        leaving = true
        held = nil
        pulses.reset()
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
        let delta = Swift.min(Swift.max(passed, 0), TuneGame.maxFrameS)
        let idle = car.engine.idleRpm
        objectWillChange.send()
        animT += delta
        if frozen || leaving {
            shake = TuneVisuals.shakeStep(shake, 0.0, delta)
            return
        }
        var knockTarget = 0.0
        switch phase {
        case .intro, .probeDone, .fail:
            break
        case .countdown:
            phaseT += delta
            visualRpm = idle
            if phaseT >= Double(cfg.countdownS) {
                phase = .warmup
                phaseT = 0
            }
        case .warmup:
            phaseT += delta
            visualRpm = idle + (Dyno.startRpm - idle) * Swift.min(1.0, phaseT / Swift.max(0.01, cfg.warmupS))
            if phaseT >= cfg.warmupS {
                phase = .probe
                acc = 0
            }
        case .probe:
            acc += delta * cfg.probeTimeScale
            while acc >= Sim.dt && !probe.finished {
                probe.step(rollback: rollbackPending)
                rollbackPending = false
                acc -= Sim.dt
            }
            visualRpm = probe.rpm
            knockTarget = TuneVisuals.shakeTarget(knocking: probe.knocking, severity: probe.severity)
            if probe.finished {
                pulses.reset()
                phase = probe.outcome == .failed ? .fail : .probeDone
            } else {
                let amplitude = pulses.tick(delta * 1000, probe.severity)
                if amplitude > 0 {
                    pulse(amplitude)
                    Sounds.shared.play(.knock)
                }
            }
        case .tune:
            cycle += delta
            if let held {
                holdT += delta
                if holdT >= TuneGame.holdDelayS {
                    repeatT += delta
                    while repeatT >= TuneGame.holdRepeatS {
                        nudge(held)
                        repeatT -= TuneGame.holdRepeatS
                    }
                }
            }
        case .check:
            guard let run else { return }
            acc += delta * Double(cfg.checkSpeedup)
            while acc >= Sim.dt && !run.finished {
                run.step(throttle: 1.0, shift: 0)
                acc -= Sim.dt
            }
            if run.finished { resultT += delta }
        }
        if live {
            let part = visualRpm / car.engine.redlineRpm
            cycle += part * TuneGame.visualCyclesPerS * delta
            wheelAngle += part * TuneGame.wheelDegPerS * delta
        }
        shake = TuneVisuals.shakeStep(shake, knockTarget, delta)
    }

    func setActive(_ active: Bool) {
        paused = !active
        last = nil
        guard !active else { return }
        if (live || (phase == .check && !checked)) && !leaving { frozen = true }
        held = nil
        pulses.reset()
    }
}
