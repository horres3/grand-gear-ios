@testable import GrandGear
import XCTest

final class CarTurnTests: XCTestCase {
    private static let steps = 400

    private func samples() -> [Float] { (0...CarTurnTests.steps).map { Float($0) / Float(CarTurnTests.steps) } }

    func testACarThatIsNotTurningStandsStillAndClean() {
        for target: Float in [-1, 1] {
            let u = CarTurn.progress(target, target)
            XCTAssertEqual(u, 1)
            XCTAssertEqual(CarTurn.facing(u, target), target, accuracy: 1e-5)
            XCTAssertEqual(CarTurn.pitch(u), 0, accuracy: 1e-4)
            XCTAssertEqual(CarTurn.lift(u), 0, accuracy: 1e-4)
            for i in 0..<CarTurn.puffs { XCTAssertEqual(CarTurn.puffAlpha(i, u), 0) }
        }
    }

    func testTheTurnStartsFacingTheOldWayAndEndsFacingTheNewWay() {
        for target: Float in [-1, 1] {
            XCTAssertEqual(CarTurn.progress(-target, target), 0)
            XCTAssertEqual(CarTurn.facing(0, target), -target, accuracy: 1e-5)
            XCTAssertEqual(CarTurn.facing(1, target), target, accuracy: 1e-5)
            let facings = samples().map { CarTurn.facing($0, target) * target }
            XCTAssertTrue(zip(facings, facings.dropFirst()).allSatisfy { $1 >= $0 - 1e-5 })
        }
    }

    func testNothingJumpsBetweenFrames() {
        let us = samples()
        for (a, b) in zip(us, us.dropFirst()) {
            XCTAssertLessThan(abs(CarTurn.facing(b, 1) - CarTurn.facing(a, 1)), 0.05)
            XCTAssertLessThan(abs(CarTurn.pitch(b) - CarTurn.pitch(a)), 0.2)
            XCTAssertLessThan(abs(CarTurn.lift(b) - CarTurn.lift(a)), 0.2)
            for i in 0..<CarTurn.puffs {
                XCTAssertLessThan(abs(CarTurn.puffAlpha(i, b) - CarTurn.puffAlpha(i, a)), 0.03)
                XCTAssertLessThan(abs(CarTurn.puffRadius(i, b) - CarTurn.puffRadius(i, a)), 1)
            }
        }
    }

    func testTheNoseDivesWhileBrakingAndTheTailSquatsWhileLeaving() {
        XCTAssertTrue(samples().filter { $0 > 0.02 && $0 < 0.3 }.allSatisfy { CarTurn.pitch($0) < 0 })
        XCTAssertTrue(samples().filter { $0 > 0.7 && $0 < 0.98 }.allSatisfy { CarTurn.pitch($0) > 0 })
        XCTAssertTrue(samples().allSatisfy { abs(CarTurn.pitch($0)) <= 3.5 && (0...5.01).contains(CarTurn.lift($0)) })
    }

    func testTheSmokeIsThickestWhileTheCarIsThinnestAndIsGoneByTheEnd() {
        func smoke(_ u: Float) -> Double { (0..<CarTurn.puffs).reduce(0) { $0 + Double(CarTurn.puffAlpha($1, u)) } }
        XCTAssertTrue(smoke(0.5) > smoke(0.2) && smoke(0.5) > smoke(0.9))
        XCTAssertGreaterThan(smoke(0.5), 2.0)
        XCTAssertEqual(smoke(0), 0)
        XCTAssertTrue((0..<CarTurn.puffs).allSatisfy { CarTurn.puffAlpha($0, 0.5) <= 0.8 })
    }

    func testChangingTheMindHalfWayKeepsTheCarFacingTheSameWay() {
        for turn: Float in [-0.9, -0.5, 0, 0.4, 0.8] {
            let right = CarTurn.facing(CarTurn.progress(turn, 1), 1)
            let left = CarTurn.facing(CarTurn.progress(turn, -1), -1)
            XCTAssertEqual(right, left, accuracy: 1e-4)
        }
    }

    func testAStartedTurnIsFinishedBeforeTheNextOneBegins() {
        XCTAssertEqual(CarTurn.nextTarget(0.3, 1, -1), 1)
        XCTAssertEqual(CarTurn.nextTarget(-1, 1, -1), 1)
        XCTAssertEqual(CarTurn.nextTarget(1, 1, -1), -1)
        XCTAssertEqual(CarTurn.nextTarget(1, 1, 1), 1)
        var turn: Float = -1
        var target: Float = 1
        var progress: [Float] = []
        for frame in 0..<40 {
            let wanted: Float = frame % 7 < 3 ? -1 : 1
            target = CarTurn.nextTarget(turn, target, wanted)
            turn += Swift.min(Swift.max(target - turn, -0.1), 0.1)
            progress.append(CarTurn.progress(turn, target))
        }
        XCTAssertTrue(zip(progress, progress.dropFirst()).allSatisfy { $1 >= $0 - 1e-4 || $0 == 1 })
    }
}
