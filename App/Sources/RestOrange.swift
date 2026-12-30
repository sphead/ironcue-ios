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
/// The colour, its height and the wave are handed to the system once, which moves them by itself at the screen's full
/// speed: nothing here is drawn again while you rest, so logging a set or answering can't make it stutter.
struct RestFlood: UIViewRepresentable {
    let endsAt: Date, total: TimeInterval, since: Date
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme

    func makeUIView(context: Context) -> FloodView {
        let v = FloodView()
        v.isUserInteractionEnabled = false; v.isAccessibilityElement = false; v.accessibilityElementsHidden = true
        return v
    }
    func updateUIView(_ v: FloodView, context: Context) { v.show(.init(endsAt: endsAt, total: total, since: since, still: still, dark: scheme == .dark)) }
}

final class FloodView: UIView {
    struct Plan: Equatable { var endsAt: Date, total: TimeInterval, since: Date, still: Bool, dark: Bool }
    static let rise = 0.55
    private static let period: CGFloat = 440, crest: CGFloat = 16
    private let body = CAGradientLayer(), top = CALayer(), fill = CAShapeLayer(), line = CAShapeLayer()
    private var plan: Plan?, drawn = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear; clipsToBounds = true
        body.anchorPoint = CGPoint(x: 0.5, y: 1); body.locations = [0, 0.45, 1]
        top.anchorPoint = .zero
        fill.strokeColor = nil; line.fillColor = nil; line.lineWidth = 3; line.strokeColor = UIColor(Color(hex: 0xFFE2A8)).cgColor
        for l in [body, top] { layer.addSublayer(l) }
        for l in [fill, line] { top.addSublayer(l) }
        // The system drops animations when the app goes to the background: start again from the clock.
        NotificationCenter.default.addObserver(self, selector: #selector(again), name: UIApplication.willEnterForegroundNotification, object: nil)
    }
    required init?(coder: NSCoder) { nil }

    @objc private func again() { if window != nil { start() } }
    override func didMoveToWindow() { super.didMoveToWindow(); again() }
    override func layoutSubviews() { super.layoutSubviews(); if bounds.size != drawn { drawn = bounds.size; shape(); start() } }
    func show(_ p: Plan) { guard p != plan else { return }; let look = p.dark != plan?.dark || p.still != plan?.still; plan = p; if look { shape() }; start() }

    /// How much of the page is orange, `t` seconds after the rise began.
    static func part(_ t: TimeInterval, length: TimeInterval, total: TimeInterval, still: Bool) -> CGFloat {
        let full = min(1, max(0, (length - t) / max(total, 1)))
        return min(CGFloat(full), still ? 1 : smooth(CGFloat(t / rise)))
    }

    private func shape() {
        guard let plan, bounds.width > 0 else { return }
        func c(_ hex: UInt32) -> CGColor { UIColor(Color(hex: hex)).cgColor }
        let colors = plan.dark ? [c(0xC94E27), c(0xA83529), c(0x6D1F2F)] : [c(0xFFA766), c(0xF98A5E), c(0xF2A08D)]
        CATransaction.begin(); CATransaction.setDisableActions(true)
        body.colors = colors; body.bounds = bounds; body.position = CGPoint(x: bounds.midX, y: bounds.maxY)
        fill.fillColor = colors[0]
        // One wave that repeats, wide enough to slide a whole period.
        let edge = CGMutablePath(), width = bounds.width + Self.period + 20
        func y(_ x: CGFloat) -> CGFloat { plan.still ? 0 : sin(x / Self.period * 2 * .pi) * 4 + sin(x / Self.period * 4 * .pi + 1) * 2 }
        edge.move(to: CGPoint(x: -10, y: y(-10)))
        for x in stride(from: CGFloat(0), through: width, by: 10) { edge.addLine(to: CGPoint(x: x, y: y(x))) }
        line.path = edge
        let under = edge.mutableCopy()!
        under.addLine(to: CGPoint(x: width, y: Self.crest)); under.addLine(to: CGPoint(x: -10, y: Self.crest)); under.closeSubpath()
        fill.path = under
        CATransaction.commit()
    }

    private func start() {
        guard let plan, bounds.height > 0 else { return }
        let h = bounds.height, now = Date()
        // Coming back in the middle of a rest: no new rise.
        let from = max(plan.since, now.addingTimeInterval(-Self.rise - 0.05)), length = plan.endsAt.timeIntervalSince(from)
        for l in [body, top, fill, line] { l.removeAllAnimations() }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        body.isHidden = length <= 0; top.isHidden = length <= 0
        CATransaction.commit()
        guard length > 0 else { return }
        let begin = CACurrentMediaTime() - now.timeIntervalSince(from)
        // The curve of the rise in small steps, then straight down to the end.
        let times = (0...16).map { min(Double($0) / 16 * Self.rise, length) } + [length]
        let ups = times.map { (h + 10) * Self.part($0, length: length, total: plan.total, still: plan.still) }
        func move(_ l: CALayer, _ key: String, _ values: [CGFloat]) {
            let a = CAKeyframeAnimation(keyPath: key)
            a.values = values; a.keyTimes = times.map { NSNumber(value: $0 / length) }; a.calculationMode = .linear
            a.duration = length; a.beginTime = l.convertTime(begin, from: nil); a.fillMode = .both; a.isRemovedOnCompletion = false
            l.add(a, forKey: "level")
        }
        // The body starts a little under the wave's lowest point; the crest covers the gap in the same colour.
        move(body, "transform.scale.y", ups.map { max(0, $0 - Self.crest / 2) / h })
        move(top, "transform.translation.y", ups.map { h - $0 })
        guard !plan.still else { return }
        let slide = CABasicAnimation(keyPath: "transform.translation.x")
        slide.fromValue = 0; slide.toValue = -Self.period; slide.duration = 3.4; slide.repeatCount = .infinity; slide.isRemovedOnCompletion = false
        for l in [fill, line] { l.add(slide, forKey: "wave") }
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
        // The pieces are made once and only moved, never drawn again.
        TimelineView(.animation) { line in
            let t = at ?? CGFloat(line.date.timeIntervalSince(since))
            ZStack { if flight == .drop { drop(t / 0.98) } else { stamp(t) } }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func drop(_ u: CGFloat) -> some View {
        let cx = key.midX, cy = key.midY, y0 = floor - 26, w = key.width, h = key.height
        let p = pose([Pose(at: 0, x: cx, y: y0 + 40, w: w * 1.1, h: 16, turn: 0), Pose(at: 0.2, x: cx, y: y0, w: 64, h: 58, turn: 0),
                      Pose(at: 0.46, x: cx + 54, y: (y0 + cy) / 2, w: 38, h: 92, turn: 14), Pose(at: 0.66, x: cx - 6, y: cy - 56, w: 58, h: 70, turn: -6),
                      Pose(at: 0.82, x: cx, y: cy + 3, w: w * 1.03, h: h * 0.78, turn: 0), Pose(at: 0.92, x: cx, y: cy - 1, w: w * 0.985, h: h * 1.06, turn: 0),
                      Pose(at: 1, x: cx, y: cy, w: w, h: h, turn: 0)], u)
        return Capsule().fill(hotGradient).frame(width: p.w, height: p.h)
            .overlay { Text(tr("Let's go")).font(Typo.jakarta(18, .heavy)).foregroundStyle(.white).fixedSize().opacity(Double(min(1, max(0, (u - 0.8) / 0.12)))) }
            .rotationEffect(.degrees(Double(p.turn))).position(x: p.x, y: p.y)
    }

    @ViewBuilder private func stamp(_ t: CGFloat) -> some View {
        if t < 0.17 {
            // The button shrinks to a dot first.
            let shut = smooth(t / 0.17)
            RoundedRectangle(cornerRadius: 17 + (key.height / 2 - 17) * shut).fill(Focus.fill)
                .frame(width: key.width + (key.height - key.width) * shut, height: key.height).position(x: key.midX, y: key.midY)
        } else if let box, let img = Self.plate {
            let u = (t - 0.17) / 0.4, dx = box.midX - key.midX
            let p = pose([Pose(at: 0, x: key.midX, y: key.midY, w: 50, h: 0, turn: 0), Pose(at: 0.58, x: key.midX + dx * 0.55, y: box.midY - 54, w: 66, h: 0, turn: 200),
                          Pose(at: 1, x: box.midX, y: box.midY, w: 48, h: 0, turn: 360)], u)
            Image(uiImage: img).resizable().frame(width: 66, height: 66).scaleEffect(p.w / 66).rotationEffect(.degrees(Double(p.turn))).position(x: p.x, y: p.y)
        }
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
