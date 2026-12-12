import SpriteKit

final class SceneCanvas {
    private static let oval = SceneCanvas.texture(size: 64) { $0.fillEllipse(in: CGRect(x: 0, y: 0, width: 64, height: 64)) }
    private static var rounds: [RoundKey: SKTexture] = [:]

    let node = SKNode()
    private var sprites: [SKSpriteNode] = []
    private var used = 0
    private var shapes: [SKShapeNode] = []
    private var shapesUsed = 0
    private var order = 0

    private struct RoundKey: Hashable {
        let w: CGFloat
        let h: CGFloat
        let radius: CGFloat
    }

    private static func texture(size: CGFloat, _ draw: (CGContext) -> Void) -> SKTexture {
        texture(width: size, height: size, draw)
    }

    private static func texture(width: CGFloat, height: CGFloat, _ draw: (CGContext) -> Void) -> SKTexture {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { ctx in
            UIColor.white.setFill()
            draw(ctx.cgContext)
        }
        return SKTexture(image: image)
    }

    func begin() {
        used = 0
        shapesUsed = 0
        order = 0
    }

    func end() {
        for i in used..<sprites.count where !sprites[i].isHidden { sprites[i].isHidden = true }
        for i in shapesUsed..<shapes.count where !shapes[i].isHidden { shapes[i].isHidden = true }
    }

    func polygon(_ color: UIColor, _ points: [CGPoint], alpha: CGFloat = 1) {
        guard points.count >= 3 else { return }
        let s: SKShapeNode
        if shapesUsed < shapes.count {
            s = shapes[shapesUsed]
            s.isHidden = false
        } else {
            s = SKShapeNode()
            s.strokeColor = .clear
            s.lineWidth = 0
            s.isAntialiased = true
            shapes.append(s)
            node.addChild(s)
        }
        shapesUsed += 1
        s.zPosition = CGFloat(order) * 0.0001
        order += 1
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        s.path = path
        s.fillColor = color
        s.alpha = alpha
    }

    func triangle(_ color: UIColor, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x3: CGFloat, _ y3: CGFloat, alpha: CGFloat = 1) {
        polygon(color, [CGPoint(x: x1, y: y1), CGPoint(x: x2, y: y2), CGPoint(x: x3, y: y3)], alpha: alpha)
    }

    func arc(_ color: UIColor, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ startDeg: CGFloat, _ degrees: CGFloat, segments: Int, alpha: CGFloat = 1) {
        var points = [CGPoint(x: cx, y: cy)]
        for i in 0...segments {
            let a = (startDeg + degrees * CGFloat(i) / CGFloat(segments)) * .pi / 180
            points.append(CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r))
        }
        polygon(color, points, alpha: alpha)
    }

    func rect(_ color: UIColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, alpha: CGFloat = 1) {
        let s = next(color, alpha: alpha, texture: nil)
        s.size = CGSize(width: w, height: h)
        s.position = CGPoint(x: x, y: y)
    }

    func line(_ color: UIColor, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ width: CGFloat) {
        let dx = x2 - x1
        let dy = y2 - y1
        let length = (dx * dx + dy * dy).squareRoot()
        if length == 0 { return }
        let s = next(color, alpha: 1, texture: nil)
        s.size = CGSize(width: length, height: width)
        s.position = CGPoint(x: x1 + dy / length * width / 2, y: y1 - dx / length * width / 2)
        s.zRotation = atan2(dy, dx)
    }

    func image(_ texture: SKTexture, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        let s = next(.white, alpha: 1, texture: texture)
        s.colorBlendFactor = 0
        s.size = CGSize(width: w, height: h)
        s.position = CGPoint(x: x, y: y)
    }

    static func gradient(bottom: UIColor, top: UIColor) -> SKTexture {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 256), format: format).image { ctx in
            for row in 0..<256 {
                top.mixed(bottom, CGFloat(row) / 255).setFill()
                ctx.fill(CGRect(x: 0, y: row, width: 4, height: 1))
            }
        }
        return SKTexture(image: image)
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
        let key = RoundKey(w: w, h: h, radius: radius)
        let texture = SceneCanvas.rounds[key] ?? SceneCanvas.texture(width: w, height: h) {
            $0.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerWidth: radius, cornerHeight: radius, transform: nil))
            $0.fillPath()
        }
        SceneCanvas.rounds[key] = texture
        let s = next(color, alpha: alpha, texture: texture)
        s.size = CGSize(width: w, height: h)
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
            sprites.append(s)
            node.addChild(s)
        }
        used += 1
        s.zPosition = CGFloat(order) * 0.0001
        order += 1
        if s.zRotation != 0 { s.zRotation = 0 }
        if s.texture !== texture { s.texture = texture }
        s.colorBlendFactor = texture == nil ? 0 : 1
        var a: CGFloat = 1
        color.getRed(nil, green: nil, blue: nil, alpha: &a)
        s.color = a < 1 ? color.withAlphaComponent(1) : color
        s.alpha = a * alpha
        return s
    }
}
