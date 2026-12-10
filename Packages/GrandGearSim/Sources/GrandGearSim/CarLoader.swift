public enum CarLoader {
    private static let aspiratedName = "na"

    public static func fromJson(_ text: String) throws -> CarConfig {
        guard let root = try Json.parse(text).object else { throw SimError("car: the root must be an object") }
        guard let id = root["id"]?.string else { throw SimError("car: id is missing") }
        guard let name = root["name"]?.string else { throw SimError("car \(id): name is missing") }
        let body = try object(root, "body", id)
        let engine = try object(root, "engine", id)
        let tr = try object(root, "transmission", id)

        guard let rows = engine["torqueCurveNm"]?.array else { throw SimError("car \(id): engine.torqueCurveNm is missing") }
        let curve = try rows.map { row -> TorquePoint in
            guard let pair = row.array, pair.count >= 2, let rpm = pair[0].number, let nm = pair[1].number else {
                throw SimError("car \(id): engine.torqueCurveNm must hold [rpm, nm] pairs")
            }
            return TorquePoint(rpm: rpm, nm: nm)
        }
        var ecu = EcuMaps.neutral
        if let maps = root["ecu"]?.object {
            ecu = EcuMaps(
                fuel: try EcuMap(cells: try doubles(maps, "fuel", id)),
                ignition: try EcuMap(cells: try doubles(maps, "ignition", id))
            )
        }
        var suspension = Suspension.standard
        if let s = root["suspension"]?.object {
            suspension = try Suspension(
                stiffnessNPerM: s["stiffnessNPerM"]?.number ?? suspension.stiffnessNPerM,
                dampingNsPerM: s["dampingNsPerM"]?.number ?? suspension.dampingNsPerM,
                clearanceM: s["clearanceM"]?.number ?? suspension.clearanceM
            )
        }
        guard let best = root["bestGears"]?.object else { throw SimError("car \(id): bestGears is missing") }
        guard let drivetrainName = body["drivetrain"]?.string, let drivetrain = Drivetrain(rawValue: drivetrainName) else {
            throw SimError("car \(id): body.drivetrain must be RWD, FWD or AWD")
        }
        guard let autoShiftTimeS = tr["autoShiftTimeS"]?.number else { throw SimError("car \(id): transmission.autoShiftTimeS is missing") }
        guard let shiftLightRpm = root["shiftLightRpm"]?.number else { throw SimError("car \(id): shiftLightRpm is missing") }

        return try CarConfig(
            id: id,
            name: name,
            body: BodySpec(
                massKg: try num(body, "massKg", id),
                dragCoefficient: try num(body, "dragCoefficient", id),
                frontalAreaM2: try num(body, "frontalAreaM2", id),
                rollingResistance: try num(body, "rollingResistance", id),
                wheelRadiusM: try num(body, "wheelRadiusM", id),
                tireGrip: try num(body, "tireGrip", id),
                drivetrain: drivetrain,
                frontWeightFraction: try num(body, "frontWeightFraction", id),
                cgHeightM: body["cgHeightM"]?.number ?? 0.5,
                wheelbaseM: body["wheelbaseM"]?.number ?? 2.6
            ),
            engine: EngineSpec(
                idleRpm: try num(engine, "idleRpm", id),
                redlineRpm: try num(engine, "redlineRpm", id),
                flywheelInertiaKgM2: try num(engine, "flywheelInertiaKgM2", id),
                torqueCurve: curve,
                knockMargin: engine["knockMargin"]?.number ?? 0.0
            ),
            transmission: TransmissionSpec(
                gearRatios: try doubles(tr, "gearRatios", id),
                finalDrive: try num(tr, "finalDrive", id),
                efficiency: try num(tr, "efficiency", id),
                shiftTimeS: tr["shiftTimeS"]?.number ?? 0.15,
                autoShiftTimeS: autoShiftTimeS
            ),
            ecu: ecu,
            suspension: suspension,
            shiftRpm: root["shiftRpm"]?.number,
            bestGears: GearSet(gearRatios: try doubles(best, "gearRatios", id), finalDrive: try num(best, "finalDrive", id)),
            shiftLightRpm: shiftLightRpm,
            aspirated: engine["aspiration"]?.string == aspiratedName
        )
    }

    private static func object(_ map: [String: JsonValue], _ key: String, _ id: String) throws -> [String: JsonValue] {
        guard let value = map[key]?.object else { throw SimError("car \(id): \(key) is missing") }
        return value
    }

    private static func num(_ map: [String: JsonValue], _ key: String, _ id: String) throws -> Double {
        guard let value = map[key]?.number else { throw SimError("car \(id): \(key) is missing") }
        return value
    }

    private static func doubles(_ map: [String: JsonValue], _ key: String, _ id: String) throws -> [Double] {
        guard let list = map[key]?.array else { throw SimError("car \(id): \(key) is missing") }
        return try list.map {
            guard let value = $0.number else { throw SimError("car \(id): \(key) must hold numbers") }
            return value
        }
    }
}
