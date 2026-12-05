import GrandGearSim
import SwiftUI
import UIKit

final class RaceGame: ObservableObject {
    let data: GameData
    let scene: RaceScene
    private(set) var sound: EngineSound?
    var pendingShift = 0

    @Published var gasHeld = false
    @Published var autoShift = true
    @Published private(set) var started = false
    @Published private(set) var result: RaceResult?
    @Published private(set) var frames = ""
    @Published private(set) var problem: String?
    @Published private(set) var paused = false

    init(data: GameData) throws {
        self.data = data
        let screen = UIScreen.main
        let landscape = CGSize(width: Swift.max(screen.bounds.width, screen.bounds.height), height: Swift.min(screen.bounds.width, screen.bounds.height))
        scene = try RaceScene(data: data, size: landscape, pixelsPerUnit: landscape.height / RaceScene.viewH * screen.scale)
        do {
            sound = try EngineSound(folder: data.engineSounds, profile: data.engineProfile, redlineRpm: data.car.engine.redlineRpm)
        } catch {
            problem = "\(error)"
        }
        scene.game = self
    }

    var showsFrames: Bool { UserDefaults.standard.bool(forKey: "frameStats") }

    func markStarted() {
        started = true
    }

    func finish(_ result: RaceResult, frames: String) {
        gasHeld = false
        self.frames = showsFrames ? frames : ""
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
        if active {
            do {
                try sound?.resume()
            } catch {
                problem = "\(error)"
            }
            scene.resetClock()
        } else {
            gasHeld = false
            sound?.pause()
        }
        paused = !active
    }
}
