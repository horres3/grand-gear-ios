import Combine
import GrandGearSim
import SwiftUI

private enum Wear { case context, old, empty, contour, new }

struct StripArt {
    let geo: EngineGeometry
    let board: StripBoard

    private func step(_ part: StripPart) -> Int { board.step(part) }

    private func tone(_ step: Int, _ flash: Int) -> UIColor { step == flash ? Theme.accent2 : Theme.text }

    private func live(_ step: Int, _ index: Int, _ items: Int) -> Bool {
        board.counts[step] == items ? !board.gone(board.target(step, index)) : !board.done(step)
    }

    private func wear(_ old: StripPart, _ fresh: StripPart, _ index: Int, _ items: Int) -> Wear {
        let out = step(old)
        let put = step(fresh)
        if out < 0 { return .context }
        if live(out, index, items) { return .old }
        if put < 0 || !board.done(out) { return .empty }
        if live(put, index, items) { return .contour }
        return .new
    }

    private func paint(_ wear: Wear, _ old: StripPart, _ flash: Int) -> UIColor {
        switch wear {
        case .context: return Theme.shade2
        case .old: return tone(step(old), flash)
        case .new: return Theme.accent
        case .empty, .contour: return Theme.muted
        }
    }

    private func housing(_ s: EnginePen, _ part: StripPart, _ fill: UIColor, _ mark: ArtBox, _ boxes: [ArtBox], _ flash: Int) {
        let step = step(part)
        if step < 0 {
            for b in boxes { s.box(Theme.shade2, fill, b.x, b.y, b.w, b.h) }
        } else if board.done(step) {
            for b in boxes { s.dashedBox(Theme.accent, b.x, b.y, b.w, b.h, 3) }
            s.tick(Theme.accent, mark.midX, mark.midY, 9, 4)
        } else {
            for b in boxes { s.box(tone(step, flash), fill, b.x, b.y, b.w, b.h) }
        }
    }

    private func caps(_ s: EnginePen, _ part: StripPart, _ w: CGFloat, _ h: CGFloat, _ flash: Int) {
        let step = step(part)
        guard step >= 0, !board.done(step) else { return }
        for i in 0..<board.counts[step] {
            let t = board.target(step, i)
            if board.gone(t) { s.tick(Theme.accent, t.x, t.y, 7, 3) } else { s.box(tone(step, flash), Theme.panel, t.x - w / 2, t.y - h / 2, w, h) }
        }
    }

    private func bolts(_ s: EnginePen, _ part: StripPart, _ flash: Int) {
        let step = step(part)
        guard step >= 0 else { return }
        for i in 0..<board.counts[step] {
            let t = board.target(step, i)
            if board.gone(t) { continue }
            s.disc(tone(step, flash), t.x, t.y, 7)
            s.disc(Theme.panel, t.x, t.y, 4)
        }
    }

    func draw(_ s: EnginePen, hint: StripTarget?, flash: Int, pulse: CGFloat) {
        let scene = board.scene
        let grey = Theme.shade2
        let n = geo.cylinders
        let wheel = geo.flywheel

        housing(s, .head, Theme.panel, geo.head, [geo.cover, geo.head], flash)
        s.box(grey, Theme.track, geo.block.x, geo.block.y, geo.block.w, geo.block.h)
        for i in 0..<n { s.fill(geo.boreLeft(i), geo.bores.y, geo.bore, geo.bores.h, Theme.bg) }
        housing(s, .oilPan, Theme.panel, geo.sump, [geo.pan, geo.sump], flash)

        if step(.bellhousing) >= 0 {
            housing(s, .bellhousing, Theme.panel, ArtBox(x: scene.bell.x + scene.bell.w - 40, y: scene.bell.y, w: 40, h: 60), [scene.bell], flash)
        } else {
            s.dashes(grey, wheel.x + wheel.w, EngineGeometry.crankY, wheel.x + wheel.w + 48, EngineGeometry.crankY, 18)
        }

        for i in 0..<n {
            let wear = wear(.pistons, .pistonsNew, i, n)
            if wear == .empty { continue }
            let c = paint(wear, .pistons, flash)
            let p = geo.piston(i)
            if wear == .contour {
                s.dashes(c, p.midX, p.y + p.h, p.midX, geo.pinY(i), 4)
                s.dashedBox(c, p.x, p.y, p.w, p.h, 4)
                continue
            }
            s.line(c, p.midX, p.y + p.h - 12, p.midX, geo.pinY(i), 12)
            s.box(c, Theme.track, p.x, p.y, p.w, p.h, 4)
            for drop in [CGFloat(13), 23] { s.line(c, p.x + 6, p.y + drop, p.x + p.w - 6, p.y + drop, 2) }
        }

        let shaft = wear(.crank, .crankNew, 0, 1)
        if shaft != .empty {
            let c = paint(shaft, .crank, flash)
            let crank = geo.crank()
            for i in 0..<(crank.count - 1) {
                if shaft == .contour {
                    s.dashes(c, crank[i].x, crank[i].y, crank[i + 1].x, crank[i + 1].y, 4)
                } else {
                    s.line(c, crank[i].x, crank[i].y, crank[i + 1].x, crank[i + 1].y, 16)
                }
            }
            if shaft != .contour { for p in crank { s.disc(c, p.x, p.y, 8) } }
        }

        caps(s, .mainCaps, 34, 26, flash)
        caps(s, .rodCaps, Swift.min(52, geo.bore * 0.7), 18, flash)

        let plate = wear(.flywheel, .flywheelNew, 0, 1)
        if plate == .contour {
            s.dashedBox(paint(plate, .flywheel, flash), wheel.x, wheel.y, wheel.w, wheel.h, 3)
        } else if plate != .empty {
            let c = paint(plate, .flywheel, flash)
            s.box(c, Theme.track, wheel.x, wheel.y, wheel.w, wheel.h, 4)
            for share in [CGFloat(0.06), 0.13, 0.87, 0.94] { s.line(c, wheel.x + 7, wheel.y + wheel.h * share, wheel.x + wheel.w - 7, wheel.y + wheel.h * share, 3) }
        }
        if step(.clutch) >= 0 {
            housing(s, .clutch, Theme.track, ArtBox(x: scene.clutch.x + scene.clutch.w, y: scene.clutch.y, w: 24, h: 30), [scene.clutch], flash)
        }

        for part in [StripPart.head, .oilPan, .bellhousing, .clutch, .flywheel] { bolts(s, part, flash) }

        if let hint {
            s.hoop(Theme.accent2, hint.x, hint.y, 18 + 6 * pulse, 3)
            s.hoop(Theme.accent2, hint.x, hint.y, 18 + 12 + 6 * pulse, 1.5)
            s.disc(Theme.accent2, hint.x, hint.y, 9)
            s.disc(Theme.bg, hint.x, hint.y, 3)
        }
    }
}

struct EngineStripView: View {
    private static let panel = CGRect(x: 30, y: 24, width: 820, height: 582)
    private static let colX: CGFloat = 864
    private static let colW: CGFloat = 386
    private static let colTop: CGFloat = 606
    private static let rowH: CGFloat = 40
    private static let nextH: CGFloat = 116
    private static let pressScale: CGFloat = 0.8
    private static let pressPad: CGFloat = 8

    let data: GameData
    @ObservedObject var wallet: Wallet
    let order: WorkOrder
    let balance: () -> Bool
    let back: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var game: StripGame

    init(data: GameData, wallet: Wallet, setup: StripSetup, balance: @escaping () -> Bool, back: @escaping () -> Void) {
        self.data = data
        self.wallet = wallet
        order = setup.order
        self.balance = balance
        self.back = back
        _game = StateObject(wrappedValue: StripGame(board: setup.board, geo: setup.geo, spot: setup.spot, guided: !wallet.workshop.stripped(setup.spot.nodeId)))
    }

    private var texts: Texts { data.texts }

    private var words: EngineTexts { EngineTexts(texts: texts) }

    private func stepName(_ part: StripPart) -> String { texts.get("grand_gear_strip_step_\(part.stepId)") }

    private func state(_ i: Int, current: Int) -> String {
        let board = game.board
        let left = board.left(i)
        if left == 0 { return texts.get("grand_gear_strip_state_done") }
        if i == current || left < board.counts[i] {
            return texts.format("grand_gear_strip_state_count", String(board.counts[i] - left), String(board.counts[i]))
        }
        return texts.get("grand_gear_strip_state_wait")
    }

    private func tapArt(_ point: CGPoint, k: CGFloat) {
        let p = EngineStripView.panel
        let vx = p.minX + point.x / k
        let vy = p.maxY - point.y / k
        if case let .held(_, by) = game.tapAt(game.frame.artX(vx), game.frame.artY(vy)) {
            game.say(texts.format("grand_gear_strip_first", stepName(game.board.parts[by]).lowercased()))
        }
        finishIfDone()
    }

    private func finishIfDone() {
        guard game.board.finished, !game.marked else { return }
        game.marked = true
        game.auto = false
        if game.byHand { wallet.markStripped(game.spot.nodeId) }
    }

    private func toGame() {
        if balance() { return }
        let wait = wallet.workshop.retryLeftMs(order.number, nowMs: wallet.now)
        game.say(wait > 0 ? words.retry(wait) : texts.get("grand_gear_common_soon"))
    }

    @ViewBuilder
    private func head(k: CGFloat) -> some View {
        let car = data.cars.first { $0.config.id == order.carId }?.config.name ?? order.carId
        let subtitle = texts.format(order.kind == .refine ? "grand_gear_strip_refine" : "grand_gear_strip_fit", car, words.work(order.workId))
        boardKey(texts.get("grand_gear_common_button_back"), 30, 636, 200, 60, id: "stripBack", k: k, action: back)
        engineLine(texts.get("grand_gear_strip_title"), 250, 702, 980, .leading, Theme.text, size: FontSize.title, k: k)
        engineLine(subtitle, 250, 644, 980, .leading, Theme.muted, k: k).accessibilityIdentifier("stripSubtitle")
    }

    @ViewBuilder
    private func art(k: CGFloat) -> some View {
        let p = EngineStripView.panel
        let board = game.board
        let frame = game.frame
        let hint = game.hint
        enginePlate(Theme.shade2, p.minX, p.minY, p.width, p.height, k: k)
        TimelineView(.animation(paused: hint == nil)) { timeline in
            let pulse = (sin(CGFloat(timeline.date.timeIntervalSinceReferenceDate) * 5) + 1) / 2
            Canvas { ctx, _ in
                let c = StripSize.clip
                ctx.clip(to: Path(CGRect(x: c.minX * k, y: (Board.h - c.maxY) * k, width: c.width * k, height: c.height * k)))
                StripArt(geo: game.geo, board: board).draw(EnginePen(ctx: ctx, frame: frame, k: k), hint: hint, flash: game.flashing ? game.flash : -1, pulse: pulse)
            }
        }
        .allowsHitTesting(false)
        .at(0, 0, Board.w, Board.h, k: k)
        let band = game.caption.isEmpty
            ? (board.finished ? (texts.get("grand_gear_strip_finished"), Theme.accent) : (texts.get("grand_gear_strip_guide"), Theme.muted))
            : (game.caption, Theme.accent2)
        engineLine(band.0, p.minX, 598, p.width, .center, band.1, k: k).accessibilityIdentifier("stripBand")
        if let hint {
            let box = board.labelBox(hint, frame, width: game.pressWidth(texts, k: k) + 2 * EngineStripView.pressPad, room: StripSize.clip)
            RoundedRectangle(cornerRadius: 10 * k).fill(Theme.bg.color).allowsHitTesting(false).at(box.minX, box.minY, box.width, box.height, k: k)
            gameText(texts.get("grand_gear_strip_press"), FontName.regular, FontSize.small * EngineStripView.pressScale, Theme.accent2, k: k)
                .accessibilityIdentifier("stripPress")
                .allowsHitTesting(false)
                .at(box.minX, box.minY, box.width, box.height, k: k)
        }
        Color.clear
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                guard !game.touching else { return }
                game.touching = true
                guard !board.finished, !game.auto else { return }
                tapArt(value.startLocation, k: k)
            }.onEnded { _ in game.touching = false })
            .accessibilityIdentifier("stripArt")
            .at(p.minX, p.minY, p.width, p.height, k: k)
        ForEach(board.targets.indices.filter { !board.gone(board.targets[$0]) }, id: \.self) { i in
            let t = board.targets[i]
            Color.clear
                .accessibilityElement()
                .accessibilityLabel(stepName(t.part))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default) { if !board.finished, !game.auto { tapArt(CGPoint(x: (frame.x(t.x) - p.minX) * k, y: (p.maxY - frame.y(t.y)) * k), k: k) } }
                .accessibilityIdentifier("stripTarget\(t.step)_\(t.index)")
                .allowsHitTesting(false)
                .at(frame.x(t.x) - 10, frame.y(t.y) - 10, 20, 20, k: k)
        }
    }

    @ViewBuilder
    private func column(k: CGFloat) -> some View {
        let board = game.board
        let x = EngineStripView.colX
        let w = EngineStripView.colW
        let top = EngineStripView.colTop
        let rowH = EngineStripView.rowH
        let finished = board.finished
        let current = board.nextStep()
        let stepsH = 58 + CGFloat(board.parts.count) * rowH + 12
        let stepTitle = finished ? texts.get("grand_gear_strip_done_title") : texts.format("grand_gear_strip_step", String(current + 1), String(board.parts.count))
        enginePlate(Theme.shade2, x, top - stepsH, w, stepsH, k: k)
        let room = w - 44 - StripGame.width(stepTitle, FontName.bold, FontSize.ui)
        engineLine(stepTitle, x + 16, top - 14, w - 32, .leading, finished ? Theme.accent : Theme.text, size: FontSize.ui, k: k).accessibilityIdentifier("stripStep")
        if !finished { engineLine(texts.get("grand_gear_strip_no_timer"), x + w - 16 - room, top - 20, room, .trailing, Theme.muted, k: k) }
        ForEach(board.parts.indices, id: \.self) { i in
            let rowTop = top - 58 - CGFloat(i) * rowH
            let cy = rowTop - rowH / 2
            let left = board.left(i)
            if i == current {
                RoundedRectangle(cornerRadius: 10 * k).strokeBorder(Theme.accent2.color, lineWidth: 2 * k).allowsHitTesting(false).at(x + 8, rowTop - rowH + 2, w - 16, rowH - 4, k: k)
            }
            Group {
                if left == 0 {
                    Path { path in
                        path.move(to: CGPoint(x: 2 * k, y: 10 * k))
                        path.addLine(to: CGPoint(x: 8 * k, y: 16 * k))
                        path.addLine(to: CGPoint(x: 19 * k, y: 3 * k))
                    }
                    .stroke(Theme.accent.color, lineWidth: 3 * k)
                } else if i == current || left < board.counts[i] {
                    ZStack {
                        Circle().strokeBorder(Theme.accent2.color, lineWidth: 3 * k)
                        Circle().fill(Theme.accent2.color).frame(width: 6 * k, height: 6 * k)
                    }
                } else {
                    Rectangle().fill(Theme.muted.color).frame(width: 12 * k, height: 12 * k)
                }
            }
            .allowsHitTesting(false)
            .at(x + 30 - 10, cy - 10, 20, 20, k: k)
            let stateText = state(i, current: current)
            engineLine(texts.format("grand_gear_strip_row", String(i + 1), stepName(board.parts[i])), x + 50, rowTop - 9, w - 160, .leading, i == current && left > 0 ? Theme.text : Theme.muted, k: k)
                .accessibilityIdentifier("stripRow\(i)")
            engineLine(stateText, x + w - 118, rowTop - 9, 100, .trailing, i == current ? Theme.accent2 : Theme.muted, k: k).accessibilityIdentifier("stripState\(i)")
        }
        let nextTop = top - stepsH - 10
        let nextH = EngineStripView.nextH
        enginePlate(finished ? Theme.tierEpic : Theme.shade2, x, nextTop - nextH, w, nextH, k: k)
        Rectangle().fill(Theme.tierEpic.color).frame(width: 14 * k, height: 14 * k).rotationEffect(.degrees(45)).allowsHitTesting(false).at(x + 18, nextTop - 62, 20, 20, k: k)
        engineLine(texts.get("grand_gear_strip_next"), x + 16, nextTop - 12, w - 32, .leading, Theme.muted, k: k)
        engineLine(texts.get("grand_gear_strip_game"), x + 50, nextTop - 44, w - 66, .leading, Theme.text, k: k)
        engineLine(texts.get(finished ? "grand_gear_strip_game_ready" : "grand_gear_strip_game_note"), x + 16, nextTop - 80, w - 32, .leading, finished ? Theme.accent2 : Theme.muted, k: k)
            .accessibilityIdentifier("stripGameNote")
        if game.guided && !finished {
            Text(texts.get("grand_gear_strip_wrong"))
                .font(.custom(FontName.regular, fixedSize: FontSize.small * k))
                .foregroundColor(Theme.muted.color)
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
                .accessibilityIdentifier("stripWrong")
                .at(x + 4, nextTop - nextH - 14 - 140, w - 8, 140, k: k, alignment: .topLeading)
        }
        if game.canAuto {
            boardKey(texts.get("grand_gear_strip_auto"), x, 24, w, 64, id: "stripAuto", k: k) { game.startAuto() }
        }
        if finished {
            boardKey(texts.get("grand_gear_strip_to_game"), x, 24, w, 64, primary: true, id: "stripToGame", k: k, action: toGame)
        }
    }

    private func board(k: CGFloat) -> some View {
        ZStack {
            head(k: k)
            art(k: k)
            column(k: k)
        }
    }

    var body: some View {
        BoardScreen(covered: false, content: board, cover: { _ in EmptyView() })
            .onReceive(game.ticks) { _ in
                game.step()
                finishIfDone()
            }
            .onChange(of: scenePhase) { if $0 == .background && !game.board.finished { game.startOver() } }
            .rayOnce(.engineStrip, .engineStripLine, wallet: wallet, texts: texts)
    }
}

final class StripGame: ObservableObject {
    private static let autoSeconds = 1.9
    private static let autoGap = 0.08
    private static let flashSeconds = 0.9
    private static let captionSeconds = 2.2

    let board: StripBoard
    let geo: EngineGeometry
    let spot: EngineSpot
    let guided: Bool
    let frame: EngineFrame
    let ticks = Timer.publish(every: 1.0 / 60, on: .main, in: .common).autoconnect()
    @Published private(set) var caption = ""
    @Published private(set) var flash = -1
    @Published private(set) var flashing = false
    @Published var auto = false
    var byHand = true
    var marked = false
    var touching = false
    private var gap = autoGap
    private var wait = 0.0
    private var flashLeft = 0.0
    private var captionLeft = 0.0
    private var last: Date?

    init(board: StripBoard, geo: EngineGeometry, spot: EngineSpot, guided: Bool) {
        self.board = board
        self.geo = geo
        self.spot = spot
        self.guided = guided
        frame = EngineFrame.window(StripSize.artArea, board.scene.window(spot))
    }

    var hint: StripTarget? { guided && !auto ? board.next() : nil }

    var canAuto: Bool { !guided && !auto && !board.finished }

    static func width(_ text: String, _ name: String, _ size: CGFloat) -> CGFloat {
        let font = UIFont(name: name, size: size) ?? .systemFont(ofSize: size)
        return (text as NSString).size(withAttributes: [.font: font]).width
    }

    func pressWidth(_ texts: Texts, k: CGFloat) -> CGFloat { StripGame.width(texts.get("grand_gear_strip_press"), FontName.regular, FontSize.small) * 0.8 }

    func tapAt(_ ax: CGFloat, _ ay: CGFloat) -> BoardTap {
        let result = board.tapAt(ax, ay)
        switch result {
        case .removed:
            flashLeft = 0
            flashing = false
            captionLeft = 0
            caption = ""
        case let .held(_, by):
            flash = by
            flashLeft = StripGame.flashSeconds
        case .miss: break
        }
        objectWillChange.send()
        return result
    }

    func say(_ text: String) {
        caption = text
        captionLeft = StripGame.captionSeconds
    }

    func startAuto() {
        guard canAuto else { return }
        auto = true
        byHand = false
        gap = Swift.min(StripGame.autoGap, StripGame.autoSeconds / Double(Swift.max(board.total - board.taps, 1)))
        wait = gap
        flashLeft = 0
        flashing = false
        captionLeft = 0
        caption = ""
    }

    func startOver() {
        board.reset()
        auto = false
        byHand = true
        marked = false
        flash = -1
        flashLeft = 0
        flashing = false
        captionLeft = 0
        caption = ""
        objectWillChange.send()
    }

    func step() {
        let now = Date()
        let delta = last.map { Swift.min(now.timeIntervalSince($0), 0.25) } ?? 0
        last = now
        if flashLeft > 0 {
            flashLeft = Swift.max(flashLeft - delta, 0)
            let blink = flashLeft > 0 && Int(flashLeft * 7) % 2 == 0
            if blink != flashing { flashing = blink }
        }
        if captionLeft > 0 {
            captionLeft = Swift.max(captionLeft - delta, 0)
            if captionLeft == 0 { caption = "" }
        }
        guard auto else { return }
        wait -= delta
        if wait > 0 { return }
        while wait <= 0 && !board.finished {
            _ = board.tapNext()
            wait += gap
        }
        objectWillChange.send()
    }
}
