import GrandGearSim

final class RaceRunner {
    private static let longestFrameS = 0.1

    let race: Race
    private(set) var started = false
    private var acc = 0.0
    private var pendingShift = 0

    init(car: CarConfig, distanceM: Double, autoShift: Bool, suspension: SuspensionConfig) throws {
        race = try Race(car: car, distanceM: distanceM, input: RaceInput(autoShift: autoShift), suspension: suspension)
    }

    func shift(_ delta: Int) {
        pendingShift = delta
    }

    func dropLeftover() {
        acc = 0
    }

    func advance(delta: Double, gas: Bool) {
        if gas { started = true }
        guard started, !race.finished else { return }
        acc += Swift.min(delta, RaceRunner.longestFrameS)
        let throttle = gas ? 1.0 : 0.0
        while acc >= Sim.dt, !race.finished {
            race.step(throttle: throttle, shift: pendingShift)
            pendingShift = 0
            acc -= Sim.dt
        }
    }
}
