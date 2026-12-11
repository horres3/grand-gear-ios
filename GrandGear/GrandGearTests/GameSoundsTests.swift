@testable import GrandGear
import AVFoundation
import GrandGearSim
import XCTest

final class GameSoundsTests: XCTestCase {
    func testEverySoundOfTheGameIsInTheAppAndPlays() throws {
        let folder = Bundle.main.bundleURL.appendingPathComponent("sounds")
        let hub = ["hub/city_bed"] + (1...4).map { "hub/horn_\($0)" } + (1...3).map { "hub/voices_\($0)" }
        for path in Sfx.allCases.flatMap(\.paths) + hub {
            let player = try AVAudioPlayer(contentsOf: folder.appendingPathComponent(path + ".caf"))
            XCTAssertGreaterThan(player.duration, 0, path)
        }
    }

    func testASoundPlaysOnThePhoneAndTheSwitchSilencesIt() throws {
        defer { UserDefaults.standard.removeObject(forKey: Preferences.soundKey) }
        let sounds = Sounds()
        Preferences.sound = false
        sounds.play(.click)
        XCTAssertTrue(sounds.playing.isEmpty)
        Preferences.sound = true
        sounds.play(.win)
        let win = try XCTUnwrap(sounds.playing.last)
        XCTAssertTrue(win.isPlaying)
        XCTAssertEqual(win.volume, Sfx.win.volume)
        win.stop()
    }

    func testADelayedSoundLeavesTheQueueOnceItPlaysAndALeftScreenDropsIt() throws {
        defer { UserDefaults.standard.removeObject(forKey: Preferences.soundKey) }
        Preferences.sound = true
        let sounds = Sounds()
        sounds.play(.coins, after: 0.05)
        sounds.play(.cheer, after: 0.05)
        XCTAssertEqual(sounds.delayed.count, 2)
        let played = expectation(description: "played")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { played.fulfill() }
        wait(for: [played], timeout: 2)
        XCTAssertTrue(sounds.delayed.isEmpty)
        XCTAssertEqual(sounds.playing.count, 2)
        sounds.play(.win, after: 0.05)
        sounds.cancelDelayed()
        XCTAssertTrue(sounds.delayed.isEmpty)
        sounds.playing.forEach { $0.stop() }
    }

    func testARepeatedSoundReusesAFinishedPlayer() throws {
        defer { UserDefaults.standard.removeObject(forKey: Preferences.soundKey) }
        Preferences.sound = true
        let sounds = Sounds()
        sounds.play(.click)
        let first = try XCTUnwrap(sounds.playing.last)
        sounds.play(.click)
        let second = try XCTUnwrap(sounds.playing.last)
        XCTAssertFalse(first === second)
        XCTAssertEqual(sounds.pooledCount, 2)
        first.stop()
        second.stop()
        sounds.play(.click)
        let third = try XCTUnwrap(sounds.playing.last)
        XCTAssertTrue(third === first || third === second)
        XCTAssertTrue(third.isPlaying)
        XCTAssertEqual(third.currentTime, 0, accuracy: 0.05)
        XCTAssertEqual(sounds.pooledCount, 2)
        XCTAssertEqual(sounds.playing.count, 1)
        third.stop()
    }

    func testTheStreetTimerStopsOnceTheCityHasFadedOut() throws {
        defer { UserDefaults.standard.removeObject(forKey: Preferences.soundKey) }
        Preferences.sound = true
        let sounds = Sounds()
        sounds.street(StreetLevel.indoors)
        XCTAssertTrue(sounds.ticking)
        sounds.street(StreetLevel.silent)
        let quiet = expectation(for: NSPredicate { _, _ in !sounds.ticking }, evaluatedWith: nil)
        wait(for: [quiet], timeout: Double(StreetLevel.fadeS) * 4 + 2)
        sounds.street(StreetLevel.indoors)
        XCTAssertTrue(sounds.ticking)
        Preferences.sound = false
        let muted = expectation(for: NSPredicate { _, _ in !sounds.ticking }, evaluatedWith: nil)
        wait(for: [muted], timeout: 2)
        Preferences.sound = true
        sounds.resume()
        XCTAssertTrue(sounds.ticking)
        sounds.street(StreetLevel.silent)
    }

    func testVolumesAndRewardsFollowAndroid() {
        XCTAssertEqual(Sfx.click.volume, 0.5)
        XCTAssertEqual(Sfx.shift.volume, 0.9)
        XCTAssertEqual(Sfx.tick.volume, 0.4)
        XCTAssertEqual(Sfx.tires.volume, 0.6)
        XCTAssertEqual(Sfx.shift.paths.count, 3)
        XCTAssertEqual(PartTier.allCases.map(Sfx.reward), [.rewardCommon, .rewardRare, .rewardEpic])
    }

    func testTheRaceCuesStartShiftBlowOffAndFinish() {
        var cues = RaceCues(turbo: true)
        XCTAssertEqual(cues.step(started: false, gear: 0, finished: false), [])
        XCTAssertEqual(cues.step(started: true, gear: 0, finished: false), [.start])
        XCTAssertEqual(cues.step(started: true, gear: 1, finished: false), [.shift, .blowoff])
        XCTAssertEqual(cues.step(started: true, gear: 0, finished: false), [.shift])
        XCTAssertEqual(cues.step(started: true, gear: 0, finished: true), [.finish])
        XCTAssertEqual(cues.step(started: true, gear: 0, finished: true), [])
        var plain = RaceCues(turbo: false)
        _ = plain.step(started: true, gear: 0, finished: false)
        XCTAssertEqual(plain.step(started: true, gear: 1, finished: false), [.shift])
    }

    func testTiresSquealOnlyInFirstUnderThrottleAndFadeWithSpeed() {
        XCTAssertEqual(RaceCues.tires(started: true, throttle: true, gear: 0, shifting: false, speedMs: 0), 1)
        XCTAssertEqual(RaceCues.tires(started: true, throttle: true, gear: 0, shifting: false, speedMs: 6), 0.5)
        XCTAssertEqual(RaceCues.tires(started: true, throttle: true, gear: 0, shifting: false, speedMs: 20), 0)
        XCTAssertEqual(RaceCues.tires(started: true, throttle: true, gear: 1, shifting: false, speedMs: 0), 0)
        XCTAssertEqual(RaceCues.tires(started: true, throttle: false, gear: 0, shifting: false, speedMs: 0), 0)
        XCTAssertEqual(RaceCues.tires(started: true, throttle: true, gear: 0, shifting: true, speedMs: 0), 0)
        XCTAssertEqual(RaceCues.tires(started: false, throttle: true, gear: 0, shifting: false, speedMs: 0), 0)
    }

    func testKnockSeverityStartsAtTwoPercentAndIsFullAtThirty() {
        XCTAssertEqual(RaceCues.knockSeverity(0.019), 0)
        XCTAssertEqual(RaceCues.knockSeverity(0.15), 0.5, accuracy: 1e-12)
        XCTAssertEqual(RaceCues.knockSeverity(0.6), 1)
    }

    func testMiniGamesAnswerEachZone() {
        XCTAssertEqual(MiniGameSounds.flash(.red), [.knock])
        XCTAssertEqual(MiniGameSounds.flash(.purple), [.zone])
        XCTAssertEqual(MiniGameSounds.flash(.grey), [.denied])
        XCTAssertEqual(MiniGameSounds.flash(nil), [.denied])
        XCTAssertEqual(MiniGameSounds.balance(.red), [.grind])
        XCTAssertEqual(MiniGameSounds.balance(.grey), [.denied])
        XCTAssertEqual(MiniGameSounds.balance(.blue), [.thump, .zone])
        XCTAssertEqual(MiniGameSounds.gearbox(.grey, wasted: true), [.grind])
        XCTAssertEqual(MiniGameSounds.gearbox(.red, wasted: false), [.grind])
        XCTAssertEqual(MiniGameSounds.gearbox(.purple, wasted: false), [.shift, .zone])
        XCTAssertEqual(MiniGameSounds.gearbox(.grey, wasted: false), [.shift])
    }

    func testTheCityCallsEveryEightToTwentyFiveSeconds() {
        var city = CityAmbience(seed: 7)
        var gaps: [Double] = []
        var since = 0.0
        for _ in 0..<20_000 {
            since += 0.05
            if city.tick(0.05) != nil {
                gaps.append(since)
                since = 0
            }
        }
        XCTAssertGreaterThan(gaps.count, 30)
        XCTAssertTrue(gaps.allSatisfy { $0 >= 8 - 0.05 && $0 <= 25 + 0.05 }, "\(gaps)")
        XCTAssertTrue((0..<50).map { _ in city.pick(4) }.allSatisfy { (0..<4).contains($0) })
    }

    func testTheStreetFadesInHalfASecond() {
        XCTAssertEqual(StreetLevel.approach(0, StreetLevel.indoors, 0.1), 0.2, accuracy: 1e-6)
        XCTAssertEqual(StreetLevel.approach(0.4, StreetLevel.indoors, 0.5), StreetLevel.indoors)
        XCTAssertEqual(StreetLevel.approach(StreetLevel.indoors, StreetLevel.silent, 1), 0)
    }

    func testTheTurboFollowsTheEngineAspiration() throws {
        XCTAssertFalse(try GameData.turbo(carJson: "{\"engine\":{\"aspiration\":\"na\"}}"))
        XCTAssertTrue(try GameData.turbo(carJson: "{\"engine\":{\"aspiration\":\"turbo\"}}"))
        XCTAssertThrowsError(try GameData.turbo(carJson: "{\"engine\":{}}"))
        let data = try GameData.load(preferredLanguages: ["en"])
        XCTAssertEqual(data.cars.map(\.turbo), [true, true, false, true, false])
    }
}
