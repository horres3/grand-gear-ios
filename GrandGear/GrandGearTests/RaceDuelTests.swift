@testable import GrandGear
import GrandGearSim
import XCTest

final class RaceDuelTests: XCTestCase {
    private let frameS: CGFloat = 1.0 / 60
    private let speedZooms: [CGFloat] = [1, 0.9, 0.8, 0.7]
    private let homes: [CGFloat] = [RaceCamera.carX, RaceCamera.carX + RaceFx.leadMaxPx / 2, RaceCamera.carX + RaceFx.leadMaxPx]
    private let viewW = RaceCamera.viewW

    private func gaps() -> [Double] { (-3000...3000).map { Double($0) / 100 } }

    private func rivalNoseX(_ gapM: Double, _ zoom: CGFloat, _ playerX: CGFloat) -> CGFloat { playerX + CGFloat(gapM) * RaceCamera.ppm * zoom }

    func testBothCarsAreFullyInTheFrameForEveryGapUpToThirtyMetres() {
        for speedZoom in speedZooms {
            for home in homes {
                for gap in gaps() {
                    let zoom = RaceDuel.zoom(gap, speedZoom: speedZoom, homeX: home)
                    let player = RaceDuel.playerX(gap, speedZoom: speedZoom, homeX: home)
                    let rival = rivalNoseX(gap, zoom, player)
                    let at = "gap \(gap), speed zoom \(speedZoom), home \(home)"
                    XCTAssertGreaterThanOrEqual(player - RaceDuel.playerLength * zoom, -1e-2, "player tail \(at)")
                    XCTAssertLessThanOrEqual(player, viewW + 1e-2, "player nose \(at)")
                    XCTAssertGreaterThanOrEqual(rival - RaceDuel.rivalLength * zoom, -1e-2, "rival tail \(at)")
                    XCTAssertLessThanOrEqual(rival, viewW + 1e-2, "rival nose \(at)")
                }
            }
        }
    }

    func testTheRivalKeepsTheMarginFromTheEdgeUntilTheZoomHitsTheFloor() {
        for speedZoom in speedZooms {
            for home in homes {
                for gap in gaps() {
                    let zoom = RaceDuel.zoom(gap, speedZoom: speedZoom, homeX: home)
                    if zoom <= RaceDuel.zoomMin { continue }
                    let player = RaceDuel.playerX(gap, speedZoom: speedZoom, homeX: home)
                    let rival = rivalNoseX(gap, zoom, player)
                    let at = "gap \(gap), speed zoom \(speedZoom), home \(home)"
                    if gap > 0 { XCTAssertLessThanOrEqual(rival, viewW - RaceDuel.margin + 1e-2, "ahead \(at)") }
                    if gap < 0 { XCTAssertGreaterThanOrEqual(rival - RaceDuel.rivalLength * zoom, RaceDuel.margin - 1e-2, "behind \(at)") }
                }
            }
        }
    }

    func testAtTheFloorTheMarginShrinksEvenlyAndNeverBelowThirtyEight() {
        for gap in [-30.0, -29, 29, 30] {
            let zoom = RaceDuel.zoom(gap, speedZoom: 1, homeX: RaceCamera.carX)
            XCTAssertEqual(zoom, RaceDuel.zoomMin)
            let player = RaceDuel.playerX(gap, speedZoom: 1, homeX: RaceCamera.carX)
            let rival = rivalNoseX(gap, zoom, player)
            let left = gap > 0 ? player - RaceDuel.playerLength * zoom : rival - RaceDuel.rivalLength * zoom
            let right = viewW - (gap > 0 ? rival : player)
            XCTAssertEqual(left, right, accuracy: 1e-2, "gap \(gap)")
            XCTAssertGreaterThanOrEqual(left, 38, "gap \(gap) margin \(left)")
        }
    }

    func testOneMetreOfGapAtFullZoomIsSeventyUnitsBetweenTheNoses() {
        for gap in [-1.0, 1] {
            let zoom = RaceDuel.zoom(gap, speedZoom: 1, homeX: RaceCamera.carX)
            XCTAssertEqual(zoom, 1)
            let player = RaceDuel.playerX(gap, speedZoom: 1, homeX: RaceCamera.carX)
            XCTAssertEqual(abs(rivalNoseX(gap, zoom, player) - player), 70, accuracy: 1e-3)
        }
    }

    func testLevelCarsAndAFarRivalLeaveTheSpeedCameraAsItWas() {
        for speedZoom in speedZooms {
            for home in homes {
                for gap in [0.0, 45, -45, 120, -400] {
                    XCTAssertEqual(RaceDuel.zoom(gap, speedZoom: speedZoom, homeX: home), speedZoom)
                    XCTAssertEqual(RaceDuel.playerX(gap, speedZoom: speedZoom, homeX: home), home)
                }
            }
        }
    }

    func testPastThirtyMetresTheFrameEasesBackToTheSpeedCameraOverFifteenMetres() {
        XCTAssertEqual(RaceDuel.fade(30), 0)
        XCTAssertEqual(RaceDuel.fade(-37.5), 0.5, accuracy: 1e-6)
        XCTAssertEqual(RaceDuel.fade(45), 1)
        let home = RaceCamera.carX
        for speedZoom in speedZooms {
            for side in [-1.0, 1] {
                var zoom = RaceDuel.zoom(30 * side, speedZoom: speedZoom, homeX: home)
                var away = abs(RaceDuel.playerX(30 * side, speedZoom: speedZoom, homeX: home) - home)
                for step in 1...150 {
                    let gap = (30 + Double(step) / 10) * side
                    let zoomNow = RaceDuel.zoom(gap, speedZoom: speedZoom, homeX: home)
                    let awayNow = abs(RaceDuel.playerX(gap, speedZoom: speedZoom, homeX: home) - home)
                    XCTAssertTrue(zoomNow >= zoom - 1e-6 && zoomNow <= speedZoom, "zoom at \(gap)")
                    XCTAssertLessThanOrEqual(awayNow, away + 1e-3, "player at \(gap)")
                    zoom = zoomNow
                    away = awayNow
                }
                XCTAssertEqual(zoom, speedZoom)
                XCTAssertEqual(away, 0)
            }
        }
    }

    func testTheZoomStaysBetweenTheFloorAndTheSpeedZoom() {
        for speedZoom in speedZooms {
            for home in homes {
                for gap in gaps() {
                    let zoom = RaceDuel.zoom(gap, speedZoom: speedZoom, homeX: home)
                    XCTAssertTrue(zoom >= RaceDuel.zoomMin && zoom <= speedZoom, "gap \(gap)")
                }
            }
        }
    }

    func testTheFrameChangesWithoutJumpsWhileTheGapChanges() {
        let all = (-5000...5000).map { Double($0) / 100 }
        for speedZoom in speedZooms {
            for home in homes {
                for i in 1..<all.count {
                    let before = RaceDuel.zoom(all[i - 1], speedZoom: speedZoom, homeX: home)
                    let now = RaceDuel.zoom(all[i], speedZoom: speedZoom, homeX: home)
                    XCTAssertLessThan(abs(now - before), 0.02, "zoom at \(all[i])")
                    let step = abs(RaceDuel.playerX(all[i], speedZoom: speedZoom, homeX: home) - RaceDuel.playerX(all[i - 1], speedZoom: speedZoom, homeX: home))
                    XCTAssertLessThan(step, 2, "player at \(all[i]) moved \(step)")
                }
            }
        }
    }

    func testARivalBehindMovesThePlayerRightOnlyAfterTheSpeedFrameIsUsedUp() {
        XCTAssertEqual(RaceDuel.playerX(-0.2, speedZoom: 1, homeX: RaceCamera.carX), RaceCamera.carX)
        XCTAssertEqual(RaceDuel.zoom(-4, speedZoom: 1, homeX: RaceCamera.carX), 1)
        XCTAssertEqual(RaceDuel.playerX(-8, speedZoom: 1, homeX: RaceCamera.carX), viewW / 2, accuracy: 1e-2)
        let far = RaceDuel.playerX(-30, speedZoom: 1, homeX: RaceCamera.carX)
        XCTAssertTrue(far > viewW - RaceDuel.margin && far < viewW, "player at \(far)")
    }

    func testARivalAheadMovesThePlayerLeftOnlyAtTheFloor() {
        for gap in [2.0, 10, 20] {
            XCTAssertEqual(RaceDuel.playerX(gap, speedZoom: 1, homeX: RaceCamera.carX), RaceCamera.carX, accuracy: 1e-2, "gap \(gap)")
        }
        let shifted = RaceDuel.playerX(30, speedZoom: 1, homeX: RaceCamera.carX)
        XCTAssertTrue(shifted < RaceCamera.carX && shifted > RaceCamera.carX - 180, "player at \(shifted)")
    }

    func testAWiderScreenKeepsBothCarsBetweenItsOwnEdges() {
        let wide: CGFloat = 1700
        for gap in gaps() {
            let zoom = RaceDuel.zoom(gap, speedZoom: 1, homeX: RaceCamera.carX, hi: wide)
            let player = RaceDuel.playerX(gap, speedZoom: 1, homeX: RaceCamera.carX, hi: wide)
            let rival = rivalNoseX(gap, zoom, player)
            XCTAssertGreaterThanOrEqual(player - RaceDuel.playerLength * zoom, -1e-2, "gap \(gap)")
            XCTAssertLessThanOrEqual(player, wide + 1e-2, "gap \(gap)")
            XCTAssertGreaterThanOrEqual(rival - RaceDuel.rivalLength * zoom, -1e-2, "gap \(gap)")
            XCTAssertLessThanOrEqual(rival, wide + 1e-2, "gap \(gap)")
        }
        XCTAssertGreaterThan(RaceDuel.zoom(20, speedZoom: 1, homeX: RaceCamera.carX, hi: wide), RaceDuel.zoom(20, speedZoom: 1, homeX: RaceCamera.carX))
    }

    func testANotchedScreenKeepsBothCarsInsideTheSafeArea() {
        let wide: CGFloat = 1700
        let lo: CGFloat = 59
        let hi = wide - 59
        let home = lo + RaceCamera.carX
        for gap in gaps() {
            let zoom = RaceDuel.zoom(gap, speedZoom: 1, homeX: home, lo: lo, hi: hi)
            let player = RaceDuel.playerX(gap, speedZoom: 1, homeX: home, lo: lo, hi: hi)
            let rival = rivalNoseX(gap, zoom, player)
            XCTAssertGreaterThanOrEqual(player - RaceDuel.playerLength * zoom, lo - 1e-2, "gap \(gap)")
            XCTAssertLessThanOrEqual(player, hi + 1e-2, "gap \(gap)")
            XCTAssertGreaterThanOrEqual(rival - RaceDuel.rivalLength * zoom, lo - 1e-2, "gap \(gap)")
            XCTAssertLessThanOrEqual(rival, hi + 1e-2, "gap \(gap)")
        }
    }

    func testTheForwardOnlyCameraKeepsThePlayerOnTheDuelShiftWhileTheRivalFallsBehind() {
        for rivalShare in [0.9, 0.75, 0.5, 0.2] {
            var duel = RaceDuelCamera()
            var camera = 0.0
            var nose = 0.0
            var rivalNose = 0.0
            var speed = 0.0
            var widest: CGFloat = 0
            for frame in 0..<1500 {
                speed = Swift.min(speed + 6 * Double(frameS), 70)
                nose += speed * Double(frameS)
                rivalNose += speed * rivalShare * Double(frameS)
                let speedZoom = RaceCamera.zoom(speed)
                duel.frame(frameS, gapM: rivalNose - nose, speedZoom: speedZoom, homeX: RaceCamera.carX, running: true)
                let zoom = duel.zoom(speedZoom)
                let next = RaceFx.cameraM(before: camera, noseM: nose, leadPx: duel.shiftPx, zoom: zoom)
                XCTAssertGreaterThanOrEqual(next, camera)
                camera = next
                XCTAssertEqual(RaceCamera.screenX(nose - camera, zoom: zoom), RaceCamera.carX + duel.shiftPx, accuracy: 0.05, "share \(rivalShare) frame \(frame)")
                widest = Swift.max(widest, duel.shiftPx)
            }
            XCTAssertGreaterThan(widest, 200, "share \(rivalShare)")
        }
    }

    func testTheShownFrameFollowsSmoothlyAndStandsStillWhenTheRaceIsNotRunning() {
        var camera = RaceDuelCamera()
        let home = RaceCamera.carX
        camera.frame(frameS, gapM: 30, speedZoom: 1, homeX: home, running: true)
        XCTAssertTrue(camera.zoomShare < 1 && camera.zoomShare > 0.95)
        XCTAssertTrue(camera.shiftPx < 0 && camera.shiftPx > -20)
        for _ in 0..<240 { camera.frame(frameS, gapM: 30, speedZoom: 1, homeX: home, running: true) }
        XCTAssertEqual(camera.zoom(1), RaceDuel.zoomMin, accuracy: 1e-3)
        XCTAssertEqual(camera.shiftPx, RaceDuel.playerX(30, speedZoom: 1, homeX: home) - home, accuracy: 0.1)
        let share = camera.zoomShare
        let shift = camera.shiftPx
        for _ in 0..<120 { camera.frame(frameS, gapM: 0, speedZoom: 1, homeX: home, running: false) }
        XCTAssertEqual(camera.zoomShare, share)
        XCTAssertEqual(camera.shiftPx, shift)
        for _ in 0..<240 { camera.frame(frameS, gapM: 60, speedZoom: 1, homeX: home, running: true) }
        XCTAssertEqual(camera.zoomShare, 1, accuracy: 1e-3)
        XCTAssertEqual(camera.shiftPx, 0, accuracy: 0.1)
    }

    func testAFreshDuelCameraAndALevelDuelDoNotTouchTheSpeedZoom() {
        var camera = RaceDuelCamera()
        for speedZoom in speedZooms {
            XCTAssertEqual(camera.zoom(speedZoom), speedZoom)
            camera.frame(frameS, gapM: 0, speedZoom: speedZoom, homeX: RaceCamera.carX, running: true)
            XCTAssertEqual(camera.zoom(speedZoom), speedZoom)
            XCTAssertEqual(camera.shiftPx, 0)
        }
    }

    func testTheArrowPointsToTheSideWhereTheWholeRivalLeftTheFrame() {
        XCTAssertEqual(RaceDuel.arrowSide(tailX: 200, noseX: 400), 0)
        XCTAssertEqual(RaceDuel.arrowSide(tailX: -100, noseX: 5), 0)
        XCTAssertEqual(RaceDuel.arrowSide(tailX: viewW - 5, noseX: viewW + 150), 0)
        XCTAssertEqual(RaceDuel.arrowSide(tailX: -300, noseX: -1), -1)
        XCTAssertEqual(RaceDuel.arrowSide(tailX: viewW + 1, noseX: viewW + 200), 1)
        XCTAssertEqual(RaceDuel.arrowSide(tailX: viewW + 1, noseX: viewW + 200, hi: 1700), 0)
    }

    func testTheRivalSmokesByTheSameRuleWithTheGasAlwaysDown() {
        XCTAssertEqual(RaceDuel.rivalSmoke(started: true, finished: false, gear: 0, shifting: false, speedMs: 3), RaceFx.smokeForce(started: true, throttle: true, gear: 0, shifting: false, speedMs: 3))
        XCTAssertEqual(RaceDuel.rivalSmoke(started: true, finished: false, gear: 0, shifting: false, speedMs: 0), 1)
        XCTAssertEqual(RaceDuel.rivalSmoke(started: false, finished: false, gear: 0, shifting: false, speedMs: 0), 0)
        XCTAssertEqual(RaceDuel.rivalSmoke(started: true, finished: true, gear: 0, shifting: false, speedMs: 0), 0)
        XCTAssertEqual(RaceDuel.rivalSmoke(started: true, finished: false, gear: 1, shifting: false, speedMs: 3), 0)
        XCTAssertEqual(RaceDuel.rivalSmoke(started: true, finished: false, gear: 0, shifting: true, speedMs: 3), 0)
    }

    func testTheRivalTrailStartsAtItsDrivenWheelsAndLeavesTheCameraEffectsAlone() {
        let rival = RaceEffects(drivetrain: .fwd, rearM: 3.2, frontM: 0.7)
        rival.trail(frameS, noseM: 10, smoke: 1)
        rival.trail(frameS, noseM: 10.5, smoke: 1)
        XCTAssertEqual(rival.marks, 1)
        XCTAssertEqual(rival.markFromM[0], 10 - 0.7, accuracy: 1e-9)
        XCTAssertEqual(rival.markToM[0], 10.5 - 0.7, accuracy: 1e-9)
        XCTAssertTrue(rival.puffAlive(0))
        XCTAssertEqual(rival.leadPx, 0)
        XCTAssertEqual(rival.shakePx, 0)
        XCTAssertEqual(rival.lineForce, 0)
        for _ in 0..<120 { rival.trail(frameS, noseM: 10.5, smoke: 0) }
        XCTAssertFalse((0..<RaceFx.puffs).contains { rival.puffAlive($0) })
    }

    func testTheRivalLaneSizesComeFromTheCarScales() {
        XCTAssertEqual(RaceDuel.playerLength, 308, accuracy: 1e-3)
        XCTAssertEqual(RaceDuel.rivalLength, 264, accuracy: 1e-3)
        XCTAssertEqual(RaceWorld.rivalFxScale, RaceWorld.rivalScale / RaceWorld.carScale)
        XCTAssertTrue(RaceWorld.rivalGroundY > RaceWorld.roadTop && RaceWorld.rivalGroundY < RaceWorld.roadTop + RaceWorld.farLaneH)
    }
}
