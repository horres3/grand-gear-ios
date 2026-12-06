import GrandGearSim
import XCTest

final class GoldenRacesTests: XCTestCase {
    private struct Mismatch {
        let race: String
        let detail: String
    }

    private func golden() throws -> [String: JsonValue] {
        guard let root = try Json.parse(try SharedData.text("sim/golden/races.json")).object else {
            throw SimError("golden: the root must be an object")
        }
        return root
    }

    func testFormatAndStep() throws {
        let root = try golden()
        XCTAssertEqual(root["format"]?.number, 1)
        XCTAssertEqual(try double(root["dt"], "dt").bitPattern, Sim.dt.bitPattern)
    }

    func testSeedRandomMatchesKotlin() throws {
        guard let random = try golden()["random"]?.object,
              let seed = random["seed"]?.number,
              let longs = random["longs"]?.array,
              let ints = random["boundedInts"]?.array else {
            throw SimError("golden: random is missing")
        }
        XCTAssertEqual(longs.count, 1000)
        let a = SeedRandom(seed: Int64(seed))
        for (i, expected) in longs.enumerated() {
            guard let hex = expected.string, let bits = UInt64(hex, radix: 16) else { throw SimError("golden: bad long \(i)") }
            XCTAssertEqual(UInt64(bitPattern: a.nextLong()), bits, "nextLong \(i)")
        }
        let b = SeedRandom(seed: Int64(seed))
        for (i, expected) in ints.enumerated() {
            XCTAssertEqual(Double(try b.nextInt(bound: i + 1)), expected.number, "nextInt \(i)")
        }
    }

    func testEveryGoldenRaceMatchesKotlin() throws {
        guard let races = try golden()["races"]?.array else { throw SimError("golden: races is missing") }
        XCTAssertEqual(races.count, 70)
        var mismatches: [Mismatch] = []
        for entry in races {
            guard let race = entry.object, let id = race["id"]?.string else { throw SimError("golden: a race has no id") }
            if let detail = try firstMismatch(race, id) { mismatches.append(Mismatch(race: id, detail: detail)) }
        }
        let report = mismatches.map { "\($0.race): \($0.detail)" }.joined(separator: "\n")
        XCTAssertTrue(mismatches.isEmpty, "\(mismatches.count) of \(races.count) golden races differ from the Kotlin model:\n\(report)")
    }

    private func firstMismatch(_ golden: [String: JsonValue], _ id: String) throws -> String? {
        guard let carId = golden["car"]?.string,
              let autoShift = golden["autoShift"]?.bool,
              let withSuspension = golden["suspension"]?.bool,
              let actionList = golden["actions"]?.array,
              let checkpoints = golden["checkpoints"]?.array,
              let expected = golden["result"]?.object else {
            throw SimError("golden \(id): a field is missing")
        }
        var car = try SharedData.car(carId)
        if let maps = golden["ecu"]?.object {
            car.ecu = EcuMaps(
                fuel: try EcuMap(cells: try doubles(maps["fuel"], "\(id) fuel")),
                ignition: try EcuMap(cells: try doubles(maps["ignition"], "\(id) ignition"))
            )
        }
        if let setup = golden["suspensionSetup"]?.object {
            car.suspension = try Suspension(
                stiffnessNPerM: try double(setup["stiffnessNPerM"], "\(id) stiffness"),
                dampingNsPerM: try double(setup["dampingNsPerM"], "\(id) damping"),
                clearanceM: try double(setup["clearanceM"], "\(id) clearance")
            )
        }
        let actions = try actionList.map { item -> RaceAction in
            guard let a = item.object, let kind = a["kind"]?.string else { throw SimError("golden \(id): bad action") }
            let t = try double(a["t"], "\(id) action t")
            if kind == "throttle" { return .throttle(t: t, value: try double(a["value"], "\(id) throttle")) }
            guard kind == "shift", let delta = a["delta"]?.number else { throw SimError("golden \(id): bad action \(kind)") }
            return .shift(t: t, delta: Int(delta))
        }
        let input = RaceInput(actions: actions, autoShift: autoShift, launchRpm: try optionalDouble(golden["launchRpm"], "\(id) launchRpm"))
        let distance = try double(golden["distanceM"], "\(id) distance")
        let cfg = withSuspension ? try SharedData.suspension() : nil
        let race = try Race(car: car, distanceM: distance, input: input, suspension: cfg)
        var script = RaceScript(input)
        var step = 0
        var next = 0
        while !race.finished {
            script.advance(race)
            step += 1
            guard next < checkpoints.count, let point = checkpoints[next].object, let at = point["step"]?.number else { continue }
            if Int(at) != step { continue }
            next += 1
            let fields: [(String, Double)] = [
                ("time", race.time), ("x", race.x), ("speed", race.speed),
                ("rpm", race.rpm), ("knockRisk", race.knockRisk), ("wear", race.wear),
            ]
            for (name, actual) in fields {
                let want = try double(point[name], "\(id) \(name)")
                if want.bitPattern != actual.bitPattern {
                    return "step \(step) \(name): Kotlin \(want), Swift \(actual), \(ulps(want, actual))"
                }
            }
            if point["gear"]?.number != Double(race.gear) { return "step \(step) gear: Swift \(race.gear)" }
        }
        if next != checkpoints.count { return "finished at step \(step), Kotlin has \(checkpoints.count - next) more checkpoints" }
        if expected["steps"]?.number != Double(step) { return "steps: Swift \(step)" }
        let result = race.result()
        let optionals: [(String, Double?)] = [
            ("time60ft", result.time60ft), ("timeEighth", result.timeEighth),
            ("timeQuarter", result.timeQuarter), ("timeFinish", result.timeFinish),
            ("finishSpeedMs", result.finishSpeedMs), ("maxRpm", result.maxRpm), ("engineWear", result.engineWear),
        ]
        for (name, actual) in optionals {
            let want = try optionalDouble(expected[name], "\(id) \(name)")
            if want?.bitPattern != actual?.bitPattern { return "result \(name): Kotlin \(String(describing: want)), Swift \(String(describing: actual))" }
        }
        if expected["detonation"]?.bool != result.detonation { return "result detonation: Swift \(result.detonation)" }
        if expected["bottomedOut"]?.bool != result.bottomedOut { return "result bottomedOut: Swift \(result.bottomedOut)" }
        if try simulate(car, input, distanceM: distance, suspension: cfg) != result { return "simulate() differs from the stepped race" }
        return nil
    }

    private func doubles(_ value: JsonValue?, _ what: String) throws -> [Double] {
        guard let list = value?.array else { throw SimError("golden: \(what) is missing") }
        return try list.map { try double($0, what) }
    }
}
