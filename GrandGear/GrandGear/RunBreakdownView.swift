import GrandGearSim

func javaRound(_ value: Double) -> Int {
    if value.isNaN { return 0 }
    let r = (value + 0.5).rounded(.down)
    if r >= 9.223372036854775807e18 { return Int.max }
    if r <= -9.223372036854775808e18 { return Int.min }
    return Int(r)
}

private func floorDiv(_ a: Int, _ b: Int) -> Int {
    let q = a / b
    return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
}

enum Tenths {
    static func split(_ seconds: [Double]) -> [Int] {
        let milli = seconds.map { javaRound($0 * 1000) }
        var out = milli.map { floorDiv($0, 100) }
        var extra = floorDiv(milli.reduce(0, &+) &+ 50, 100) &- out.reduce(0, &+)
        let order = seconds.indices.sorted { a, b in
            let ra = milli[a] - out[a] * 100
            let rb = milli[b] - out[b] * 100
            return ra != rb ? ra > rb : a < b
        }
        for i in order {
            if extra <= 0 { break }
            out[i] += 1
            extra -= 1
        }
        return out
    }
}

struct BreakdownLine {
    let loss: Loss?
    let tenths: Int
    let count: Int
}

struct BreakdownSection {
    static let shownS = 0.05
    static let maxLines = 4

    let lines: [BreakdownLine]
    let rest: BreakdownLine?

    var tenths: Int { lines.reduce(0) { $0 + $1.tenths } + (rest?.tenths ?? 0) }

    init(_ losses: [Loss]) {
        let live = losses.filter { $0.seconds != 0.0 }
        let candidates = live.indices.filter { i in
            guard abs(live[i].seconds) >= BreakdownSection.shownS else { return false }
            if case let .shift(_, _, _, _, reached) = live[i] { return reached }
            return true
        }
        var shown = candidates
        if shown.count + (shown.count < live.count ? 1 : 0) > BreakdownSection.maxLines {
            let top = candidates.sorted { a, b in
                let sa = abs(live[a].seconds)
                let sb = abs(live[b].seconds)
                return sa != sb ? sa > sb : a < b
            }.prefix(BreakdownSection.maxLines - 1)
            shown = candidates.filter { top.contains($0) }
        }
        let rest = live.indices.filter { !shown.contains($0) }
        var seconds = shown.map { live[$0].seconds }
        if !rest.isEmpty { seconds.append(rest.reduce(0.0) { $0 + live[$1].seconds }) }
        let tenths = Tenths.split(seconds)
        lines = shown.enumerated().map { BreakdownLine(loss: live[$0.element], tenths: tenths[$0.offset], count: 1) }
        self.rest = rest.isEmpty ? nil : BreakdownLine(loss: nil, tenths: tenths[tenths.count - 1], count: rest.count)
    }
}

enum TimeMark {
    case limit
    case rival
    case lamps
    case run
}

struct BreakdownView {
    let run: RunBreakdown
    let rivalTime: Double?
    let driving: BreakdownSection
    let machine: BreakdownSection
    let verdict: Verdict
    let lost: Bool
    let biggest: BreakdownLine?
    let times: [(mark: TimeMark, time: Double)]

    init(_ run: RunBreakdown, rivalTime: Double?) {
        self.run = run
        self.rivalTime = rivalTime
        driving = BreakdownSection(run.driving)
        machine = BreakdownSection(run.machine)
        verdict = run.verdict(rivalTime: rivalTime, cleanBelowS: BreakdownSection.shownS)
        lost = rivalTime.map { run.time >= $0 } ?? false
        let pool: [BreakdownLine]
        switch verdict {
        case .driving: pool = driving.lines
        case .tune: pool = machine.lines
        case .clean: pool = []
        }
        var best: BreakdownLine?
        for line in pool where line.tenths > 0 && (line.loss?.seconds ?? 0) > 0 {
            if best == nil || (line.loss?.seconds ?? 0) > (best?.loss?.seconds ?? 0) { best = line }
        }
        biggest = best
        var marks: [(mark: TimeMark, time: Double)] = [(.limit, run.ceiling)]
        if let rivalTime { marks.append((.rival, rivalTime)) }
        marks.append((.lamps, run.reference))
        marks.append((.run, run.time))
        times = marks.enumerated().sorted { a, b in
            a.element.time != b.element.time ? a.element.time < b.element.time : a.offset < b.offset
        }.map { $0.element }
    }
}

struct RunSnapshot {
    let result: RaceResult
    let ecu: Int
    let gearbox: Int
    let suspension: Int
    let automatic: Bool
    var engine: [String: Double] = [:]
}

enum TunePiece {
    case ecu
    case gearbox
    case suspension
    case engine
    case shifting
}

struct TuneChange {
    let piece: TunePiece
    let from: Int
    let to: Int
}

enum Split: CaseIterable {
    case start
    case eighth
    case quarter
    case finish
    case speed
}

enum RunCompare {
    static func changes(_ before: RunSnapshot, _ now: RunSnapshot) -> [TuneChange] {
        var out: [TuneChange] = []
        if before.ecu != now.ecu { out.append(TuneChange(piece: .ecu, from: before.ecu, to: now.ecu)) }
        if before.gearbox != now.gearbox { out.append(TuneChange(piece: .gearbox, from: before.gearbox, to: now.gearbox)) }
        if before.suspension != now.suspension { out.append(TuneChange(piece: .suspension, from: before.suspension, to: now.suspension)) }
        if before.engine != now.engine { out.append(TuneChange(piece: .engine, from: before.engine.count, to: now.engine.count)) }
        if before.automatic != now.automatic {
            out.append(TuneChange(piece: .shifting, from: before.automatic ? 1 : 0, to: now.automatic ? 1 : 0))
        }
        return out
    }

    static func shown(_ split: Split, _ r: RaceResult) -> Int? {
        switch split {
        case .start: return r.time60ft.map { javaRound($0 * 100) }
        case .eighth: return r.timeEighth.map { javaRound($0 * 100) }
        case .quarter: return r.timeQuarter.map { javaRound($0 * 100) }
        case .finish: return r.timeFinish.map { javaRound($0 * 100) }
        case .speed: return javaRound(r.finishSpeedMs * Units.msToKmh)
        }
    }

    static func difference(_ split: Split, _ before: RaceResult, _ now: RaceResult) -> Int? {
        guard let a = shown(split, before), let b = shown(split, now) else { return nil }
        return b - a
    }
}

enum FasterCar {
    static func name(lost: Bool, detonation: Bool, automatic: Bool, ownLights: Double, others: [(name: String, time: Double)]) -> String? {
        if !lost || detonation || automatic { return nil }
        var best: (name: String, time: Double)?
        for other in others where other.time < ownLights {
            if best == nil || other.time < best!.time { best = other }
        }
        return best?.name
    }
}

enum LastRuns {
    private static var runs: [String: RunSnapshot] = [:]

    static func swap(carId: String, distanceM: Double, _ run: RunSnapshot) -> RunSnapshot? {
        let key = "\(carId):\(javaRound(distanceM))"
        let before = runs[key]
        runs[key] = run
        return before
    }
}
