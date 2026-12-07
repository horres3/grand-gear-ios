import SwiftUI
import UIKit

enum Theme {
    static let bg = UIColor(hex: "070B09")
    static let dim = bg.withAlphaComponent(0.72)
    static let panel = UIColor(hex: "0F1612")
    static let track = UIColor(hex: "1D2A23")
    static let text = UIColor(hex: "E6F4EC")
    static let muted = UIColor(hex: "8DA698")
    static let accent = UIColor(hex: "5CF0A6")
    static let accent2 = UIColor(hex: "FF9A3C")
    static let sky2 = UIColor(hex: "0D1712")
    static let sky3 = UIColor(hex: "121E18")
    static let shade1 = UIColor(hex: "16231C")
    static let shade2 = UIColor(hex: "2A3D33")
    static let stateEdge = UIColor(hex: "FFD23F")
    static let stateRisk = UIColor(hex: "FF5A3C")
    static let shiftLamps = [accent, stateEdge, stateRisk]
}

enum FontName {
    static let regular = "Play-Regular"
    static let bold = "Play-Bold"
}

enum FontSize {
    static let small: CGFloat = 26
    static let ui: CGFloat = 34
    static let title: CGFloat = 54
    static let roadMark: CGFloat = 21
}

extension UIColor {
    convenience init(hex: String) {
        let value = UInt64(hex, radix: 16) ?? 0
        let wide = hex.count == 8
        let rgb = wide ? value >> 8 : value
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: wide ? CGFloat(value & 0xFF) / 255 : 1
        )
    }

    var color: Color { Color(uiColor: self) }
}
