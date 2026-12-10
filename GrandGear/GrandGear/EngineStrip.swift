import CoreGraphics
import GrandGearSim

enum StripSize {
    static let minTouch: CGFloat = 84
    static let artArea = CGRect(x: 40, y: 34, width: 800, height: 528)
    static let clip = CGRect(x: 33, y: 27, width: 814, height: 537)
    static let labelH: CGFloat = 28
    static let labelDrop: CGFloat = 40
    static let labelClear: CGFloat = 24
}

enum StripPart: String, CaseIterable {
    case bellhousing
    case clutch
    case flywheel = "flywheel_out"
    case flywheelNew = "flywheel_in"
    case oilPan = "oil_pan"
    case rodCaps = "rod_caps"
    case head
    case pistons = "pistons_out"
    case pistonsNew = "pistons_in"
    case mainCaps = "main_caps"
    case crank = "crank_out"
    case crankNew = "crank_in"

    var stepId: String { rawValue }

    static func of(_ stepId: String) -> StripPart? { StripPart(rawValue: stepId) }
}

final class StripTarget {
    let step: Int
    let part: StripPart
    let index: Int
    let x: CGFloat
    let y: CGFloat
    let zone: ArtBox

    init(step: Int, part: StripPart, index: Int, x: CGFloat, y: CGFloat, zone: ArtBox) {
        self.step = step
        self.part = part
        self.index = index
        self.x = x
        self.y = y
        self.zone = zone
    }
}

enum BoardTap {
    case removed(StripTarget, stepDone: Bool, finished: Bool)
    case held(StripTarget, by: Int)
    case miss
}

struct StripScene {
    let geo: EngineGeometry
    let clutch: ArtBox
    let bell: ArtBox
    let pan: ArtBox
    let top: ArtBox

    init(_ geo: EngineGeometry) {
        self.geo = geo
        let wheel = geo.flywheel
        clutch = ArtBox(x: wheel.x + wheel.w, y: wheel.y + 26, w: 28, h: wheel.h - 2 * 26)
        bell = ArtBox(x: wheel.x - 12, y: wheel.y - 16, w: wheel.w + 12 + 64, h: wheel.h + 2 * 16)
        pan = ArtBox(x: geo.pan.x, y: geo.pan.y, w: geo.pan.w, h: geo.sump.y + geo.sump.h - geo.pan.y)
        top = ArtBox(x: geo.head.x, y: geo.cover.y, w: geo.head.w, h: geo.head.y + geo.head.h - geo.cover.y)
    }

    func rodCap(_ i: Int) -> CGPoint { CGPoint(x: geo.boreCenter(i), y: geo.pinY(i) + 19) }

    func mainCap(_ k: Int) -> CGPoint { CGPoint(x: geo.journalX(k), y: EngineGeometry.crankY + 24) }

    func body(_ part: StripPart) -> ArtBox? {
        switch part {
        case .bellhousing: return bell
        case .clutch: return clutch
        case .flywheel, .flywheelNew: return geo.flywheel
        case .oilPan: return pan
        case .head: return top
        case .crank, .crankNew: return geo.crankBox
        case .rodCaps, .mainCaps, .pistons, .pistonsNew: return nil
        }
    }

    private func column(_ box: ArtBox, _ x: CGFloat, _ count: Int) -> [CGPoint] {
        (0..<count).map { CGPoint(x: x, y: box.y + box.h * (CGFloat($0) + 0.5) / CGFloat(count)) }
    }

    private func row(_ box: ArtBox, _ y: CGFloat, _ count: Int) -> [CGPoint] {
        (0..<count).map { CGPoint(x: box.x + box.w * (CGFloat($0) + 0.5) / CGFloat(count), y: y) }
    }

    func points(_ part: StripPart, _ count: Int) -> [CGPoint] {
        switch part {
        case .bellhousing: return column(bell, bell.x + bell.w - 14, count)
        case .clutch: return column(clutch, clutch.midX, count)
        case .flywheel, .flywheelNew: return column(geo.flywheel, geo.flywheel.midX, count)
        case .oilPan: return row(geo.sump, geo.sump.midY, count)
        case .head: return row(geo.cover, geo.cover.midY, count)
        case .crank, .crankNew: return row(geo.crankBox, EngineGeometry.crankY, count)
        case .rodCaps: return count == geo.cylinders ? (0..<count).map(rodCap) : row(geo.bores, EngineGeometry.crankY + 19, count)
        case .mainCaps: return count == geo.journals ? (0..<count).map(mainCap) : row(geo.bores, EngineGeometry.crankY + 24, count)
        case .pistons, .pistonsNew:
            return count == geo.cylinders ? (0..<count).map { CGPoint(x: geo.piston($0).midX, y: geo.piston($0).midY) } : row(geo.bores, geo.bores.midY, count)
        }
    }

    func own(_ part: StripPart, _ count: Int, _ index: Int) -> ArtBox? {
        (part == .pistons || part == .pistonsNew) && count == geo.cylinders ? geo.piston(index) : nil
    }

    func window(_ spot: EngineSpot) -> ArtBox {
        switch spot {
        case .flywheel: return ArtBox(x: 520, y: 262, w: 290, h: 276)
        case .pistons: return ArtBox(x: 140, y: 56, w: 540, h: 448)
        case .crank: return ArtBox(x: 130, y: 160, w: 590, h: 350)
        }
    }
}

final class StripBoard {
    let plan: StripPlan
    let scene: StripScene
    let parts: [StripPart]
    let counts: [Int]
    let bodies: [ArtBox?]
    let targets: [StripTarget]
    let total: Int
    private let cylinders: Int
    private var run: StripRun
    private let first: [Int]
    private var goneFlags: [Bool]

    init(_ geo: EngineGeometry, _ plan: StripPlan, minZone: CGFloat) throws {
        self.plan = plan
        cylinders = geo.cylinders
        scene = StripScene(geo)
        run = try StripRun(plan, cylinders: geo.cylinders)
        parts = try plan.steps.map { step in
            guard let part = StripPart.of(step.id) else { throw SimError("strip: no drawing for step \(step.id)") }
            return part
        }
        counts = plan.steps.map { $0.count(cylinders: geo.cylinders) }
        bodies = parts.map(scene.body)
        var targets: [StripTarget] = []
        for step in parts.indices {
            let part = parts[step]
            for (i, p) in scene.points(part, counts[step]).enumerated() {
                let own = scene.own(part, counts[step], i)
                let left = Swift.min(p.x - minZone / 2, own?.x ?? p.x)
                let top = Swift.min(p.y - minZone / 2, own?.y ?? p.y)
                let right = Swift.max(p.x + minZone / 2, own.map { $0.x + $0.w } ?? p.x)
                let bottom = Swift.max(p.y + minZone / 2, own.map { $0.y + $0.h } ?? p.y)
                targets.append(StripTarget(step: step, part: part, index: i, x: p.x, y: p.y, zone: ArtBox(x: left, y: top, w: right - left, h: bottom - top)))
            }
        }
        self.targets = targets
        first = parts.indices.map { step in targets.firstIndex { $0.step == step } ?? 0 }
        goneFlags = Array(repeating: false, count: targets.count)
        total = plan.total(cylinders: geo.cylinders)
    }

    var finished: Bool { run.finished }

    var taps: Int { run.taps }

    func gone(_ target: StripTarget) -> Bool { goneFlags[first[target.step] + target.index] }

    func left(_ step: Int) -> Int { run.left(plan.steps[step].id) }

    func done(_ step: Int) -> Bool { left(step) == 0 }

    func step(_ part: StripPart) -> Int { parts.firstIndex(of: part) ?? -1 }

    func target(_ step: Int, _ index: Int) -> StripTarget { targets[first[step] + index] }

    func nextStep() -> Int { run.next().flatMap { id in plan.steps.firstIndex { $0.id == id } } ?? -1 }

    func next() -> StripTarget? {
        let step = nextStep()
        guard step >= 0 else { return nil }
        return (0..<counts[step]).map { target(step, $0) }.first { !gone($0) }
    }

    private func far(_ t: StripTarget, _ ax: CGFloat, _ ay: CGFloat) -> CGFloat { (t.x - ax) * (t.x - ax) + (t.y - ay) * (t.y - ay) }

    func at(_ ax: CGFloat, _ ay: CGFloat) -> StripTarget? {
        var best: StripTarget?
        for t in targets where !gone(t) && t.zone.holds(ax, ay) {
            if let b = best, !(t.step < b.step || (t.step == b.step && far(t, ax, ay) < far(b, ax, ay))) { continue }
            best = t
        }
        if best != nil { return best }
        for step in parts.indices where !done(step) && bodies[step]?.holds(ax, ay) == true {
            for i in 0..<counts[step] {
                let t = target(step, i)
                if !gone(t), best.map({ far(t, ax, ay) < far($0, ax, ay) }) ?? true { best = t }
            }
            return best
        }
        return nil
    }

    func tap(_ target: StripTarget?) -> BoardTap {
        guard let target, !gone(target) else { return .miss }
        switch run.tap(plan.steps[target.step].id) {
        case let .held(_, by): return .held(target, by: plan.steps.firstIndex { $0.id == by } ?? -1)
        case .more:
            goneFlags[first[target.step] + target.index] = true
            return .removed(target, stepDone: false, finished: false)
        case let .removed(_, finished):
            goneFlags[first[target.step] + target.index] = true
            return .removed(target, stepDone: true, finished: finished)
        case .miss: return .miss
        }
    }

    private func clear(_ box: CGRect, _ mark: StripTarget, _ frame: EngineFrame, _ room: CGRect) -> Bool {
        if box.minX < room.minX || box.minY < room.minY || box.maxX > room.maxX || box.maxY > room.maxY { return false }
        let c = StripSize.labelClear
        return !targets.contains { t in
            let x = frame.x(t.x)
            let y = frame.y(t.y)
            return t !== mark && !gone(t) && x > box.minX - c && x < box.maxX + c && y > box.minY - c && y < box.maxY + c
        }
    }

    func labelBox(_ mark: StripTarget, _ frame: EngineFrame, width: CGFloat, room: CGRect) -> CGRect {
        let x = frame.x(mark.x)
        let y = frame.y(mark.y)
        let drop = StripSize.labelDrop * frame.scale
        let h = StripSize.labelH
        let below = CGRect(x: x - width / 2, y: y - drop - h, width: width, height: h)
        let above = CGRect(x: x - width / 2, y: y + drop, width: width, height: h)
        let right = CGRect(x: x + drop, y: y - h / 2, width: width, height: h)
        let left = CGRect(x: x - drop - width, y: y - h / 2, width: width, height: h)
        return [below, above, right, left].first { clear($0, mark, frame, room) } ?? (below.minY > room.minY ? below : above)
    }

    func tapAt(_ ax: CGFloat, _ ay: CGFloat) -> BoardTap { tap(at(ax, ay)) }

    func tapNext() -> BoardTap { tap(next()) }

    func reset() {
        run = (try? StripRun(plan, cylinders: cylinders)) ?? run
        goneFlags = Array(repeating: false, count: targets.count)
    }
}

struct StripSetup {
    let order: WorkOrder
    let board: StripBoard
    let geo: EngineGeometry
    let spot: EngineSpot

    static func of(_ works: EngineWorksConfig, _ shape: EngineShape, _ order: WorkOrder) -> StripSetup? {
        guard order.kind != .swap, let work = works.works.first(where: { $0.id == order.workId }), let plan = work.strip,
            let spot = (try? works.nodeOf(work.id)).flatMap(EngineSpot.of)
        else { return nil }
        let geo = EngineGeometry(cylinders: shape.cylinders, turbines: shape.turbines)
        let frame = EngineFrame.window(StripSize.artArea, StripScene(geo).window(spot))
        guard let board = try? StripBoard(geo, plan, minZone: StripSize.minTouch / frame.scale) else { return nil }
        return StripSetup(order: order, board: board, geo: geo, spot: spot)
    }
}
