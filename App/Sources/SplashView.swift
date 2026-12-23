import SwiftUI
import UIKit
import RepWiseCore

/// The splash pictures: raw iron, 24 steps from iron to logo, 12 steps of cooling, the finished logo and the hammer.
/// Decoded once on a background thread; the first two are ready before anything moves.
private final class SplashArt: @unchecked Sendable {
    private let lock = NSLock()
    private var pics: [String: Image] = [:]
    private static func load(_ n: String) -> Image? {
        guard let u = Bundle.main.url(forResource: "iron_s_" + n, withExtension: "webp"), let d = try? Data(contentsOf: u), let i = UIImage(data: d) else { return nil }
        return Image(uiImage: i.preparingForDisplay() ?? i)
    }
    func one(_ n: String) { autoreleasepool { if let i = Self.load(n) { lock.lock(); pics[n] = i; lock.unlock() } } }
    func start(_ ready: @escaping @Sendable () -> Void) {
        Thread.detachNewThread { [self] in
            one("l"); one("h"); ready()
            for i in 0..<24 { one(String(format: "m%02d", i)) }
            one("end")
            for i in 0..<12 { one(String(format: "c%02d", i)) }
        }
    }
    /// This picture, or the closest earlier one when a slow phone hasn't decoded it yet.
    func pic(_ group: String, _ i: Int) -> Image? {
        lock.lock(); defer { lock.unlock() }
        for k in stride(from: i, through: 0, by: -1) { if let p = pics[group + String(format: "%02d", k)] { return p } }
        return group == "m" ? pics["l"] : pics["m23"]
    }
    func pic(_ n: String) -> Image? { lock.lock(); defer { lock.unlock() }; return pics[n] }
}

/// Splash (approved Dec 22): three hammer hits turn raw iron into the logo, the name appears, then the app opens through
/// the logo's hexagon. 3.1 s, same pictures and timing as Android. With Reduce Motion it's the finished logo and a short fade.
struct SplashView: View {
    /// One still moment, for checking the look.
    var at: Double? = nil
    let onDone: () -> Void
    static let black = Color(red: 0x0B/255, green: 0x0B/255, blue: 0x0D/255)
    private static let rose = Color(red: 0xF0/255, green: 0x63/255, blue: 0x7A/255)
    private static let hits = [0.42, 0.92, 1.42], shapes = [0.3, 0.62, 1.0], step = 0.3
    private static let wordIn = 2.05, open = 2.6, end = 3.1, big = 0.60, small = 0.42
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var art = SplashArt()
    @State private var start: Date?
    @State private var fade = false

    var body: some View {
        TimelineView(.animation(paused: start == nil || reduceMotion)) { tl in
            let t = at ?? (reduceMotion ? Self.open - 0.01 : min(max(0, start.map { tl.date.timeIntervalSince($0) } ?? 0), Self.end))
            GeometryReader { geo in scene(t, geo.size, ready: start != nil) }
        }
        .opacity(fade ? 0 : 1)
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task {
            if reduceMotion {
                await Task.detached { [art] in art.one("end") }.value
                start = Date()
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(.easeOut(duration: 0.4)) { fade = true }
                try? await Task.sleep(for: .milliseconds(420))
            } else {
                await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in art.start { c.resume() } }
                if at != nil { try? await Task.sleep(for: .seconds(4)); start = Date(); return }
                start = Date()
                let tap = UIImpactFeedbackGenerator(style: .medium)
                tap.prepare()
                var at = 0.0
                for h in Self.hits { try? await Task.sleep(for: .seconds(h - at)); at = h; tap.impactOccurred(); tap.prepare() }
                try? await Task.sleep(for: .seconds(Self.end - at))
            }
            onDone()
        }
    }

    private static func seg(_ t: Double, _ a: Double, _ b: Double) -> Double { min(max((t - a) / (b - a), 0), 1) }
    private static func smooth(_ v: Double) -> Double { v * v * (3 - 2 * v) }

    /// The sparks: the same handful for every hit. Direction, life and width.
    private static let sparks: [(u: Double, v: Double, life: Double, w: Double)] = {
        var d = Dice(9)
        return (0..<56).map { _ in let a = -Double.pi * (0.04 + 0.92 * d.next()), s = 0.35 + d.next() * 1.25; return (cos(a) * s, sin(a) * s, 0.25 + d.next() * 0.5, 1 + d.next() * 1.6) }
    }()

    private func scene(_ t: Double, _ size: CGSize, ready: Bool) -> some View {
        let open = Self.seg(t, Self.open, Self.end)
        let hole: CGFloat = hypot(size.width, size.height) * CGFloat(pow(open, 2.2))
        return ZStack {
            Self.black
            if ready { Canvas(rendersAsynchronously: false) { c, s in draw(&c, s, t, open) } }
            word(t, open, size)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .mask(HexHole(radius: hole, up: 45).fill(style: FillStyle(eoFill: true)))
    }

    private func draw(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double, _ open: Double) {
        let short = Double(min(s.width, s.height)), cx = Double(s.width) / 2, cy = Double(s.height) / 2 - 45, zoom = Self.big / 0.88
        let k = Self.smooth(Self.seg(t, 1.5, 2.0)), S = short * (Self.big - (Self.big - Self.small) * k + 3 * open), out = 1 - Self.seg(open, 0.1, 0.55)
        let last = Self.hits.last { t >= $0 }, cool = Self.seg(t, 1.75, 2.2)
        if let last, !reduceMotion { let q = t - last, a = 7 * zoom * exp(-q * 16); c.translateBy(x: a * sin(q * 95), y: a * cos(q * 80)) }
        // Glow behind the hot iron.
        if last != nil, !reduceMotion {
            let heat = Self.smooth(Self.seg(t, Self.hits[0], Self.hits[0] + 0.1)) * (1 - cool * 0.85) * (1 - open)
            let r = S * 0.75
            c.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)), with: .radialGradient(Gradient(colors: [Color(hex: 0xE25224).opacity(0.42 * heat), .clear]), center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: r))
        }
        func pic(_ i: Image?, _ x: Double, _ y: Double, _ side: Double, _ alpha: Double = 1, _ sx: Double = 1, _ sy: Double = 1) {
            guard let i, alpha > 0.003 else { return }
            var d = c
            d.opacity = alpha
            d.draw(i, in: CGRect(x: x - side * sx / 2, y: y - side * sy / 2, width: side * sx, height: side * sy))
        }
        let squash = last.map { exp(-(t - $0) * 13) * cos((t - $0) * 34) * 0.13 } ?? 0
        let y = cy + S * 0.06 * (1 - k)
        var shape = 0.0
        for (i, h) in Self.hits.enumerated() where t >= h {
            let from = i == 0 ? 0 : Self.shapes[i - 1]
            shape = from + (Self.shapes[i] - from) * (1 - pow(1 - Self.seg(t, h, h + Self.step), 2.4))
        }
        if reduceMotion { pic(art.pic("end"), cx, cy, S, out); return }
        if shape <= 0 { pic(art.pic("l"), cx, y, S, Self.smooth(Self.seg(t, 0, 0.22))) }
        else if shape < 0.995 {
            pic(art.pic("m", Int(shape * 23)), cx, y + S * squash * 0.12, S, 1, 1 + squash * 0.7, 1 - squash)
            if t - Self.hits[0] < 0.12 { pic(art.pic("l"), cx, y, S, 1 - (t - Self.hits[0]) / 0.12, 1 + squash * 0.7, 1 - squash) }
        } else {
            if cool < 1 {
                let f = cool * 11, a = Int(f)
                pic(art.pic("c", a), cx, y, S, out)
                if a < 11 { pic(art.pic("c", a + 1), cx, y, S, out * (f - Double(a))) }
            }
            if cool > 0.6 { pic(art.pic("end"), cx, cy, S, out * Self.seg(cool, 0.6, 1)) }
        }
        // Sparks and a small glow under the hammer; never a flash of the whole screen.
        for h in Self.hits {
            let q = t - h
            guard q >= 0, q < 0.8 else { continue }
            let z = short * 0.95 * zoom, py = cy - S * 0.12
            for sp in Self.sparks where q <= sp.life {
                let x = cx + sp.u * q * z, yy = py + (sp.v * q + 1.15 * q * q) * z, a = 1 - q / sp.life
                var p = Path(); p.move(to: CGPoint(x: x, y: yy)); p.addLine(to: CGPoint(x: x - sp.u * 0.035 * z, y: yy - (sp.v + 2.3 * q) * 0.035 * z))
                c.stroke(p, with: .color(Color(red: 1, green: 0.67 + 0.27 * a, blue: 0.27 + 0.35 * a).opacity(a)), style: StrokeStyle(lineWidth: sp.w, lineCap: .round))
            }
            if q < 0.16 {
                let r = short * 0.3 * zoom, v = 1 - q / 0.16
                c.fill(Path(ellipseIn: CGRect(x: cx - r, y: py - r, width: 2 * r, height: 2 * r)), with: .radialGradient(Gradient(stops: [.init(color: Color(hex: 0xFFE8BE).opacity(0.85 * v), location: 0), .init(color: Color(hex: 0xFFA050).opacity(0.35 * v), location: 0.35), .init(color: .clear, location: 1)]), center: CGPoint(x: cx, y: py), startRadius: 0, endRadius: r))
            }
        }
        // The hammer turns around the hand, just off the right edge.
        let lastHit = Self.hits[2]
        guard t < lastHit + 0.42, let hammer = art.pic("h") else { return }
        let hs = short * 1.02 * zoom, arm = hs * 2.46 / 2.95, rise = 62.0
        var angle = 0.0, up = 0.0
        if let i = Self.hits.firstIndex(where: { t < $0 }) {
            let next = Self.hits[i]
            if i == 0 {
                angle = t > next - 0.17 ? -rise * (1 - pow(Self.seg(t, next - 0.17, next), 2.2)) : -rise
                up = 1 - Self.smooth(Self.seg(t, 0, next - 0.17))
            } else {
                let before = Self.hits[i - 1], mid = before + (next - before) * 0.55
                angle = t < mid ? -rise * 0.86 * Self.smooth(Self.seg(t, before + 0.03, mid)) : -rise * 0.86 * (1 - pow(Self.seg(t, next - 0.17, next), 2.2))
            }
        } else { let q = t - lastHit; angle = -rise * Self.smooth(Self.seg(q, 0.04, 0.36)); up = Self.smooth(Self.seg(q, 0.12, 0.42)) }
        var d = c
        d.opacity = 1 - up * 0.5
        d.translateBy(x: cx + arm * 0.93 + up * Double(s.width) * 0.55, y: cy - S * 0.13 - hs * 0.6 / 2.95 + 4 * zoom - up * short * 0.35 * zoom)
        d.rotate(by: .degrees(-90 - angle))
        d.draw(hammer, in: CGRect(x: -hs / 2, y: -hs * (0.5 + 1.44 / 2.95), width: hs, height: hs))
    }

    private func word(_ t: Double, _ open: Double, _ size: CGSize) -> some View {
        let rise = Self.smooth(Self.seg(t, Self.wordIn, Self.wordIn + 0.25)), k = 0.55 + 0.9 * Self.small
        let short = min(size.width, size.height), px = 32 * k
        let font = UIFont(name: "PlusJakartaSans-ExtraBold", size: px) ?? UIFont.systemFont(ofSize: px, weight: .heavy)
        return HStack(spacing: 0) {
            Text(verbatim: "Iron").foregroundStyle(Color.white)
            Text(verbatim: "cue").foregroundStyle(Self.rose)
        }
        .font(Font(font)).tracking(-0.8)
        .opacity(rise * (1 - Self.seg(open, 0, 0.3)))
        .position(x: size.width / 2, y: size.height / 2 - 45 + short * Self.small * 0.5 + 24 * k + CGFloat(10 * (1 - rise)))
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
