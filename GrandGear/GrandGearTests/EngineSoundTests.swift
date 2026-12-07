import AVFoundation
@testable import GrandGear
import XCTest

final class EngineSoundTests: XCTestCase {
    private func interruption(_ type: AVAudioSession.InterruptionType) -> Notification {
        Notification(name: AVAudioSession.interruptionNotification, userInfo: [AVAudioSessionInterruptionTypeKey: type.rawValue])
    }

    func testTheSoundResumesWhenAnInterruptionEndsAndNotWhenItBegins() {
        XCTAssertFalse(EngineSound.resumes(after: interruption(.began)))
        XCTAssertTrue(EngineSound.resumes(after: interruption(.ended)))
        XCTAssertTrue(EngineSound.resumes(after: Notification(name: .AVAudioEngineConfigurationChange)))
    }
}
