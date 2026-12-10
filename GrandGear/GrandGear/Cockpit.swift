import GrandGearSim
import SpriteKit

enum GearLever {
    static let neutral = 0
    static let slots = 7
    static let labels = 7
    static let labelReverse = 5
    static let labelSixth = 6
    private static let sixSpeed = 6

    static func slot(gearIndex: Int, shifting: Bool) -> Int {
        shifting ? neutral : Swift.min(slots - 1, Swift.max(1, gearIndex + 1))
    }

    static func column(_ slot: Int) -> Int {
        slot == neutral ? 0 : (slot - 1) / 2 - 1
    }

    static func row(_ slot: Int) -> Int {
        if slot == neutral { return 0 }
        return slot % 2 == 1 ? 1 : -1
    }

    static func lastLabel(gearCount: Int) -> Int {
        gearCount >= sixSpeed ? labelSixth : labelReverse
    }

    static func labelShown(_ label: Int, gearCount: Int) -> Bool {
        label < labelReverse || label == lastLabel(gearCount: gearCount)
    }

    static func labelLit(_ label: Int, slot: Int) -> Bool {
        if slot == neutral { return false }
        if slot == slots - 1 { return label == labelSixth }
        return label == slot - 1
    }
}

struct CockpitArt {
    struct Label {
        let plain: [ArtLayer]
        let lit: [ArtLayer]
    }

    struct Word {
        let textKey: String
        let centre: CGPoint
        let size: CGFloat
        let color: UIColor
    }

    static let wordTexts = ["oil": "grand_gear_race_cockpit_oil", "bar": "grand_gear_race_cockpit_bar"]

    let cluster: ClusterArt
    let lever: [[ArtLayer]]
    let knob: [ArtLayer]
    let knobReach: CGFloat
    let knobLift: CGFloat
    let labels: [Label]
    let words: [Word]
    let road: CockpitRoadArt
    let front: [ArtLayer]

    init(json text: String) throws {
        guard let root = try Json.parse(text).object else { throw SimError("cockpit art: the root must be an object") }
        func list(_ key: String) throws -> [JsonValue] {
            guard let value = root[key]?.array else { throw SimError("cockpit art: \(key) is missing") }
            return value
        }
        let back = try list("back").map { item in
            guard let layer = item.object else { throw SimError("cockpit art: a back layer must be an object") }
            return layer
        }
        guard let horizon = root["horizon"]?.object, let horizonX = horizon["x"]?.number, let horizonY = horizon["y"]?.number else {
            throw SimError("cockpit art: horizon is missing")
        }
        guard let lane = root["lane"]?.number else { throw SimError("cockpit art: lane is missing") }
        let built = try CockpitRoad.build(centreX: CGFloat(horizonX), horizonY: CGFloat(horizonY), lane: CGFloat(lane), back: back)
        road = built
        let still = back.filter { !CockpitRoad.moves($0) }.map { CockpitRoad.mark($0) == CockpitRoad.ground ? built.sheared($0) : $0 }
        let behind = back[..<(back.lastIndex(where: CockpitRoad.moves) ?? 0)].filter { !CockpitRoad.moves($0) }.count
        var stillRoot = root
        stillRoot["back"] = .array(still.map { .object($0) })
        cluster = try ClusterArt(root: stillRoot)
        front = Array(cluster.back[behind...])
        lever = try list("lever").map { try Art.layers($0, "cockpit art: lever") }
        knob = try Art.layers(root["knob"], "cockpit art: knob")
        let step = try list("knobStep").compactMap(\.number)
        labels = try list("labels").map { item in
            Label(
                plain: try Art.layers(item.object?["plain"], "cockpit art: label plain"),
                lit: try Art.layers(item.object?["lit"], "cockpit art: label lit")
            )
        }
        words = try list("words").map { item in
            guard let word = item.object, let key = word["key"]?.string, let x = word["x"]?.number, let y = word["y"]?.number,
                  let size = word["size"]?.number, let hex = word["c"]?.string else {
                throw SimError("cockpit art: a word needs key, x, y, size and c")
            }
            guard let textKey = CockpitArt.wordTexts[key] else { throw SimError("cockpit art: no text for the word \(key)") }
            return Word(textKey: textKey, centre: CGPoint(x: x, y: y), size: CGFloat(size), color: try Art.color(hex, "cockpit art: word \(key)"))
        }
        guard lever.count == GearLever.slots else {
            throw SimError("cockpit art: the lever needs \(GearLever.slots) positions, found \(lever.count)")
        }
        guard step.count == 2 else { throw SimError("cockpit art: knobStep needs the reach and the lift") }
        guard labels.count == GearLever.labels else {
            throw SimError("cockpit art: the knob needs \(GearLever.labels) labels, found \(labels.count)")
        }
        knobReach = CGFloat(step[0])
        knobLift = CGFloat(step[1])
    }
}

struct CabinFrame {
    let k: CGFloat
    let left: CGFloat
    let bottom: CGFloat

    init(visible: CGFloat, art: CGSize) {
        k = Board.w / art.width
        left = (Swift.max(Board.w, visible) - Board.w) / 2
        bottom = -CockpitRoad.drop
    }

    func shows(artY: CGFloat) -> Bool {
        let y = bottom + artY * k
        return y >= 0 && y <= Board.h
    }
}

final class CabinNode: SKNode {
    static let infoW: CGFloat = 826
    private static let infoY: CGFloat = 620
    private static let infoH: CGFloat = 84
    private static let barInset: CGFloat = 18
    private static let barY: CGFloat = 10
    private static let barH: CGFloat = 6
    private static let timeX: CGFloat = 283
    private static let gearX: CGFloat = 438
    private static let kmhX: CGFloat = 606
    private static let mphX: CGFloat = 711
    private static let columnGap: CGFloat = 12
    private static let hintTop: CGFloat = 560
    private static let hintPad: CGFloat = 56
    private static let diamondR: CGFloat = 8
    private static let gapY: CGFloat = -23
    private static let gapTop: CGFloat = -10
    private static let gapPlateH: CGFloat = 36
    private static let gapPlatePad: CGFloat = 28
    static let gapPlateLift: CGFloat = 4
    static let gapPlateX = CockpitRival.gapPlateLeft - (Board.w - infoW) / 2
    private static let overZ: CGFloat = 20

    private let art: CockpitArt
    private let picture: ClusterNode
    private let road: CockpitRoadNode
    let gapPlate = SKNode()
    let pillars = [SKSpriteNode(color: Theme.bg, size: .zero), SKSpriteNode(color: Theme.bg, size: .zero)]
    private let lever = SKSpriteNode()
    private var leverTextures: [SKTexture] = []
    private let hint = SKNode()
    private let bar = SKShapeNode()
    private let gearValue: SKLabelNode
    private let gearNames: [String]
    private var shownSlot = -1
    private var shownGear = -1
    private var shownShifting: Bool?
    private var barKey = Int.min
    private let distanceValue: SKLabelNode
    private let timeValue: SKLabelNode
    private let kmhValue: SKLabelNode
    private let mphValue: SKLabelNode
    let info = SKNode()
    let marks: DuelMarks?

    init(art: CockpitArt, car: CarConfig, texts: Texts, duel: Bool, visible: CGFloat, pixelsPerUnit: CGFloat, rival: RivalLook? = nil) {
        self.art = art
        marks = duel ? DuelMarks(radius: CabinNode.diamondR, labelTop: CabinNode.gapTop) : nil
        let k = CabinFrame(visible: visible, art: art.cluster.size).k
        let density = pixelsPerUnit * k
        gearNames = car.transmission.gearRatios.indices.map { String($0 + 1) }
        let words: (CGContext) -> Void = { ctx in
            for word in art.words {
                Art.text(texts.get(word.textKey), centre: word.centre, lineHeight: word.size * ClusterNode.fontScale, fontName: FontName.regular, color: word.color, in: ctx)
            }
        }
        road = CockpitRoadNode(art: art, k: k, pixelsPerUnit: density, rival: rival, words: words)
        picture = ClusterNode(art: art.cluster, car: car, texts: texts, pixelsPerUnit: density, scale: 1, framed: false, road: road, extra: words)
        let valueTop = CabinNode.infoH - 34
        func value(_ x: CGFloat, _ color: UIColor = Theme.text) -> SKLabelNode {
            RaceScene.label(FontName.bold, FontSize.ui, color, x: x, top: valueTop)
        }
        distanceValue = value(CabinNode.barInset)
        timeValue = value(CabinNode.timeX)
        gearValue = value(CabinNode.gearX, Theme.accent)
        kmhValue = value(CabinNode.kmhX)
        mphValue = value(CabinNode.mphX)
        super.init()

        addChild(picture)
        for pillar in pillars {
            pillar.anchorPoint = .zero
            pillar.zPosition = CabinNode.overZ
            addChild(pillar)
        }
        buildLever(gearCount: gearNames.count, pixelsPerUnit: density)
        buildInfo(texts)
        buildHint(texts.get("grand_gear_race_hint_start"))
        layout(visible: visible)
    }

    required init?(coder: NSCoder) {
        nil
    }

    private static func plate(_ rect: CGRect, _ radius: CGFloat, _ color: UIColor) -> SKShapeNode {
        let node = SKShapeNode(rect: rect, cornerRadius: radius)
        node.fillColor = color
        node.strokeColor = .clear
        return node
    }

    private func buildLever(gearCount: Int, pixelsPerUnit: CGFloat) {
        var box = Art.bounds(art.knob).insetBy(dx: -art.knobReach, dy: -art.knobLift)
        for position in art.lever { box = box.union(Art.bounds(position)) }
        leverTextures = (0..<GearLever.slots).map { slot in
            SKTexture(image: Art.image(in: box, pixelsPerUnit: pixelsPerUnit) { ctx in
                Art.draw(self.art.lever[slot], in: ctx)
                ctx.translateBy(x: CGFloat(GearLever.column(slot)) * self.art.knobReach, y: CGFloat(GearLever.row(slot)) * self.art.knobLift)
                Art.draw(self.art.knob, in: ctx)
                for (index, label) in self.art.labels.enumerated() where GearLever.labelShown(index, gearCount: gearCount) {
                    Art.draw(GearLever.labelLit(index, slot: slot) ? label.lit : label.plain, in: ctx)
                }
            })
        }
        lever.size = box.size
        lever.anchorPoint = .zero
        lever.position = box.origin
        lever.zPosition = CabinNode.overZ
        picture.addChild(lever)
    }

    private func buildInfo(_ texts: Texts) {
        let w = CabinNode.infoW
        let h = CabinNode.infoH
        info.addChild(CabinNode.plate(CGRect(x: 0, y: 0, width: w, height: h), 12, Theme.shade2))
        info.addChild(CabinNode.plate(CGRect(x: 2, y: 2, width: w - 4, height: h - 4), 10, Theme.panel))
        let barRect = CGRect(x: CabinNode.barInset, y: CabinNode.barY, width: w - CabinNode.barInset * 2, height: CabinNode.barH)
        info.addChild(CabinNode.plate(barRect, CabinNode.barH / 2, Theme.track))
        bar.fillColor = Theme.accent
        bar.strokeColor = .clear
        info.addChild(bar)
        let columns: [(CGFloat, String, SKLabelNode)] = [
            (CabinNode.barInset, "grand_gear_race_hud_distance_label", distanceValue),
            (CabinNode.timeX, "grand_gear_race_hud_time_label", timeValue),
            (CabinNode.gearX, "grand_gear_dyno_read_gear", gearValue),
            (CabinNode.kmhX, "grand_gear_race_hud_kmh_label", kmhValue),
            (CabinNode.mphX, "grand_gear_race_hud_mph_label", mphValue),
        ]
        for (index, column) in columns.enumerated() {
            let next = index + 1 < columns.count ? columns[index + 1].0 : w - CabinNode.barInset + CabinNode.columnGap
            let title = RaceScene.label(FontName.regular, FontSize.small, Theme.muted, x: column.0, top: h - 8)
            title.text = texts.get(column.1)
            title.fit(next - column.0 - CabinNode.columnGap)
            info.addChild(title)
            info.addChild(column.2)
        }
        if marks != nil { info.addChild(gapPlate) }
        marks?.add(to: info)
        info.zPosition = CabinNode.overZ
        addChild(info)
    }

    func showRival(share: Double, gap: Double, started: Bool, texts: Texts) {
        guard let marks else { return }
        marks.diamond.position = CGPoint(x: CabinNode.barInset + (CabinNode.infoW - CabinNode.barInset * 2) * CGFloat(share), y: CabinNode.barY + CabinNode.barH / 2)
        gapPlate.isHidden = !started
        guard marks.show(gap: gap, started: started, texts: texts) else { return }
        let plateW = DuelMarks.labelGap + marks.label.frame.width + CabinNode.gapPlatePad
        let plateX = CabinNode.gapPlateX
        let plateY = -CabinNode.gapPlateLift - CabinNode.gapPlateH
        gapPlate.removeAllChildren()
        gapPlate.addChild(CabinNode.plate(CGRect(x: plateX, y: plateY, width: plateW, height: CabinNode.gapPlateH), 10, Theme.shade2))
        gapPlate.addChild(CabinNode.plate(CGRect(x: plateX + 2, y: plateY + 2, width: plateW - 4, height: CabinNode.gapPlateH - 4), 8, Theme.panel))
        let start = plateX + CabinNode.gapPlatePad / 2
        marks.mark.position = CGPoint(x: start, y: CabinNode.gapY)
        marks.label.position.x = start + DuelMarks.labelGap
    }

    func show(distance: String) {
        distanceValue.text = distance
        distanceValue.fit(CabinNode.timeX - CabinNode.barInset - CabinNode.columnGap)
    }

    func show(time: String) {
        timeValue.text = time
        timeValue.fit(CabinNode.gearX - CabinNode.timeX - CabinNode.columnGap)
    }

    func show(kmh: String, mph: String) {
        kmhValue.text = kmh
        mphValue.text = mph
    }

    private func buildHint(_ text: String) {
        let label = RaceScene.label(FontName.bold, FontSize.title, Theme.text, x: 0, top: CabinNode.hintTop)
        label.horizontalAlignmentMode = .center
        label.text = text
        let w = label.frame.width + CabinNode.hintPad
        hint.addChild(CabinNode.plate(CGRect(x: -w / 2, y: CabinNode.hintTop - 58, width: w, height: 76), 12, Theme.shade2))
        hint.addChild(CabinNode.plate(CGRect(x: -w / 2 + 2, y: CabinNode.hintTop - 56, width: w - 4, height: 72), 10, Theme.panel))
        hint.addChild(label)
        hint.zPosition = CabinNode.overZ
        addChild(hint)
    }

    func layout(visible: CGFloat) {
        let frame = CabinFrame(visible: visible, art: art.cluster.size)
        picture.setScale(frame.k)
        picture.position = CGPoint(x: frame.left, y: frame.bottom)
        pillars[0].position = .zero
        pillars[1].position = CGPoint(x: frame.left + Board.w, y: 0)
        for pillar in pillars { pillar.size = CGSize(width: frame.left, height: Board.h) }
        info.position = CGPoint(x: (visible - CabinNode.infoW) / 2, y: CabinNode.infoY)
        hint.position = CGPoint(x: visible / 2, y: 0)
    }

    func update(rpm: Double, speedMs: Double, gear: Int, shifting: Bool, lampsShown: Int, progress: Double, started: Bool, pathM: Double, framePathM: Double, rivalGapM: Double = 0) {
        road.update(pathM: pathM, framePathM: framePathM, speedMs: speedMs, rivalGapM: rivalGapM)
        picture.update(rpm: rpm, speedMs: speedMs, gear: gear, shifting: shifting, lampsShown: lampsShown)
        let slot = GearLever.slot(gearIndex: gear, shifting: shifting)
        if slot != shownSlot {
            shownSlot = slot
            lever.texture = leverTextures[slot]
        }
        if gear != shownGear {
            shownGear = gear
            gearValue.text = gearNames[Swift.min(gearNames.count - 1, Swift.max(0, gear))]
        }
        if shifting != shownShifting {
            shownShifting = shifting
            gearValue.fontColor = shifting ? Theme.muted : Theme.accent
        }
        let full = CabinNode.infoW - CabinNode.barInset * 2
        let width = (full * CGFloat(progress)).rounded()
        if Int(width) != barKey {
            barKey = Int(width)
            bar.path = CGPath(
                roundedRect: CGRect(x: CabinNode.barInset, y: CabinNode.barY, width: Swift.max(width, CabinNode.barH), height: CabinNode.barH),
                cornerWidth: CabinNode.barH / 2, cornerHeight: CabinNode.barH / 2, transform: nil
            )
        }
        hint.isHidden = started
    }
}
