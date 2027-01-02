import SwiftUI
import UIKit

/// The shapes and colours of the lock, made once. The logo is drawn on a 1024 square with its middle at 512;
/// the hexagon and its margin are 724 wide.
private enum LockArt {
    static let mid: CGFloat = 512
    private static func rim(_ k: Int, _ r: CGFloat) -> CGPoint {
        let a = CGFloat(k * 60 - 90) * .pi / 180
        return CGPoint(x: mid + r * cos(a), y: mid + r * sin(a))
    }
    /// The logo's hexagon with its rounded corners.
    static let hexagon: Path = {
        let r: CGFloat = 311.8, cut: CGFloat = 17.3 / 311.8
        func toward(_ p: CGPoint, _ q: CGPoint) -> CGPoint { CGPoint(x: p.x + (q.x - p.x) * cut, y: p.y + (q.y - p.y) * cut) }
        var path = Path()
        for k in 0..<6 {
            let p = rim(k, r), a = toward(p, rim(k + 5, r)), b = toward(p, rim(k + 1, r))
            if k == 0 { path.move(to: a) } else { path.addLine(to: a) }
            path.addQuadCurve(to: b, control: p)
        }
        path.closeSubpath()
        return path
    }()
    struct Piece: Sendable { let path: Path, light: Color, dark: Color, from: CGPoint, to: CGPoint }
    static let pieces: [Piece] = {
        let a: (UInt32, UInt32) = (0xFFFFFF, 0xDADDE3), b: (UInt32, UInt32) = (0xEDEFF3, 0xB9BEC8), c: (UInt32, UInt32) = (0xD5D9E0, 0x9AA1AC)
        return [a, b, c, b, c, a].enumerated().map { n, tone in
            var p = Path()
            p.move(to: CGPoint(x: mid, y: mid)); p.addLine(to: rim(n, 420)); p.addLine(to: rim(n + 1, 420)); p.closeSubpath()
            let box = p.boundingRect
            return Piece(path: p, light: Color(hex: tone.0), dark: Color(hex: tone.1), from: box.origin, to: CGPoint(x: box.minX + box.width * 0.3, y: box.maxY))
        }
    }()
    static func arrow(_ side: CGFloat, _ tip: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 393, y: side)); p.addLine(to: CGPoint(x: 512, y: tip)); p.addLine(to: CGPoint(x: 631, y: side))
        return p
    }
    static let upper = arrow(484, 373), lower = arrow(618, 515)
}

/// The splash's own clock: a slow frame while the app starts pauses the animation instead of skipping part of it.
private final class SplashClock {
    private(set) var t = 0.0
    private var last: Date?
    func tick(_ now: Date, _ end: Double) -> Double {
        if let last { t = min(t + min(max(0, now.timeIntervalSince(last)), 0.034), end) }
        last = now
        return t
    }
}

/// Splash (approved Jan 2): six steel pieces turn in and lock like a nut, the red arrows push up, the name appears, then
/// the app opens through the hexagon. 2.2 s, drawn by the app (no pictures), same timing as Android. With Reduce Motion
/// it's the finished logo and a short fade.
struct SplashView: View {
    /// One still moment, for checking the look.
    var at: Double? = nil
    let onDone: () -> Void
    static let black = Color(red: 0x0B/255, green: 0x0B/255, blue: 0x0D/255)
    // Seconds. The same numbers as SplashOverlay.kt.
    private static let locked = 0.6, arrows = 0.74, wordIn = 0.94, open = 1.65, end = 2.21
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clock = SplashClock()
    @State private var fade = false

    var body: some View {
        TimelineView(.animation(paused: reduceMotion || at != nil)) { tl in
            let t = at ?? (reduceMotion ? Self.open : clock.tick(tl.date, Self.end))
            GeometryReader { geo in scene(t, geo.size) }
        }
        .opacity(fade ? 0 : 1)
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task {
            if at != nil { return }
            if reduceMotion {
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(.easeOut(duration: 0.4)) { fade = true }
                try? await Task.sleep(for: .milliseconds(420))
            } else {
                let tap = UIImpactFeedbackGenerator(style: .medium)
                tap.prepare()
                let limit = Date().addingTimeInterval(6)   // never keeps anyone out of the app
                var tapped = false
                while clock.t < Self.end, Date() < limit, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(12))
                    if !tapped, clock.t >= Self.locked { tapped = true; tap.impactOccurred() }
                }
            }
            onDone()
        }
    }

    private static func seg(_ t: Double, _ a: Double, _ b: Double) -> Double { min(max((t - a) / (b - a), 0), 1) }
    private static func ease(_ x: Double) -> Double { bezier(0.16, 0.84, 0.3, 1, x) }
    /// A CSS-style timing curve, so both phones move exactly like the approved design.
    private static func bezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        func at(_ a: Double, _ b: Double, _ s: Double) -> Double {
            let r = 1 - s
            return 3 * r * r * s * a + 3 * r * s * s * b + s * s * s
        }
        var lo = 0.0, hi = 1.0
        for _ in 0..<14 { let m = (lo + hi) / 2; if at(x1, x2, m) < x { lo = m } else { hi = m } }
        return at(y1, y2, (lo + hi) / 2)
    }

    private func scene(_ t: Double, _ size: CGSize) -> some View {
        let open = Self.bezier(0.6, 0, 0.3, 1, Self.seg(t, Self.open, Self.end))
        let hole: CGFloat = hypot(size.width, size.height) * 1.1 * CGFloat(open)
        let mark: CGFloat = min(min(size.width, size.height) * 0.56, 224)
        return ZStack {
            Self.black
            Canvas { c, s in draw(&c, s, mark, t, open) }
            word(t, mark, size)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .mask(HexHole(radius: hole, up: 40).fill(style: FillStyle(eoFill: true)))
    }

    private func draw(_ c: inout GraphicsContext, _ s: CGSize, _ mark: CGFloat, _ t: Double, _ open: Double) {
        let mid = CGPoint(x: s.width / 2, y: s.height / 2 - 40)
        // A red glow behind the logo as the arrows arrive, almost gone again before the app opens.
        let x = Self.seg(t, 0.76, 1.61), p = 1 - (1 - x) * (1 - x)
        let v = (1 - open) * (p < 0.3 ? p / 0.3 : 1 - 0.82 * (p - 0.3) / 0.7)
        if x > 0, v > 0 {
            let r = mark * 1.25
            c.fill(Path(ellipseIn: CGRect(x: mid.x - r, y: mid.y - r, width: 2 * r, height: 2 * r)), with: .radialGradient(Gradient(colors: [Color(hex: 0xB82A42).opacity(0.5 * v), Color(hex: 0xB82A42).opacity(0)]), center: mid, startRadius: 0, endRadius: r))
        }
        let scale = mark / 724 * CGFloat(1 + 6 * open)
        c.translateBy(x: mid.x, y: mid.y)
        c.scaleBy(x: scale, y: scale)
        c.translateBy(x: -LockArt.mid, y: -LockArt.mid)
        let solid = Self.seg(t, Self.arrows + 0.12, Self.arrows + 0.38)
        if solid < 1 {
            var steel = c
            steel.clip(to: LockArt.hexagon)
            for (n, piece) in LockArt.pieces.enumerated() {
                let from = 0.06 + Double(n) * 0.055
                let p = Self.ease(Self.seg(t, from, from + 0.62))
                if p <= 0 { continue }
                let turnIn = min(p / 0.8, 1)
                let angle: Double = p < 0.8 ? -150 + 156 * turnIn : 6 * (1 - (p - 0.8) / 0.2)
                let size = CGFloat(0.2 + 0.8 * turnIn)
                var d = steel
                d.opacity = turnIn
                d.translateBy(x: LockArt.mid, y: LockArt.mid)
                d.rotate(by: .degrees(angle))
                d.scaleBy(x: size, y: size)
                d.translateBy(x: -LockArt.mid, y: -LockArt.mid)
                let metal = GraphicsContext.Shading.linearGradient(Gradient(colors: [piece.light, piece.dark]), startPoint: piece.from, endPoint: piece.to)
                d.fill(piece.path, with: metal)
                d.stroke(piece.path, with: metal, lineWidth: 3)
            }
        }
        if solid > 0 { c.fill(LockArt.hexagon, with: .color(.white.opacity(solid))) }
        func arrow(_ path: Path, _ color: Color, _ from: Double, _ over: Double) {
            let p = Self.ease(Self.seg(t, from, from + 0.46))
            if p <= 0 { return }
            let up = min(p / 0.7, 1)
            let y: Double = p < 0.7 ? 210 - (210 + over) * up : -over * (1 - (p - 0.7) / 0.3)
            var d = c
            d.opacity = up
            d.translateBy(x: 0, y: CGFloat(y))
            d.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 84, lineCap: .round, lineJoin: .round))
        }
        arrow(LockArt.lower, Color(hex: 0xB01E37), Self.arrows + 0.09, 12)
        arrow(LockArt.upper, Color(hex: 0xE5536A), Self.arrows, 16)
    }

    /// Sized with the logo, not with the text size setting: it is part of the logo.
    private func word(_ t: Double, _ mark: CGFloat, _ size: CGSize) -> some View {
        let p = Self.ease(Self.seg(t, Self.wordIn, Self.wordIn + 0.48))
        return Text(verbatim: "Ironcue")
            .font(.custom("BarlowCondensed-ExtraBold", fixedSize: mark * 0.259))
            .foregroundStyle(Color.white)
            .opacity(p * (1 - Self.seg(t, Self.open, Self.open + 0.16)))
            .position(x: size.width / 2, y: size.height / 2 - 40 + mark * 0.74 + CGFloat(26 * (1 - p)))
    }
}

/// The whole screen minus a pointy-top hexagon (even-odd fill), for the splash's reveal.
struct HexHole: Shape {
    var radius: CGFloat
    var up: CGFloat = 0
    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        guard radius > 0.5 else { return p }
        let c = CGPoint(x: rect.midX, y: rect.midY - up)
        p.move(to: CGPoint(x: c.x, y: c.y - radius))
        for i in 1..<6 {
            let a = CGFloat(i) * .pi / 3
            p.addLine(to: CGPoint(x: c.x + radius * sin(a), y: c.y - radius * cos(a)))
        }
        p.closeSubpath()
        return p
    }
}
