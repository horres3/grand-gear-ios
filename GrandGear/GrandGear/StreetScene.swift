import GrandGearSim
import SpriteKit
import UIKit

final class HubState {
    static let shared = HubState()
    static let camKey = "hubCamX"
    static let turnKey = "hubTurn"
    static let faceKey = "hubFaceTarget"
    static let wheelKey = "hubWheelAngle"
    static let lightThemeKey = "lightTheme"

    var camX: CGFloat = 0
    var turn: Float = 1
    var faceTarget: Float = 1
    var wheelAngle: CGFloat = 0
    var clock: Float = 0
    let seed = Int64.random(in: .min ... .max)

    init(_ store: UserDefaults = .standard) {
        func finite(_ key: String, _ fallback: Double) -> Double {
            guard let value = store.object(forKey: key) as? Double, value.isFinite else { return fallback }
            return value
        }
        camX = CGFloat(Swift.max(finite(HubState.camKey, 0), 0))
        turn = Float(Swift.min(Swift.max(finite(HubState.turnKey, 1), -1), 1))
        faceTarget = finite(HubState.faceKey, 1) < 0 ? -1 : 1
        wheelAngle = CGFloat(finite(HubState.wheelKey, 0))
    }

    func save(_ store: UserDefaults = .standard) {
        store.set(Double(camX), forKey: HubState.camKey)
        store.set(Double(turn), forKey: HubState.turnKey)
        store.set(Double(faceTarget), forKey: HubState.faceKey)
        store.set(Double(wheelAngle), forKey: HubState.wheelKey)
    }

    static var lightTheme: Bool {
        get { UserDefaults.standard.bool(forKey: lightThemeKey) }
        set { UserDefaults.standard.set(newValue, forKey: lightThemeKey) }
    }
}

enum HubSpot: CaseIterable {
    case garage, box, track, settings

    var key: String {
        switch self {
        case .garage: return "grand_gear_hub_spot_garage"
        case .box: return "grand_gear_hub_spot_box"
        case .track: return "grand_gear_hub_spot_track"
        case .settings: return "grand_gear_hub_spot_settings"
        }
    }

    var id: String {
        switch self {
        case .garage: return "hubGarage"
        case .box: return "hubBox"
        case .track: return "hubTrack"
        case .settings: return "hubSettings"
        }
    }

    var place: (x: CGFloat, w: CGFloat, h: CGFloat) {
        switch self {
        case .garage: return (120, 640, 330)
        case .box: return (1500, 260, 230)
        case .track: return (2420, 760, 320)
        case .settings: return (3380, 180, 230)
        }
    }
}

struct StreetPlaque {
    let spot: HubSpot
    let label: String
    let x: CGFloat
    let w: CGFloat
    let h: CGFloat
    let plaqueW: CGFloat

    var cx: CGFloat { x + w / 2 }
    var plaqueY: CGFloat { StreetScene.ground + h + 4 }
}

final class StreetScene: SKScene {
    static let worldW = CGFloat(Hub.worldW)
    static let viewH: CGFloat = 720
    static let ground: CGFloat = 170
    static let plaqueH: CGFloat = 64
    static let button: CGFloat = 84
    static let buttonMargin: CGFloat = 28
    private static let dragSlop: CGFloat = 14
    private static let friction: CGFloat = 3.5
    private static let streetCarLength: CGFloat = 250
    private static let streetCarY: CGFloat = 22
    private static let turnSpeed: Float = 2.2
    private static let turnMinSpeed: CGFloat = 150
    private static let buttonHideStart: CGFloat = 700
    private static let buttonHideSpan: CGFloat = 420
    private static let maxFrameS: Float = 0.1
    private static let farLaneY: CGFloat = 62
    private static let wallY: Float = 150
    private static let vanDoorY: Float = 128
    private static let vanStop: Float = 440
    private static let vanArriveRun: Float = 1500
    private static let vanLeaveRun: Float = 900
    private static let vanLength: CGFloat = 260
    private static let vanLampHeight: CGFloat = 75
    private static let beamLength: CGFloat = 200
    private static let panelX: CGFloat = 136
    private static let panelY: CGFloat = ground + 30
    private static let panelW: CGFloat = 140
    private static let panelH: CGFloat = 140
    private static let rollerReach: Float = 30
    private static let queueCarLength: CGFloat = 220
    private static let starSpan: CGFloat = 1800
    private static let cloudSpan: CGFloat = 2000
    private static let stars = 90
    private static let clouds = 7
    private static let skySeed: Int64 = 20261114
    private static let rayX: CGFloat = 262
    private static let rayY: CGFloat = 146
    private static let kingCarX: CGFloat = 820
    private static let cameraFollow: CGFloat = 3
    private static let yoursY: CGFloat = 150
    private static let yoursH: CGFloat = 46
    private static let farHousesParallax: CGFloat = 0.5
    private static let farHousesSink: CGFloat = 10
    private static let mentorHeight: CGFloat = 78
    private static let squatPivot = CGFloat(CarSquat.pivot)
    private static let queue: [(id: String, x: CGFloat, idling: Bool)] = [
        ("apex_ultra", 2570, true), ("zephyr_37", 2330, false), ("horizon_gtx", 2090, false), ("vanguard_v8", 2960, false),
    ]

    private struct Star { let x: CGFloat; let y: CGFloat; let r: CGFloat; let speed: CGFloat; let shift: CGFloat }
    private struct Cloud { let x: CGFloat; let y: CGFloat; let w: CGFloat; let speed: CGFloat }
    private struct Figure { let look: HubLook; let x: CGFloat; let y: CGFloat; let dir: Int; let pose: Pose; let stride: CGFloat; let phone: Bool }
    enum Pose { case stand, walk, spray, roll }

    let state: HubState
    private let data: GameData
    private let wallet: Wallet
    private let tone: HubScene
    private let crowd: HubCrowd
    private let graffiti: GraffitiCycle
    private let worker = HubLook(skin: 1, top: 4, legs: 5, height: 72, sway: 0)
    private let starList: [Star]
    private let cloudList: [Cloud]
    let plaques: [StreetPlaque]
    private let world = SKNode()
    private let back = SceneCanvas()
    private let people = SceneCanvas()
    private let queueSmoke = SceneCanvas()
    private let queueBeams = SceneCanvas()
    private let vanBeam = SceneCanvas()
    private let prologue = SceneCanvas()
    private let puffs = SceneCanvas()
    private let front = SceneCanvas()
    private let tagShadow = SKLabelNode(fontNamed: FontName.bold)
    private let tagLabel = SKLabelNode(fontNamed: FontName.bold)
    private var plaqueLabels: [SKLabelNode] = []
    private let engineLabel = SKLabelNode(fontNamed: FontName.regular)
    private let toastLabel = SKLabelNode(fontNamed: FontName.bold)
    private let yoursLabels = [SKLabelNode(fontNamed: FontName.bold), SKLabelNode(fontNamed: FontName.regular), SKLabelNode(fontNamed: FontName.bold)]
    private let streetCar: CarNode
    private var queueCars: [CarNode] = []
    private let kingCar: CarNode
    private let van: CarNode
    private let sky: SKTexture
    private let moonDisk: SKTexture
    private let gearButton: SKTexture
    private let gearSign: SKTexture
    private let pixelsPerUnit: CGFloat
    private let titleCap: CGFloat
    private let uiCap: CGFloat
    private let smallCap: CGFloat
    private var visible: CGFloat = 1280
    private var vel: CGFloat = 0
    private var touching = false
    private var dragged = false
    private var downX: CGFloat = 0
    private var lastX: CGFloat = 0
    private var lastTime: TimeInterval = 0
    private var lastFrame: TimeInterval?
    private var lastCamX: CGFloat
    private var wantedFace: Float
    private(set) var settingsButton: CGFloat = 1
    private(set) var toast: CGFloat = 0
    private var engineSecond = Int64.min
    private var engineBadge = EngineBadge(open: false, leftMs: nil, ready: false)
    var open: (HubSpot) -> Void = { _ in }
    var tapsBlocked: () -> Bool = { false }
    var cueTarget: () -> HubSpot? = { nil }
    var showKeys: () -> Bool = { false }
    var moved: (CGFloat) -> Void = { _ in }

    init(data: GameData, wallet: Wallet, state: HubState = .shared, size: CGSize, pixelsPerUnit: CGFloat, lightTheme: Bool) throws {
        self.data = data
        self.wallet = wallet
        self.state = state
        self.pixelsPerUnit = pixelsPerUnit
        tone = lightTheme ? Theme.day : Theme.night
        crowd = try HubCrowd(data.hub.headcount(lightTheme: lightTheme), seed: state.seed)
        graffiti = GraffitiCycle(times: data.hub.times, tagCount: data.hub.tags.count)
        let random = SeedRandom(seed: StreetScene.skySeed)
        func unit() -> CGFloat { CGFloat(Float((try? random.nextInt(bound: 10_000)) ?? 0) / 10_000) }
        starList = (0..<StreetScene.stars).map { _ in
            let x = unit() * StreetScene.starSpan
            let y = 330 + unit() * 380
            let r = 0.8 + unit() * 1.6
            let speed = 0.6 + unit() * 2.2
            return Star(x: x, y: y, r: r, speed: speed, shift: unit() * 7)
        }
        cloudList = (0..<StreetScene.clouds).map { _ in
            let x = unit() * StreetScene.cloudSpan
            let y = 470 + unit() * 190
            let w = 120 + unit() * 160
            return Cloud(x: x, y: y, w: w, speed: 6 + unit() * 10)
        }
        let ui = UIFont(name: FontName.bold, size: FontSize.ui) ?? .boldSystemFont(ofSize: FontSize.ui)
        uiCap = ui.capHeight
        titleCap = (UIFont(name: FontName.bold, size: FontSize.title) ?? .boldSystemFont(ofSize: FontSize.title)).capHeight
        smallCap = (UIFont(name: FontName.regular, size: FontSize.small) ?? .systemFont(ofSize: FontSize.small)).capHeight
        plaques = HubSpot.allCases.map { spot in
            let label = data.texts.get(spot.key)
            let width = (label as NSString).size(withAttributes: [.font: ui]).width
            return StreetPlaque(spot: spot, label: label, x: spot.place.x, w: spot.place.w, h: spot.place.h, plaqueW: width + 64)
        }
        let carScale = StreetScene.streetCarLength / CarArt.length
        streetCar = CarNode(art: data.carArt, pixelsPerUnit: pixelsPerUnit * carScale)
        let queueScale = StreetScene.queueCarLength / CarArt.length
        let arts = Dictionary(uniqueKeysWithValues: data.cars.map { ($0.config.id, $0.art) })
        queueCars = StreetScene.queue.map { car in CarNode(art: arts[car.id] ?? data.carArt, pixelsPerUnit: pixelsPerUnit * queueScale) }
        kingCar = CarNode(art: data.rivals.arts[0], pixelsPerUnit: pixelsPerUnit * queueScale)
        van = CarNode(art: data.van, pixelsPerUnit: pixelsPerUnit * StreetScene.vanLength / CarArt.length)
        sky = SceneCanvas.gradient(bottom: tone.skyBottom, top: tone.skyTop)
        let now = wallet.now
        moonDisk = StreetScene.moonTexture(phase: CGFloat(MoonPhase.ageDays(now) / MoonPhase.synodicDays), litOnRight: MoonPhase.litOnRight(now, northern: data.hub.northern))
        gearButton = StreetScene.gearTexture(body: Theme.accent, hole: Theme.panel)
        gearSign = StreetScene.gearTexture(body: Theme.muted, hole: tone.wall)
        lastCamX = state.camX
        wantedFace = state.faceTarget
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = Theme.bg
        build()
        layout()
    }

    required init?(coder: NSCoder) {
        nil
    }

    private func build() {
        addChild(world)
        func layer(_ node: SKNode, _ z: CGFloat) {
            node.zPosition = z
            world.addChild(node)
        }
        layer(back.node, 10)
        for label in [tagShadow, tagLabel] {
            label.fontSize = FontSize.title
            label.horizontalAlignmentMode = .center
            label.verticalAlignmentMode = .baseline
            layer(label, 20)
        }
        tagLabel.zPosition = 21
        layer(people.node, 30)
        layer(queueBeams.node, 40)
        layer(queueSmoke.node, 41)
        for (i, car) in queueCars.enumerated() { layer(car, 42 + CGFloat(i) * 4) }
        layer(van, 60)
        layer(vanBeam.node, 64)
        layer(prologue.node, 70)
        kingCar.zPosition = 73
        world.addChild(kingCar)
        layer(streetCar, 80)
        layer(puffs.node, 84)
        layer(front.node, 90)
        for plaque in plaques {
            let label = SKLabelNode(fontNamed: FontName.bold)
            label.text = plaque.label
            label.fontSize = FontSize.ui
            label.fontColor = Theme.text
            label.horizontalAlignmentMode = .center
            label.verticalAlignmentMode = .baseline
            label.position = CGPoint(x: plaque.cx, y: plaque.plaqueY + (StreetScene.plaqueH - uiCap) / 2)
            plaqueLabels.append(label)
            layer(label, 100)
        }
        engineLabel.fontSize = FontSize.small
        engineLabel.fontColor = Theme.accent2
        engineLabel.horizontalAlignmentMode = .center
        engineLabel.verticalAlignmentMode = .baseline
        layer(engineLabel, 100)
        toastLabel.fontSize = FontSize.ui
        toastLabel.fontColor = Theme.accent2
        toastLabel.text = data.texts.get("grand_gear_common_soon")
        toastLabel.horizontalAlignmentMode = .center
        toastLabel.verticalAlignmentMode = .baseline
        layer(toastLabel, 100)
        let yours = yoursTexts
        for (i, label) in yoursLabels.enumerated() {
            label.text = yours[i].text
            label.fontSize = i == 1 ? FontSize.small : FontSize.ui
            label.fontColor = yours[i].color
            label.horizontalAlignmentMode = .left
            label.verticalAlignmentMode = .baseline
            layer(label, 100)
        }
    }

    private var yoursTexts: [(text: String, color: UIColor)] {
        [
            ((data.cars.first { $0.config.id == data.campaign.playerCar } ?? data.cars[0]).config.name.uppercased(with: data.texts.locale), Theme.text),
            (data.texts.get("grand_gear_coach_car_stock"), Theme.muted),
            (data.texts.get("grand_gear_coach_car_yours"), Theme.accent),
        ]
    }

    override func didChangeSize(_ oldSize: CGSize) {
        layout()
    }

    private func layout() {
        guard size.height > 0 else { return }
        let k = size.height / StreetScene.viewH
        world.setScale(k)
        visible = size.width / k
        state.camX = Swift.min(state.camX, maxCam)
    }

    var maxCam: CGFloat { Swift.max(StreetScene.worldW - visible, 0) }

    private func onScreen(_ x: CGFloat, _ margin: CGFloat) -> Bool { x > state.camX - margin && x < state.camX + visible + margin }

    private func worldX(_ screenX: CGFloat) -> CGFloat { state.camX + screenX / world.xScale }

    private func worldY(_ screenY: CGFloat) -> CGFloat { screenY / world.yScale }

    func settingsButtonRect() -> CGRect {
        CGRect(x: state.camX + visible - StreetScene.buttonMargin - StreetScene.button, y: StreetScene.viewH - StreetScene.buttonMargin - StreetScene.button, width: StreetScene.button, height: StreetScene.button)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        touching = true
        vel = 0
        downX = touch.location(in: self).x
        lastX = downX
        lastTime = touch.timestamp
        dragged = false
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touching, let touch = touches.first else { return }
        let x = touch.location(in: self).x
        if abs(x - downX) > StreetScene.dragSlop { dragged = true }
        if dragged {
            let dx = (lastX - x) / world.xScale
            let dt = CGFloat(Swift.max(touch.timestamp - lastTime, 0.004))
            vel = vel * 0.5 + dx / dt * 0.5
            lastTime = touch.timestamp
            state.camX = Swift.min(Swift.max(state.camX + dx, 0), maxCam)
        }
        lastX = x
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touching, let touch = touches.first else { return }
        touching = false
        if !dragged { tap(touch.location(in: self)) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touching = false
    }

    func tap(_ point: CGPoint) {
        if tapsBlocked() { return }
        let wx = worldX(point.x)
        let wy = worldY(point.y)
        if settingsButton > 0.5 && settingsButtonRect().contains(CGPoint(x: wx, y: wy)) {
            Sounds.shared.play(.click)
            open(.settings)
            return
        }
        guard let plaque = plaques.first(where: { wx >= $0.x && wx <= $0.x + $0.w && wy >= StreetScene.ground && wy <= $0.plaqueY + StreetScene.plaqueH }) else { return }
        Sounds.shared.play(.click)
        open(plaque.spot)
    }

    func scroll(to camX: CGFloat) {
        state.camX = Swift.min(Swift.max(camX, 0), maxCam)
        vel = 0
    }

    override func update(_ currentTime: TimeInterval) {
        let delta = CGFloat(lastFrame.map { currentTime - $0 } ?? 0)
        lastFrame = currentTime
        advance(delta)
        draw()
    }

    func advance(_ delta: CGFloat) {
        toast = Swift.max(toast - delta, 0)
        state.clock += Swift.min(Float(delta), StreetScene.maxFrameS)
        if !touching && vel != 0 {
            state.camX = Swift.min(Swift.max(state.camX + vel * delta, 0), maxCam)
            vel -= vel * Swift.min(StreetScene.friction * delta, 1)
            if abs(vel) < 4 || state.camX <= 0 || state.camX >= maxCam { vel = 0 }
        }
        state.camX = Swift.min(state.camX, maxCam)
        if let target = cueTarget() {
            let spot = plaques.first { $0.spot == target } ?? plaques[0]
            let want = Swift.min(Swift.max(spot.cx - visible / 2, 0), maxCam)
            state.camX += (want - state.camX) * Swift.min(StreetScene.cameraFollow * delta, 1)
            vel = 0
        }
        animate(delta)
        moved(state.camX)
    }

    private func animate(_ delta: CGFloat) {
        let dx = state.camX - lastCamX
        lastCamX = state.camX
        if abs(dx) > StreetScene.turnMinSpeed * delta { wantedFace = dx > 0 ? 1 : -1 }
        state.faceTarget = CarTurn.nextTarget(state.turn, state.faceTarget, wantedFace)
        let step = StreetScene.turnSpeed * Float(delta)
        state.turn += Swift.min(Swift.max(state.faceTarget - state.turn, -step), step)
        let tyre = StreetScene.streetCarLength / CarArt.length * data.carArt.wheelY
        state.wheelAngle = (state.wheelAngle - abs(dx) / tyre * 180 / .pi).truncatingRemainder(dividingBy: 360)
        let fade = Swift.min(Swift.max((state.camX - (maxCam - StreetScene.buttonHideStart)) / StreetScene.buttonHideSpan, 0), 1)
        settingsButton = 1 - fade * fade * (3 - 2 * fade)
    }

    private func draw() {
        world.position = CGPoint(x: -state.camX * world.xScale, y: 0)
        let moment = graffiti.at(state.clock)
        back.begin()
        drawSky()
        drawRoad()
        drawLamps()
        drawGarage()
        drawBox()
        drawTrack()
        drawSettings()
        back.end()
        drawTag(moment)
        people.begin()
        drawPaint(moment)
        drawPeople(moment)
        people.end()
        drawQueue()
        drawVan(moment)
        drawPrologue()
        drawStreetCar()
        front.begin()
        drawPlaques()
        drawSettingsButton()
        front.end()
    }

    private func drawSky() {
        let vw = visible
        let camX = state.camX
        let clock = CGFloat(state.clock)
        back.image(sky, camX, StreetScene.ground, vw, StreetScene.viewH - StreetScene.ground)
        if tone.lightsOn {
            for st in starList {
                let pulse = 0.5 + 0.5 * sin(clock * st.speed + st.shift)
                back.circle(Theme.star, camX + wrap(st.x - camX * 0.04, StreetScene.starSpan) - 100, st.y, st.r, alpha: 0.25 + 0.75 * pulse * pulse * pulse)
            }
            let cx = camX + vw - 200
            let r: CGFloat = 30
            for i in 0..<3 { back.circle(Palette.moonLit, cx, 610, r * (1.6 + CGFloat(i) * 0.7), alpha: 0.04) }
            back.image(moonDisk, cx - r, 610 - r, r * 2, r * 2)
        } else {
            for (radius, alpha) in [(CGFloat(170), CGFloat(0.08)), (115, 0.1), (70, 0.16)] { back.circle(Palette.sun, camX + 160, 610, radius, alpha: alpha) }
            back.circle(Palette.sun, camX + 160, 610, 40)
        }
        let drift: CGFloat = tone.lightsOn ? 1 : 1.6
        for c in cloudList { cloud(tone.cloud, camX + wrap(c.x + clock * c.speed * drift - camX * 0.08, StreetScene.cloudSpan) - 300, c.y, c.w) }
        let shift = camX * StreetScene.farHousesParallax
        let base = StreetScene.ground - StreetScene.farHousesSink
        for k in FarHouses.first(shift)...FarHouses.last(shift, vw) {
            back.image(FarHouses.texture(k, tone), camX + FarHouses.left(k, shift), base, FarHouses.width(k), FarHouses.height(k))
        }
    }

    private func cloud(_ c: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) {
        back.circle(c, x, y, w * 0.2)
        back.circle(c, x + w * 0.22, y + w * 0.1, w * 0.26)
        back.circle(c, x + w * 0.48, y + w * 0.05, w * 0.23)
        back.circle(c, x + w * 0.7, y, w * 0.17)
        back.rect(c, x, y - w * 0.17, w * 0.7, w * 0.2)
        back.circle(c, x + w * 0.35, y - w * 0.05, w * 0.2)
    }

    private func wrap(_ v: CGFloat, _ span: CGFloat) -> CGFloat {
        let m = v.truncatingRemainder(dividingBy: span)
        return m < 0 ? m + span : m
    }

    private func drawRoad() {
        let camX = state.camX
        let ground = StreetScene.ground
        back.rect(tone.road, camX, 0, visible, 110)
        back.rect(tone.walk, camX, 110, visible, ground - 110)
        back.rect(tone.curb, camX, ground - 6, visible, 6)
        var x = (camX / 160).rounded(.down) * 160
        while x < camX + visible {
            back.roundRect(tone.mark, x, 50, 90, 8, radius: 4)
            x += 160
        }
    }

    private func drawLamps() {
        let ground = StreetScene.ground
        var x = ((state.camX - 100) / 520).rounded(.down) * 520 + 40
        while x < state.camX + visible + 100 {
            back.rect(tone.trim, x, ground, 8, 200)
            back.roundRect(tone.trim, x - 22, ground + 196, 52, 12, radius: 6)
            back.roundRect(tone.lamp, x - 14, ground + 188, 36, 8, radius: 4)
            if tone.lightsOn { back.circle(Theme.accent2, x + 4, ground + 180, 90, alpha: 0.10) }
            x += 520
        }
    }

    private func drawGarage() {
        let g = plaques[0]
        let ground = StreetScene.ground
        back.roundRect(tone.wall, g.x, ground, g.w, g.h, radius: 18)
        back.roundRect(tone.trim, g.x, ground + g.h - 60, g.w, 60, radius: 18)
        back.rect(tone.trim, g.x, ground + g.h - 60, g.w, 30)
        back.roundRect(tone.opening, g.x + 170, ground, 300, 200, radius: 10)
        back.roundRect(tone.shutter, g.x + 170, ground + 100, 300, 100, radius: 10)
        back.rect(tone.shutter, g.x + 170, ground + 100, 300, 30)
        for i in 0..<5 { back.rect(tone.wallShade, g.x + 170, ground + 106 + CGFloat(i) * 19, 300, 3) }
        for wx in [g.x + 30, g.x + 510] {
            back.roundRect(tone.trim, wx, ground + 190, 100, 70, radius: 10)
            back.roundRect(tone.glass, wx + 6, ground + 196, 88, 58, radius: 7)
        }
        back.roundRect(tone.wallShade, StreetScene.panelX - 6, StreetScene.panelY - 6, StreetScene.panelW + 12, StreetScene.panelH + 12, radius: 6)
    }

    private func drawBox() {
        let b = plaques[1]
        let ground = StreetScene.ground
        back.roundRect(tone.wall, b.x, ground, b.w, b.h - 60, radius: 12)
        back.roundRect(tone.opening, b.x + 30, ground + 50, 200, 90, radius: 10)
        back.roundRect(Theme.accent, b.x + 110, ground + 66, 40, 40, radius: 6)
        back.rect(tone.opening, b.x + 127, ground + 66, 6, 40)
        back.rect(tone.opening, b.x + 110, ground + 83, 40, 6)
        let stripeW = b.w / 8
        for i in 0..<8 {
            let color = i % 2 == 0 ? Theme.accent2 : Theme.text
            back.rect(color, b.x + CGFloat(i) * stripeW, ground + b.h - 90, stripeW, 50)
            back.circle(color, b.x + CGFloat(i) * stripeW + stripeW / 2, ground + b.h - 90, stripeW / 2)
        }
        back.roundRect(tone.trim, b.x - 70, ground, 70, 60, radius: 8)
        back.roundRect(tone.shutter, b.x - 50, ground + 60, 60, 50, radius: 8)
        back.roundRect(Theme.accent, b.x - 52, ground + 18, 26, 26, radius: 5)
    }

    private func drawTrack() {
        let t = plaques[2]
        let ground = StreetScene.ground
        back.roundRect(tone.trim, t.x + 40, ground, 40, t.h - 20, radius: 8)
        back.roundRect(tone.trim, t.x + t.w - 80, ground, 40, t.h - 20, radius: 8)
        back.roundRect(tone.wall, t.x + 20, ground + t.h - 100, t.w - 40, 100, radius: 14)
        let cols = Int((t.w - 80) / 20)
        for r in 0..<2 {
            for c in 0..<cols {
                back.rect((c + r) % 2 == 0 ? Theme.text : Theme.bg, t.x + 40 + CGFloat(c) * 20, ground + t.h - 40 + CGFloat(r) * 20 - 20 + 20, 20, 20)
            }
        }
        let lit = Int(state.clock * 0.7) % 4
        for (i, col) in [Theme.accent2, Theme.accent2, Theme.accent].enumerated() {
            let lx = t.x + t.w / 2 - 70 + CGFloat(i) * 70
            back.circle(Theme.bg, lx, ground + t.h - 60, 24)
            back.circle(i < lit ? col : Theme.shade2, lx, ground + t.h - 60, 17)
        }
        back.rect(Theme.text, t.x + t.w / 2 - 6, 0, 12, 110)
    }

    private func drawSettings() {
        let g = plaques[3]
        let ground = StreetScene.ground
        back.rect(tone.trim, g.x + 86, ground, 8, 130)
        back.roundRect(tone.wall, g.x, ground + 110, g.w, 120, radius: 14)
        let r: CGFloat = 38
        back.image(gearSign, g.x + g.w / 2 - r, ground + 170 - r, r * 2, r * 2)
    }

    private func drawTag(_ m: GraffitiMoment) {
        let shown = m.drawn > 0 && m.covered < 1
        tagLabel.isHidden = !shown
        tagShadow.isHidden = !shown
        guard shown else { return }
        let text = data.hub.tags[m.tag]
        if tagLabel.text != text {
            tagLabel.text = text
            tagShadow.text = text
            tagLabel.setScale(1)
            let fit = Swift.min((StreetScene.panelW - 14) / Swift.max(tagLabel.frame.width, 1), 1)
            tagLabel.setScale(fit)
            tagShadow.setScale(fit)
        }
        let fit = tagLabel.xScale
        let top = StreetScene.panelY + StreetScene.panelH / 2 + titleCap * fit / 2
        let cx = StreetScene.panelX + StreetScene.panelW / 2
        tagShadow.fontColor = Theme.bg
        tagShadow.position = CGPoint(x: cx + 3, y: top - 3 - titleCap * fit)
        tagLabel.fontColor = Theme.tagPaint[m.tag % Theme.tagPaint.count]
        tagLabel.position = CGPoint(x: cx, y: top - titleCap * fit)
    }

    private func drawPaint(_ m: GraffitiMoment) {
        let x = StreetScene.panelX, y = StreetScene.panelY, w = StreetScene.panelW, h = StreetScene.panelH
        let drawn = CGFloat(m.drawn)
        if m.drawn > 0 && m.drawn < 1 { people.rect(tone.wallShade, x + w * drawn, y, w * (1 - drawn), h) }
        if m.covered <= 0 { return }
        let painted = w * CGFloat(m.covered)
        people.rect(tone.wallShade, x, y, painted, h)
        if m.wet > 0 { people.rect(Theme.bg, x, y, painted, h, alpha: 0.16 * CGFloat(m.wet)) }
        if m.rollerEdge { people.rect(Theme.bg, x + painted - 5, y, 5, h, alpha: 0.22) }
    }

    private func drawPeople(_ m: GraffitiMoment) {
        let clock = state.clock
        var figures: [Figure] = []
        func figure(_ look: HubLook, _ x: Float, _ y: Float, _ dir: Int, _ pose: Pose, _ stride: Float, phone: Bool = false) {
            if !onScreen(CGFloat(x), 80) { return }
            figures.append(Figure(look: look, x: CGFloat(x), y: CGFloat(y), dir: dir, pose: pose, stride: CGFloat(stride), phone: phone))
        }
        func lerp(_ from: Float, _ to: Float, _ p: Float) -> Float { from + (to - from) * p }
        for w in crowd.walkers { figure(w.look, w.xAt(clock), w.y, w.dir, .walk, clock * w.speed / 9 + w.look.sway) }
        let taggers = crowd.taggers
        let panelX = Float(StreetScene.panelX), panelW = Float(StreetScene.panelW)
        for st in crowd.standers {
            let turn = taggers.firstIndex { $0.x == st.x && $0.place == st.place } ?? -1
            let spot = turn == 0 ? panelX + 20 : panelX + panelW + 18
            if turn >= 0 && m.step == .walkToWall {
                figure(st.look, lerp(st.x, spot, m.progress), lerp(st.y, StreetScene.wallY, m.progress), -1, .walk, clock * 6)
            } else if turn >= 0 && m.step == .spray {
                figure(st.look, spot, StreetScene.wallY, turn == 0 ? 1 : -1, .spray, 0)
            } else if turn >= 0 && m.step == .walkBack {
                figure(st.look, lerp(spot, st.x, m.progress), lerp(StreetScene.wallY, st.y, m.progress), 1, .walk, clock * 6)
            } else {
                figure(st.look, st.x, st.y, st.dir, .stand, 0, phone: st.phone)
            }
        }
        switch m.step {
        case .workerOut:
            figure(worker, lerp(StreetScene.vanStop, panelX - StreetScene.rollerReach, m.progress), lerp(StreetScene.vanDoorY, StreetScene.wallY, m.progress), -1, .walk, clock * 7)
        case .paint:
            figure(worker, panelX - StreetScene.rollerReach + panelW * m.progress, StreetScene.wallY, 1, .roll, 0)
        case .workerBack:
            figure(worker, lerp(panelX + panelW - StreetScene.rollerReach, StreetScene.vanStop, m.progress), lerp(StreetScene.wallY, StreetScene.vanDoorY, m.progress), 1, .walk, clock * 7)
        default:
            break
        }
        let ordered = figures.enumerated().sorted { a, b in a.element.y == b.element.y ? a.offset < b.offset : a.element.y > b.element.y }.map(\.element)
        for fig in ordered { person(fig, CGFloat(clock)) }
    }

    private func person(_ f: Figure, _ clock: CGFloat) {
        let look = f.look
        let h = CGFloat(look.height)
        let leg = h * 0.42
        let body = h * 0.36
        let head = h * 0.11
        let dir = CGFloat(f.dir)
        let x = f.x
        let walking = f.pose == .walk
        let swing: CGFloat = walking ? sin(f.stride) * 0.55 : 0
        let bob: CGFloat = walking ? abs(cos(f.stride)) * 2 : sin(clock * 1.3 + CGFloat(look.sway)) * 0.8
        let hip = f.y + leg + bob
        let top = tone.cloth[look.top]
        people.line(tone.cloth[look.legs], x, hip, x + sin(swing) * leg * dir, hip - cos(swing) * leg, h * 0.1)
        people.line(tone.cloth[look.legs], x, hip, x - sin(swing) * leg * dir, hip - cos(swing) * leg, h * 0.1)
        people.roundRect(top, x - h * 0.11, hip - 2, h * 0.22, body, radius: h * 0.08)
        let shoulder = hip + body - 6
        let arm = StreetScene.shaded(top)
        switch f.pose {
        case .spray:
            let handX = x + dir * h * 0.3
            let handY = shoulder + h * 0.1 + sin(clock * 9) * h * 0.07
            people.line(arm, x, shoulder, handX, handY, h * 0.075)
            for i in 0..<3 {
                let fi = CGFloat(i)
                people.circle(Theme.smoke, handX + dir * (8 + fi * 6), handY + sin(clock * 13 + fi * 2) * 5, 2 + fi, alpha: 0.5)
            }
        case .roll:
            let handX = x + dir * h * 0.25
            let handY = shoulder + h * 0.12 + sin(clock * 5) * h * 0.12
            people.line(arm, x, shoulder, handX, handY, h * 0.075)
            people.line(Theme.muted, handX, handY, handX + dir * 10, handY + 24, 3)
            people.roundRect(tone.wallShade, handX + dir * 10 - 9, handY + 22, 18, 9, radius: 3)
        default:
            let angle: CGFloat = walking ? -swing * 0.8 : sin(clock + CGFloat(look.sway)) * 0.08
            let handX = x + sin(angle) * body * 0.9 * dir
            let handY = shoulder - cos(angle) * body * 0.9
            people.line(arm, x, shoulder, handX, handY, h * 0.075)
            if f.phone && tone.lightsOn { people.circle(Palette.stateSafe, x + dir * 8, shoulder - body * 0.45, 3.2, alpha: 0.85) }
        }
        people.circle(Theme.skin[look.skin], x, hip + body + head * 0.9, head)
    }

    private static var shades: [UIColor: UIColor] = [:]

    private static func shaded(_ c: UIColor) -> UIColor {
        if let known = shades[c] { return known }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        let made = UIColor(red: r * 0.82, green: g * 0.82, blue: b * 0.82, alpha: a)
        shades[c] = made
        return made
    }

    private func beam(_ canvas: SceneCanvas, _ x: CGFloat, _ y: CGFloat, _ dir: CGFloat) {
        canvas.triangle(Palette.lampLight, x, y, x + dir * StreetScene.beamLength, y + 24, x + dir * StreetScene.beamLength, y - 40, alpha: 0.2)
    }

    private func smoke(_ canvas: SceneCanvas, _ x: CGFloat, _ y: CGFloat, _ dir: CGFloat) {
        let clock = CGFloat(state.clock)
        for i in 0..<4 {
            let a = (clock * 1.2 + CGFloat(i) / 4).truncatingRemainder(dividingBy: 1)
            canvas.circle(Theme.smoke, x - dir * (10 + a * 60), y + a * 26, 6 + a * 16, alpha: (1 - a) * 0.35)
        }
    }

    private func place(_ car: CarNode, _ x: CGFloat, _ y: CGFloat, _ scale: CGFloat, facing: CGFloat = 1) {
        car.position = CGPoint(x: x + scale * CarArt.length / 2 * (1 - facing), y: y)
        car.xScale = scale * facing
        car.yScale = scale
    }

    private func drawQueue() {
        let scale = StreetScene.queueCarLength / CarArt.length
        let clock = CGFloat(state.clock)
        queueBeams.begin()
        queueSmoke.begin()
        if tone.lightsOn { for car in StreetScene.queue { beam(queueBeams, car.x + StreetScene.queueCarLength, StreetScene.farLaneY + 30, 1) } }
        for (i, car) in StreetScene.queue.enumerated() {
            let node = queueCars[i]
            guard onScreen(car.x + StreetScene.queueCarLength / 2, StreetScene.queueCarLength + 200) else {
                node.isHidden = true
                continue
            }
            node.isHidden = false
            let y = StreetScene.farLaneY + (car.idling ? sin(clock * 38) * 1.2 : 0)
            if car.idling { smoke(queueSmoke, car.x, StreetScene.farLaneY + 14, 1) }
            place(node, car.x, y, scale)
        }
        queueBeams.end()
        queueSmoke.end()
    }

    private func drawVan(_ m: GraffitiMoment) {
        vanBeam.begin()
        defer { vanBeam.end() }
        guard m.vanVisible else {
            van.isHidden = true
            return
        }
        let x: CGFloat
        switch m.step {
        case .vanArrive: x = CGFloat(StreetScene.vanStop + StreetScene.vanArriveRun * (1 - m.progress) * (1 - m.progress))
        case .vanLeave: x = CGFloat(StreetScene.vanStop - StreetScene.vanLeaveRun * m.progress * m.progress)
        default: x = CGFloat(StreetScene.vanStop)
        }
        guard onScreen(x, StreetScene.vanLength + 200) else {
            van.isHidden = true
            return
        }
        van.isHidden = false
        let scale = StreetScene.vanLength / CarArt.length
        let roll = (x / (data.van.wheelY * scale) * 180 / .pi).truncatingRemainder(dividingBy: 360)
        place(van, x - StreetScene.vanLength / 2, StreetScene.farLaneY, scale, facing: -1)
        van.update(wheelAngle: roll * .pi / 180, pitchDeg: 0)
        if tone.lightsOn { beam(vanBeam, x - StreetScene.vanLength / 2, StreetScene.farLaneY + StreetScene.vanLampHeight * scale, -1) }
    }

    private func drawPrologue() {
        prologue.begin()
        defer { prologue.end() }
        let step = wallet.prologueStep
        let keys = step == .keys
        kingCar.isHidden = true
        for label in yoursLabels { label.isHidden = true }
        guard wallet.onboarding != nil else { return }
        let clock = CGFloat(state.clock)
        if step == .keys || step == .race {
            kingCar.isHidden = false
            smoke(prologue, StreetScene.kingCarX, StreetScene.farLaneY + 14, 1)
            place(kingCar, StreetScene.kingCarX, StreetScene.farLaneY + sin(clock * 38) * 1.2, StreetScene.queueCarLength / CarArt.length)
        }
        if onScreen(StreetScene.rayX, 80) { mentor(StreetScene.rayX, StreetScene.rayY, clock, waving: keys || cueTarget() == .garage) }
        guard keys, showKeys() else { return }
        drawYours()
    }

    private func drawYours() {
        let ui = UIFont(name: FontName.bold, size: FontSize.ui) ?? .boldSystemFont(ofSize: FontSize.ui)
        let small = UIFont(name: FontName.regular, size: FontSize.small) ?? .systemFont(ofSize: FontSize.small)
        let texts = yoursTexts
        let widths = texts.enumerated().map { i, t in (t.text as NSString).size(withAttributes: [.font: i == 1 ? small : ui]).width }
        let w = widths.reduce(0, +) + 4 * 24
        let x = state.camX + visible / 2 - w / 2
        prologue.roundRect(Theme.accent, x, StreetScene.yoursY, w, StreetScene.yoursH, radius: 12)
        prologue.roundRect(Theme.panel, x + 2, StreetScene.yoursY + 2, w - 4, StreetScene.yoursH - 4, radius: 10)
        var tx = x + 24
        let top = StreetScene.yoursY + (StreetScene.yoursH + uiCap) / 2
        for (i, label) in yoursLabels.enumerated() {
            label.isHidden = false
            label.position = CGPoint(x: tx, y: (i == 1 ? top - 3 - smallCap : top - uiCap))
            tx += widths[i] + 24
        }
    }

    private func mentor(_ x: CGFloat, _ y: CGFloat, _ clock: CGFloat, waving: Bool) {
        let h = StreetScene.mentorHeight
        let leg = h * 0.4
        let body = h * 0.38
        let head = h * 0.12
        let hip = y + leg + sin(clock * 1.3) * 0.6
        let c = prologue
        c.line(tone.cloth[0], x - 5, hip, x - 6, y, h * 0.11)
        c.line(tone.cloth[0], x + 5, hip, x + 6, y, h * 0.11)
        c.roundRect(Theme.mentorOveralls, x - h * 0.13, hip - 3, h * 0.26, body, radius: h * 0.08)
        let shoulder = hip + body - 6
        if waving {
            let swing = sin(clock * 6) * 0.35
            let handX = x + h * 0.2 + sin(swing) * h * 0.12
            let handY = shoulder + h * 0.3
            c.line(Theme.mentorOveralls, x + 6, shoulder, handX, handY, h * 0.09)
            c.circle(Theme.mentorSkin, handX, handY, h * 0.05)
        } else {
            c.line(Theme.mentorOveralls, x + 6, shoulder, x + h * 0.12, shoulder - body * 0.85, h * 0.09)
        }
        c.line(Theme.mentorOveralls, x - 6, shoulder, x - h * 0.14, shoulder - body * 0.8, h * 0.09)
        let headY = hip + body + head * 0.9
        c.circle(Theme.mentorSkin, x, headY, head)
        c.arc(Theme.mentorBeard, x, headY - head * 0.15, head * 0.95, 200, 140, segments: 16)
        c.arc(Theme.mentorCap, x, headY + head * 0.2, head * 1.05, 0, 180, segments: 16)
        c.triangle(Theme.mentorCap, x + head * 0.8, headY + head * 0.25, x + head * 1.9, headY + head * 0.3, x + head * 0.8, headY + head * 0.5)
        c.rect(Theme.accent, x - head * 1.05, headY + head * 0.2, head * 2.1, head * 0.28)
    }

    private func drawStreetCar() {
        let scale = StreetScene.streetCarLength / CarArt.length
        let x = state.camX + visible / 2 - StreetScene.streetCarLength / 2
        let u = CarTurn.progress(state.turn, state.faceTarget)
        place(streetCar, x, StreetScene.streetCarY + CGFloat(CarTurn.lift(u)), scale, facing: CGFloat(CarTurn.facing(u, state.faceTarget)))
        streetCar.update(wheelAngle: state.wheelAngle * .pi / 180, pitchDeg: Double(CarTurn.pitch(u)))
        puffs.begin()
        defer { puffs.end() }
        if u >= 1 { return }
        let cx = x + StreetScene.streetCarLength / 2
        for i in 0..<CarTurn.puffs {
            let alpha = CGFloat(CarTurn.puffAlpha(i, u))
            if alpha <= 0 { continue }
            puffs.circle(Theme.smoke, cx + CGFloat(CarTurn.puffX(i, u, state.faceTarget)), StreetScene.streetCarY + CGFloat(CarTurn.puffY(i, u)), CGFloat(CarTurn.puffRadius(i, u)), alpha: alpha)
        }
    }

    private func drawPlaques() {
        let plaqueH = StreetScene.plaqueH
        for p in plaques {
            front.roundRect(Theme.accent, p.cx - p.plaqueW / 2, p.plaqueY, p.plaqueW, plaqueH, radius: 16)
            front.roundRect(Theme.panel, p.cx - p.plaqueW / 2 + 3, p.plaqueY + 3, p.plaqueW - 6, plaqueH - 6, radius: 13)
        }
        let now = wallet.now
        let box = plaques[1]
        if wallet.economy.boxReady(now) || !wallet.economy.claimedDaily(Days.index(now)) {
            front.circle(Theme.bg, box.cx + box.plaqueW / 2 - 4, box.plaqueY + plaqueH - 2, 17)
            front.circle(Theme.accent2, box.cx + box.plaqueW / 2 - 4, box.plaqueY + plaqueH - 2, 12)
        }
        let second = Int64((Double(now) / 1000).rounded(.down))
        if second != engineSecond {
            engineSecond = second
            engineBadge = EngineGate.badge(EngineGate.open(wallet.campaign), wallet.workshop, nowMs: now)
        }
        let garage = plaques[0]
        if engineBadge.ready {
            front.circle(Theme.bg, garage.cx + garage.plaqueW / 2 - 4, garage.plaqueY + plaqueH - 2, 17)
            front.circle(Theme.accent2, garage.cx + garage.plaqueW / 2 - 4, garage.plaqueY + plaqueH - 2, 12)
        }
        if let left = engineBadge.leftMs {
            engineLabel.isHidden = false
            let text = ShopClock.text(left)
            if engineLabel.text != text { engineLabel.text = text }
            engineLabel.position = CGPoint(x: garage.cx, y: garage.plaqueY + plaqueH + 34 - smallCap)
        } else {
            engineLabel.isHidden = true
        }
        toastLabel.isHidden = toast <= 0
        if toast > 0 {
            front.roundRect(Theme.shade2, state.camX + visible / 2 - 110, 300, 220, 64, radius: 16)
            toastLabel.position = CGPoint(x: state.camX + visible / 2, y: 300 + (64 + uiCap) / 2 - uiCap)
        }
    }

    private func drawSettingsButton() {
        let v = settingsButton
        if v < 0.01 { return }
        let r = settingsButtonRect()
        let cx = r.midX
        let cy = r.midY
        let w = r.width * v
        front.roundRect(Theme.shade2, cx - w / 2, cy - w / 2, w, w, radius: 20 * v, alpha: v)
        front.roundRect(Theme.panel, cx - w / 2 + 3, cy - w / 2 + 3, w - 6, w - 6, radius: 17 * v, alpha: v)
        let g = 26 * v
        front.image(gearButton, cx - g, cy - g, g * 2, g * 2)
    }

    private static func moonTexture(phase: CGFloat, litOnRight: Bool) -> SKTexture {
        let r: CGFloat = 30
        let format = UIGraphicsImageRendererFormat()
        format.scale = 4
        let image = UIGraphicsImageRenderer(size: CGSize(width: r * 2, height: r * 2), format: format).image { ctx in
            let cg = ctx.cgContext
            cg.translateBy(x: 0, y: r * 2)
            cg.scaleBy(x: 1, y: -1)
            Palette.moonDark.setFill()
            cg.fillEllipse(in: CGRect(x: 0, y: 0, width: r * 2, height: r * 2))
            Palette.moonLit.setFill()
            cg.move(to: CGPoint(x: r, y: r))
            let start: CGFloat = (litOnRight ? -90 : 90) * .pi / 180
            cg.addArc(center: CGPoint(x: r, y: r), radius: r, startAngle: start, endAngle: start + .pi, clockwise: false)
            cg.closePath()
            cg.fillPath()
            let k = cos(2 * .pi * phase)
            (k >= 0 ? Palette.moonDark : Palette.moonLit).setFill()
            let half = r * abs(k)
            if half > 0.5 { cg.fillEllipse(in: CGRect(x: r - half, y: 0, width: half * 2, height: r * 2)) }
        }
        return SKTexture(image: image)
    }

    private static func gearTexture(body: UIColor, hole: UIColor) -> SKTexture {
        let outer: CGFloat = 50
        let teeth = 14
        let root = outer * 0.84
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: CGSize(width: outer * 2, height: outer * 2), format: format).image { ctx in
            let cg = ctx.cgContext
            let c = CGPoint(x: outer, y: outer)
            body.setFill()
            cg.fillEllipse(in: CGRect(x: c.x - root - 1, y: c.y - root - 1, width: (root + 1) * 2, height: (root + 1) * 2))
            let step = 2 * CGFloat.pi / CGFloat(teeth)
            for i in 0..<teeth {
                let a = CGFloat(i) * step
                let w1 = step * 0.30
                let w2 = step * 0.19
                cg.move(to: CGPoint(x: c.x + cos(a - w1) * root, y: c.y + sin(a - w1) * root))
                cg.addLine(to: CGPoint(x: c.x + cos(a - w2) * outer, y: c.y + sin(a - w2) * outer))
                cg.addLine(to: CGPoint(x: c.x + cos(a + w2) * outer, y: c.y + sin(a + w2) * outer))
                cg.addLine(to: CGPoint(x: c.x + cos(a + w1) * root, y: c.y + sin(a + w1) * root))
                cg.closePath()
                cg.fillPath()
            }
            hole.setFill()
            let holeR = outer * 0.6
            cg.fillEllipse(in: CGRect(x: c.x - holeR, y: c.y - holeR, width: holeR * 2, height: holeR * 2))
        }
        return SKTexture(image: image)
    }
}
