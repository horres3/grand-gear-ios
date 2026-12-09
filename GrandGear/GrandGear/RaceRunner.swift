import GrandGearSim

final class RaceRunner {
    private static let longestFrameS = 0.1

    let race: Race
    let rival: Race?
    private(set) var started = false
    private(set) var holding = false
    private(set) var log = RunLog()
    private(set) var logError: Error?
    private(set) var autoShifted = false
    private var acc = 0.0
    private var pendingShift = 0
    private var pausedOnce = false
    private let lesson: PrologueStep?
    private let shiftLightRpm: Double

    init(car: CarConfig, distanceM: Double, autoShift: Bool, suspension: SuspensionConfig, rival: CarConfig? = nil, lesson: PrologueStep? = nil) throws {
        self.lesson = lesson
        shiftLightRpm = car.shiftLightRpm
        race = try Race(car: car, distanceM: distanceM, input: RaceInput(autoShift: autoShift), suspension: suspension)
        self.rival = try rival.map { try Race(car: $0, distanceM: distanceM, input: RaceInput(autoShift: true), suspension: suspension) }
    }

    func shift(_ delta: Int) {
        pendingShift = delta
        if delta > 0 { holding = false }
    }

    var runLog: Result<RunLog, Error> { logError.map { .failure($0) } ?? .success(log) }

    func dropLeftover() {
        acc = 0
    }

    func advance(delta: Double, gas: Bool) {
        if gas { started = true }
        guard started, !race.finished, !holding else { return }
        acc += Swift.min(delta, RaceRunner.longestFrameS)
        let throttle = gas ? 1.0 : 0.0
        while acc >= Sim.dt, !race.finished {
            if pendingShift == 0, PrologueGuide.pauseForShift(lesson, alreadyPaused: pausedOnce, gear: race.gear, rpm: race.rpm, shiftLightRpm: shiftLightRpm) {
                holding = true
                pausedOnce = true
                acc = 0
                break
            }
            let gearBefore = race.gear
            if logError == nil {
                do { try log.add(throttle: throttle, shift: pendingShift, autoShift: race.autoShift) } catch { logError = error }
            }
            race.step(throttle: throttle, shift: pendingShift)
            if race.gear > gearBefore && pendingShift == 0 { autoShifted = true }
            if let rival, !rival.finished { rival.step(throttle: 1.0, shift: 0) }
            pendingShift = 0
            acc -= Sim.dt
        }
    }
}
