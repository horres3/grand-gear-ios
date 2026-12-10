import GrandGearSim
import UIKit

enum RaceCamera {
    static let ppm: CGFloat = 70
    static let carX: CGFloat = 360
    static let groundY: CGFloat = 316
    static let carSink: CGFloat = 14
    static let viewW: CGFloat = 1280
    static let viewH: CGFloat = 720
    private static let zoomFromMs = 60.0 / 3.6
    private static let zoomSpanMs = 200.0 / 3.6
    private static let zoomOut = 0.3

    static func zoom(_ speedMs: Double) -> CGFloat {
        let t = Swift.min(Swift.max((speedMs - zoomFromMs) / zoomSpanMs, 0), 1)
        return CGFloat(1 - zoomOut * t * t * (3 - 2 * t))
    }

    static func shownPath(before: Double, path: Double, speedMs: Double, leftover: Double, finish: Double) -> Double {
        Swift.max(before, Swift.min(finish, path + speedMs * Swift.min(Swift.max(leftover, 0), Sim.dt)))
    }

    static func screenSpeed(_ speedMs: Double) -> CGFloat {
        CGFloat(speedMs) * ppm * zoom(speedMs)
    }

    static func leftM(_ carM: Double, zoom: CGFloat, noseX: CGFloat = carX) -> Double {
        carM - Double(noseX / (ppm * zoom))
    }

    static func rightM(_ carM: Double, zoom: CGFloat, noseX: CGFloat = carX, visible: CGFloat = viewW) -> Double {
        carM + Double((visible - noseX) / (ppm * zoom))
    }

    static func screenX(_ aheadM: Double, zoom: CGFloat, noseX: CGFloat = carX) -> CGFloat {
        noseX + CGFloat(aheadM) * ppm * zoom
    }

    static func wheelAngle(_ pathM: Double, wheelRadius: CGFloat) -> CGFloat {
        -CGFloat((pathM * Double(ppm) / Double(wheelRadius)).truncatingRemainder(dividingBy: 2 * Double.pi))
    }
}

enum RaceRoad {
    static let dashStepM = 4.0
    static let dashM = 2.0
    static let kerbBlockM = 2.0
    static let railPostStepM = 4.0
    static let boardStepM = 50.0
    private static let boardClearM = 10.0

    static func first(_ leftM: Double, step: Double, length: Double) -> Int {
        Int(((leftM - length) / step).rounded(.down)) + 1
    }

    static func last(_ rightM: Double, step: Double) -> Int {
        Int((rightM / step).rounded(.up)) - 1
    }

    static func shown(_ leftM: Double, _ rightM: Double, step: Double, length: Double) -> Int {
        Swift.max(last(rightM, step: step) - first(leftM, step: step, length: length) + 1, 0)
    }

    static func smear(_ framePathM: Double) -> CGFloat {
        CGFloat(Swift.min(Swift.max(framePathM, 0), dashStepM - dashM))
    }

    static func ink(_ smearM: CGFloat) -> CGFloat {
        CGFloat(dashM) / (CGFloat(dashM) + smearM)
    }

    static func boards(_ distanceM: Double) -> Int {
        Swift.max(Int((distanceM / boardStepM).rounded(.up)) - 1, 0)
    }

    static func markShown(_ markM: Double, distanceM: Double) -> Bool {
        markM < distanceM
    }

    static func boardShown(_ index: Int, distanceM: Double) -> Bool {
        let at = Double(index) * boardStepM
        if index < 1 || at >= distanceM { return false }
        return !nearMark(at, Sim.eighthMileM, distanceM) && !nearMark(at, Sim.quarterMileM, distanceM)
    }

    private static func nearMark(_ atM: Double, _ markM: Double, _ distanceM: Double) -> Bool {
        markShown(markM, distanceM: distanceM) && abs(atM - markM) < boardClearM
    }
}

struct FramePace {
    private static let frames = 12
    private static let hiccupS = 0.05

    private var recent = [Double](repeating: 0, count: FramePace.frames)
    private var held = 0
    private var at = 0

    mutating func next(_ frameS: Double) -> Double {
        if frameS > FramePace.hiccupS {
            held = 0
            at = 0
            return frameS
        }
        recent[at] = frameS
        at = (at + 1) % FramePace.frames
        if held < FramePace.frames { held += 1 }
        var sum = 0.0
        for i in 0..<held { sum += recent[i] }
        return sum / Double(held)
    }
}
