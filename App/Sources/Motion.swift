import SwiftUI
import RepWiseCore

// The approved motion ideas (Dec 13). Everything here steps aside when Reduce Motion is on.

/// Buttons and tiles: a slight squish while pressed.
struct SquishStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Squish(pressed: configuration.isPressed) { configuration.label }
    }
    private struct Squish<L: View>: View {
        let pressed: Bool
        @ViewBuilder let label: () -> L
        @Environment(\.accessibilityReduceMotion) private var reduce
        var body: some View {
            label().scaleEffect(pressed && !reduce ? 0.96 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: pressed)
        }
    }
}

/// A number that counts up from zero when it appears (summary after a workout).
struct CountUp: View, Animatable {
    var value: Double
    let format: (Double) -> String
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View { Text(format(value)) }
}

struct CountUpText: View {
    let target: Double
    let format: (Double) -> String
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        CountUp(value: shown, format: format)
            .monospacedDigit()
            .accessibilityLabel(format(target))
            .onAppear {
                if reduce { shown = target } else { withAnimation(.easeOut(duration: 1.2)) { shown = target } }
            }
    }
}

/// Confetti in your colour: a short burst from the middle, drawn with Canvas.
struct ConfettiBurst: View {
    let trigger: Int
    @State private var start: Date?
    @Environment(\.accessibilityReduceMotion) private var reduce
    private struct Bit { let vx: Double, vy: Double, size: Double, spin: Double, colour: Int }
    @State private var bits: [Bit] = []
    var body: some View {
        TimelineView(.animation(paused: start == nil)) { tl in
            Canvas { ctx, size in
                guard let s = start else { return }
                let t = tl.date.timeIntervalSince(s)
                guard t < 2 else { return }
                let colours = [Brand.blue, Brand.blue.opacity(0.6), Brand.blueSoft, Color.orange]
                for b in bits {
                    let x = size.width / 2 + b.vx * t * 60
                    let y = size.height * 0.45 + (b.vy * t + 9 * t * t) * 60
                    var c = ctx
                    c.translateBy(x: x, y: y); c.rotate(by: .radians(b.spin * t * 6))
                    c.opacity = max(0, 1 - t / 2)
                    c.fill(Path(CGRect(x: -b.size, y: -b.size / 2, width: b.size * 2, height: b.size)), with: .color(colours[b.colour]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger, initial: true) { _, v in
            guard v > 0, !reduce else { return }
            bits = (0..<90).map { i in Bit(vx: .random(in: -5...5), vy: .random(in: -11 ... -3), size: .random(in: 3...6), spin: .random(in: -1...1), colour: i % 4) }
            start = Date()
            Task { try? await Task.sleep(for: .seconds(2.1)); start = nil }
        }
    }
}

/// A badge that drops in with a little bounce.
struct DropIn: ViewModifier {
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || reduce ? 1 : 0.6)
            .offset(y: shown || reduce ? 0 : -30)
            .opacity(shown || reduce ? 1 : 0)
            .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.15)) { shown = true } }
    }
}

/// Pulsing green dot: someone is training right now.
struct LiveDot: View {
    var size: CGFloat = 12
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        ZStack {
            if !reduce {
                Circle().fill(Brand.up.opacity(0.5)).frame(width: size, height: size)
                    .scaleEffect(pulse ? 2.6 : 1).opacity(pulse ? 0 : 0.8)
            }
            Circle().fill(Brand.up).frame(width: size, height: size).overlay(Circle().stroke(Brand.card, lineWidth: 2))
        }
        .onAppear { withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true } }
        .accessibilityHidden(true)
    }
}

/// The streak flame: a little bigger for every week in a row (up to 8), with a bounce when it grows.
struct StreakFlame: View {
    let weeks: Int
    var base: CGFloat = 20
    var body: some View {
        Image(systemName: "flame.fill")
            .font(.system(size: base * (0.8 + 0.06 * CGFloat(min(max(weeks, 0), 8)))))
            .foregroundStyle(weeks > 0 ? Color.orange : Brand.muted)
            .symbolEffect(.bounce, value: weeks)
            .accessibilityHidden(true)
    }
}

/// Muscle reveal after a workout: the muscles you just trained colour in from the bottom up.
struct MuscleReveal: View {
    let levels: [Muscle: MuscleWeek.Level]
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        HStack(spacing: 0) {
            ForEach([false, true], id: \.self) { back in
                ZStack {
                    MuscleWeekPicture(levels: [:], back: back)
                    MuscleWeekPicture(levels: levels, back: back)
                        .mask(alignment: .bottom) {
                            GeometryReader { g in
                                Rectangle().frame(height: g.size.height * (shown || reduce ? 1 : 0)).frame(maxHeight: .infinity, alignment: .bottom)
                            }
                        }
                }
            }
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.1).delay(0.3)) { shown = true } }
        .accessibilityHidden(true)
    }
}
