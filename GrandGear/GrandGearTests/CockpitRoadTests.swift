@testable import GrandGear
import GrandGearSim
import SpriteKit
import XCTest

final class CockpitRoadTests: XCTestCase {
    private static let tolerance: CGFloat = 2
    private static let kmh100 = 100.0 / 3.6

    private var text: String!
    private var art: CockpitArt!
    private var back: [[String: JsonValue]]!
    private var road: CockpitRoadArt { art.road }
    private let k = Board.w / 1500

    override func setUpWithError() throws {
        let assets = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil))
        text = try String(contentsOf: assets.appendingPathComponent("race/cockpit.json"), encoding: .utf8)
        art = try CockpitArt(json: text)
        back = try XCTUnwrap(Json.parse(text).object?["back"]?.array).compactMap(\.object)
    }

    private func points(_ layer: [String: JsonValue]) -> [CGFloat] {
        ((layer["p"] ?? layer["l"])?.array ?? []).compactMap(\.number).map { CGFloat($0) }
    }

    private func xs(_ layer: [String: JsonValue]) -> [CGFloat] { points(layer).enumerated().filter { $0.offset % 2 == 0 }.map(\.element) }

    private func ys(_ layer: [String: JsonValue]) -> [CGFloat] { points(layer).enumerated().filter { $0.offset % 2 == 1 }.map(\.element) }

    private func near(_ label: String, _ drawn: CGFloat, _ shown: CGFloat) {
        XCTAssertEqual(drawn, shown, accuracy: CockpitRoadTests.tolerance, label)
    }

    func testTheDrawingMarksSixDashesTwelveLampsAndTheSill() {
        XCTAssertEqual(back.filter { CockpitRoad.mark($0) == CockpitRoad.dash }.count, 6)
        XCTAssertEqual(back.filter { CockpitRoad.mark($0) == CockpitRoad.lamp }.count, 48)
        XCTAssertEqual(back.filter { CockpitRoad.mark($0) == CockpitRoad.sill }.count, 1)
        XCTAssertEqual(road.dashSlots, 6)
        XCTAssertEqual(road.lampSlots, 6)
    }

    func testTheBakedPictureLeavesTheMovingLayersOutAndTheCoverStartsRightAfterThem() throws {
        XCTAssertEqual(art.cluster.back.count, back.count - 54)
        let lastMoving = try XCTUnwrap(back.lastIndex(where: CockpitRoad.moves))
        XCTAssertEqual(art.front.count, back.count - lastMoving - 1)
        XCTAssertTrue(art.front.count > 1000)
    }

    func testAtRestTheSixDashesStandWhereTheDrawingHasThem() {
        let dashes = back.filter { CockpitRoad.mark($0) == CockpitRoad.dash }
        for i in dashes.indices {
            let slot = CGFloat(i)
            let middle = (ys(dashes[i]).max()! + ys(dashes[i]).min()!) / 2
            near("dash \(i) left", xs(dashes[i]).min()! - road.shift(middle), road.dashX(middle) - road.dashHalf.at(slot))
            near("dash \(i) right", xs(dashes[i]).max()! - road.shift(middle), road.dashX(middle) + road.dashHalf.at(slot))
            XCTAssertTrue(road.dashX(ys(dashes[i]).max()!) < road.centreX, "dash \(i) is left of the car")
            near("dash \(i) top", ys(dashes[i]).max()!, road.horizonY - road.dashTop.at(slot))
            near("dash \(i) bottom", ys(dashes[i]).min()!, road.horizonY - road.dashBottom.at(slot))
        }
    }

    func testAtRestTheTwelveLampsStandWhereTheDrawingHasThem() {
        let layers = back.filter { CockpitRoad.mark($0) == CockpitRoad.lamp }
        let lamps = stride(from: 0, to: layers.count, by: 4).map { Array(layers[$0..<$0 + 4]) }
        XCTAssertEqual(lamps.count, 12)
        for n in lamps.indices {
            let slot = CGFloat(n / 2)
            let pole = points(lamps[n][0])
            let arm = points(lamps[n][1])
            let side: CGFloat = pole[0] < road.centreX ? -1 : 1
            let x = road.lampX(slot, side)
            let top = road.horizonY + road.lampRise.at(slot)
            let moved = road.shift(pole[1])
            near("lamp \(n) pole x", pole[0] - moved, x)
            near("lamp \(n) foot", pole[1], road.horizonY - road.lampFoot.at(slot))
            near("lamp \(n) top", pole[3], top)
            near("lamp \(n) arm x", arm[2] - moved, x - side * road.armReach.at(slot))
            near("lamp \(n) arm y", arm[3], top + road.armRise.at(slot))
            let headNear = x - side * road.headGap.at(slot)
            let headFar = headNear - side * road.headLength.at(slot)
            near("lamp \(n) head left", xs(lamps[n][2]).min()! - moved, Swift.min(headNear, headFar))
            near("lamp \(n) head right", xs(lamps[n][2]).max()! - moved, Swift.max(headNear, headFar))
            near("lamp \(n) head top", ys(lamps[n][2]).max()!, top + road.armRise.at(slot))
            near("lamp \(n) head bottom", ys(lamps[n][2]).min()!, top + road.armRise.at(slot) - road.headHeight.at(slot))
            near("lamp \(n) foot left", xs(lamps[n][3]).min()! - moved, x - road.footHalf.at(slot))
            near("lamp \(n) foot right", xs(lamps[n][3]).max()! - moved, x + road.footHalf.at(slot))
            near("lamp \(n) foot bottom", ys(lamps[n][3]).min()!, road.horizonY - road.lampFoot.at(slot) - road.footHeight.at(slot))
        }
    }

    func testAtAHundredADashComesEveryFourteenHundredthsAndReachesThePanelInHalfToOneSecond() {
        let every = CockpitRoad.dashStepM / CockpitRoadTests.kmh100
        XCTAssertEqual(every, 0.144, accuracy: 0.001)
        var slot: CGFloat = 0
        while (road.horizonY - road.dashTop.at(slot)) > road.sillY(road.dashX(road.horizonY - road.dashTop.at(slot))) { slot += 0.001 }
        let seconds = Double(slot) * every
        XCTAssertTrue((0.5...1.0).contains(seconds), "a dash takes \(seconds) s from the horizon to the panel")
        XCTAssertTrue(slot < CGFloat(road.dashSlots))
    }

    func testEveryDashAndLampOnlyComesCloserAsTheCarGoes() {
        var slot: CGFloat = 0
        while slot < CGFloat(road.dashSlots) {
            let next = slot + 0.01
            XCTAssertTrue(road.dashTop.at(next) > road.dashTop.at(slot), "dash top at \(slot)")
            XCTAssertTrue(road.dashBottom.at(next) > road.dashBottom.at(slot), "dash bottom at \(slot)")
            XCTAssertTrue(road.dashHalf.at(next) > road.dashHalf.at(slot), "dash width at \(slot)")
            XCTAssertTrue(road.dashBottom.at(slot) > road.dashTop.at(slot), "dash turned over at \(slot)")
            XCTAssertTrue(road.lampSide.at(next) > road.lampSide.at(slot), "lamp side at \(slot)")
            XCTAssertTrue(road.lampFoot.at(next) > road.lampFoot.at(slot), "lamp foot at \(slot)")
            slot = next
        }
    }

    func testTheSlotAfterTheLastOneIsHiddenAndNothingLeavesTheBand() {
        let gone = CGFloat(road.dashSlots)
        let goneTop = road.horizonY - road.dashTop.at(gone)
        XCTAssertTrue(goneTop < road.sillY(road.dashX(goneTop)))
        let lampGone = CGFloat(road.lampSlots + CockpitRoad.lampSlotsPast)
        XCTAssertTrue(road.lampX(lampGone, -1) < 0, "the leaving left lamp is at \(road.lampX(lampGone, -1))")
        XCTAssertTrue(road.lampX(lampGone, 1) > 1500, "the leaving right lamp is at \(road.lampX(lampGone, 1))")
        var slot: CGFloat = 0
        while slot <= lampGone {
            XCTAssertTrue(road.horizonY + road.lampRise.at(slot) + road.armRise.at(slot) <= road.bandTop, "lamp top at \(slot)")
            slot += 0.01
        }
        XCTAssertTrue(road.bandBottom <= road.sillY(0) && road.bandBottom <= road.sillY(1500))
        for x in stride(from: 0, through: 1500, by: 10) { XCTAssertTrue((road.bandBottom...road.horizonY).contains(road.sillY(CGFloat(x)))) }
    }

    func testTheCarDrivesInTheMiddleOfTheRightLane() throws {
        let edges = back.filter { CockpitRoad.mark($0) == CockpitRoad.ground && $0["l"] != nil }
        XCTAssertEqual(edges.count, 2)
        XCTAssertEqual(back.filter { CockpitRoad.mark($0) == CockpitRoad.ground }.count, 33)
        let rightEdge = points(road.sheared(try XCTUnwrap(edges.max { xs($0).max()! < xs($1).max()! })))
        let low = rightEdge[1] < rightEdge[3] ? 0 : 2
        let y = rightEdge[low + 1]
        XCTAssertEqual(y, road.horizonY - road.laneDepth)
        XCTAssertEqual(road.shift(y), 262, accuracy: 1e-3)
        XCTAssertEqual(road.shift(road.horizonY), 0)
        XCTAssertEqual(road.centreX - road.dashX(y), rightEdge[low] - road.centreX, accuracy: 6)
        var slot: CGFloat = 0
        while slot < CGFloat(road.lampSlots) {
            XCTAssertTrue(road.lampX(slot, 1) - road.centreX < road.centreX - road.lampX(slot, -1), "the right lamp is nearer at \(slot)")
            XCTAssertTrue(road.lampX(slot + 0.01, 1) > road.lampX(slot, 1), "the right lamp turned back at \(slot)")
            XCTAssertTrue(road.lampX(slot + 0.01, -1) < road.lampX(slot, -1), "the left lamp turned back at \(slot)")
            slot += 0.01
        }
    }

    func testWithoutTheLaneShiftTheRoadIsTheDrawing() throws {
        let centred = try CockpitRoad.build(centreX: road.centreX, horizonY: road.horizonY, lane: 0, back: back)
        let ground = try XCTUnwrap(back.first { CockpitRoad.mark($0) == CockpitRoad.ground })
        XCTAssertEqual(points(centred.sheared(ground)), points(ground))
        XCTAssertEqual(centred.dashX(700), road.centreX)
        XCTAssertEqual(centred.lampX(2, 1), road.centreX + centred.lampSide.at(2))
        let moved = points(road.sheared(ground))
        for i in stride(from: 0, to: moved.count, by: 2) { XCTAssertEqual(moved[i], points(ground)[i] - road.shift(moved[i + 1]), accuracy: 1e-3) }
    }

    func testBrokenRoadLayersAreAnErrorAndNotACrash() throws {
        func without(_ mark: String, _ change: ([String: JsonValue]) -> [String: JsonValue]) -> [[String: JsonValue]] {
            back.map { CockpitRoad.mark($0) == mark ? change($0) : $0 }
        }
        let build = { (layers: [[String: JsonValue]]) in try CockpitRoad.build(centreX: self.road.centreX, horizonY: self.road.horizonY, lane: self.road.lane, back: layers) }
        XCTAssertThrowsError(try build(without(CockpitRoad.dash) { var l = $0; l["p"] = .array([]); return l }))
        XCTAssertThrowsError(try build(without(CockpitRoad.lamp) { var l = $0; l["l"] = .array([.number(700)]); l["p"] = .array([.number(1)]); return l }))
        XCTAssertThrowsError(try build(without(CockpitRoad.sill) { var l = $0; l["p"] = .array([.number(0), .number(0), .number(5), .number(0)]); return l }))
        XCTAssertThrowsError(try build(without(CockpitRoad.ground) { var l = $0; l["p"] = .array([.string("x")]); l["l"] = .array([]); return l }))
        XCTAssertThrowsError(try build(back.filter { CockpitRoad.mark($0) != CockpitRoad.sill }))
        XCTAssertNoThrow(try build(back))
    }

    func testThePhaseStartsAtTheDrawingAndWrapsEveryStep() {
        XCTAssertEqual(CockpitRoad.phase(0, CockpitRoad.dashStepM), 0)
        XCTAssertEqual(CockpitRoad.phase(2, CockpitRoad.dashStepM), 0.5, accuracy: 1e-6)
        XCTAssertEqual(CockpitRoad.phase(24, CockpitRoad.dashStepM), 0, accuracy: 1e-6)
        XCTAssertEqual(CockpitRoad.phase(1605, CockpitRoad.lampStepM), 0.625, accuracy: 1e-4)
        XCTAssertEqual(CockpitRoad.phase(1605, CockpitRoad.glintStepM), 0.2, accuracy: 1e-4)
        var path = 0.0
        while path < 1610 {
            let phase = CockpitRoad.phase(path, CockpitRoad.lampStepM)
            XCTAssertTrue(phase >= 0 && phase < 1)
            path += 0.37
        }
    }

    func testTheDashStepIsTheSideViewLanePeriodAndNeverLooksLikeGoingBackwards() {
        XCTAssertEqual(CockpitRoad.dashStepM, 4)
        let fastestMs = 400.0 / 3.6
        XCTAssertTrue(fastestMs / 60 < CockpitRoad.dashStepM / 2)
        XCTAssertTrue(fastestMs / 60 < CockpitRoad.lampStepM / 2)
        XCTAssertTrue(CockpitRoad.glintStepM / (320.0 / 3.6) > 0.25)
    }

    func testTheDashSmearGrowsWithThePathPerFrameAndStopsAtHalfAStep() {
        XCTAssertEqual(CockpitRoad.smear(0, CockpitRoad.dashStepM), 0)
        XCTAssertEqual(CockpitRoad.smearInk(0), 1)
        XCTAssertEqual(CockpitRoad.smear(1, CockpitRoad.dashStepM), 0.25, accuracy: 1e-6)
        XCTAssertEqual(CockpitRoad.smear(5, CockpitRoad.dashStepM), CockpitRoad.smearMax)
        XCTAssertEqual(CockpitRoad.smearInk(CockpitRoad.smearMax), CockpitRoad.smearInkMin, accuracy: 1e-6)
        XCTAssertTrue(CockpitRoad.smearInk(0.25) < 1 && CockpitRoad.smearInk(0.25) > CockpitRoad.smearInkMin)
        for i in 0..<road.dashSlots {
            let slot = CGFloat(i) + 0.3
            XCTAssertTrue(road.dashTop.at(slot - CockpitRoad.smearMax) < road.dashTop.at(slot))
        }
    }

    func testTheDropOpensTheRoadUnderTheInfoPlateAndKeepsTheSkyAtTheTop() {
        let frame = CabinFrame(visible: Board.w, art: art.cluster.size)
        XCTAssertEqual(frame.k, k)
        XCTAssertEqual(frame.bottom, -CockpitRoad.drop)
        XCTAssertEqual(Board.h - (road.horizonY * k - CockpitRoad.drop), 122, accuracy: 4)
        XCTAssertTrue(1000 * k - CockpitRoad.drop >= Board.h)
        XCTAssertTrue(road.sillY(road.centreX) * k - CockpitRoad.drop > 420)
    }

    func testTheKnobStaysInTheFrameInEveryGear() {
        let knob = art.knob.flatMap { $0.polygon.isEmpty ? $0.line : $0.polygon }
        let left = knob.map(\.x).min()!
        let right = knob.map(\.x).max()!
        let bottom = knob.map(\.y).min()!
        for slot in 0..<GearLever.slots {
            let dx = CGFloat(GearLever.column(slot)) * art.knobReach
            let dy = CGFloat(GearLever.row(slot)) * art.knobLift
            XCTAssertTrue((bottom + dy) * k - CockpitRoad.drop >= 0, "slot \(slot) bottom")
            XCTAssertTrue((left + dx) * k >= 0 && (right + dx) * k <= Board.w, "slot \(slot) sides")
        }
    }

    func testTheGlintIsNeverBrighterThanEightPercentAndRestsOffTheScreen() {
        for column in 0..<CockpitRoad.glintColumns {
            XCTAssertEqual(CockpitRoad.glintInk(0, column), 0)
            for speed in [5, 15, 40, 110] as [CGFloat] { XCTAssertTrue((0...CockpitRoad.glintMax).contains(CockpitRoad.glintInk(speed, column))) }
            XCTAssertEqual(CockpitRoad.glintInk(30, column), CockpitRoad.glintInk(30, CockpitRoad.glintColumns - 1 - column), accuracy: 1e-6)
        }
        var alpha: CGFloat = 0
        Theme.lampGlint.getRed(nil, green: nil, blue: nil, alpha: &alpha)
        XCTAssertEqual(alpha, CockpitRoad.glintMax, accuracy: 1e-6)
        XCTAssertTrue(CockpitRoad.glintX(0) + CockpitRoad.glintW / 2 <= 0)
        XCTAssertTrue(CockpitRoad.glintX(1) - CockpitRoad.glintW / 2 >= Board.w)
        XCTAssertTrue(CockpitRoad.glintX(0.6) > CockpitRoad.glintX(0.4))
    }

    func testTheRoadMovesWithThePathAndDrawsUnderTheDialsAndOverTheBakedPicture() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let node = CockpitRoadNode(art: art, k: k, pixelsPerUnit: 1) { _ in }
        node.update(pathM: 0, framePathM: 0, speedMs: 0)
        let atRest = node.calculateAccumulatedFrame()
        node.update(pathM: 2, framePathM: 0.3, speedMs: 30)
        XCTAssertNotEqual(node.calculateAccumulatedFrame(), atRest)
        let cabin = CabinNode(art: data.cockpit, car: data.car, texts: data.texts, duel: false, visible: 1560, pixelsPerUnit: 1)
        cabin.update(rpm: 3000, speedMs: 30, gear: 1, shifting: false, lampsShown: 0, progress: 0.2, started: true, pathM: 120, framePathM: 0.5)
        XCTAssertEqual(cabin.info.zPosition, 20)
        let frame = CabinFrame(visible: 1560, art: data.cockpit.cluster.size)
        XCTAssertEqual(cabin.pillars.map(\.frame), [CGRect(x: 0, y: 0, width: frame.left, height: Board.h), CGRect(x: frame.left + Board.w, y: 0, width: frame.left, height: Board.h)])
    }
}
