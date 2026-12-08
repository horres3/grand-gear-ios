public struct CarSave: Equatable {
    public let flashShare: Double
    public let fuel: [Double]
    public let ignition: [Double]
    public let suspension: [Double]
    public let gearShare: Double

    public init(flashShare: Double, fuel: [Double], ignition: [Double], suspension: [Double], gearShare: Double) {
        self.flashShare = flashShare
        self.fuel = fuel
        self.ignition = ignition
        self.suspension = suspension
        self.gearShare = gearShare
    }
}

public enum CarSaves {
    public static func toJson(_ cars: [String: CarSave]) throws -> String {
        let entries = try cars.sorted { $0.key < $1.key }.map { id, c -> String in
            try require(!id.unicodeScalars.contains { $0 == "\"" || $0 == "\\" || $0.value < 0x20 }, "save: bad car id \(id)")
            let fuel = c.fuel.map(kotlinDouble).joined(separator: ",")
            let ignition = c.ignition.map(kotlinDouble).joined(separator: ",")
            let suspension = c.suspension.map(kotlinDouble).joined(separator: ",")
            return "\"\(id)\":{\"flash\":\(kotlinDouble(c.flashShare)),\"fuel\":[\(fuel)],\"ignition\":[\(ignition)],"
                + "\"suspension\":[\(suspension)],\"gear\":\(kotlinDouble(c.gearShare))}"
        }
        return "{\(entries.joined(separator: ","))}"
    }

    public static func fromMap(_ map: [String: JsonValue]) throws -> [String: CarSave] {
        func number(_ from: [String: JsonValue], _ key: String) throws -> Double {
            guard let value = from[key]?.number else { throw SimError("save: \(key) is missing") }
            return value
        }
        func numbers(_ from: [String: JsonValue], _ key: String) throws -> [Double] {
            guard let items = from[key]?.array else { throw SimError("save: \(key) is missing") }
            return try items.map { item in
                guard let value = item.number else { throw SimError("save: \(key) must hold numbers") }
                return value
            }
        }
        var cars: [String: CarSave] = [:]
        for (id, value) in map {
            guard let c = value.object else { throw SimError("save: car \(id)") }
            let save = CarSave(
                flashShare: try number(c, "flash"), fuel: try numbers(c, "fuel"), ignition: try numbers(c, "ignition"),
                suspension: try numbers(c, "suspension"), gearShare: try number(c, "gear")
            )
            try require(
                save.suspension.count == 3 && (0.0...1.0).contains(save.flashShare) && (0.0...1.0).contains(save.gearShare), "save: bad numbers of car \(id)"
            )
            cars[id] = save
        }
        return cars
    }
}

public func kotlinDouble(_ value: Double) -> String {
    if value.isNaN { return "NaN" }
    if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }
    let sign = value.sign == .minus ? "-" : ""
    if value == 0 { return sign + "0.0" }
    let text = "\(value.magnitude)"
    let parts = text.split(separator: "e", maxSplits: 1)
    let mantissa = String(parts[0])
    let exponent = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
    var digits = mantissa.replacingOccurrences(of: ".", with: "")
    var point = (mantissa.firstIndex(of: ".").map { mantissa.distance(from: mantissa.startIndex, to: $0) } ?? mantissa.count) + exponent
    while digits.hasPrefix("0") {
        digits.removeFirst()
        point -= 1
    }
    while digits.hasSuffix("0") { digits.removeLast() }
    if value.magnitude >= 1e-3 && value.magnitude < 1e7 {
        if point <= 0 { return sign + "0." + String(repeating: "0", count: -point) + digits }
        if point >= digits.count { return sign + digits + String(repeating: "0", count: point - digits.count) + ".0" }
        return sign + digits.prefix(point) + "." + digits.dropFirst(point)
    }
    let rest = digits.dropFirst()
    return sign + digits.prefix(1) + "." + (rest.isEmpty ? "0" : rest) + "E" + String(point - 1)
}
