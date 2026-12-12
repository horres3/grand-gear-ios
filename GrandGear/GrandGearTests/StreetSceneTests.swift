@testable import GrandGear
import GrandGearSim
import SpriteKit
import XCTest

final class StreetSceneTests: XCTestCase {
    private func scene(_ data: GameData, light: Bool = false, size: CGSize = CGSize(width: 1280, height: 720), camX: CGFloat = 0) throws -> StreetScene {
        let state = HubState(UserDefaults(suiteName: "street-\(UUID().uuidString)")!)
        state.camX = camX
        let street = try StreetScene(data: data, wallet: TestWorld().wallet(data), state: state, size: size, pixelsPerUnit: 2, lightTheme: light)
        return street
    }

    private func shot(_ street: StreetScene, _ name: String) throws {
        let view = SKView(frame: CGRect(origin: .zero, size: street.size))
        view.presentScene(street)
        street.update(0)
        street.update(1.0 / 60)
        let texture = try XCTUnwrap(view.texture(from: street))
        let attachment = XCTAttachment(image: UIImage(cgImage: texture.cgImage()))
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTheStreetDrawsLikeTheAndroidScreenshotsAtNightAndByDay() throws {
        for language in ["en", "ru"] {
            let data = try GameData.load(preferredLanguages: [language])
            for light in [false, true] {
                for (camX, place) in [(CGFloat(100), "garage"), (1840, "track")] {
                    let street = try scene(data, light: light, camX: camX)
                    street.state.clock = 85
                    try shot(street, "\(language)-street-\(place)-\(light ? "day" : "night")")
                }
            }
        }
    }

    func testAPlaqueTapOpensItsBuildingAndAnEmptyStreetTapDoesNothing() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let street = try scene(data)
        var opened: [HubSpot] = []
        street.open = { opened.append($0) }
        let garage = try XCTUnwrap(street.plaques.first { $0.spot == .garage })
        street.tap(CGPoint(x: garage.cx, y: garage.plaqueY + 10))
        street.tap(CGPoint(x: garage.cx, y: StreetScene.ground + 50))
        street.tap(CGPoint(x: 1000, y: 100))
        XCTAssertEqual(opened, [.garage, .garage])
        street.tapsBlocked = { true }
        street.tap(CGPoint(x: garage.cx, y: garage.plaqueY + 10))
        XCTAssertEqual(opened, [.garage, .garage])
    }

    func testTheGearShrinksAwayAtTheSettingsBuildingAndOpensSettings() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let street = try scene(data)
        var opened: [HubSpot] = []
        street.open = { opened.append($0) }
        street.advance(1.0 / 60)
        XCTAssertEqual(street.settingsButton, 1)
        let gear = street.settingsButtonRect()
        street.tap(CGPoint(x: gear.midX - street.state.camX, y: gear.midY))
        XCTAssertEqual(opened, [.settings])
        street.scroll(to: street.maxCam)
        street.advance(1.0 / 60)
        XCTAssertEqual(street.settingsButton, 0, accuracy: 1e-6)
        let settings = try XCTUnwrap(street.plaques.first { $0.spot == .settings })
        street.tap(CGPoint(x: settings.cx - street.state.camX, y: settings.plaqueY + 10))
        XCTAssertEqual(opened, [.settings, .settings])
        street.scroll(to: street.maxCam - 700)
        street.advance(1.0 / 60)
        XCTAssertEqual(street.settingsButton, 1, accuracy: 1e-6)
    }

    func testTheStreetCarTurnsAroundWhenTheStreetScrollsTheOtherWay() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let street = try scene(data, camX: 1000)
        street.advance(1.0 / 60)
        XCTAssertEqual(street.state.faceTarget, 1)
        for _ in 0..<10 {
            street.scroll(to: street.state.camX - 20)
            street.advance(1.0 / 60)
        }
        XCTAssertEqual(street.state.faceTarget, -1)
        for _ in 0..<120 { street.advance(1.0 / 60) }
        XCTAssertEqual(street.state.turn, -1)
    }

    func testTheStreetStateSurvivesARelaunchUnderTheAndroidKeys() throws {
        let store = try XCTUnwrap(UserDefaults(suiteName: "street-keys-\(UUID().uuidString)"))
        let state = HubState(store)
        state.camX = 812.5
        state.turn = -0.25
        state.faceTarget = -1
        state.wheelAngle = -137
        state.save(store)
        XCTAssertEqual(store.double(forKey: "hubCamX"), 812.5)
        let back = HubState(store)
        XCTAssertEqual(back.camX, 812.5)
        XCTAssertEqual(back.turn, -0.25)
        XCTAssertEqual(back.faceTarget, -1)
        XCTAssertEqual(back.wheelAngle, -137)
        store.set(Double.nan, forKey: "hubCamX")
        store.set(7.0, forKey: "hubTurn")
        XCTAssertEqual(HubState(store).camX, 0)
        XCTAssertEqual(HubState(store).turn, 1)
    }
}
