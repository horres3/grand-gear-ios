import GrandGearSim
import XCTest

final class FlashBarTests: XCTestCase {
    private let ids = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]

    private func text() throws -> String { try SharedData.text("assets/tune/flashbar.json") }

    private func bar() throws -> FlashBarConfig { try FlashBarLoader.fromJson(try text()) }

    private func firstStepIn(_ zone: FlashZone, _ seed: Int64, from: Int = 0) throws -> Int {
        let run = try FlashBarRun(try bar(), seed: seed)
        while run.steps < from || run.zone != zone { run.step(press: false) }
        return run.steps
    }

    func testTheBarHasTheSectorsAndNumbersOfThePrd() throws {
        let bar = try bar()
        XCTAssertEqual(bar.sectors, 24)
        XCTAssertEqual(bar.layout.filter { $0 == .red }.count, 13)
        XCTAssertEqual(bar.layout.filter { $0 == .grey }.count, 7)
        XCTAssertEqual(bar.layout.filter { $0 == .blue }.count, 4)
        XCTAssertEqual(bar.passSteps, 132)
        XCTAssertEqual(bar.passesPerMove, 3)
        XCTAssertEqual(bar.attempts, 2)
        XCTAssertEqual(bar.blueShare, 0.3)
        XCTAssertEqual(bar.purpleShare, 0.5)
    }

    func testTheCursorRunsToTheEndAndBackVisitingEverySector() throws {
        let bar = try bar()
        let run = try FlashBarRun(bar, seed: 1)
        var seen: [Int] = []
        for _ in 0..<bar.passSteps * 2 {
            if seen.last != run.sector { seen.append(run.sector) }
            run.step(press: false)
        }
        XCTAssertEqual(seen, Array(0..<24) + Array((0...22).reversed()))
        XCTAssertEqual(run.pass, 2)
    }

    func testTheSameSeedAndPressesAlwaysGiveTheSameRun() throws {
        let bar = try bar()
        let press = try firstStepIn(.blue, 77)
        let a = try FlashBarRun.replay(bar, seed: 77, presses: [press], maxSteps: 10_000)
        let b = try FlashBarRun.replay(bar, seed: 77, presses: [press], maxSteps: 10_000)
        XCTAssertEqual(a.outcome, b.outcome)
        XCTAssertEqual(a.steps, b.steps)
        XCTAssertEqual(a.purpleSector, b.purpleSector)
        XCTAssertEqual(a.outcome, .blue)
        XCTAssertEqual(a.share, 0.3)
    }

    func testThePurpleSectorMovesEveryThreePassesNeverToTheSameOrANeighbourPlace() throws {
        let bar = try bar()
        for seed in 1...40 as ClosedRange<Int64> {
            let run = try FlashBarRun(bar, seed: seed)
            var place = run.purpleSector
            var moves = 0
            while run.pass < 60 {
                let before = run.pass
                run.step(press: false)
                if run.purpleSector != place {
                    XCTAssertTrue(run.pass != before && run.pass % bar.passesPerMove == 0)
                    XCTAssertGreaterThan(abs(run.purpleSector - place), 1, "seed \(seed): \(place) to \(run.purpleSector)")
                    place = run.purpleSector
                    moves += 1
                }
                XCTAssertTrue((0..<bar.sectors).contains(run.purpleSector))
            }
            XCTAssertEqual(moves, 20)
        }
    }

    func testDifferentSeedsPutThePurpleSectorInDifferentPlaces() throws {
        let bar = try bar()
        func places(_ seed: Int64) throws -> [Int] {
            let run = try FlashBarRun(bar, seed: seed)
            var list: [Int] = []
            while run.pass < 30 {
                if list.last != run.purpleSector { list.append(run.purpleSector) }
                run.step(press: false)
            }
            return list
        }
        XCTAssertNotEqual(try places(1), try places(2))
        XCTAssertNotEqual(try places(2), try places(3))
        let firsts = Set(try (1...200 as ClosedRange<Int64>).map { try FlashBarRun(bar, seed: $0).purpleSector })
        XCTAssertGreaterThanOrEqual(firsts.count, 20)
    }

    func testAPurpleHitGivesHalfOfThePotentialAndEndsTheGame() throws {
        let press = try firstStepIn(.purple, 5)
        let run = try FlashBarRun.replay(try bar(), seed: 5, presses: [press], maxSteps: 10_000)
        XCTAssertEqual(run.outcome, .purple)
        XCTAssertEqual(run.share, 0.5)
        XCTAssertEqual(run.lastPress, .purple)
        let steps = run.steps
        run.step(press: true)
        XCTAssertEqual(run.steps, steps)
    }

    func testARedHitBurnsTheConnectorAtOnce() throws {
        let press = try firstStepIn(.red, 9)
        let run = try FlashBarRun.replay(try bar(), seed: 9, presses: [press], maxSteps: 10_000)
        XCTAssertEqual(run.outcome, .burned)
        XCTAssertEqual(run.share, 0.0)
        XCTAssertEqual(run.attemptsLeft, 2)
    }

    func testAGreyHitSpendsAnAttemptAndTwoOfThemEndWithNoChange() throws {
        let bar = try bar()
        let first = try firstStepIn(.grey, 3)
        let one = try FlashBarRun.replay(bar, seed: 3, presses: [first], maxSteps: first + 5)
        XCTAssertFalse(one.finished)
        XCTAssertEqual(one.attemptsLeft, 1)
        let second = try firstStepIn(.grey, 3, from: first + 1)
        let two = try FlashBarRun.replay(bar, seed: 3, presses: [first, second], maxSteps: 10_000)
        XCTAssertEqual(two.outcome, .nothing)
        XCTAssertEqual(two.attemptsLeft, 0)
        let blue = try firstStepIn(.blue, 3, from: first + 1)
        let saved = try FlashBarRun.replay(bar, seed: 3, presses: [first, blue], maxSteps: 10_000)
        XCTAssertEqual(saved.outcome, .blue)
    }

    func testARarePartWidensTheBlueZonesAnEpicOneAddsASecondPurpleSectorAndAnExtraAttemptIsCounted() throws {
        let bar = try bar()
        let rare = try FlashBarRun(bar, seed: 4, tier: .rare)
        XCTAssertEqual((0..<bar.sectors).filter { rare.zoneAt($0) == .blue || rare.zoneAt($0) == .purple }.count, 8 + (bar.rareLayout[rare.purpleSector] == .blue ? 0 : 1))
        let epic = try FlashBarRun(bar, seed: 4, tier: .epic)
        XCTAssertEqual(Set(epic.purpleSectors).count, 2)
        while epic.pass < 30 {
            epic.step(press: false)
            XCTAssertEqual(Set(epic.purpleSectors).count, 2)
        }
        XCTAssertEqual(try FlashBarRun(bar, seed: 4, extraAttempts: 1).attemptsLeft, 3)
        XCTAssertThrowsError(try FlashBarRun(bar, seed: 4, extraAttempts: -1)) { XCTAssertTrue($0 is SimError) }
    }

    func testTheShareTuneNeverKnocksAndGainsMoreWithABiggerShareOnEveryCar() throws {
        let bar = try bar()
        let tune = try TuneLoader.fromJson(try SharedData.text("assets/tune/stage1.json"))
        for id in ids {
            let c = try SharedData.car(id)
            let blue = try TuneCheck.check(c, tune, try TuneCheck.shareTune(c, tune, share: bar.blueShare))
            let purple = try TuneCheck.check(c, tune, try TuneCheck.shareTune(c, tune, share: bar.purpleShare))
            let full = try TuneCheck.check(c, tune, try TuneCheck.shareTune(c, tune, share: 1.0))
            XCTAssertFalse(blue.knock, "\(id) blue")
            XCTAssertFalse(purple.knock, "\(id) purple")
            XCTAssertTrue(0.0 < blue.gain && blue.gain < purple.gain && purple.gain < full.gain, "\(id) gains \(blue.gain) \(purple.gain) \(full.gain)")
            XCTAssertEqual(blue.score, bar.blueShare, accuracy: 1e-6, "\(id) blue score")
            XCTAssertEqual(purple.score, bar.purpleShare, accuracy: 1e-6, "\(id) purple score")
            XCTAssertEqual(full.score, 1.0, accuracy: 1e-9)
            let stock = try XCTUnwrap(try simulate(c, RaceInput(), distanceM: Sim.halfMileM).timeFinish)
            let tuned = try simulate(
                try TuneCheck.withTune(c, tune, try TuneCheck.shareTune(c, tune, share: bar.purpleShare)), RaceInput(), distanceM: Sim.halfMileM
            )
            XCTAssertFalse(tuned.detonation)
            XCTAssertLessThan(try XCTUnwrap(tuned.timeFinish), stock, "\(id) half mile")
        }
        XCTAssertEqual(try TuneCheck.shareTune(try SharedData.car("kaze_sx2"), tune, share: 0.0), .factory)
    }

    func testTheConfigRefusesBrokenNumbers() throws {
        let source = try text()
        func refused(_ from: String, _ to: String, line: UInt = #line) {
            XCTAssertTrue(source.contains(from), from, line: line)
            XCTAssertThrowsError(try FlashBarLoader.fromJson(source.replacingOccurrences(of: from, with: to)), from, line: line) {
                XCTAssertTrue($0 is SimError, line: line)
            }
        }
        refused("RRRGGBBGRRRRGGRRRGBBGRRR", "RRRGGBBGRRRRGGRRRGXBGRRR")
        refused("RRRGGBBGRRRRGGRRRGBBGRRR", "RRRGGGGGRRRRGGRRRGGGGRRR")
        refused("\"passS\": 1.1", "\"passS\": 0.1")
        refused("\"attempts\": 2", "\"attempts\": 0")
        refused("\"attempts\": 2", "\"attempts\": 1.5")
        refused("\"blueShare\": 0.3", "\"blueShare\": 0.6")
        refused("\"purpleShare\": 0.5", "\"purpleShare\": 1.5")
    }
}
