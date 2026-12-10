import UIKit

enum RaceDuel {
    static let gapMaxM = 30.0
    static let fadeM = 15.0
    static let margin: CGFloat = 80
    static let zoomMin: CGFloat = 0.5
    static let playerLength = CarArt.length * RaceWorld.carScale
    static let rivalLength = CarArt.length * RaceWorld.rivalScale
    private static let perS: CGFloat = 5

    static func span(_ gapM: Double) -> CGFloat {
        gapM >= 0 ? CGFloat(gapM) * RaceCamera.ppm + playerLength : CGFloat(-gapM) * RaceCamera.ppm + rivalLength
    }

    static func margin(_ gapM: Double, zoom: CGFloat, lo: CGFloat = 0, hi: CGFloat = RaceCamera.viewW) -> CGFloat {
        Swift.min(margin, (hi - lo - span(gapM) * zoom) / 2)
    }

    static func fade(_ gapM: Double) -> CGFloat {
        let t = CGFloat(Swift.min(Swift.max((abs(gapM) - gapMaxM) / fadeM, 0), 1))
        return t * t * (3 - 2 * t)
    }

    static func zoom(_ gapM: Double, speedZoom: CGFloat, homeX: CGFloat, lo: CGFloat = 0, hi: CGFloat = RaceCamera.viewW) -> CGFloat {
        let fade = fade(gapM)
        if fade >= 1 { return speedZoom }
        let fit = fitZoom(held(gapM), speedZoom, homeX, lo, hi)
        return fit + (speedZoom - fit) * fade
    }

    static func playerX(_ gapM: Double, speedZoom: CGFloat, homeX: CGFloat, lo: CGFloat = 0, hi: CGFloat = RaceCamera.viewW) -> CGFloat {
        let fade = fade(gapM)
        if fade >= 1 { return homeX }
        let held = held(gapM)
        let fit = fitX(held, fitZoom(held, speedZoom, homeX, lo, hi), homeX, lo, hi)
        return fit + (homeX - fit) * fade
    }

    private static func held(_ gapM: Double) -> Double { Swift.min(Swift.max(gapM, -gapMaxM), gapMaxM) }

    private static func fitZoom(_ gapM: Double, _ speedZoom: CGFloat, _ homeX: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        let floor = Swift.min(zoomMin, speedZoom)
        let fit = gapM > 0 ? (hi - margin - homeX) / (CGFloat(gapM) * RaceCamera.ppm) : ((hi - lo) / 2 - margin) / span(gapM)
        return Swift.min(Swift.max(fit, floor), speedZoom)
    }

    private static func fitX(_ gapM: Double, _ zoom: CGFloat, _ homeX: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        let edge = margin(gapM, zoom: zoom, lo: lo, hi: hi)
        return gapM >= 0 ? Swift.min(homeX, hi - edge - CGFloat(gapM) * RaceCamera.ppm * zoom) : Swift.max(homeX, lo + edge + span(gapM) * zoom)
    }

    static func rivalSmoke(started: Bool, finished: Bool, gear: Int, shifting: Bool, speedMs: Double) -> CGFloat {
        RaceFx.smokeForce(started: started && !finished, throttle: true, gear: gear, shifting: shifting, speedMs: speedMs)
    }

    static func arrowSide(tailX: CGFloat, noseX: CGFloat, lo: CGFloat = 0, hi: CGFloat = RaceCamera.viewW) -> Int {
        if noseX <= lo { return -1 }
        if tailX >= hi { return 1 }
        return 0
    }

    static func follow(_ shown: CGFloat, _ target: CGFloat, _ delta: CGFloat) -> CGFloat {
        RaceFx.follow(shown, target, perS: perS, delta)
    }
}

struct RaceDuelCamera {
    private(set) var zoomShare: CGFloat = 1
    private(set) var shiftPx: CGFloat = 0

    mutating func frame(_ delta: CGFloat, gapM: Double, speedZoom: CGFloat, homeX: CGFloat, running: Bool, lo: CGFloat = 0, hi: CGFloat = RaceCamera.viewW) {
        guard running else { return }
        zoomShare = RaceDuel.follow(zoomShare, RaceDuel.zoom(gapM, speedZoom: speedZoom, homeX: homeX, lo: lo, hi: hi) / speedZoom, delta)
        shiftPx = RaceDuel.follow(shiftPx, RaceDuel.playerX(gapM, speedZoom: speedZoom, homeX: homeX, lo: lo, hi: hi) - homeX, delta)
    }

    func zoom(_ speedZoom: CGFloat) -> CGFloat { speedZoom * zoomShare }
}
