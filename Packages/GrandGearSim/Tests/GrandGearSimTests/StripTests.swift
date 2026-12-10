import GrandGearSim
import XCTest

final class StripTests: XCTestCase {
    private var text = ""
    private var works: EngineWorksConfig!

    override func setUpWithError() throws {
        text = try SharedData.text("assets/tune/engineworks.json")
        works = try EngineWorksLoader.fromJson(text)
    }

    private func plan(_ workId: String) throws -> StripPlan { try XCTUnwrap(try works.work(workId).strip, "\(workId) has no strip plan") }

    private func inOrder(_ run: StripRun) throws -> [StripTap] {
        var out: [StripTap] = []
        while !run.finished { out.append(run.tap(try XCTUnwrap(run.next()))) }
        return out
    }

    private func refusal(_ block: () throws -> Any) -> String {
        do {
            _ = try block()
            XCTFail("expected a refusal")
            return ""
        } catch {
            return (error as? SimError)?.message ?? "\(error)"
        }
    }

    func testEveryWorkTakesTheTapsOfThePrdTableForThreeFourAndSixCylinders() throws {
        let expected = [
            "flywheel_light": [15, 15, 15], "flywheel_superlight": [15, 15, 15], "pistons_light": [17, 20, 26], "pistons_short": [17, 20, 26],
            "pistons_tall": [17, 20, 26], "crank_balance": [13, 15, 19], "crank_stroke": [13, 15, 19],
        ]
        XCTAssertEqual(Set(expected.keys), Set(works.works.map(\.id)))
        for (workId, totals) in expected {
            for (i, cylinders) in [3, 4, 6].enumerated() {
                let plan = try plan(workId)
                let run = try StripRun(plan, cylinders: cylinders)
                XCTAssertEqual(totals[i], plan.total(cylinders: cylinders), "\(workId) \(cylinders)")
                let taps = try inOrder(run)
                XCTAssertEqual(totals[i], taps.count, "\(workId) \(cylinders)")
                XCTAssertEqual(totals[i], run.taps, "\(workId) \(cylinders)")
                XCTAssertFalse(taps.dropLast().contains { if case .removed(_, true) = $0 { return true } else { return false } }, "\(workId) \(cylinders)")
                XCTAssertEqual(.removed(stepId: plan.steps.last!.id, finished: true), taps.last, "\(workId) \(cylinders)")
                XCTAssertNil(run.next())
                XCTAssertEqual(.miss, run.tap(plan.steps.last!.id))
            }
        }
        XCTAssertEqual(["bellhousing", "clutch", "flywheel_out", "flywheel_in"], try plan("flywheel_light").steps.map(\.id))
        XCTAssertEqual(["oil_pan", "rod_caps", "head", "pistons_out", "pistons_in"], try plan("pistons_short").steps.map(\.id))
        XCTAssertEqual(["oil_pan", "rod_caps", "main_caps", "crank_out", "crank_in"], try plan("crank_balance").steps.map(\.id))
    }

    func testAHeldPartStaysNamesWhatHoldsItAndCostsNothing() throws {
        let run = try StripRun(try plan("pistons_light"), cylinders: 4)
        XCTAssertEqual(.held(stepId: "rod_caps", by: "oil_pan"), run.tap("rod_caps"))
        XCTAssertEqual(.held(stepId: "pistons_out", by: "rod_caps"), run.tap("pistons_out"))
        XCTAssertEqual(0, run.taps)
        XCTAssertEqual(4, run.left("rod_caps"))
        XCTAssertEqual("oil_pan", run.next())
        XCTAssertEqual(.miss, run.tap("turbo"))
        XCTAssertEqual(0, run.taps)

        XCTAssertEqual(.more(stepId: "oil_pan", left: 3), run.tap("oil_pan"))
        XCTAssertEqual(.held(stepId: "rod_caps", by: "oil_pan"), run.tap("rod_caps"))
        for _ in 0..<2 { _ = run.tap("oil_pan") }
        XCTAssertEqual(.removed(stepId: "oil_pan", finished: false), run.tap("oil_pan"))
        XCTAssertEqual(.miss, run.tap("oil_pan"))
        XCTAssertEqual(4, run.taps)
        XCTAssertEqual("rod_caps", run.next())
        XCTAssertEqual(.more(stepId: "head", left: 3), run.tap("head"))
        XCTAssertEqual(.held(stepId: "pistons_out", by: "rod_caps"), run.tap("pistons_out"))
        for _ in 0..<4 { _ = run.tap("rod_caps") }
        XCTAssertEqual(.held(stepId: "pistons_out", by: "head"), run.tap("pistons_out"))
        XCTAssertEqual(.held(stepId: "pistons_in", by: "pistons_out"), run.tap("pistons_in"))
    }

    func testTheSameTapsGiveTheSameStatesEveryTime() throws {
        let taps = ["rod_caps", "oil_pan", "oil_pan", "head", "nothing", "oil_pan", "oil_pan", "oil_pan", "rod_caps", "main_caps", "crank_out", "rod_caps"]
        let plan = try plan("crank_balance")
        func play() throws -> [String] {
            let run = try StripRun(plan, cylinders: 3)
            return taps.map { "\(run.tap($0)) \(run.taps) \(run.next() ?? "null")" }
        }
        XCTAssertEqual(try play(), try play())
        XCTAssertEqual("Held(stepId=crank_out, by=rod_caps) 6 rod_caps", try play()[10])
    }

    func testARunNeedsOneToSixteenCylindersAndAStepCountsItsTaps() throws {
        XCTAssertEqual("strip: 0 cylinders", refusal { try StripRun(try self.plan("flywheel_light"), cylinders: 0) })
        XCTAssertEqual("strip: 17 cylinders", refusal { try StripRun(try self.plan("flywheel_light"), cylinders: 17) })
        XCTAssertNoThrow(try StripRun(try plan("flywheel_light"), cylinders: 16))
        XCTAssertEqual(50 + 50 * 16, try StripStep(id: "a", taps: 50, perCylinder: 50).count(cylinders: 16))
        XCTAssertTrue(refusal { try StripPlan(steps: [try StripStep(id: "a", taps: 1), try StripStep(id: "a", taps: 1)]) }.contains("repeats"))
        XCTAssertThrowsError(try StripPlan(steps: []))
        XCTAssertThrowsError(try StripStep(id: "a"))
        XCTAssertThrowsError(try StripStep(id: "a", taps: 51))
        XCTAssertThrowsError(try StripStep(id: "a", perCylinder: 51))
    }
}
