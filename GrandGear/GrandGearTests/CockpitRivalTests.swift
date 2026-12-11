@testable import GrandGear
import GrandGearSim
import SpriteKit
import XCTest

final class CockpitRivalTests: XCTestCase {
    private static let cars = ["kaze_sx2", "apex_ultra", "zephyr_37", "horizon_gtx", "vanguard_v8"]

    private var assets: URL!
    private var art: CockpitArt!
    private var rears: [String: RearArt] = [:]
    private var road: CockpitRoadArt { art.road }
    private let k = Board.w / 1500

    override func setUpWithError() throws {
        assets = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil))
        art = try CockpitArt(json: try text("race/cockpit.json"))
        for id in CockpitRivalTests.cars { rears[id] = try RearArts.parse(try text("cars/art/rear/\(id).json")) }
    }

    private func text(_ path: String) throws -> String {
        try String(contentsOf: assets.appendingPathComponent(path), encoding: .utf8)
    }

    private func spot(_ gapM: Double) -> RivalSpot {
        CockpitRival.place(road, gapM)
    }

    private func gaps(_ from: Double, _ to: Double, _ step: Double) -> [Double] {
        Array(stride(from: from, through: to + 1e-9, by: step))
    }

    private func hex(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    func testTheCarHasThePrdSizesOnTheScreen() throws {
        let want: [(Double, CGFloat, CGFloat)] = [(5, 177, 128), (10, 66, 48), (20, 30, 21), (40, 14, 10)]
        for (gap, width, height) in want {
            let s = spot(gap)
            XCTAssertEqual(s.width * k, width, accuracy: 1, "width at \(gap) m")
            XCTAssertEqual(s.height * k, height, accuracy: 1, "height at \(gap) m")
        }
    }

    func testTheCarShrinksRisesAndDriftsRightWithoutJumps() throws {
        let far = gaps(5, 150, 0.25).map { spot($0) }
        for i in 1..<far.count {
            XCTAssertTrue(far[i].width < far[i - 1].width)
            XCTAssertTrue(far[i].groundY > far[i - 1].groundY)
            XCTAssertTrue(far[i].centreX > far[i - 1].centreX)
            XCTAssertTrue(far[i].width >= far[i - 1].width * 0.92, "step \(i)")
        }
        let near = gaps(3, 5, 0.01).map { spot($0) }
        for i in 1..<near.count {
            XCTAssertTrue(near[i].width < near[i - 1].width)
            XCTAssertTrue(near[i].width >= near[i - 1].width * 0.985, "near step \(i)")
        }
    }

    func testTheCarKeepsToTheMiddleOfTheLeftLane() throws {
        for gap in gaps(3, 150, 0.25) {
            let s = spot(gap)
            let lane = 2 * road.shift(s.groundY)
            XCTAssertEqual(s.centreX, road.centreX - lane, accuracy: 0.01)
            XCTAssertTrue(s.centreX + s.width / 2 < road.dashX(s.groundY))
            XCTAssertTrue(s.centreX - s.width / 2 > road.centreX - 1.5 * lane)
        }
    }

    func testFarAwayTheCarSitsAtTheVanishingPointBelowTheHorizon() throws {
        let s = spot(150)
        XCTAssertTrue(s.groundY < road.horizonY)
        XCTAssertTrue(hypot((s.centreX - road.centreX) * k, (s.groundY - road.horizonY) * k) < 8)
    }

    func testAtFiveMetresTheWheelsStandOnTheSillAndAtFourTheyAreUnderIt() throws {
        let five = spot(5)
        XCTAssertTrue(five.groundY >= road.sillY(five.centreX) - 2)
        let four = spot(4)
        XCTAssertTrue(four.groundY < road.sillY(four.centreX))
    }

    func testTheCarIsHiddenWhenLevelBehindOrTooSmall() {
        for gap in [2.9, 0, -10] { XCTAssertNil(CockpitRival.spot(road, gap, k), "gap \(gap)") }
        XCTAssertNotNil(CockpitRival.spot(road, 3, k))
        XCTAssertNotNil(CockpitRival.spot(road, 120, k))
        XCTAssertNil(CockpitRival.spot(road, 150, k))
    }

    func testLeftOfTheGlassLimitThereIsOnlyThePillarAndTheDoor() {
        func covered(_ x: CGFloat, _ y: CGFloat) -> Bool {
            art.front.contains { layer in
                let p = layer.polygon
                guard p.count > 2 else { return false }
                var inside = false
                var j = p.count - 1
                for i in p.indices {
                    if (p[i].y > y) != (p[j].y > y), x < (p[j].x - p[i].x) * (y - p[i].y) / (p[j].y - p[i].y) + p[i].x { inside.toggle() }
                    j = i
                }
                return inside
            }
        }
        var y: CGFloat = 720
        while y < 980 {
            XCTAssertTrue(covered(CockpitRival.glassLeft, y), "the pillar leaves glass open left of the limit at y \(y)")
            y += 10
        }
        XCTAssertFalse(covered(CockpitRival.glassLeft + 160, 720), "the limit hides open glass")
    }

    func testTheGapPlateStandsRightOfTheVanishingPointAndClearOfTheCar() throws {
        XCTAssertTrue(CockpitRival.gapPlateLeft >= 656)
        XCTAssertTrue(CockpitRival.gapPlateLeft > road.centreX * k)
        let data = try GameData.load(preferredLanguages: ["ru"])
        let cabin = CabinNode(art: data.cockpit, car: data.car, texts: data.texts, duel: true, visible: Board.w, pixelsPerUnit: 1)
        cabin.showRival(share: 0.5, gap: 12, started: true, texts: data.texts)
        let plate = cabin.gapPlate.calculateAccumulatedFrame()
        let shown = cabin.convert(CGPoint(x: plate.minX, y: plate.minY), from: cabin.info)
        XCTAssertEqual(shown.x, CockpitRival.gapPlateLeft, accuracy: 0.5)
        XCTAssertGreaterThan(shown.x, road.centreX * k)
        let plateTop: CGFloat = 620 - CabinNode.gapPlateLift
        let plateBottom = plateTop - 36
        for gap in gaps(3, 150, 0.25) {
            let s = spot(gap)
            let right = (s.centreX + s.width / 2) * k
            let bottom = s.groundY * k - CockpitRoad.drop
            let top = (s.groundY + s.height) * k - CockpitRoad.drop
            XCTAssertFalse(right > CockpitRival.gapPlateLeft && top > plateBottom && bottom < plateTop, "gap \(gap)")
        }
    }

    func testEveryCarHasItsOwnRearViewWithLitTailLamps() throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: assets.appendingPathComponent("cars/art/rear").path).filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }.sorted()
        XCTAssertEqual(files, CockpitRivalTests.cars.sorted())
        for (id, rear) in rears {
            XCTAssertTrue(rear.layers.contains { $0.ink == "tail" && $0.shown(fine: false) }, "\(id) has no tail lamps at a distance")
            XCTAssertTrue(rear.layers.contains { $0.ink == RearArts.paint && $0.detail == .always }, "\(id) has no paint")
            XCTAssertTrue(rear.layers.filter { $0.shown(fine: true) }.count <= 40, "\(id) draws too much")
            for layer in rear.layers {
                for p in layer.points { XCTAssertTrue(p.x > -0.1 && p.x < 1.1 && p.y > -0.1 && p.y < 1.1, "\(id) leaves its box: \(p)") }
            }
        }
        XCTAssertEqual(Set(rears.values.map { $0.outline.map { "\($0.x),\($0.y)" }.joined(separator: " ") }).count, CockpitRivalTests.cars.count)
        XCTAssertThrowsError(try RearArts.parse(#"{"shapes":[{"c":"chrome","r":[0,0,1,1]}],"outline":[0,0,1,0,1,1]}"#))
        XCTAssertThrowsError(try RearArts.parse(#"{"shapes":[{"c":"paint","q":[0,0,1,1]}],"outline":[0,0,1,0,1,1]}"#))
        XCTAssertThrowsError(try RearArts.parse(#"{"shapes":[{"c":"paint","r":[0,0,1,1]}],"outline":[0,0,1,0]}"#))
    }

    func testAShapeWithAnOddNumberOfCoordinatesIsAnError() throws {
        let text = try self.text("cars/art/rear/kaze_sx2.json")
        guard let range = text.range(of: #""p"\s*:\s*\["#, options: .regularExpression) else { return XCTFail("no p shape") }
        let broken = text.replacingCharacters(in: range, with: text[range] + "1, ")
        XCTAssertThrowsError(try RearArts.parse(broken))
        XCTAssertNoThrow(try RearArts.parse(text))
    }

    func testTheRivalPaintComesFromItsBodyAndIsNotTheTailLampColour() throws {
        let want = ["kaze_sx2": "093b29", "apex_ultra": "ffd2b4", "zephyr_37": "eff3f1", "horizon_gtx": "3d75ee", "vanguard_v8": "2c2f31"]
        for id in CockpitRivalTests.cars {
            let paint = CockpitRival.paint(try CarArt(json: try text("cars/art/\(id).json")))
            XCTAssertEqual(hex(paint), want[id], id)
            XCTAssertNotEqual(hex(paint), hex(Theme.tailLight), id)
            let look = RivalLook(art: try XCTUnwrap(rears[id]), paint: paint)
            XCTAssertEqual(look.inks.count, look.art.layers.count)
        }
    }

    func testTheOutlineThinsOutWithTheCar() {
        XCTAssertEqual(CockpitRival.lineWidth(200, k) * k, CockpitRival.lineMax, accuracy: 0.001)
        XCTAssertEqual(CockpitRival.lineWidth(15 / k, k) * k, 0.5, accuracy: 0.001)
        XCTAssertTrue(CockpitRival.fine(40 / k + 0.01, k))
        XCTAssertFalse(CockpitRival.fine(39 / k, k))
    }

    func testTheOutlineIsBuiltOnceAndOnlyMovesAndScalesWithTheGap() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let look = RivalLook(art: try XCTUnwrap(data.rears["apex_ultra"]), paint: Theme.accent)
        let node = CockpitRivalNode(look: look, road: road, k: k, width: 1500)
        node.update(gapM: 5)
        let path = node.outline.path
        for gapM in [5.0, 12.0, 40.0] {
            node.update(gapM: gapM)
            XCTAssertTrue(node.outline.path === path)
            let s = spot(gapM)
            let left = s.centreX - s.width / 2
            for p in look.art.outline {
                let shown = node.convert(CGPoint(x: p.x * CockpitRivalNode.outlineUnit, y: p.y * CockpitRival.aspect * CockpitRivalNode.outlineUnit), from: node.outline)
                XCTAssertEqual(shown.x, left + p.x * s.width, accuracy: 1e-3)
                XCTAssertEqual(shown.y, s.groundY + p.y * s.height, accuracy: 1e-3)
            }
            XCTAssertEqual(node.outline.lineWidth * node.outline.xScale, CockpitRival.lineWidth(s.width, k), accuracy: 1e-6)
        }
    }

    func testTheRivalShowsAheadInTheCabinAndHidesWhenLevel() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let look = RivalLook(art: try XCTUnwrap(data.rears["apex_ultra"]), paint: Theme.accent)
        let node = CockpitRivalNode(look: look, road: road, k: k, width: 1500)
        node.update(gapM: 0)
        XCTAssertTrue(node.isHidden)
        node.update(gapM: 10)
        XCTAssertFalse(node.isHidden)
        let near = node.calculateAccumulatedFrame()
        node.update(gapM: 40)
        XCTAssertTrue(node.calculateAccumulatedFrame().width < near.width)
        node.update(gapM: 200)
        XCTAssertTrue(node.isHidden)
        XCTAssertEqual(Set(data.rears.keys), Set(GameData.carIds))
    }

    func testEveryRivalDrawsBehindTheGlassNearMidAndFar() throws {
        let data = try GameData.load(preferredLanguages: ["ru"])
        let view = SKView(frame: CGRect(x: 0, y: 0, width: Board.w, height: Board.h))
        for id in CockpitRivalTests.cars {
            let paint = CockpitRival.paint(try CarArt(json: try text("cars/art/\(id).json")))
            let look = RivalLook(art: try XCTUnwrap(data.rears[id]), paint: paint)
            for gapM in [5.0, 12.0, 40.0] {
                let scene = SKScene(size: CGSize(width: Board.w, height: Board.h))
                scene.backgroundColor = Theme.bg
                let cabin = CabinNode(art: data.cockpit, car: data.car, texts: data.texts, duel: true, visible: Board.w, pixelsPerUnit: 2, rival: look)
                scene.addChild(cabin)
                cabin.update(rpm: 5000, speedMs: 30, gear: 2, shifting: false, lampsShown: 0, progress: 0.3, started: true, pathM: 80, framePathM: 0.5, rivalGapM: gapM)
                let texture = try XCTUnwrap(view.texture(from: scene), "\(id) \(gapM)")
                let shot = XCTAttachment(image: UIImage(cgImage: texture.cgImage()))
                shot.name = "rival-\(id)-\(Int(gapM))m"
                shot.lifetime = .keepAlways
                add(shot)
            }
        }
    }
}
