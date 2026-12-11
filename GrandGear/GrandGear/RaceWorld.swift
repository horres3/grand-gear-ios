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
    private static let wallH: CGFloat = 120
    static let inkSteps = 100
    static let dashInks = (0...inkSteps).map { Theme.track.mixed(Theme.muted, CGFloat($0) / CGFloat(inkSteps)) }
    static let kerbInks = (0...inkSteps).map { Theme.shade2.mixed(Theme.muted, CGFloat($0) / CGFloat(inkSteps)) }
    static func inkStep(_ ink: CGFloat) -> Int { Swift.min(Swift.max(Int((ink * CGFloat(inkSteps)).rounded()), 0), inkSteps) }
    private static let wallCapH: CGFloat = 3
    private static let farLift: CGFloat = 70
    private static let lampH: CGFloat = 420
    private static let lampPoleW: CGFloat = 8
    private static let lampHeadW: CGFloat = 52
    private static let lampHeadH: CGFloat = 12
    private static let lampBulbW: CGFloat = 36
    private static let lampBulbH: CGFloat = 8
    private static let lampBulbDrop: CGFloat = 18
    private static let lampGlowR: CGFloat = 90
    private static let lampSpotH: CGFloat = 92
    private static let lampSpotDrop: CGFloat = 4
    private static let scenePad: CGFloat = 4
    private static let starX: [CGFloat] = [72, 211.5, 332, 471.5, 642, 761.5, 882, 1011.5, 1132, 1264, 561.5, 152]
    private static let starY: [CGFloat] = [678, 608.5, 688, 568.5, 658, 698.5, 588, 648.5, 538, 668, 498.5, 488]
    private static let starR: [CGFloat] = [2, 1.5, 2, 1.5, 2, 1.5, 2, 1.5, 2, 1.5, 1.5, 2]
    private static let starInk: [CGFloat] = [0.9, 0.5, 0.7, 0.4, 0.8, 0.5, 0.6, 0.9, 0.5, 0.7, 0.5, 0.6]
    private static let markH: CGFloat = 3
    private static let markDrop: CGFloat = 1
    private static let markFarLift: CGFloat = 9
    private static let markFarShort: CGFloat = 20
    private static let lineH: CGFloat = 2
    private static let puffBack: CGFloat = 6
    private static let puffSink: CGFloat = 4
    static let rivalScale: CGFloat = 0.6
    static let carScale: CGFloat = 0.7
    static let rivalGroundY = roadTop + farLaneH - RaceCamera.carSink * rivalScale
    static let rivalFxScale = rivalScale / carScale
    private static let sky = SceneCanvas.gradient(bottom: Theme.sky3, top: Theme.bg)

    let under = SceneCanvas()
    let texts = SKNode()
    let lines = SceneCanvas()
    let rivalSmoke = SceneCanvas()
    let smoke = SceneCanvas()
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
    private var skyTop: CGFloat = 0
    private var zoom: CGFloat = 1
    private var noseX: CGFloat = RaceCamera.carX
    private var visible: CGFloat = RaceCamera.viewW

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

    func draw(carM: Double, zoom: CGFloat, noseX: CGFloat, visible: CGFloat, smearM: CGFloat, fx: RaceEffects, rivalFx: RaceEffects?) {
        self.carM = carM
        self.zoom = zoom
        self.noseX = noseX
        self.visible = visible
        skyTop = worldY(RaceCamera.viewH) + RaceWorld.scenePad / zoom
        leftM = RaceCamera.leftM(carM, zoom: zoom, noseX: noseX)
        rightM = RaceCamera.rightM(carM, zoom: zoom, noseX: noseX, visible: visible)
        left = px(leftM)
        width = visible / zoom
        bottom = worldY(0) - RaceWorld.scenePad / zoom
        let s = under
        s.begin()
        labelsUsed = 0
        sky()
        far()
        wall()
        s.rect(Theme.panel, left, bottom, width, RaceWorld.roadBottom - RaceWorld.kerbH - bottom)
        s.rect(Theme.track, left, RaceWorld.roadBottom, width, RaceWorld.roadH)
        if farLane { s.rect(Theme.shade1, left, RaceWorld.roadTop, width, RaceWorld.farLaneH) }
        if let rivalFx { tireMarks(rivalFx, groundY: RaceWorld.rivalGroundY, scale: RaceWorld.rivalFxScale, farSide: false) }
        lamps()
        rail()
        boards()
        s.rect(Theme.muted, left, RaceWorld.roadTop - RaceWorld.edgeH, width, RaceWorld.edgeH)
        let ink = RaceRoad.ink(smearM)
        let dashW = (CGFloat(RaceRoad.dashM) + smearM) * RaceCamera.ppm
        let dashInk = RaceWorld.dashInks[RaceWorld.inkStep(ink)]
        let dashStep = RaceRoad.dashStepM
        for i in range(RaceRoad.first(leftM, step: dashStep, length: RaceRoad.dashM + Double(smearM)), RaceRoad.last(rightM, step: dashStep)) {
            s.rect(dashInk, px(Double(i) * dashStep), RaceWorld.dashY, dashW, RaceWorld.dashH)
        }
        tireMarks(fx, groundY: RaceCamera.groundY, scale: 1, farSide: true)
        s.rect(Theme.shade2, left, RaceWorld.roadBottom - RaceWorld.kerbH, width, RaceWorld.kerbH)
        let blockW = (CGFloat(RaceRoad.kerbBlockM) + smearM) * RaceCamera.ppm
        let kerbInk = RaceWorld.kerbInks[RaceWorld.inkStep(ink)]
        let kerbStep = RaceRoad.kerbBlockM * 2
        for i in range(RaceRoad.first(leftM, step: kerbStep, length: RaceRoad.kerbBlockM + Double(smearM)), RaceRoad.last(rightM, step: kerbStep)) {
            s.rect(kerbInk, px(Double(i) * kerbStep), RaceWorld.roadBottom - RaceWorld.kerbH, blockW, RaceWorld.kerbH)
        }
        s.rect(Theme.text, px(0) - RaceWorld.startW / 2, RaceWorld.roadBottom, RaceWorld.startW, RaceWorld.roadH)
        markLine(Sim.eighthMileM)
        markLine(Sim.quarterMileM)
        finish()
        s.end()
        speedLines(fx)
        puffs(fx, smoke, groundY: RaceCamera.groundY, scale: 1)
        if let rivalFx { puffs(rivalFx, rivalSmoke, groundY: RaceWorld.rivalGroundY, scale: RaceWorld.rivalFxScale) }
        boardTexts()
        for i in labelsUsed..<labels.count where !labels[i].isHidden { labels[i].isHidden = true }
    }

    private func tireMarks(_ fx: RaceEffects, groundY: CGFloat, scale: CGFloat, farSide: Bool) {
        for mark in 0..<fx.marks {
            let from = px(fx.markFromM[mark])
            let to = px(fx.markToM[mark])
            guard shows(from, to) else { continue }
            under.rect(Theme.tireMark, from, groundY - RaceWorld.markDrop * scale, to - from, RaceWorld.markH * scale)
            if farSide, to - RaceWorld.markFarShort > from {
                under.rect(Theme.tireMarkFar, from, groundY + RaceWorld.markFarLift, to - RaceWorld.markFarShort - from, RaceWorld.markH)
            }
        }
    }

    private func speedLines(_ fx: RaceEffects) {
        lines.begin()
        if fx.lineForce > 0 {
            for line in 0..<RaceFx.speedLines {
                let share = RaceFx.lineShare(fx.lineForce, line)
                guard share > 0 else { continue }
                let w = RaceFx.lineW[line]
                let x = visible - fx.linePhase[line] * (visible + w)
                lines.rect(Theme.speedLine, worldX(x), worldY(RaceFx.lineY[line]), w / zoom, RaceWorld.lineH / zoom, alpha: RaceFx.lineInk[line] * share)
            }
        }
        lines.end()
    }

    private func puffs(_ fx: RaceEffects, _ canvas: SceneCanvas, groundY: CGFloat, scale: CGFloat) {
        canvas.begin()
        for puff in 0..<RaceFx.puffs where fx.puffAlive(puff) {
            let eased = RaceFx.ease(fx.puffAge[puff])
            let number = fx.puffNumber[puff]
            let size = RaceFx.puffSize(number, eased) * scale
            let x = px(fx.puffAtM(puff)) - RaceWorld.puffBack * scale
            guard shows(x - size / 2, x + size / 2) else { continue }
            let y = groundY + (RaceFx.puffBase(number) / 2 + RaceFx.puffRise(eased) - RaceWorld.puffSink) * scale
            canvas.circle(Theme.tireSmoke, x, y, size / 2, alpha: RaceFx.puffInk(eased, fx.puffForce[puff]))
        }
        canvas.end()
    }

    private func worldX(_ screenX: CGFloat) -> CGFloat {
        (screenX - noseX) / zoom
    }

    private func worldY(_ screenY: CGFloat) -> CGFloat {
        RaceCamera.groundY + (screenY - RaceCamera.groundY) / zoom
    }

    private func sky() {
        under.image(RaceWorld.sky, left, RaceWorld.roadTop, width, skyTop - RaceWorld.roadTop)
        let spread = visible / RaceCamera.viewW
        for i in RaceWorld.starX.indices {
            under.circle(Theme.star, worldX(RaceWorld.starX[i] * spread), worldY(RaceWorld.starY[i]), RaceWorld.starR[i] / zoom, alpha: RaceWorld.starInk[i])
        }
    }

    private func far() {
        let farZoom = RaceBackdrop.farZoom(zoom)
        let shift = CGFloat(RaceBackdrop.layerLeft(RaceBackdrop.farPath(carM), farZoom, noseX: noseX))
        let span = RaceBackdrop.layerSpan(farZoom, visible: visible)
        let base = railY + RaceWorld.farLift * RaceBackdrop.wallZoom(zoom) / zoom
        let scale = farZoom / zoom
        for k in FarHouses.first(shift)...FarHouses.last(shift, span) {
            let x = left + (CGFloat(k) * FarHouses.step - shift) * scale
            under.image(FarHouses.texture(k), x, base, FarHouses.width(k) * scale, FarHouses.height(k) * scale)
        }
    }

    private func wall() {
        let wallZoom = RaceBackdrop.wallZoom(zoom)
        let scale = wallZoom / zoom
        let h = RaceWorld.wallH * scale
        let cap = RaceWorld.wallCapH * scale
        under.rect(Theme.track, left, railY, width, h - cap)
        under.rect(Theme.shade2, left, railY + h - cap, width, cap)
        let from = RaceBackdrop.layerLeft(RaceBackdrop.wallPath(carM), wallZoom, noseX: noseX)
        let postW = CGFloat(RaceBackdrop.wallPostW) * scale
        for i in range(RaceBackdrop.firstPost(from), RaceBackdrop.lastPost(from, RaceBackdrop.layerSpan(wallZoom, visible: visible))) {
            under.rect(Theme.shade2, left + CGFloat(Double(i) * RaceBackdrop.wallPostStep - from) * scale, railY, postW, h)
        }
    }

    private func lamps() {
        let lamps = range(RaceBackdrop.firstLamp(leftM), RaceBackdrop.lastLamp(rightM))
        let headY = railY + RaceWorld.lampH - RaceWorld.lampHeadH
        let spotW = RaceBackdrop.lampSpotW
        for i in lamps {
            under.ellipse(Theme.lampSpot, px(RaceBackdrop.lampM(i)) - spotW / 2, RaceWorld.roadTop - RaceWorld.lampSpotDrop - RaceWorld.lampSpotH, spotW, RaceWorld.lampSpotH)
        }
        for i in lamps { under.circle(Theme.lampGlow, px(RaceBackdrop.lampM(i)), headY, RaceWorld.lampGlowR) }
        for i in lamps {
            let x = px(RaceBackdrop.lampM(i))
            under.rect(Theme.shade2, x - RaceWorld.lampPoleW / 2, railY, RaceWorld.lampPoleW, RaceWorld.lampH)
            under.roundRect(Theme.shade2, x - RaceWorld.lampHeadW / 2, headY, RaceWorld.lampHeadW, RaceWorld.lampHeadH, radius: RaceWorld.lampHeadH / 2)
            under.roundRect(Theme.accent2, x - RaceWorld.lampBulbW / 2, railY + RaceWorld.lampH - RaceWorld.lampBulbDrop, RaceWorld.lampBulbW, RaceWorld.lampBulbH, radius: RaceWorld.lampBulbH / 2)
        }
    }

    private func range(_ first: Int, _ last: Int) -> Range<Int> {
        first..<Swift.max(first, last + 1)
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

    private func boardRange() -> Range<Int> {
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
