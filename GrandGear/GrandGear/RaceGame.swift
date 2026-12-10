import AVFoundation
import GrandGearSim
import SwiftUI
import UIKit

struct Duel {
    let race: Int
    let opponent: CarConfig
    let opponentTime: Double
    let art: CarArt
    let name: String
    let manualOnly: Bool
}

struct DuelResult {
    let outcome: CampaignOutcome
    let title: String
    let opponentLine: String
    let gapLine: String
    let bonus: String
    let prize: String
    let cooled: Bool

    var won: Bool { outcome.win != nil }

    init(texts: Texts, duel: Duel, time: Double, outcome: CampaignOutcome, carName: (String) -> String, cooled: Bool) {
        self.outcome = outcome
        self.cooled = cooled
        let win = outcome.win
        title = texts.get(win == nil ? "grand_gear_campaign_result_lost" : "grand_gear_campaign_result_won")
        opponentLine = texts.format("grand_gear_campaign_result_opponent", duel.name, CampaignTexts.time(texts, duel.opponentTime))
        let margin = duel.opponentTime - time
        if margin > 0 {
            gapLine = texts.format("grand_gear_campaign_result_faster", texts.number(margin))
        } else if margin < 0 {
            gapLine = texts.format("grand_gear_campaign_result_slower", texts.number(-margin))
        } else {
            gapLine = texts.get("grand_gear_campaign_result_tie")
        }
        bonus = win.map { $0.bonus > 0 ? texts.format("grand_gear_campaign_result_bonus", texts.integer($0.bonus)) : "" } ?? ""
        prize = win.map { RaceRewards.prizeLine(texts, carName: $0.prizeCar.map(carName), box: $0.box) } ?? ""
    }
}

final class RaceGame: ObservableObject {
    private static let keysGraceS = 0.35
    private static let cockpitKey = "cockpitView"

    let data: GameData
    let wallet: Wallet
    let distanceM: Double
    let duel: Duel?
    let scene: RaceScene
    private let openedAt = Date()
    private(set) var sound: EngineSound?
    private var audioWatch: [NSObjectProtocol] = []
    var pendingShift = 0

    @Published var gasHeld = false
    @Published var autoShift: Bool
    @Published var cockpitView: Bool {
        didSet {
            UserDefaults.standard.set(cockpitView, forKey: RaceGame.cockpitKey)
            scene.setCabin(cockpitView)
        }
    }
    @Published private(set) var started = false
    @Published private(set) var result: RaceResult?
    private(set) var reward = 0
    private(set) var boxLine = ""
    private(set) var crossedLine = true
    @Published private(set) var frames = ""
    @Published private(set) var problem: String?
    @Published private(set) var paused = false
    @Published private(set) var duelResult: DuelResult?
    @Published var asking = false {
        didSet { refreshCoach() }
    }
    @Published private(set) var coach: CoachShow?
    @Published var shiftHold = false
    @Published private(set) var hintLine = ""
    @Published private(set) var breakdown: BreakdownCopy?
    @Published var breakdownOpen = false
    private var breakdownRun = 0
    private(set) var lesson: PrologueStep?
    private var resultScene: CoachScene?
    private var resultArg = ""
    private(set) var startMs: Int64 = 0

    static func autoShift(duel: Duel?, lesson: PrologueStep?) -> Bool { lesson != .rematch && !(duel?.manualOnly ?? false) }

    init(data: GameData, wallet: Wallet, distanceM: Double, duel: Duel? = nil, lesson: PrologueStep? = nil) throws {
        self.data = data
        self.wallet = wallet
        self.distanceM = distanceM
        self.duel = duel
        self.lesson = lesson
        autoShift = RaceGame.autoShift(duel: duel, lesson: lesson)
        let screen = UIScreen.main
        let landscape = CGSize(width: Swift.max(screen.bounds.width, screen.bounds.height), height: Swift.min(screen.bounds.width, screen.bounds.height))
        let cabin = UserDefaults.standard.bool(forKey: RaceGame.cockpitKey)
        cockpitView = cabin
        scene = try RaceScene(
            data: data, distanceM: distanceM, duel: duel, cabin: cabin, size: landscape, pixelsPerUnit: landscape.height / RaceScene.viewH * screen.scale, lesson: lesson
        )
        do {
            sound = Preferences.sound ? try EngineSound(folder: data.engineSounds, profile: data.engineProfile, redlineRpm: data.car.engine.redlineRpm) : nil
        } catch {
            problem = "\(error)"
        }
        scene.game = self
        audioWatch = [AVAudioSession.interruptionNotification, .AVAudioEngineConfigurationChange].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                if EngineSound.resumes(after: note) { self?.resumeSound() }
            }
        }
    }

    deinit {
        audioWatch.forEach(NotificationCenter.default.removeObserver)
    }

    var keysArmed: Bool { Date().timeIntervalSince(openedAt) >= RaceGame.keysGraceS }

    var raceInProgress: Bool { started && result == nil }

    var gearsShown: Bool { lesson != .race }

    var autoShown: Bool { lesson == nil }

    var garageNext: Bool { lesson == .race && duelResult?.won != true }

    var point: CoachPoint? {
        guard let lesson, result == nil else { return nil }
        let part = PrologueGuide.part(lesson)
        if shiftHold { return CoachPoint(target: "shiftUp", key: "grand_gear_coach_rematch_pause", part: part, mode: .hint, skip: false) }
        if started { return nil }
        if lesson == .race { return CoachPoint(target: "gas", key: "grand_gear_coach_race_start", part: part, mode: .hint, skip: false) }
        return CoachPoint(target: "shiftUp", key: "grand_gear_coach_rematch_start", part: part, mode: .hint, skip: false)
    }

    func close() {
        gasHeld = false
        paused = true
        sound?.pause()
    }

    private func resumeSound() {
        guard let sound, !paused else { return }
        do {
            try sound.resume()
            problem = nil
        } catch {
            problem = "\(error)"
        }
    }

    var showsFrames: Bool { UserDefaults.standard.bool(forKey: "frameStats") }

    func markStarted() {
        startMs = wallet.now
        started = true
    }

    var rewardLimitKey: String {
        if !crossedLine { return "grand_gear_race_result_no_reward" }
        guard let duelResult else { return "grand_gear_race_result_limit" }
        if RaceRewards.unpaid(duelResult.outcome) { return "grand_gear_heat_unpaid_result" }
        return RaceRewards.earned(duelResult.outcome) ? "grand_gear_race_result_limit" : "grand_gear_race_result_no_reward"
    }

    func coolLeftMs() throws -> Int64 {
        guard let duel else { return 0 }
        return try wallet.campaign.unpaidLeftMs(duel.race, carId: data.car.id, nowMs: wallet.now)
    }

    func hotLeftMs() -> Int64 { wallet.campaign.heat.hotLeftMs(data.car.id, wallet.now) }

    func again() {
        do {
            if let duel, try wallet.campaign.needsWarning(duel.race, carId: data.car.id, nowMs: wallet.now) {
                asking = true
            } else {
                retry()
            }
        } catch {
            problem = "\(error)"
        }
    }

    private func refreshCoach() {
        guard coach == nil else { return }
        if let resultScene {
            coach = CoachShow(resultScene, arg: resultArg)
        } else if asking, ChapterGuide.lessonDue(wallet.onboarding, .heatLine) {
            coach = CoachShow(.heat)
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
        if scene == resultScene {
            wallet.onboardingSeen { ChapterGuide.seenOnResult($0, scene) }
            wallet.storySeen(scene)
            resultScene = nil
        } else if scene == .heat {
            wallet.onboardingSeen { $0.mark(.heatLine) }
        }
        refreshCoach()
    }

    private func showResultScene(_ duel: Duel, _ outcome: CampaignOutcome) throws {
        let config = wallet.campaign.config
        let raceId = config.races[duel.race].id
        let onboarding = wallet.onboarding
        var lost = false
        if case .lost = outcome { lost = true }
        resultScene = ChapterGuide.resultScene(onboarding, raceId: raceId, won: outcome.win != nil)
            ?? MapStories.resultScene(onboarding, raceId: raceId, firstWin: outcome.win?.firstWin == true)
            ?? ClubGuide.lostScene(raceId: raceId, lost: lost)
        let prize = config.races[try config.racesOfMap(try config.mapOfRace(duel.race)).last ?? duel.race].prizeCar
        resultArg = data.cars.first { $0.config.id == prize }?.config.name ?? ""
        refreshCoach()
    }

    func acceptHeat() {
        wallet.acceptHot(data.car.id)
        asking = false
        retry()
    }

    var mapFocus: Int? {
        duelResult?.won == true ? nil : duel?.race
    }

    static let resultSoundS = 0.7
    static let coinsSoundS = 1.8

    static func resultSounds(_ outcome: CampaignOutcome) {
        switch outcome {
        case .won:
            Sounds.shared.play(.win, after: resultSoundS)
            Sounds.shared.play(.cheer, after: resultSoundS)
        case .lost: Sounds.shared.play(.lose, after: resultSoundS)
        default: break
        }
    }

    func finish(_ result: RaceResult, frames: String, log: Result<RunLog, Error> = .success(RunLog()), shifts: ShiftTally = ShiftTally()) {
        let automatic = shifts.auto
        gasHeld = false
        self.frames = showsFrames ? frames : ""
        crossedLine = result.timeFinish != nil
        duelResult = nil
        if let duel, let time = result.timeFinish {
            do {
                let pay = try wallet.finishDuel(duel.race, playerTime: time, opponentTime: duel.opponentTime, carId: data.car.id, startMs: startMs)
                reward = pay.reward
                RaceGame.resultSounds(pay.outcome)
                boxLine = pay.box.map { RewardTexts(texts: data.texts, config: data.economy).raceBox($0) } ?? ""
                let cars = data.cars
                duelResult = DuelResult(
                    texts: data.texts, duel: duel, time: time, outcome: pay.outcome,
                    carName: { id in cars.first { $0.config.id == id }?.config.name ?? id },
                    cooled: pay.outcome.win != nil && wallet.campaign.heat.coolingLeftMs(data.car.id, wallet.now) > 0
                )
                if let lesson {
                    let gap = data.texts.number(PrologueGuide.gapMeters(playerTime: time, opponentTime: duel.opponentTime, finishSpeedMs: result.finishSpeedMs), digits: 1)
                    let ray = data.texts.get("grand_gear_coach_ray")
                    if pay.outcome.win != nil {
                        coach = CoachShow(.win, arg: gap, prologuePart: PrologueGuide.parts)
                    } else {
                        let line = lesson == .race ? data.texts.format("grand_gear_coach_race_lost", gap) : data.texts.get("grand_gear_coach_rematch_lost")
                        hintLine = data.texts.format("grand_gear_coach_says", ray, line)
                    }
                } else {
                    do { try showResultScene(duel, pay.outcome) } catch { problem = "\(error)" }
                }
            } catch {
                reward = 0
                boxLine = ""
                problem = "\(error)"
            }
        } else if crossedLine {
            let pay = wallet.finishRace()
            reward = pay.reward
            boxLine = RewardTexts(texts: data.texts, config: data.economy).raceBox(pay.box)
        } else {
            reward = 0
            boxLine = ""
        }
        if reward > 0 { Sounds.shared.play(.coins, after: RaceGame.coinsSoundS) }
        let car = data.car
        wallet.raceFinished(
            RaceFacts(
                carId: car.id, owned: wallet.economy.owns(car.id), distanceM: distanceM, timeS: result.timeFinish, lesson: lesson != nil, manualUps: shifts.manual,
                lampUps: shifts.onLights, autoUsed: shifts.auto
            ),
            cars: data.progress(wallet.economy.owns)
        )
        self.result = result
        if lesson == nil { startBreakdown(result, log: log, automatic: automatic) }
    }

    private func startBreakdown(_ r: RaceResult, log runLog: Result<RunLog, Error>, automatic: Bool) {
        let log: RunLog
        switch runLog {
        case let .success(value): log = value
        case let .failure(error):
            problem = "\(error)"
            return
        }
        let index = data.carIndex
        let car = data.car
        let id = car.id
        let shares = BreakdownShares(
            ecu: ShareBands.percent(data.flashShare[id] ?? 0),
            gearbox: ShareBands.percent(data.gearShare[id] ?? 0),
            suspension: ShareBands.percent(coerceShare(SuspensionModel.share(car, data.suspension))),
            gearboxLimit: ShareBands.percent(data.gearbox.purpleShare)
        )
        let engine = (try? wallet.workshop.setup(id).quality) ?? [:]
        let now = RunSnapshot(result: r, ecu: shares.ecu, gearbox: shares.gearbox, suspension: shares.suspension, automatic: automatic, engine: engine)
        let before = LastRuns.swap(carId: id, distanceM: distanceM, now)
        let distance = distanceM
        let tune = data.tune
        let gearbox = data.gearbox
        let suspension = data.suspension
        let texts = data.texts
        let rivalTime = duel?.opponentTime
        let lost = rivalTime.map { (r.timeFinish ?? .greatestFiniteMagnitude) >= $0 } ?? false
        let oneMake = duel.map { wallet.campaign.config.races[$0.race].onlyCar != nil } ?? false
        let garage = lost && !r.detonation && !automatic && !oneMake
            ? data.cars.indices.filter { $0 != index && wallet.economy.owns(data.cars[$0].config.id) }.map { (data.cars[$0].config.name, data.built($0)) }
            : []
        breakdownRun += 1
        let token = breakdownRun
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let run: RunBreakdown
            let others: [(name: String, time: Double)]
            do {
                let ceiling = try TuneCeiling.of(car, tune: tune, gearbox: gearbox, suspension: suspension)
                guard let found = try RunBreakdowns.of(car, distanceM: distance, suspension: suspension, log: log, ceiling: ceiling, expectedTime: r.timeFinish) else {
                    throw SimError("run breakdown: the replay did not match the run")
                }
                run = found
                others = try garage.map { name, other in (name: name, time: try KingOddsCalc.run(other, distance: distance, suspension: suspension, onLights: true).time) }
            } catch {
                DispatchQueue.main.async {
                    guard let self, self.breakdownRun == token else { return }
                    self.problem = "\(error)"
                }
                return
            }
            let faster = FasterCar.name(lost: lost, detonation: r.detonation, automatic: automatic, ownLights: run.reference, others: others)
            let note = faster.map { texts.format("grand_gear_breakdown_faster_car", $0) } ?? ""
            let copy = BreakdownCopy(
                texts: texts, view: BreakdownView(run, rivalTime: rivalTime), before: before, now: now, shiftLightRpm: car.shiftLightRpm, shares: shares, note: note
            )
            DispatchQueue.main.async {
                guard let self, self.breakdownRun == token else { return }
                self.breakdown = copy
            }
        }
    }

    private func coerceShare(_ share: Double) -> Double { Swift.min(Swift.max(share, 0), 1) }

    func retry() {
        if let lesson, wallet.prologueStep != lesson {
            self.lesson = nil
            autoShift = true
        }
        hintLine = ""
        shiftHold = false
        breakdownRun += 1
        breakdown = nil
        breakdownOpen = false
        do {
            try scene.restart()
            gasHeld = false
            pendingShift = 0
            started = false
            result = nil
            duelResult = nil
            asking = false
        } catch {
            problem = "\(error)"
        }
    }

    func setActive(_ active: Bool) {
        paused = !active
        if active {
            resumeSound()
            scene.resetClock()
        } else {
            gasHeld = false
            sound?.pause()
        }
    }
}
