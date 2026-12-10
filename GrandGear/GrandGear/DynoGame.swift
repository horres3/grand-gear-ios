import AVFoundation
import GrandGearSim
import SwiftUI

struct DynoChart {
    static let panelY: CGFloat = 280
    static let panelW: CGFloat = 580
    static let panelH: CGFloat = 330
    static let engine = DynoChart(panelX: 40, left: 72, right: 72)
    static let traction = DynoChart(panelX: 660, left: 72, right: 28)
    private static let bottom: CGFloat = 62
    private static let top: CGFloat = 104

    let panelX: CGFloat
    let x: CGFloat
    let y = DynoChart.panelY + DynoChart.bottom
    let w: CGFloat
    let h = DynoChart.panelH - DynoChart.bottom - DynoChart.top

    init(panelX: CGFloat, left: CGFloat, right: CGFloat) {
        self.panelX = panelX
        x = panelX + left
        w = DynoChart.panelW - left - right
    }

    func sx(_ part: Double) -> CGFloat { x + CGFloat(part) * w }

    func sy(_ part: Double) -> CGFloat { y + CGFloat(part) * h }
}

struct DynoStock {
    let worked: Bool
    let redlineMove: Double
    let axisRpm: Double
    let curve: [(rpm: Double, torque: Double, power: Double)]
    let peakTorque: Double
    let peakPower: Double

    init(_ car: CarConfig, stepRpm: Double) {
        let stock = car.stockCar
        worked = car.engine != car.factoryEngine
        redlineMove = car.engine.redlineRpm - car.factoryEngine.redlineRpm
        axisRpm = Swift.max(car.engine.redlineRpm, car.factoryEngine.redlineRpm)
        curve = DynoScales.curve(stock, stepRpm)
        peakTorque = Dyno.peakTorque(stock).value
        peakPower = Dyno.peakPower(stock).value
    }

    static func samples(_ car: CarConfig, _ stepRpm: Double) -> [Double] {
        let idle = car.engine.idleRpm
        let redline = car.engine.redlineRpm
        let rpm = (0...Int((redline - idle) / stepRpm)).map { Swift.min(idle + Double($0) * stepRpm, redline) }
        return (rpm.last ?? idle) < redline ? rpm + [redline] : rpm
    }
}

struct DynoCompare {
    let before: CarConfig
    let lines: [CompareLine]
}

struct DynoScales {
    static let stepRpm = 200.0
    static let gridLines = 4

    let axisRpm: Double
    let torqueMax: Double
    let powerMax: Double
    let speedMax: Double
    let forceMax: Double
    let gearCurves: [[(speed: Double, force: Double)]]
    let factory: [(rpm: Double, torque: Double, power: Double)]
    let stock: DynoStock
    let before: [(rpm: Double, torque: Double, power: Double)]
    let now: [(rpm: Double, torque: Double, power: Double)]
    let compared: Bool
    let redlineMove: Double
    let redlineFrom: Double

    init(_ car: CarConfig, before: CarConfig? = nil) {
        var stock = car
        stock.ecu = .neutral
        let flashed = car.ecu != .neutral
        let idle = car.engine.idleRpm
        let redline = car.engine.redlineRpm
        let gears = car.transmission.gearRatios.count
        let torque = Dyno.peakTorque(car)
        let speedTop = DynoScales.niceCeil(Dyno.speedKmh(car, gear: gears - 1, rpm: redline), 50)
        let forceTop = DynoScales.niceCeil(Dyno.forceN(car, gear: 0, rpm: torque.rpm) / 1000 * 1.05, 1)
        let factoryEngine = DynoStock(car, stepRpm: DynoScales.stepRpm)
        self.stock = factoryEngine
        let beforeRedline = before?.engine.redlineRpm ?? redline
        axisRpm = Swift.max(factoryEngine.axisRpm, beforeRedline)
        torqueMax = DynoScales.niceCeil(
            Swift.max(
                torque.value, flashed ? Dyno.peakTorque(stock).value : 0, factoryEngine.worked ? factoryEngine.peakTorque : 0,
                before.map { Dyno.peakTorque($0).value } ?? 0
            ) * 1.1, 50
        )
        powerMax = DynoScales.niceCeil(
            Swift.max(
                Dyno.peakPower(car).value, flashed ? Dyno.peakPower(stock).value : 0, factoryEngine.worked ? factoryEngine.peakPower : 0,
                before.map { Dyno.peakPower($0).value } ?? 0
            ) * 1.1, 50
        )
        compared = before != nil
        redlineMove = before == nil ? factoryEngine.redlineMove : redline - beforeRedline
        redlineFrom = before == nil ? factoryEngine.curve.last?.rpm ?? redline : beforeRedline
        self.before = before.map { DynoScales.curve($0) } ?? []
        now = before == nil ? [] : DynoScales.curve(car)
        speedMax = speedTop
        forceMax = forceTop
        let samples = Int((redline - idle) / DynoScales.stepRpm) + 1
        factory = !flashed ? [] : (0..<samples).map { index in
            let rpm = Swift.min(idle + Double(index) * DynoScales.stepRpm, redline)
            return (rpm, Dyno.torqueNm(stock, rpm: rpm), Dyno.powerKw(stock, rpm: rpm))
        }
        gearCurves = (0..<gears).map { gear in
            (0..<samples).map { index in
                let rpm = Swift.min(idle + Double(index) * DynoScales.stepRpm, redline)
                return (Dyno.speedKmh(car, gear: gear, rpm: rpm) / speedTop, Dyno.forceN(car, gear: gear, rpm: rpm) / 1000 / forceTop)
            }
        }
    }

    static func curve(_ car: CarConfig, _ step: Double = stepRpm) -> [(rpm: Double, torque: Double, power: Double)] {
        DynoStock.samples(car, step).map { ($0, Dyno.torqueNm(car, rpm: $0), Dyno.powerKw(car, rpm: $0)) }
    }

    var factoryShown: Bool { !compared && !factory.isEmpty }

    var stockShown: Bool { !compared && stock.worked }

    static func niceCeil(_ value: Double, _ step: Double) -> Double { (value / step).rounded(.up) * step }

    static func ticks(_ top: Double) -> [Double] {
        (0...gridLines).map { top * Double($0) / Double(gridLines) }
    }

    var rpmTicks: Int { Int(axisRpm / 1000) }
}

struct DynoShiftRow: Equatable {
    let shift: String
    let yours: String
    let best: String
    let diff: String
    let close: Bool
    let bestSpeedKmh: Double
}

struct DynoWords {
    static let closeRpm = 150

    let texts: Texts

    func whole(_ value: Double) -> String { texts.number(value.rounded(.toNearestOrAwayFromZero), digits: 0) }

    func power(_ kw: Double) -> String { whole(kw) + " / " + whole(kw * Dyno.kwToHp) }

    func redline(_ rpm: Double, moved: Double) -> String {
        moved == 0 ? "" : texts.format("grand_gear_dyno_redline", whole(rpm), (moved > 0 ? "+" : "") + whole(moved))
    }

    func chartTorque(_ peak: DynoPeak) -> String {
        texts.format("grand_gear_dyno_peak_torque_chart", whole(peak.value), whole(peak.rpm))
    }

    func chartPower(_ peak: DynoPeak) -> String {
        texts.format("grand_gear_dyno_peak_power_chart", whole(peak.value), whole(peak.value * Dyno.kwToHp), whole(peak.rpm))
    }

    func resultTorque(_ peak: DynoPeak) -> String {
        texts.format("grand_gear_dyno_result_peak_torque_value", whole(peak.value), whole(peak.rpm))
    }

    func resultPower(_ peak: DynoPeak) -> String {
        texts.format("grand_gear_dyno_result_peak_power_value", whole(peak.value), whole(peak.value * Dyno.kwToHp), whole(peak.rpm))
    }

    func rows(_ car: CarConfig, _ shifts: [DynoShift]) throws -> [DynoShiftRow] {
        try shifts.map { shift in
            let best = try Dyno.bestShiftRpm(car, gear: shift.from - 1)
            let diff = Int((shift.rpm - best + 0.5).rounded(.down))
            return DynoShiftRow(
                shift: texts.format("grand_gear_dyno_result_shift", String(shift.from), String(shift.from + 1)),
                yours: whole(shift.rpm),
                best: best >= car.engine.redlineRpm ? texts.format("grand_gear_dyno_result_best_limiter", whole(best)) : whole(best),
                diff: (diff > 0 ? "+" : "") + String(diff),
                close: abs(diff) <= DynoWords.closeRpm,
                bestSpeedKmh: Dyno.speedKmh(car, gear: shift.from - 1, rpm: best)
            )
        }
    }
}

final class DynoGame: ObservableObject {
    static let maxFrameS = 0.1
    static let stillRpm = 10.0

    let car: CarConfig
    let words: DynoWords
    let scales: DynoScales
    private let sound: EngineSound?
    private var audioWatch: [NSObjectProtocol] = []
    private(set) var run: DynoRun
    private(set) var started = false
    private(set) var gasHeld = false
    private(set) var peakTorque = DynoPeak(value: 0, rpm: 0)
    private(set) var peakPower = DynoPeak(value: 0, rpm: 0)
    private(set) var rows: [DynoShiftRow] = []
    private(set) var problem: String?
    let lesson: Bool
    let compare: DynoCompare?
    let sameCurve: Bool
    var done: () -> Void = {}
    @Published private(set) var paused = false
    private var pendingShift = 0
    private var acc = 0.0
    private var seen = 0
    private var soundRpm: Double
    private var cues: RaceCues
    private var last: Date?

    init(
        car: CarConfig, texts: Texts, sound: EngineSound? = nil, problem: String? = nil, lesson: Bool = false, auto: Bool = false,
        compare: DynoCompare? = nil, turbo: Bool = false
    ) {
        self.car = car
        cues = RaceCues(turbo: turbo)
        self.lesson = lesson
        self.compare = compare
        words = DynoWords(texts: texts)
        scales = DynoScales(car, before: compare?.before)
        self.sound = sound
        var problem = problem
        do {
            sameCurve = try compare.map { try EngineCompare.sameCurve($0.before, car, stepRpm: DynoScales.stepRpm) } ?? false
        } catch {
            sameCurve = false
            problem = "\(error)"
        }
        self.problem = problem
        run = DynoRun(car, auto: lesson || auto)
        soundRpm = run.rpm
        audioWatch = [AVAudioSession.interruptionNotification, .AVAudioEngineConfigurationChange].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                if EngineSound.resumes(after: note) { self?.resumeSound() }
            }
        }
    }

    convenience init(data: GameData, lesson: Bool = false, auto: Bool = false, compare: DynoCompare? = nil) {
        do {
            let sound = Preferences.sound ? try EngineSound(folder: data.engineSounds, profile: data.engineProfile, redlineRpm: data.car.engine.redlineRpm) : nil
            self.init(car: data.car, texts: data.texts, sound: sound, lesson: lesson, auto: auto, compare: compare, turbo: data.turbo)
        } catch {
            self.init(car: data.car, texts: data.texts, problem: "\(error)", lesson: lesson, auto: auto, compare: compare, turbo: data.turbo)
        }
    }

    var point: CoachPoint? {
        guard lesson, !started else { return nil }
        return CoachPoint(target: "dynoGas", key: "grand_gear_coach_dyno_run", part: PrologueGuide.part(.dyno), left: true)
    }

    var rayText: String {
        guard lesson, !run.aborted else { return "" }
        let line = car.ecu != .neutral ? "dyno_gain" : "dyno_flat"
        return texts.format("grand_gear_coach_says", texts.get("grand_gear_coach_ray"), texts.get("grand_gear_coach_\(line)"))
    }

    deinit {
        audioWatch.forEach(NotificationCenter.default.removeObserver)
    }

    var texts: Texts { words.texts }

    var upEnabled: Bool { started && !run.auto && !run.finished && run.gear < run.gearCount - 1 }

    var onLimiter: Bool { run.rpm >= car.engine.redlineRpm }

    var readouts: [String] {
        let rpm = run.rpm
        let live = gasHeld || run.finished
        return [
            String(run.gear + 1),
            words.whole(rpm),
            words.whole(run.speedKmh),
            live ? words.whole(Dyno.torqueNm(car, rpm: rpm)) : "-",
            live ? words.power(Dyno.powerKw(car, rpm: rpm)) : "-",
        ]
    }

    var status: (line: String, hint: String) {
        if run.finished { return (texts.get(run.aborted ? "grand_gear_dyno_status_aborted" : "grand_gear_dyno_status_done"), "") }
        if started { return (texts.get("grand_gear_dyno_status_run"), "") }
        return (texts.get("grand_gear_dyno_status_start"), texts.get(run.auto ? "grand_gear_dyno_status_start_auto_hint" : "grand_gear_dyno_status_start_hint"))
    }

    func gas(_ held: Bool) {
        objectWillChange.send()
        gasHeld = held && !run.finished && !paused
        if gasHeld { started = true }
    }

    func up() {
        if upEnabled { pendingShift = 1 }
    }

    func toggleAuto() {
        guard !started else { return }
        objectWillChange.send()
        run.auto.toggle()
    }

    func again() {
        objectWillChange.send()
        run = DynoRun(car, auto: run.auto)
        started = false
        gasHeld = false
        pendingShift = 0
        acc = 0
        seen = 0
        peakTorque = DynoPeak(value: 0, rpm: 0)
        peakPower = DynoPeak(value: 0, rpm: 0)
        rows = []
        soundRpm = run.rpm
        cues = RaceCues(turbo: cues.turbo)
    }

    func frame(_ date: Date) {
        defer { last = date }
        guard let last, !paused else { return }
        advance(date.timeIntervalSince(last))
    }

    func advance(_ passed: Double) {
        let delta = Swift.max(passed, 0)
        if started && !run.finished {
            objectWillChange.send()
            acc += Swift.min(delta, DynoGame.maxFrameS)
            while acc >= Sim.dt && !run.finished {
                run.step(throttle: gasHeld ? 1 : 0, shift: pendingShift)
                pendingShift = 0
                acc -= Sim.dt
            }
            trackPeaks()
            if run.finished { finish() }
        }
        let gas = started && !run.finished && gasHeld
        let wasStill = still
        soundRpm = run.finished ? EngineRpm.settle(shown: soundRpm, idleRpm: car.engine.idleRpm, delta: delta) : run.rpm
        sound?.update(
            rpm: soundRpm,
            throttleTarget: gas ? 1 : 0,
            delta: delta,
            limiter: gas && !run.shifting && run.rpm >= car.engine.redlineRpm - 1,
            shifting: gas && run.shifting
        )
        Sounds.shared.play(cues.step(started: started, gear: run.gear, finished: run.finished))
        if still && !wasStill { objectWillChange.send() }
    }

    var still: Bool { run.finished && abs(soundRpm - car.engine.idleRpm) < DynoGame.stillRpm }

    private func trackPeaks() {
        for point in run.points[seen...] {
            if point.torqueNm > peakTorque.value { peakTorque = DynoPeak(value: point.torqueNm, rpm: point.rpm) }
            if point.powerKw > peakPower.value { peakPower = DynoPeak(value: point.powerKw, rpm: point.rpm) }
        }
        seen = run.points.count
    }

    private func finish() {
        gasHeld = false
        if lesson && !run.aborted { done() }
        do {
            rows = try words.rows(car, run.shifts)
        } catch {
            problem = "\(error)"
        }
    }

    func close() {
        setActive(false)
    }

    func setActive(_ active: Bool) {
        paused = !active
        last = nil
        if active {
            resumeSound()
        } else {
            gasHeld = false
            sound?.pause()
        }
    }

    private func resumeSound() {
        guard let sound, !paused else { return }
        do {
            try sound.resume()
        } catch {
            problem = "\(error)"
        }
    }
}
