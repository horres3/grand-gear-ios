@testable import GrandGear
import UIKit
import XCTest

final class ThemePaletteTests: XCTestCase {
    private func rgba(_ color: UIColor) -> [CGFloat] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b, a]
    }

    func testEveryThemeColourFromTheSharedPaletteKeepsItsValue() {
        let expected: [(String, UIColor, UIColor)] = [
            ("bg", Theme.bg, UIColor(hex: "070B09")),
            ("dim", Theme.dim, UIColor(hex: "070B09").withAlphaComponent(0.72)),
            ("panel", Theme.panel, UIColor(hex: "0F1612")),
            ("track", Theme.track, UIColor(hex: "1D2A23")),
            ("text", Theme.text, UIColor(hex: "E6F4EC")),
            ("muted", Theme.muted, UIColor(hex: "8DA698")),
            ("accent", Theme.accent, UIColor(hex: "5CF0A6")),
            ("accent2", Theme.accent2, UIColor(hex: "FF9A3C")),
            ("sky2", Theme.sky2, UIColor(hex: "0D1712")),
            ("sky3", Theme.sky3, UIColor(hex: "121E18")),
            ("shade1", Theme.shade1, UIColor(hex: "16231C")),
            ("shade2", Theme.shade2, UIColor(hex: "2A3D33")),
            ("stateEdge", Theme.stateEdge, UIColor(hex: "FFD23F")),
            ("stateRisk", Theme.stateRisk, UIColor(hex: "FF5A3C")),
            ("riskBand", Theme.riskBand, UIColor(hex: "FF5A3C").withAlphaComponent(0.28)),
            ("sand", Theme.sand, UIColor(hex: "D8C48A")),
            ("smoke", Theme.smoke, UIColor(hex: "AEBBB4")),
            ("tierCommon", Theme.tierCommon, UIColor(hex: "9AA5A0")),
            ("tierRare", Theme.tierRare, UIColor(hex: "3F7BFF")),
            ("tierEpic", Theme.tierEpic, UIColor(hex: "B36BFF")),
            ("mentorSkinShade", Theme.mentorSkinShade, UIColor(hex: "C99878")),
            ("mentorOveralls", Theme.mentorOveralls, UIColor(hex: "34405E")),
            ("mentorBeard", Theme.mentorBeard, UIColor(hex: "AEBBB4")),
            ("mentorCap", Theme.mentorCap, UIColor(hex: "1D2A23")),
        ]
        XCTAssertEqual(expected.count, 24)
        for (name, actual, old) in expected {
            XCTAssertEqual(rgba(actual), rgba(old), name)
        }
    }

    func testTheUiMetricsMatchTheFontSizesOfTheScreens() {
        XCTAssertEqual(UiMetrics.fontSmall, FontSize.small)
        XCTAssertEqual(UiMetrics.fontUi, FontSize.ui)
        XCTAssertEqual(UiMetrics.fontTitle, FontSize.title)
    }
}
