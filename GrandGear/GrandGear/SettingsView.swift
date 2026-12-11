import SwiftUI

enum Preferences {
    static let soundKey = "sound"
    static var vibration = true

    static var sound: Bool {
        get { UserDefaults.standard.object(forKey: soundKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: soundKey) }
    }

    static var version: String { "v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") }
}

extension Sketch {
    func gear(_ cx: CGFloat, _ cy: CGFloat, _ outer: CGFloat, _ body: Color, _ hole: Color) {
        let teeth = 14
        let root = outer * 0.84
        let step = 2 * CGFloat.pi / CGFloat(teeth)
        circle(cx, cy, root + 1, body)
        for i in 0..<teeth {
            let a = CGFloat(i) * step
            let w1 = step * 0.30
            let w2 = step * 0.19
            polygon(
                [
                    (cx + cos(a - w1) * root, cy + sin(a - w1) * root), (cx + cos(a - w2) * outer, cy + sin(a - w2) * outer),
                    (cx + cos(a + w2) * outer, cy + sin(a + w2) * outer), (cx + cos(a + w1) * root, cy + sin(a + w1) * root),
                ],
                body
            )
        }
        circle(cx, cy, outer * 0.6, hole)
    }
}

struct GearKey: View {
    let k: CGFloat
    let label: String
    let action: () -> Void

    var body: some View {
        ZStack {
            Capsule().fill(Theme.shade2.color)
            Capsule().fill(Theme.track.color).padding(3 * k)
            Drawing(side: HelpKey.side) { s in s.gear(0, 0, 18, Theme.accent.color, Theme.track.color) }
        }
        .pressable(id: "settings", label: label, action: action)
    }
}

private enum Rows {
    static let cardX: CGFloat = 140
    static let cardW: CGFloat = 1000
    static let cardH: CGFloat = 64
    static let step: CGFloat = 70
    static let firstY: CGFloat = 560
    static let segW: CGFloat = 260
    static let segH: CGFloat = 46
    static let segRight = cardX + cardW - 24
    static let miniW: CGFloat = 96
    static let miniH: CGFloat = 28
    static let miniShift: CGFloat = 15
    static let toastNs: UInt64 = 1_200_000_000

    static func y(_ row: Int) -> CGFloat { firstY - CGFloat(row) * step }
}

struct SettingsView: View {
    static let rows = ["theme", "units", "language", "account", "infobook", "vibration", "sound", "reports"]

    @Environment(\.openInfobook) private var openInfobook
    let texts: Texts
    let back: () -> Void
    @State private var theme = 0
    @State private var units = 0
    @State private var language: Int
    @State private var vibration = Preferences.vibration ? 0 : 1
    @State private var sound = Preferences.sound ? 0 : 1
    @State private var toast = false
    @State private var toasted = 0

    init(texts: Texts, back: @escaping () -> Void) {
        self.texts = texts
        self.back = back
        _language = State(initialValue: texts.language == "ru" ? 0 : 1)
    }

    private func soon() {
        toasted += 1
        let mine = toasted
        toast = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: Rows.toastNs)
            if toasted == mine { toast = false }
        }
    }

    @ViewBuilder
    private func segmented(
        _ keys: [String], row: Int, selected: Int?, id: String, compact: Bool = false, shift: CGFloat = 0, label: String = "", k: CGFloat,
        pick: @escaping (Int) -> Void
    ) -> some View {
        let w = compact ? Rows.miniW : Rows.segW
        let h = compact ? Rows.miniH : Rows.segH
        let x = Rows.segRight - w * CGFloat(keys.count)
        let y = Rows.y(row) + (Rows.cardH - h) / 2 + shift
        let inset: CGFloat = compact ? 3 : 4
        let size = compact ? FontSize.small : FontSize.ui
        RoundedRectangle(cornerRadius: h * 0.39 * k).fill(Theme.track.color).at(x, y, w * CGFloat(keys.count), h, k: k)
        if let selected {
            RoundedRectangle(cornerRadius: (h - 2 * inset) * 0.39 * k).fill(Theme.accent.color)
                .at(x + CGFloat(selected) * w + inset, y + inset, w - 2 * inset, h - 2 * inset, k: k)
        }
        if !label.isEmpty {
            boardText(label, x - 10 - 300, y + (h + FontSize.small * 0.7) / 2, 300, .trailing, Theme.muted, id: "\(id)Label", k: k)
        }
        ForEach(keys.indices, id: \.self) { i in
            let on = selected == i
            let option = texts.get(keys[i])
            gameText(option, size == FontSize.small ? FontName.regular : FontName.bold, size, on ? Theme.bg : selected == nil ? Theme.muted : Theme.text, k: k)
                .pressable(id: "\(id)\(i)", label: option, selected: on) {
                    if selected == nil { soon() } else { pick(i) }
                }
                .at(x + CGFloat(i) * w, y, w, h, k: k)
        }
    }

    @ViewBuilder
    private func board(_ k: CGFloat) -> some View {
        let title = texts.get("grand_gear_settings_title")
        let titleW = Measure.width(title, FontName.bold, FontSize.title)
        let open = texts.get("grand_gear_settings_infobook_open")
        let openW = Measure.width(open, FontName.bold, FontSize.ui) + 44
        let onOff = ["grand_gear_settings_option_reports_on", "grand_gear_settings_option_reports_off"]
        boardKey(texts.get("grand_gear_common_button_back"), 30, 636, 200, 60, size: FontSize.small, id: "settingsBack", k: k, action: back)
        Drawing(side: 60) { s in s.gear(0, 0, 24, Theme.accent.color, Theme.bg.color) }
            .at(Board.w / 2 - titleW / 2 - 36 - 30, 664 - 30, 60, 60, k: k)
        boardText(title, 0, 690, Board.w, .center, Theme.text, size: FontSize.title, id: "settingsTitle", k: k)
        ForEach(SettingsView.rows.indices, id: \.self) { i in
            let y = Rows.y(i)
            let name = SettingsView.rows[i]
            RoundedRectangle(cornerRadius: 20 * k).fill(Theme.panel.color).at(Rows.cardX, y, Rows.cardW, Rows.cardH, k: k)
            Theme.accent.color.at(Rows.cardX, y + 20, 6, Rows.cardH - 40, k: k)
            boardText(texts.get("grand_gear_settings_row_\(name)_title"), Rows.cardX + 34, y + Rows.cardH - 8, 460, .leading, Theme.text, size: FontSize.ui, id: "settingsRow\(i)", k: k)
            boardText(texts.get("grand_gear_settings_row_\(name)_subtitle"), Rows.cardX + 34, y + 27, 560, .leading, Theme.muted, id: "settingsNote\(i)", k: k)
        }
        segmented(["grand_gear_settings_option_theme_dark", "grand_gear_settings_option_theme_light"], row: 0, selected: theme, id: "settingsTheme", k: k) { theme = $0 }
        segmented(["grand_gear_settings_option_units_metric", "grand_gear_settings_option_units_imperial"], row: 1, selected: units, id: "settingsUnits", k: k) { units = $0 }
        segmented(["grand_gear_settings_option_language_ru", "grand_gear_settings_option_language_en"], row: 2, selected: language, id: "settingsLanguage", k: k) { language = $0 }
        let accountY = Rows.y(3) + (Rows.cardH - Rows.segH) / 2
        boardKey(texts.get("grand_gear_settings_account_google"), Rows.segRight - Rows.segW * 2, accountY, Rows.segW - 8, Rows.segH, id: "settingsGoogle", k: k, action: soon)
        boardKey(texts.get("grand_gear_settings_account_facebook"), Rows.segRight - Rows.segW + 8, accountY, Rows.segW - 8, Rows.segH, id: "settingsFacebook", k: k, action: soon)
        ZStack {
            RoundedRectangle(cornerRadius: Rows.segH * 0.39 * k).fill(Theme.accent.color)
                .frame(width: openW * k, height: Rows.segH * k)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 24 * k)
            gameText(open, FontName.bold, FontSize.ui, Theme.bg, k: k)
                .frame(width: openW * k)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 24 * k)
        }
        .contentShape(Rectangle())
        .pressable(id: "settingsInfobook", label: open) { openInfobook(.start) }
        .at(Rows.cardX, Rows.y(4), Rows.cardW, Rows.cardH, k: k)
        segmented(["grand_gear_settings_option_vibration_on", "grand_gear_settings_option_vibration_off"], row: 5, selected: vibration, id: "settingsVibration", k: k) {
            vibration = $0
            Preferences.vibration = $0 == 0
        }
        segmented(["grand_gear_settings_option_sound_on", "grand_gear_settings_option_sound_off"], row: 6, selected: sound, id: "settingsSound", k: k) {
            sound = $0
            Preferences.sound = $0 == 0
            if Preferences.sound { Sounds.shared.resume() }
        }
        segmented(onOff, row: 7, selected: nil, id: "settingsCrashes", compact: true, shift: Rows.miniShift, label: texts.get("grand_gear_settings_reports_crashes"), k: k) { _ in }
        segmented(onOff, row: 7, selected: nil, id: "settingsTaps", compact: true, shift: -Rows.miniShift, label: texts.get("grand_gear_settings_reports_taps"), k: k) { _ in }
        boardText(texts.get("grand_gear_settings_footer_note"), 0, 52, Board.w, .center, Theme.muted, id: "settingsFooter", k: k)
        boardText(Preferences.version, Board.w - 330, 52, 300, .trailing, Theme.muted, id: "settingsVersion", k: k)
        if toast {
            RoundedRectangle(cornerRadius: 16 * k).fill(Theme.shade2.color).at(Board.w / 2 - 110, 8, 220, 52, k: k)
            boardText(texts.get("grand_gear_common_soon"), Board.w / 2 - 110, 8 + (52 + FontSize.ui * 0.7) / 2, 220, .center, Theme.accent2, size: FontSize.ui, id: "settingsSoon", k: k)
        }
    }

    var body: some View {
        BoardScreen(covered: false, content: board, cover: { _ in EmptyView() })
    }
}
