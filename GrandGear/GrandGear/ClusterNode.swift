import GrandGearSim
import SpriteKit

final class ClusterNode: SKNode {
    private static let majorInner: CGFloat = 66
    private static let minorInner: CGFloat = 73
    private static let tickOuter: CGFloat = 76
    private static let majorWidth: CGFloat = 2
    private static let minorWidth: CGFloat = 1
    private static let minorPerMajor = 5
    private static let labelRadius: CGFloat = 54
    private static let labelSize: CGFloat = 11
    private static let unitSize: CGFloat = 9
    private static let unitDrop: CGFloat = 20
    private static let redRadius: CGFloat = 71
    private static let redWidth: CGFloat = 4
    private static let rpmPerLabel = 1000
    private static let speedTickKmh = 20
    static let fontScale: CGFloat = 1.5
    private static let frame: CGFloat = 3
    private static let frameRadius: CGFloat = 10
    static let sideScale: CGFloat = 1.166

    private let art: ClusterArt
    private let tachMax: Int
    private let speedMax: Int
    private let tachNeedle = SKNode()
    private let speedNeedle = SKNode()
    private var lamps: [SKShapeNode] = []
    private let gearLabel = SKLabelNode(fontNamed: FontName.bold)
    private let gearNames: [String]
    private var shownGear = -1
    private var shownLamps = -1
    private var shownShifting = false

    init(
        art: ClusterArt, car: CarConfig, texts: Texts, pixelsPerUnit: CGFloat,
        scale k: CGFloat = ClusterNode.sideScale, framed: Bool = true, road: SKNode? = nil, extra: (CGContext) -> Void = { _ in }
    ) {
        self.art = art
        tachMax = Gauges.tachMaxRpm(redlineRpm: car.engine.redlineRpm)
        speedMax = Gauges.speedMaxKmh(topSpeedKmh: Gauges.topSpeedKmh(car))
        gearNames = car.transmission.gearRatios.indices.map { String($0 + 1) }
        super.init()

        if framed {
            let border = SKShapeNode(
                rect: CGRect(x: -ClusterNode.frame, y: -ClusterNode.frame, width: art.size.width * k + ClusterNode.frame * 2, height: art.size.height * k + ClusterNode.frame * 2),
                cornerRadius: ClusterNode.frameRadius
            )
            border.fillColor = Theme.shade2
            border.strokeColor = .clear
            addChild(border)
        }

        let body = SKNode()
        body.setScale(k)
        addChild(body)

        let rect = CGRect(origin: .zero, size: art.size)
        let speedStep = Gauges.speedLabelStepKmh(maxKmh: speedMax)
        let face = Art.image(in: rect, pixelsPerUnit: pixelsPerUnit * k) { ctx in
            Art.draw(art.back, in: ctx)
            self.marks(ctx, art.tach, max: self.tachMax, majorStep: ClusterNode.rpmPerLabel, labelStep: ClusterNode.rpmPerLabel, labelDivider: ClusterNode.rpmPerLabel, redFrom: car.engine.redlineRpm)
            self.marks(ctx, art.speed, max: self.speedMax, majorStep: ClusterNode.speedTickKmh, labelStep: speedStep, labelDivider: 1, redFrom: .infinity)
            let unitHeight = ClusterNode.unitSize * ClusterNode.fontScale
            Art.text(texts.get("grand_gear_race_cluster_rpm_unit"), centre: CGPoint(x: art.tach.centre.x, y: art.tach.centre.y - ClusterNode.unitDrop), lineHeight: unitHeight, fontName: FontName.regular, color: art.unit, in: ctx)
            Art.text(texts.get("grand_gear_race_cluster_speed_unit"), centre: CGPoint(x: art.speed.centre.x, y: art.speed.centre.y - ClusterNode.unitDrop), lineHeight: unitHeight, fontName: FontName.regular, color: art.unit, in: ctx)
            extra(ctx)
        }
        let faceSprite = SKSpriteNode(texture: SKTexture(image: face), size: art.size)
        faceSprite.anchorPoint = .zero
        body.addChild(faceSprite)
        let over: CGFloat = road == nil ? 0 : 10
        if let road {
            road.zPosition = 1
            body.addChild(road)
        }

        for x in art.lampX {
            let lamp = SKShapeNode(circleOfRadius: art.lampRadius)
            lamp.position = CGPoint(x: x, y: art.lampY)
            lamp.strokeColor = .clear
            lamp.fillColor = Theme.shade2
            lamp.zPosition = over
            body.addChild(lamp)
            lamps.append(lamp)
        }

        gearLabel.fontSize = art.gearSize * ClusterNode.fontScale / UIFont.lineHeightPerPoint(FontName.bold)
        gearLabel.verticalAlignmentMode = .center
        gearLabel.horizontalAlignmentMode = .center
        gearLabel.position = art.gearCentre
        gearLabel.fontColor = art.gearInk
        gearLabel.zPosition = over
        body.addChild(gearLabel)

        let needleBox = Art.bounds(art.needle)
        let needleTexture = SKTexture(image: Art.image(art.needle, in: needleBox, pixelsPerUnit: pixelsPerUnit * k))
        let hubBox = Art.bounds(art.hub)
        let hubTexture = SKTexture(image: Art.image(art.hub, in: hubBox, pixelsPerUnit: pixelsPerUnit * k))
        for (dial, turning) in [(art.tach, tachNeedle), (art.speed, speedNeedle)] {
            turning.position = dial.centre
            turning.addChild(ClusterNode.sprite(needleTexture, needleBox))
            turning.zPosition = over
            body.addChild(turning)
            let hub = ClusterNode.sprite(hubTexture, hubBox)
            hub.position = dial.centre
            hub.zPosition = over
            body.addChild(hub)
        }
        update(rpm: car.engine.idleRpm, speedMs: 0, gear: 0, shifting: false, lampsShown: 0)
    }

    required init?(coder: NSCoder) {
        nil
    }

    private static func sprite(_ texture: SKTexture, _ box: CGRect) -> SKSpriteNode {
        let sprite = SKSpriteNode(texture: texture, size: box.size)
        sprite.anchorPoint = CGPoint(x: -box.minX / box.width, y: -box.minY / box.height)
        return sprite
    }

    private func marks(_ ctx: CGContext, _ dial: ClusterArt.Dial, max: Int, majorStep: Int, labelStep: Int, labelDivider: Int, redFrom: Double) {
        func point(_ deg: Double, _ radius: CGFloat) -> CGPoint {
            let rad = deg * Double.pi / 180
            return CGPoint(x: dial.centre.x + CGFloat(cos(rad)) * radius, y: dial.centre.y + CGFloat(sin(rad)) * radius)
        }
        func angle(_ value: Double) -> Double {
            Gauges.angle(value: value, max: Double(max), zeroDeg: art.zeroDeg, sweepDeg: art.sweepDeg)
        }
        if redFrom < Double(max) {
            ctx.setStrokeColor(art.redZone.cgColor)
            ctx.setLineWidth(ClusterNode.redWidth)
            ctx.addArc(center: dial.centre, radius: ClusterNode.redRadius, startAngle: CGFloat(angle(redFrom) * Double.pi / 180), endAngle: CGFloat(angle(Double(max)) * Double.pi / 180), clockwise: true)
            ctx.strokePath()
        }
        let minorStep = Double(majorStep) / Double(ClusterNode.minorPerMajor)
        var labels: [(String, CGPoint)] = []
        var k = 0
        while Double(k) * minorStep <= Double(max) + 0.01 {
            let value = Double(k) * minorStep
            let deg = angle(value)
            let major = k % ClusterNode.minorPerMajor == 0
            ctx.setStrokeColor((major ? art.tickMajor : art.tickMinor).cgColor)
            ctx.setLineWidth(major ? ClusterNode.majorWidth : ClusterNode.minorWidth)
            ctx.move(to: point(deg, major ? ClusterNode.majorInner : ClusterNode.minorInner))
            ctx.addLine(to: point(deg, ClusterNode.tickOuter))
            ctx.strokePath()
            if major && Int(value.rounded()) % labelStep == 0 {
                labels.append((String(Int(value.rounded()) / labelDivider), point(deg, ClusterNode.labelRadius)))
            }
            k += 1
        }
        for (text, centre) in labels {
            Art.text(text, centre: centre, lineHeight: ClusterNode.labelSize * ClusterNode.fontScale, fontName: FontName.regular, color: art.label, in: ctx)
        }
    }

    func update(rpm: Double, speedMs: Double, gear: Int, shifting: Bool, lampsShown: Int) {
        tachNeedle.zRotation = CGFloat(Gauges.angle(value: rpm, max: Double(tachMax), zeroDeg: art.zeroDeg, sweepDeg: art.sweepDeg) * Double.pi / 180)
        speedNeedle.zRotation = CGFloat(Gauges.angle(value: speedMs * Units.msToKmh, max: Double(speedMax), zeroDeg: art.zeroDeg, sweepDeg: art.sweepDeg) * Double.pi / 180)
        if gear != shownGear {
            shownGear = gear
            gearLabel.text = gearNames[Swift.min(gearNames.count - 1, Swift.max(0, gear))]
        }
        if shifting != shownShifting {
            shownShifting = shifting
            gearLabel.fontColor = shifting ? art.unit : art.gearInk
        }
        if lampsShown != shownLamps {
            shownLamps = lampsShown
            for (i, lamp) in lamps.enumerated() {
                lamp.fillColor = i < lampsShown ? Theme.shiftLamps[i] : Theme.shade2
            }
        }
    }
}

extension UIFont {
    static func lineHeightPerPoint(_ name: String) -> CGFloat {
        UIFont(name: name, size: 1)?.lineHeight ?? 1
    }
}
