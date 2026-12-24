import SwiftUI
import ImageIO
import RepWiseCore

// The moving iron (approved Dec 23): real turning pictures, unpacked in the background just before they're needed.
// Nothing here is painted in 3D on the phone. It moves only while it's on screen. Same on Android (IronShow.kt).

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
    private var last: [String: CGImage] = [:]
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
        was = still ? nil : p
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
        // Nothing starts before its first picture is here.
        if n.t > 0 || ready(n.act) { n.t += d }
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
        now = n
        for i in embers.indices {
            embers[i].x += embers[i].u * f; embers[i].y += embers[i].v * f
            embers[i].v += (embers[i].floats ? -0.01 : 0.28) * f; embers[i].life -= (embers[i].floats ? 0.014 : 0.032) * f
        }
        embers.removeAll { $0.life <= 0 }
    }

    private func ready(_ a: IronAct) -> Bool {
        switch a {
        case .rock, .cycle: get("t", turnOf(96).0) != nil
        case .shape(let p): get("m" + p.rawValue, 0) != nil
        case .bar: get("br", 0) != nil
        case .hot(let p): get("x" + p.rawValue, 0) != nil
        case .yours: true
        }
    }

    private func name(_ set: String, _ i: Int) -> String { set + (i < 10 ? "0" : "") + String(i) }
    private func get(_ set: String, _ i: Int) -> CGImage? { one(name(set, i)) }
    private func one(_ n: String) -> CGImage? { still ? IronFrames.shared.now(n) : IronFrames.shared.get(n) }
    private func want(_ set: String, _ i: Int) { if !still { IronFrames.shared.want(name(set, i)) } }
    private func turnOf(_ n: Int) -> (Int, Double) { let p = Self.angle / 360 * Double(n), i = Int(p); return (i % n, p - Double(i)) }

    func draw(_ c: GraphicsContext, _ canvas: CGSize, width: Double) {
        guard let now else { return }
        let h = still ? 0 : exp(-hit * 1.4), kick = still ? 0 : exp(-hit * 9)
        let side = size * (1 - 0.05 * kick), at = CGPoint(x: canvas.width / 2, y: canvas.height / 2 + 4 * kick)
        if h > 0.02 { halo(c, h * 0.42, at, side) }
        let al = was != nil ? cl(now.t / 0.35) : 1
        if let was { scene(c, was, 1 - al, side, at, h, width) }
        scene(c, now, al, side, at, h, width)
        for e in embers {
            var p = Path(); let x = at.x + e.x, y = at.y + e.y
            p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x - e.u * 2, y: y - e.v * 2))
            c.stroke(p, with: .color(Color(red: 1, green: (120 + e.life * 110) / 255, blue: 60 / 255).opacity(cl(e.life))), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    private func put(_ c: GraphicsContext, _ i: CGImage?, _ al: Double, _ side: Double, _ at: CGPoint) {
        guard let i, al > 0.01 else { return }
        var k = c; k.opacity = cl(al)
        k.draw(Image(decorative: i, scale: 1), in: CGRect(x: at.x - side / 2, y: at.y - side / 2, width: side, height: side))
    }

    private func halo(_ c: GraphicsContext, _ o: Double, _ at: CGPoint, _ side: Double) {
        guard o >= 0.01, side > 1 else { return }
        let r = side * 0.62
        c.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)),
               with: .radialGradient(Gradient(colors: [Color(hex: 0xE2452C).opacity(cl(o)), Color(hex: 0xE2452C).opacity(0)]), center: at, startRadius: 0, endRadius: r))
    }

    /// Two neighbouring pictures over each other, so the steps between them don't show.
    private func pair(_ c: GraphicsContext, _ set: String, _ i: Int, _ next: Int, _ part: Double, _ al: Double, _ side: Double, _ at: CGPoint) {
        let a = get(set, i) ?? last[set]
        if let a { if last.count > 5 { last = [:] }; last[set] = a }
        put(c, a, al, side, at)
        if part > 0.03, !still { put(c, get(set, next), al * part, side, at) }
    }

    private func turn(_ c: GraphicsContext, _ set: String, _ n: Int, _ al: Double, _ side: Double, _ at: CGPoint) {
        let (i, part) = turnOf(n)
        want(set, (i + (speed < 0 ? n - 1 : 2)) % n)
        pair(c, set, i, (i + 1) % n, part, al, side, at)
    }

    private func morph(_ c: GraphicsContext, _ p: IronPiece, _ u: Double, _ al: Double, _ side: Double, _ at: CGPoint) {
        let f = cl(u) * 23, i = Int(f), set = "m" + p.rawValue
        halo(c, sin(.pi * cl(u)) * 0.4 * al, at, side)
        for k in 2...4 { want(set, min(23, i + k)) }
        pair(c, set, i, min(23, i + 1), f - Double(i), al, side, at)
    }

    /// The finished piece rocks from side to side. Pictures that look the same are stored once.
    private func swayOf(_ i: Int) -> Int { let n = i % 24; return (7...11).contains(n) ? 12 - n : n > 18 ? 36 - n : n }
    private func sway(_ c: GraphicsContext, _ set: String, _ t: Double, _ al: Double, _ side: Double, _ at: CGPoint) {
        let f = (t * 5.2).truncatingRemainder(dividingBy: 24), i = Int(f)
        want(set, swayOf(i + 2))
        pair(c, set, swayOf(i), swayOf(i + 1), f - Double(i), al, side, at)
    }
    private func glow(_ c: GraphicsContext, _ k: String, _ t: Double, _ al: Double, _ side: Double, _ at: CGPoint) {
        let g = get("b" + k, swayOf(Int((t * 5.2).rounded()) % 24)) ?? last["b" + k]
        if let g { last["b" + k] = g }
        put(c, g, al, side * 1.6, at)
    }

    private func scene(_ c: GraphicsContext, _ p: Playing, _ al: Double, _ side: Double, _ at: CGPoint, _ h: Double, _ width: Double) {
        let t = p.t
        switch p.act {
        case .rock:
            turn(c, "t", 96, al, side, at)
            if h > 0.02 { turn(c, "h", 48, h * 0.95 * al, side, at) }
        case .cycle:
            let s = t - 1.6
            if still || s < 0 {
                turn(c, "t", 96, al, side, at)
                if s > -0.6 { for k in 0...2 { want("mkb", k) } }
                return
            }
            let n = Int(s / 3.9), u = s - Double(n) * 3.9, k = Self.pieces[n % 3], set = "m" + k.rawValue
            if u < 1.2 { morph(c, k, sm(u / 1.2), al, side, at) }
            else if u < 2.8 { sway(c, "s" + k.rawValue, u - 1.2, al, side, at) }
            else if u < 3.4 {
                let v = 1 - sm((u - 2.8) / 0.6)
                for b in 1...3 { want(set, max(0, Int(v * 23) - b)) }
                morph(c, k, v, al, side, at)
            } else {
                put(c, get(set, 0) ?? last[set], al, side, at)
                for b in 0...2 { want("m" + Self.pieces[(n + 1) % 3].rawValue, b) }
            }
        case .shape(let k):
            if t <= 0 { turn(c, "t", 96, al, side, at) }
            else if t < 1 { morph(c, k, sm(t), al, side, at) }
            else { sway(c, "s" + k.rawValue, still ? 0 : t - 1, al, side, at) }
        case .bar:
            let i = min(36, max(0, Int((plates * 6).rounded())))
            want("br", min(36, i + 2))
            pair(c, "br", i, i, 0, al, min(width, side * 1.9), at)
        case .hot(let piece):
            let k = piece.rawValue, g = still ? 1 : sm(cl((t - 1.1) / 0.9)), breath = 0.5 - 0.5 * cos((t - 1.1) * 1.7), q = still ? 0 : t
            if g < 1 { halo(c, 0.28 * (1 - g) * al, at, side * 1.08) }
            glow(c, k, q, al * g * (still ? 0.9 : 0.78 + 0.22 * breath), side, at)
            // The finished handle has no cold pictures of its own: it's only ever shown finished.
            if g < 1, piece != .handle { sway(c, "s" + k, q, al, side, at) }
            sway(c, "x" + k, q, piece == .handle ? al : al * g, side, at)
        case .yours(let piece, let stage):
            let k = piece.rawValue, q = still ? 0 : t
            if stage >= Forge.stages {
                glow(c, k, q, al * 0.85, side, at)
                sway(c, "x" + k, q, al, side, at)
                return
            }
            put(c, one("r" + k), al * (still ? 0.72 : 0.62 + 0.2 * sin(t * 1.6)), side * 1.08, at)
            let s = side * (0.64 + 0.2 * Double(stage) / Double(Forge.stages)), low = CGPoint(x: at.x, y: at.y + side * 0.05)
            let fade = from != nil && !still ? cl((t - 0.5) / 0.9) : 1
            if let old = from, fade < 1 { iron(c, k, old, al * (1 - fade), s, low) }
            iron(c, k, Forge.turning(stage), al * fade, s, low)
            if fade >= 1 { from = nil }
        }
    }
    private func iron(_ c: GraphicsContext, _ k: String, _ shape: Int, _ al: Double, _ s: Double, _ at: CGPoint) {
        if shape == 0 { turn(c, "t", 96, al, s, at) } else { turn(c, name("v" + k, shape), 48, al, s, at) }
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
