@testable import GrandGear
import GrandGearSim
import XCTest

final class RaceLeaveTests: XCTestCase {
    private func wallet(_ data: GameData) -> Wallet {
        Wallet(config: data.economy)
    }

    func testLeavingWithTheGasHeldReleasesItAndTheNextRaceStartsWithoutGas() throws {
        var data = try GameData.load(preferredLanguages: ["en"])
        data.carIndex = GameData.carIds.firstIndex(of: "vanguard_v8") ?? 0
        let first = try RaceGame(data: data, wallet: wallet(data), distanceM: Sim.halfMileM)
        first.markStarted()
        first.gasHeld = true
        first.close()
        XCTAssertFalse(first.gasHeld)
        XCTAssertTrue(first.paused)
        for _ in 0..<5 {
            let next = try RaceGame(data: data, wallet: wallet(data), distanceM: Sim.mileM)
            XCTAssertFalse(next.gasHeld)
            XCTAssertFalse(next.raceInProgress)
            XCTAssertNil(next.problem)
            next.close()
        }
    }

    func testGoingToTheBackgroundReleasesTheGasAndPausesTheRace() throws {
        let data = try GameData.load(preferredLanguages: ["ru"])
        let game = try RaceGame(data: data, wallet: wallet(data), distanceM: Sim.halfMileM)
        game.markStarted()
        game.gasHeld = true
        game.setActive(false)
        XCTAssertFalse(game.gasHeld)
        XCTAssertTrue(game.paused)
        game.setActive(true)
        XCTAssertFalse(game.paused)
        XCTAssertFalse(game.gasHeld)
        XCTAssertNil(game.problem)
    }
}
