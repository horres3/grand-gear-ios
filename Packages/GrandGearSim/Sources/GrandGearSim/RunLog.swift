private let gasBit: UInt8 = 1
private let upBit: UInt8 = 2
private let downBit: UInt8 = 4
private let autoBit: UInt8 = 8

public struct RunLog: Equatable {
    private var codes: [UInt8] = []

    public init() {
        codes.reserveCapacity(1024)
    }

    public var size: Int { codes.count }

    public mutating func add(throttle: Double, shift: Int, autoShift: Bool) throws {
        try require(throttle == 0.0 || throttle == 1.0, "run log: throttle must be 0 or 1")
        try require((-1...1).contains(shift), "run log: shift must be -1, 0 or 1")
        var code: UInt8 = 0
        if throttle == 1.0 { code |= gasBit }
        if shift == 1 { code |= upBit }
        if shift == -1 { code |= downBit }
        if autoShift { code |= autoBit }
        codes.append(code)
    }

    public func throttle(_ step: Int) -> Double { codes[step] & gasBit != 0 ? 1.0 : 0.0 }

    public func shift(_ step: Int) -> Int {
        if codes[step] & upBit != 0 { return 1 }
        if codes[step] & downBit != 0 { return -1 }
        return 0
    }

    public func autoShift(_ step: Int) -> Bool { codes[step] & autoBit != 0 }
}

public enum RunReplay {
    public static func race(_ car: CarConfig, distanceM: Double, suspension: SuspensionConfig?, log: RunLog) throws -> Race {
        let race = try Race(car: car, distanceM: distanceM, input: RaceInput(autoShift: log.size > 0 && log.autoShift(0)), suspension: suspension)
        var step = 0
        while step < log.size && !race.finished {
            race.autoShift = log.autoShift(step)
            race.step(throttle: log.throttle(step), shift: log.shift(step))
            step += 1
        }
        return race
    }
}
