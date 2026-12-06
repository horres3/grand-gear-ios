public struct DynoPeak: Equatable {
    public let value: Double
    public let rpm: Double
}

public enum Dyno {
    private static let rpmStep = 10.0

    public static func torqueNm(_ car: CarConfig, rpm: Double) -> Double {
        EngineModel.torqueNm(car, rpm: rpm, load: 1.0, risk: EngineModel.knockRisk(car, rpm: rpm, load: 1.0))
    }

    public static func peakTorque(_ car: CarConfig) -> DynoPeak {
        var best = DynoPeak(value: -Double.infinity, rpm: 0.0)
        var r = car.engine.idleRpm
        while r <= car.engine.redlineRpm {
            let v = torqueNm(car, rpm: r)
            if v > best.value { best = DynoPeak(value: v, rpm: r) }
            r += rpmStep
        }
        return best
    }
}
