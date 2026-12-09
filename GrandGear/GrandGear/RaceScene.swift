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
    private static let ppm: CGFloat = 20
    private static let roadTop: CGFloat = 330
    private static let roadBottom: CGFloat = 230
    private static let carScale: CGFloat = 0.7
    private static let carSink: CGFloat = 14
    private static let carScreenX: CGFloat = 360
    private static let clusterX: CGFloat = 24
    private static let clusterY: CGFloat = 458
    private static let infoX: CGFloat = 604
    private static let infoW: CGFloat = 380
    private static let barY: CGFloat = 594
    private static let barH: CGFloat = 12
    private static let hintTop: CGFloat = 430
    private static let edge: CGFloat = 24
    private static let minProgress = 0.03
    private static let rivalScale: CGFloat = 0.6
    private static let farLaneH: CGFloat = 40
    static let gapLevelM = 0.5
    private static let gapY: CGFloat = 435
    private static let diamondY: CGFloat = 600
    private static let diamondR: CGFloat = 10

    weak var game: RaceGame?
    private let data: GameData
    private let distanceM: Double
    private let duel: Duel?
    private let pixelsPerUnit: CGFloat
    private var cabin: CabinNode?
    private var cabinOn: Bool
    private var hudShown = true
    private var runner: RaceRunner
    private let stage = SKNode()
    private let road = SKNode()
    private let hud = SKNode()
    private let ground = SKSpriteNode(color: Theme.panel, size: .zero)
    private let lane = SKSpriteNode(color: Theme.track, size: .zero)
    private let car: CarNode
    private let farLane = SKSpriteNode(color: Theme.shade1, size: .zero)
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
    private var insetLeft: CGFloat = 0
    private var insetRight: CGFloat = 0
    private var noseX: CGFloat = RaceScene.carScreenX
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
        rivalCar = duel.map { CarNode(art: $0.art, pixelsPerUnit: pixelsPerUnit * RaceScene.rivalScale) }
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
        setCabin(cabin)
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
        ground.anchorPoint = .zero
        lane.anchorPoint = .zero
        lane.position = CGPoint(x: 0, y: RaceScene.roadBottom)
        lane.zPosition = 1
        stage.addChild(ground)
        stage.addChild(lane)
        if let rivalCar {
            farLane.anchorPoint = .zero
            farLane.position = CGPoint(x: 0, y: RaceScene.roadTop)
            farLane.zPosition = 1
            stage.addChild(farLane)
            rivalCar.setScale(RaceScene.rivalScale)
            rivalCar.zPosition = 9
            stage.addChild(rivalCar)
        }
        road.zPosition = 2
        stage.addChild(road)
        buildRoad()
        car.setScale(RaceScene.carScale)
        car.zPosition = 10
        stage.addChild(car)
        hud.zPosition = 20
        stage.addChild(hud)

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

    private func buildRoad() {
        let height = RaceScene.roadTop - RaceScene.roadBottom
        func strip(_ color: UIColor, metres: Double, width: CGFloat) {
            let node = SKSpriteNode(color: color, size: CGSize(width: width, height: height))
            node.anchorPoint = .zero
            node.position = CGPoint(x: CGFloat(metres) * RaceScene.ppm - width / 2, y: RaceScene.roadBottom)
            road.addChild(node)
        }
        var mark = 0
        while Double(mark * 100) <= distanceM {
            strip(Theme.muted, metres: Double(mark * 100), width: 4)
            let number = RaceScene.label(FontName.regular, FontSize.roadMark, Theme.text, x: CGFloat(mark * 100) * RaceScene.ppm + 6, top: RaceScene.roadBottom - 8)
            number.text = String(mark * 100)
            road.addChild(number)
            mark += 1
        }
        for metres in [Sim.eighthMileM, Sim.quarterMileM] where metres < distanceM {
            strip(Theme.accent2, metres: metres, width: 6)
        }
        for i in 0..<10 {
            let square = SKSpriteNode(color: i % 2 == 0 ? Theme.text : Theme.bg, size: CGSize(width: 14, height: 10))
            square.anchorPoint = .zero
            square.position = CGPoint(x: CGFloat(distanceM) * RaceScene.ppm, y: RaceScene.roadBottom + CGFloat(i) * 10)
            road.addChild(square)
        }
    }

    func setCabin(_ on: Bool) {
        cabinOn = on
        if on, cabin == nil {
            let made = CabinNode(art: data.cockpit, car: data.car, texts: data.texts, duel: duel != nil, visible: size.width / stage.xScale, pixelsPerUnit: pixelsPerUnit)
            made.zPosition = 15
            stage.addChild(made)
            cabin = made
            distanceKey = Int.min
            timeKey = Int.min
            paceKey = Int.min
        }
        showView()
    }

    private func showView() {
        for node in [ground, lane, road, car, farLane] as [SKNode] { node.isHidden = cabinOn }
        rivalCar?.isHidden = cabinOn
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
        let visible = size.width / k
        let left = insetLeft / k
        ground.size = CGSize(width: visible, height: RaceScene.roadBottom)
        lane.size = CGSize(width: visible, height: RaceScene.roadTop - RaceScene.roadBottom)
        farLane.size = CGSize(width: visible, height: RaceScene.farLaneH)
        noseX = left + RaceScene.carScreenX
        car.position = CGPoint(x: noseX - CarArt.length * RaceScene.carScale, y: RaceScene.roadTop - RaceScene.carSink)
        hud.position = CGPoint(x: left, y: 0)
        let hintFrom = noseX + RaceScene.edge
        let hintRoom = visible - insetRight / k - RaceScene.edge - hintFrom
        hint.position = CGPoint(x: hintFrom + hintRoom / 2, y: RaceScene.hintTop)
        hint.fit(hintRoom)
        infoRoom = visible - insetRight / k - left - RaceScene.infoX - RaceScene.edge
        for node in [distanceLabel, distanceValue, timeLabel, timeValue, pace] { node.fit(infoRoom) }
        marks.label.fit(infoRoom - DuelMarks.labelGap)
        road.position = CGPoint(x: noseX - CGFloat(runner.race.x) * RaceScene.ppm, y: 0)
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
        runner.advance(delta: delta, gas: game.gasHeld)
        if runner.holding != game.shiftHold { game.shiftHold = runner.holding }
        if runner.started, !wasFinished { stats.add(delta) }
        if runner.started, !game.started { game.markStarted() }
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
        tires.set(RaceCues.tires(started: runner.started, throttle: gas, gear: race.gear, shifting: race.shifting, speedMs: race.speed) * Sfx.tires.volume)
        draw()
    }

    private func draw() {
        let race = runner.race
        let texts = data.texts
        road.position.x = noseX - CGFloat(race.x) * RaceScene.ppm
        let turn = (race.x / data.car.body.wheelRadiusM).truncatingRemainder(dividingBy: 2 * Double.pi)
        car.update(wheelAngle: -CGFloat(turn), pitchDeg: CarSquat.pitch(accelMs2: shownAccel))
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
                lampsShown: data.shiftLights.shown(car: data.car, rpm: race.rpm, seconds: shownSeconds), progress: progress, started: runner.started
            )
        }
        drawRival()
        let width = (RaceScene.infoW * CGFloat(progress)).rounded()
        if Int(width) != barKey {
            barKey = Int(width)
            bar.path = CGPath(
                roundedRect: CGRect(x: RaceScene.infoX, y: RaceScene.barY, width: Swift.max(width, RaceScene.barH), height: RaceScene.barH),
                cornerWidth: RaceScene.barH / 2, cornerHeight: RaceScene.barH / 2, transform: nil
            )
        }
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
        rivalCar.position = CGPoint(
            x: noseX + CGFloat(rival.x - race.x) * RaceScene.ppm - CarArt.length * RaceScene.rivalScale,
            y: RaceScene.roadTop + RaceScene.farLaneH - RaceScene.carSink * RaceScene.rivalScale
        )
        let turn = (rival.x / duel.opponent.body.wheelRadiusM).truncatingRemainder(dividingBy: 2 * Double.pi)
        rivalCar.update(wheelAngle: -CGFloat(turn), pitchDeg: 0)
        let share = Swift.min(Swift.max(rival.x / distanceM, 0), 1)
        marks.diamond.position = CGPoint(x: RaceScene.infoX + RaceScene.infoW * CGFloat(share), y: RaceScene.diamondY)
        let gap = race.x - rival.x
        if marks.show(gap: gap, started: runner.started, texts: data.texts) { marks.label.fit(infoRoom - DuelMarks.labelGap) }
        if cabinOn { cabin?.showRival(share: share, gap: gap, started: runner.started, texts: data.texts) }
    }
}
