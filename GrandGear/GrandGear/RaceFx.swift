import GrandGearSim
import UIKit

enum RaceFx {
    static let puffs = 12
    static let tireMarks = 6
    static let speedLines = 8
    static let puffLifeS: CGFloat = 0.9
    static let puffEveryS: CGFloat = 0.128
    static let leadMaxPx: CGFloat = 60
    static let shakeMaxPx: CGFloat = 2
    static let spinCopiesMax = 6
    static let spinArcMax: CGFloat = .pi / 2
    static let lineY: [CGFloat] = [352, 382, 418, 446, 300, 262, 480, 334]
    static let lineW: [CGFloat] = [260, 180, 320, 220, 240, 300, 200, 280]
    static let lineInk: [CGFloat] = [0.73, 0.53, 0.67, 0.47, 0.6, 0.47, 0.4, 0.5]
    static let linePace: [CGFloat] = [1.6, 1.85, 1.4, 1.7, 2, 1.6, 1.5, 1.75]
    static let lineStart: [CGFloat] = [0, 0.42, 0.71, 0.18, 0.56, 0.33, 0.87, 0.64]
    private static let puffCarry = 0.25
    private static let puffSizeBase: CGFloat = 46
    private static let puffSizeStep: CGFloat = 0.07
    private static let puffSizes = 7
    private static let puffSmall: CGFloat = 0.35
    private static let puffGrown: CGFloat = 2.4
    private static let puffRiseMax: CGFloat = 40
    private static let leadPxPerMs2: CGFloat = 7.5
    static let leadPerS: CGFloat = 4
    private static let linesFromMs: CGFloat = 120 / 3.6
    private static let linesSpanMs: CGFloat = 100 / 3.6
    static let linesFadePerS: CGFloat = 2
    private static let shakeFromMs: CGFloat = 160 / 3.6
    private static let shakeSpanMs: CGFloat = 100 / 3.6
    static let shakePerS: CGFloat = 8
    private static let shakeSlowHz: CGFloat = 11
    private static let shakeFastHz: CGFloat = 17.3
    private static let shakeSlowShare: CGFloat = 0.6
    private static let spinCopy: CGFloat = 12 * .pi / 180
    static let frameMaxS: CGFloat = 0.1

    static func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { Swift.min(Swift.max(v, lo), hi) }

    static func smokeForce(started: Bool, throttle: Bool, gear: Int, shifting: Bool, speedMs: Double) -> CGFloat {
        CGFloat(RaceCues.tires(started: started, throttle: throttle, gear: gear, shifting: shifting, speedMs: speedMs))
    }

    static func frontAxle(_ drivetrain: Drivetrain, _ puff: Int) -> Bool {
        switch drivetrain {
        case .rwd: return false
        case .fwd: return true
        case .awd: return puff % 2 == 1
        }
    }

    static func ease(_ age: CGFloat) -> CGFloat {
        let left = 1 - clamp(age / puffLifeS, 0, 1)
        return 1 - left * left
    }

    static func puffBase(_ puff: Int) -> CGFloat { puffSizeBase * (0.8 + puffSizeStep * CGFloat(puff % puffSizes)) }

    static func puffSize(_ puff: Int, _ eased: CGFloat) -> CGFloat { puffBase(puff) * (puffSmall + (puffGrown - puffSmall) * eased) }

    static func puffRise(_ eased: CGFloat) -> CGFloat { puffRiseMax * eased }

    static func puffInk(_ eased: CGFloat, _ force: CGFloat) -> CGFloat { clamp((1 - eased) * force, 0, 1) }

    static func leadTarget(_ accelMs2: CGFloat) -> CGFloat { clamp(accelMs2 * leadPxPerMs2, 0, leadMaxPx) }

    static func cameraM(before: Double, noseM: Double, leadPx: CGFloat, zoom: CGFloat) -> Double {
        Swift.max(before, noseM - Double(leadPx / (RaceCamera.ppm * zoom)))
    }

    static func follow(_ shown: CGFloat, _ target: CGFloat, perS: CGFloat, _ delta: CGFloat) -> CGFloat {
        delta <= 0 ? shown : shown + (target - shown) * Swift.min(perS * delta, 1)
    }

    static func lineForce(_ speedMs: CGFloat) -> CGFloat { clamp((speedMs - linesFromMs) / linesSpanMs, 0, 1) }

    static func lineShare(_ force: CGFloat, _ line: Int) -> CGFloat { clamp(force * CGFloat(speedLines) - CGFloat(line), 0, 1) }

    static func linesShown(_ force: CGFloat) -> Int { (0..<speedLines).filter { lineShare(force, $0) > 0 }.count }

    static func shakeAmp(_ speedMs: CGFloat) -> CGFloat { shakeMaxPx * clamp((speedMs - shakeFromMs) / shakeSpanMs, 0, 1) }

    static func shakeWave(_ clockS: CGFloat) -> CGFloat {
        let turn = 2 * CGFloat.pi * clockS
        return shakeSlowShare * sin(turn * shakeSlowHz) + (1 - shakeSlowShare) * sin(turn * shakeFastHz + 1)
    }

    static func spinArc(_ framePathM: Double, wheelRadius: CGFloat) -> CGFloat {
        clamp(CGFloat(framePathM) * RaceCamera.ppm / wheelRadius, 0, spinArcMax)
    }

    static func spinCopies(_ arc: CGFloat) -> Int { Swift.min(Swift.max(1 + Int((arc / spinCopy).rounded(.down)), 1), spinCopiesMax) }

    static func spinInk(_ copies: Int) -> CGFloat { copies <= 1 ? 1 : 1.5 / (CGFloat(copies) + 0.5) }

    static func carry(_ puffM: Double, _ bornNoseM: Double, _ noseM: Double) -> Double { puffM + (noseM - bornNoseM) * puffCarry }
}

final class RaceEffects {
    private(set) var puffAge = [CGFloat](repeating: RaceFx.puffLifeS, count: RaceFx.puffs)
    private(set) var puffForce = [CGFloat](repeating: 0, count: RaceFx.puffs)
    private(set) var puffNumber = [Int](repeating: 0, count: RaceFx.puffs)
    private(set) var markFromM = [Double](repeating: 0, count: RaceFx.tireMarks)
    private(set) var markToM = [Double](repeating: 0, count: RaceFx.tireMarks)
    private(set) var linePhase = RaceFx.lineStart
    private(set) var marks = 0
    private(set) var puffsBorn = 0
    private(set) var leadPx: CGFloat = 0
    private(set) var shakePx: CGFloat = 0
    private(set) var lineForce: CGFloat = 0
    private let drivetrain: Drivetrain
    private let rearM: Double
    private let frontM: Double
    private var puffM = [Double](repeating: 0, count: RaceFx.puffs)
    private var puffNoseM = [Double](repeating: 0, count: RaceFx.puffs)
    private var noseM = 0.0
    private var marking = false
    private var mark = -1
    private var puffDue: CGFloat = 1
    private var shake: CGFloat = 0
    private var clock: CGFloat = 0

    init(drivetrain: Drivetrain, rearM: Double, frontM: Double) {
        self.drivetrain = drivetrain
        self.rearM = rearM
        self.frontM = frontM
    }

    func frame(_ delta: CGFloat, noseM: Double, speedMs: CGFloat, accelMs2: CGFloat, smoke: CGFloat, running: Bool, screenSpeed: CGFloat, span: CGFloat = RaceCamera.viewW) {
        let dt = RaceFx.clamp(delta, 0, RaceFx.frameMaxS)
        trail(dt, noseM: noseM, smoke: smoke)
        clock += dt
        if running { leadPx = RaceFx.follow(leadPx, RaceFx.leadTarget(accelMs2), perS: RaceFx.leadPerS, dt) }
        shake = RaceFx.follow(shake, running ? RaceFx.shakeAmp(speedMs) : 0, perS: RaceFx.shakePerS, dt)
        shakePx = shake * RaceFx.shakeWave(clock)
        let wanted = running ? RaceFx.lineForce(speedMs) : 0
        lineForce = wanted > lineForce ? Swift.min(lineForce + RaceFx.linesFadePerS * dt, wanted) : Swift.max(lineForce - RaceFx.linesFadePerS * dt, wanted)
        for line in 0..<RaceFx.speedLines {
            let phase = linePhase[line] + screenSpeed * RaceFx.linePace[line] * dt / (span + RaceFx.lineW[line])
            linePhase[line] = phase - phase.rounded(.down)
        }
    }

    func trail(_ delta: CGFloat, noseM: Double, smoke: CGFloat) {
        let dt = RaceFx.clamp(delta, 0, RaceFx.frameMaxS)
        self.noseM = noseM
        for i in 0..<RaceFx.puffs { puffAge[i] = Swift.min(puffAge[i] + dt, RaceFx.puffLifeS) }
        if smoke > 0 { burn(dt, smoke) } else { rest() }
    }

    func puffAtM(_ puff: Int) -> Double { RaceFx.carry(puffM[puff], puffNoseM[puff], noseM) }

    func puffAlive(_ puff: Int) -> Bool { puffAge[puff] < RaceFx.puffLifeS }

    private func burn(_ dt: CGFloat, _ smoke: CGFloat) {
        puffDue += dt / RaceFx.puffEveryS
        while puffDue >= 1 {
            puffDue -= 1
            let slot = puffsBorn % RaceFx.puffs
            puffM[slot] = noseM - (RaceFx.frontAxle(drivetrain, puffsBorn) ? frontM : rearM)
            puffNoseM[slot] = noseM
            puffAge[slot] = 0
            puffForce[slot] = smoke
            puffNumber[slot] = puffsBorn
            puffsBorn += 1
        }
        if !marking {
            marking = true
            mark = (mark + 1) % RaceFx.tireMarks
            marks = Swift.min(marks + 1, RaceFx.tireMarks)
            markFromM[mark] = noseM - (drivetrain == .fwd ? frontM : rearM)
        }
        markToM[mark] = noseM - (drivetrain == .rwd ? rearM : frontM)
    }

    private func rest() {
        puffDue = 1
        marking = false
    }
}
