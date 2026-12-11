import Foundation
import GrandGearSim

struct RacePay {
    let reward: Int
    let box: BoxGrant
}

struct DuelPay {
    let outcome: CampaignOutcome
    let reward: Int
    let box: BoxGrant?
}

final class Wallet: ObservableObject {
    static let saveKey = "save"
    static let rejectedKey = "saveRejected"

    let economy: Economy
    let campaign: Campaign
    let workshop: Workshop
    let time: GameTime
    private let store: UserDefaults
    private var opSeq = 0
    private(set) var onboarding: Onboarding?
    private(set) var cars: [String: CarSave] = [:]
    let achievementRules: AchievementRules
    private(set) var achievements = AchievementState.empty
    private var carProgress: [CarProgress] = []

    init(
        config: EconomyConfig, campaign: CampaignConfig, works: EngineWorksConfig, aspirated: Set<String> = [], achievements: AchievementConfig, time: GameTime,
        store: UserDefaults, seed: Int64, newGame: Onboarding = .start, cars check: ([String: CarSave], Workshop) throws -> Void = { _, _ in }
    ) {
        self.time = time
        self.store = store
        economy = Economy(config, seed: seed)
        self.campaign = Campaign(campaign)
        workshop = Workshop(works, aspirated: aspirated)
        achievementRules = AchievementRules(config: achievements)
        onboarding = newGame
        if let text = store.string(forKey: Wallet.saveKey), !text.isEmpty {
            do {
                let saved = try GameSave.decode(text)
                let shop = Workshop(works, aspirated: aspirated)
                try shop.restore(saved.workshop ?? WorkshopSnapshot())
                try check(saved.cars, shop)
                if let progress = saved.campaign { try Campaign(campaign).restore(progress) }
                try economy.restore(saved.economy)
                if let progress = saved.campaign { try self.campaign.restore(progress) }
                try workshop.restore(saved.workshop ?? WorkshopSnapshot())
                opSeq = saved.opSeq
                onboarding = saved.onboarding
                cars = saved.cars
                self.achievements = saved.achievements ?? .empty
            } catch {
                NSLog("GameSave: the save is set aside: %@", "\(error)")
                onboarding = nil
                store.set(text, forKey: Wallet.freeRejectedKey(store))
            }
        }
        economy.tick(time.nowMs())
        self.campaign.heat.tick(time.nowMs())
    }

    static func freeRejectedKey(_ store: UserDefaults) -> String {
        var key = rejectedKey
        var n = 0
        while store.object(forKey: key) != nil {
            n += 1
            key = "\(rejectedKey)-\(n)"
        }
        return key
    }

    var now: Int64 { time.nowMs() }

    var today: Int64 { Days.index(now) }

    var balance: Int { economy.balance }

    var nextRaceReward: Int { economy.nextRaceReward(today, economy.config.freeRaceReward) }

    var raceRewardsLeft: Int { economy.raceRewardsLeft(today) }

    func nextOp(_ kind: String) -> String {
        defer { opSeq += 1 }
        return "\(kind)-\(opSeq)"
    }

    func save() {
        do {
            store.set(try GameSave.encode(SaveState(opSeq: opSeq, economy: economy.snapshot(), cars: cars, campaign: campaign.snapshot(), onboarding: onboarding, achievements: achievements, workshop: workshop.snapshot())), forKey: Wallet.saveKey)
        } catch {
            NSLog("GameSave: the save is not written: %@", "\(error)")
        }
    }

    var prologueStep: PrologueStep? { onboarding.flatMap { $0.inPrologue ? $0.step : nil } }

    func onboardingEvent(_ event: PrologueEvent) {
        guard let now = onboarding else { return }
        let next = now.on(event)
        guard next != now else { return }
        objectWillChange.send()
        onboarding = next
        save()
    }

    func carsChanged(_ data: GameData, save write: Bool = true) {
        carsChanged(data.carSaves(), progress: data.progress(economy.owns), save: write)
    }

    func carsChanged(_ next: [String: CarSave], progress: [CarProgress]? = nil, save write: Bool = true) {
        cars = next
        if let progress { carProgress = progress }
        achieve { $0 }
        if write { save() }
    }

    var achievementFacts: ProgressFacts {
        ProgressFacts(
            kingsWon: campaign.snapshot().won,
            cars: carProgress.map {
                CarProgress(carId: $0.carId, owned: economy.owns($0.carId), ecuPercent: $0.ecuPercent, gearPercent: $0.gearPercent, suspensionPercent: $0.suspensionPercent)
            },
            epicParts: Garage.parts(economy.config).reduce(0) { $0 + economy.count($1.id, .epic) }
        )
    }

    var achievementProgress: [AchievementProgress] { achievementRules.progress(achievements, achievementFacts) }

    private func achieve(_ change: (AchievementState) -> AchievementState) {
        achievements = change(achievements).earn(achievementRules.derived(achievementFacts))
    }

    func raceFinished(_ race: RaceFacts, cars progress: [CarProgress]) {
        carProgress = progress
        change { _ in achieve { achievementRules.race($0, race) } }
    }

    func flashEnded(_ outcome: FlashOutcome) {
        change { _ in achieve { achievementRules.flash($0, outcome) } }
    }

    func gearboxEnded(_ hits: [FlashZone], shifts: Int) {
        change { _ in achieve { achievementRules.gearbox($0, hits: hits, shifts: shifts) } }
    }

    func onboardingSeen(_ change: (Onboarding) -> Onboarding) {
        guard let now = onboarding else { return }
        let next = change(now)
        guard next != now else { return }
        objectWillChange.send()
        onboarding = next
        save()
    }

    func storySeen(_ scene: CoachScene) {
        let next = MapStories.seen(onboarding, scene)
        guard next != onboarding else { return }
        onboarding = next
        save()
    }

    func clubSeen() {
        let next = ClubGuide.seen(onboarding)
        guard next != onboarding else { return }
        onboarding = next
        save()
    }

    func giveRayGear() -> GiftResult? {
        guard let now = onboarding, !now.seen(.gearGift), let gear = economy.config.parts.first(where: { $0.slot == "gearbox" }) else { return nil }
        objectWillChange.send()
        let result = economy.giftPart(nextOp("ray-gear"), gear.id, .common)
        onboarding = now.mark(.gearGift)
        save()
        return result
    }

    func tick() {
        objectWillChange.send()
        economy.tick(now)
        campaign.heat.tick(now)
    }

    private func change<T>(_ operation: (Int64) throws -> T) rethrows -> T {
        objectWillChange.send()
        let now = self.now
        economy.tick(now)
        let result = try operation(now)
        save()
        return result
    }

    func buy(_ opId: String, carId: String, partId: String) -> BuyResult {
        change { _ in economy.buy(opId, carId, partId) }
    }

    func spend(carId: String, partId: String, tier: PartTier? = nil) -> SpendResult {
        change { _ in economy.spend(nextOp("spend"), carId, partId, tier) }
    }

    func lowestTier(_ partId: String) -> PartTier? {
        PartTier.allCases.first { economy.count(partId, $0) > 0 }
    }

    private func shopRaceFinished(_ now: Int64) {
        if !workshop.orderList.isEmpty { _ = workshop.raceFinished(nextOp("shop-race"), nowMs: now) }
    }

    func orderWork(carId: String, workId: String, tier: PartTier) -> OrderResult {
        change { now in (try? workshop.order(nextOp("shop-order"), carId: carId, workId: workId, tier: tier, nowMs: now, economy: economy)) ?? .needsUpdate }
    }

    func cancelWork(_ number: Int) -> CancelResult {
        change { now in (try? workshop.cancel(nextOp("shop-cancel"), number: number, nowMs: now, economy: economy)) ?? .unknownOrder }
    }

    func markStripped(_ nodeId: String) {
        guard !workshop.stripped(nodeId) else { return }
        change { _ in _ = workshop.markStripped(nodeId) }
    }

    func installWork(_ number: Int, _ outcome: FitOutcome) -> InstallResult {
        change { now in (try? workshop.install(nextOp("shop-install"), number: number, outcome: outcome, nowMs: now)) ?? .unknownOrder }
    }

    func useExtraTry() -> Bool {
        change { _ in economy.useConsumable(nextOp("extra-try"), .extraTry) }
    }

    func swapWork(_ number: Int) throws -> InstallResult {
        let before = workshop.snapshot()
        do {
            return try change { now in try workshop.swap(nextOp("shop-swap"), number: number, nowMs: now) }
        } catch {
            do { try workshop.restore(before) } catch let undo { throw SimError("\(error); \(undo)") }
            throw error
        }
    }

    func finishRace() -> RacePay {
        change { now in
            shopRaceFinished(now)
            let today = Days.index(now)
            let box = economy.grantRaceBox(nextOp("race-box"), today, now)
            return RacePay(reward: economy.rewardRace(nextOp("race"), economy.config.freeRaceReward, today), box: box)
        }
    }

    func finishDuel(_ race: Int, playerTime: Double, opponentTime: Double, carId: String, startMs: Int64) throws -> DuelPay {
        objectWillChange.send()
        let now = self.now
        economy.tick(now)
        let today = Days.index(now)
        let outcome = try campaign.finish(race, playerTime: playerTime, opponentTime: opponentTime, economy: economy, carId: carId, startMs: startMs, nowMs: now)
        shopRaceFinished(now)
        let box = RaceRewards.earned(outcome) ? economy.grantRaceBox(nextOp("race-box"), today, now) : nil
        let reward = GrandGearSim.RacePay.duel(economy, nextOp("race"), outcome, campaign.config.races[race], today)
        if race == 0, let now = onboarding { onboarding = now.on(outcome.win == nil ? .raceLost : .raceWon) }
        achieve { $0 }
        save()
        return DuelPay(outcome: outcome, reward: reward, box: box)
    }

    func acceptHot(_ carId: String) {
        change { now in campaign.heat.accept(carId, now) }
    }

    func carArrived() {
        change { _ in campaign.carArrived() }
    }

    func claimDaily() -> DailyResult {
        change { now in economy.claimDaily(nextOp("daily"), Days.index(now), now) }
    }

    func openBox(_ slot: Int) -> BoxOpenResult {
        change { now in economy.openBox(nextOp("box"), slot, now) }
    }

    func assemble(_ partId: String) -> AssembleResult {
        change { _ in economy.assemble(nextOp("assemble"), partId) }
    }

    func startMerge(_ partId: String, _ tier: PartTier) -> MergeResult {
        change { now in economy.startMerge(nextOp("merge-start"), partId, tier, now) }
    }

    func merge(_ partId: String, _ tier: PartTier, _ zone: MergeZone) -> MergeResult {
        change { now in
            let result = economy.merge(nextOp("merge"), partId, tier, zone, now)
            switch result {
            case let .merged(_, merged, _): achieve { achievementRules.merge($0, zone, merged) }
            case .missed: achieve { achievementRules.merge($0, zone, nil) }
            default: break
            }
            return result
        }
    }
}

struct RewardLine {
    let text: String
    let paid: Bool

    init(texts: Texts, amount: Int, limitKey: String) {
        paid = amount > 0
        text = paid ? texts.plural("grand_gear_common_reward_credits", amount) : texts.get(limitKey)
    }
}

struct BuyOffer {
    let part: PartDef
    let opId: String
    let name: String
    let desc: String
    let price: String
    let balance: String
    let after: String?
    let missing: String?
    let stock: String
    let hint: Bool

    var canBuy: Bool { missing == nil }

    init(texts: Texts, wallet: Wallet, carId: String, part: PartDef, hint: Bool) {
        self.part = part
        self.hint = hint
        opId = wallet.nextOp("buy")
        name = texts.get(part.nameKey)
        desc = texts.get(part.descKey)
        price = texts.integer(part.price)
        balance = texts.integer(wallet.balance)
        let short = part.price - wallet.balance
        let have = wallet.economy.count(carId, part.id)
        if short > 0 {
            after = nil
            missing = texts.plural("grand_gear_garage_buy_missing", short)
            stock = String(have)
        } else {
            after = texts.integer(wallet.balance - part.price)
            missing = nil
            stock = "\(have) > \(have + 1)"
        }
    }
}

enum Garage {
    static let tuningSlots: Set<String> = ["ecu", "gearbox", "suspension"]
    static let badgeLimit = 99

    static func parts(_ config: EconomyConfig) -> [PartDef] {
        config.parts.filter { tuningSlots.contains($0.slot) }
    }

    static func shown(_ have: Int) -> String {
        have > badgeLimit ? "\(badgeLimit)+" : String(have)
    }

    static func spending(_ have: Int) -> String { "\(have) > \(have - 1)" }

    static func specs(_ texts: Texts, _ car: CarConfig) -> [(label: String, value: String)] {
        let torque = car.engine.torqueCurve.map(\.nm).max() ?? 0
        return [
            (texts.get("grand_gear_garage_stats_mass_label"), texts.format("grand_gear_garage_stats_mass_value", String(Int(car.body.massKg)))),
            (texts.get("grand_gear_garage_stats_drivetrain_label"), car.body.drivetrain.rawValue),
            (texts.get("grand_gear_garage_stats_gears_label"), String(car.transmission.gearRatios.count)),
            (texts.get("grand_gear_garage_stats_redline_label"), texts.format("grand_gear_garage_stats_redline_value", String(Int(car.engine.redlineRpm)))),
            (texts.get("grand_gear_garage_stats_torque_label"), texts.format("grand_gear_garage_stats_torque_value", String(Int(torque)))),
        ]
    }
}
