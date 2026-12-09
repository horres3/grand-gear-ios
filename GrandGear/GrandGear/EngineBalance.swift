import Foundation
import GrandGearSim

struct DialArc {
    let zone: FlashZone
    let fromDeg: Double
    let sweepDeg: Double

    var midDeg: Double { fromDeg + sweepDeg / 2 }
}

enum BalanceDial {
    static let markDeg = 90.0

    static func angle(_ offset: Double) -> Double { markDeg - offset * 360 }

    private static func arc(_ zone: FlashZone, _ from: Double, _ width: Double) -> DialArc { DialArc(zone: zone, fromDeg: angle(from + width), sweepDeg: width * 360) }

    static func red(_ cfg: BalanceConfig) -> DialArc { arc(.red, cfg.redFrom, cfg.redWidth) }

    static func blue(_ run: BalanceRun) -> DialArc { arc(.blue, -run.blueWidth / 2, run.blueWidth) }

    static func purple(_ run: BalanceRun, _ weight: Int) -> DialArc { arc(.purple, run.purpleStart(weight), run.purpleWidth) }

    static func blueMarkDeg(_ run: BalanceRun, _ weight: Int) -> Double {
        let half = run.blueWidth / 2
        let purple = run.purpleStart(weight)
        let before = purple + half
        let after = half - purple - run.purpleWidth
        return before > after ? angle(-half + before / 2) : angle(half - after / 2)
    }

    static func runout(_ placed: Int) -> Double { 1 / Double(1 << Swift.min(Swift.max(placed, 0), 8)) }
}

final class BalanceTry {
    private let allowed: Bool
    private let stock: () -> Int
    private let spend: () -> Bool
    private(set) var picked = false
    private(set) var started = false
    private(set) var extraAttempts = 0

    init(allowed: Bool, stock: @escaping () -> Int, spend: @escaping () -> Bool) {
        self.allowed = allowed
        self.stock = stock
        self.spend = spend
    }

    var offered: Bool { allowed && !started && stock() > 0 }

    @discardableResult
    func toggle() -> Bool {
        guard offered else { return false }
        picked.toggle()
        return true
    }

    @discardableResult
    func start() -> Int {
        if started { return extraAttempts }
        let take = offered && picked
        started = true
        picked = false
        extraAttempts = take && spend() ? 1 : 0
        return extraAttempts
    }
}

final class BalanceGame: ObservableObject {
    static let maxFrameS = 0.1
    static let pressFlashS = 0.4
    static let hitLockS = 0.25
    static let assemblyS = 1.2

    let cfg: BalanceConfig
    let order: WorkOrder
    let practice: Bool
    let extraTry: BalanceTry
    let redArc: DialArc
    let blueArc: DialArc
    let purpleArcs: [DialArc]
    let blueMarks: [Double]
    private let install: (FitOutcome) -> InstallResult
    private var script: [FlashZone]
    private(set) var run: BalanceRun
    private let spare: BalanceRun
    private(set) var started = false
    private(set) var waiting = true
    private(set) var leaving = false
    private(set) var concluded = false
    private(set) var fitted = false
    private(set) var assembly = 0.0
    private(set) var flashT = 0.0
    private(set) var lockT = 0.0
    private(set) var greyNote = false
    private(set) var clock = 0.0
    private(set) var result: InstallResult?
    private(set) var practiced = false
    @Published private(set) var paused = false
    private var pressPending = false
    private var acc = 0.0
    private var last: Date?

    init(
        cfg: BalanceConfig, order: WorkOrder, seed: Int64, hits: [FlashZone] = [], practice: Bool = false, stock: @escaping () -> Int, spend: @escaping () -> Bool,
        install: @escaping (FitOutcome) -> InstallResult
    ) throws {
        self.cfg = cfg
        self.order = order
        self.practice = practice
        self.install = install
        script = hits
        let run = try BalanceRun(cfg, seed: seed, tier: order.tier)
        self.run = run
        spare = try BalanceRun(cfg, seed: seed, tier: order.tier, extraAttempts: 1)
        extraTry = BalanceTry(allowed: !practice, stock: stock, spend: spend)
        redArc = BalanceDial.red(cfg)
        blueArc = BalanceDial.blue(run)
        purpleArcs = (0..<cfg.weights).map { BalanceDial.purple(run, $0) }
        blueMarks = (0..<cfg.weights).map { BalanceDial.blueMarkDeg(run, $0) }
    }

    var weightNow: Int { Swift.min(run.weight, cfg.weights - 1) }

    var resultShown: Bool { concluded && assembly <= 0 }

    var stopped: Bool { waiting && started && !leaving && !concluded }

    var covered: Bool { leaving || concluded || stopped || practiced }

    var point: CoachPoint? {
        guard practice, !started, !covered else { return nil }
        return CoachPoint(target: "balancePress", key: "grand_gear_coach_balance_practice", part: 0, mode: .hint, skip: false, left: true)
    }

    var spotDeg: Double { BalanceDial.angle(started ? run.offset : run.start(weightNow)) }

    var outcome: FitOutcome? { fitted ? run.outcome : .red }

    func press() {
        objectWillChange.send()
        if concluded || leaving { return }
        if waiting {
            if started {
                waiting = false
            } else if practice {
                waiting = false
                started = true
            } else {
                begin()
            }
            return
        }
        if lockT <= 0 { pressPending = true }
    }

    func resume() {
        objectWillChange.send()
        if stopped { waiting = false }
    }

    func toggleTry() {
        guard !started else { return }
        objectWillChange.send()
        extraTry.toggle()
    }

    func back() -> Bool {
        guard !practice, started, !concluded else { return false }
        objectWillChange.send()
        leaving = true
        waiting = true
        return true
    }

    func stay() {
        objectWillChange.send()
        leaving = false
    }

    func leave() {
        objectWillChange.send()
        leaving = false
        conclude(.red)
    }

    private func begin() {
        if extraTry.start() > 0 { run = spare }
        waiting = false
        started = true
    }

    func setActive(_ active: Bool) {
        paused = !active
        last = nil
        guard !active else { return }
        if started && !concluded && !practiced { waiting = true }
        pressPending = false
    }

    func frame(_ date: Date) {
        defer { last = date }
        guard let last, !paused else { return }
        advance(date.timeIntervalSince(last))
    }

    func advance(_ passed: Double) {
        let dt = Swift.min(Swift.max(passed, 0), BalanceGame.maxFrameS)
        objectWillChange.send()
        clock += dt
        if flashT > 0 { flashT = Swift.max(0, flashT - dt) }
        if lockT > 0 { lockT = Swift.max(0, lockT - dt) }
        if concluded {
            if assembly > 0 { assembly = Swift.max(0, assembly - dt) }
            return
        }
        if waiting || leaving || practiced { return }
        acc += dt
        while acc >= Sim.dt && !run.finished {
            let press = pressPending && (script.first.map { $0 == run.zone } ?? true)
            if press { script = Array(script.dropFirst()) }
            if press || script.isEmpty { pressPending = false }
            run.step(press: press)
            if press { pressed() }
            acc -= Sim.dt
            if practice && press {
                practiced = true
                return
            }
        }
        if !practice, let outcome = run.outcome { conclude(outcome) }
    }

    private func pressed() {
        guard let zone = run.lastPress else { return }
        flashT = BalanceGame.pressFlashS
        greyNote = zone == .grey
        Sounds.shared.play(MiniGameSounds.balance(zone))
        switch zone {
        case .red: Buzz.pulse(1)
        case .grey: Buzz.pulse(0.4)
        default: break
        }
        if zone == .blue || zone == .purple { lockT = BalanceGame.hitLockS }
    }

    private func conclude(_ outcome: FitOutcome) {
        if concluded { return }
        concluded = true
        waiting = false
        let result = install(outcome)
        self.result = result
        guard case .fitted = result else { return }
        fitted = true
        assembly = BalanceGame.assemblyS
    }
}
