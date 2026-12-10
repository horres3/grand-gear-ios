import GrandGearSim
import SpriteKit

final class RaceWorld {
    static let roadTop = RaceCamera.groundY + RaceCamera.carSink
    static let farLaneH: CGFloat = 40
    private static let roadH: CGFloat = 100
    private static let roadBottom = roadTop - roadH
    private static let kerbH: CGFloat = 14
    private static let edgeH: CGFloat = 2
    private static let dashH: CGFloat = 6
    private static let dashY = roadTop - roadH / 2 - dashH / 2
    private static let startW: CGFloat = 8
    private static let markW: CGFloat = 6
    private static let finishCell: CGFloat = 10
    private static let finishColumns = 2
    private static let railPostW: CGFloat = 8
    private static let railPostH: CGFloat = 34
    private static let railBeamY: CGFloat = 22
    private static let railBeamH: CGFloat = 10
    private static let reflectorH: CGFloat = 6
    private static let boardW: CGFloat = 96
    private static let boardH: CGFloat = 48
    private static let boardPoleW: CGFloat = 6
    private static let boardLift: CGFloat = 62
    private static let boardLiftFarLane: CGFloat = 4
    private static let boardTextDrop: CGFloat = 11
    private static let eighthLabel = "1/8"
    private static let quarterLabel = "1/4"

    let under = SceneCanvas()
    let texts = SKNode()
    private let distance: Double
    private let railY: CGFloat
    private let boardLift: CGFloat
    private let farLane: Bool
    private let boardHalfM = Double(RaceWorld.boardW / 2 / RaceCamera.ppm)
    private var labels: [SKLabelNode] = []
    private var labelsUsed = 0
    private var carM = 0.0
    private var leftM = 0.0
    private var rightM = 0.0
    private var left: CGFloat = 0
    private var width: CGFloat = 0
    private var bottom: CGFloat = 0

    init(distanceM: Double, farLane: Bool) {
        distance = distanceM
        self.farLane = farLane
        railY = RaceWorld.roadTop + (farLane ? RaceWorld.farLaneH : 0)
        boardLift = farLane ? RaceWorld.boardLiftFarLane : RaceWorld.boardLift
    }

    func px(_ atM: Double) -> CGFloat {
        CGFloat((atM - carM) * Double(RaceCamera.ppm))
    }

    func shows(_ fromX: CGFloat, _ toX: CGFloat) -> Bool {
        toX > left && fromX < left + width
    }

    func draw(carM: Double, zoom: CGFloat, noseX: CGFloat, visible: CGFloat, smearM: CGFloat) {
        self.carM = carM
        leftM = RaceCamera.leftM(carM, zoom: zoom, noseX: noseX)
        rightM = RaceCamera.rightM(carM, zoom: zoom, noseX: noseX, visible: visible)
        left = px(leftM)
        width = visible / zoom
        bottom = RaceCamera.groundY - RaceCamera.groundY / zoom
        let s = under
        s.begin()
        labelsUsed = 0
        s.rect(Theme.panel, left, bottom, width, RaceWorld.roadBottom - RaceWorld.kerbH - bottom)
        s.rect(Theme.track, left, RaceWorld.roadBottom, width, RaceWorld.roadH)
        if farLane { s.rect(Theme.shade1, left, RaceWorld.roadTop, width, RaceWorld.farLaneH) }
        rail()
        boards()
        s.rect(Theme.muted, left, RaceWorld.roadTop - RaceWorld.edgeH, width, RaceWorld.edgeH)
        let ink = RaceRoad.ink(smearM)
        let dashW = (CGFloat(RaceRoad.dashM) + smearM) * RaceCamera.ppm
        let dashInk = Theme.track.mixed(Theme.muted, ink)
        let dashStep = RaceRoad.dashStepM
        for i in range(RaceRoad.first(leftM, step: dashStep, length: RaceRoad.dashM + Double(smearM)), RaceRoad.last(rightM, step: dashStep)) {
            s.rect(dashInk, px(Double(i) * dashStep), RaceWorld.dashY, dashW, RaceWorld.dashH)
        }
        s.rect(Theme.shade2, left, RaceWorld.roadBottom - RaceWorld.kerbH, width, RaceWorld.kerbH)
        let blockW = (CGFloat(RaceRoad.kerbBlockM) + smearM) * RaceCamera.ppm
        let kerbInk = Theme.shade2.mixed(Theme.muted, ink)
        let kerbStep = RaceRoad.kerbBlockM * 2
        for i in range(RaceRoad.first(leftM, step: kerbStep, length: RaceRoad.kerbBlockM + Double(smearM)), RaceRoad.last(rightM, step: kerbStep)) {
            s.rect(kerbInk, px(Double(i) * kerbStep), RaceWorld.roadBottom - RaceWorld.kerbH, blockW, RaceWorld.kerbH)
        }
        s.rect(Theme.text, px(0) - RaceWorld.startW / 2, RaceWorld.roadBottom, RaceWorld.startW, RaceWorld.roadH)
        markLine(Sim.eighthMileM)
        markLine(Sim.quarterMileM)
        finish()
        s.end()
        boardTexts()
        for i in labelsUsed..<labels.count where !labels[i].isHidden { labels[i].isHidden = true }
    }

    private func range(_ first: Int, _ last: Int) -> ClosedRange<Int> {
        first...Swift.max(first - 1, last)
    }

    private func rail() {
        let s = under
        s.rect(Theme.shade2, left, railY + RaceWorld.railBeamY, width, RaceWorld.railBeamH)
        let postM = Double(RaceWorld.railPostW / RaceCamera.ppm)
        let step = RaceRoad.railPostStepM
        let posts = range(RaceRoad.first(leftM, step: step, length: postM), RaceRoad.last(rightM, step: step))
        for i in posts { s.rect(Theme.shade2, px(Double(i) * step), railY, RaceWorld.railPostW, RaceWorld.railPostH) }
        for i in posts { s.rect(Theme.accent2, px(Double(i) * step), railY + RaceWorld.railPostH - RaceWorld.reflectorH, RaceWorld.railPostW, RaceWorld.reflectorH) }
    }

    private func boardRange() -> ClosedRange<Int> {
        range(RaceRoad.first(leftM, step: RaceRoad.boardStepM, length: boardHalfM), RaceRoad.last(rightM + boardHalfM, step: RaceRoad.boardStepM))
    }

    private func boards() {
        for i in boardRange() where RaceRoad.boardShown(i, distanceM: distance) { board(px(Double(i) * RaceRoad.boardStepM), Theme.muted) }
        if markInView(Sim.eighthMileM) { board(px(Sim.eighthMileM), Theme.accent2) }
        if markInView(Sim.quarterMileM) { board(px(Sim.quarterMileM), Theme.accent2) }
    }

    private func board(_ x: CGFloat, _ rim: UIColor) {
        let s = under
        let y = railY + boardLift
        let w = RaceWorld.boardW
        let h = RaceWorld.boardH
        s.rect(rim, x - RaceWorld.boardPoleW / 2, railY, RaceWorld.boardPoleW, boardLift)
        s.roundRect(rim, x - w / 2, y, w, h, radius: 6)
        s.roundRect(Theme.track, x - w / 2 + 2, y + 2, w - 4, h - 4, radius: 4)
    }

    private func boardTexts() {
        let top = railY + boardLift + RaceWorld.boardH - RaceWorld.boardTextDrop
        for i in boardRange() where RaceRoad.boardShown(i, distanceM: distance) {
            label(String(Int(Double(i) * RaceRoad.boardStepM)), px(Double(i) * RaceRoad.boardStepM), top, Theme.text)
        }
        if markInView(Sim.eighthMileM) { label(RaceWorld.eighthLabel, px(Sim.eighthMileM), top, Theme.accent2) }
        if markInView(Sim.quarterMileM) { label(RaceWorld.quarterLabel, px(Sim.quarterMileM), top, Theme.accent2) }
    }

    private func label(_ text: String, _ x: CGFloat, _ top: CGFloat, _ color: UIColor) {
        let node: SKLabelNode
        if labelsUsed < labels.count {
            node = labels[labelsUsed]
            node.isHidden = false
        } else {
            node = SKLabelNode(fontNamed: FontName.bold)
            node.fontSize = FontSize.ui
            node.horizontalAlignmentMode = .center
            node.verticalAlignmentMode = .top
            labels.append(node)
            texts.addChild(node)
        }
        labelsUsed += 1
        if node.text != text { node.text = text }
        if node.fontColor != color { node.fontColor = color }
        node.position = CGPoint(x: x, y: top)
    }

    private func markInView(_ markM: Double) -> Bool {
        RaceRoad.markShown(markM, distanceM: distance) && markM + boardHalfM > leftM && markM - boardHalfM < rightM
    }

    private func markLine(_ markM: Double) {
        if markInView(markM) { under.rect(Theme.accent2, px(markM) - RaceWorld.markW / 2, RaceWorld.roadBottom, RaceWorld.markW, RaceWorld.roadH) }
    }

    private func finish() {
        let x = px(distance)
        let cell = RaceWorld.finishCell
        guard shows(x, x + cell * CGFloat(RaceWorld.finishColumns)) else { return }
        for column in 0..<RaceWorld.finishColumns {
            for row in 0..<Int(RaceWorld.roadH / cell) {
                under.rect((row + column) % 2 == 0 ? Theme.text : Theme.bg, x + CGFloat(column) * cell, RaceWorld.roadBottom + CGFloat(row) * cell, cell, cell)
            }
        }
    }
}

extension UIColor {
    func mixed(_ other: UIColor, _ share: CGFloat) -> UIColor {
        var r0: CGFloat = 0, g0: CGFloat = 0, b0: CGFloat = 0, a0: CGFloat = 0
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        getRed(&r0, green: &g0, blue: &b0, alpha: &a0)
        other.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        return UIColor(red: r0 + (r1 - r0) * share, green: g0 + (g1 - g0) * share, blue: b0 + (b1 - b0) * share, alpha: a0 + (a1 - a0) * share)
    }
}
