import SpriteKit

enum RaceBackdrop {
    static let lampSpotW: CGFloat = 400
    static let wallPostStep = 350.0
    static let wallPostW = 10.0
    private static let lampStepM = 25.0
    private static let lampLeadM = 5.0
    private static let lampReachM = Double(lampSpotW / 2 / RaceCamera.ppm)
    private static let wallParallax = 0.4
    private static let farParallax = 0.06
    private static let wallZoomShare: CGFloat = 0.6
    private static let farZoomShare: CGFloat = 0.25

    static func wallZoom(_ zoom: CGFloat) -> CGFloat { 1 - (1 - zoom) * wallZoomShare }

    static func farZoom(_ zoom: CGFloat) -> CGFloat { 1 - (1 - zoom) * farZoomShare }

    static func wallPath(_ carM: Double) -> Double { carM * Double(RaceCamera.ppm) * wallParallax }

    static func farPath(_ carM: Double) -> Double { carM * Double(RaceCamera.ppm) * farParallax }

    static func layerLeft(_ path: Double, _ layerZoom: CGFloat, noseX: CGFloat = RaceCamera.carX) -> Double {
        path + Double(noseX - noseX / layerZoom)
    }

    static func layerSpan(_ layerZoom: CGFloat, visible: CGFloat = RaceCamera.viewW) -> CGFloat { visible / layerZoom }

    static func lampM(_ index: Int) -> Double { Double(index) * lampStepM + lampLeadM }

    static func firstLamp(_ leftM: Double) -> Int { RaceRoad.first(leftM - lampLeadM, step: lampStepM, length: lampReachM) }

    static func lastLamp(_ rightM: Double) -> Int { RaceRoad.last(rightM + lampReachM - lampLeadM, step: lampStepM) }

    static func firstPost(_ layerLeft: Double) -> Int { RaceRoad.first(layerLeft, step: wallPostStep, length: wallPostW) }

    static func lastPost(_ layerLeft: Double, _ span: CGFloat) -> Int { RaceRoad.last(layerLeft + Double(span), step: wallPostStep) }
}

enum FarHouses {
    static let step: CGFloat = 130
    private static let corner: CGFloat = 10
    private static let windowW: CGFloat = 12
    private static let windowH: CGFloat = 16
    private static let windowLeft: CGFloat = 12
    private static let windowStepX: CGFloat = 28
    private static let windowBottom: CGFloat = 30
    private static let windowStepY: CGFloat = 36
    private(set) static var cache: [Int: SKTexture] = [:]
    private static var warming = Set<Int>()

    static func warm(distanceM: Double, visible: CGFloat) {
        let widest = RaceBackdrop.farZoom(RaceDuel.zoomMin)
        let from = CGFloat(RaceBackdrop.layerLeft(0, widest, noseX: visible))
        let to = CGFloat(RaceBackdrop.farPath(distanceM))
        let wanted = (first(from)...last(to, RaceBackdrop.layerSpan(widest, visible: visible))).filter { cache[$0] == nil && !warming.contains($0) }
        guard !wanted.isEmpty else { return }
        warming.formUnion(wanted)
        DispatchQueue.global(qos: .userInitiated).async {
            let made = wanted.map { ($0, draw($0)) }
            DispatchQueue.main.async {
                for (k, texture) in made where cache[k] == nil { cache[k] = texture }
                warming.subtract(wanted)
            }
        }
    }

    static func left(_ index: Int, _ shift: CGFloat) -> CGFloat { CGFloat(index) * step - shift }

    static func first(_ shift: CGFloat) -> Int { Int((shift / step).rounded(.down)) - 1 }

    static func last(_ shift: CGFloat, _ span: CGFloat) -> Int { Int(((shift + span) / step).rounded(.down)) + 1 }

    static func height(_ index: Int) -> CGFloat { 180 + CGFloat((index &* 37 &+ 11) & 127) * 1.4 }

    static func width(_ index: Int) -> CGFloat { 100 + CGFloat((index &* 53) & 31) }

    static func rows(_ height: CGFloat) -> Int { Int((height - 40) / windowStepY) }

    static func columns(_ width: CGFloat) -> Int { Int(width / 30) }

    static func lit(_ index: Int, _ row: Int, _ column: Int) -> Bool {
        let v = (index &* 7 &+ row * 3 &+ column * 5) % 9
        return v == 0
    }

    private static var dayCache: [Int: SKTexture] = [:]

    static func texture(_ index: Int) -> SKTexture {
        if let made = cache[index] { return made }
        let made = draw(index)
        cache[index] = made
        return made
    }

    static func texture(_ index: Int, _ scene: HubScene) -> SKTexture {
        if scene.lightsOn { return texture(index) }
        if let made = dayCache[index] { return made }
        let made = draw(index, scene)
        dayCache[index] = made
        return made
    }

    private static func draw(_ index: Int, _ scene: HubScene = Theme.night) -> SKTexture {
        let w = width(index)
        let h = height(index)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { ctx in
            let cg = ctx.cgContext
            cg.translateBy(x: 0, y: h)
            cg.scaleBy(x: 1, y: -1)
            scene.far.setFill()
            cg.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerWidth: corner, cornerHeight: corner, transform: nil))
            cg.fillPath()
            for r in 0..<rows(h) {
                for c in 0..<columns(w) {
                    (lit(index, r, c) ? scene.farWindowLit : scene.farWindow).setFill()
                    cg.fill(CGRect(x: windowLeft + CGFloat(c) * windowStepX, y: windowBottom + CGFloat(r) * windowStepY, width: windowW, height: windowH))
                }
            }
        }
        return SKTexture(image: image)
    }
}
