import Foundation
import GrandGearSim
import UIKit

final class CampaignRivals {
    let arts: [CarArt]
    private let races: [CampaignRace]
    private let factory: [String: CarConfig]
    private let tune: TuneConfig
    private let suspension: SuspensionConfig
    private let works: EngineWorksConfig
    private var opponents: [Int: CarConfig] = [:]
    private var times: [Int: Double] = [:]

    init(races: [CampaignRace], cars: [String: CarEntry], look: CampaignLook, tune: TuneConfig, suspension: SuspensionConfig, works: EngineWorksConfig) throws {
        self.races = races
        self.works = works
        self.tune = tune
        self.suspension = suspension
        factory = cars.mapValues(\.config)
        arts = try races.map { race in
            guard let entry = cars[race.carId] else { throw SimError("campaign: unknown car \(race.carId)") }
            return CampaignLooks.repaint(entry.art, look.sources[race.carId], look.paints[race.paint])
        }
    }

    func opponent(_ race: Int) throws -> CarConfig {
        if let car = opponents[race] { return car }
        let car = try ShareBuild.opponent(races[race], cars: factory, tune: tune, suspension: suspension, works: works)
        opponents[race] = car
        return car
    }

    func time(_ race: Int) throws -> Double {
        if let time = times[race] { return time }
        let time = try ShareBuild.time(try opponent(race), races[race], suspension: suspension)
        times[race] = time
        return time
    }
}

enum CampaignTexts {
    static func king(_ texts: Texts, _ raceId: String) -> String { texts.get("grand_gear_campaign_king_\(raceId)") }

    static func map(_ texts: Texts, _ mapId: String) -> String { texts.get("grand_gear_campaign_map_\(mapId)") }

    static func challengeKey(_ raceId: String) -> String {
        switch raceId {
        case "yard": return "grand_gear_coach_challenge"
        case "docks": return "grand_gear_coach_chapter1_king"
        case "ring": return "grand_gear_coach_chapter2_king"
        case "boss": return "grand_gear_coach_chapter3_king"
        default: return "grand_gear_campaign_challenge_\(raceId)"
        }
    }

    static func distance(_ texts: Texts, _ distance: CampaignDistance) -> String {
        texts.get(distance == .mile ? "grand_gear_menu_button_mile" : "grand_gear_menu_button_half_mile")
    }

    static func time(_ texts: Texts, _ seconds: Double) -> String { texts.format("grand_gear_race_hud_time", texts.number(seconds)) }

    static func stateWord(_ texts: Texts, _ state: StopState) -> String {
        switch state {
        case .won: return texts.get("grand_gear_campaign_state_won")
        case .open: return texts.get("grand_gear_campaign_state_open")
        case .locked: return texts.get("grand_gear_campaign_state_locked")
        }
    }

    static func stateColor(_ state: StopState) -> UIColor {
        switch state {
        case .won: return Theme.accent
        case .open: return Theme.text
        case .locked: return Theme.muted
        }
    }

    static func chips(_ texts: Texts, _ race: CampaignRace) -> [String] {
        func pct(_ share: Double) -> String { texts.number(share * 100, digits: 0) }
        var list: [String] = []
        if race.ecuShare > 0, race.ecuShare == race.gearboxShare, race.ecuShare == race.suspensionShare {
            list.append(texts.format("grand_gear_campaign_chip_all", pct(race.ecuShare)))
        } else if race.ecuShare > 0, race.gearboxShare > 0, race.suspensionShare > 0 {
            list.append(texts.format("grand_gear_campaign_chip_ecu_short", pct(race.ecuShare)))
            list.append(texts.format("grand_gear_campaign_chip_gearbox_short", pct(race.gearboxShare)))
            list.append(texts.format("grand_gear_campaign_chip_suspension_short", pct(race.suspensionShare)))
        } else {
            if race.ecuShare > 0 { list.append(texts.format("grand_gear_campaign_chip_ecu", pct(race.ecuShare))) }
            if race.gearboxShare > 0 { list.append(texts.format("grand_gear_campaign_chip_gearbox", pct(race.gearboxShare))) }
            if race.suspensionShare > 0 { list.append(texts.format("grand_gear_campaign_chip_suspension", pct(race.suspensionShare))) }
        }
        if list.isEmpty { list.append(texts.get("grand_gear_campaign_chip_stock")) }
        return list
    }
}

struct CampaignStop {
    let x: Float
    let y: Float
    let radius: Float
    let state: StopState
    let name: String
    let line: String
    let label: MapLabel
}

struct CampaignCard {
    let race: Int
    let head: String
    let state: StopState
    let king: String
    let car: String
    let art: CarArt
    let chips: [String]
    let labels: [String]
    let rows: [String]
    let yourCar: String
    let swapHint: String
    let oneMake: Bool
    let engine: String
    let garageNote: String
    let shares: [Double]
    let lockedText: String
    let playerIndex: Int
    let challenge: String
}

struct CampaignSheet {
    let view: Int
    let first: Int
    let road: MapRoad
    let stops: [CampaignStop]
    let pips: [StopState]
    let mapName: String
    let mapLine: String
    let side: Bool
    let prizeTitle: String
    let prizeName: String
    let prizeArt: CarArt
    let prizeWon: Bool
    let prizeState: String
    let card: CampaignCard
    let strip: KingStrip
}

struct KingStrip {
    let task: Bool
    let head: String
    let labels: [String]
    let values: [String]
    let gaps: [Double]
    let noAuto: Bool

    static let levelM = 0.5

    static func words(_ texts: Texts, _ m: Double) -> String {
        if m >= levelM { return texts.format("grand_gear_strip_ahead", texts.number(m, digits: 0)) }
        if m <= -levelM { return texts.format("grand_gear_strip_behind", texts.number(-m, digits: 0)) }
        return texts.get("grand_gear_strip_level")
    }
}

final class KingBooks {
    private var books: [Int: (RayTask?, KingOddsBook)] = [:]

    func book(_ data: GameData, _ index: Int, wins: Int, shares: [Double]) throws -> (RayTask?, KingOddsBook) {
        if let known = books[index] { return known }
        let purple = Double(ShareBands.purplePercent) / 100.0
        let task = RayTasks.current(wins: wins, ecu: shares[0], gearbox: shares[1], suspension: shares[2], purple: purple)
        let now = Shares(ecu: shares[0], gearbox: shares[1], suspension: shares[2])
        let book = try KingOddsBook(
            data.built(index), now: now, next: KingOddsCalc.nextShares(task, now, purple: purple), tune: data.tune, suspension: data.suspension
        )
        books[index] = (task, book)
        return (task, book)
    }
}

final class CampaignGame: ObservableObject {
    static let popSeconds = 0.5
    static let popSettleS = 0.05
    static let popScale: Float = 0.15

    let data: GameData
    let wallet: Wallet
    let banner: String
    private let menuCar: Int
    private let look: CampaignLook
    private let books: KingBooks
    private(set) var legs: [DriveLeg]
    @Published private(set) var leg = -1
    private(set) var legStart = Date()
    private(set) var parked: Float = 0
    private(set) var carMap = 0
    private(set) var arrivedStop = -1
    private(set) var arrivedAt: Date?
    @Published private(set) var sheet: CampaignSheet
    @Published var asking = false {
        didSet { refreshCoach() }
    }
    @Published private(set) var coach: CoachShow?
    private var timer: Timer?
    private var chapterScene: CoachScene?
    private var storyScene: CoachScene?
    private var clubDue: Bool
    private var heatDue: Bool

    private var campaign: Campaign { wallet.campaign }
    private var config: CampaignConfig { wallet.campaign.config }
    private var texts: Texts { data.texts }

    init(data: GameData, wallet: Wallet, carIndex: Int, focus: Int? = nil) throws {
        self.data = data
        self.wallet = wallet
        menuCar = carIndex
        look = data.look
        let campaign = wallet.campaign
        let config = campaign.config
        let target = campaign.targetStop()
        parked = try CampaignRoute.park(look, config, campaign.carStop)
        carMap = try config.mapOfRace(campaign.carStop)
        legs = try CampaignRoute.legs(look, config, campaign.carStop, target)
        let sideFocus = try focus.flatMap { config.maps[try config.mapOfRace($0)].side ? $0 : nil }
        let selected = legs.isEmpty ? sideFocus ?? target : campaign.carStop
        banner = legs.count > 1 ? data.texts.format("grand_gear_campaign_new_map", CampaignTexts.map(data.texts, look.maps[legs[legs.count - 1].map].id)) : ""
        let books = KingBooks()
        self.books = books
        sheet = try CampaignGame.build(data: data, wallet: wallet, books: books, menuCar: carIndex, view: try config.mapOfRace(selected), selected: selected, hideTarget: !legs.isEmpty)
        chapterScene = ChapterGuide.mapScene(wallet.onboarding, wins: campaign.wins)
        storyScene = try MapStories.mapScene(wallet.onboarding, campaign)
        clubDue = ChapterGuide.lessonDue(wallet.onboarding, .clubLine)
        heatDue = ChapterGuide.lessonDue(wallet.onboarding, .heatLine)
        if !legs.isEmpty { beginLeg(0) }
        refreshCoach()
    }

    func clubFresh(_ map: Int) -> Bool {
        (try? ClubGuide.fresh(wallet.onboarding, campaign, map: map)) == true
    }

    private func refreshCoach() {
        guard coach == nil else { return }
        if let scene = chapterScene {
            var note = ""
            if ChapterGuide.giftDue(wallet.onboarding, scene) {
                switch wallet.giveRayGear() {
                case let .paid(credits)?: note = texts.format("grand_gear_coach_gift_paid", texts.integer(credits))
                case .placed?: note = texts.get("grand_gear_coach_gift_placed")
                default: note = ""
                }
            }
            let price = wallet.economy.config.parts.first { $0.slot == "suspension" }?.price ?? 0
            coach = CoachShow(scene, arg: texts.integer(price), note: note)
            return
        }
        if asking, heatDue {
            coach = CoachShow(.heat)
            return
        }
        if driving { return }
        if let scene = storyScene {
            coach = CoachShow(scene)
            return
        }
        guard sheet.side, clubFresh(sheet.view) else { return }
        if wallet.onboarding == nil {
            wallet.clubSeen()
        } else if clubDue {
            coach = CoachShow(.club)
        }
    }

    func coachNext() {
        guard var show = coach else { return }
        guard show.next() else {
            coach = show
            return
        }
        coach = nil
        let scene = show.scene
        if scene == chapterScene {
            wallet.onboardingSeen { ChapterGuide.seenOnMap($0, scene) }
            chapterScene = nil
        } else if scene == storyScene {
            wallet.storySeen(scene)
            storyScene = nil
        } else if scene == .club {
            wallet.onboardingSeen { $0.mark(.clubLine) }
            clubDue = false
        } else if scene == .heat {
            wallet.onboardingSeen { $0.mark(.heatLine) }
            heatDue = false
        }
        refreshCoach()
    }

    deinit {
        timer?.invalidate()
    }

    var driving: Bool { leg >= 0 }

    var carShown: Bool { sheet.view == carMap }

    func carDistance(at now: Date) -> Float {
        guard driving else { return parked }
        let current = legs[leg]
        let t = Float(now.timeIntervalSince(legStart)) / current.seconds
        return current.from + (current.to - current.from) * CampaignDrive.ease(t)
    }

    func traveled(at now: Date) -> Float {
        if sheet.side { return 0 }
        if sheet.view < carMap { return sheet.road.length }
        if sheet.view > carMap { return 0 }
        return carDistance(at: now)
    }

    func pop(_ race: Int, at now: Date) -> Float {
        guard race == arrivedStop, let arrivedAt else { return 1 }
        let t = now.timeIntervalSince(arrivedAt)
        guard t >= 0, t <= CampaignGame.popSeconds else { return 1 }
        return 1 + CampaignGame.popScale * Float(sin(Double.pi * t / CampaignGame.popSeconds))
    }

    var animating: Bool {
        driving || arrivedAt.map { Date().timeIntervalSince($0) <= CampaignGame.popSeconds } == true
    }

    private func beginLeg(_ index: Int) {
        leg = index
        legStart = Date()
        carMap = legs[index].map
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: TimeInterval(legs[index].seconds), repeats: false) { [weak self] _ in
            self?.nextLeg()
        }
    }

    private func nextLeg() {
        do {
            if leg == legs.count - 1 { return try arrive() }
            beginLeg(leg + 1)
            let target = campaign.targetStop()
            sheet = try CampaignGame.build(data: data, wallet: wallet, books: books, menuCar: menuCar, view: carMap, selected: target, hideTarget: true)
        } catch {
            NSLog("Campaign: %@", "\(error)")
        }
    }

    func arrive() throws {
        guard driving else { return }
        timer?.invalidate()
        leg = -1
        arrivedStop = campaign.targetStop()
        arrivedAt = Date()
        timer = Timer.scheduledTimer(withTimeInterval: CampaignGame.popSeconds + CampaignGame.popSettleS, repeats: false) { [weak self] _ in
            self?.objectWillChange.send()
        }
        wallet.carArrived()
        parked = try CampaignRoute.park(look, config, campaign.carStop)
        carMap = try config.mapOfRace(campaign.carStop)
        sheet = try CampaignGame.build(data: data, wallet: wallet, books: books, menuCar: menuCar, view: carMap, selected: campaign.carStop, hideTarget: false)
        refreshCoach()
    }

    func browse(_ step: Int) throws {
        let view = sheet.view + step
        guard view >= 0, view < campaign.mapCount else { return }
        let range = try config.racesOfMap(view)
        let pick = range[CampaignRoute.pick(try range.map { try shownState($0) })]
        sheet = try CampaignGame.build(data: data, wallet: wallet, books: books, menuCar: menuCar, view: view, selected: pick, hideTarget: driving)
        refreshCoach()
    }

    func select(_ race: Int) throws {
        sheet = try CampaignGame.build(data: data, wallet: wallet, books: books, menuCar: menuCar, view: sheet.view, selected: race, hideTarget: driving)
    }

    func refresh() throws {
        sheet = try CampaignGame.build(data: data, wallet: wallet, books: books, menuCar: menuCar, view: sheet.view, selected: sheet.card.race, hideTarget: driving)
    }

    private func shownState(_ race: Int) throws -> StopState {
        try CampaignGame.shownState(campaign, race, hideTarget: driving)
    }

    var playerCarId: String { data.cars[sheet.card.playerIndex].config.id }

    func coolLeftMs() -> Int64 {
        (try? campaign.unpaidLeftMs(sheet.card.race, carId: playerCarId, nowMs: wallet.now)) ?? 0
    }

    func hotLeftMs() -> Int64 { campaign.heat.hotLeftMs(playerCarId, wallet.now) }

    func needsWarning() -> Bool {
        (try? campaign.needsWarning(sheet.card.race, carId: playerCarId, nowMs: wallet.now)) ?? false
    }

    static func shownState(_ campaign: Campaign, _ race: Int, hideTarget: Bool) throws -> StopState {
        let state = try campaign.state(race)
        return hideTarget && race == campaign.targetStop() && state == .open ? .locked : state
    }

    static func shares(_ data: GameData, _ index: Int) -> [Double] {
        let car = data.built(index)
        return [
            data.flashShare[car.id] ?? 0,
            data.gearShare[car.id] ?? 0,
            Swift.min(Swift.max(SuspensionModel.share(car, data.suspension), 0), 1),
        ]
    }

    static func build(data: GameData, wallet: Wallet, books: KingBooks, menuCar: Int, view: Int, selected: Int, hideTarget: Bool) throws -> CampaignSheet {
        let texts = data.texts
        let campaign = wallet.campaign
        let config = campaign.config
        let look = data.look
        let shown = look.maps[view]
        let road = shown.road
        let range = try config.racesOfMap(view)
        let first = range[0]
        let locale = texts.locale
        func carName(_ id: String) -> String { data.cars.first { $0.config.id == id }?.config.name ?? id }
        let stops = try range.enumerated().map { k, i -> CampaignStop in
            let race = config.races[i]
            let point = road.pointAt(road.segmentEnd(shown.stops[k]))
            let state = try shownState(campaign, i, hideTarget: hideTarget)
            let word = CampaignTexts.stateWord(texts, state)
            let line: String
            if state == .won, let best = campaign.best(i) {
                line = texts.format("grand_gear_campaign_stop_won", word, CampaignTexts.time(texts, best))
            } else {
                line = texts.format("grand_gear_campaign_stop_line", word, CampaignTexts.distance(texts, race.distance))
            }
            return CampaignStop(
                x: point.x, y: point.y, radius: CampaignRoute.radius(look.sizes, boss: try config.isBoss(i)), state: state,
                name: texts.format("grand_gear_campaign_stop_name", String(k + 1), CampaignTexts.king(texts, race.id).uppercased(with: locale)),
                line: line, label: shown.labels[k]
            )
        }
        let pips = try (0..<campaign.mapCount).map { try campaign.mapState($0) }
        let mapState = pips[view]
        let mapLine: String
        switch mapState {
        case .won: mapLine = texts.format("grand_gear_campaign_map_done", String(view + 1), String(campaign.mapCount))
        case .locked: mapLine = texts.format("grand_gear_campaign_map_locked", String(view + 1), String(campaign.mapCount))
        case .open:
            mapLine = texts.format(
                "grand_gear_campaign_map_open", String(view + 1), String(campaign.mapCount), String(try campaign.mapWins(view)), String(range.count)
            )
        }
        let side = config.maps[view].side
        let prizeTitle: String
        let prizeName: String
        let prizeArt: CarArt
        if side {
            guard let only = config.races[first].onlyCar, let entry = data.cars.first(where: { $0.config.id == only }) else {
                throw SimError("campaign: the side map \(shown.id) names no car")
            }
            prizeTitle = texts.get("grand_gear_campaign_one_make")
            prizeName = texts.format("grand_gear_campaign_one_make_only", entry.config.name)
            prizeArt = entry.art
        } else {
            guard let prize = config.races[range[range.count - 1]].prizeCar, let entry = data.cars.first(where: { $0.config.id == prize }) else {
                throw SimError("campaign: the boss of map \(shown.id) has no prize car")
            }
            prizeTitle = texts.get("grand_gear_campaign_prize_title")
            prizeName = entry.config.name
            prizeArt = entry.art
        }
        let race = config.races[selected]
        let carIds = data.cars.map(\.config.id)
        let owns = { (id: String) in wallet.economy.owns(id) }
        let picked = CampaignCar.index(carIds, menuCar, owns: owns, startCar: config.playerCar)
        let playerIndex = CampaignCar.index(carIds, menuCar, owns: owns, startCar: config.playerCar, onlyCar: race.onlyCar)
        guard data.cars.indices.contains(playerIndex), data.cars.indices.contains(picked) else {
            throw SimError("campaign: the player car \(race.onlyCar ?? config.playerCar) is missing")
        }
        let player = data.cars[playerIndex].config
        let oneMake = race.onlyCar != nil
        let state = try shownState(campaign, selected, hideTarget: hideTarget)
        let realState = try campaign.state(selected)
        let number = String(selected - first + 1)
        let economy = wallet.economy
        let today = wallet.today
        let firstWin = GrandGearSim.RacePay.firstWinTotal(economy, race)
        let repeatPay = economy.nextRaceReward(today, race.repeatReward)
        let bonus: String
        let bonusLabel: String
        if realState == .won, repeatPay > 0 {
            bonus = texts.format("grand_gear_campaign_bonus_credits", texts.integer(repeatPay))
            bonusLabel = texts.format("grand_gear_campaign_repeat_left", String(economy.raceRewardsLeft(today)))
        } else if realState == .won {
            bonus = texts.get("grand_gear_common_reward_limit")
            bonusLabel = texts.get("grand_gear_campaign_repeat")
        } else if let prizeCar = race.prizeCar {
            bonus = texts.format("grand_gear_campaign_bonus_prize", texts.integer(firstWin), carName(prizeCar))
            bonusLabel = texts.get("grand_gear_campaign_prize")
        } else {
            bonus = texts.format("grand_gear_campaign_bonus_credits", texts.integer(firstWin))
            bonusLabel = texts.get("grand_gear_campaign_bonus")
        }
        let gate = try config.opensAfter(first)
        let lockedText: String
        if let gate, selected == first || mapState == .locked {
            lockedText = texts.format("grand_gear_campaign_locked_map", CampaignTexts.king(texts, config.races[gate].id))
        } else {
            lockedText = texts.format("grand_gear_campaign_locked_hint", String(selected - first))
        }
        let opponentTime = try data.rivals.time(selected)
        let playerShares = shares(data, playerIndex)
        let strip: KingStrip
        do {
            strip = try { () throws -> KingStrip in
                let (task, book) = try books.book(data, playerIndex, wins: campaign.wins, shares: playerShares)
                let odds = try book.odds(distance: race.distance.meters, opponentTime: try data.rivals.time(selected))
                let nextLabel: String
                switch task {
                case .yard?: nextLabel = texts.format("grand_gear_strip_next_ecu", String(KingOddsCalc.tuneStepPercent))
                case .gearbox?: nextLabel = texts.format("grand_gear_strip_next_gearbox", String(KingOddsCalc.tuneStepPercent))
                case .suspension?: nextLabel = texts.format("grand_gear_strip_next_suspension", String(KingOddsCalc.tuneStepPercent))
                case .purple?: nextLabel = texts.format("grand_gear_strip_next_purple", String(ShareBands.purplePercent))
                default: nextLabel = ""
                }
                let noAuto = try config.isBoss(selected)
                let gaps = [odds.auto, odds.lights] + (odds.next.map { [$0] } ?? [])
                var values = gaps.map { KingStrip.words(texts, $0) }
                if noAuto { values[0] = "" }
                return KingStrip(
                    task: task != nil,
                    head: task.map { texts.get($0.titleKey) } ?? texts.format("grand_gear_strip_car", player.name.uppercased(with: locale)),
                    labels: Array([
                        texts.get(noAuto ? "grand_gear_strip_manual_only" : "grand_gear_strip_auto"), texts.get("grand_gear_strip_lights"), nextLabel,
                    ].prefix(gaps.count)),
                    values: values, gaps: gaps, noAuto: noAuto
                )
            }()
        } catch {
            strip = KingStrip(task: false, head: "\(error)", labels: [], values: [], gaps: [], noAuto: false)
        }
        let card = CampaignCard(
            race: selected,
            head: texts.format(
                try config.isBoss(selected) ? "grand_gear_campaign_head_boss" : "grand_gear_campaign_head_race", number, CampaignTexts.distance(texts, race.distance)
            ),
            state: state,
            king: CampaignTexts.king(texts, race.id),
            car: texts.format("grand_gear_campaign_car_auto", carName(race.carId)),
            art: data.rivals.arts[selected],
            chips: CampaignTexts.chips(texts, race),
            labels: [texts.get("grand_gear_campaign_opponent_time"), texts.get("grand_gear_campaign_best"), bonusLabel],
            rows: [
                CampaignTexts.time(texts, opponentTime),
                campaign.best(selected).map { CampaignTexts.time(texts, $0) } ?? texts.get("grand_gear_campaign_best_none"),
                bonus,
            ],
            yourCar: texts.format("grand_gear_campaign_your_car", player.name.uppercased(with: locale)),
            swapHint: oneMake ? texts.get("grand_gear_campaign_one_make") : CampaignCar.canSwap(carIds, owns: owns) ? texts.get("grand_gear_campaign_change_car") : "",
            oneMake: oneMake,
            engine: race.engine.factory ? "" : texts.get("grand_gear_campaign_rival_engine"),
            garageNote: oneMake && picked != playerIndex
                ? texts.format("grand_gear_campaign_one_make_garage", data.cars[picked].config.name, player.name) : "",
            shares: playerShares,
            lockedText: lockedText,
            playerIndex: playerIndex,
            challenge: texts.get(CampaignTexts.challengeKey(race.id))
        )
        return CampaignSheet(
            view: view, first: first, road: road, stops: stops, pips: pips,
            mapName: CampaignTexts.map(texts, shown.id).uppercased(with: locale), mapLine: mapLine, side: side, prizeTitle: prizeTitle,
            prizeName: prizeName, prizeArt: prizeArt, prizeWon: !side && mapState == .won,
            prizeState: side ? "" : texts.get(mapState == .won ? "grand_gear_campaign_prize_won" : "grand_gear_campaign_prize_ahead"),
            card: card,
            strip: strip
        )
    }
}
