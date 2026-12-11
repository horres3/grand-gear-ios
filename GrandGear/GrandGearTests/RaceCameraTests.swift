@testable import GrandGear
import GrandGearSim
import XCTest

final class RaceCameraTests: XCTestCase {
    private let kmh = 1.0 / 3.6

    func testTheFrameStaysFullSizeAtLowSpeedAndPullsBackToSevenTenths() {
        XCTAssertEqual(RaceCamera.zoom(0), 1)
        XCTAssertEqual(RaceCamera.zoom(60 * kmh), 1, accuracy: 1e-6)
        XCTAssertEqual(RaceCamera.zoom(160 * kmh), 0.85, accuracy: 1e-4)
        XCTAssertEqual(RaceCamera.zoom(260 * kmh), 0.7, accuracy: 1e-6)
        XCTAssertEqual(RaceCamera.zoom(400 * kmh), 0.7, accuracy: 1e-6)
        let zooms = (0...400).map { RaceCamera.zoom(Double($0) * kmh) }
        XCTAssertTrue(zip(zooms, zooms.dropFirst()).allSatisfy { $1 <= $0 })
    }

    func testTheRoadOnScreenAlwaysSpeedsUpWithTheCar() {
        let speeds = (0...400).map { RaceCamera.screenSpeed(Double($0) * kmh) }
        XCTAssertTrue(zip(speeds, speeds.dropFirst()).allSatisfy { $1 > $0 })
    }

    func testARoadsideMarkCrossesTheScreenWithinTheAgreedTimes() {
        func crossing(_ kmhValue: Int) -> CGFloat { RaceCamera.viewW / RaceCamera.screenSpeed(Double(kmhValue) * kmh) }
        XCTAssertLessThanOrEqual(crossing(20), 3.5)
        XCTAssertLessThanOrEqual(crossing(100), 0.75)
        XCTAssertLessThanOrEqual(crossing(200), 0.5)
        XCTAssertTrue((1...320).allSatisfy { crossing($0) >= 0.25 })
    }

    func testTheFirstThreeMetresMoveTheRoadByTwoHundredPixels() {
        XCTAssertGreaterThanOrEqual(3 * RaceCamera.ppm * RaceCamera.zoom(18 * kmh), 200)
    }

    func testANoseStaysInPlaceAndAMetreIsSeventyPixelsAtFullSize() {
        for zoom: CGFloat in [1, 0.85, 0.7, 0.5] { XCTAssertEqual(RaceCamera.screenX(0, zoom: zoom), RaceCamera.carX) }
        XCTAssertEqual(RaceCamera.screenX(1, zoom: 1) - RaceCamera.screenX(0, zoom: 1), 70, accuracy: 1e-4)
        XCTAssertEqual(RaceCamera.screenX(1, zoom: 0.7) - RaceCamera.screenX(0, zoom: 0.7), 49, accuracy: 1e-4)
    }

    func testTheFrameShowsEighteenMetresAtFullSizeAndTwentySixWhenPulledBack() {
        XCTAssertEqual(RaceCamera.rightM(500, zoom: 1) - RaceCamera.leftM(500, zoom: 1), 18.3, accuracy: 0.05)
        XCTAssertEqual(RaceCamera.rightM(500, zoom: 0.7) - RaceCamera.leftM(500, zoom: 0.7), 26.1, accuracy: 0.05)
        XCTAssertEqual(RaceCamera.leftM(500, zoom: 1), 500 - 360.0 / 70.0, accuracy: 1e-9)
    }

    func testTheRoadMovesEvenlyWhenFramesHoldDifferentNumbersOfModelSteps() {
        let speed = 250.0 / 3.6
        var path = 0.0, acc = 0.0, shown = 0.0
        var stepsSeen = Set<Int>()
        for delta in [0.0162, 0.0171, 0.0166, 0.0085, 0.0249, 0.0167, 0.0160, 0.0173, 0.0333, 0.0001, 0.0167] {
            acc += delta
            var steps = 0
            while acc >= Sim.dt {
                path += speed * Sim.dt
                acc -= Sim.dt
                steps += 1
            }
            stepsSeen.insert(steps)
            let before = shown
            shown = RaceCamera.shownPath(before: shown, path: path, speedMs: speed, leftover: acc, finish: Sim.mileM)
            XCTAssertEqual(shown - before, speed * delta, accuracy: 1e-9)
        }
        XCTAssertGreaterThanOrEqual(stepsSeen.count, 3)
    }

    func testTheShownPathNeverRunsBackAndStopsOnTheFinishLine() {
        let mile = Sim.mileM
        XCTAssertEqual(RaceCamera.shownPath(before: 10, path: 10, speedMs: 0, leftover: 0.004, finish: mile), 10)
        XCTAssertEqual(RaceCamera.shownPath(before: 10.3, path: 10, speedMs: 60, leftover: 0, finish: mile), 10.3)
        XCTAssertEqual(RaceCamera.shownPath(before: 0, path: 10, speedMs: 60, leftover: 0.1, finish: mile), 10 + 60 * Sim.dt, accuracy: 1e-12)
        XCTAssertEqual(RaceCamera.shownPath(before: 0, path: 10, speedMs: 60, leftover: -1, finish: mile), 10)
        XCTAssertEqual(RaceCamera.shownPath(before: mile - 0.6, path: mile - 0.2, speedMs: 240 / 3.6, leftover: 0.008, finish: mile), mile)
        XCTAssertGreaterThan(RaceCamera.shownPath(before: 100, path: 100.2, speedMs: 240 / 3.6, leftover: 0.004, finish: mile), 100.2)
    }

    func testTheWheelRimRollsAtTheSpeedOfTheRoad() {
        for radius: CGFloat in [20.8, 21.7, 25, 18.9] {
            let turned = RaceCamera.wheelAngle(100, wheelRadius: radius) - RaceCamera.wheelAngle(100.01, wheelRadius: radius)
            XCTAssertEqual(turned * radius, 0.01 * RaceCamera.ppm, accuracy: 0.01 * RaceCamera.ppm * 0.02)
        }
        XCTAssertEqual(RaceCamera.wheelAngle(0, wheelRadius: 21.7), 0)
        XCTAssertLessThan(RaceCamera.wheelAngle(0.05, wheelRadius: 21.7), 0)
        XCTAssertTrue((0...1700).allSatisfy { (-2 * CGFloat.pi...0).contains(RaceCamera.wheelAngle(Double($0), wheelRadius: 21.7)) })
    }
}

final class RaceRoadTests: XCTestCase {
    private let postM = 8.0 / 70.0

    private func count(_ carM: Double, _ zoom: CGFloat, step: Double, length: Double) -> Int {
        RaceRoad.shown(RaceCamera.leftM(carM, zoom: zoom), RaceCamera.rightM(carM, zoom: zoom), step: step, length: length)
    }

    func testTheFrameAlwaysHoldsFourDashesNineKerbBlocksAndFourPosts() {
        var carM = 0.0
        while carM <= Sim.mileM {
            XCTAssertGreaterThanOrEqual(count(carM, 1, step: RaceRoad.dashStepM, length: RaceRoad.dashM), 4)
            XCTAssertGreaterThanOrEqual(count(carM, 1, step: RaceRoad.kerbBlockM, length: RaceRoad.kerbBlockM), 9)
            XCTAssertGreaterThanOrEqual(count(carM, 1, step: RaceRoad.railPostStepM, length: postM), 4)
            carM += 0.05
        }
    }

    func testOnlyMarksThatTouchTheFrameAreCounted() {
        XCTAssertEqual(RaceRoad.first(-2, step: 4, length: 2), 0)
        XCTAssertEqual(RaceRoad.first(1.99, step: 4, length: 2), 0)
        XCTAssertEqual(RaceRoad.first(2, step: 4, length: 2), 1)
        XCTAssertEqual(RaceRoad.first(-5.1, step: 4, length: 2), -1)
        XCTAssertEqual(RaceRoad.last(8.01, step: 4), 2)
        XCTAssertEqual(RaceRoad.last(8, step: 4), 1)
        XCTAssertEqual(RaceRoad.shown(2.5, 3.5, step: 4, length: 2), 0)
    }

    func testADashStretchesByTheFramePathAndFadesButNeverFillsThePeriod() {
        XCTAssertEqual(RaceRoad.smear(0), 0)
        XCTAssertEqual(RaceRoad.smear(-0.3), 0)
        XCTAssertEqual(RaceRoad.smear(250 / 3.6 / 60), 1.16, accuracy: 0.01)
        XCTAssertEqual(RaceRoad.smear(7), 2)
        XCTAssertEqual(RaceRoad.ink(0), 1)
        XCTAssertEqual(RaceRoad.ink(RaceRoad.smear(7)), 0.5, accuracy: 1e-6)
    }

    func testTheSmearedDashAndKerbTakeTheirColourFromATableMadeOnce() {
        for ink: CGFloat in [0.5, 0.537, 0.62, 0.999, 1] {
            let step = RaceWorld.inkStep(ink)
            XCTAssertEqual(CGFloat(step) / CGFloat(RaceWorld.inkSteps), ink, accuracy: 0.005)
            XCTAssertEqual(RaceWorld.dashInks[step], Theme.track.mixed(Theme.muted, CGFloat(step) / CGFloat(RaceWorld.inkSteps)))
            XCTAssertEqual(RaceWorld.kerbInks[step], Theme.shade2.mixed(Theme.muted, CGFloat(step) / CGFloat(RaceWorld.inkSteps)))
        }
        XCTAssertEqual(RaceWorld.inkStep(-1), 0)
        XCTAssertEqual(RaceWorld.inkStep(2), RaceWorld.inkSteps)
    }

    func testBoardsStandEveryFiftyMetresAndTheMileMarksReplaceTheirNeighbours() {
        XCTAssertEqual(RaceRoad.boards(Sim.halfMileM), 16)
        XCTAssertEqual(RaceRoad.boards(Sim.mileM), 32)
        XCTAssertFalse(RaceRoad.boardShown(0, distanceM: Sim.halfMileM))
        XCTAssertTrue(RaceRoad.boardShown(16, distanceM: Sim.halfMileM))
        XCTAssertFalse(RaceRoad.boardShown(17, distanceM: Sim.halfMileM))
        XCTAssertFalse(RaceRoad.boardShown(16, distanceM: 800))
        for distance in [Sim.halfMileM, Sim.mileM] {
            XCTAssertFalse(RaceRoad.boardShown(4, distanceM: distance))
            XCTAssertFalse(RaceRoad.boardShown(8, distanceM: distance))
            XCTAssertTrue(RaceRoad.boardShown(3, distanceM: distance))
            XCTAssertTrue(RaceRoad.boardShown(9, distanceM: distance))
        }
        XCTAssertTrue(RaceRoad.boardShown(4, distanceM: 201))
    }
}

final class FramePaceTests: XCTestCase {
    private let unevenMs = [16.4, 14.1, 19.3, 16.9, 12.8, 20.6, 17.2, 15.5, 18.0, 5.1, 26.7, 17.4, 16.0]

    func testUnevenFrameTimesComeOutEvenAndKeepUpWithRealTime() {
        let mean = unevenMs.reduce(0, +) / Double(unevenMs.count) / 1000
        var pace = FramePace()
        var real = 0.0, paced = 0.0, spread = 0.0
        for frame in 0..<2000 {
            let raw = unevenMs[frame % unevenMs.count] / 1000
            let even = pace.next(raw)
            real += raw
            paced += even
            if frame >= 24 { spread = Swift.max(spread, abs(even - mean)) }
        }
        XCTAssertLessThan(spread, mean * 0.08)
        XCTAssertEqual(paced, real, accuracy: 0.02)
    }

    func testALongStallPassesThroughAndStartsAfresh() {
        var pace = FramePace()
        for _ in 0..<30 { _ = pace.next(1.0 / 60) }
        XCTAssertEqual(pace.next(0.1), 0.1)
        XCTAssertEqual(pace.next(0.02), 0.02, accuracy: 1e-9)
        XCTAssertEqual(pace.next(0.016), 0.018, accuracy: 1e-9)
    }
}
