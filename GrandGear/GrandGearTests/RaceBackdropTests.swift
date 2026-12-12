@testable import GrandGear
import GrandGearSim
import XCTest

final class RaceBackdropTests: XCTestCase {
    private let reachM = 200.0 / 70.0

    func testALampStandsInFrameAheadOfTheNoseBeforeTheStartAndEveryTwentyFiveMetres() {
        let range = RaceBackdrop.firstLamp(RaceCamera.leftM(0, zoom: 1))...RaceBackdrop.lastLamp(RaceCamera.rightM(0, zoom: 1))
        XCTAssertTrue(range.contains(0))
        XCTAssertGreaterThan(RaceBackdrop.lampM(0), 1)
        for i in -2...70 { XCTAssertEqual(RaceBackdrop.lampM(i + 1) - RaceBackdrop.lampM(i), 25, accuracy: 1e-9) }
    }

    func testLampRangeHoldsExactlyTheLampsWhoseLightReachesTheFrame() {
        for zoom: CGFloat in [1, 0.85, 0.7] {
            var carM = -3.0
            while carM <= Sim.mileM + 30 {
                let leftM = RaceCamera.leftM(carM, zoom: zoom)
                let rightM = RaceCamera.rightM(carM, zoom: zoom)
                let first = RaceBackdrop.firstLamp(leftM)
                let last = RaceBackdrop.lastLamp(rightM)
                for i in -3...70 {
                    let at = RaceBackdrop.lampM(i)
                    XCTAssertEqual(at + reachM > leftM && at - reachM < rightM, i >= first && i <= last, "lamp \(i) at \(carM)")
                }
                carM += 0.37
            }
        }
    }

    func testFarLayersMoveSlowerAndShrinkLessThanTheRoad() {
        XCTAssertEqual(RaceBackdrop.farPath(101) - RaceBackdrop.farPath(100), 70 * 0.06, accuracy: 1e-6)
        XCTAssertEqual(RaceBackdrop.wallPath(101) - RaceBackdrop.wallPath(100), 70 * 0.4, accuracy: 1e-6)
        XCTAssertEqual(RaceBackdrop.wallZoom(0.7), 0.82, accuracy: 1e-5)
        XCTAssertEqual(RaceBackdrop.farZoom(0.7), 0.925, accuracy: 1e-5)
        XCTAssertEqual(RaceBackdrop.wallZoom(1), 1)
    }

    func testALayerKeepsThePointUnderTheNoseAndCoversTheFrame() {
        for noseX: CGFloat in [360, 420] {
            for layerZoom: CGFloat in [1, 0.925, 0.82] {
                let path = 4321.5
                let left = RaceBackdrop.layerLeft(path, layerZoom, noseX: noseX)
                XCTAssertEqual(left + Double(noseX / layerZoom), path + Double(noseX), accuracy: 1e-3)
                XCTAssertEqual(left + Double(RaceBackdrop.layerSpan(layerZoom, visible: 1560)), path + Double(noseX + (1560 - noseX) / layerZoom), accuracy: 1e-3)
            }
        }
    }

    func testWallPostRangeHoldsExactlyThePostsInFrame() {
        for wallZoom: CGFloat in [1, 0.9, 0.82] {
            let span = RaceBackdrop.layerSpan(wallZoom)
            var carM = 0.0
            while carM <= Sim.mileM {
                let left = RaceBackdrop.layerLeft(RaceBackdrop.wallPath(carM), wallZoom)
                let first = RaceBackdrop.firstPost(left)
                let last = RaceBackdrop.lastPost(left, span)
                for i in -3...140 {
                    let at = Double(i) * RaceBackdrop.wallPostStep
                    XCTAssertEqual(at + RaceBackdrop.wallPostW > left && at < left + Double(span), i >= first && i <= last)
                }
                carM += 0.9
            }
        }
    }

    func testLampLightIsNoBrighterThanEightPercent() {
        var a: CGFloat = 0
        Theme.lampSpot.getRed(nil, green: nil, blue: nil, alpha: &a)
        XCTAssertEqual(a, 0.07, accuracy: 1e-6)
        Theme.lampGlow.getRed(nil, green: nil, blue: nil, alpha: &a)
        XCTAssertLessThanOrEqual(a, 0.08)
    }
}

final class FarHousesTests: XCTestCase {
    func testEveryHouseOfAMileIsDrawnBeforeTheStart() {
        let visible: CGFloat = 2400
        var shown = Set<Int>()
        for carM in stride(from: 0.0, through: 1609.344, by: 0.5) {
            for zoom: CGFloat in [RaceDuel.zoomMin, 0.7, 1] {
                for noseX: CGFloat in [RaceCamera.carX, RaceCamera.carX + 59, RaceCamera.carX + 400, visible] {
                    let farZoom = RaceBackdrop.farZoom(zoom)
                    let shift = CGFloat(RaceBackdrop.layerLeft(RaceBackdrop.farPath(carM), farZoom, noseX: noseX))
                    shown.formUnion(FarHouses.first(shift)...FarHouses.last(shift, RaceBackdrop.layerSpan(farZoom, visible: visible)))
                }
            }
        }
        let start = Date()
        FarHouses.warm(distanceM: 1609.344, visible: visible)
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.005)
        let ready = expectation(for: NSPredicate { _, _ in shown.allSatisfy { FarHouses.cache[$0] != nil } }, evaluatedWith: nil)
        wait(for: [ready], timeout: 5)
    }

    func testHousesKeepTheSizesAndWindowsOfTheAndroidStreet() {
        XCTAssertEqual(FarHouses.height(0), 195.4, accuracy: 1e-3)
        XCTAssertEqual(FarHouses.height(1), 247.2, accuracy: 1e-3)
        XCTAssertEqual(FarHouses.height(-1), 322.8, accuracy: 1e-3)
        XCTAssertEqual(FarHouses.width(0), 100)
        XCTAssertEqual(FarHouses.width(1), 121)
        XCTAssertEqual(FarHouses.width(-1), 111)
        XCTAssertTrue(FarHouses.lit(0, 0, 0))
        XCTAssertTrue(FarHouses.lit(4, 1, 1))
        XCTAssertFalse(FarHouses.lit(-1, 1, 2))
        XCTAssertFalse(FarHouses.lit(1, 0, 0))
        for k in -300...300 {
            XCTAssertTrue((3...8).contains(FarHouses.rows(FarHouses.height(k))))
            XCTAssertTrue((3...4).contains(FarHouses.columns(FarHouses.width(k))))
        }
    }

    func testWindowsStayInsideTheHouseAndOneInNineIsLit() {
        for k in -300...300 {
            let h = FarHouses.height(k)
            let w = FarHouses.width(k)
            XCTAssertLessThan(30 + CGFloat(FarHouses.rows(h) - 1) * 36 + 16, h)
            XCTAssertLessThan(12 + CGFloat(FarHouses.columns(w) - 1) * 28 + 12, w)
        }
        var lit = 0
        var all = 0
        for k in -40...40 {
            for r in 0..<FarHouses.rows(FarHouses.height(k)) {
                for c in 0..<FarHouses.columns(FarHouses.width(k)) {
                    all += 1
                    if FarHouses.lit(k, r, c) { lit += 1 }
                }
            }
        }
        XCTAssertEqual(Double(lit) / Double(all), 1.0 / 9.0, accuracy: 0.02)
        XCTAssertFalse(FarHouses.lit(2, 0, 1))
    }

    func testAHouseStandsAtItsIndexMinusTheShift() {
        XCTAssertEqual(FarHouses.left(3, 0), 390)
        XCTAssertEqual(FarHouses.left(3, 250), 140)
        XCTAssertEqual(FarHouses.left(0, 250), -250)
    }

    func testHousesCoverTheFrameAtBothEdges() {
        for span: CGFloat in [1280, 1560, 2400] {
            var shift: CGFloat = -500
            while shift < 8000 {
                XCTAssertLessThanOrEqual(CGFloat(FarHouses.first(shift) + 1) * FarHouses.step - shift, 0)
                XCTAssertGreaterThanOrEqual(CGFloat(FarHouses.last(shift, span)) * FarHouses.step - shift, span)
                shift += 37
            }
        }
    }
}
