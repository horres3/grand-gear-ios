import GrandGearSim
import XCTest

final class CarSaveTests: XCTestCase {
    private static let javaTexts: [(UInt64, String)] = [
        (0x3fd3_3333_3333_3333, "0.3"), (0x3fe0_0000_0000_0000, "0.5"), (0x3ff0_0000_0000_0000, "1.0"), (0x40e5_f900_0000_0000, "45000.0"),
        (0x3fbe_b851_eb85_1eb8, "0.12"), (0x402d_6666_6666_6666, "14.7"), (0x3f50_624d_d2f1_a9fc, "0.001"), (0x3f50_5e1c_1509_7c81, "9.99E-4"),
        (0x4163_12d0_0000_0000, "1.0E7"), (0x4163_12cf_fff7_ced9, "9999999.999"), (0x3ee4_f8b5_88e3_68f1, "1.0E-5"), (0x4420_4356_1a88_2930, "1.5E20"),
        (0x40fe_240c_9fbe_76c9, "123456.789"), (0x3fd3_3333_3333_3334, "0.30000000000000004"), (0x3fe5_5555_5555_5555, "0.6666666666666666"),
        (0x7fef_ffff_ffff_ffff, "1.7976931348623157E308"), (0x8000_0000_0000_0000, "-0.0"), (0xc004_0000_0000_0000, "-2.5"),
        (0x4132_d687_0000_0000, "1234567.0"), (0x4167_8c29_c000_0000, "1.2345678E7"), (0x40f2_4a4f_5d71_8b95, "74916.9603133633"),
        (0x592a_d309_7d98_4a5d, "3.4633604772920904E121"), (0x4056_6e92_a305_5326, "89.7277"),
    ]

    private static let android =
        "{\"apex_ultra\":{\"flash\":0.3,\"fuel\":[1.0,0.98,1.02],\"ignition\":[0.0,-1.5,12.25],\"suspension\":[45000.0,3000.0,0.12],\"gear\":0.5},"
        + "\"kaze_sx2\":{\"flash\":0.0,\"fuel\":[9.99E-4,0.30000000000000004],\"ignition\":[1.0E7],\"suspension\":[30000.0,2500.0,0.1],\"gear\":0.0}}"

    func testDoublesAreWrittenAsJavaWritesThem() {
        for (bits, text) in CarSaveTests.javaTexts {
            XCTAssertEqual(kotlinDouble(Double(bitPattern: bits)), text)
        }
        XCTAssertEqual(kotlinDouble(0), "0.0")
    }

    func testAnAndroidCarsSectionComesBackByteForByte() throws {
        let map = try XCTUnwrap(try Json.parse(CarSaveTests.android).object)
        let cars = try CarSaves.fromMap(map)
        XCTAssertEqual(cars["apex_ultra"], CarSave(flashShare: 0.3, fuel: [1.0, 0.98, 1.02], ignition: [0.0, -1.5, 12.25], suspension: [45000, 3000, 0.12], gearShare: 0.5))
        XCTAssertEqual(try CarSaves.toJson(cars), CarSaveTests.android)
        XCTAssertEqual(try CarSaves.toJson([:]), "{}")
    }

    func testBadCarNumbersAreRejected() throws {
        for bad in [
            "{\"a\":{\"flash\":1.5,\"fuel\":[],\"ignition\":[],\"suspension\":[1.0,1.0,1.0],\"gear\":0.0}}",
            "{\"a\":{\"flash\":0.0,\"fuel\":[],\"ignition\":[],\"suspension\":[1.0,1.0],\"gear\":0.0}}",
            "{\"a\":{\"flash\":0.0,\"fuel\":[],\"ignition\":[],\"suspension\":[1.0,1.0,1.0],\"gear\":-0.1}}",
            "{\"a\":{\"flash\":0.0,\"fuel\":[\"x\"],\"ignition\":[],\"suspension\":[1.0,1.0,1.0],\"gear\":0.0}}",
            "{\"a\":{\"fuel\":[],\"ignition\":[],\"suspension\":[1.0,1.0,1.0],\"gear\":0.0}}",
            "{\"a\":1}",
        ] {
            let map = try XCTUnwrap(try Json.parse(bad).object)
            XCTAssertThrowsError(try CarSaves.fromMap(map), bad)
        }
        let quote = CarSave(flashShare: 0, fuel: [], ignition: [], suspension: [1, 1, 1], gearShare: 0)
        XCTAssertThrowsError(try CarSaves.toJson(["a\"b": quote]))
    }
}
