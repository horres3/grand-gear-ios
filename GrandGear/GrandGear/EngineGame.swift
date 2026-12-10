import Foundation
import GrandGearSim

enum EngineSpot: String, CaseIterable {
    case flywheel, pistons, crank

    var nodeId: String { rawValue }

    static func of(_ nodeId: String) -> EngineSpot? { EngineSpot(rawValue: nodeId) }
}

struct EngineShape: Equatable {
    static let rowCylinders = 3...6

    let name: String
    let layout: String
    let aspiration: String
    let displacementL: Double
    let cylinders: Int
    let turbines: Int

    static func fromCarJson(_ text: String) throws -> EngineShape {
        guard let root = try Json.parse(text).object else { throw SimError("car: the root must be an object") }
        guard let engine = root["engine"]?.object else { throw SimError("car: engine is missing") }
        guard let name = root["engineName"]?.string else { throw SimError("car: engineName is missing") }
        guard let layout = engine["layout"]?.string else { throw SimError("car: engine.layout is missing") }
        guard let aspiration = engine["aspiration"]?.string else { throw SimError("car: engine.aspiration is missing") }
        guard let litres = engine["displacementL"]?.number else { throw SimError("car: engine.displacementL is missing") }
        guard let count = Int(layout.dropFirst()) else { throw SimError("car: engine.layout \(layout) has no cylinder count") }
        let inRow: Int
        switch layout.first {
        case "I": inRow = count
        case "V": inRow = count / 2
        default: throw SimError("car: no engine drawing for layout \(layout)")
        }
        guard rowCylinders.contains(inRow) else { throw SimError("car: the engine drawing holds 3..6 cylinders in a row, not \(inRow)") }
        let turbines: Int
        switch aspiration {
        case "na": turbines = 0
        case "turbo": turbines = 1
        case "twin-turbo": turbines = 2
        default: throw SimError("car: no engine drawing for aspiration \(aspiration)")
        }
        return EngineShape(name: name, layout: layout, aspiration: aspiration, displacementL: litres, cylinders: inRow, turbines: turbines)
    }
}

enum NodeState { case factory, fitted, inQueue, inShop, ready }

struct NodeView {
    let nodeId: String
    let state: NodeState
    let fit: Fit?
    let order: WorkOrder?
    let leftMs: Int64

    var workId: String? { order?.workId ?? fit?.workId }
}

enum EngineNodes {
    static func swapChoice(_ variants: [String], _ fitted: String?, _ shelf: Set<String>) -> String? {
        let others = variants.filter { $0 != fitted }
        return others.first { shelf.contains($0) } ?? others.first
    }

    static func variants(_ data: GameData, _ carIndex: Int, _ nodeId: String) -> [EngineWork] {
        data.works.nodes.first { $0.id == nodeId }?.works.filter { $0.fits(aspirated: data.cars[carIndex].config.aspirated) } ?? []
    }

    static func tier(_ config: EngineWorksConfig, _ quality: Double) -> PartTier {
        if quality >= config.share(.purple) { return .epic }
        if quality >= config.share(.blue) { return .rare }
        return .common
    }

    static func view(_ shop: Workshop, carId: String, nodeId: String, nowMs: Int64) -> NodeView {
        let fit = shop.fitOf(carId, nodeId: nodeId)
        guard let order = shop.orderList.first(where: { $0.carId == carId && (try? shop.config.nodeOf($0.workId)) == nodeId }) else {
            return NodeView(nodeId: nodeId, state: fit == nil ? .factory : .fitted, fit: fit, order: nil, leftMs: 0)
        }
        let state: NodeState
        switch shop.phase(order.number, nowMs: nowMs) {
        case .ready: state = .ready
        case .working: state = .inShop
        default: state = .inQueue
        }
        return NodeView(nodeId: nodeId, state: state, fit: fit, order: order, leftMs: shop.leftMs(order.number, nowMs: nowMs))
    }

    static func known(_ shop: Workshop, _ order: WorkOrder) -> Bool { shop.config.works.contains { $0.id == order.workId } }

    static func shelfReady(_ shop: Workshop, nowMs: Int64) -> Int {
        shop.orderList.filter { known(shop, $0) && shop.phase($0.number, nowMs: nowMs) == .ready }.count
    }
}

enum ShopClock {
    static func seconds(_ ms: Int64) -> Int64 { (Swift.max(ms, 0) + 999) / 1000 }

    static func text(_ ms: Int64) -> String {
        let s = seconds(ms)
        let two = { (v: Int64) in v < 10 ? "0\(v)" : String(v) }
        let minutes = s % 3600 / 60
        return s >= 3600 ? "\(s / 3600):\(two(minutes)):\(two(s % 60))" : "\(minutes):\(two(s % 60))"
    }
}

enum EffectKind { case redline, inertia, highTorque, torque, knock, launchGrip, launchRpm }

struct EffectRow: Equatable {
    let kind: EffectKind
    let value: Double
    let good: Bool
}

enum EngineFit {
    static func built(_ car: CarConfig, _ works: EngineWorksConfig, _ setup: EngineSetup, _ tune: TuneConfig, _ flashShare: Double) throws -> CarConfig {
        var built = try EngineBuild.car(car, works, setup)
        let before = car.engine
        let after = built.engine
        if after.knockMargin == before.knockMargin && after.redlineRpm == before.redlineRpm && after.torqueCurve == before.torqueCurve { return built }
        if flashShare == 0 {
            built.ecu = .neutral
            return built
        }
        return try TuneCheck.withTune(built, tune, try TuneCheck.shareTune(built, tune, share: flashShare))
    }
}

enum EngineOrders {
    static func rows(_ work: EngineWork) throws -> [EffectRow] {
        let e = try work.effect(quality: 1)
        return [
            EffectRow(kind: .redline, value: e.redlineRpm, good: e.redlineRpm > 0),
            EffectRow(kind: .inertia, value: e.inertia, good: e.inertia < 0),
            EffectRow(kind: .highTorque, value: e.highTorque, good: e.highTorque > 0),
            EffectRow(kind: .torque, value: e.torque, good: e.torque > 0),
            EffectRow(kind: .knock, value: e.knockMargin, good: e.knockMargin > 0),
            EffectRow(kind: .launchGrip, value: e.launchGrip, good: e.launchGrip > 0),
            EffectRow(kind: .launchRpm, value: e.launchRpm, good: e.launchRpm > 0),
        ].filter { $0.value != 0 }
    }

    static func withWork(_ works: EngineWorksConfig, _ setup: EngineSetup, _ workId: String, _ quality: Double) throws -> EngineSetup {
        let node = try works.nodeOf(workId)
        var kept = setup.quality.filter { (try? works.nodeOf($0.key)) != node }
        kept[workId] = quality
        return try EngineSetup(quality: kept)
    }

    static func gain(
        _ car: CarConfig, _ works: EngineWorksConfig, _ setup: EngineSetup, _ workId: String, _ tune: TuneConfig, _ flashShare: Double,
        _ suspension: SuspensionConfig, distanceM: Double, quality: Double = 1, nowTime: Double? = nil
    ) throws -> Double? {
        let target = try EngineFit.built(car, works, try withWork(works, setup, workId, quality), tune, flashShare)
        guard let now = try nowTime ?? ShiftSearch.bestTime(car, distanceM: distanceM, suspension: suspension),
            let then = try ShiftSearch.bestTime(target, distanceM: distanceM, suspension: suspension)
        else { return nil }
        return then - now
    }

    static func firstTier(_ economy: Economy, _ kit: String) -> PartTier { PartTier.allCases.first { economy.count(kit, $0) > 0 } ?? .common }

    static func hours(_ ms: Int64) -> Int64 { ms / 60_000 / 60 }

    static func minutes(_ ms: Int64) -> Int64 { ms / 60_000 % 60 }
}

struct EngineTexts {
    let texts: Texts

    func tab(_ systemId: String) -> String { known("grand_gear_engine_tab_\(systemId)", or: systemId) }

    func node(_ nodeId: String) -> String { known("grand_gear_engine_node_\(nodeId)", or: nodeId) }

    func work(_ workId: String) -> String { known("grand_gear_engine_work_\(workId)", or: workId) }

    func about(_ workId: String) -> String { known("grand_gear_order_about_\(workId)", or: "") }

    private func known(_ key: String, or other: String) -> String {
        let text = texts.get(key)
        return text == key ? other : text
    }

    func retry(_ leftMs: Int64) -> String { texts.format("grand_gear_engine_retry_wait", String((leftMs + 59_999) / 60_000)) }

    func tier(_ tier: PartTier) -> String {
        switch tier {
        case .common: return texts.get("grand_gear_stock_tier_common")
        case .rare: return texts.get("grand_gear_stock_tier_rare")
        case .epic: return texts.get("grand_gear_stock_tier_epic")
        }
    }

    func row(_ kind: EffectKind) -> String {
        switch kind {
        case .redline: return texts.get("grand_gear_order_row_redline")
        case .inertia: return texts.get("grand_gear_order_row_inertia")
        case .highTorque: return texts.get("grand_gear_order_row_high")
        case .torque: return texts.get("grand_gear_order_row_torque")
        case .knock: return texts.get("grand_gear_order_row_knock")
        case .launchGrip: return texts.get("grand_gear_order_row_launch_grip")
        case .launchRpm: return texts.get("grand_gear_order_row_launch_rpm")
        }
    }

    func signed(_ value: Double, _ digits: Int) -> String { (value > 0 ? "+" : "") + texts.number(value, digits: digits) }

    func value(_ row: EffectRow) -> String {
        switch row.kind {
        case .redline: return texts.format("grand_gear_order_value_rpm", signed(row.value, 0))
        case .knock: return texts.get(row.value > 0 ? "grand_gear_order_value_more" : "grand_gear_order_value_less")
        default:
            let percent = (row.value * 1000 + 0.5).rounded(.down) / 10
            return texts.format("grand_gear_order_value_percent", signed(percent, percent == percent.rounded() ? 0 : 1))
        }
    }

    func duration(_ ms: Int64) -> String {
        let hours = EngineOrders.hours(ms)
        let minutes = EngineOrders.minutes(ms)
        if hours > 0 { return texts.format("grand_gear_order_time_hours", String(hours), minutes < 10 ? "0\(minutes)" : String(minutes)) }
        return texts.format("grand_gear_order_time_minutes", String(minutes))
    }

    func orderName(_ cars: [CarEntry], _ works: EngineWorksConfig, carId: String, workId: String) -> String {
        let car = cars.first { $0.config.id == carId }?.config.name ?? carId
        guard let node = try? works.nodeOf(workId) else { return texts.format("grand_gear_engine_soon_label", car, workId) }
        return texts.format("grand_gear_shop_order_name", car, self.node(node), work(workId))
    }

    func gain(_ key: String, _ seconds: Double?) -> String {
        guard let seconds else { return "-" }
        return texts.format(key, signed((seconds * 100 + 0.5).rounded(.down) / 100, 2))
    }
}

struct EngineBadge: Equatable {
    let open: Bool
    let leftMs: Int64?
    let ready: Bool
}

enum EngineGate {
    static func open(_ campaign: Campaign) -> Bool { (try? campaign.mapState(0)) == .won }

    static func badge(_ open: Bool, _ shop: Workshop, nowMs: Int64) -> EngineBadge {
        guard open else { return EngineBadge(open: false, leftMs: nil, ready: false) }
        return EngineBadge(
            open: true, leftMs: shop.working(nowMs).map { shop.leftMs($0.number, nowMs: nowMs) }, ready: EngineNodes.shelfReady(shop, nowMs: nowMs) > 0
        )
    }
}

enum CompareTrend { case better, worse, same }

struct CompareLine: Equatable {
    let label: String
    let value: String
    let trend: CompareTrend
}

enum CompareLines {
    static func trend(_ row: CompareRow) -> CompareTrend {
        guard row.changed else { return .same }
        return row.better ? .better : .worse
    }

    static func signed(_ value: Double, _ digits: Int, _ texts: Texts) -> String { (value > 0 ? "+" : "") + texts.number(value, digits: digits) }

    static func of(_ rows: [CompareRow], _ texts: Texts) -> [CompareLine] {
        rows.map { row in
            let digits = row.kind.digits
            let value: String
            switch row.kind {
            case .redline:
                value = texts.format("grand_gear_compare_redline_value", texts.number(row.was, digits: 0), texts.number(row.now, digits: 0), signed(row.delta, 0, texts))
            case .topPower, .knockMargin:
                value = texts.format("grand_gear_compare_percent", signed(row.delta, digits, texts))
            default:
                value = texts.format("grand_gear_rig_value_change", texts.number(row.was, digits: digits), texts.number(row.now, digits: digits))
            }
            return CompareLine(label: label(row.kind, texts), value: value, trend: trend(row))
        }
    }

    static func label(_ kind: CompareKind, _ texts: Texts) -> String {
        switch kind {
        case .redline: return texts.get("grand_gear_compare_redline")
        case .topPower: return texts.get("grand_gear_compare_power")
        case .spinUp: return texts.get("grand_gear_compare_spin")
        case .knockMargin: return texts.get("grand_gear_compare_knock")
        case .sixtyFeet: return texts.get("grand_gear_rig_row_60ft")
        case .mile: return texts.get("grand_gear_compare_mile")
        }
    }
}
