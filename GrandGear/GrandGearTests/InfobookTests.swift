@testable import GrandGear
import GrandGearSim
import SwiftUI
import XCTest

final class InfobookTests: XCTestCase {
    private var data: GameData!
    private var pagesJson: String!

    override func setUpWithError() throws {
        data = try GameData.load(preferredLanguages: ["ru"])
        let url = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil)).appendingPathComponent("infobook/pages.json")
        pagesJson = try String(contentsOf: url, encoding: .utf8)
    }

    private func car(_ id: String) throws -> CarConfig {
        try XCTUnwrap(data.cars.first { $0.config.id == id }).config
    }

    func testTheBookHoldsEightPagesInTheOrderOfThePlayersPath() throws {
        let pages = try InfobookLoader.parse(pagesJson)
        XCTAssertEqual(pages.map(\.page), [.start, .shifting, .ecu, .gearbox, .suspension, .parts, .campaign, .breakdown])
        XCTAssertTrue(pages.allSatisfy { (1...InfobookPageSpec.maxLines).contains($0.lineKeys.count) })
        XCTAssertEqual(Set(pages.map(\.figure)), Set(InfoFigure.allCases))
        XCTAssertEqual(data.infobook.map(\.page), pages.map(\.page))
    }

    func testABookWithoutAPageOrWithAPageTwiceIsRefused() {
        XCTAssertThrowsError(try InfobookLoader.parse(pagesJson.replacingOccurrences(of: "\"id\": \"parts\"", with: "\"id\": \"ecu\"")))
        XCTAssertThrowsError(try InfobookLoader.parse(pagesJson.replacingOccurrences(of: "\"figure\": \"tiers\"", with: "\"figure\": \"wheels\"")))
    }

    func testTheShiftingPageOfTheHorizonShowsItsOwnLampAndLimiter() throws {
        let lamps = InfobookFacts.lamps(try car("horizon_gtx"), data.shiftLights)
        XCTAssertEqual(lamps.rpm.last, 7500)
        XCTAssertEqual(lamps.limiter, 8000)
        XCTAssertEqual(lamps.rpm.count, 3)
        XCTAssertTrue(zip(lamps.rpm, lamps.rpm.dropFirst()).allSatisfy { $0 < $1 })
    }

    func testTheShiftingPageOfTheKazeShowsTheLampsOfThePrd() throws {
        let lamps = InfobookFacts.lamps(try car("kaze_sx2"), data.shiftLights)
        XCTAssertEqual(lamps.rpm, [6100, 6350, 6600])
        XCTAssertEqual(lamps.limiter, 7200)
        XCTAssertEqual(lamps.auto, 6984)
    }

    func testTheStockKazeRunsTheHalfMileLikeThePrdSaysAndLikeTheBreakdownReference() throws {
        let kaze = try car("kaze_sx2")
        let lamps = try XCTUnwrap(try InfobookFacts.byLamps(kaze, Sim.halfMileM, data.suspension).timeFinish)
        let auto = try XCTUnwrap(try InfobookFacts.automatic(kaze, Sim.halfMileM, data.suspension).timeFinish)
        XCTAssertEqual(lamps, 22.050, accuracy: 0.001)
        XCTAssertEqual(auto, 22.321, accuracy: 0.001)
        var log = RunLog()
        for _ in 0..<4000 { try log.add(throttle: 1.0, shift: 0, autoShift: true) }
        let ceiling = try TuneCeiling.of(kaze, tune: data.tune, gearbox: data.gearbox, suspension: data.suspension)
        let breakdown = try XCTUnwrap(try RunBreakdowns.of(kaze, distanceM: Sim.halfMileM, suspension: data.suspension, log: log, ceiling: ceiling))
        XCTAssertEqual(breakdown.reference, lamps, accuracy: 1e-9)
    }

    func testTheSixtyFeetAtTheSuspensionLimitIsShorterThanNow() throws {
        var kaze = try car("kaze_sx2")
        let now = try XCTUnwrap(try InfobookFacts.byLamps(kaze, Sim.halfMileM, data.suspension).time60ft)
        kaze.suspension = try SuspensionCheck.shareSetup(kaze, data.suspension, share: 1.0)
        let limit = try XCTUnwrap(try InfobookFacts.sixtyFeet(kaze, data.suspension))
        XCTAssertEqual(now, 2.73, accuracy: 0.005)
        XCTAssertEqual(limit, 2.58, accuracy: 0.005)
    }

    func testEveryBreakdownLineOpensThePageAboutIt() {
        XCTAssertEqual(InfobookFacts.pageOf(.gas(seconds: 0.2)), .start)
        XCTAssertEqual(InfobookFacts.pageOf(.shift(seconds: 0.1, fromGear: 1, rpm: 7200, limiterS: 0.25, reachedGear: true)), .shifting)
        XCTAssertEqual(InfobookFacts.pageOf(.auto(seconds: 0.3, shifts: 4)), .shifting)
        XCTAssertEqual(InfobookFacts.pageOf(.downshift(seconds: 0.1, count: 1)), .shifting)
        XCTAssertEqual(InfobookFacts.pageOf(.knock(seconds: 1.3)), .ecu)
        XCTAssertEqual(InfobookFacts.pageOf(.part(seconds: 0.8, part: .ecu, time60From: nil, time60To: nil)), .ecu)
        XCTAssertEqual(InfobookFacts.pageOf(.part(seconds: 0.2, part: .gearbox, time60From: nil, time60To: nil)), .gearbox)
        XCTAssertEqual(InfobookFacts.pageOf(.part(seconds: 0.5, part: .suspension, time60From: 2.73, time60To: 2.58)), .suspension)
        XCTAssertEqual(InfobookFacts.pageOf(nil), .breakdown)
    }

    func testTheCopyCarriesTheNumbersOfTheKaze() throws {
        let kaze = try XCTUnwrap(data.cars.firstIndex { $0.config.id == "kaze_sx2" })
        let copy = try InfobookCopy(data: data, campaign: Campaign(data.campaign), carIndex: kaze)
        XCTAssertEqual(copy.pages.map(\.name), ["Старт и заезд", "Переключения", "Прошивка ЭБУ", "Обкатка коробки", "Стенд подвески", "Детали и слияние", "Кампания и остывание", "Разбор заезда"])
        XCTAssertEqual(copy.carChip, "Kaze SX-2 · числа этой машины")
        XCTAssertEqual(copy.lampRpm, ["6100", "6350", "6600"])
        XCTAssertEqual(copy.limiterText, "ОТСЕЧКА 7200")
        XCTAssertEqual(copy.halfLampsTime, "22,05 с")
        XCTAssertEqual(copy.halfAutoTime, "22,32 с")
        XCTAssertEqual(copy.splitTimes.last, "22,05 с")
        XCTAssertEqual(copy.sixtyNow, "60 футов сейчас: 2,73 с")
        XCTAssertEqual(copy.sixtyAtLimit, "На пределе: 2,58 с")
        XCTAssertEqual(copy.mergeText, "5 > 1")
        XCTAssertEqual(copy.kingNames.first, "Король двора")
        XCTAssertEqual(copy.flashZones.filter { $0 == .purple }.count, 1)
        XCTAssertTrue(copy.pages.allSatisfy { !$0.lead.contains("{") && $0.lines.allSatisfy { !$0.contains("{") } })
    }

    @MainActor
    func testEveryPageDrawsInBothLanguages() throws {
        for language in ["ru", "en"] {
            let data = try GameData.load(preferredLanguages: [language])
            let copy = try InfobookCopy(data: data, campaign: Campaign(data.campaign), carIndex: 0)
            for page in copy.pages {
                let view = InfobookView(texts: data.texts, copy: copy, start: page.spec.page) {}
                    .frame(width: Board.w, height: Board.h)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.uiImage)
                let shot = XCTAttachment(image: image)
                shot.name = "\(language)-book-\(page.spec.page)"
                shot.lifetime = .keepAlways
                add(shot)
            }
        }
    }
}
