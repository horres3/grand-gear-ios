@testable import GrandGear
import SwiftUI
import XCTest

final class SettingsTests: XCTestCase {
    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: Preferences.soundKey)
        Preferences.vibration = true
    }

    func testSoundIsOnUntilTurnedOffAndTheChoiceIsKept() {
        UserDefaults.standard.removeObject(forKey: Preferences.soundKey)
        XCTAssertTrue(Preferences.sound)
        Preferences.sound = false
        XCTAssertFalse(UserDefaults.standard.bool(forKey: Preferences.soundKey))
        XCTAssertFalse(Preferences.sound)
        Preferences.sound = true
        XCTAssertTrue(Preferences.sound)
    }

    func testTheVersionComesFromTheBundle() throws {
        let bundle = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        XCTAssertNotNil(Preferences.version.range(of: #"^v\d+\.\d+(\.\d+)?$"#, options: .regularExpression), Preferences.version)
        XCTAssertTrue(Preferences.version.hasSuffix(bundle))
    }

    func testEveryRowHasATitleAndANoteInBothLanguages() throws {
        for language in ["ru", "en"] {
            let texts = try GameData.load(preferredLanguages: [language]).texts
            for row in SettingsView.rows {
                XCTAssertNotEqual(texts.get("grand_gear_settings_row_\(row)_title"), "grand_gear_settings_row_\(row)_title")
                XCTAssertNotEqual(texts.get("grand_gear_settings_row_\(row)_subtitle"), "grand_gear_settings_row_\(row)_subtitle")
            }
        }
    }

    @MainActor
    func testSettingsAndSplashDrawInBothLanguages() throws {
        for language in ["ru", "en"] {
            let texts = try GameData.load(preferredLanguages: [language]).texts
            let views: [(String, AnyView)] = [
                ("settings", AnyView(SettingsView(texts: texts) {})),
                ("splash-half", AnyView(BoardScreen(covered: false, content: { k in SplashView.board(texts, progress: 0.5, k: k) }, cover: { _ in EmptyView() }))),
            ]
            for (name, view) in views {
                let renderer = ImageRenderer(content: view.frame(width: Board.w, height: Board.h))
                renderer.scale = 2
                let shot = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
                shot.name = "\(language)-\(name)"
                shot.lifetime = .keepAlways
                add(shot)
            }
        }
    }
}
