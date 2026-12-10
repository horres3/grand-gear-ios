@testable import GrandGear
import GrandGearSim
import XCTest

final class EngineStripTests: XCTestCase {
    private static let works = Result { () throws -> EngineWorksConfig in
        let url = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil)).appendingPathComponent("tune/engineworks.json")
        return try EngineWorksLoader.fromJson(try String(contentsOf: url, encoding: .utf8))
    }

    private var works: EngineWorksConfig { get throws { try EngineStripTests.works.get() } }

    private func plan(_ workId: String) throws -> StripPlan { try XCTUnwrap(try works.work(workId).strip) }

    private func spot(_ workId: String) throws -> EngineSpot { try XCTUnwrap(EngineSpot.of(try works.nodeOf(workId))) }

    private func frame(_ geo: EngineGeometry, _ workId: String) throws -> EngineFrame {
        EngineFrame.window(StripSize.artArea, StripScene(geo).window(try spot(workId)))
    }

    private func board(_ workId: String, _ cylinders: Int) throws -> StripBoard {
        let geo = EngineGeometry(cylinders: cylinders, turbines: 1)
        return try StripBoard(geo, try plan(workId), minZone: StripSize.minTouch / (try frame(geo, workId)).scale)
    }

    private func removed(_ tap: BoardTap, file: StaticString = #filePath, line: UInt = #line) throws -> (target: StripTarget, stepDone: Bool, finished: Bool) {
        guard case let .removed(target, stepDone, finished) = tap else {
            XCTFail("expected a removed part, got \(tap)", file: file, line: line)
            throw SimError("not removed")
        }
        return (target, stepDone, finished)
    }

    private func heldBy(_ tap: BoardTap) -> Int? {
        if case let .held(_, by) = tap { return by }
        return nil
    }

    private func isMiss(_ tap: BoardTap) -> Bool {
        if case .miss = tap { return true }
        return false
    }

    private func finish(_ board: StripBoard, _ step: Int) throws {
        while !board.done(step) {
            _ = try removed(board.tap((0..<board.counts[step]).map { board.target(step, $0) }.first { !board.gone($0) }))
        }
    }

    func testTappingTheHintedFastenerEachTimeStripsEveryWorkInTheTapsOfThePrdTable() throws {
        let expected = [
            "flywheel_light": [15, 15, 15], "flywheel_superlight": [15, 15, 15], "pistons_light": [17, 20, 26], "pistons_short": [17, 20, 26],
            "pistons_tall": [17, 20, 26], "crank_balance": [13, 15, 19], "crank_stroke": [13, 15, 19],
        ]
        XCTAssertEqual(Set(expected.keys), Set(try works.works.map(\.id)))
        for (workId, totals) in expected {
            for (i, cylinders) in [3, 4, 6].enumerated() {
                let board = try board(workId, cylinders)
                XCTAssertEqual(totals[i], board.total, "\(workId) \(cylinders)")
                XCTAssertEqual(totals[i], board.targets.count, "\(workId) \(cylinders)")
                var taps = 0
                while !board.finished {
                    let hint = try XCTUnwrap(board.next())
                    XCTAssertTrue(hint === board.at(hint.x, hint.y), "\(workId) \(cylinders): the hinted \(hint.part) \(hint.index) is what a tap on it finds")
                    let result = try removed(board.tapAt(hint.x, hint.y))
                    taps += 1
                    XCTAssertTrue(hint === result.target)
                    XCTAssertTrue(board.gone(hint))
                    XCTAssertEqual(board.finished, result.finished)
                    XCTAssertEqual(board.done(hint.step), result.stepDone)
                }
                XCTAssertEqual(totals[i], taps, "\(workId) \(cylinders)")
                XCTAssertEqual(totals[i], board.taps, "\(workId) \(cylinders)")
                XCTAssertNil(board.next())
                XCTAssertEqual(-1, board.nextStep())
                for t in board.targets { XCTAssertTrue(isMiss(board.tapAt(t.x, t.y))) }
            }
        }
    }

    func testEveryFastenerIsAtLeastFortyEightDpAndStaysInsideTheDrawing() throws {
        let area = StripSize.artArea
        for work in try works.works {
            for cylinders in 3...6 {
                let geo = EngineGeometry(cylinders: cylinders, turbines: 2)
                let frame = try frame(geo, work.id)
                let board = try board(work.id, cylinders)
                for t in board.targets {
                    let name = "\(work.id) \(cylinders) \(t.part) \(t.index)"
                    XCTAssertTrue(t.zone.w * frame.scale >= StripSize.minTouch - 0.01 && t.zone.h * frame.scale >= StripSize.minTouch - 0.01, "\(name) is too small to tap")
                    XCTAssertTrue(t.zone.holds(t.x, t.y), "\(name) is outside its own zone")
                    let x = frame.x(t.x)
                    let y = frame.y(t.y)
                    XCTAssertTrue(x >= area.minX && x <= area.maxX && y >= area.minY && y <= area.maxY, "\(name) leaves the drawing")
                    XCTAssertEqual(t.x, frame.artX(x), accuracy: 0.01)
                    XCTAssertEqual(t.y, frame.artY(y), accuracy: 0.01)
                }
                let perCylinder: Set<StripPart> = [.rodCaps, .mainCaps, .pistons, .pistonsNew]
                for a in board.targets {
                    for b in board.targets where a !== b && a.step == b.step && perCylinder.contains(a.part) {
                        let apart = a.zone.x + a.zone.w <= b.zone.x || b.zone.x + b.zone.w <= a.zone.x || a.zone.y + a.zone.h <= b.zone.y || b.zone.y + b.zone.h <= a.zone.y
                        XCTAssertTrue(apart, "\(work.id) \(cylinders): \(a.part) \(a.index) and \(b.index) share a zone")
                    }
                }
            }
        }
    }

    func testTheHintLabelStaysInsideThePanelAndNeverCoversAFastenerStillInPlace() throws {
        let clip = StripSize.clip
        for work in try works.works {
            for cylinders in 3...6 {
                for width in [CGFloat(56), 96] {
                    let geo = EngineGeometry(cylinders: cylinders, turbines: 1)
                    let frame = try frame(geo, work.id)
                    let board = try board(work.id, cylinders)
                    while !board.finished {
                        let hint = try XCTUnwrap(board.next())
                        let name = "\(work.id) \(cylinders) \(hint.part) \(hint.index) width \(width)"
                        let box = board.labelBox(hint, frame, width: width, room: clip)
                        XCTAssertTrue(box.minX >= clip.minX && box.minY >= clip.minY && box.maxX <= clip.maxX && box.maxY <= clip.maxY, "\(name): the label leaves the panel")
                        XCTAssertFalse(box.contains(CGPoint(x: frame.x(hint.x), y: frame.y(hint.y))), "\(name): the label covers its own fastener")
                        for t in board.targets where t !== hint && !board.gone(t) {
                            let x = frame.x(t.x)
                            let y = frame.y(t.y)
                            let near = x > box.minX - 20 && x < box.maxX + 20 && y > box.minY - 20 && y < box.maxY + 20
                            XCTAssertFalse(near, "\(name): the label covers \(t.part) \(t.index)")
                        }
                        _ = try removed(board.tap(hint))
                    }
                }
            }
        }
    }

    func testAHeldPartStaysNamesItsHolderAndCostsNothing() throws {
        let board = try board("pistons_light", 6)
        let pan = board.step(.oilPan)
        let caps = board.step(.rodCaps)
        let head = board.step(.head)
        let out = board.step(.pistons)
        let fresh = board.step(.pistonsNew)
        let cap = board.target(caps, 0)
        guard case let .held(target, by) = board.tapAt(cap.x, cap.y) else { return XCTFail("the rod cap is not held") }
        XCTAssertTrue(cap === target)
        XCTAssertEqual(pan, by)
        XCTAssertEqual(0, board.taps)
        XCTAssertFalse(board.gone(cap))

        let piston = board.target(out, 3)
        XCTAssertEqual(caps, heldBy(board.tapAt(piston.x, piston.y)))
        XCTAssertTrue(isMiss(board.tapAt(100, 300)))
        XCTAssertEqual(0, board.taps)

        try finish(board, pan)
        XCTAssertEqual(4, board.taps)
        for i in 0..<6 {
            let t = board.target(caps, i)
            XCTAssertTrue(t === (try removed(board.tapAt(t.x, t.y))).target, "rod cap \(i)")
        }
        XCTAssertEqual(head, heldBy(board.tapAt(piston.x, piston.y)))
        try finish(board, head)
        XCTAssertEqual(out, heldBy(board.tap(board.target(fresh, 0))))
        for i in 0..<6 {
            let t = board.target(out, i)
            XCTAssertTrue(t === (try removed(board.tapAt(t.x, t.y))).target, "piston \(i)")
        }
        for i in 0..<6 {
            let t = board.target(fresh, i)
            let result = try removed(board.tapAt(t.x, t.y))
            XCTAssertTrue(t === result.target, "new piston \(i)")
            XCTAssertEqual(i == 5, result.finished)
        }
        XCTAssertEqual(26, board.taps)
    }

    func testRodCapsComeOffBeforeTheMainCapsNextToThemAndTheShaftWaitsForBoth() throws {
        let board = try board("crank_balance", 6)
        let pan = board.step(.oilPan)
        let rods = board.step(.rodCaps)
        let mains = board.step(.mainCaps)
        let shaft = board.step(.crank)
        XCTAssertEqual(7, board.counts[mains])
        try finish(board, pan)
        let middle = board.target(shaft, 0)
        let between = board.at(middle.x, 352)
        XCTAssertEqual(shaft, between?.step)
        XCTAssertEqual(rods, heldBy(board.tap(between)))
        for i in 0..<6 {
            let t = board.target(rods, i)
            XCTAssertTrue(t === board.at(t.x, t.y), "rod cap \(i)")
            _ = try removed(board.tap(t))
        }
        XCTAssertEqual(mains, heldBy(board.tap(board.at(middle.x, 352))))
        for i in 0..<7 {
            let t = board.target(mains, i)
            XCTAssertTrue(t === board.at(t.x, t.y), "main cap \(i)")
            _ = try removed(board.tap(t))
        }
        XCTAssertTrue(middle === (try removed(board.tapAt(300, 400))).target)
        XCTAssertTrue(try removed(board.tapAt(600, 400)).finished)
    }

    func testATapOnAHousingAwayFromItsBoltsTakesTheNearestBoltOff() throws {
        let board = try board("flywheel_light", 4)
        let bell = board.step(.bellhousing)
        let clutch = board.step(.clutch)
        let wheel = board.step(.flywheel)
        let body = try XCTUnwrap(board.bodies[bell])
        let low = try removed(board.tapAt(body.x + 4, body.y + body.h - 4)).target
        XCTAssertEqual([bell, 3], [low.step, low.index])
        let high = try removed(board.tapAt(body.x + 4, body.y + 4)).target
        XCTAssertEqual([bell, 0], [high.step, high.index])
        let bolt = board.target(wheel, 2)
        XCTAssertEqual(clutch, heldBy(board.tapAt(bolt.x - 10, bolt.y)))
        XCTAssertEqual(2, board.taps)
        XCTAssertEqual(2, board.left(bell))
    }

    func testFinishingByItselfAndStartingOverGiveTheSameBoardEveryTime() throws {
        func play(_ board: StripBoard) throws -> [String] {
            var seen: [String] = []
            while !board.finished {
                let t = try removed(board.tapNext()).target
                seen.append("\(t.part) \(t.index)")
            }
            return seen
        }
        let board = try board("pistons_short", 4)
        for _ in 0..<7 { _ = board.tapNext() }
        let rest = try play(board)
        XCTAssertEqual(13, rest.count)
        XCTAssertTrue(isMiss(board.tapNext()))
        board.reset()
        XCTAssertEqual(0, board.taps)
        XCTAssertFalse(board.targets.contains(where: board.gone))
        let whole = try play(board)
        XCTAssertEqual(20, whole.count)
        XCTAssertEqual(rest, Array(whole.dropFirst(7)))
        XCTAssertEqual(whole, try play(try self.board("pistons_short", 4)))
    }

    func testAPlanWithOtherCountsStillGetsATargetForEveryTapAndAnUnknownStepIsRefused() throws {
        let geo = EngineGeometry(cylinders: 4, turbines: 1)
        let odd = try StripPlan(steps: [
            try StripStep(id: "oil_pan", taps: 2), try StripStep(id: "rod_caps", taps: 3, after: ["oil_pan"]), try StripStep(id: "crank_out", taps: 2, after: ["rod_caps"]),
        ])
        let board = try StripBoard(geo, odd, minZone: 60)
        XCTAssertEqual(7, board.targets.count)
        var taps = 0
        while !board.finished {
            let hint = try XCTUnwrap(board.next())
            XCTAssertTrue(hint === (try removed(board.tapAt(hint.x, hint.y))).target)
            taps += 1
        }
        XCTAssertEqual(7, taps)
        XCTAssertThrowsError(try StripBoard(geo, try StripPlan(steps: [try StripStep(id: "gearbox", taps: 1)]), minZone: 60))
        for work in try works.works {
            for step in try XCTUnwrap(work.strip).steps { XCTAssertNotNil(StripPart.of(step.id), step.id) }
        }
    }

    func testOnlyANewOrRefinedPartWithAStripPlanOpensTheStrip() throws {
        let shape = EngineShape(name: "KX20T", layout: "I4", aspiration: "turbo", displacementL: 2, cylinders: 4, turbines: 1)
        func order(_ workId: String, _ kind: OrderKind) -> WorkOrder {
            WorkOrder(number: 1, carId: "kaze_sx2", workId: workId, kind: kind, tier: .common, kits: 1, fee: 100, notBeforeMs: 0, durationMs: 60_000)
        }
        let setup = try XCTUnwrap(StripSetup.of(try works, shape, order("pistons_light", .new)))
        XCTAssertEqual(.pistons, setup.spot)
        XCTAssertEqual(20, setup.board.total)
        XCTAssertEqual(.crank, StripSetup.of(try works, shape, order("crank_balance", .refine))?.spot)
        XCTAssertNil(StripSetup.of(try works, shape, order("flywheel_light", .swap)))
        XCTAssertNil(StripSetup.of(try works, shape, order("turbo_big", .new)))
    }
}
