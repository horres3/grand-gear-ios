import GrandGearSim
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
    static let riskBand = stateRisk.withAlphaComponent(0.28)
    static let shiftLamps = [accent, stateEdge, stateRisk]
    static let sand = UIColor(hex: "D8C48A")
    static let smoke = UIColor(hex: "AEBBB4")
    static let tierCommon = UIColor(hex: "9AA5A0")
    static let tierRare = UIColor(hex: "3F7BFF")
    static let tierEpic = UIColor(hex: "B36BFF")
    static let mentorSkin = UIColor(hex: "D9A888")
    static let mentorSkinShade = UIColor(hex: "C99878")
    static let mentorMouth = UIColor(hex: "8D5E44")
    static let mentorOveralls = UIColor(hex: "34405E")
    static let mentorBeard = smoke
    static let mentorCap = track

    static func tier(_ tier: PartTier) -> UIColor {
        switch tier {
        case .common: return tierCommon
        case .rare: return tierRare
        case .epic: return tierEpic
        }
    }

    static func box(_ kind: BoxKind) -> UIColor {
        switch kind {
        case .bronze: return accent2
        case .silver: return smoke
        case .gold: return sand
        }
    }

    static func flash(_ zone: FlashZone) -> UIColor {
        switch zone {
        case .red: return stateRisk
        case .grey: return tierCommon
        case .blue: return tierRare
        case .purple: return tierEpic
        }
    }

    static func zone(_ zone: MergeZone) -> UIColor {
        switch zone {
        case .miss: return track
        case .green: return accent
        case .blue: return tierRare
        case .purple: return tierEpic
        }
    }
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
