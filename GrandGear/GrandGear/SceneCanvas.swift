import SpriteKit

final class SceneCanvas {
    private static let oval = SceneCanvas.texture(size: 64) { $0.fillEllipse(in: CGRect(x: 0, y: 0, width: 64, height: 64)) }
    private static var rounds: [CGFloat: SKTexture] = [:]

    let node = SKNode()
    private var sprites: [SKSpriteNode] = []
    private var used = 0

    private static func texture(size: CGFloat, _ draw: (CGContext) -> Void) -> SKTexture {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { ctx in
            UIColor.white.setFill()
            draw(ctx.cgContext)
        }
        return SKTexture(image: image)
    }

    func begin() {
        used = 0
    }

    func end() {
        for i in used..<sprites.count where !sprites[i].isHidden { sprites[i].isHidden = true }
    }

    func rect(_ color: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, alpha: CGFloat = 1) {
        let s = next(color, alpha: alpha, texture: nil)
        s.size = CGSize(width: w, height: h)
        s.position = CGPoint(x: x, y: y)
    }

    func ellipse(_ color: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, alpha: CGFloat = 1) {
        let s = next(color, alpha: alpha, texture: SceneCanvas.oval)
        s.size = CGSize(width: w, height: h)
        s.position = CGPoint(x: x, y: y)
    }

    func circle(_ color: UIColor, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, alpha: CGFloat = 1) {
        ellipse(color, cx - r, cy - r, r * 2, r * 2, alpha: alpha)
    }

    func roundRect(_ color: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat, alpha: CGFloat = 1) {
        let side = radius * 2 + 2
        let texture = SceneCanvas.rounds[radius] ?? SceneCanvas.texture(size: side) {
            $0.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: side, height: side), cornerWidth: radius, cornerHeight: radius, transform: nil))
            $0.fillPath()
        }
        SceneCanvas.rounds[radius] = texture
        let s = next(color, alpha: alpha, texture: texture)
        s.size = CGSize(width: side, height: side)
        s.centerRect = CGRect(x: radius / side, y: radius / side, width: 2 / side, height: 2 / side)
        s.xScale = w / side
        s.yScale = h / side
        s.position = CGPoint(x: x, y: y)
    }

    private func next(_ color: UIColor, alpha: CGFloat, texture: SKTexture?) -> SKSpriteNode {
        let s: SKSpriteNode
        if used < sprites.count {
            s = sprites[used]
            s.isHidden = false
        } else {
            s = SKSpriteNode()
            s.anchorPoint = .zero
            s.zPosition = CGFloat(sprites.count) * 0.0001
            sprites.append(s)
            node.addChild(s)
        }
        used += 1
        if s.texture !== texture {
            s.texture = texture
            s.colorBlendFactor = texture == nil ? 0 : 1
        }
        if s.xScale != 1 || s.yScale != 1 {
            s.xScale = 1
            s.yScale = 1
            s.centerRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        var a: CGFloat = 1
        color.getRed(nil, green: nil, blue: nil, alpha: &a)
        s.color = a < 1 ? color.withAlphaComponent(1) : color
        s.alpha = a * alpha
        return s
    }
}
