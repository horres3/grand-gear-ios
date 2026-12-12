import AVFoundation
import GrandGearSim
import UIKit

enum Sfx: CaseIterable {
    case click, denied, coins, coin, boxOpen, rewardCommon, rewardRare, rewardEpic, mergeUp, mergeMiss
    case start, shift, blowoff, knock, tires, finish, win, lose, cheer
    case tick, zone, grind, thump

    var paths: [String] {
        switch self {
        case .click: return ["ui/click"]
        case .denied: return ["ui/denied"]
        case .coins: return ["ui/coins"]
        case .coin: return ["ui/coin"]
        case .boxOpen: return ["ui/box_open"]
        case .rewardCommon: return ["ui/reward_common"]
        case .rewardRare: return ["ui/reward_rare"]
        case .rewardEpic: return ["ui/reward_epic"]
        case .mergeUp: return ["ui/merge_up"]
        case .mergeMiss: return ["ui/merge_miss"]
        case .start: return ["race/start"]
        case .shift: return ["race/shift_1", "race/shift_2", "race/shift_3"]
        case .blowoff: return ["race/blowoff"]
        case .knock: return ["race/knock"]
        case .tires: return ["race/tires"]
        case .finish: return ["race/finish"]
        case .win: return ["race/win"]
        case .lose: return ["race/lose"]
        case .cheer: return ["race/cheer"]
        case .tick: return ["tune/tick"]
        case .zone: return ["tune/zone"]
        case .grind: return ["tune/grind"]
        case .thump: return ["tune/thump"]
        }
    }

    var volume: Float {
        switch self {
        case .tick: return 0.4
        case .click, .denied, .blowoff, .cheer: return 0.5
        case .rewardCommon, .mergeMiss, .start, .tires: return 0.6
        case .coins, .coin, .rewardRare, .mergeUp, .finish, .win, .lose, .zone: return 0.7
        case .boxOpen, .rewardEpic, .knock, .grind: return 0.8
        case .shift, .thump: return 0.9
        }
    }

    static func reward(_ tier: PartTier) -> Sfx {
        switch tier {
        case .common: return .rewardCommon
        case .rare: return .rewardRare
        case .epic: return .rewardEpic
        }
    }
}

struct RaceCues {
    private static let tiresFadeMs = 12.0
    private static let detonationRisk = 0.3
    private static let knockFrom = 0.02

    let turbo: Bool
    private var started = false
    private var gear = 0
    private var finished = false

    init(turbo: Bool) {
        self.turbo = turbo
    }

    mutating func step(started: Bool, gear: Int, finished: Bool) -> [Sfx] {
        var out: [Sfx] = []
        if started && !self.started { out.append(.start) }
        if gear != self.gear {
            out.append(.shift)
            if turbo && gear > self.gear { out.append(.blowoff) }
        }
        if finished && !self.finished { out.append(.finish) }
        self.started = started
        self.gear = gear
        self.finished = finished
        return out
    }

    static func tires(started: Bool, throttle: Bool, gear: Int, shifting: Bool, speedMs: Double) -> Float {
        guard started, throttle, gear == 0, !shifting else { return 0 }
        return Float(Swift.min(Swift.max(1.0 - speedMs / tiresFadeMs, 0), 1))
    }

    static func knockSeverity(_ knockRisk: Double) -> Double {
        knockRisk < knockFrom ? 0 : Swift.min(Swift.max(knockRisk / detonationRisk, 0), 1)
    }
}

enum MiniGameSounds {
    static func flash(_ zone: FlashZone?) -> [Sfx] {
        switch zone {
        case .red: return [.knock]
        case .blue, .purple: return [.zone]
        default: return [.denied]
        }
    }

    static func balance(_ zone: FlashZone) -> [Sfx] {
        switch zone {
        case .red: return [.grind]
        case .grey: return [.denied]
        case .blue, .purple: return [.thump, .zone]
        }
    }

    static func gearbox(_ zone: FlashZone?, wasted: Bool) -> [Sfx] {
        if zone == .red || wasted { return [.grind] }
        if zone == .blue || zone == .purple { return [.shift, .zone] }
        return [.shift]
    }
}

enum CityCue {
    case horn, voices
}

struct CityAmbience {
    private let random: SeedRandom
    private let minGapS: Double
    private let maxGapS: Double
    private var untilNext = 0.0

    init(seed: Int64, minGapS: Double = 8, maxGapS: Double = 25) {
        random = SeedRandom(seed: seed)
        self.minGapS = minGapS
        self.maxGapS = maxGapS
        untilNext = nextGap()
    }

    private func unit() -> Double { Double((try? random.nextInt(bound: 10_000)) ?? 0) / 10_000 }

    private func nextGap() -> Double { minGapS + unit() * (maxGapS - minGapS) }

    func pick(_ count: Int) -> Int { (try? random.nextInt(bound: count)) ?? 0 }

    mutating func tick(_ deltaS: Double) -> CityCue? {
        untilNext -= deltaS
        guard untilNext <= 0 else { return nil }
        untilNext = nextGap()
        return (try? random.nextInt(bound: 3)) == 0 ? .voices : .horn
    }
}

enum StreetLevel {
    static let street: Float = 1
    static let indoors: Float = 0.5
    static let silent: Float = 0
    static let fadeS: Float = 0.5

    static func approach(_ current: Float, _ target: Float, _ deltaS: Float) -> Float {
        let step = deltaS / fadeS
        return current < target ? Swift.min(target, current + step) : Swift.max(target, current - step)
    }
}

final class Sounds {
    static let shared = Sounds()

    private static let bedVolume: Float = 0.35
    private static let hornVolume: Float = 0.3
    private static let voicesVolume: Float = 0.4
    private static let tickS = 0.05

    private let folder: URL
    private var clips: [String: Data] = [:]
    private(set) var playing: [AVAudioPlayer] = []
    private var pool: [String: [AVAudioPlayer]] = [:]
    private var variant = 0
    private var bed: AVAudioPlayer?
    private var city = CityAmbience(seed: .random(in: .min ... .max))
    private var street: Float = 0
    private var target: Float = 0
    private var timer: Timer?
    private(set) var delayed: [DispatchWorkItem] = []
    private var sessionReady = false

    init(folder: URL = Bundle.main.bundleURL.appendingPathComponent("sounds")) {
        self.folder = folder
    }

    private func data(_ path: String) -> Data? {
        if let known = clips[path] { return known }
        guard let loaded = try? Data(contentsOf: folder.appendingPathComponent(path + ".caf")) else {
            NSLog("Sounds: cannot load %@", path)
            return nil
        }
        clips[path] = loaded
        return loaded
    }

    private func start(_ path: String, volume: Float, loops: Bool = false) -> AVAudioPlayer? {
        guard let player = loops ? fresh(path) : pooled(path) else { return nil }
        if !sessionReady {
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
            try? AVAudioSession.sharedInstance().setActive(true)
            sessionReady = true
        }
        player.volume = volume
        player.numberOfLoops = loops ? -1 : 0
        playing.removeAll { !$0.isPlaying }
        player.play()
        if !loops { playing.append(player) }
        return player
    }

    private func fresh(_ path: String) -> AVAudioPlayer? {
        guard let data = data(path) else { return nil }
        return try? AVAudioPlayer(data: data)
    }

    private func pooled(_ path: String) -> AVAudioPlayer? {
        if let free = pool[path]?.first(where: { !$0.isPlaying }) {
            free.currentTime = 0
            return free
        }
        guard let player = fresh(path) else { return nil }
        player.prepareToPlay()
        pool[path, default: []].append(player)
        return player
    }

    var pooledCount: Int { pool.values.reduce(0) { $0 + $1.count } }

    var ticking: Bool { timer != nil }

    func play(_ sfx: Sfx, after delayS: Double = 0) {
        guard Preferences.sound else { return }
        if delayS > 0 {
            var item: DispatchWorkItem?
            item = DispatchWorkItem { [weak self] in
                self?.delayed.removeAll { $0 === item }
                self?.play(sfx)
            }
            guard let item else { return }
            delayed.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + delayS, execute: item)
            return
        }
        let paths = sfx.paths
        variant += 1
        _ = start(paths[variant % paths.count], volume: sfx.volume)
    }

    func play(_ list: [Sfx]) {
        list.forEach { play($0) }
    }

    func cancelDelayed() {
        delayed.forEach { $0.cancel() }
        delayed = []
    }

    func voice(_ sfx: Sfx) -> LoopVoice { LoopVoice(path: sfx.paths[0], sounds: self) }

    fileprivate func loop(_ path: String, volume: Float) -> AVAudioPlayer? { start(path, volume: volume, loops: true) }

    func street(_ level: Float) {
        cancelDelayed()
        target = level
        resume()
    }

    func resume() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Sounds.tickS, repeats: true) { [weak self] _ in self?.update(Sounds.tickS) }
    }

    private func update(_ deltaS: Double) {
        street = StreetLevel.approach(street, target, Float(deltaS))
        let on = Preferences.sound
        let volume = on ? street * Sounds.bedVolume : 0
        if volume > 0 {
            if bed == nil { bed = start("hub/city_bed", volume: volume, loops: true) }
            bed?.volume = volume
        } else if let bed {
            bed.stop()
            self.bed = nil
        }
        if !on || (street == 0 && target == 0) {
            timer?.invalidate()
            timer = nil
            return
        }
        guard street > 0 else { return }
        switch city.tick(deltaS) {
        case .horn: _ = start("hub/horn_\(city.pick(4) + 1)", volume: Sounds.hornVolume * street)
        case .voices: _ = start("hub/voices_\(city.pick(3) + 1)", volume: Sounds.voicesVolume * street)
        case nil: break
        }
    }
}

final class LoopVoice {
    private let path: String
    private let sounds: Sounds
    private var player: AVAudioPlayer?

    fileprivate init(path: String, sounds: Sounds) {
        self.path = path
        self.sounds = sounds
    }

    deinit {
        player?.stop()
    }

    func set(_ volume: Float) {
        guard Preferences.sound, volume > 0 else { return stop() }
        if let player { player.volume = volume } else { player = sounds.loop(path, volume: volume) }
    }

    func stop() {
        player?.stop()
        player = nil
    }
}

enum Buzz {
    private static let motor = UIImpactFeedbackGenerator(style: .heavy)

    static func pulse(_ intensity: CGFloat) {
        guard Preferences.vibration else { return }
        motor.impactOccurred(intensity: intensity)
    }
}
