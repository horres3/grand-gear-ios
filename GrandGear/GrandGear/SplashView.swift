import SwiftUI

private enum Mark {
    static let center: CGFloat = 54
    static let teeth = 10
    static let turn: CGFloat = 18
    static let body: CGFloat = 22.5
    static let rim: CGFloat = 2
    static let toothLeft: CGFloat = 50.5
    static let toothRight: CGFloat = 57.5
    static let toothTop: CGFloat = 23
    static let toothBottom: CGFloat = 33
    static let toothCorner: CGFloat = 1.5
    static let lampRadius: CGFloat = 2.6
    static let lamps: [(CGFloat, CGFloat)] = [(37.54, 31.35), (54, 26), (70.46, 31.35)]
    static let letterRadius: CGFloat = 9
    static let letterStroke: CGFloat = 5
    static let letterOpen: CGFloat = 40
    static let backLetterX: CGFloat = 61.5
    static let frontLetterX: CGFloat = 46.5
    static let halfSize = center - toothTop + rim

    static func tooth(_ grow: CGFloat) -> [(CGFloat, CGFloat)] {
        let r = toothCorner + grow
        let corners: [(CGFloat, CGFloat, CGFloat)] = [
            (toothRight + grow - r, toothTop - grow + r, -90), (toothRight + grow - r, toothBottom + grow - r, 0),
            (toothLeft - grow + r, toothBottom + grow - r, 90), (toothLeft - grow + r, toothTop - grow + r, 180),
        ]
        return corners.flatMap { ox, oy, start in
            (0...6).map { s in
                let a = (start + 90 * CGFloat(s) / 6) * .pi / 180
                return (ox + r * cos(a), oy + r * sin(a))
            }
        }
    }
}

extension Sketch {
    func brandMark(_ cx: CGFloat, _ cy: CGFloat, _ unit: CGFloat) {
        func x(_ markX: CGFloat) -> CGFloat { cx + (markX - Mark.center) * unit }
        func y(_ markY: CGFloat) -> CGFloat { cy - (markY - Mark.center) * unit }
        func gear(_ color: UIColor, _ grow: CGFloat) {
            circle(x(Mark.center), y(Mark.center), (Mark.body + grow) * unit, color.color)
            let outline = Mark.tooth(grow)
            for t in 0..<Mark.teeth {
                let a = (Mark.turn + CGFloat(t) * 360 / CGFloat(Mark.teeth)) * .pi / 180
                polygon(
                    outline.map { px, py in
                        (x(Mark.center + (px - Mark.center) * cos(a) - (py - Mark.center) * sin(a)), y(Mark.center + (px - Mark.center) * sin(a) + (py - Mark.center) * cos(a)))
                    },
                    color.color
                )
            }
        }
        func letter(_ letterX: CGFloat, _ color: UIColor) {
            let gx = x(letterX)
            let gy = y(Mark.center)
            let r = Mark.letterRadius * unit
            let half = Mark.letterStroke / 2 * unit
            let open = Mark.letterOpen * .pi / 180
            ring(gx, gy, r, 2 * half, Mark.letterOpen, 360 - Mark.letterOpen, color.color)
            circle(gx + r * cos(open), gy + r * sin(open), half, color.color)
            circle(gx + r, gy, half, color.color)
            rect(x(letterX + 1), gy - half, r - unit, 2 * half, color.color)
            circle(x(letterX + 1), gy, half, color.color)
        }
        gear(Theme.accent, Mark.rim)
        gear(Theme.panel, 0)
        for (i, lamp) in Mark.lamps.enumerated() {
            circle(x(lamp.0), y(lamp.1), Mark.lampRadius * unit, Theme.shiftLamps[i].color)
        }
        letter(Mark.backLetterX, Theme.accent2)
        letter(Mark.frontLetterX, Theme.accent)
    }
}

struct SplashView: View {
    static let seconds = 1.8
    private static let ticks = 60
    private static let hotFrom = 50
    private static let tachY: CGFloat = -200
    private static let tachR: CGFloat = 700
    private static let markY: CGFloat = 380
    private static let markSize: CGFloat = 88

    let texts: Texts
    let done: () -> Void
    @State private var start = Date()

    static func draw(_ s: Sketch) {
        for i in 0...ticks {
            let a = (155 - CGFloat(i) * 130 / CGFloat(ticks)) * .pi / 180
            let major = i % 5 == 0
            let r1 = major ? tachR - 50 : tachR - 30
            let hot = i >= hotFrom
            let color = (hot ? Theme.stateRisk : Theme.text).color.opacity(hot ? 0.75 : major ? 0.28 : 0.14)
            s.line(Board.w / 2 + cos(a) * r1, tachY + sin(a) * r1, Board.w / 2 + cos(a) * tachR, tachY + sin(a) * tachR, major ? 3.6 : 2, color)
        }
        s.brandMark(Board.w / 2, markY, markSize / Mark.halfSize)
    }

    static func bar(_ progress: Double, k: CGFloat) -> some View {
        Canvas { ctx, _ in
            let s = Sketch(ctx: ctx, u: k, mid: CGPoint(x: 0, y: Board.h * k))
            s.rect(Board.w / 2 - 200, 100, 400, 8, Theme.track.color)
            s.rect(Board.w / 2 - 200, 100, 400 * CGFloat(progress), 8, Theme.accent.color)
        }
        .frame(width: Board.w * k, height: Board.h * k)
    }

    static func board(_ texts: Texts, progress: Double, k: CGFloat) -> some View {
        board(texts, k: k) { bar(progress, k: k) }
    }

    static func board<Bar: View>(_ texts: Texts, k: CGFloat, @ViewBuilder bar: () -> Bar) -> some View {
        ZStack {
            Canvas { ctx, _ in draw(Sketch(ctx: ctx, u: k, mid: CGPoint(x: 0, y: Board.h * k))) }
                .frame(width: Board.w * k, height: Board.h * k)
            bar()
            gameText(texts.get("grand_gear_common_brand_name"), FontName.bold, 64, Theme.text, k: k)
                .accessibilityIdentifier("splashBrand")
                .at(0, 215, Board.w, 70, k: k)
            gameText(texts.get("grand_gear_splash_loading"), FontName.regular, 22, Theme.muted, k: k)
                .accessibilityIdentifier("splashLoading")
                .at(0, 120, Board.w, 40, k: k)
            boardText(Preferences.version, Board.w - 324, 56, 300, .trailing, Theme.muted, id: "splashVersion", k: k)
        }
    }

    var body: some View {
        BoardScreen(covered: false, content: { k in
            SplashView.board(texts, k: k) {
                TimelineView(.animation) { frame in
                    SplashView.bar(Swift.min(Swift.max(frame.date.timeIntervalSince(start) / SplashView.seconds, 0), 1), k: k)
                        .onChange(of: frame.date) { if $0.timeIntervalSince(start) >= SplashView.seconds { done() } }
                }
            }
        }, cover: { _ in EmptyView() })
        .contentShape(Rectangle())
        .onTapGesture(perform: done)
    }
}
