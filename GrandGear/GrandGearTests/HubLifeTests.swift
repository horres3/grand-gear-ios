@testable import GrandGear
import GrandGearSim
import XCTest

final class HubLifeTests: XCTestCase {
    private var text = ""
    private var hub: HubConfig!
    private var cycle: GraffitiCycle!

    override func setUpWithError() throws {
        let assets = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil))
        text = try String(contentsOf: assets.appendingPathComponent("hub/hub.json"), encoding: .utf8)
        hub = try HubLoader.fromJson(text)
        cycle = GraffitiCycle(times: hub.times, tagCount: hub.tags.count)
    }

    func testTheDarkThemeHasTheFullCrowdOfThePrd() throws {
        let crowd = try HubCrowd(hub.headcount(lightTheme: false), seed: 7)
        XCTAssertEqual(crowd.walkers.count, 10)
        XCTAssertEqual(crowd.standers.filter { $0.place == .garage }.count, 4)
        XCTAssertEqual(crowd.standers.filter { $0.place == .box }.count, 3)
        XCTAssertEqual(crowd.standers.filter { $0.place == .track }.count, 4)
    }

    func testTheLightThemeHasFewerPeopleAndKeepsTheTwoTaggers() throws {
        let crowd = try HubCrowd(hub.headcount(lightTheme: true), seed: 7)
        XCTAssertEqual(crowd.walkers.count, 5)
        for place in HubPlace.allCases { XCTAssertEqual(crowd.standers.filter { $0.place == place }.count, 2) }
        XCTAssertEqual(crowd.taggers.count, 2)
    }

    func testAWalkerWhoLeavesOneEndOfTheStreetComesBackFromTheOther() {
        let look = HubLook(skin: 0, top: 0, legs: 0, height: 70, sway: 0)
        let right = HubWalker(x0: Hub.worldW, y: 120, dir: 1, speed: 50, look: look)
        XCTAssertEqual(right.xAt(1), Hub.worldW + 50, accuracy: 0.01)
        XCTAssertEqual(right.xAt(2), -Hub.walkMargin + 40, accuracy: 0.01)
        let left = HubWalker(x0: 0, y: 120, dir: -1, speed: 50, look: look)
        XCTAssertEqual(left.xAt(1), -50, accuracy: 0.01)
        XCTAssertEqual(left.xAt(2), Hub.worldW + Hub.walkMargin - 40, accuracy: 0.01)
        for clock: Float in [0, 13, 977, 86_400] {
            XCTAssertTrue((-Hub.walkMargin...Hub.worldW + Hub.walkMargin).contains(right.xAt(clock)))
            XCTAssertTrue((-Hub.walkMargin...Hub.worldW + Hub.walkMargin).contains(left.xAt(clock)))
        }
    }

    func testTheSameSeedGivesTheSameCrowd() throws {
        let a = try HubCrowd(hub.dark, seed: 42)
        let b = try HubCrowd(hub.dark, seed: 42)
        XCTAssertEqual(a.walkers.map(\.x0), b.walkers.map(\.x0))
        XCTAssertNotEqual(a.walkers.map(\.x0), try HubCrowd(hub.dark, seed: 43).walkers.map(\.x0))
    }

    func testTheGraffitiCycleFollowsTheTableOfThePrd() {
        XCTAssertEqual(hub.times.cycle, 60)
        let table: [(Float, GraffitiStep)] = [
            (3, .walkToWall), (10, .spray), (16, .walkBack), (25, .hold), (36, .vanArrive), (39, .workerOut), (44, .paint),
            (49, .workerBack), (52, .vanLeave), (57, .rest),
        ]
        for (second, step) in table { XCTAssertEqual(cycle.at(second).step, step, "second \(second)") }
        XCTAssertEqual(cycle.at(10).drawn, 0.5, accuracy: 1e-4)
        XCTAssertEqual(cycle.at(25).drawn, 1)
        XCTAssertEqual(cycle.at(25).covered, 0)
        XCTAssertEqual(cycle.at(44).covered, 0.5, accuracy: 1e-4)
        XCTAssertTrue(cycle.at(36).vanVisible && cycle.at(52).vanVisible)
        XCTAssertFalse(cycle.at(25).vanVisible || cycle.at(57).vanVisible)
    }

    func testANewCycleStartsWithTheNextTagAndTheTagsRepeat() {
        XCTAssertEqual(cycle.at(59.9).tag, 0)
        XCTAssertEqual(cycle.at(60).tag, 1)
        XCTAssertEqual(cycle.at(60).step, .walkToWall)
        XCTAssertEqual(cycle.at(60).covered, 0)
        XCTAssertEqual(cycle.at(60 * Float(hub.tags.count) + 1).tag, 0)
    }

    func testTheRollerEdgeIsThereOnlyWhilePaintingAndThePaintDriesSmoothly() {
        XCTAssertTrue(cycle.at(44).rollerEdge)
        XCTAssertFalse(cycle.at(48.1).rollerEdge)
        XCTAssertEqual(cycle.at(47.9).wet, 1)
        XCTAssertEqual(cycle.at(53).wet, 0.5, accuracy: 1e-4)
        XCTAssertEqual(cycle.at(58).wet, 0, accuracy: 1e-4)
        XCTAssertEqual(cycle.at(59).wet, 0)
        var last: Float = 1
        var second: Float = 48
        while second < 60 {
            let wet = cycle.at(second).wet
            XCTAssertTrue(wet <= last && last - wet < 0.02, "second \(second)")
            last = wet
            second += 0.1
        }
    }

    func testTheConfigRefusesBrokenNumbers() throws {
        func load(_ from: String, _ to: String) throws -> HubConfig {
            XCTAssertTrue(text.contains(from), from)
            return try HubLoader.fromJson(text.replacingOccurrences(of: from, with: to))
        }
        XCTAssertTrue(hub.northern)
        XCTAssertFalse(try load("\"north\"", "\"south\"").northern)
        XCTAssertThrowsError(try load("\"north\"", "\"east\""))
        XCTAssertThrowsError(try load("\"dark\": 10", "\"dark\": -1"))
        XCTAssertThrowsError(try load("\"light\": 5", "\"light\": 2.5"))
        XCTAssertThrowsError(try load("\"dark\": 10", "\"dark\": 1e30"))
        XCTAssertThrowsError(try load("\"garage\": 2", "\"garage\": 1"))
        XCTAssertThrowsError(try load("\"sprayS\": 8", "\"sprayS\": 0"))
        XCTAssertThrowsError(try load("\"dryS\": 10", "\"dryS\": 30"))
        XCTAssertThrowsError(try load("[\"GG\", \"KAZE\", \"R26\", \"ZEPH\", \"V8-49\"]", "[]"))
    }
}
