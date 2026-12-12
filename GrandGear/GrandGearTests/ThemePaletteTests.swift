@testable import GrandGear
import SwiftUI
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
            ("mentorSkin", Theme.mentorSkin, UIColor(hex: "D9A888")),
            ("mentorMouth", Theme.mentorMouth, UIColor(hex: "8D5E44")),
            ("farWindowLit", Theme.farWindowLit, UIColor(hex: "FF9A3C").withAlphaComponent(140.0 / 255.0)),
        ]
        XCTAssertEqual(expected.count, 27)
        for (name, actual, old) in expected {
            XCTAssertEqual(rgba(actual), rgba(old), name)
        }
    }

    func testTheStreetScenesAndTonesKeepTheValuesOfAndroid() {
        XCTAssertEqual(Theme.skin.map(rgba), ["D9A888", "8D5E44", "EAC3A2", "6B4532"].map { rgba(UIColor(hex: $0)) })
        let day = Theme.day
        let dayValues: [(String, UIColor, String)] = [
            ("skyTop", day.skyTop, "78B9EE"), ("skyBottom", day.skyBottom, "D5EBFA"), ("far", day.far, "A7BAC6"), ("farWindow", day.farWindow, "8EA3B1"),
            ("farWindowLit", day.farWindowLit, "8EA3B1"), ("road", day.road, "5B676D"), ("walk", day.walk, "98A4A6"), ("curb", day.curb, "C7D0CD"),
            ("mark", day.mark, "EEF2F0"), ("wall", day.wall, "D9E0DC"), ("wallShade", day.wallShade, "C6CFCA"), ("trim", day.trim, "8F9E98"),
            ("opening", day.opening, "36423F"), ("shutter", day.shutter, "B4BFBA"), ("glass", day.glass, "BFD8E8"), ("lamp", day.lamp, "C9D1CF"),
            ("cloud", day.cloud, "F4F8FA"),
        ]
        for (name, actual, hex) in dayValues { XCTAssertEqual(rgba(actual), rgba(UIColor(hex: hex)), name) }
        XCTAssertEqual(day.cloth.map(rgba), ["3F7BFF", "D24D3C", "2F8A5C", "E0A43A", "5A5A6A", "F1F1EE"].map { rgba(UIColor(hex: $0)) })
        XCTAssertFalse(day.lightsOn)
        let night = Theme.night
        let nightValues: [(String, UIColor, UIColor)] = [
            ("skyTop", night.skyTop, Theme.bg), ("skyBottom", night.skyBottom, Theme.sky3), ("far", night.far, Theme.shade1), ("farWindow", night.farWindow, Theme.shade2),
            ("farWindowLit", night.farWindowLit, UIColor(hex: "FF9A3C8C")), ("road", night.road, Theme.track), ("walk", night.walk, Theme.shade2), ("curb", night.curb, Theme.panel),
            ("mark", night.mark, Theme.muted), ("wall", night.wall, Theme.panel), ("wallShade", night.wallShade, Theme.shade1), ("trim", night.trim, Theme.shade2),
            ("opening", night.opening, Theme.bg), ("shutter", night.shutter, Theme.track), ("glass", night.glass, Theme.accent2), ("lamp", night.lamp, Theme.accent2),
            ("cloud", night.cloud, UIColor(hex: "17251E")),
        ]
        for (name, actual, old) in nightValues { XCTAssertEqual(rgba(actual), rgba(old), name) }
        XCTAssertEqual(night.cloth.map(rgba), ["2A3D33", "34405E", "5A3434", "55665C", "6B5D3A", "3A3A3A"].map { rgba(UIColor(hex: $0)) })
        XCTAssertTrue(night.lightsOn)
    }

    @MainActor
    func testRayIsDrawnWithHisSkinAndMouthFromThePalette() throws {
        let view = Drawing(side: 200) { $0.rayBust(-100, -100, 200) }.frame(width: 200, height: 200)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.uiImage)
        let shot = XCTAttachment(image: image)
        shot.name = "ray-bust"
        shot.lifetime = .keepAlways
        add(shot)
        let cg = try XCTUnwrap(image.cgImage)
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = try XCTUnwrap(CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        func has(_ hex: String) -> Bool {
            let rgb = rgba(UIColor(hex: hex)).prefix(3).map { Int(($0 * 255).rounded()) }
            for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i + 3] == 255 {
                let r = abs(Int(bytes[i]) - rgb[0])
                let g = abs(Int(bytes[i + 1]) - rgb[1])
                let b = abs(Int(bytes[i + 2]) - rgb[2])
                if r <= 2 && g <= 2 && b <= 2 { return true }
            }
            return false
        }
        XCTAssertTrue(has("D9A888"), "skin")
        XCTAssertTrue(has("8D5E44"), "mouth")
    }

    func testTheUiMetricsMatchTheFontSizesOfTheScreens() {
        XCTAssertEqual(UiMetrics.fontSmall, FontSize.small)
        XCTAssertEqual(UiMetrics.fontUi, FontSize.ui)
        XCTAssertEqual(UiMetrics.fontTitle, FontSize.title)
    }
}
