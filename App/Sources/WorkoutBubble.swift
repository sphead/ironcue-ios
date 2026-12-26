import SwiftUI
import RepWiseCore

/// The running workout on Home: a round bubble you tap to go back, and a bin you have to hold. Held long enough, the lid
/// opens, the workout is pulled in like liquid and the lid shuts; then the bin is a restore arrow for 24 hours.
/// Same as Android ui/WorkoutBubble.kt.
struct WorkoutBubbles: View {
    /// Home is on the screen (nothing is drawn again and again behind other screens).
    let on: Bool
    let open: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var scene
    private enum Bin { case idle, drop, shut, gone }
    @State private var phase: Bin = .idle
    @State private var since = Date()
    @State private var holding: Date?
    @State private var letGo: (at: Date, part: Double)?
    @State private var hint: String?
    @State private var ask = false
    @State private var resting = false
    @State private var title = ""
    @State private var thrown = 0

    private static let hot = Color(hex: 0xF08A3C)
    private var falling: Bool { phase == .drop || phase == .shut }

    var body: some View {
        // A ZStack that is always there: the falling animation goes on after the workout itself is gone.
        ZStack { if model.active != nil || model.deleted != nil || falling { bubbles } }
            .onAppear { settle() }
            .onChange(of: model.active?.id) { _, _ in settle() }
            .modifier(RestWatch(endsAt: model.restEndsAt, resting: $resting) {})
            .sensoryFeedback(.success, trigger: thrown)
            .sureToDelete($ask) { throwAway() }
            .task(id: hint) { if hint != nil { try? await Task.sleep(for: .seconds(2.6)); if !Task.isCancelled { hint = nil } } }
    }

    private func settle() {
        if let w = model.active { title = w.title; phase = .idle; holding = nil; letGo = nil } else if !falling { phase = .gone }
    }

    private func throwAway() {
        guard model.active != nil, !falling else { return }
        holding = nil; letGo = nil; hint = nil; since = Date(); phase = still ? .gone : .drop; thrown += 1
        model.discardWorkout()
        guard !still else { return }
        Task {
            try? await Task.sleep(for: .seconds(0.55)); guard phase == .drop else { return }
            phase = .shut; since = Date()
            try? await Task.sleep(for: .seconds(1.05)); if phase == .shut { phase = .gone }
        }
    }

    private func held(_ now: Date) -> Double {
        if let h = holding { return min(1, max(0, now.timeIntervalSince(h) / holdSeconds)) }
        if let l = letGo { return l.part * max(0, 1 - now.timeIntervalSince(l.at) / 0.25) }
        return 0
    }

    private var bubbles: some View {
        let fast = holding != nil || letGo != nil || falling, liquid = resting && phase == .idle
        return HStack(spacing: 8) {
            words.frame(maxWidth: .infinity, alignment: .leading)
            ZStack(alignment: .topLeading) {
                // Every frame only while something moves; about 12 pictures a second for the liquid; otherwise nothing.
                TimelineView(.animation(minimumInterval: fast ? nil : still ? 1 : 1.0 / 12, paused: !(on && scene == .active && (fast || liquid)))) { c in
                    drawing(fast || liquid ? c.date : Date())
                }
                touches
            }
            .frame(width: 158, height: 88)
        }
        .padding(.leading, 20).padding(.trailing, 12)
        .background {
            // No box: the page just fades behind them so the words stay readable.
            LinearGradient(stops: [.init(color: Brand.page.opacity(0), location: 0), .init(color: Brand.page.opacity(0.94), location: 0.3), .init(color: Brand.page, location: 1)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false)
        }
    }

    @ViewBuilder private var words: some View {
        let over = model.active == nil && phase != .drop
        VStack(alignment: .leading, spacing: 2) {
            Text(over ? tr("Workout deleted") : title).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
            Group {
                if let hint { Text(hint).foregroundStyle(Brand.link) }
                else if over { Text(tr("Restore for 24 hours")) }
                else if resting, let end = model.restEndsAt {
                    // The system counts these; the row isn't drawn again each second.
                    let p = tr("Rest, {0} left", "|").split(separator: "|", omittingEmptySubsequences: false)
                    Text(p.first ?? "") + Text(timerInterval: Date.now...max(Date.now, end), countsDown: true) + Text(p.count > 1 ? p[1] : "")
                } else if let w = model.active {
                    let sets = tr("{0} of {1} sets", w.sets.filter(\.completed).count, w.sets.count)
                    if model.clockStarted { Text(Date(timeIntervalSince1970: Double(w.startedAt) / 1000), style: .timer) + Text(" · " + sets) } else { Text(sets) }
                }
            }
            .font(Typo.small).monospacedDigit().foregroundStyle(Brand.muted).lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }

    /// The two places to touch, bigger than they look.
    private var touches: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 68, height: 68).fluidSource("bubble").offset(x: 84, y: 10).allowsHitTesting(false)
            if model.active != nil, phase == .idle {
                Color.clear.frame(width: 64, height: 64).contentShape(Circle())
                    .onLongPressGesture(minimumDuration: holdSeconds, maximumDistance: 40) { throwAway() } onPressingChanged: { press($0) }
                    .accessibilityElement().accessibilityLabel(tr("Delete workout")).accessibilityAddTraits(.isButton).accessibilityAction { ask = true }
                    .offset(x: 0, y: 12)
                Button(action: open) { Color.clear.frame(width: 72, height: 72).contentShape(Circle()) }.buttonStyle(.plain).accessibilityLabel(tr("Resume workout")).offset(x: 82, y: 8)
            } else if model.deleted != nil, phase == .gone {
                Button { model.restoreWorkout() } label: { Color.clear.frame(width: 64, height: 64).contentShape(Circle()) }.buttonStyle(.plain).accessibilityLabel(tr("Restore workout")).offset(x: 0, y: 12)
            }
        }
    }

    private func press(_ down: Bool) {
        guard phase == .idle else { return }
        if down { holding = Date(); letGo = nil; hint = tr("Keep holding to delete"); return }
        guard let h = holding else { return }
        let part = min(1, Date().timeIntervalSince(h) / holdSeconds), at = Date()
        holding = nil
        if part >= 0.99 { return }   // held long enough: it's being deleted
        letGo = (at, part); hint = tr("Not deleted. Hold until the ring is full.")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { if letGo?.at == at { letGo = nil } }
    }

    // MARK: the drawing

    private func drawing(_ now: Date) -> some View {
        let left = resting ? max(0, model.restEndsAt?.timeIntervalSince(now) ?? 0) : 0
        let part = min(1, left / max(model.restTotal, 1)), p = held(now), wave = still ? 0 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000) * 2.75
        let s = phase == .drop ? min(1, now.timeIntervalSince(since) / 0.55) : phase == .shut ? min(1, now.timeIntervalSince(since) / 1.05) : 0
        return ZStack(alignment: .topLeading) {
            Canvas { g, _ in
                let b = CGPoint(x: 32, y: 44), grey = Color(light: 0x6B6D77, dark: 0x45464F)
                var c = CGPoint(x: 118, y: 44), r = 34.0, lid = 0.0, puff = 1.0, back = phase == .gone ? 1.0 : 0
                switch phase {
                case .idle:
                    if !still { c.x -= 24 * p; r -= 4 * p }
                    lid = -48 * p; puff = 1 + 0.06 * p
                case .drop:
                    let e = s * s * (3 - 2 * s)
                    let up: Double = sin(min(1, s * 1.15) * Double.pi * 0.9) * 40 * (1 - s * 0.2)
                    c = CGPoint(x: 94 - 62 * e, y: 44 - up); r = 30 * (1 - 0.85 * s); lid = -48 - 30 * sin(s * .pi)
                case .shut:
                    let t = s * 1.05
                    r = 0; lid = -48 * max(0, 1 - t / 0.12); puff = 1 + 0.2 * exp(-6 * t) * sin(t * 26); back = min(1, max(0, (t - 0.75) / 0.25))
                    let q: Double = 6 - 10 * t
                    if q > 0 {
                        for k in [-1.0, 0, 1] {
                            let rise: Double = 96 * t * (k == 0 ? 1.3 : 1)
                            Self.dot(g, CGPoint(x: 32 + k * 62 * t, y: 26 - rise + 300 * t * t), q)
                        }
                    }
                case .gone: r = 0
                }
                g.drops(b, 26 * puff, grey, c, r, Brand.blue)
                if r > 0 { Self.bubble(g, c, r, part, wave, left > 0) }
                if phase == .idle, p > 0.01 { var ring = Path(); ring.addArc(center: b, radius: 30, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * p), clockwise: false); g.stroke(ring, with: .color(Color(hex: 0xFF6B5E)), style: StrokeStyle(lineWidth: 4, lineCap: .round)) }
                Self.bin(g, b, puff, lid, 1 - back)
                if back > 0 { Self.arrow(g, b, back) }
            }
            .frame(width: 158, height: 88)
            if left > 0, phase == .idle { Text("\(Int(left.rounded(.up)))").font(Typo.number(24)).foregroundStyle(.white).lineLimit(1).frame(width: 68, height: 68).offset(x: 84, y: 10) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private static func dot(_ g: GraphicsContext, _ c: CGPoint, _ r: Double) { g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(Brand.blue)) }

    /// The workout: a play sign, or the rest running out as liquid.
    private static func bubble(_ g: GraphicsContext, _ at: CGPoint, _ r: Double, _ part: Double, _ wave: Double, _ rest: Bool) {
        let c = (x: Double(at.x), y: Double(at.y))
        if rest {
            var ball = g; ball.clip(to: Path(ellipseIn: CGRect(x: c.x - r + 1, y: c.y - r + 1, width: 2 * r - 2, height: 2 * r - 2)))
            let top = c.y + r - 2 * r * part
            var p = Path(); p.move(to: CGPoint(x: c.x - r, y: c.y + r))
            for i in 0...12 { let x = c.x - r + r / 6 * Double(i); p.addLine(to: CGPoint(x: x, y: top + sin((x - c.x) / (r * 0.27) + wave) * r * 0.075)) }
            p.addLine(to: CGPoint(x: c.x + r, y: c.y + r)); p.closeSubpath()
            ball.fill(p, with: .color(hot))
        } else {
            let k = r / 34; var p = Path(); p.addLines([CGPoint(x: c.x - 7 * k, y: c.y - 11 * k), CGPoint(x: c.x + 12 * k, y: c.y), CGPoint(x: c.x - 7 * k, y: c.y + 11 * k)]); p.closeSubpath()
            g.fill(p, with: .color(.white))
        }
    }

    private static func bin(_ g: GraphicsContext, _ c: CGPoint, _ u: Double, _ lid: Double, _ alpha: Double) {
        guard alpha > 0 else { return }
        let style = StrokeStyle(lineWidth: 2.4 * u, lineCap: .round, lineJoin: .round), ink = GraphicsContext.Shading.color(.white.opacity(alpha))
        func q(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: c.x + x * u, y: c.y + y * u) }
        var body = Path(); body.addLines([q(-8, -5), q(-6.5, 11), q(6.5, 11), q(8, -5)])
        body.move(to: q(-2.5, 0)); body.addLine(to: q(-2.5, 6)); body.move(to: q(2.5, 0)); body.addLine(to: q(2.5, 6))
        g.stroke(body, with: ink, style: style)
        var top = g; let hinge = q(-11, -5)
        top.translateBy(x: hinge.x, y: hinge.y); top.rotate(by: .degrees(lid)); top.translateBy(x: -hinge.x, y: -hinge.y)
        var l = Path(); l.move(to: q(-11, -5)); l.addLine(to: q(11, -5)); l.move(to: q(-4, -5)); l.addLine(to: q(-4, -9)); l.addLine(to: q(4, -9)); l.addLine(to: q(4, -5))
        top.stroke(l, with: ink, style: style)
    }

    private static func arrow(_ g: GraphicsContext, _ c: CGPoint, _ alpha: Double) {
        func q(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: c.x + x, y: c.y + y) }
        var p = Path(); p.move(to: q(-9, -3)); p.addLine(to: q(4, -3))
        p.addCurve(to: q(4, 10), control1: q(13, -3), control2: q(13, 10)); p.addLine(to: q(-3, 10))
        p.move(to: q(-4, -8)); p.addLine(to: q(-9, -3)); p.addLine(to: q(-4, 2))
        g.stroke(p, with: .color(.white.opacity(alpha)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
    }
}
