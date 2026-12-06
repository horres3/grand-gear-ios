public enum Ecu {
    public static let size = 8
    public static let min = 0.8
    public static let max = 1.2
    public static let fuelBest = 1.06
    public static let knockTorqueCut = 0.6
}

public struct EcuMap: Equatable {
    public let cells: [Double]

    public init(cells: [Double]) throws {
        try require(cells.count == Ecu.size * Ecu.size, "ECU map must be 8x8")
        try require(cells.allSatisfy { $0 >= Ecu.min && $0 <= Ecu.max }, "ECU values must be in \(Ecu.min)..\(Ecu.max)")
        self.cells = cells
    }

    private init(unchecked cells: [Double]) {
        self.cells = cells
    }

    public static let stock = EcuMap(unchecked: Array(repeating: 1.0, count: Ecu.size * Ecu.size))

    public static func flat(_ value: Double) throws -> EcuMap {
        try EcuMap(cells: Array(repeating: value, count: Ecu.size * Ecu.size))
    }

    public static func build(_ f: (_ rpmIndex: Int, _ loadIndex: Int) -> Double) throws -> EcuMap {
        try EcuMap(cells: (0..<(Ecu.size * Ecu.size)).map { f($0 % Ecu.size, $0 / Ecu.size) })
    }

    public func cell(load: Int, rpm: Int) -> Double {
        cells[load * Ecu.size + rpm]
    }

    public func sample(rpmFraction: Double, load: Double) -> Double {
        let fx = coerce(rpmFraction, 0.0, 1.0) * Double(Ecu.size - 1)
        let fy = coerce(load, 0.0, 1.0) * Double(Ecu.size - 1)
        let x0 = Swift.min(Int(fx), Ecu.size - 2)
        let y0 = Swift.min(Int(fy), Ecu.size - 2)
        let tx = fx - Double(x0)
        let ty = fy - Double(y0)
        let top = cell(load: y0, rpm: x0) * (1 - tx) + cell(load: y0, rpm: x0 + 1) * tx
        let bottom = cell(load: y0 + 1, rpm: x0) * (1 - tx) + cell(load: y0 + 1, rpm: x0 + 1) * tx
        return top * (1 - ty) + bottom * ty
    }
}

public struct EcuMaps: Equatable {
    public let fuel: EcuMap
    public let ignition: EcuMap

    public init(fuel: EcuMap, ignition: EcuMap) {
        self.fuel = fuel
        self.ignition = ignition
    }

    public static let neutral = EcuMaps(fuel: .stock, ignition: .stock)
}

public func fuelTorqueFactor(_ k: Double) -> Double {
    let d = k - 1.0
    return 1.0 + 1.2 * d - 10.0 * d * d
}

public enum EngineModel {
    public static func rpmFraction(_ e: EngineSpec, rpm: Double) -> Double {
        coerce((rpm - e.idleRpm) / (e.redlineRpm - e.idleRpm), 0.0, 1.0)
    }

    public static func knockRisk(_ car: CarConfig, rpm: Double, load: Double) -> Double {
        let f = rpmFraction(car.engine, rpm: rpm)
        return EcuSafety.risk(
            rpmFraction: f,
            load: load,
            fuel: car.ecu.fuel.sample(rpmFraction: f, load: load),
            ignition: car.ecu.ignition.sample(rpmFraction: f, load: load),
            margin: car.engine.knockMargin
        )
    }

    public static func torqueNm(_ car: CarConfig, rpm: Double, load: Double, risk: Double) -> Double {
        let e = car.engine
        let f = rpmFraction(e, rpm: rpm)
        let fuel = car.ecu.fuel.sample(rpmFraction: f, load: load)
        let ign = car.ecu.ignition.sample(rpmFraction: f, load: load)
        let loss = 15.0 + 0.008 * rpm
        return e.baseTorque(rpm: rpm) * fuelTorqueFactor(fuel) * ign * load * (1 - Ecu.knockTorqueCut * risk) - loss * (1 - load)
    }
}

public enum EcuSafety {
    public static let richMax = 1.12
    private static let riskSpan = 0.08

    public static func ignitionMax(rpmFraction: Double, load: Double, fuel: Double, margin: Double = 0.0) -> Double {
        let base = 1.14 - 0.08 * load - 0.04 * (1 - rpmFraction) * load
        return base + 0.4 * javaMax(0.0, javaMin(fuel, richMax) - 1.0) + margin
    }

    public static func leanMin(load: Double) -> Double {
        0.9 + 0.1 * load
    }

    public static func risk(rpmFraction: Double, load: Double, fuel: Double, ignition: Double, margin: Double = 0.0) -> Double {
        let ign = javaMax(0.0, ignition - ignitionMax(rpmFraction: rpmFraction, load: load, fuel: fuel, margin: margin))
        let lean = javaMax(0.0, leanMin(load: load) - fuel)
        let rich = javaMax(0.0, fuel - richMax)
        return coerce((ign + lean + rich) / riskSpan, 0.0, 1.0)
    }
}
