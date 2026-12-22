import SwiftUI
import RepWiseCore

/// Decodes the splash pictures a few at a time, off the main thread. A slow phone skips pictures instead of lagging.
private final class SplashFrames: @unchecked Sendable {
    static let count = 55, fps = 30.0
    private let lock = NSLock()
    private var ready: [Int: UIImage] = [:]
    private var shown: UIImage?
    private var wanted = 0
    private var stopped = false

    static func load(_ i: Int) -> UIImage? {
        guard let url = Bundle.main.url(forResource: String(format: "splash%02d", i), withExtension: "webp"),
              let data = try? Data(contentsOf: url), let img = UIImage(data: data) else { return nil }
        return img.preparingForDisplay() ?? img
    }

    /// `started` is called once the first picture is ready (or can't be read).
    func start(_ started: @escaping @Sendable () -> Void) {
        Thread.detachNewThread { [self] in
            var i = 0
            while i < Self.count {
                autoreleasepool {
                    let img = Self.load(i)
                    lock.lock(); if let img { ready[i] = img }; lock.unlock()
                }
                if i == 0 { started() }
                while true {   // never more than three waiting
                    lock.lock(); let full = ready.count >= 3, stop = stopped, w = wanted; lock.unlock()
                    if stop { return }
                    if !full { i = max(i + 1, min(w, Self.count - 1)); break }
                    Thread.sleep(forTimeInterval: 0.004)
                }
            }
        }
    }

    /// The newest decoded picture for this moment.
    func image(at t: Double) -> UIImage? {
        lock.lock(); defer { lock.unlock() }
        let want = min(max(0, Int(t * Self.fps)), Self.count - 1)
        wanted = want
        if let best = ready.keys.filter({ $0 <= want }).max() {
            shown = ready[best]
            ready = ready.filter { $0.key > best }
        }
        return shown
    }

    func stop() { lock.lock(); stopped = true; ready = [:]; lock.unlock() }
}

/// Splash (approved Dec 21): the plates slide onto the barbell, it turns to face you and melts into the logo, the name
/// appears, then the app opens through the logo's hexagon. 2.85 s, same frames and timing as Android.
/// With Reduce Motion it's the finished logo and a short fade.
struct SplashView: View {
    let onDone: () -> Void
    static let black = Color(red: 0x0B/255, green: 0x0B/255, blue: 0x0D/255)
    private static let rose = Color(red: 0xF0/255, green: 0x63/255, blue: 0x7A/255)
    private static let wordIn = 1.7, wordOut = 2.3, open = 2.35, end = 2.85
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frames = SplashFrames()
    @State private var start: Date?
    @State private var still: UIImage?
    @State private var fade = false

    var body: some View {
        TimelineView(.animation(paused: start == nil || reduceMotion)) { tl in
            let t = reduceMotion ? 2.1 : min(max(0, start.map { tl.date.timeIntervalSince($0) } ?? 0), Self.end)
            GeometryReader { geo in scene(t, geo.size) }
        }
        .opacity(fade ? 0 : 1)
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task {
            if reduceMotion {
                still = SplashFrames.load(SplashFrames.count - 1)
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(.easeOut(duration: 0.4)) { fade = true }
                try? await Task.sleep(for: .milliseconds(420))
            } else {
                await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in frames.start { c.resume() } }
                start = Date()
                try? await Task.sleep(for: .seconds(Self.end))
                frames.stop()
            }
            onDone()
        }
    }

    private func seg(_ t: Double, _ a: Double, _ b: Double) -> Double { min(max((t - a) / (b - a), 0), 1) }

    private func scene(_ t: Double, _ size: CGSize) -> some View {
        let open: Double = seg(t, Self.open, Self.end)
        let centre = CGPoint(x: size.width / 2, y: size.height / 2 - 45)
        let short: CGFloat = min(size.width, size.height)
        let img: UIImage? = reduceMotion ? still : (start == nil ? nil : frames.image(at: t))
        // The app shows through a hexagon that grows out of the logo.
        let hole: CGFloat = hypot(size.width, size.height) * CGFloat(pow(open, 2.2))
        // Full size while the bar is seen from the side (it runs off both edges); half size once it faces you.
        let s: Double = seg(t, 1, 1.6)
        let shrink: Double = 0.5 * s * s * (3 - 2 * s)
        return ZStack {
            Self.black
            barbell(img, side: short * CGFloat(1 - shrink + 3 * open), opacity: 1 - seg(open, 0.1, 0.55)).position(centre)
            word(t, centre: centre, short: short)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .mask(HexHole(radius: hole, up: 45).fill(style: FillStyle(eoFill: true)))
    }

    @ViewBuilder
    private func barbell(_ img: UIImage?, side: CGFloat, opacity: Double) -> some View {
        if let img {
            Image(uiImage: img).resizable().interpolation(.medium).frame(width: side, height: side).opacity(opacity)
        }
    }

    private func word(_ t: Double, centre: CGPoint, short: CGFloat) -> some View {
        let rise: Double = 1 - pow(1 - seg(t, Self.wordIn, Self.wordIn + 0.35), 3)
        let gone: Double = seg(t, Self.wordOut, Self.wordOut + 0.15)
        let y: CGFloat = centre.y + short * 0.24 + 20 + CGFloat(14 * (1 - rise))
        let font = UIFont(name: "PlusJakartaSans-ExtraBold", size: 32) ?? UIFont.systemFont(ofSize: 32, weight: .heavy)
        return HStack(spacing: 0) {
            Text(verbatim: "Iron").foregroundStyle(Color.white)
            Text(verbatim: "cue").foregroundStyle(Self.rose)
        }
        .font(Font(font))
        .tracking(-0.9)
        .opacity(rise * (1 - gone))
        .position(x: centre.x, y: y)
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
