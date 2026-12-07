import AVFoundation
import GrandGearSim
import SwiftUI
import UIKit

final class RaceGame: ObservableObject {
    private static let keysGraceS = 0.35
    private static let cockpitKey = "cockpitView"

    let data: GameData
    let wallet: Wallet
    let distanceM: Double
    let scene: RaceScene
    private let openedAt = Date()
    private(set) var sound: EngineSound?
    private var audioWatch: [NSObjectProtocol] = []
    var pendingShift = 0

    @Published var gasHeld = false
    @Published var autoShift = true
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

    init(data: GameData, wallet: Wallet, distanceM: Double) throws {
        self.data = data
        self.wallet = wallet
        self.distanceM = distanceM
        let screen = UIScreen.main
        let landscape = CGSize(width: Swift.max(screen.bounds.width, screen.bounds.height), height: Swift.min(screen.bounds.width, screen.bounds.height))
        let cabin = UserDefaults.standard.bool(forKey: RaceGame.cockpitKey)
        cockpitView = cabin
        scene = try RaceScene(data: data, distanceM: distanceM, cabin: cabin, size: landscape, pixelsPerUnit: landscape.height / RaceScene.viewH * screen.scale)
        do {
            sound = try EngineSound(folder: data.engineSounds, profile: data.engineProfile, redlineRpm: data.car.engine.redlineRpm)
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
        started = true
    }

    func finish(_ result: RaceResult, frames: String) {
        gasHeld = false
        self.frames = showsFrames ? frames : ""
        crossedLine = result.timeFinish != nil
        if crossedLine {
            let pay = wallet.finishRace()
            reward = pay.reward
            boxLine = RewardTexts(texts: data.texts, config: data.economy).raceBox(pay.box)
        } else {
            reward = 0
            boxLine = ""
        }
        self.result = result
    }

    func retry() {
        do {
            try scene.restart()
            gasHeld = false
            pendingShift = 0
            started = false
            result = nil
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
