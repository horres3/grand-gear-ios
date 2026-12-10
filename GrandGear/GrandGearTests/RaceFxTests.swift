@testable import GrandGear
import GrandGearSim
import XCTest

final class RaceFxTests: XCTestCase {
    private let frameS: CGFloat = 1.0 / 60
    private let rearM = 3.5
    private let frontM = 0.8

    private func effects(_ drivetrain: Drivetrain = .rwd) -> RaceEffects {
        RaceEffects(drivetrain: drivetrain, rearM: rearM, frontM: frontM)
    }

    private func kmh(_ value: CGFloat) -> CGFloat { value / 3.6 }

    private func run(_ fx: RaceEffects, _ frames: Int, noseM: Double = 0, speedMs: CGFloat = 0, accel: CGFloat = 0, smoke: CGFloat = 0, running: Bool = true) {
        for _ in 0..<frames {
            fx.frame(frameS, noseM: noseM, speedMs: speedMs, accelMs2: accel, smoke: smoke, running: running, screenSpeed: RaceCamera.screenSpeed(Double(speedMs)))
        }
    }

    private func alive(_ fx: RaceEffects) -> Int { (0..<RaceFx.puffs).filter { fx.puffAlive($0) }.count }

    func testSmokeIsTheTireSquealAndComesAtOnceThenEvery128Ms() {
        XCTAssertEqual(RaceFx.smokeForce(started: true, throttle: true, gear: 0, shifting: false, speedMs: 0), 1)
        XCTAssertEqual(RaceFx.smokeForce(started: true, throttle: true, gear: 0, shifting: false, speedMs: 6), 0.5, accuracy: 1e-6)
        XCTAssertEqual(RaceFx.smokeForce(started: true, throttle: true, gear: 1, shifting: false, speedMs: 3), 0)
        XCTAssertEqual(RaceFx.smokeForce(started: true, throttle: false, gear: 0, shifting: false, speedMs: 3), 0)
        let fx = effects()
        run(fx, 120)
        XCTAssertEqual(fx.puffsBorn, 0)
        run(fx, 1, smoke: 1)
        XCTAssertEqual(fx.puffsBorn, 1)
        run(fx, 179, smoke: 1)
        XCTAssertEqual(fx.puffsBorn, 1 + Int(3 / RaceFx.puffEveryS))
    }

    func testPuffsFitThePoolAndDriftAwayWhileTheModelStands() {
        let fx = effects()
        var most = 0
        for i in 0..<600 {
            run(fx, 1, noseM: Double(i) * 0.05, smoke: 1)
            most = Swift.max(most, alive(fx))
        }
        XCTAssertTrue((7...8).contains(most))
        run(fx, 30, running: false)
        XCTAssertGreaterThan(alive(fx), 0)
        run(fx, 30, running: false)
        XCTAssertEqual(alive(fx), 0)
    }

    func testSmokeComesFromTheDrivenWheelsAndTrailsAQuarterBehind() {
        let rear = effects(.rwd)
        run(rear, 1, noseM: 10, smoke: 1)
        XCTAssertEqual(rear.puffAtM(0), 10 - rearM, accuracy: 1e-9)
        run(rear, 1, noseM: 14)
        XCTAssertEqual(rear.puffAtM(0), 10 - rearM + 1, accuracy: 1e-9)
        let front = effects(.fwd)
        run(front, 1, noseM: 10, smoke: 1)
        XCTAssertEqual(front.puffAtM(0), 10 - frontM, accuracy: 1e-9)
        for puff in 0..<40 { XCTAssertEqual(RaceFx.frontAxle(.awd, puff), puff % 2 == 1) }
    }

    func testTireMarksRunFromWhereTheSquealBeganToWhereItEndedAndOnlySixAreKept() {
        let fx = effects()
        run(fx, 1, noseM: 0, smoke: 1)
        run(fx, 1, noseM: 6, smoke: 0.4)
        run(fx, 1, noseM: 9, smoke: 0)
        XCTAssertEqual(fx.marks, 1)
        XCTAssertEqual(fx.markFromM[0], -rearM, accuracy: 1e-9)
        XCTAssertEqual(fx.markToM[0], 6 - rearM, accuracy: 1e-9)
        let all = effects(.awd)
        run(all, 1, noseM: 0, smoke: 1)
        run(all, 1, noseM: 5, smoke: 1)
        XCTAssertEqual(all.markToM[0], 5 - frontM, accuracy: 1e-9)
        let many = effects()
        for burst in 0..<9 {
            run(many, 1, noseM: Double(burst) * 10, smoke: 1)
            run(many, 1, noseM: Double(burst) * 10 + 2, smoke: 0)
        }
        XCTAssertEqual(many.marks, RaceFx.tireMarks)
        XCTAssertEqual((0..<many.marks).map { many.markFromM[$0] + rearM }.sorted(), [30, 40, 50, 60, 70, 80])
    }

    func testTheLeadFollowsAccelerationAndTheCameraNeverGoesBack() {
        XCTAssertEqual(RaceFx.leadTarget(5), 37.5, accuracy: 1e-4)
        XCTAssertEqual(RaceFx.leadTarget(40), RaceFx.leadMaxPx)
        XCTAssertEqual(RaceFx.leadTarget(-6), 0)
        let fx = effects()
        var camera = 0.0, nose = 0.0
        var speed: CGFloat = 0
        for i in 0..<600 {
            let accel: CGFloat = (150...170).contains(i % 200) ? -2 : 5
            speed = Swift.max(speed + accel * frameS, 0)
            nose += Double(speed * frameS)
            run(fx, 1, noseM: nose, speedMs: speed, accel: accel)
            let zoom = RaceCamera.zoom(Double(speed))
            let next = RaceFx.cameraM(before: camera, noseM: nose, leadPx: fx.leadPx, zoom: zoom)
            XCTAssertGreaterThanOrEqual(next, camera)
            camera = next
            let ahead = CGFloat(nose - camera) * RaceCamera.ppm * zoom
            XCTAssertTrue(ahead >= 0 && ahead <= RaceFx.leadMaxPx + 1e-3)
        }
        let held = fx.leadPx
        run(fx, 120, accel: 5, running: false)
        XCTAssertEqual(fx.leadPx, held)
    }

    func testSpeedLinesComeOneByOneFrom120To220RunFasterThanTheRoadAndFadeAfterTheFinish() {
        XCTAssertEqual(RaceFx.lineForce(kmh(120)), 0, accuracy: 1e-6)
        XCTAssertEqual(RaceFx.linesShown(RaceFx.lineForce(kmh(170))), 4)
        XCTAssertEqual(RaceFx.linesShown(1), RaceFx.speedLines)
        let fx = effects()
        let speed = kmh(230)
        run(fx, 60, speedMs: speed)
        XCTAssertEqual(fx.lineForce, 1, accuracy: 1e-5)
        let before = fx.linePhase
        run(fx, 1, speedMs: speed)
        for line in 0..<RaceFx.speedLines {
            var moved = fx.linePhase[line] - before[line]
            if moved < 0 { moved += 1 }
            let px = moved * (RaceCamera.viewW + RaceFx.lineW[line])
            let road = RaceCamera.screenSpeed(Double(speed)) * frameS
            XCTAssertTrue(px > road * 1.35 && px < road * 2.05)
        }
        run(fx, 29, speedMs: speed, running: false)
        XCTAssertGreaterThan(fx.lineForce, 0)
        run(fx, 2, speedMs: speed, running: false)
        XCTAssertEqual(fx.lineForce, 0)
    }

    func testShakeStartsAt160NeverExceedsTwoPixelsAndDiesDown() {
        XCTAssertEqual(RaceFx.shakeAmp(kmh(160)), 0, accuracy: 1e-6)
        XCTAssertEqual(RaceFx.shakeAmp(kmh(260)), RaceFx.shakeMaxPx, accuracy: 1e-6)
        let fx = effects()
        for i in 0..<1200 {
            run(fx, 1, speedMs: kmh(100 + CGFloat(i) * 0.25))
            XCTAssertLessThanOrEqual(abs(fx.shakePx), RaceFx.shakeMaxPx)
            if i < 240 { XCTAssertEqual(fx.shakePx, 0) }
        }
        run(fx, 42, speedMs: kmh(280), running: false)
        for _ in 0..<60 {
            run(fx, 1, speedMs: kmh(280), running: false)
            XCTAssertLessThan(abs(fx.shakePx), 0.05)
        }
    }

    func testWheelSpokesSmearAlongTheArcOfOneFrame() {
        let radius: CGFloat = 31 * 0.7
        XCTAssertEqual(RaceFx.spinArc(0, wheelRadius: radius), 0)
        let slow = RaceFx.spinArc(20 / 3.6 / 60, wheelRadius: radius)
        XCTAssertEqual(slow * 180 / .pi, 17.1, accuracy: 0.2)
        XCTAssertEqual(RaceFx.spinArc(250 / 3.6 / 60, wheelRadius: radius), RaceFx.spinArcMax)
        XCTAssertEqual(RaceFx.spinCopies(0), 1)
        XCTAssertEqual(RaceFx.spinCopies(11.9 * .pi / 180), 1)
        XCTAssertEqual(RaceFx.spinCopies(slow), 2)
        XCTAssertEqual(RaceFx.spinCopies(RaceFx.spinArcMax), RaceFx.spinCopiesMax)
        XCTAssertEqual(RaceFx.spinInk(1), 1)
        for copies in 2...RaceFx.spinCopiesMax {
            XCTAssertLessThan(RaceFx.spinInk(copies), RaceFx.spinInk(copies - 1))
            XCTAssertGreaterThan(RaceFx.spinInk(copies), 1 / CGFloat(copies))
        }
    }

    func testALongFrameCountsAsATenthOfASecondAtMost() {
        let fx = effects()
        fx.frame(frameS, noseM: 0, speedMs: 0, accelMs2: 0, smoke: 1, running: true, screenSpeed: 0)
        fx.frame(30, noseM: 0, speedMs: 0, accelMs2: 0, smoke: 0, running: false, screenSpeed: 0)
        XCTAssertTrue(fx.puffAlive(0))
        XCTAssertEqual(fx.puffAge[0], 0.1, accuracy: 1e-6)
    }
}
