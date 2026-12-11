import GrandGearSim
import SpriteKit

struct FrameStats {
    private static let longFrameS = 1.5 / 60.0

    private(set) var count = 0
    private(set) var total = 0.0
    private(set) var worst = 0.0
    private(set) var long = 0

    mutating func add(_ delta: Double) {
        guard delta > 0 else { return }
        count += 1
        total += delta
        worst = Swift.max(worst, delta)
        if delta > FrameStats.longFrameS { long += 1 }
    }

    var summary: String {
        count == 0 ? "" : String(format: "fps %.1f, worst %.1f ms", locale: Locale(identifier: "en_US_POSIX"), Double(count) / total, worst * 1000) + ", long \(long)/\(count)"
    }
}

extension SKLabelNode {
    func fit(_ room: CGFloat) {
        setScale(1)
        let width = frame.width
        if width > room, room > 0 { setScale(room / width) }
    }
}

final class DuelMarks {
    static let markW: CGFloat = 16
    static let labelGap: CGFloat = 24

    let diamond = SKNode()
    let mark = SKShapeNode()
    let label: SKLabelNode
    private var key = Int.min

    init(radius r: CGFloat, labelTop: CGFloat) {
        label = RaceScene.label(FontName.regular, FontSize.small, Theme.muted, x: 0, top: labelTop)
        for (size, color) in [(r + 2, Theme.bg), (r, Theme.accent2)] {
            let path = CGMutablePath()
            path.addLines(between: [CGPoint(x: -size, y: 0), CGPoint(x: 0, y: size), CGPoint(x: size, y: 0), CGPoint(x: 0, y: -size)])
            path.closeSubpath()
            let node = SKShapeNode(path: path)
            node.fillColor = color
            node.strokeColor = .clear
            diamond.addChild(node)
        }
        diamond.zPosition = 2
        mark.strokeColor = .clear
    }

    func add(to parent: SKNode) {
        for node in [diamond, mark, label] { parent.addChild(node) }
    }

    func reset() {
        key = Int.min
    }

    func show(gap: Double, started: Bool, texts: Texts) -> Bool {
        mark.isHidden = !started
        label.isHidden = !started
        let next = RaceScene.gapKey(gap)
        guard started, next != key else { return false }
        key = next
        let level = RaceScene.gapLevelM
        let color = gap >= level ? Theme.accent : gap <= -level ? Theme.stateRisk : Theme.muted
        label.text = RaceScene.gapText(texts, gap)
        label.fontColor = color
        let w = DuelMarks.markW
        let path = CGMutablePath()
        if gap >= level {
            path.addLines(between: [CGPoint(x: 0, y: -7), CGPoint(x: w, y: -7), CGPoint(x: w / 2, y: 7)])
        } else if gap <= -level {
            path.addLines(between: [CGPoint(x: 0, y: 7), CGPoint(x: w, y: 7), CGPoint(x: w / 2, y: -7)])
        }
        if !path.isEmpty { path.closeSubpath() }
        mark.path = path
        mark.fillColor = color
        return true
    }
}

final class RaceScene: SKScene {
    static let viewH: CGFloat = 720
    private static let carScale: CGFloat = 0.7
    private static let clusterX: CGFloat = 24
    private static let clusterY: CGFloat = 458
    private static let infoX: CGFloat = 604
    private static let infoW: CGFloat = 380
    private static let barY: CGFloat = 594
    private static let barH: CGFloat = 12
    private static let hintTop: CGFloat = 450
    private static let edge: CGFloat = 24
    private static let minProgress = 0.03
    private static let arrowInset: CGFloat = 20
    private static let arrowW: CGFloat = 22
    private static let arrowH: CGFloat = 30
    private static let arrowLift: CGFloat = 34
    static let gapLevelM = 0.5
    private static let gapY: CGFloat = 435
    private static let diamondY: CGFloat = 600
    private static let diamondR: CGFloat = 10
    private static let plateTop: CGFloat = 713
    private static let plateY: CGFloat = 455
    private static let plateGapY: CGFloat = 423

    weak var game: RaceGame?
    private let data: GameData
    private let distanceM: Double
    private let duel: Duel?
    private let pixelsPerUnit: CGFloat
    private(set) var cabin: CabinNode?
    private(set) var cabinsBuiltAside = 0
    private var cabinOn: Bool
    private var hudShown = true
    private var runner: RaceRunner
    private let stage = SKNode()
    private let world = SKNode()
    private let roadside: RaceWorld
    private let hud = SKNode()
    private let car: CarNode
    private let rivalCar: CarNode?
    private let marks = DuelMarks(radius: RaceScene.diamondR, labelTop: RaceScene.gapY + 13)
    private let cluster: ClusterNode
    private let distanceLabel: SKLabelNode
    private let distanceValue: SKLabelNode
    private let timeLabel: SKLabelNode
    private let timeValue: SKLabelNode
    private let pace: SKLabelNode
    private let hint: SKLabelNode
    private let bar = SKShapeNode()
    private let plateRim = SKShapeNode()
    private let plate = SKShapeNode()
    private var plateKey: Bool?
    private var insetLeft: CGFloat = 0
    private var insetRight: CGFloat = 0
    private var noseX: CGFloat = RaceCamera.carX
    private var visible: CGFloat = RaceCamera.viewW
    private var shownM = 0.0
    private var rivalShownM = 0.0
    private var framePathM = 0.0
    private var rivalFramePathM = 0.0
    private var cameraM = 0.0
    private var cameraPathM = 0.0
    private var tireForce: CGFloat = 0
    private var fx: RaceEffects
    private var rivalFx: RaceEffects?
    private var duelCamera = RaceDuelCamera()
    private var frameZoom: CGFloat = 1
    private let arrow = SKShapeNode()
    private var infoRoom: CGFloat = RaceScene.infoW
    private var lastTime: TimeInterval?
    private var shownSeconds = 0.0
    private var shownAccel = 0.0
    private var soundRpm: Double
    private var cues: RaceCues
    private var knockPulses: PulseTimer
    private let tires = Sounds.shared.voice(.tires)
    private var stats = FrameStats()
    private var distanceKey = Int.min
    private var timeKey = Int.min
    private var paceKey = Int.min
    private var barKey = Int.min

    init(data: GameData, distanceM: Double, duel: Duel? = nil, cabin: Bool, size: CGSize, pixelsPerUnit: CGFloat, lesson: PrologueStep? = nil) throws {
        self.data = data
        self.distanceM = distanceM
        self.duel = duel
        self.pixelsPerUnit = pixelsPerUnit
        cabinOn = cabin
        runner = try RaceRunner(
            car: data.car, distanceM: distanceM, autoShift: RaceGame.autoShift(duel: duel, lesson: lesson), suspension: data.suspension, rival: duel?.opponent, lesson: lesson,
            lights: data.shiftLights
        )
        rivalCar = duel.map { CarNode(art: $0.art, pixelsPerUnit: pixelsPerUnit * RaceWorld.rivalScale) }
        roadside = RaceWorld(distanceM: distanceM, farLane: duel != nil)
        fx = RaceScene.effects(data)
        rivalFx = duel.map(RaceScene.rivalEffects)
        soundRpm = data.car.engine.idleRpm
        cues = RaceCues(turbo: data.turbo)
        knockPulses = PulseTimer(KnockHaptics(spec: data.tune.haptics))
        car = CarNode(art: data.carArt, pixelsPerUnit: pixelsPerUnit * RaceScene.carScale)
        cluster = ClusterNode(art: data.cluster, car: data.car, texts: data.texts, pixelsPerUnit: pixelsPerUnit)
        let x = RaceScene.infoX
        distanceLabel = RaceScene.label(FontName.regular, FontSize.small, Theme.muted, x: x, top: 704)
        distanceValue = RaceScene.label(FontName.bold, FontSize.title, Theme.text, x: x, top: 672)
        timeLabel = RaceScene.label(FontName.regular, FontSize.small, Theme.muted, x: x, top: 576)
        timeValue = RaceScene.label(FontName.bold, FontSize.title, Theme.text, x: x, top: 544)
        pace = RaceScene.label(FontName.regular, FontSize.small, Theme.muted, x: x, top: 482)
        hint = RaceScene.label(FontName.bold, FontSize.title, Theme.text, x: 0, top: RaceScene.hintTop)
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = Theme.bg
        build()
        layout()
        if cabin { setCabin(true) } else { prepareCabin() }
        draw()
    }

    required init?(coder: NSCoder) {
        nil
    }

    static func label(_ font: String, _ size: CGFloat, _ color: UIColor, x: CGFloat, top: CGFloat) -> SKLabelNode {
        let node = SKLabelNode(fontNamed: font)
        node.fontSize = size
        node.fontColor = color
        node.horizontalAlignmentMode = .left
        node.verticalAlignmentMode = .top
        node.position = CGPoint(x: x, y: top)
        return node
    }

    private func build() {
        addChild(stage)
        stage.addChild(world)
        roadside.under.node.zPosition = 1
        world.addChild(roadside.under.node)
        roadside.texts.zPosition = 2
        world.addChild(roadside.texts)
        roadside.lines.node.zPosition = 3
        world.addChild(roadside.lines.node)
        roadside.rivalSmoke.node.zPosition = 9.5
        world.addChild(roadside.rivalSmoke.node)
        roadside.smoke.node.zPosition = 11
        world.addChild(roadside.smoke.node)
        if let rivalCar {
            rivalCar.setScale(RaceWorld.rivalScale)
            rivalCar.zPosition = 9
            world.addChild(rivalCar)
            let h = RaceScene.arrowH / 2
            let path = CGMutablePath()
            path.addLines(between: [.zero, CGPoint(x: -RaceScene.arrowW, y: h), CGPoint(x: -RaceScene.arrowW, y: -h)])
            path.closeSubpath()
            arrow.path = path
            arrow.fillColor = Theme.accent2
            arrow.strokeColor = .clear
            arrow.zPosition = 12
            arrow.isHidden = true
            world.addChild(arrow)
        }
        car.setScale(RaceScene.carScale)
        car.zPosition = 10
        car.position = CGPoint(x: -CarArt.length * RaceScene.carScale, y: RaceCamera.groundY)
        world.addChild(car)
        hud.zPosition = 20
        stage.addChild(hud)

        for (node, color) in [(plateRim, Theme.shade2), (plate, Theme.panel)] {
            node.fillColor = color
            node.strokeColor = .clear
            hud.addChild(node)
        }
        cluster.position = CGPoint(x: RaceScene.clusterX, y: RaceScene.clusterY)
        hud.addChild(cluster)
        let trackBar = SKShapeNode(rect: CGRect(x: RaceScene.infoX, y: RaceScene.barY, width: RaceScene.infoW, height: RaceScene.barH), cornerRadius: RaceScene.barH / 2)
        trackBar.fillColor = Theme.track
        trackBar.strokeColor = .clear
        hud.addChild(trackBar)
        bar.fillColor = Theme.accent
        bar.strokeColor = .clear
        bar.zPosition = 1
        hud.addChild(bar)
        if duel != nil {
            marks.mark.position = CGPoint(x: RaceScene.infoX, y: RaceScene.gapY)
            marks.label.position.x = RaceScene.infoX + DuelMarks.labelGap
            marks.add(to: hud)
        }
        distanceLabel.text = data.texts.get("grand_gear_race_hud_distance_label")
        timeLabel.text = data.texts.get("grand_gear_race_hud_time_label")
        for node in [distanceLabel, distanceValue, timeLabel, timeValue, pace] { hud.addChild(node) }
        hint.text = data.texts.get("grand_gear_race_hint_start")
        hint.horizontalAlignmentMode = .center
        hint.zPosition = 20
        stage.addChild(hint)
    }

    func setCabin(_ on: Bool) {
        cabinOn = on
        if cabin == nil { adopt(RaceScene.makeCabin(data, duel, visible: visible, pixelsPerUnit: pixelsPerUnit)) }
        showView()
    }

    private func prepareCabin() {
        let data = data
        let duel = duel
        let visible = visible
        let pixelsPerUnit = pixelsPerUnit
        DispatchQueue.global(qos: .userInitiated).async {
            let made = RaceScene.makeCabin(data, duel, visible: visible, pixelsPerUnit: pixelsPerUnit)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.cabinsBuiltAside += 1
                guard self.cabin == nil else { return }
                self.adopt(made)
                self.showView()
            }
        }
    }

    private static func makeCabin(_ data: GameData, _ duel: Duel?, visible: CGFloat, pixelsPerUnit: CGFloat) -> CabinNode {
        let look = duel.flatMap { duel in data.rears[duel.opponent.id].map { RivalLook(art: $0, paint: CockpitRival.paint(duel.art)) } }
        return CabinNode(art: data.cockpit, car: data.car, texts: data.texts, duel: duel != nil, visible: visible, pixelsPerUnit: pixelsPerUnit, rival: look)
    }

    private func adopt(_ made: CabinNode) {
        made.zPosition = 15
        made.layout(visible: visible)
        stage.addChild(made)
        cabin = made
        distanceKey = Int.min
        timeKey = Int.min
        paceKey = Int.min
    }

    private func showView() {
        world.isHidden = cabinOn
        hud.isHidden = cabinOn || !hudShown
        cabin?.isHidden = !cabinOn
        cabin?.info.isHidden = !hudShown
    }

    func setInsets(left: CGFloat, right: CGFloat) {
        insetLeft = left
        insetRight = right
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        layout()
    }

    private func layout() {
        guard size.height > 0, stage.parent != nil else { return }
        let k = size.height / RaceScene.viewH
        stage.setScale(k)
        visible = size.width / k
        FarHouses.warm(distanceM: distanceM, visible: visible)
        let left = insetLeft / k
        noseX = left + RaceCamera.carX
        hud.position = CGPoint(x: left, y: 0)
        let hintFrom = noseX + RaceScene.edge
        let hintRoom = visible - insetRight / k - RaceScene.edge - hintFrom
        hint.position = CGPoint(x: hintFrom + hintRoom / 2, y: RaceScene.hintTop)
        hint.fit(hintRoom)
        infoRoom = visible - insetRight / k - left - RaceScene.infoX - RaceScene.edge
        for node in [distanceLabel, distanceValue, timeLabel, timeValue, pace] { node.fit(infoRoom) }
        marks.label.fit(infoRoom - DuelMarks.labelGap)
        cabin?.layout(visible: visible)
    }

    func resetClock() {
        lastTime = nil
        runner.dropLeftover()
    }

    func restart() throws {
        runner = try RaceRunner(car: data.car, distanceM: distanceM, autoShift: game?.autoShift ?? true, suspension: data.suspension, rival: duel?.opponent, lesson: game?.lesson, lights: data.shiftLights)
        marks.reset()
        cabin?.marks?.reset()
        shownAccel = 0
        shownM = 0
        rivalShownM = 0
        framePathM = 0
        rivalFramePathM = 0
        cameraM = 0
        cameraPathM = 0
        fx = RaceScene.effects(data)
        rivalFx = duel.map(RaceScene.rivalEffects)
        duelCamera = RaceDuelCamera()
        frameZoom = 1
        soundRpm = data.car.engine.idleRpm
        cues = RaceCues(turbo: data.turbo)
        knockPulses = PulseTimer(KnockHaptics(spec: data.tune.haptics))
        tires.stop()
        stats = FrameStats()
        lastTime = nil
        hudShown = true
        showView()
        draw()
    }

    override func update(_ currentTime: TimeInterval) {
        let delta = lastTime.map { currentTime - $0 } ?? 0
        lastTime = currentTime
        guard let game else { return }
        shownSeconds += delta
        let race = runner.race
        let speedBefore = race.speed
        let timeBefore = race.time
        let wasFinished = race.finished
        race.autoShift = game.autoShift
        if game.pendingShift != 0 {
            runner.shift(game.pendingShift)
            game.pendingShift = 0
        }
        let even = runner.advance(delta: delta, gas: game.gasHeld)
        if runner.holding != game.shiftHold { game.shiftHold = runner.holding }
        if runner.started, !wasFinished { stats.add(delta) }
        if runner.started, !game.started { game.markStarted() }
        let shownBefore = shownM
        shownM = RaceCamera.shownPath(before: shownM, path: race.x, speedMs: race.speed, leftover: runner.leftover, finish: distanceM)
        framePathM = shownM - shownBefore
        if let rival = runner.rival {
            let rivalBefore = rivalShownM
            rivalShownM = RaceCamera.shownPath(before: rivalShownM, path: rival.x, speedMs: rival.speed, leftover: rival.finished ? 0 : runner.leftover, finish: distanceM)
            rivalFramePathM = rivalShownM - rivalBefore
        }
        let simSeconds = race.time - timeBefore
        if race.finished || !runner.started {
            shownAccel = CarSquat.follow(shown: shownAccel, accel: 0, delta: delta)
        } else if simSeconds > 0 {
            shownAccel = CarSquat.follow(shown: shownAccel, accel: CarSquat.accel(speedBefore: speedBefore, speedNow: race.speed, simSeconds: simSeconds), delta: delta)
        }
        if race.finished, !wasFinished {
            hudShown = false
            showView()
            game.finish(race.result(), frames: stats.summary, log: runner.runLog, shifts: runner.shifts)
        }
        let running = runner.started && !race.finished
        let gas = running && game.gasHeld
        soundRpm = race.finished ? EngineRpm.settle(shown: soundRpm, idleRpm: data.car.engine.idleRpm, delta: delta) : race.rpm
        let limiter = gas && !race.shifting && race.rpm >= data.car.engine.redlineRpm - 1.0
        game.sound?.update(rpm: soundRpm, throttleTarget: gas ? 1 : 0, delta: delta, limiter: limiter, shifting: running && race.shifting)
        Sounds.shared.play(cues.step(started: runner.started, gear: race.gear, finished: race.finished))
        if knockPulses.tick(delta * 1000.0, running ? RaceCues.knockSeverity(race.knockRisk) : 0) > 0 { Sounds.shared.play(.knock) }
        tireForce = RaceFx.smokeForce(started: runner.started, throttle: gas, gear: race.gear, shifting: race.shifting, speedMs: race.speed)
        tires.set(Float(tireForce) * Sfx.tires.volume)
        frameEffects(CGFloat(even))
        draw()
    }

    private static func effects(_ data: GameData) -> RaceEffects {
        RaceEffects(
            drivetrain: data.car.body.drivetrain,
            rearM: Double((CarArt.length - data.carArt.rearX) * RaceScene.carScale / RaceCamera.ppm),
            frontM: Double((CarArt.length - data.carArt.frontX) * RaceScene.carScale / RaceCamera.ppm)
        )
    }

    private static func rivalEffects(_ duel: Duel) -> RaceEffects {
        RaceEffects(
            drivetrain: duel.opponent.body.drivetrain,
            rearM: Double((CarArt.length - duel.art.rearX) * RaceWorld.rivalScale / RaceCamera.ppm),
            frontM: Double((CarArt.length - duel.art.frontX) * RaceWorld.rivalScale / RaceCamera.ppm)
        )
    }

    private func frameEffects(_ delta: CGFloat) {
        let race = runner.race
        let speed = CGFloat(race.speed)
        let running = runner.started && !race.finished && !runner.holding
        let speedZoom = RaceCamera.zoom(race.speed)
        let rival = runner.rival
        if rival != nil { duelCamera.frame(delta, gapM: rivalShownM - shownM, speedZoom: speedZoom, homeX: noseX + fx.leadPx, running: running, lo: insetLeft / stage.xScale, hi: visible - insetRight / stage.xScale) }
        frameZoom = duelCamera.zoom(speedZoom)
        fx.frame(delta, noseM: shownM, speedMs: speed, accelMs2: CGFloat(shownAccel), smoke: runner.holding ? 0 : tireForce, running: running, screenSpeed: RaceCamera.screenSpeed(race.speed) * duelCamera.zoomShare, span: visible)
        if let rival, let rivalFx {
            rivalFx.trail(delta, noseM: rivalShownM, smoke: runner.holding ? 0 : RaceDuel.rivalSmoke(started: runner.started, finished: rival.finished, gear: rival.gear, shifting: rival.shifting, speedMs: rival.speed))
        }
        let cameraBefore = cameraM
        cameraM = RaceFx.cameraM(before: cameraM, noseM: shownM, leadPx: fx.leadPx + duelCamera.shiftPx, zoom: frameZoom)
        cameraPathM = cameraM - cameraBefore
    }

    private func draw() {
        let race = runner.race
        let texts = data.texts
        if !cabinOn {
            let zoom = frameZoom
            world.setScale(zoom)
            world.position = CGPoint(x: noseX, y: RaceCamera.groundY * (1 - zoom) - fx.shakePx)
            roadside.draw(carM: cameraM, zoom: zoom, noseX: noseX, visible: visible, smearM: RaceRoad.smear(cameraPathM), fx: fx, rivalFx: rivalFx)
            car.position.x = roadside.px(shownM) - CarArt.length * RaceScene.carScale
        }
        let wheelRadius = data.carArt.wheelY * RaceScene.carScale
        car.update(wheelAngle: RaceCamera.wheelAngle(shownM, wheelRadius: wheelRadius), pitchDeg: CarSquat.pitch(accelMs2: shownAccel), spinArc: RaceFx.spinArc(framePathM, wheelRadius: wheelRadius))
        cluster.update(
            rpm: race.rpm, speedMs: race.speed, gear: race.gear, shifting: race.shifting,
            lampsShown: data.shiftLights.shown(car: data.car, rpm: race.rpm, seconds: shownSeconds)
        )
        hint.isHidden = runner.started || cabinOn

        let metres = Int(race.x.rounded())
        if metres != distanceKey {
            distanceKey = metres
            distanceValue.text = texts.format("grand_gear_race_hud_distance", texts.number(race.x, digits: 0), texts.number(distanceM, digits: 0))
            distanceValue.fit(infoRoom)
            cabin?.show(distance: distanceValue.text ?? "")
        }
        let hundredths = Int((race.time * 100).rounded())
        if hundredths != timeKey {
            timeKey = hundredths
            timeValue.text = texts.format("grand_gear_race_hud_time", texts.number(race.time))
            timeValue.fit(infoRoom)
            cabin?.show(time: timeValue.text ?? "")
        }
        let kmh = race.speed * Units.msToKmh
        let mph = race.speed * Units.msToMph
        let speedKey = Int(kmh.rounded()) * 1000 + Int(mph.rounded())
        if speedKey != paceKey {
            paceKey = speedKey
            pace.text = texts.format("grand_gear_race_hud_kmh", texts.number(kmh, digits: 0)) + "  " + texts.format("grand_gear_race_hud_mph", texts.number(mph, digits: 0))
            pace.fit(infoRoom)
            cabin?.show(kmh: texts.number(kmh, digits: 0), mph: texts.number(mph, digits: 0))
        }
        let progress = Swift.min(1, Swift.max(RaceScene.minProgress, race.x / distanceM))
        if cabinOn {
            cabin?.update(
                rpm: race.rpm, speedMs: race.speed, gear: race.gear, shifting: race.shifting,
                lampsShown: data.shiftLights.shown(car: data.car, rpm: race.rpm, seconds: shownSeconds), progress: progress, started: runner.started,
                pathM: shownM, framePathM: framePathM, rivalGapM: duel != nil && runner.started ? rivalShownM - shownM : 0
            )
        }
        drawRival()
        showPlate(tall: duel != nil && runner.started)
        let width = (RaceScene.infoW * CGFloat(progress)).rounded()
        if Int(width) != barKey {
            barKey = Int(width)
            bar.path = CGPath(
                roundedRect: CGRect(x: RaceScene.infoX, y: RaceScene.barY, width: Swift.max(width, RaceScene.barH), height: RaceScene.barH),
                cornerWidth: RaceScene.barH / 2, cornerHeight: RaceScene.barH / 2, transform: nil
            )
        }
    }

    private func showPlate(tall: Bool) {
        guard plateKey != tall else { return }
        plateKey = tall
        let y = tall ? RaceScene.plateGapY : RaceScene.plateY
        let x = RaceScene.infoX - 16
        let w = RaceScene.infoW + 32
        let h = RaceScene.plateTop - y
        plateRim.path = CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: 12, cornerHeight: 12, transform: nil)
        plate.path = CGPath(roundedRect: CGRect(x: x + 2, y: y + 2, width: w - 4, height: h - 4), cornerWidth: 10, cornerHeight: 10, transform: nil)
    }

    static func gapKey(_ gapM: Double) -> Int {
        let meters = Int(abs(gapM).rounded())
        if gapM >= gapLevelM { return meters }
        if gapM <= -gapLevelM { return -meters - 1 }
        return Int.min + 1
    }

    static func gapText(_ texts: Texts, _ gapM: Double) -> String {
        let meters = String(Int(abs(gapM).rounded()))
        if gapM >= gapLevelM { return texts.format("grand_gear_campaign_gap_ahead", meters) }
        if gapM <= -gapLevelM { return texts.format("grand_gear_campaign_gap_behind", meters) }
        return texts.get("grand_gear_campaign_gap_level")
    }

    private func drawRival() {
        guard let duel, let rival = runner.rival, let rivalCar else { return }
        let race = runner.race
        let rivalNoseX = RaceCamera.screenX(rivalShownM - cameraM, zoom: frameZoom, noseX: noseX)
        let side = RaceDuel.arrowSide(tailX: rivalNoseX - RaceDuel.rivalLength * frameZoom, noseX: rivalNoseX, lo: 0, hi: visible)
        rivalCar.isHidden = side != 0
        rivalCar.position = CGPoint(x: roadside.px(rivalShownM) - RaceDuel.rivalLength, y: RaceWorld.rivalGroundY)
        arrow.isHidden = side == 0
        if side != 0 {
            let tip = side > 0 ? visible - insetRight / stage.xScale - RaceScene.arrowInset : insetLeft / stage.xScale + RaceScene.arrowInset
            arrow.position = CGPoint(x: (tip - noseX) / frameZoom, y: RaceWorld.rivalGroundY + RaceScene.arrowLift)
            arrow.xScale = CGFloat(side) / frameZoom
            arrow.yScale = 1 / frameZoom
        }
        let rivalRadius = duel.art.wheelY * RaceWorld.rivalScale
        rivalCar.update(wheelAngle: RaceCamera.wheelAngle(rivalShownM, wheelRadius: rivalRadius), pitchDeg: 0, spinArc: RaceFx.spinArc(rivalFramePathM, wheelRadius: rivalRadius))
        let share = Swift.min(Swift.max(rival.x / distanceM, 0), 1)
        marks.diamond.position = CGPoint(x: RaceScene.infoX + RaceScene.infoW * CGFloat(share), y: RaceScene.diamondY)
        let gap = race.x - rival.x
        if marks.show(gap: gap, started: runner.started, texts: data.texts) { marks.label.fit(infoRoom - DuelMarks.labelGap) }
        if cabinOn { cabin?.showRival(share: share, gap: gap, started: runner.started, texts: data.texts) }
    }
}
