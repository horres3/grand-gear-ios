import GrandGearSim
import SwiftUI

final class Boot: ObservableObject {
    let data: GameData?
    let wallet: Wallet?
    let failure: String

    init(
        store: UserDefaults = .standard, time: GameTime = .device(offsetMs: RootView.clockOffsetMs), seed: Int64 = .random(in: .min ... .max),
        newGame: Onboarding = RootView.newGame
    ) {
        do {
            let loaded = try GameData.load()
            let wallet = Wallet(
                config: loaded.economy, campaign: loaded.campaign, works: loaded.works, aspirated: loaded.aspirated, achievements: loaded.achievements, time: time, store: store, seed: seed, newGame: newGame
            ) { saves, shop in
                var probe = loaded
                try probe.restore(saves, shop)
            }
            var restored = loaded
            try restored.restore(wallet.cars, wallet.workshop)
            wallet.carsChanged(restored, save: false)
            data = restored
            self.wallet = wallet
            failure = ""
        } catch {
            data = nil
            wallet = nil
            failure = "\(error)"
        }
    }
}

struct FailureText: View {
    let text: String

    var body: some View {
        Text(text)
            .foregroundColor(Theme.text.color)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg.color.ignoresSafeArea())
            .accessibilityIdentifier("failure")
    }
}

struct RootView: View {
    @State private var data: GameData
    @StateObject private var wallet: Wallet
    @State private var carIndex = 0
    @State private var mile = false
    @State private var place = Place.hub
    @Environment(\.scenePhase) private var phase
    @State private var race: RaceGame?
    @State private var dyno: DynoGame?
    @State private var tune: TuneGame?
    @State private var flash: FlashBarGame?
    @State private var flashPart: PartDef?
    @State private var lessonPart: PartDef?
    @State private var rig: SuspensionRigGame?
    @State private var gearbox: GearboxRunGame?
    @State private var campaign: CampaignGame?
    @State private var failure: String?
    @State private var engineNode = 0
    @State private var infobook: (copy: InfobookCopy, page: InfoPage, token: Int)?
    @State private var infobookOpened = 0
    @State private var infobookProblem: String?
    @State private var splash = true

    init(data: GameData, wallet: Wallet) {
        _data = State(initialValue: data)
        _wallet = StateObject(wrappedValue: wallet)
    }

    private enum Place {
        case hub
        case menu
        case garage
        case stock
        case rewards
        case campaign
        case settings
        case engine
        case engineOrder(String, String?)
        case engineShop
        case engineStrip(StripSetup, fromShop: Bool)
        case engineBalance(BalanceGame, fromShop: Bool, was: Double, before: CarConfig)
    }

    static var clockOffsetMs: Int64 {
        #if DEBUG
        return Int64(UserDefaults.standard.double(forKey: "clockOffsetMs"))
        #else
        return 0
        #endif
    }

    static var newGame: Onboarding {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "skipPrologue") { return .told }
        #endif
        return .start
    }

    private static var flashHits: [FlashZone] {
        #if DEBUG
        return (UserDefaults.standard.string(forKey: "flashHits") ?? "").compactMap { FlashBarGame.letters[$0] }
        #else
        return []
        #endif
    }

    private static var gearboxHits: [FlashZone] {
        #if DEBUG
        return (UserDefaults.standard.string(forKey: "gearboxHits") ?? "").compactMap { FlashBarGame.letters[$0] }
        #else
        return []
        #endif
    }

    private static var gearboxSeed: Int64 {
        #if DEBUG
        if let seed = UserDefaults.standard.string(forKey: "gearboxSeed").flatMap(Int64.init) { return seed }
        #endif
        return .random(in: .min ... .max)
    }

    private static var balanceHits: [FlashZone] {
        #if DEBUG
        return (UserDefaults.standard.string(forKey: "balanceHits") ?? "").compactMap { FlashBarGame.letters[$0] }
        #else
        return []
        #endif
    }

    private static var balanceSeed: Int64 {
        #if DEBUG
        if let seed = UserDefaults.standard.string(forKey: "balanceSeed").flatMap(Int64.init) { return seed }
        #endif
        return .random(in: .min ... .max)
    }

    private static var rigSeed: Int64 {
        #if DEBUG
        if let seed = UserDefaults.standard.string(forKey: "rigSeed").flatMap(Int64.init) { return seed }
        #endif
        return .random(in: .min ... .max)
    }

    private func start() {
        var chosen = data
        chosen.carIndex = carIndex
        do {
            race = try RaceGame(data: chosen, wallet: wallet, distanceM: mile ? Sim.mileM : Sim.halfMileM)
        } catch {
            failure = "\(error)"
        }
    }

    private func openCampaign(focus: Int? = nil) {
        do {
            campaign = try CampaignGame(data: data, wallet: wallet, carIndex: carIndex, focus: focus)
            place = .campaign
        } catch {
            failure = "\(error)"
        }
    }

    private func startDuel(_ map: CampaignGame) {
        let card = map.sheet.card
        let i = card.race
        let config = wallet.campaign.config
        var chosen = data
        chosen.carIndex = card.playerIndex
        do {
            let duel = Duel(
                race: i, opponent: try data.rivals.opponent(i), opponentTime: try data.rivals.time(i), art: data.rivals.arts[i],
                name: CampaignTexts.king(data.texts, config.races[i].id), manualOnly: try BossRace.manualOnly(config, i)
            )
            race = try RaceGame(data: chosen, wallet: wallet, distanceM: config.races[i].distance.meters, duel: duel)
            campaign = nil
        } catch {
            failure = "\(error)"
        }
    }

    private func openTrack() {
        guard let step = wallet.prologueStep, PrologueGuide.lessonRace(step) else { return openCampaign() }
        startLesson(step)
    }

    private func startLesson(_ step: PrologueStep) {
        let config = wallet.campaign.config
        var chosen = data
        chosen.carIndex = GameData.carIds.firstIndex(of: config.playerCar) ?? carIndex
        do {
            let duel = Duel(
                race: 0, opponent: try data.rivals.opponent(0), opponentTime: try data.rivals.time(0), art: data.rivals.arts[0],
                name: CampaignTexts.king(data.texts, config.races[0].id), manualOnly: false
            )
            race = try RaceGame(data: chosen, wallet: wallet, distanceM: config.races[0].distance.meters, duel: duel, lesson: step)
        } catch {
            failure = "\(error)"
        }
    }

    private func openDyno() {
        openDyno(carIndex, lesson: wallet.prologueStep == .dyno)
    }

    private func openDyno(_ index: Int, lesson: Bool = false, auto: Bool = false, compare: DynoCompare? = nil) {
        var chosen = data
        chosen.carIndex = index
        let game = DynoGame(data: chosen, lesson: lesson, auto: auto, compare: compare)
        game.done = { wallet.onboardingEvent(.dynoDone) }
        dyno = game
    }

    private func openTune(_ part: PartDef) -> Bool {
        var chosen = data
        chosen.carIndex = carIndex
        do {
            let game = try TuneGame(
                car: chosen.car, cfg: data.tune, texts: data.texts, onboarding: TuneEntry.runs(.standard) < data.tune.onboardingRuns
            )
            guard case .spent = wallet.spend(carId: game.car.id, partId: part.id) else { return false }
            TuneEntry.count(.standard)
            tune = game
        } catch {
            failure = "\(error)"
        }
        return true
    }

    private func closeTune(_ game: TuneGame, _ maps: EcuMaps?) {
        if let maps {
            do {
                try data.flashMaps(game.car.id, maps)
                data.flashShare[game.car.id] = game.result.map { $0.knock ? 0.0 : $0.score } ?? 0.0
                wallet.carsChanged(data)
            } catch {
                failure = "\(error)"
            }
        }
        tune = nil
    }

    private func openFlash(_ part: PartDef) -> Bool {
        openFlash(part, practice: wallet.prologueStep == .flash)
    }

    private func openFlash(_ part: PartDef, practice: Bool) -> Bool {
        var chosen = data
        chosen.carIndex = carIndex
        let car = chosen.car
        guard let tier = wallet.lowestTier(part.id) else { return false }
        let game: FlashBarGame
        do {
            game = try FlashBarGame(
                car: car, bar: data.flashBar, tune: data.tune, suspension: data.suspension, texts: data.texts, tier: tier,
                current: data.flashShare[car.id] ?? 0.0, seed: .random(in: .min ... .max), hits: RootView.flashHits, practice: practice,
                lesson: wallet.prologueStep == .flash
            )
        } catch {
            failure = "\(error)"
            return true
        }
        if practice {
            flashPart = part
        } else {
            guard case .spent = wallet.spend(carId: car.id, partId: part.id, tier: tier) else { return false }
        }
        flash = game
        return true
    }

    private func closeFlash(_ game: FlashBarGame) {
        if let gain = game.gain {
            do {
                try data.flashMaps(game.car.id, gain.maps)
                data.flashShare[game.car.id] = gain.share
                wallet.carsChanged(data)
            } catch {
                failure = "\(error)"
            }
        }
        if !game.lesson, !game.practice, game.run.finished { wallet.flashEnded(game.run.outcome) }
        if game.lesson, !game.practice, game.run.finished { wallet.onboardingEvent(.flashDone) }
        flash = nil
    }

    private func flashForReal() {
        flash = nil
        guard let part = flashPart else { return }
        flashPart = nil
        if !openFlash(part, practice: false) { place = .garage }
    }

    private func openRig(_ part: PartDef) -> Bool {
        var chosen = data
        chosen.carIndex = carIndex
        guard let tier = wallet.lowestTier(part.id) else { return false }
        let practice = ChapterGuide.lessonDue(wallet.onboarding, .rigLesson)
        let game = SuspensionRigGame(car: chosen.car, cfg: data.suspension, rig: data.rig, texts: data.texts, tier: tier, seed: RootView.rigSeed, practice: practice)
        if practice {
            lessonPart = part
        } else {
            guard case .spent = wallet.spend(carId: game.car.id, partId: part.id, tier: tier) else { return false }
        }
        rig = game
        return true
    }

    private func closeRig(_ game: SuspensionRigGame) {
        if let installed = game.installed {
            do {
                try data.setSuspension(game.car.id, installed)
                wallet.carsChanged(data)
            } catch {
                failure = "\(error)"
            }
        }
        rig = nil
    }

    private func rigForReal() {
        wallet.onboardingSeen { $0.mark(.rigLesson) }
        rig = nil
        guard let part = lessonPart else { return }
        lessonPart = nil
        _ = openRig(part)
    }

    private func openGearbox(_ part: PartDef) -> Bool {
        let practice = ChapterGuide.lessonDue(wallet.onboarding, .gearboxLesson)
        var chosen = data
        chosen.carIndex = carIndex
        let car = chosen.car
        guard let tier = wallet.lowestTier(part.id) else { return false }
        let game: GearboxRunGame
        do {
            game = try GearboxRunGame(
                car: car, cfg: data.gearbox, suspension: data.suspension, texts: data.texts, tier: tier, current: data.gearShare[car.id] ?? 0.0,
                seed: RootView.gearboxSeed, hits: RootView.gearboxHits, practice: practice
            )
        } catch {
            failure = "\(error)"
            return true
        }
        if practice {
            lessonPart = part
        } else {
            guard case .spent = wallet.spend(carId: car.id, partId: part.id, tier: tier) else { return false }
        }
        gearbox = game
        return true
    }

    private func closeGearbox(_ game: GearboxRunGame) {
        if !game.practice, game.run.finished { wallet.gearboxEnded(game.run.hits, shifts: game.shifts) }
        if let gears = game.gears, let share = game.gain {
            do {
                try data.setGears(game.car.id, gears)
                data.gearShare[game.car.id] = share
                wallet.carsChanged(data)
            } catch {
                failure = "\(error)"
            }
        }
        gearbox = nil
    }

    private func gearboxForReal() {
        wallet.onboardingSeen { $0.mark(.gearboxLesson) }
        gearbox = nil
        guard let part = lessonPart else { return }
        lessonPart = nil
        _ = openGearbox(part)
    }

    private func openStrip(_ order: WorkOrder, fromShop: Bool) -> Bool {
        guard let car = data.cars.first(where: { $0.config.id == order.carId }), let setup = StripSetup.of(data.works, car.shape, order) else { return false }
        place = .engineStrip(setup, fromShop: fromShop)
        return true
    }

    private func openBalance(_ order: WorkOrder, fromShop: Bool, practice: Bool? = nil) -> Bool {
        let shop = wallet.workshop
        let now = wallet.now
        guard order.kind != .swap, shop.phase(order.number, nowMs: now) == .ready, shop.retryLeftMs(order.number, nowMs: now) == 0,
            let i = data.cars.firstIndex(where: { $0.config.id == order.carId }), data.works.works.contains(where: { $0.id == order.workId })
        else { return false }
        let carId = order.carId
        let was = shop.fitted(carId)[order.workId] ?? 0
        do {
            var builds: [WorkGrade: (engine: CarConfig?, ecu: EcuMaps)] = [:]
            for grade in WorkGrade.allCases {
                let setup = try EngineOrders.withWork(data.works, try shop.setup(carId), order.workId, try data.works.refined(was, grade))
                let ecu = try EngineFit.built(data.built(i), data.works, setup, data.tune, data.flashShare[carId] ?? 0).ecu
                builds[grade] = (setup.factory ? nil : try EngineBuild.car(data.cars[i].config, data.works, setup), ecu)
            }
            let game = try BalanceGame(
                cfg: data.balance, order: order, seed: RootView.balanceSeed, hits: RootView.balanceHits,
                practice: practice ?? ChapterGuide.lessonDue(wallet.onboarding, .engineLesson), stock: { [wallet] in wallet.economy.consumables(.extraTry) },
                spend: { [wallet] in wallet.useExtraTry() }, install: { installWork(order, $0, $0.grade.flatMap { builds[$0] }) }
            )
            place = .engineBalance(game, fromShop: fromShop, was: was, before: data.built(i))
            return true
        } catch {
            NSLog("Engine: the balance does not open: %@", "\(error)")
            return false
        }
    }

    private func installWork(_ order: WorkOrder, _ outcome: FitOutcome, _ built: (engine: CarConfig?, ecu: EcuMaps)?) -> InstallResult {
        guard let built else { return wallet.installWork(order.number, outcome) }
        var next = data
        do {
            try next.fitEngine(order.carId, engine: built.engine, ecu: built.ecu)
        } catch {
            NSLog("Engine: the part is not fitted: %@", "\(error)")
            return .unknownOrder
        }
        let result = wallet.installWork(order.number, outcome)
        guard case .fitted = result else { return result }
        data = next
        wallet.carsChanged(data)
        return result
    }

    private func swapWork(_ number: Int) throws -> InstallResult {
        let shop = wallet.workshop
        guard let order = shop.orderList.first(where: { $0.number == number }), let quality = shop.shelf(order.carId)[order.workId],
            let i = data.cars.firstIndex(where: { $0.config.id == order.carId })
        else { return try wallet.swapWork(number) }
        let carId = order.carId
        var next = data
        let setup = try EngineOrders.withWork(data.works, try shop.setup(carId), order.workId, quality)
        let ecu = try EngineFit.built(data.built(i), data.works, setup, data.tune, data.flashShare[carId] ?? 0).ecu
        try next.fitEngine(carId, engine: setup.factory ? nil : try EngineBuild.car(data.cars[i].config, data.works, setup), ecu: ecu)
        let result = try wallet.swapWork(number)
        guard case .fitted = result else { return result }
        data = next
        wallet.carsChanged(data)
        return result
    }

    private func openInfobook(_ page: InfoPage, carIndex: Int) {
        do {
            infobookOpened += 1
            infobook = (try InfobookCopy(data: data, campaign: wallet.campaign, carIndex: carIndex), page, infobookOpened)
            infobookProblem = nil
        } catch {
            infobookProblem = "\(error)"
        }
    }

    private var street: Float {
        if splash || failure != nil || infobook != nil || race != nil || dyno != nil || tune != nil || flash != nil || rig != nil || gearbox != nil {
            return StreetLevel.silent
        }
        if case .engineBalance = place { return StreetLevel.silent }
        if case .hub = place { return StreetLevel.street }
        return StreetLevel.indoors
    }

    var body: some View {
        Group {
            if let failure {
                FailureText(text: failure)
            } else if splash {
                SplashView(texts: data.texts) { splash = false }
            } else if let race {
                RaceView(game: race) {
                    race.close()
                    self.race = nil
                    if race.lesson != nil {
                        if race.duelResult?.won == true { openCampaign() } else { place = .hub }
                    } else if race.duel != nil {
                        openCampaign(focus: race.mapFocus)
                    } else {
                        place = .hub
                    }
                } toGarage: {
                    race.close()
                    self.race = nil
                    place = .garage
                }
                .id(ObjectIdentifier(race))
            } else if let dyno {
                DynoView(game: dyno, leave: {
                    dyno.close()
                    self.dyno = nil
                }, skip: {
                    wallet.onboardingEvent(.skip)
                    dyno.close()
                    self.dyno = nil
                    place = .hub
                }, plain: {
                    dyno.close()
                    openDyno(data.cars.firstIndex { $0.config.id == dyno.car.id } ?? carIndex, auto: dyno.run.auto)
                })
                .id(ObjectIdentifier(dyno))
            } else if let tune {
                TuneView(game: tune, art: data.cars[carIndex].art) { closeTune(tune, $0) }
            } else if let flash {
                FlashBarView(game: flash, leave: { closeFlash(flash) }, practiceGo: flashForReal, skip: {
                    wallet.onboardingEvent(.skip)
                    closeFlash(flash)
                    place = .hub
                })
            } else if let rig {
                SuspensionRigView(game: rig, art: data.cars[carIndex].art, leave: { closeRig(rig) }, practiceGo: rigForReal)
            } else if let gearbox {
                GearboxRunView(game: gearbox, leave: { closeGearbox(gearbox) }, practiceGo: gearboxForReal)
            } else {
                switch place {
                case .hub:
                    HubView(data: data, wallet: wallet, open: { spot in
                        switch spot {
                        case .garage: place = .garage
                        case .box: place = .rewards
                        case .track: openTrack()
                        case .settings: place = .settings
                        }
                    }, task: { task in
                        if task.inGarage { place = .garage } else { openCampaign() }
                    })
                case .menu:
                    MenuView(data: data, wallet: wallet, carIndex: $carIndex, mile: $mile, back: { openCampaign() }, start: start)
                case .garage:
                    GarageView(data: data, wallet: wallet, carIndex: $carIndex, stock: { place = .stock }, dyno: openDyno, tune: openTune, flash: openFlash, rig: openRig, gearbox: openGearbox, engine: {
                        engineNode = 0
                        place = .engine
                    }) { place = .hub }
                case .stock:
                    StockView(texts: data.texts, wallet: wallet) { place = .garage }
                case .rewards:
                    RewardsView(texts: data.texts, wallet: wallet) { place = .hub }
                case .settings:
                    SettingsView(texts: data.texts) { place = .hub }
                case .engine:
                    EngineView(
                        data: data, wallet: wallet, carIndex: carIndex, selected: $engineNode, back: { place = .garage }, order: { place = .engineOrder($0, $1) },
                        shop: { place = .engineShop }, swap: swapWork, strip: { openStrip($0, fromShop: false) }
                    )
                case let .engineOrder(nodeId, preselect):
                    EngineOrderView(data: data, wallet: wallet, carIndex: carIndex, nodeId: nodeId, preselect: preselect) { place = .engine }
                case .engineShop:
                    EngineShopView(data: data, wallet: wallet, back: { place = .engine }, swap: swapWork, strip: { openStrip($0, fromShop: true) })
                case let .engineStrip(setup, fromShop):
                    EngineStripView(data: data, wallet: wallet, setup: setup, balance: { openBalance(setup.order, fromShop: fromShop) }) { place = fromShop ? .engineShop : .engine }
                case let .engineBalance(game, fromShop, was, before):
                    let index = data.cars.firstIndex { $0.config.id == game.order.carId }
                    BalanceView(game: game, data: data, wallet: wallet, was: was, before: before, after: index.map(data.built), toDyno: { compare in
                        guard let index else { return }
                        place = fromShop ? .engineShop : .engine
                        openDyno(index, compare: compare)
                    }, leave: { place = fromShop ? .engineShop : .engine }) {
                        wallet.onboardingSeen { $0.mark(.engineLesson) }
                        if !openBalance(game.order, fromShop: fromShop, practice: false) { place = fromShop ? .engineShop : .engine }
                    }
                    .id(ObjectIdentifier(game))
                case .campaign:
                    if let campaign {
                        CampaignView(game: campaign, back: {
                            self.campaign = nil
                            place = .hub
                        }, free: {
                            self.campaign = nil
                            place = .menu
                        }, start: { startDuel(campaign) })
                        .id(ObjectIdentifier(campaign))
                    }
                }
            }
        }
        .accessibilityHidden(infobook != nil)
        .allowsHitTesting(infobook == nil)
        .overlay {
            if let infobook {
                InfobookView(texts: data.texts, copy: infobook.copy, start: infobook.page) { self.infobook = nil }
                    .id(infobook.token)
            } else if let infobookProblem {
                Text(infobookProblem)
                    .font(.custom(FontName.regular, fixedSize: FontSize.small))
                    .foregroundColor(Theme.stateRisk.color)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.panel.color))
                    .accessibilityIdentifier("infobookProblem")
                    .onTapGesture { self.infobookProblem = nil }
            }
        }
        .environment(\.openInfobook, OpenInfobook(allowed: wallet.prologueStep == nil, shown: infobook != nil) { page, index in openInfobook(page, carIndex: index ?? carIndex) })
        .onAppear { Sounds.shared.street(street) }
        .onChange(of: street) { Sounds.shared.street($0) }
        .onChange(of: phase) { now in
            if now == .active {
                wallet.tick()
            } else {
                wallet.save()
                HubState.shared.save()
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

@main
struct GrandGearApp: App {
    @StateObject private var boot = Boot()

    var body: some Scene {
        WindowGroup {
            if let data = boot.data, let wallet = boot.wallet {
                RootView(data: data, wallet: wallet)
            } else {
                FailureText(text: boot.failure)
            }
        }
    }
}
