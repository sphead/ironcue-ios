import SwiftUI
import ImageIO
import RepWiseCore

// The moving iron (3D approved Dec 24): this file decides what it does, IronMetal.swift paints it. Only the barbell with
// its plates is still made of pictures. It moves only while it's on screen. Same on Android (IronShow.kt).

/// What the iron is doing.
enum IronAct: Equatable {
    /// Raw iron, turning.
    case rock
    /// Raw iron that becomes a kettlebell, a dumbbell and a plate, one after another.
    case cycle
    /// Raw iron that becomes this piece and stays.
    case shape(IronPiece)
    /// A barbell with this many plates on each side.
    case bar(Int)
    /// The finished piece: one last hit, then the metal glows red hot.
    case hot(IronPiece)
    /// Home: your iron as far as it is, inside the outline of what it will be.
    case yours(IronPiece, stage: Int)
}

/// Keeps a handful of pictures unpacked, never a whole set. Asked for on the main thread, unpacked on its own.
private final class IronFrames: @unchecked Sendable {
    static let shared = IronFrames()
    private let cache: NSCache<NSString, CGImage> = { let c = NSCache<NSString, CGImage>(); c.countLimit = 18; return c }()
    private let queue = DispatchQueue(label: "iron", qos: .userInitiated)
    private let lock = NSLock()
    private var wanted: [String] = []

    func get(_ name: String) -> CGImage? {
        if let i = cache.object(forKey: name as NSString) { return i }
        want(name)
        return nil
    }

    func want(_ name: String) {
        guard cache.object(forKey: name as NSString) == nil else { return }
        lock.lock()
        let new = !wanted.contains(name)
        if new { wanted.append(name); if wanted.count > 8 { wanted.removeFirst() } }
        lock.unlock()
        guard new else { return }
        queue.async { [self] in
            lock.lock(); let n = wanted.last; lock.unlock()
            guard let n else { return }
            if let i = Self.load(n) { cache.setObject(i, forKey: n as NSString) }
            lock.lock(); wanted.removeAll { $0 == n }; lock.unlock()
        }
    }

    /// Read at once, for a still picture.
    func now(_ name: String) -> CGImage? {
        if let i = cache.object(forKey: name as NSString) { return i }
        guard let i = Self.load(name) else { return nil }
        cache.setObject(i, forKey: name as NSString)
        return i
    }

    private static func load(_ name: String) -> CGImage? {
        guard let u = Bundle.main.url(forResource: "it_" + name, withExtension: "webp"), let s = CGImageSourceCreateWithURL(u as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(s, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}

private struct Ember { var x, y, u, v: Double; let floats: Bool; var life = 1.0 }
private func cl(_ n: Double) -> Double { min(1, max(0, n)) }
private func sm(_ n: Double) -> Double { n * n * (3 - 2 * n) }
private struct Playing { let act: IronAct; var t = 0.0; var struck = false }

@MainActor
private final class IronStage {
    /// The turn goes on from one page to the next.
    static var angle = 0.0
    static var lastSize = 0.0
    /// This phone drops pictures: keep the iron still until the app starts again.
    static var slow = false
    static let pieces: [IronPiece] = [.kettlebell, .dumbbell, .plate]

    var still = false
    private var now: Playing?
    private var was: Playing?
    private var hit = 9.0, speed = 28.0, plates = 0.0, size = 0.0
    private(set) var dragging = false
    private var dragAt = 0.0
    var from: Int?
    private var embers: [Ember] = []
    private var lastBar: CGImage?
    /// How far your iron looks, easing to where it is.
    private var shown = -1.0
    /// Where the turn was when the finished piece came, so it doesn't jump to its pose.
    private var turnedTo = 0.0
    weak var paper: IronMetalView?
    private var drawnAt: Date?
    private var frames = 0, late = 0

    func play(_ a: IronAct) {
        guard let p = now else { now = Playing(act: a, t: still ? 99 : 0); return }
        if p.act == a { return }
        // The same barbell or the same iron carries on; only its numbers change.
        switch (p.act, a) {
        case (.bar, .bar): now = Playing(act: a, t: p.t); return
        case (.yours(let x, _), .yours(let y, _)) where x == y: now = Playing(act: a, t: p.t); return
        default: break
        }
        // The same metal goes on being worked: raw iron into a piece, a piece into the fire. Anything else fades over.
        var goesOn = false
        switch (p.act, a) {
        case (.rock, .rock), (.rock, .cycle), (.rock, .shape): goesOn = true
        case (.shape(let x), .hot(let y)): goesOn = x == y
        default: break
        }
        was = still || goesOn ? nil : p
        turnedTo = Self.angle
        if case .yours = a { shown = -1 }
        now = Playing(act: a, t: still ? 99 : 0)
    }

    func strike() {
        hit = 0
        guard !still else { return }
        for _ in 0..<34 {
            let g = -Double.pi * .random(in: 0...1), s = 2.5 + .random(in: 0...7)
            embers.append(Ember(x: .random(in: -10...10), y: -size * 0.2, u: cos(g) * s, v: sin(g) * s, floats: false))
        }
    }

    func drag(_ x: Double) {
        if !dragging { dragging = true; dragAt = x; speed = 0; return }
        let g = (x - dragAt) * 0.9; dragAt = x
        Self.angle -= g; speed = speed * 0.6 - g * 24
    }
    func dragEnded() { dragging = false; speed = min(900, max(-900, speed)) }

    /// True while something quick happens, which needs every frame. The slow turn is fine at 30 a second.
    var quick: Bool {
        if dragging || abs(speed) > 60 || !embers.isEmpty || hit < 1.2 || was != nil { return true }
        if case .shape = now?.act, let t = now?.t, t < 1.1 { return true }
        return false
    }
    func rest() { drawnAt = nil }

    func step(_ date: Date, target: Double) {
        let gap = drawnAt.map { date.timeIntervalSince($0) } ?? 0
        drawnAt = date
        if gap > 0, frames < 400 { frames += 1; if gap > 0.066 { late += 1 }; if frames > 45, late > frames / 4 { Self.slow = true } }
        let d = still ? 0 : min(0.05, max(0, gap)), f = min(3, d * 60)
        if size == 0 { size = Self.lastSize > 0 && !still ? Self.lastSize : target }
        size += (target - size) * (still ? 1 : min(1, d * 6)); Self.lastSize = size
        if !dragging { speed += (28 - speed) * min(1, d * 1.3); Self.angle += speed * d }
        Self.angle = (Self.angle.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        guard var n = now else { return }
        n.t += d
        was?.t += d
        if n.t >= 0.35 { was = nil }
        hit += d
        if case .bar(let b) = n.act {
            let want = Double(min(6, max(0, b)))
            plates = still ? want : plates + min(d * 4.2, max(-d * 4.2, want - plates))
        }
        if case .hot = n.act, !still {
            if n.t > 1.05, !n.struck { n.struck = true; strike() }
            if n.t > 2, Double.random(in: 0...1) < 0.09 * f {
                embers.append(Ember(x: .random(in: -0.5...0.5) * size * 0.7, y: .random(in: -0.6...0.4) * size * 0.4, u: .random(in: -0.2...0.2), v: -0.9 - .random(in: 0...1), floats: true))
            }
        }
        if case .yours(_, let stage) = n.act {
            let want = Double(min(12, max(0, stage)))
            if shown < 0 { shown = still ? want : Double(min(12, max(0, from ?? stage))) }
            if still { shown = want } else if n.t >= 0.5 { shown += (want - shown) * min(1, d * 3) }
        }
        now = n
        for i in embers.indices {
            embers[i].x += embers[i].u * f; embers[i].y += embers[i].v * f
            embers[i].v += (embers[i].floats ? -0.01 : 0.28) * f; embers[i].life -= (embers[i].floats ? 0.014 : 0.032) * f
        }
        embers.removeAll { $0.life <= 0 }
    }

    /// The 3D of this frame, around the middle `at`.
    func scene3D(_ at: CGPoint) -> [IronDraw] {
        guard let now, size > 0 else { return [] }
        var out: [IronDraw] = []
        let kick = still ? 0 : exp(-hit * 9), side = size * (1 - 0.05 * kick), c = CGPoint(x: at.x, y: at.y + 4 * kick)
        let al = was != nil ? cl(now.t / 0.35) : 1
        if let was { solids(&out, was, 1 - al, side, c) }
        solids(&out, now, al, side, c)
        return out
    }

    private func solids(_ out: inout [IronDraw], _ p: Playing, _ al: Double, _ side: Double, _ at: CGPoint) {
        let t = p.t, a = Self.angle * .pi / 180, h = still ? 0 : exp(-hit * 1.4) * 0.7
        func piece(_ k: String, _ shape: Double, _ ang: Double, _ heat: Double, _ glow: Double, _ s: Double? = nil, _ y: Double? = nil) {
            let s = s ?? side, y = y ?? at.y
            if glow > 0.02 { out.append(.glow(key: k, shape: shape, angle: ang, al: glow * al, x: at.x, y: y, size: s)) }
            out.append(.solid(key: k, shape: shape, angle: ang, heat: heat, al: al, x: at.x, y: y, size: s))
        }
        /// Being shaped: it heats up half way and cools again.
        func worked(_ k: String, _ u: Double) {
            let x = cl(u), e = max(0.85 * pow(max(0, sin(.pi * x)), 1.2), h)
            piece(k, x * 12, a, 1 + e, e * 0.75)
        }
        switch p.act {
        case .rock: piece("kb", 0, a, 1 + h, h)
        case .cycle:
            let c = t - 1.6, n = Int(max(0, c) / 3.9), u = c - Double(n) * 3.9
            worked(Self.pieces[n % 3].rawValue, still || c < 0 ? 0 : u < 1.2 ? sm(u / 1.2) : u < 2.8 ? 1 : u < 3.4 ? 1 - sm((u - 2.8) / 0.6) : 0)
        case .shape(let k): worked(k.rawValue, still || t >= 1 ? 1 : sm(t))
        case .bar: break
        case .hot(let q):
            let k = q.rawValue, g = still ? 1 : sm(cl((t - 1.1) / 0.9)), breath = 0.5 - 0.5 * cos((t - 1.1) * 1.7), pose = ironPose(k)
            // The shortest way round from where it was.
            let far = (turnedTo * .pi / 180 - pose).remainder(dividingBy: 2 * .pi), in_ = sm(cl(t / 0.9))
            piece(k, 12, still ? pose : pose + far * (1 - in_) + 0.55 * sin(t * 1.36) * in_, 1 + max(0.72 * g, h * (1 - g)), still ? 0.85 : max(g * (0.74 + 0.22 * breath), h * 0.8 * (1 - g)))
        case .yours(let q, let stage):
            let k = q.rawValue, s = max(0, shown)
            if stage >= Forge.stages, s > 11.9 { piece(k, 12, a, 1.72, 0.8, side * 0.98); return }
            out.append(.outline(key: k, al: al * (still ? 0.72 : 0.72 + 0.18 * sin(t * 1.6)), x: at.x, y: at.y, size: side * 1.08))
            piece(k, s, a, 1 + h, h, side * 1.05 * (0.66 + 0.24 * s / 12), at.y + side * 0.03)
        }
    }

    /// Sparks, and the barbell. The 3D goes to its own view.
    func draw(_ c: GraphicsContext, _ canvas: CGSize, width: Double) {
        guard let now else { return }
        let at = CGPoint(x: canvas.width / 2, y: canvas.height / 2), list = scene3D(at)
        DispatchQueue.main.async { [weak self] in self?.paper?.show(list) }
        let al = was != nil ? cl(now.t / 0.35) : 1
        if case .bar = was?.act { bar(c, 1 - al, at, width) }
        if case .bar = now.act { bar(c, al, at, width) }
        for e in embers {
            var p = Path(); let x = at.x + e.x, y = at.y + e.y
            p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x - e.u * 2, y: y - e.v * 2))
            c.stroke(p, with: .color(Color(red: 1, green: (120 + e.life * 110) / 255, blue: 60 / 255).opacity(cl(e.life))), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    private func bar(_ c: GraphicsContext, _ al: Double, _ at: CGPoint, _ width: Double) {
        func name(_ i: Int) -> String { "br" + (i < 10 ? "0" : "") + String(i) }
        let i = min(36, max(0, Int((plates * 6).rounded())))
        if !still { IronFrames.shared.want(name(min(36, i + 2))) }
        guard let b = (still ? IronFrames.shared.now(name(i)) : IronFrames.shared.get(name(i))) ?? lastBar else { return }
        lastBar = b
        guard al > 0.01 else { return }
        let w = min(width, size * 1.9)
        var k = c; k.opacity = cl(al)
        k.draw(Image(decorative: b, scale: 1), in: CGRect(x: at.x - w / 2, y: at.y - w / 2, width: w, height: w))
    }
}

/// The moving iron. `iron` is its size; `strikes` hits it with the hammer each time it goes up.
struct IronShow: View {
    let act: IronAct, iron: Double
    var strikes = 0
    var spin = false
    var from: Int? = nil
    @Environment(\.splashUp) private var splashUp
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var s = IronStage()
    @State private var quick = true
    @State private var seen = true
    @State private var tooSlow = false

    var body: some View {
        let still = IronArt.still(reduceMotion) || tooSlow || IronStage.slow
        // Under the splash nobody would see it move, so it starts when the splash has gone.
        let paused = still || splashUp || !seen || phase == .background
        GeometryReader { g in
            TimelineView(.animation(minimumInterval: quick ? nil : 1.0 / 30, paused: paused)) { time in
                Canvas { c, size in
                    s.still = still
                    s.play(act)
                    if paused { s.rest() }
                    s.step(time.date, target: iron)
                    s.draw(c, size, width: g.size.width)
                    if IronStage.slow, !still { DispatchQueue.main.async { tooSlow = true } }
                    let q = s.quick
                    if q != quick, !still { DispatchQueue.main.async { quick = q } }
                }
                .background { IronPaper { s.paper = $0 } }
                // Sparks and glow may reach past the picture's own space.
                .padding(-80)
                .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 10)
            .onChanged { v in if s.dragging || abs(v.translation.width) > abs(v.translation.height) { s.drag(v.location.x) } }
            .onEnded { _ in s.dragEnded() }, including: spin && !still ? .all : .subviews)
        .onAppear { if s.from == nil { s.from = from } }
        .onChange(of: strikes) { _, n in if n > 0 { s.strike(); quick = true } }
        // The next pieces are read ahead of time, so the change from one to the next never waits.
        .task(id: act == .cycle && !still) {
            if act == .cycle, !still { for p in [IronPiece.kettlebell, .dumbbell, .plate] { _ = IronKitMetal.shared?.model(p.rawValue) {} } }
        }
        .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY > 0 } action: { seen = $0 }
        .accessibilityElement()
        .accessibilityLabel(label)
    }

    private var label: String {
        switch act {
        case .rock, .cycle: tr("Raw iron, not shaped yet")
        case .shape, .hot: tr("Your finished piece")
        case .bar(let n): tr("Training days per week: {0}", n)
        case .yours(_, let stage): stage >= Forge.stages ? tr("Your finished piece") : stage == 0 ? tr("Raw iron, not shaped yet") : tr("Your iron, {0}% shaped", stage * 100 / Forge.stages)
        }
    }
}
