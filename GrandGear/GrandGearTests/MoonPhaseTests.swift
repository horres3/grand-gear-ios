@testable import GrandGear
import XCTest

final class MoonPhaseTests: XCTestCase {
    private func utc(_ text: String) -> Int64 { Int64((ISO8601DateFormatter().date(from: text)!.timeIntervalSince1970 * 1000).rounded()) }

    func testTheReferenceNewMoonHasAgeZero() {
        XCTAssertEqual(MoonPhase.ageDays(utc("2000-01-06T18:14:00Z")), 0, accuracy: 1e-9)
        XCTAssertEqual(MoonPhase.illumination(utc("2000-01-06T18:14:00Z")), 0, accuracy: 1e-9)
    }

    func testTheFullMoonOfNovember2026IsAlmostFullyLit() {
        XCTAssertGreaterThan(MoonPhase.illumination(utc("2026-11-24T15:00:00Z")), 0.97)
    }

    func testTheFourteenthOfNovember2026IsAWaxingCrescent() {
        let now = utc("2026-11-14T12:00:00Z")
        XCTAssertEqual(MoonPhase.ageDays(now), 4.6, accuracy: 0.2)
        XCTAssertEqual(MoonPhase.illumination(now), 0.22, accuracy: 0.03)
        XCTAssertTrue(MoonPhase.waxing(now))
    }

    func testTheSouthernHemisphereSeesTheDiskMirrored() {
        let waxing = utc("2026-11-14T12:00:00Z")
        let waning = utc("2026-11-30T12:00:00Z")
        XCTAssertTrue(MoonPhase.litOnRight(waxing, northern: true))
        XCTAssertFalse(MoonPhase.litOnRight(waxing, northern: false))
        XCTAssertFalse(MoonPhase.litOnRight(waning, northern: true))
        XCTAssertTrue(MoonPhase.litOnRight(waning, northern: false))
    }

    func testDatesBeforeTheReferenceStillGiveAnAgeInsideTheMonth() {
        let age = MoonPhase.ageDays(utc("1999-12-01T00:00:00Z"))
        XCTAssertTrue(age >= 0 && age < MoonPhase.synodicDays)
    }
}
