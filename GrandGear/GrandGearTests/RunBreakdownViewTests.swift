@testable import GrandGear
import GrandGearSim
import XCTest

final class RunBreakdownViewTests: XCTestCase {
    private var w: BreakdownWorld!
    private var data: GameData!

    override func setUpWithError() throws {
        w = try BreakdownWorld.load()
        data = try GameData.load(preferredLanguages: ["ru"])
    }

    private func kaze(_ ecu: Double) throws -> CarConfig { try w.build("kaze_sx2", ecu, 0.0, 0.0) }

    private func drive(_ car: CarConfig, auto: Bool) throws -> BreakdownDriver {
        auto ? try w.autoRun(car, Sim.halfMileM) : try w.handRun(car, Sim.halfMileM, w.lamps(car))
    }

    private func snapshot(_ d: BreakdownDriver, _ ecu: Int, automatic: Bool) -> RunSnapshot {
        RunSnapshot(result: d.race.result(), ecu: ecu, gearbox: 0, suspension: 0, automatic: automatic)
    }

    private func gear(_ line: BreakdownLine) -> Int? {
        if case let .shift(_, g, _, _, _)? = line.loss { return g }
        return nil
    }

    func testTheDrivingLinesOfTheDirtyMileRoundToTenthsThatAddUp() {
        let section = BreakdownSection([
            .gas(seconds: 0.0),
            .shift(seconds: -0.048, fromGear: 0, rpm: 6000, limiterS: 0, reachedGear: true),
            .shift(seconds: 0.145, fromGear: 1, rpm: 7200, limiterS: 0.25, reachedGear: true),
            .shift(seconds: 0.0, fromGear: 2, rpm: 6600, limiterS: 0, reachedGear: true),
            .shift(seconds: 0.099, fromGear: 3, rpm: 5800, limiterS: 0, reachedGear: true),
        ])
        XCTAssertEqual(section.lines.compactMap(gear), [1, 3])
        XCTAssertEqual(section.lines.map(\.tenths), [1, 1])
        let rest = try? XCTUnwrap(section.rest)
        XCTAssertNil(rest?.loss)
        XCTAssertEqual(rest?.count, 1)
        XCTAssertEqual(rest?.tenths, 0)
        XCTAssertEqual(section.tenths, 2)
    }

    func testTheTuneReserveOfTheStockKazeRoundsToTenthsThatAddUp() {
        let section = BreakdownSection([
            .part(seconds: 0.798, part: .ecu, time60From: nil, time60To: nil),
            .part(seconds: 0.148, part: .gearbox, time60From: nil, time60To: nil),
            .part(seconds: 0.534, part: .suspension, time60From: 2.73, time60To: 2.58),
        ])
        XCTAssertEqual(section.lines.map(\.tenths), [8, 2, 5])
        XCTAssertNil(section.rest)
        XCTAssertEqual(section.tenths, 15)
    }

    func testRoundedLinesAlwaysAddUpToTheRoundedTotal() throws {
        let rnd = SeedRandom(seed: 7)
        for _ in 0..<100 {
            let n = 1 + (try rnd.nextInt(bound: 8))
            let seconds = try (0..<n).map { _ in Double(try rnd.nextInt(bound: 1601) - 400) / 1000.0 }
            let tenths = Tenths.split(seconds)
            let milli = seconds.reduce(0) { $0 + javaRound($1 * 1000) }
            XCTAssertEqual(tenths.reduce(0, +), Int((Double(milli + 50) / 100).rounded(.down)))
            for i in seconds.indices { XCTAssertLessThan(abs(Double(tenths[i]) - seconds[i] * 10), 1.0, "\(seconds[i]) -> \(tenths[i])") }
        }
    }

    func testMoreLinesThanFitKeepTheBiggestThreeAndFoldTheRest() {
        let section = BreakdownSection([
            .gas(seconds: 0.06),
            .shift(seconds: 0.30, fromGear: 0, rpm: 7200, limiterS: 0.4, reachedGear: true),
            .shift(seconds: 0.07, fromGear: 1, rpm: 5000, limiterS: 0, reachedGear: true),
            .shift(seconds: 0.20, fromGear: 2, rpm: 5000, limiterS: 0, reachedGear: true),
            .shift(seconds: 0.02, fromGear: 3, rpm: 6000, limiterS: 0, reachedGear: true),
            .auto(seconds: 0.10, shifts: 1),
        ])
        XCTAssertEqual(section.lines.count, 3)
        XCTAssertEqual(gear(section.lines[0]), 0)
        if case .auto? = section.lines[2].loss {} else { XCTFail("the automatic is the third line") }
        XCTAssertEqual(section.rest?.count, 3)
        XCTAssertEqual(section.tenths, 8)
    }

    func testAGearTheRunNeverReachedIsNotALineOfItsOwn() {
        let section = BreakdownSection([
            .shift(seconds: 0.4, fromGear: 3, rpm: nil, limiterS: 0, reachedGear: true),
            .shift(seconds: 0.2, fromGear: 4, rpm: nil, limiterS: 0, reachedGear: false),
        ])
        XCTAssertEqual(section.lines.count, 1)
        XCTAssertEqual(section.rest?.tenths, 2)
        XCTAssertEqual(section.tenths, 6)
    }

    func testTheStockKazeOnTheAutomaticLosesTheYardByItsDriving() throws {
        let car = try kaze(0.0)
        let d = try drive(car, auto: true)
        let king = try w.rival("yard")
        let b = try XCTUnwrap(
            try RunBreakdowns.of(car, distanceM: Sim.halfMileM, suspension: w.suspension, log: d.log, ceiling: try w.ceiling(car), expectedTime: d.race.result().timeFinish)
        )
        let view = BreakdownView(b, rivalTime: king)
        XCTAssertTrue(view.lost)
        XCTAssertEqual(view.verdict, .driving)
        XCTAssertEqual(data.texts.number(b.reference), "22,05")
        XCTAssertEqual(javaRound((king - b.reference) * 100), 19)
        let biggest = try XCTUnwrap(view.biggest)
        guard case let .auto(_, shifts)? = biggest.loss else { return XCTFail("the automatic is the biggest loss") }
        XCTAssertEqual(shifts, 4)
        XCTAssertEqual(biggest.tenths, 3)
        XCTAssertEqual(view.times.map(\.mark), [.limit, .lamps, .rival, .run])
        let shares = BreakdownShares(ecu: 0, gearbox: 0, suspension: 0, gearboxLimit: 50)
        let now = snapshot(d, 0, automatic: true)
        let copy = BreakdownCopy(texts: data.texts, view: view, before: nil, now: now, shiftLightRpm: car.shiftLightRpm, shares: shares, note: "")
        XCTAssertEqual(copy.word, "ЕЗДА")
        XCTAssertEqual(copy.stripMain, "По лампам 22,05 с: победа на 0,19 с")
        XCTAssertEqual(copy.stripBiggest, "Больше всего: автомат, 4 переключения -0,3 с")
        XCTAssertTrue(copy.rows.isEmpty)
    }

    func testADefeatByKnockNamesTheKnockAsTheBiggestLoss() throws {
        var car = try kaze(0.0)
        car.ecu = EcuMaps(fuel: try EcuMap.flat(1.0), ignition: try EcuMap.flat(1.10))
        let d = try drive(car, auto: false)
        let king = try w.rival("yard")
        let b = try w.breakdown(car, Sim.halfMileM, d)
        let view = BreakdownView(b, rivalTime: king)
        XCTAssertTrue(view.lost)
        XCTAssertEqual(view.verdict, .tune)
        let biggest = try XCTUnwrap(view.biggest)
        guard case .knock? = biggest.loss else { return XCTFail("knock is the biggest loss") }
        XCTAssertGreaterThanOrEqual(biggest.tenths, 10)
    }

    func testARunThatBeatsTheRivalIsJudgedByTheBiggerLoss() throws {
        let car = try kaze(0.0)
        let b = try w.breakdown(car, Sim.halfMileM, try drive(car, auto: false))
        let view = BreakdownView(b, rivalTime: b.time + 1.0)
        XCTAssertFalse(view.lost)
        XCTAssertEqual(view.verdict, .tune)
        XCTAssertEqual(view.driving.tenths, 0)
        XCTAssertGreaterThanOrEqual(view.machine.tenths, 10)
        XCTAssertFalse(view.machine.lines.contains { if case .knock? = $0.loss { return true } else { return false } })
        guard case let .part(_, part, _, _)? = view.biggest?.loss else { return XCTFail("a part is the biggest loss") }
        XCTAssertEqual(part, .suspension)
    }

    func testASecondRunWithANewEcuMapNamesOnlyTheEcuAndTheFinishGetsFaster() throws {
        let a = snapshot(try drive(try kaze(0.3), auto: false), 30, automatic: false)
        let b = snapshot(try drive(try kaze(0.5), auto: false), 50, automatic: false)
        let changes = RunCompare.changes(a, b)
        XCTAssertEqual(changes.map(\.piece), [.ecu])
        XCTAssertEqual(changes[0].from, 30)
        XCTAssertEqual(changes[0].to, 50)
        XCTAssertEqual(try XCTUnwrap(a.result.timeFinish), 21.928, accuracy: 0.0005)
        XCTAssertEqual(try XCTUnwrap(b.result.timeFinish), 21.849, accuracy: 0.0005)
        XCTAssertEqual(RunCompare.difference(.finish, a.result, b.result), -8)
    }

    func testTheSameRunTwiceDiffersByNothing() throws {
        let a = snapshot(try drive(try kaze(0.0), auto: true), 0, automatic: true)
        let b = snapshot(try drive(try kaze(0.0), auto: true), 0, automatic: true)
        XCTAssertTrue(RunCompare.changes(a, b).isEmpty)
        for split in Split.allCases { XCTAssertEqual(RunCompare.difference(split, a.result, b.result), 0, "\(split)") }
        let car = try kaze(0.0)
        let d = try drive(car, auto: true)
        let view = BreakdownView(try w.breakdown(car, Sim.halfMileM, d), rivalTime: nil)
        let copy = BreakdownCopy(
            texts: data.texts, view: view, before: a, now: b, shiftLightRpm: car.shiftLightRpm,
            shares: BreakdownShares(ecu: 0, gearbox: 0, suspension: 0, gearboxLimit: 50), note: ""
        )
        XCTAssertTrue(copy.chips.isEmpty)
        XCTAssertEqual(copy.rows.map(\.diff), Array(repeating: "так же", count: 5))
    }

    func testEngineWorksBetweenTwoRunsAreAChangeOfTheirOwn() throws {
        let r = try drive(try kaze(0.0), auto: true).race.result()
        let stock = RunSnapshot(result: r, ecu: 0, gearbox: 0, suspension: 0, automatic: true)
        let light = RunSnapshot(result: r, ecu: 0, gearbox: 0, suspension: 0, automatic: true, engine: ["pistons_light": 0.55])
        let refined = RunSnapshot(result: r, ecu: 0, gearbox: 0, suspension: 0, automatic: true, engine: ["pistons_light": 0.865])
        XCTAssertEqual(RunCompare.changes(stock, light).map(\.piece), [.engine])
        XCTAssertEqual(RunCompare.changes(light, refined).map(\.piece), [.engine])
        XCTAssertTrue(RunCompare.changes(light, RunSnapshot(result: r, ecu: 0, gearbox: 0, suspension: 0, automatic: true, engine: ["pistons_light": 0.55])).isEmpty)
    }

    func testSwitchingOffTheAutomaticIsAChangeOfItsOwn() throws {
        let a = snapshot(try drive(try kaze(0.0), auto: true), 0, automatic: true)
        let b = snapshot(try drive(try kaze(0.0), auto: false), 0, automatic: false)
        XCTAssertEqual(RunCompare.changes(a, b).map(\.piece), [.shifting])
        XCTAssertNotNil(RunCompare.difference(.start, a.result, b.result))
    }

    func testAFasterCarIsNamedOnlyAfterADefeatOnTheLampsWithoutKnock() {
        let garage = [(name: "Apex Ultra", time: 21.6), (name: "Horizon GT-X", time: 21.2)]
        XCTAssertEqual(FasterCar.name(lost: true, detonation: false, automatic: false, ownLights: 21.43, others: garage), "Horizon GT-X")
        XCTAssertNil(FasterCar.name(lost: false, detonation: false, automatic: false, ownLights: 21.43, others: garage))
        XCTAssertNil(FasterCar.name(lost: true, detonation: true, automatic: false, ownLights: 21.43, others: garage))
        XCTAssertNil(FasterCar.name(lost: true, detonation: false, automatic: true, ownLights: 21.43, others: garage))
    }

    func testRoundingLikeJavaNeverTrapsOnNanOrInfinity() {
        XCTAssertEqual(javaRound(2.5), 3)
        XCTAssertEqual(javaRound(-2.5), -2)
        XCTAssertEqual(javaRound(.nan), 0)
        XCTAssertEqual(javaRound(.infinity), Int.max)
        XCTAssertEqual(javaRound(-.infinity), Int.min)
        XCTAssertEqual(Tenths.split([.nan, 0.12]), [0, 1])
        XCTAssertEqual(Tenths.split([.infinity, 0.12]).count, 2)
    }

    func testTheLastRunIsKeptPerCarAndDistance() throws {
        let r = try drive(try kaze(0.0), auto: true).race.result()
        let run = RunSnapshot(result: r, ecu: 0, gearbox: 0, suspension: 0, automatic: true)
        let id = "test_car_\(UUID().uuidString)"
        XCTAssertNil(LastRuns.swap(carId: id, distanceM: Sim.halfMileM, run))
        XCTAssertNil(LastRuns.swap(carId: id, distanceM: Sim.mileM, run))
        XCTAssertNotNil(LastRuns.swap(carId: id, distanceM: Sim.halfMileM, run))
    }
}
