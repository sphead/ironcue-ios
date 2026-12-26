import SwiftUI
import RepWiseCore

// The fluid touches (approved Dec 25): what you tap grows into its page and goes back into it, numbers roll, "Set done"
// melts into a check, and the workout is only deleted by holding. All short, all off with Reduce Motion, and nothing
// runs when nothing moves. Same as Android ui/Fluid.kt.

// MARK: - From what you tap to its page, and back

private struct FluidSpaceKey: EnvironmentKey { static let defaultValue: Namespace.ID? = nil }
extension EnvironmentValues {
    /// Where this screen's taps grow from (each tab has its own).
    var fluidSpace: Namespace.ID? {
        get { self[FluidSpaceKey.self] }
        set { self[FluidSpaceKey.self] = newValue }
    }
}

private struct FluidSource: ViewModifier {
    let id: String
    var space: Namespace.ID?
    @Environment(\.fluidSpace) private var around
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let s = space ?? around { content.matchedTransitionSource(id: id, in: s) } else { content }
    }
}

private struct FluidPage: ViewModifier {
    let id: String?
    let space: Namespace.ID?
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let id, let space, !still { content.navigationTransition(.zoom(sourceID: id, in: space)) } else { content }
    }
}

extension View {
    /// The picture or button a page grows out of.
    func fluidSource(_ id: String, _ space: Namespace.ID? = nil) -> some View { modifier(FluidSource(id: id, space: space)) }
    /// The page that grows out of it (iOS 18 and later; before that it opens the normal way).
    func fluidPage(_ id: String?, _ space: Namespace.ID?) -> some View { modifier(FluidPage(id: id, space: space)) }
    /// Numbers roll to their new value.
    func rolling(_ value: Double) -> some View { modifier(Rolling(value: value)) }
}

private struct Rolling: ViewModifier {
    let value: Double
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        if still { content } else { content.contentTransition(.numericText(value: value)).animation(.snappy(duration: 0.28), value: value) }
    }
}

// MARK: - Small shapes that move once

/// "Set done" draws together into a check, then opens into what comes next.
struct MeltKey: View {
    let then: Color
    let onEnd: () -> Void
    @State private var t = 0.0
    var body: some View {
        Melting(t: t, fill: Focus.fill, then: then).frame(maxWidth: .infinity).frame(height: 54)
            .onAppear { withAnimation(.linear(duration: 0.62)) { t = 1 } }
            .task { try? await Task.sleep(for: .seconds(0.62)); onEnd() }
            .accessibilityHidden(true)
    }
}

private struct Melting: View, Animatable {
    var t: Double
    let fill: Color, then: Color
    var animatableData: Double { get { t } set { t = newValue } }
    private func ease(_ v: Double) -> Double { let x = min(1, max(0, v)); return x * x * (3 - 2 * x) }
    var body: some View {
        let shut = ease(t / 0.38), open = ease((t - 0.7) / 0.3), k = shut - open
        let tick = min(1, max(0, (t - 0.26) / 0.2)) * (1 - open), good = Color(hex: 0x2F8F5B)
        Canvas { c, s in
            let q = CGFloat(k), w = s.width + (s.height - s.width) * q, r = 17 + (s.height / 2 - 17) * q
            let shape = Path(roundedRect: CGRect(x: (s.width - w) / 2, y: 0, width: w, height: s.height), cornerRadius: r)
            c.fill(shape, with: .color(open > 0 ? then : fill))
            c.fill(shape, with: .color(good.opacity(open > 0 ? 1 - open : shut)))
            if tick > 0 {
                let m = CGPoint(x: s.width / 2, y: s.height / 2), u = CGFloat(9 * tick)
                var p = Path(); p.move(to: CGPoint(x: m.x - u, y: m.y)); p.addLine(to: CGPoint(x: m.x - u * 0.25, y: m.y + u * 0.75)); p.addLine(to: CGPoint(x: m.x + u * 1.1, y: m.y - u * 0.8))
                c.stroke(p, with: .color(.white.opacity(tick)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

/// A picture that turns over when it becomes another exercise.
struct TurnsOver<C: View>: View {
    let name: String
    @ViewBuilder let content: (String) -> C
    @State private var shown: String?
    @State private var angle = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        content(shown ?? name)
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .onChange(of: name) { old, new in
                guard !still else { return }
                shown = old
                withAnimation(.easeIn(duration: 0.17)) { angle = 90 } completion: {
                    shown = nil; angle = -90
                    withAnimation(.easeOut(duration: 0.22)) { angle = 0 }
                }
            }
    }
}

/// A few drops fly out, once, each time `trigger` goes up (cheers and reactions).
struct Splash: View {
    let trigger: Int
    var color: Color = Brand.blue
    @State private var t = 1.0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        SplashDrops(t: t, color: color).frame(width: 90, height: 90).allowsHitTesting(false).accessibilityHidden(true)
            .onChange(of: trigger) { old, new in
                guard !still, new > old else { return }
                t = 0
                DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.5)) { t = 1 } }
            }
    }
}

private struct SplashDrops: View, Animatable {
    var t: Double
    let color: Color
    var animatableData: Double { get { t } set { t = newValue } }
    var body: some View {
        Canvas { c, s in
            guard t < 1 else { return }
            for i in 0..<7 {
                let a = Double(i) / 7 * 2 * .pi - 0.4, d = 12 + 28 * t * (i % 2 == 0 ? 1 : 0.75), r = (i % 2 == 0 ? 4.0 : 3.0) * (1 - t)
                let p = CGPoint(x: Double(s.width) / 2 + d * cos(a), y: Double(s.height) / 2 + d * sin(a))
                c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
            }
        }
    }
}

extension GraphicsContext {
    /// Two drops, joined by a neck of liquid while they are close.
    func drops(_ c1: CGPoint, _ r1: CGFloat, _ k1: Color, _ c2: CGPoint, _ r2: CGFloat, _ k2: Color) {
        let gap: CGFloat = 26, d = hypot(c2.x - c1.x, c2.y - c1.y)
        func at(_ c: CGPoint, _ a: CGFloat, _ r: CGFloat) -> CGPoint { CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a)) }
        func ac(_ v: CGFloat) -> CGFloat { acos(min(1, max(-1, v))) }
        if r1 > 1, r2 > 1, d < r1 + r2 + gap, d > abs(r1 - r2) + 1 {
            let v = 0.55 * (1 - max(0, d - r1 - r2) / gap), touch = d < r1 + r2, pi = CGFloat.pi
            let u1 = touch ? ac((r1 * r1 + d * d - r2 * r2) / (2 * r1 * d)) : 0, u2 = touch ? ac((r2 * r2 + d * d - r1 * r1) / (2 * r2 * d)) : 0
            let a = atan2(c2.y - c1.y, c2.x - c1.x), b = ac((r1 - r2) / d)
            let a1 = a + u1 + (b - u1) * v, b1 = a - u1 - (b - u1) * v, a2 = a + pi - u2 - (pi - u2 - b) * v, b2 = a - pi + u2 + (pi - u2 - b) * v
            let p1 = at(c1, a1, r1), q1 = at(c1, b1, r1), p2 = at(c2, a2, r2), q2 = at(c2, b2, r2)
            let h = min(v * 2.4, hypot(p1.x - p2.x, p1.y - p2.y) / (r1 + r2)) * min(1, d * 2 / (r1 + r2)), half = pi / 2
            var p = Path(); p.move(to: p1)
            p.addCurve(to: p2, control1: at(p1, a1 - half, r1 * h), control2: at(p2, a2 + half, r2 * h))
            p.addLine(to: q2)
            p.addCurve(to: q1, control1: at(q2, b2 - half, r2 * h), control2: at(q1, b1 + half, r1 * h))
            p.closeSubpath()
            fill(p, with: .linearGradient(Gradient(colors: [k1, k2]), startPoint: at(c1, a, r1 * 0.7), endPoint: at(c2, a, -r2 * 0.7)))
        }
        if r1 > 0 { fill(Path(ellipseIn: CGRect(x: c1.x - r1, y: c1.y - r1, width: 2 * r1, height: 2 * r1)), with: .color(k1)) }
        if r2 > 0 { fill(Path(ellipseIn: CGRect(x: c2.x - r2, y: c2.y - r2, width: 2 * r2, height: 2 * r2)), with: .color(k2)) }
    }
}

// MARK: - Hold to delete

let holdSeconds = 1.5

/// Fills while you hold it and only then does it. For people who can't hold: VoiceOver's normal tap asks first.
struct HoldButton: View {
    let title: String
    let onHeld: () -> Void
    init(_ title: String, onHeld: @escaping () -> Void) { self.title = title; self.onHeld = onHeld }
    @State private var part = 0.0
    @State private var ask = false
    @State private var done = 0
    var body: some View {
        Text(title).font(Typo.jakarta(16, .bold)).foregroundStyle(Brand.ink)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background { ZStack(alignment: .leading) { Brand.down.opacity(0.16); Brand.down.opacity(0.75).scaleEffect(x: part, anchor: .leading) } }
            .clipShape(RoundedRectangle(cornerRadius: 17)).contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: holdSeconds, maximumDistance: 40) { done += 1; onHeld() } onPressingChanged: { down in
                withAnimation(down ? .linear(duration: holdSeconds) : .spring(duration: 0.3)) { part = down ? 1 : 0 }
            }
            .sensoryFeedback(.impact, trigger: done)
            .accessibilityElement().accessibilityLabel(title).accessibilityAddTraits(.isButton).accessibilityAction { ask = true }
            .sureToDelete($ask, onHeld)
    }
}

extension View {
    /// The plain question, for people who can't hold a button.
    func sureToDelete(_ on: Binding<Bool>, _ yes: @escaping () -> Void) -> some View {
        alert(tr("Delete this workout?"), isPresented: on) {
            Button(tr("Keep it"), role: .cancel) {}
            Button(tr("Delete"), role: .destructive, action: yes)
        } message: { Text(tr("You can restore it for 24 hours.")) }
    }
}

/// Asked inside the workout: hold to delete, so a slip of the thumb never costs a workout.
struct DeleteWorkoutSheet: View {
    let logged: Int
    let delete: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        BottomSheet(tr("Delete this workout?")) {
            Text((logged == 0 ? "" : logged == 1 ? tr("You logged 1 set.") + " " : tr("You logged {0} sets.", logged) + " ") + tr("You can restore it for 24 hours."))
                .font(Typo.body).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
            BigButton(tr("Keep it")) { dismiss() }
            HoldButton(tr("Hold to delete")) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: delete) }
        }
    }
}
