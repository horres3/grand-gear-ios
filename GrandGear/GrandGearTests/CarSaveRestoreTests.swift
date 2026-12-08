@testable import GrandGear
import GrandGearSim
import XCTest

final class CarSaveRestoreTests: XCTestCase {
    private static let android = #"{"version":1,"opSeq":40,"economy":{"balance":500,"parts":{"final_drive_gear":[1,0,0]},"shards":{},"consumables":{},"owned":["kaze_sx2","apex_ultra"],"seed":"7","dailyClaims":5,"claimedDay":-1,"shardsGiven":4,"raceDay":-1,"racesToday":0,"mergeReadyAtMs":0,"boxes":[null,null,null,null],"boxQueue":[],"boxesGranted":0,"bronzeDay":-1},"cars":{"apex_ultra":{"flash":0.0,"fuel":[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0],"ignition":[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0],"suspension":[37900.0,3800.0,0.135],"gear":0.5},"horizon_gtx":{"flash":0.0,"fuel":[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0],"ignition":[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0],"suspension":[38900.0,3900.0,0.12],"gear":0.0},"kaze_sx2":{"flash":0.5,"fuel":[1.0,1.0013,1.0026,1.0039,1.0052,1.0065,1.0078,1.0091,1.0104,1.0117,1.013,1.0143,1.0156,1.0169,1.0182,1.0195,1.0208,1.0221,1.0234,1.0247,1.026,1.0273,1.0286,1.0299,1.0312,1.0325,1.0338,1.0351,1.0364,1.0377,1.039,1.0403,1.0416,1.0429,1.0442,1.0455,1.0468,1.0481,1.0493999999999999,1.0507,1.052,1.0533,1.0546,1.0559,1.0572,1.0585,1.0598,1.0611,1.0624,1.0637,1.065,1.0663,1.0676,1.0689,1.0702,1.0715,1.0728,1.0741,1.0754,1.0767,1.078,1.0793,1.0806,1.0819],"ignition":[0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97,0.97],"suspension":[19122.36,3408.63,0.1],"gear":0.3},"vanguard_v8":{"flash":0.0,"fuel":[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0],"ignition":[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0],"suspension":[45400.0,4500.0,0.12],"gear":0.0},"zephyr_37":{"flash":0.0,"fuel":[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0],"ignition":[1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0,1.0],"suspension":[38400.0,3800.0,0.12],"gear":0.0}}}"#

    private static let gears: [String: [UInt64]] = [
        "kaze_sx2": [0x40099c432ca57a79, 0x3ffd851eb851eb85, 0x3ff45c91d14e3bcd, 0x3feef1a9fbe76c8b, 0x3fe849ba5e353f7d, 0x400f7ced916872b0],
        "apex_ultra": [0x400cc7ae147ae148, 0x4002a4dd2f1a9fbe, 0x3ffb4bc6a7ef9db2, 0x3ff56872b020c49c, 0x3ff0f5c28f5c28f6, 0x3fe9604189374bc7, 0x40078f5c28f5c290],
    ]

    private static let halfMile: [String: UInt64] = ["kaze_sx2": 0x4035b665bc7d9e26, "apex_ultra": 0x40353be7109a77e3]

    private func boot(_ world: TestWorld) throws -> (GameData, Wallet) {
        let boot = Boot(store: world.store, time: world.time(), seed: 7, newGame: .told)
        return (try XCTUnwrap(boot.data, boot.failure), try XCTUnwrap(boot.wallet))
    }

    func testAnAndroidSaveRestoresTheCarsAndIsWrittenBackByteForByte() throws {
        let world = TestWorld()
        world.store.set(CarSaveRestoreTests.android, forKey: Wallet.saveKey)
        let (data, wallet) = try boot(world)
        for (id, bits) in CarSaveRestoreTests.gears {
            let index = try XCTUnwrap(data.cars.firstIndex { $0.config.id == id })
            let car = data.built(index)
            XCTAssertEqual((car.transmission.gearRatios + [car.transmission.finalDrive]).map(\.bitPattern), bits, id)
            let half = try XCTUnwrap(try simulate(car, RaceInput(), distanceM: Sim.halfMileM, suspension: data.suspension).timeFinish)
            XCTAssertEqual(half.bitPattern, CarSaveRestoreTests.halfMile[id], id)
        }
        XCTAssertEqual(data.flashShare["kaze_sx2"], 0.5)
        XCTAssertEqual(data.gearShare["apex_ultra"], 0.5)
        XCTAssertEqual(data.tuned["apex_ultra"]?.clearanceM, 0.135)
        XCTAssertEqual(wallet.economy.balance, 500)

        wallet.carsChanged(data.carSaves())
        let written = try XCTUnwrap(world.store.string(forKey: Wallet.saveKey))
        let cars = try XCTUnwrap(CarSaveRestoreTests.android.range(of: "\"cars\":")).lowerBound
        XCTAssertTrue(written.hasPrefix("{\"version\":1,\"opSeq\":40,"), written)
        XCTAssertTrue(written.contains(String(CarSaveRestoreTests.android[cars...].dropLast()) + ",\"campaign\":"), written)

        let (again, _) = try boot(world)
        XCTAssertEqual(again.carSaves(), data.carSaves())
        XCTAssertEqual(try XCTUnwrap(world.store.string(forKey: Wallet.saveKey)), written)
    }

    func testACarOutsideTheRigLimitsSetsTheSaveAside() throws {
        let world = TestWorld()
        let bad = CarSaveRestoreTests.android.replacingOccurrences(of: "[19122.36,3408.63,0.1]", with: "[1.0,1.0,1.0]")
        XCTAssertNotEqual(bad, CarSaveRestoreTests.android)
        world.store.set(bad, forKey: Wallet.saveKey)
        let (data, wallet) = try boot(world)
        XCTAssertEqual(world.store.string(forKey: Wallet.rejectedKey), bad)
        XCTAssertTrue(data.gears.isEmpty)
        XCTAssertTrue(data.flashed.isEmpty)
        XCTAssertTrue(data.tuned.isEmpty)
        XCTAssertEqual(wallet.cars, data.carSaves())
        XCTAssertNotEqual(wallet.economy.balance, 500)
    }
}
