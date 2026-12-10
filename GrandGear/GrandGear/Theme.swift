import GrandGearSim
import SwiftUI
import UIKit

enum Theme {
    static let bg = Palette.bg
    static let dim = Palette.dim
    static let panel = Palette.panel
    static let track = Palette.track
    static let text = Palette.text
    static let muted = Palette.muted
    static let accent = Palette.accent
    static let accent2 = Palette.accent2
    static let sky2 = Palette.sky2
    static let sky3 = Palette.sky3
    static let shade1 = Palette.shade1
    static let shade2 = Palette.shade2
    static let stateEdge = Palette.stateEdge
    static let stateRisk = Palette.stateRisk
    static let riskBand = Palette.riskBand
    static let star = Palette.star
    static let lampSpot = Palette.lampSpot
    static let lampGlow = Palette.lampGlow
    static let lampGlint = Palette.lampGlint
    static let tireSmoke = Palette.tireSmoke
    static let tireMark = Palette.tireMark
    static let tireMarkFar = Palette.tireMarkFar
    static let speedLine = Palette.speedLine
    static let lampLight = Palette.lampLight
    static let tailLight = Palette.tailLight
    static let farWindowLit = accent2.withAlphaComponent(140.0 / 255.0)
    static let shiftLamps = [accent, stateEdge, stateRisk]
    static let sand = Palette.sand
    static let smoke = Palette.smoke
    static let tierCommon = Palette.tierCommon
    static let tierRare = Palette.tierRare
    static let tierEpic = Palette.tierEpic
    static let mentorSkin = UIColor(hex: "D9A888")
    static let mentorSkinShade = Palette.mentorSkinShade
    static let mentorMouth = UIColor(hex: "8D5E44")
    static let mentorOveralls = Palette.mentorOveralls
    static let mentorBeard = Palette.mentorBeard
    static let mentorCap = Palette.mentorCap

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
