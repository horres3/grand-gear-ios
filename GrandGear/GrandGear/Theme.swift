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
    static let farWindowLit = Palette.nightWindowLit
    static let shiftLamps = [accent, stateEdge, stateRisk]
    static let tagPaint = [accent2, tierEpic, tierRare, accent, stateEdge]
    static let sand = Palette.sand
    static let smoke = Palette.smoke
    static let tierCommon = Palette.tierCommon
    static let tierRare = Palette.tierRare
    static let tierEpic = Palette.tierEpic
    static let skin = [Palette.skin1, Palette.skin2, Palette.skin3, Palette.skin4]
    static let mentorSkin = Palette.mentorSkin
    static let mentorSkinShade = Palette.mentorSkinShade
    static let mentorMouth = skin[1]
    static let mentorOveralls = Palette.mentorOveralls
    static let mentorBeard = Palette.mentorBeard
    static let mentorCap = Palette.mentorCap

    static let night = HubScene(
        skyTop: bg, skyBottom: sky3, far: shade1, farWindow: shade2, farWindowLit: Palette.nightWindowLit,
        road: track, walk: shade2, curb: panel, mark: muted, wall: panel, wallShade: shade1, trim: shade2,
        opening: bg, shutter: track, glass: accent2, lamp: accent2, cloud: Palette.nightCloud,
        cloth: [Palette.nightCloth1, Palette.nightCloth2, Palette.nightCloth3, Palette.nightCloth4, Palette.nightCloth5, Palette.nightCloth6],
        lightsOn: true
    )
    static let day = HubScene(
        skyTop: Palette.daySkyTop, skyBottom: Palette.daySkyBottom, far: Palette.dayFar,
        farWindow: Palette.dayFarWindow, farWindowLit: Palette.dayFarWindow,
        road: Palette.dayRoad, walk: Palette.dayWalk, curb: Palette.dayCurb, mark: Palette.dayMark,
        wall: Palette.dayWall, wallShade: Palette.dayWallShade, trim: Palette.dayTrim,
        opening: Palette.dayOpening, shutter: Palette.dayShutter, glass: Palette.dayGlass,
        lamp: Palette.dayLamp, cloud: Palette.dayCloud,
        cloth: [Palette.dayCloth1, Palette.dayCloth2, Palette.dayCloth3, Palette.dayCloth4, Palette.dayCloth5, Palette.dayCloth6],
        lightsOn: false
    )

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

struct HubScene {
    let skyTop: UIColor
    let skyBottom: UIColor
    let far: UIColor
    let farWindow: UIColor
    let farWindowLit: UIColor
    let road: UIColor
    let walk: UIColor
    let curb: UIColor
    let mark: UIColor
    let wall: UIColor
    let wallShade: UIColor
    let trim: UIColor
    let opening: UIColor
    let shutter: UIColor
    let glass: UIColor
    let lamp: UIColor
    let cloud: UIColor
    let cloth: [UIColor]
    let lightsOn: Bool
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
