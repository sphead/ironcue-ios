import SwiftUI
import UIKit
import RepWiseCore

// The rest on the workout screen (approved Dec 26): orange fills the page and sinks as the time runs out, "How many more
// could you do?" is big, "Set done" throws a plate on the set, and the last orange lands as "Let's go".
// Everything is worked out from the clock, so it is right after another app or a locked phone. Same as Android ui/RestOrange.kt.

/// Where the main button and the set boxes are, for what flies between them.
struct Spots: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) { value.merge(nextValue()) { _, b in b } }
}
extension View {
    func spot(_ name: String) -> some View { anchorPreference(key: Spots.self, value: .bounds) { [name: $0] } }
}

/// What's in the air right now.
enum Flight: Equatable {
    /// A plate, from the button to the set you just did.
    case plate(Int64)
    /// The last orange, from the floor to the button.
    case drop
    var length: Double { self == .drop ? 0.98 : 0.57 }
}

private func smooth(_ v: CGFloat) -> CGFloat { let x = min(1, max(0, v)); return x * x * (3 - 2 * x) }
private let hotGradient = LinearGradient(colors: [Color(hex: 0xC8391F), Color(hex: 0xC64A16)], startPoint: .leading, endPoint: .trailing)

/// The orange behind the page. `since`: when it started to rise.
struct RestFlood: View {
    let endsAt: Date, total: TimeInterval, since: Date
    @Environment(\.accessibilityReduceMotion) private var still
    private static let top = Color(light: 0xFFA766, dark: 0xC94E27), mid = Color(light: 0xF98A5E, dark: 0xA83529), low = Color(light: 0xF2A08D, dark: 0x6D1F2F)

    var body: some View {
        // Slow and simple on purpose: one shape, 20 pictures a second, one a second with Reduce Motion.
        TimelineView(.animation(minimumInterval: still ? 1 : 0.05)) { line in
            Canvas { g, s in
                let left = endsAt.timeIntervalSince(line.date), full = CGFloat(min(1, max(0, left / max(total, 1))))
                let up = still ? 1 : smooth(CGFloat(line.date.timeIntervalSince(since) / 0.55)), part = min(full, up)
                guard part > 0 else { return }
                let t = CGFloat(line.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)), y0 = s.height - (s.height + 10) * part
                func wave(_ x: CGFloat) -> CGFloat {
                    guard !still else { return y0 }
                    let a: CGFloat = sin(x / 70 + t * 1.9) * 4, b: CGFloat = sin(x / 31 - t * 2.6) * 2
                    return y0 + a + b
                }
                var edge = Path()
                edge.move(to: CGPoint(x: 0, y: wave(0)))
                for x in stride(from: CGFloat(10), through: s.width + 10, by: 10) { edge.addLine(to: CGPoint(x: x, y: wave(x))) }
                var body = edge
                body.addLine(to: CGPoint(x: s.width + 10, y: s.height)); body.addLine(to: CGPoint(x: 0, y: s.height)); body.closeSubpath()
                g.fill(body, with: .linearGradient(Gradient(stops: [.init(color: Self.top, location: 0), .init(color: Self.mid, location: 0.45), .init(color: Self.low, location: 1)]),
                                                   startPoint: CGPoint(x: 0, y: y0), endPoint: CGPoint(x: 0, y: s.height)))
                g.stroke(edge, with: .color(Color(hex: 0xFFE2A8)), lineWidth: 3)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The one clock during the rest. Tap it to change the time.
struct RestClock: View {
    let endsAt: Date
    let onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: 10) {
                Text(timerInterval: Date.now...max(Date.now, endsAt), countsDown: true).font(Typo.number(48)).monospacedDigit().lineLimit(1).fixedSize()
                Text(tr("Rest")).font(Typo.jakarta(15, .semibold))
            }
            .foregroundStyle(Focus.text).padding(.leading, 4).frame(minHeight: 52).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityHint(tr("Change rest time"))
    }
}

/// During the rest the button is only a quiet way to stop it.
struct SkipRestKey: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(tr("Skip rest")).font(Typo.jakarta(16, .semibold)).foregroundStyle(Wk.soft).frame(maxWidth: .infinity, minHeight: 54)
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(Wk.box, lineWidth: 1.5)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// What the last orange turns into.
struct GoKey: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(tr("Let's go")).font(Typo.jakarta(18, .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 54).background(hotGradient, in: Capsule())
        }
        .buttonStyle(SquishStyle())
    }
}

/// "How many more could you do?" across the whole card, so it isn't missed. Nil: not sure.
struct BigAsk: View {
    /// Set when the question is about the exercise before this one.
    let about: String?
    let answer: (Int?) -> Void
    @State private var picked: Int?
    @Environment(\.dynamicTypeSize) private var type

    private func word(_ r: Int) -> String { r == 0 ? tr("None") : r == 3 ? tr("Easy") : tr("more") }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                if let about { Text(about).font(Typo.jakarta(14, .semibold)).foregroundStyle(Focus.accent) }
                Text(tr("How many more could you do?")).font(Typo.jakarta(20, .heavy)).foregroundStyle(Focus.text).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: type >= .xxxLarge ? 2 : 4), spacing: 7) {
                ForEach(0..<4, id: \.self) { r in
                    let on = picked == r
                    Button {
                        guard picked == nil else { return }
                        picked = r
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        // Long enough to see what you picked.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { answer(r) }
                    } label: {
                        VStack(spacing: 2) {
                            Text(r == 3 ? "3+" : "\(r)").font(Typo.number(38))
                            Text(word(r)).font(Typo.jakarta(13, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(on ? .white : Focus.text).padding(.horizontal, 2).frame(maxWidth: .infinity, minHeight: 86)
                        .background(on ? AnyShapeStyle(hotGradient) : AnyShapeStyle(Wk.nowBox), in: RoundedRectangle(cornerRadius: 17))
                        .overlay(RoundedRectangle(cornerRadius: 17).stroke(on ? Color(hex: 0xFFB45C) : Wk.cardLine))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SquishStyle())
                    .accessibilityLabel(tr("{0} more", r == 3 ? "3+" : "\(r)"))
                }
            }
            Button(tr("Not sure")) { if picked == nil { answer(nil) } }
                .font(Typo.jakarta(14, .semibold)).foregroundStyle(Wk.soft).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(.top, 14)
    }
}

/// Draws what's in the air, over the page. Positions are worked out from the time, not animated.
struct FlightView: View {
    let flight: Flight, since: Date, key: CGRect, box: CGRect?, floor: CGFloat
    /// A fixed moment, for pictures only.
    var at: CGFloat?
    private static let plate: UIImage? = Bundle.main.url(forResource: "iron_pl12", withExtension: "webp").flatMap { try? Data(contentsOf: $0) }.flatMap { UIImage(data: $0) }
    private struct Pose { var at, x, y, w, h, turn: CGFloat }

    private func pose(_ list: [Pose], _ u: CGFloat) -> Pose {
        guard let i = list.firstIndex(where: { $0.at >= u }) else { return list[list.count - 1] }
        guard i > 0 else { return list[0] }
        let a = list[i - 1], b = list[i], k = smooth((u - a.at) / max(0.001, b.at - a.at))
        func mix(_ p: CGFloat, _ q: CGFloat) -> CGFloat { p + (q - p) * k }
        return Pose(at: u, x: mix(a.x, b.x), y: mix(a.y, b.y), w: mix(a.w, b.w), h: mix(a.h, b.h), turn: mix(a.turn, b.turn))
    }

    var body: some View {
        TimelineView(.animation) { line in
            let t = at ?? CGFloat(line.date.timeIntervalSince(since))
            Canvas { g, _ in
                if flight == .drop { drop(g, t / 0.98) } else { stamp(g, t) }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func drop(_ g: GraphicsContext, _ u: CGFloat) {
        let cx = key.midX, cy = key.midY, y0 = floor - 26, w = key.width, h = key.height
        let p = pose([Pose(at: 0, x: cx, y: y0 + 40, w: w * 1.1, h: 16, turn: 0), Pose(at: 0.2, x: cx, y: y0, w: 64, h: 58, turn: 0),
                      Pose(at: 0.46, x: cx + 54, y: (y0 + cy) / 2, w: 38, h: 92, turn: 14), Pose(at: 0.66, x: cx - 6, y: cy - 56, w: 58, h: 70, turn: -6),
                      Pose(at: 0.82, x: cx, y: cy + 3, w: w * 1.03, h: h * 0.78, turn: 0), Pose(at: 0.92, x: cx, y: cy - 1, w: w * 0.985, h: h * 1.06, turn: 0),
                      Pose(at: 1, x: cx, y: cy, w: w, h: h, turn: 0)], u)
        var d = g
        d.translateBy(x: p.x, y: p.y); d.rotate(by: .degrees(Double(p.turn)))
        let r = CGRect(x: -p.w / 2, y: -p.h / 2, width: p.w, height: p.h)
        d.fill(Path(roundedRect: r, cornerRadius: min(p.w, p.h) / 2),
               with: .linearGradient(Gradient(colors: [Color(hex: 0xC8391F), Color(hex: 0xC64A16)]), startPoint: CGPoint(x: r.minX, y: 0), endPoint: CGPoint(x: r.maxX, y: 0)))
        if u > 0.8 {
            d.opacity = Double(min(1, (u - 0.8) / 0.12))
            d.draw(Text(tr("Let's go")).font(Typo.jakarta(18, .heavy)).foregroundColor(.white), at: .zero)
        }
    }

    private func stamp(_ g: GraphicsContext, _ t: CGFloat) {
        let shut = smooth(t / 0.17)
        if t < 0.17 {
            // The button shrinks to a dot first.
            let w = key.width + (key.height - key.width) * shut
            g.fill(Path(roundedRect: CGRect(x: key.midX - w / 2, y: key.minY, width: w, height: key.height), cornerRadius: 17 + (key.height / 2 - 17) * shut), with: .color(Focus.fill))
            return
        }
        guard let box, let img = Self.plate else { return }
        let u = (t - 0.17) / 0.4, dx = box.midX - key.midX, dy = box.midY - key.midY
        let p = pose([Pose(at: 0, x: key.midX, y: key.midY, w: 50, h: 0, turn: 0), Pose(at: 0.58, x: key.midX + dx * 0.55, y: box.midY - 54, w: 66, h: 0, turn: 200),
                      Pose(at: 1, x: box.midX, y: box.midY, w: 48, h: 0, turn: 360)], u)
        var d = g
        d.translateBy(x: p.x, y: p.y); d.rotate(by: .degrees(Double(p.turn)))
        d.draw(Image(uiImage: img), in: CGRect(x: -p.w / 2, y: -p.w / 2, width: p.w, height: p.w))
    }
}

/// Runs its content only while the rest is on, and switches off the moment it ends (no redraw every second).
/// `ended`: the time ran out while you were looking, not while you were away.
struct RestWatch: ViewModifier {
    let endsAt: Date?
    @Binding var resting: Bool
    let ended: () -> Void
    func body(content: Content) -> some View {
        content.task(id: endsAt) {
            guard let end = endsAt, end > Date() else { resting = false; return }
            resting = true
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
            guard !Task.isCancelled else { return }
            resting = false
            if Date().timeIntervalSince(end) < 1.5 { ended() }
        }
    }
}
