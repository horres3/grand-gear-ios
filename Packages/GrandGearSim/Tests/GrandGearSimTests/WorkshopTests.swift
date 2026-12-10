import GrandGearSim
import XCTest

final class WorkshopTests: XCTestCase {
    private static let kit = "crank_kit"
    private static let kaze = "kaze_sx2"
    private static let zephyr = "zephyr_37"
    private static let minute: Int64 = 60_000
    private static let hour: Int64 = 60 * minute
    private static let t0: Int64 = 10 * 24 * hour

    private var works: EngineWorksConfig!
    private var config: EconomyConfig!
    private var ops = 0

    override func setUpWithError() throws {
        works = try EngineWorksLoader.fromJson(try SharedData.text("assets/tune/engineworks.json"))
        config = try EconomyData.config()
        config.startCars = [Self.kaze, "apex_ultra", Self.zephyr]
    }

    private func op() -> String {
        ops += 1
        return "op\(ops)"
    }

    private func rich(kits: Int = 9, tier: PartTier = .common) -> Economy {
        let economy = Economy(config)
        for _ in 0..<kits { _ = economy.addPart(op(), Self.kit, tier) }
        _ = economy.addCredits(op(), 20_000)
        return economy
    }

    private func placed(_ result: OrderResult) throws -> WorkOrder {
        guard case .placed(let order) = result else { throw SimError("expected a placed order, got \(result)") }
        return order
    }

    private func allKits(_ economy: Economy) -> Int { PartTier.allCases.map { economy.count(Self.kit, $0) }.reduce(0, +) }

    private func order(_ number: Int, _ carId: String, _ workId: String, _ kind: OrderKind, _ tier: PartTier, _ kits: Int, _ fee: Int, _ durationMs: Int64) -> WorkOrder {
        WorkOrder(number: number, carId: carId, workId: workId, kind: kind, tier: tier, kits: kits, fee: fee, notBeforeMs: Self.t0, durationMs: durationMs)
    }

    func testTheShopRefinesWithoutKits() {
        XCTAssertEqual(works.shop.refineKits, 0)
    }

    func testARefinementNeedsNoKitAndRunsAsACommonOne() throws {
        let economy = rich(kits: 1, tier: .rare)
        let shop = Workshop(works)
        let first = try placed(try shop.order(op(), carId: Self.kaze, workId: "flywheel_light", tier: .rare, nowMs: Self.t0, economy: economy))
        XCTAssertEqual(first.tier, .rare)
        _ = try shop.install(op(), number: first.number, outcome: .blue, nowMs: Self.t0 + Self.hour)
        XCTAssertEqual(allKits(economy), 0)
        let price = try XCTUnwrap(shop.price(Self.kaze, "flywheel_light"))
        XCTAssertEqual([price.kits, price.fee], [0, 100])
        XCTAssertEqual(price.kind, .refine)
        XCTAssertNil(try shop.refusal(Self.kaze, "flywheel_light", tier: .rare, nowMs: Self.t0 + Self.hour, economy: economy))
        XCTAssertEqual(try shop.refusal(Self.kaze, "flywheel_superlight", tier: .common, nowMs: Self.t0 + Self.hour, economy: economy), .noKit)
        let balance = economy.balance
        _ = try shop.order(op(), carId: Self.kaze, workId: "pistons_short", tier: .common, nowMs: Self.t0 + Self.hour, economy: rich())
        let refine = try placed(try shop.order(op(), carId: Self.kaze, workId: "flywheel_light", tier: .rare, nowMs: Self.t0 + Self.hour, economy: economy))
        XCTAssertEqual(refine.tier, .common)
        XCTAssertEqual(refine.kits, 0)
        XCTAssertEqual(try shop.cancel(op(), number: refine.number, nowMs: Self.t0 + Self.hour, economy: economy), .cancelled(refine))
        XCTAssertEqual(economy.balance, balance)
        XCTAssertEqual(allKits(economy), 0)
    }

    func testARefinementOrderedWithAKitBeforeTheUpdateGivesItBackOnCancel() throws {
        let economy = rich(kits: 0)
        let shop = Workshop(works)
        let busy = order(1, Self.kaze, "pistons_light", .new, .common, 1, 800, 2 * Self.hour)
        let old = order(2, Self.kaze, "flywheel_light", .refine, .rare, 1, 100, 15 * Self.minute)
        try shop.restore(WorkshopSnapshot(cars: [Self.kaze: CarEngine(fitted: ["flywheel_light": 0.55])], orders: [busy, old], placed: 2))
        let balance = economy.balance
        XCTAssertEqual(try shop.cancel(op(), number: old.number, nowMs: Self.t0, economy: economy), .cancelled(old))
        XCTAssertEqual(economy.count(Self.kit, .rare), 1)
        XCTAssertEqual(economy.balance, balance + 100)
    }

    func testASavedOrderWithoutAKitRunsAsACommonOne() throws {
        let shop = Workshop(works)
        let refine = order(1, Self.kaze, "flywheel_light", .refine, .epic, 0, 100, 15 * Self.minute)
        try shop.restore(WorkshopSnapshot(cars: [Self.kaze: CarEngine(fitted: ["flywheel_light": 0.55])], orders: [refine], placed: 1))
        XCTAssertEqual(shop.snapshot().orders, [order(1, Self.kaze, "flywheel_light", .refine, .common, 0, 100, 15 * Self.minute)])
    }

    func testTallPistonsAreSoldOnlyForAnAspiratedCar() throws {
        let shop = Workshop(works, aspirated: [Self.zephyr])
        let economy = rich()
        XCTAssertNil(shop.price(Self.kaze, "pistons_tall"))
        XCTAssertEqual(try shop.order(op(), carId: Self.kaze, workId: "pistons_tall", tier: .common, nowMs: Self.t0, economy: economy), .unknownWork)
        let price = try XCTUnwrap(shop.price(Self.zephyr, "pistons_tall"))
        XCTAssertEqual(price.kind, .new)
        XCTAssertEqual([price.kits, price.fee], [1, 800])
        XCTAssertEqual(price.durationMs, 120 * Self.minute)
        let placedOrder = try placed(try shop.order(op(), carId: Self.zephyr, workId: "pistons_tall", tier: .common, nowMs: Self.t0, economy: economy))
        XCTAssertEqual(placedOrder.workId, "pistons_tall")
        XCTAssertEqual(try Workshop(works).order(op(), carId: Self.zephyr, workId: "pistons_tall", tier: .common, nowMs: Self.t0, economy: economy), .unknownWork)
    }

    func testASaveWithTallPistonsOnATurboCarIsRefused() throws {
        let fitted = WorkshopSnapshot(cars: [Self.kaze: CarEngine(fitted: ["pistons_tall": 0.55])])
        let shelved = WorkshopSnapshot(cars: [Self.kaze: CarEngine(shelf: ["pistons_tall": 0.55])])
        let ordered = WorkshopSnapshot(orders: [order(1, Self.kaze, "pistons_tall", .new, .common, 1, 800, 120 * Self.minute)], placed: 1)
        for save in [fitted, shelved, ordered] {
            XCTAssertThrowsError(try Workshop(works, aspirated: [Self.zephyr]).restore(save))
        }
        let own = WorkshopSnapshot(cars: [Self.zephyr: CarEngine(fitted: ["pistons_tall": 0.55])])
        let shop = Workshop(works, aspirated: [Self.zephyr])
        try shop.restore(own)
        XCTAssertEqual(shop.snapshot(), own)
    }
}
