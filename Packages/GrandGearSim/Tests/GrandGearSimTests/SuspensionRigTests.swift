import GrandGearSim
import XCTest

final class SuspensionRigTests: XCTestCase {
    private static let seeds = 1000

    private final class Bracket {
        var low: Double
        var high: Double
        let rig: SuspensionRigConfig

        init(_ rig: SuspensionRigConfig) {
            self.rig = rig
            low = 0.0
            high = 1.0
        }

        var guess: Double { (low + high) / 2 }

        func narrow(_ at: Double, _ hint: RigHint) {
            switch hint.size {
            case .onPoint:
                low = max(low, at - rig.onPoint)
                high = min(high, at + rig.onPoint)
            case .near:
                if hint.direction < 0 {
                    low = max(low, at - rig.near)
                    high = min(high, at - rig.onPoint)
                } else {
                    low = max(low, at + rig.onPoint)
                    high = min(high, at + rig.near)
                }
            case .far:
                if hint.direction < 0 { high = min(high, at - rig.near) } else { low = max(low, at + rig.near) }
            }
        }
    }

    private func text() throws -> String {
        try SharedData.text("assets/tune/suspensionrig.json")
    }

    private func rig() throws -> SuspensionRigConfig {
        try SuspensionRigLoader.fromJson(try text())
    }

    private func carefulPlayer(_ rig: SuspensionRigConfig, _ seed: Int64, _ tier: PartTier) throws -> Double {
        let run = SuspensionRigRun(rig, seed: seed, tier: tier)
        let spring = Bracket(rig)
        let damper = Bracket(rig)
        while run.launchesLeft > 0 {
            let s = spring.guess
            let d = damper.guess
            let reading = try run.launch(spring: s, damper: d)
            spring.narrow(s, reading.spring)
            damper.narrow(d, reading.damper)
        }
        return try run.share(spring: spring.guess, damper: damper.guess)
    }

    private func mean(_ rig: SuspensionRigConfig, _ tier: PartTier) throws -> Double {
        try (0..<SuspensionRigTests.seeds).reduce(0.0) { $0 + (try carefulPlayer(rig, Int64($1) * 7919 + 13, tier)) } / Double(SuspensionRigTests.seeds)
    }

    func testTheSameSeedAndLaunchesGiveTheSameResult() throws {
        let rig = try rig()
        let launches = [RigLaunch(spring: 0.5, damper: 0.5), RigLaunch(spring: 0.3, damper: 0.6)]
        let a = try SuspensionRigRun.replay(rig, seed: 42, tier: .common, launches: launches, installed: RigLaunch(spring: 0.33, damper: 0.55))
        let b = try SuspensionRigRun.replay(rig, seed: 42, tier: .common, launches: launches, installed: RigLaunch(spring: 0.33, damper: 0.55))
        XCTAssertEqual(a, b)
        let x = try SuspensionRigRun(rig, seed: 42, tier: .common).launch(spring: 0.5, damper: 0.5)
        let y = try SuspensionRigRun(rig, seed: 42, tier: .common).launch(spring: 0.5, damper: 0.5)
        XCTAssertEqual(x, y)
    }

    func testDifferentSeedsMoveTheSweetSpotAndTheSpringOneStaysOnTheSoftHalf() throws {
        let rig = try rig()
        let shares = try (0..<50).map { try SuspensionRigRun(rig, seed: Int64($0), tier: .common).share(spring: 0.3, damper: 0.5) }
        XCTAssertGreaterThan(Set(shares).count, 40)
        for seed in 0..<200 {
            let hint = try SuspensionRigRun(rig, seed: Int64(seed), tier: .epic).launch(spring: 0.5, damper: 0.5).spring
            XCTAssertEqual(hint.direction, -1, "seed \(seed)")
        }
    }

    func testHintsPointToTheSweetSpot() throws {
        let rig = try rig()
        for seed in 0..<100 {
            let probe = SuspensionRigRun(rig, seed: Int64(seed), tier: .epic)
            var best = 0.0
            var bestShare = -1.0
            for i in 0...1000 {
                let share = try probe.share(spring: Double(i) / 1000.0, damper: 0.5)
                if share > bestShare {
                    bestShare = share
                    best = Double(i) / 1000.0
                }
            }
            let run = SuspensionRigRun(rig, seed: Int64(seed), tier: .epic)
            XCTAssertEqual(try run.launch(spring: best + 0.2, damper: 0.5).spring.direction, -1)
            XCTAssertEqual(try run.launch(spring: best + 0.02, damper: 0.5).spring.direction, -1)
            XCTAssertEqual(try run.launch(spring: best - 0.02, damper: 0.5).spring.direction, 1)
            let on = try run.launch(spring: best + 0.002, damper: 0.5).spring
            XCTAssertEqual(on.size, .onPoint)
            XCTAssertEqual(on.direction, 0)
        }
    }

    func testTheShareIsFullOnThePointAndNeverGrowsWithTheMiss() throws {
        let run = SuspensionRigRun(try rig(), seed: 5, tier: .common)
        var best = 0.0
        var at = (0.0, 0.0)
        for i in 0...200 {
            for j in 0...200 {
                let share = try run.share(spring: Double(i) / 200.0, damper: Double(j) / 200.0)
                if share > best {
                    best = share
                    at = (Double(i) / 200.0, Double(j) / 200.0)
                }
            }
        }
        XCTAssertGreaterThan(best, 0.995)
        var last = best
        for step in 1...40 {
            let share = try run.share(spring: min(at.0 + Double(step) * 0.01, 1.0), damper: at.1)
            XCTAssertLessThanOrEqual(share, last)
            last = share
        }
        XCTAssertThrowsError(try run.share(spring: 1.2, damper: 0.5))
    }

    func testAFarMissStillShowsSomePotential() throws {
        let rig = try rig()
        var total = 0.0
        for seed in 0..<200 {
            let share = try SuspensionRigRun(rig, seed: Int64(seed), tier: .common).share(spring: 0.5, damper: 0.5)
            XCTAssertTrue(share > 0.03 && share < 0.30, "seed \(seed) share \(share)")
            total += share
        }
        XCTAssertGreaterThan(total / 200, 0.12)
        XCTAssertThrowsError(try SuspensionRigLoader.fromJson(try text().replacingOccurrences(of: "\"wideWidth\": 0.25", with: "\"wideWidth\": 0.02")))
    }

    func testLaunchesRunOut() throws {
        let rig = try rig()
        let run = SuspensionRigRun(rig, seed: 1, tier: .common)
        XCTAssertEqual(run.launchesTotal, 3)
        for _ in 0..<3 { _ = try run.launch(spring: 0.5, damper: 0.5) }
        XCTAssertEqual(run.launchesLeft, 0)
        XCTAssertThrowsError(try run.launch(spring: 0.5, damper: 0.5))
        XCTAssertEqual(SuspensionRigRun(rig, seed: 1, tier: .rare).launchesTotal, 5)
        XCTAssertEqual(SuspensionRigRun(rig, seed: 1, tier: .epic).launchesTotal, 7)
    }

    func testARarerPartGivesACarefulPlayerABetterResult() throws {
        let rig = try rig()
        let common = try mean(rig, .common)
        let rare = try mean(rig, .rare)
        let epic = try mean(rig, .epic)
        XCTAssertTrue((0.40...0.60).contains(common) && rare >= 0.90 && epic >= 0.97 && epic > rare, "common \(common) rare \(rare) epic \(epic)")
    }

    func testTheFullShareInstallsTheBestSetupAndAWorseOneIsNotBetter() throws {
        let kaze = try SharedData.car("kaze_sx2")
        let cfg = try SharedData.suspension()
        let best = try SuspensionRig.setup(kaze, cfg, share: 1.0, clearanceM: 0.12)
        XCTAssertEqual(best, try SuspensionCheck.shareSetup(kaze, cfg, share: 1.0))
        XCTAssertTrue(try SuspensionRig.better(kaze, cfg, candidate: best))
        var tuned = kaze
        tuned.suspension = try SuspensionRig.setup(kaze, cfg, share: 0.7, clearanceM: 0.12)
        XCTAssertFalse(try SuspensionRig.better(tuned, cfg, candidate: try SuspensionRig.setup(kaze, cfg, share: 0.4, clearanceM: 0.12)))
        XCTAssertFalse(try SuspensionRig.better(kaze, cfg, candidate: kaze.suspension))
        XCTAssertFalse(try SuspensionRig.better(kaze, cfg, candidate: try SuspensionRig.setup(kaze, cfg, share: 1.0, clearanceM: 0.08)))
    }

    func testTheConfigRefusesBrokenNumbers() throws {
        let text = try text()
        func load(_ from: String, _ to: String) throws -> SuspensionRigConfig {
            XCTAssertTrue(text.contains(from), from)
            return try SuspensionRigLoader.fromJson(text.replacingOccurrences(of: from, with: to))
        }
        XCTAssertThrowsError(try load("\"rare\": 5", "\"rare\": 3"))
        XCTAssertThrowsError(try load("\"common\": 3", "\"common\": 0"))
        XCTAssertThrowsError(try load("[0.2, 0.45]", "[0.2, 1.4]"))
        XCTAssertThrowsError(try load("\"onPoint\": 0.005", "\"onPoint\": 1.5"))
        XCTAssertThrowsError(try load("\"springWidth\": 0.025", "\"springWidth\": 0"))
    }
}
