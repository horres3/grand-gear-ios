import Foundation
import GrandGearSim

enum AnalyticsValue: Equatable {
    case number(Int64)
    case text(String)
}

typealias AnalyticsParams = [(key: String, value: AnalyticsValue)]

protocol GameAnalytics: AnyObject {
    func setEnabled(_ enabled: Bool)
    func event(_ name: String, _ params: AnalyticsParams)
}

final class NoAnalytics: GameAnalytics {
    func setEnabled(_ enabled: Bool) {}
    func event(_ name: String, _ params: AnalyticsParams) {}
}

enum AnalyticsConsent: String, CaseIterable {
    case unasked = ""
    case granted = "yes"
    case denied = "no"

    static func parse(_ text: String) -> AnalyticsConsent { AnalyticsConsent(rawValue: text) ?? .unasked }
}

final class Tracker {
    private let sink: GameAnalytics
    private(set) var consent = AnalyticsConsent.unasked

    init(_ sink: GameAnalytics) {
        self.sink = sink
    }

    func restore(_ saved: AnalyticsConsent) {
        consent = saved
        sink.setEnabled(saved == .granted)
    }

    func answer(_ granted: Bool) {
        restore(granted ? .granted : .denied)
    }

    var on: Bool { consent == .granted }

    func track(_ name: String, _ params: AnalyticsParams) {
        if on { sink.event(name, params) }
    }
}

enum MiniGame: String {
    case flash
    case gearbox
    case balance
}

enum EngineAction: String {
    case order
    case cancel
    case install
    case refine
    case swap
}

enum AnalyticsEvents {
    static let screenView = "screen_view"
    static let screenNameKey = "screen_name"
    static let screenClass = "screen_class"
    static let uiTap = "ui_tap"
    static let screen = "screen"
    static let cellKey = "cell"
    static let hit = "hit"
    static let streetCell = "street_cell"
    static let minigamePress = "minigame_press"
    static let minigameEnd = "minigame_end"
    static let game = "game"
    static let zone = "zone"
    static let outcome = "outcome"
    static let tier = "tier"
    static let car = "car"
    static let presses = "presses"
    static let left = "left"
    static let out = "out"
    static let cloudRestore = "cloud_restore"
    static let cloudConflict = "cloud_conflict"
    static let choice = "choice"
    static let choiceCloud = "cloud"
    static let choiceLocal = "local"
    static let campaignRaceEvent = "campaign_race"
    static let race = "race"
    static let result = "result"
    static let resultFirstWin = "first_win"
    static let resultRepeatWin = "repeat_win"
    static let resultLoss = "loss"
    static let gearbox = "gearbox"
    static let gearboxAuto = "auto"
    static let gearboxManual = "manual"
    static let gapKey = "gap"
    static let gapUnderTenth = "lt_01"
    static let gapUnderThreeTenths = "lt_03"
    static let gapUnderSecond = "lt_10"
    static let gapSecondOrMore = "ge_10"
    static let engineWorkEvent = "engine_work"
    static let action = "action"
    static let work = "work"
    static let strip = "strip"
    static let stripManual = "manual"
    static let stripAuto = "auto"
    static let cellSize: Double = 80
    static let columns = 16
    static let rows = 9

    static func cell(x: Double, top: Double) -> String {
        guard x >= 0, x < cellSize * Double(columns), top >= 0, top < cellSize * Double(rows) else { return out }
        return String(format: "x%02dy%02d", Int(x / cellSize), Int(top / cellSize))
    }

    static func name(_ zone: FlashZone) -> String { ["red", "grey", "blue", "purple"][zone.rawValue] }
    static func name(_ outcome: FlashOutcome) -> String { [left, "burned", "nothing", "blue", "purple"][outcome.rawValue] }
    static func name(_ outcome: FitOutcome) -> String { ["red", "grey", "blue", "purple"][outcome.rawValue] }
    static func name(_ tier: PartTier) -> String { ["common", "rare", "epic"][tier.rawValue] }

    static func tap(screen: String, cell: String, hit: Bool, streetCell: String? = nil) -> AnalyticsParams {
        var params: AnalyticsParams = [(self.screen, .text(screen)), (cellKey, .text(cell)), (self.hit, .number(hit ? 1 : 0))]
        if let streetCell { params.append((self.streetCell, .text(streetCell))) }
        return params
    }

    static func screenView(_ screen: String) -> AnalyticsParams {
        [(screenNameKey, .text(screen)), (screenClass, .text(screen))]
    }

    static func cloudChoice(keepCloud: Bool) -> AnalyticsParams {
        [(choice, .text(keepCloud ? choiceCloud : choiceLocal))]
    }

    static func raceResult(_ outcome: CampaignOutcome) -> String {
        guard let win = outcome.win else { return resultLoss }
        return win.firstWin ? resultFirstWin : resultRepeatWin
    }

    static func gap(_ marginS: Double) -> String {
        guard abs(marginS) < 100 else { return gapSecondOrMore }
        let hundredths = Int(floor(abs(marginS) * 100 + 0.5))
        if hundredths < 10 { return gapUnderTenth }
        if hundredths < 30 { return gapUnderThreeTenths }
        if hundredths < 100 { return gapUnderSecond }
        return gapSecondOrMore
    }

    static func campaignRace(_ raceId: String, outcome: CampaignOutcome, car: String, automatic: Bool, marginS: Double) -> AnalyticsParams {
        [
            (race, .text(raceId)),
            (result, .text(raceResult(outcome))),
            (self.car, .text(car)),
            (gearbox, .text(automatic ? gearboxAuto : gearboxManual)),
            (gapKey, .text(gap(marginS))),
        ]
    }

    static func press(_ game: MiniGame, zone: FlashZone, tier: PartTier, car: String) -> AnalyticsParams {
        [(self.game, .text(game.rawValue)), (self.zone, .text(name(zone))), (self.tier, .text(name(tier))), (self.car, .text(car))]
    }

    static func end(_ game: MiniGame, outcome: FlashOutcome, tier: PartTier, car: String, presses: Int) -> AnalyticsParams {
        end(game, outcome: name(outcome), tier: tier, car: car, presses: presses)
    }

    static func fitEnd(_ outcome: FitOutcome?, tier: PartTier, car: String, presses: Int) -> AnalyticsParams {
        end(.balance, outcome: outcome.map(name) ?? left, tier: tier, car: car, presses: presses)
    }

    private static func end(_ game: MiniGame, outcome: String, tier: PartTier, car: String, presses: Int) -> AnalyticsParams {
        [
            (self.game, .text(game.rawValue)),
            (self.outcome, .text(outcome)),
            (self.tier, .text(name(tier))),
            (self.car, .text(car)),
            (self.presses, .number(Int64(presses))),
        ]
    }

    static func engineWork(_ action: EngineAction, order: WorkOrder, autoStrip: Bool?) -> AnalyticsParams {
        var params: AnalyticsParams = [
            (self.action, .text(action.rawValue)), (work, .text(order.workId)), (car, .text(order.carId)), (tier, .text(name(order.tier))),
        ]
        if let autoStrip { params.append((strip, .text(autoStrip ? stripAuto : stripManual))) }
        return params
    }
}

enum EngineEvents {
    static func ordered(_ order: WorkOrder) -> AnalyticsParams? {
        order.kind == .swap ? nil : AnalyticsEvents.engineWork(.order, order: order, autoStrip: nil)
    }

    static func cancelled(_ order: WorkOrder) -> AnalyticsParams? {
        order.kind == .swap ? nil : AnalyticsEvents.engineWork(.cancel, order: order, autoStrip: nil)
    }

    static func fitted(_ order: WorkOrder, autoStrip: Bool) -> AnalyticsParams {
        AnalyticsEvents.engineWork(order.kind == .refine ? .refine : .install, order: order, autoStrip: autoStrip)
    }

    static func swapped(_ order: WorkOrder) -> AnalyticsParams {
        AnalyticsEvents.engineWork(.swap, order: order, autoStrip: nil)
    }
}

final class MiniGameTracker {
    private let game: MiniGame
    private let tier: PartTier
    private let car: String
    private let track: (String, AnalyticsParams) -> Void
    private(set) var presses = 0
    private var ended = false

    init(_ game: MiniGame, tier: PartTier, car: String, track: @escaping (String, AnalyticsParams) -> Void) {
        self.game = game
        self.tier = tier
        self.car = car
        self.track = track
    }

    func pressed(_ zone: FlashZone?) {
        guard let zone, !ended else { return }
        presses += 1
        track(AnalyticsEvents.minigamePress, AnalyticsEvents.press(game, zone: zone, tier: tier, car: car))
    }

    func ended(_ outcome: FlashOutcome) {
        guard !ended else { return }
        ended = true
        track(AnalyticsEvents.minigameEnd, AnalyticsEvents.end(game, outcome: outcome, tier: tier, car: car, presses: presses))
    }

    func fitted(_ outcome: FitOutcome?) {
        guard !ended else { return }
        ended = true
        track(AnalyticsEvents.minigameEnd, AnalyticsEvents.fitEnd(outcome, tier: tier, car: car, presses: presses))
    }
}
