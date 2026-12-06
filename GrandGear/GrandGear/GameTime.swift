import Foundation

final class GameTime {
    private let elapsedMs: () -> Int64
    private let wallMs: () -> Int64
    private var anchorMs: Int64
    private var anchorElapsed: Int64
    private var lastElapsed: Int64

    init(elapsedMs: @escaping () -> Int64, wallMs: @escaping () -> Int64) {
        self.elapsedMs = elapsedMs
        self.wallMs = wallMs
        anchorMs = wallMs()
        anchorElapsed = elapsedMs()
        lastElapsed = anchorElapsed
    }

    static func device(offsetMs: Int64 = 0) -> GameTime {
        GameTime(
            elapsedMs: { Int64(clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1_000_000) },
            wallMs: { Int64((Date().timeIntervalSince1970 * 1000).rounded(.down)) + offsetMs }
        )
    }

    func nowMs() -> Int64 {
        let elapsed = elapsedMs()
        if elapsed < lastElapsed {
            anchorMs = wallMs()
            anchorElapsed = elapsed
        }
        lastElapsed = elapsed
        return anchorMs + (elapsed - anchorElapsed)
    }
}

enum Days {
    static let streak = 7
    static let dayMs: Int64 = 86_400_000

    static func index(_ nowMs: Int64) -> Int64 {
        (nowMs - msIntoDay(nowMs)) / dayMs
    }

    static func msIntoDay(_ nowMs: Int64) -> Int64 {
        (nowMs % dayMs + dayMs) % dayMs
    }

    static func msToNext(_ nowMs: Int64) -> Int64 {
        dayMs - msIntoDay(nowMs)
    }

    static func clock(_ seconds: Int64) -> String {
        String(format: "%02lld:%02lld:%02lld", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }

    static func minutes(_ seconds: Int64) -> String {
        String(format: "%02lld:%02lld", seconds / 60, seconds % 60)
    }
}
