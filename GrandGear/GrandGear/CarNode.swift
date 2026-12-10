import SpriteKit

final class CarNode: SKNode {
    private let wellsPitch = SKNode()
    private let bodyPitch = SKNode()
    private var spins: [[SKSpriteNode]] = []

    init(art: CarArt, pixelsPerUnit: CGFloat) {
        super.init()
        let pivot = CGPoint(x: art.rearX + (art.frontX - art.rearX) * CGFloat(CarSquat.pivot), y: art.wheelY)
        func pitched(_ layers: [ArtLayer], _ holder: SKNode, _ z: CGFloat) {
            let box = Art.bounds(layers)
            let sprite = SKSpriteNode(texture: SKTexture(image: Art.image(layers, in: box, pixelsPerUnit: pixelsPerUnit)), size: box.size)
            sprite.anchorPoint = .zero
            sprite.position = CGPoint(x: box.minX - pivot.x, y: box.minY - pivot.y)
            holder.position = pivot
            holder.zPosition = z
            holder.addChild(sprite)
            addChild(holder)
        }
        func anchored(_ layers: [ArtLayer]) -> SKSpriteNode {
            let box = Art.bounds(layers)
            let sprite = SKSpriteNode(texture: SKTexture(image: Art.image(layers, in: box, pixelsPerUnit: pixelsPerUnit)), size: box.size)
            sprite.anchorPoint = CGPoint(x: -box.minX / box.width, y: -box.minY / box.height)
            return sprite
        }
        pitched(art.wells, wellsPitch, 0)
        for x in [art.rearX, art.frontX] {
            let wheel = SKNode()
            wheel.position = CGPoint(x: x, y: art.wheelY)
            wheel.zPosition = 1
            wheel.addChild(anchored(art.wheel))
            let first = anchored(art.spin)
            var copies = [first]
            for _ in 1..<RaceFx.spinCopiesMax {
                let copy = first.copy() as! SKSpriteNode
                copy.isHidden = true
                copies.append(copy)
            }
            for copy in copies.reversed() { wheel.addChild(copy) }
            spins.append(copies)
            addChild(wheel)
        }
        pitched(art.body, bodyPitch, 2)
    }

    required init?(coder: NSCoder) {
        nil
    }

    func update(wheelAngle: CGFloat, pitchDeg: Double, spinArc: CGFloat = 0) {
        let copies = RaceFx.spinCopies(spinArc)
        let step = spinArc / CGFloat(copies)
        let ink = RaceFx.spinInk(copies)
        for wheel in spins {
            for (k, spin) in wheel.enumerated() {
                spin.isHidden = k >= copies
                spin.zRotation = wheelAngle + step * CGFloat(k)
                spin.alpha = ink
            }
        }
        let pitch = CGFloat(pitchDeg * Double.pi / 180)
        wellsPitch.zRotation = pitch
        bodyPitch.zRotation = pitch
    }
}
