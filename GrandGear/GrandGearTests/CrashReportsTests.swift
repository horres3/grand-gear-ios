@testable import GrandGear
import XCTest

final class CrashReportsTests: XCTestCase {
    func testTheEmptyReporterAcceptsEverything() {
        let reports: CrashReports = NoCrashReports()
        reports.setEnabled(false)
        reports.key(ReportKeys.screen, "x")
        reports.nonFatal("x")
    }

    func testTheKeysAreAndroidsKeys() {
        XCTAssertEqual([ReportKeys.screen, ReportKeys.car, ReportKeys.distance, ReportKeys.view, ReportKeys.campaignRace], ["screen", "car", "distance_m", "view", "campaign_race"])
    }
}
