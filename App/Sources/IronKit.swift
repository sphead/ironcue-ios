import SwiftUI
import UIKit
import RepWiseCore

// The iron pictures (approved Dec 22). Everything is a still drawing or picture; the few that move do it once, for about
// two seconds, then nothing runs. Same drawings on Android (IronKit.kt).

enum IronArt {
    private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 12; return c }()
    /// Read at once: small files, and share pictures can't wait for one to load.
    static func now(_ name: String) -> UIImage? {
        if let i = cache.object(forKey: name as NSString) { return i }
        guard let u = Bundle.main.url(forResource: "iron_" + name, withExtension: "webp"), let d = try? Data(contentsOf: u), let i = UIImage(data: d) else { return nil }
        cache.setObject(i, forKey: name as NSString)
        return i
    }
    static func forge(_ p: IronPiece, _ stage: Int) -> String { p.rawValue + String(format: "%02d", min(max(stage, 0), Forge.stages)) }
    static func still(_ reduceMotion: Bool) -> Bool { reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled }
    static let emberHeat = Gradient(colors: [Color(hex: 0xF79A45), Color(hex: 0xE2452C), Color(hex: 0xAA3847)])
    static let ember = LinearGradient(gradient: emberHeat, startPoint: .top, endPoint: .bottom)
    static let night = RadialGradient(colors: [Color(hex: 0x5A1624), Color(hex: 0x1D090E)], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 240)
    static let steelMetal = Gradient(stops: [.init(color: Color(hex: 0xC9C9D2), location: 0.18), .init(color: Color(hex: 0x777883), location: 0.48), .init(color: Color(hex: 0xBCBCC6), location: 0.56), .init(color: Color(hex: 0x50515B), location: 0.84)])
    static let steel = LinearGradient(gradient: steelMetal, startPoint: .top, endPoint: .bottom)
    /// A number in metal on a canvas (a canvas draws a gradient text in one flat colour unless it's told where it starts and ends).
    static func metal(_ c: GraphicsContext, _ text: String, _ size: CGFloat, _ g: Gradient, at mid: CGPoint) -> GraphicsContext.ResolvedText {
        var r = c.resolve(Text(text).font(.custom("BarlowCondensed-Bold", fixedSize: size)))
        r.shading = .linearGradient(g, startPoint: CGPoint(x: mid.x, y: mid.y - size * 0.6), endPoint: CGPoint(x: mid.x, y: mid.y + size * 0.6))
        return r
    }
}

/// The same "random" numbers every time, so a drawing never changes between two looks.
struct Dice {
    private var x: UInt64
    init(_ seed: UInt64) { x = seed % 2_147_483_646 + 1 }
    init(_ s: String) { self.init(s.unicodeScalars.reduce(UInt64(7)) { ($0 &* 31 &+ UInt64($1.value)) % 2_147_483_646 }) }
    mutating func next() -> Double { x = x * 16_807 % 2_147_483_647; return Double(x) / 2_147_483_647 }
}

struct IronImage: View {
    let name: String
    var body: some View {
        if let i = IronArt.now(name) { Image(uiImage: i).resizable().scaledToFit().accessibilityHidden(true) }
    }
}

private struct SplashUpKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// The splash is still covering the app.
    var splashUp: Bool { get { self[SplashUpKey.self] } set { self[SplashUpKey.self] = newValue } }
}

/// The piece you're forging. It turns into place once; when a workout changed it, the old shape gives way to the new one.
struct ForgeView: View {
    let piece: IronPiece, stage: Int
    /// The starting screen: the iron keeps turning slowly from side to side for as long as the screen is open.
    var keepsMoving = false
    @Environment(\.splashUp) private var splashUp
    @AppStorage("forgeSeen") private var seen = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var turn = 0.0
    @State private var old: Int?
    private var key: String { piece.rawValue + "\(stage)" }

    var body: some View {
        ZStack {
            IronImage(name: IronArt.forge(piece, stage)).opacity(old == nil ? 1 : 0)
            if let old { IronImage(name: IronArt.forge(piece, old)) }
        }
        // The dark pieces need a little more light on a dark page.
        .brightness(scheme == .dark ? 0.07 : 0)
        .rotation3DEffect(.degrees(turn), axis: (x: 0.12, y: 1, z: 0), perspective: 0.5)
        .contentShape(Rectangle())
        .onTapGesture { if !keepsMoving { spin(24) } }
        .onAppear { if !splashUp { begin() } }
        // Under the splash nobody would see it move, so it starts when the splash has gone.
        .onChange(of: splashUp) { _, up in if !up { begin() } }
        .accessibilityElement()
        .accessibilityLabel(stage >= Forge.stages ? tr("Your finished piece") : stage == 0 ? tr("Raw iron, not shaped yet") : tr("Your iron, {0}% shaped", stage * 100 / Forge.stages))
    }

    private func begin() {
        if keepsMoving {
            guard !IronArt.still(reduceMotion) else { return }
            turn = 0
            withAnimation(.easeInOut(duration: 1.3)) { turn = -34 } completion: {
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { turn = 34 }
            }
            return
        }
        let was = seen.hasPrefix(piece.rawValue) ? Int(seen.dropFirst(piece.rawValue.count)) : nil
        seen = key
        guard !IronArt.still(reduceMotion) else { return }
        if let was, was < stage {
            old = was
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { withAnimation(.easeInOut(duration: 0.9)) { old = nil } }
        }
        spin(38)
    }

    private func spin(_ from: Double) {
        guard !IronArt.still(reduceMotion) else { return }
        turn = -from
        withAnimation(.timingCurve(0.15, 0.85, 0.25, 1, duration: 1.7)) { turn = 0 }
    }
}

/// The plate a workout makes: eight muscle parts, a groove per set. `lit` shows one part and dims the rest.
struct PlateView: View {
    let grooves: [Int]
    var big = "", small = ""
    var lit: Int? = nil
    var turns = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle = 0.0

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            ZStack {
                Canvas { c, size in Self.face(&c, size, grooves, lit) }.rotationEffect(.degrees(angle))
                Canvas { c, size in Self.rim(&c, size) }
                Centre(big: big, small: small, side: s)
            }
            .frame(width: s, height: s).position(x: g.size.width / 2, y: g.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear {
            guard turns, !IronArt.still(reduceMotion) else { return }
            angle = -540
            withAnimation(.timingCurve(0.12, 0.8, 0.2, 1, duration: 1.9)) { angle = 0 }
        }
        .accessibilityElement()
        .accessibilityLabel(tr("Workout plate") + (big.isEmpty ? "" : ", \(big) \(small)"))
    }

    struct Centre: View {
        let big: String, small: String, side: CGFloat
        var body: some View {
            VStack(spacing: 0) {
                if !big.isEmpty { Text(big).font(.custom("BarlowCondensed-Bold", fixedSize: side * (big.count > 4 ? 0.135 : 0.175))).lineLimit(1).minimumScaleFactor(0.5) }
                if !small.isEmpty { Text(small).font(.system(size: max(8, side * 0.052), weight: .bold)).lineLimit(1).minimumScaleFactor(0.6) }
            }
            .foregroundStyle(.white).frame(width: side * 0.37)
        }
    }

    static func face(_ c: inout GraphicsContext, _ size: CGSize, _ q: [Int], _ lit: Int?) { PlateDrawing.face(&c, size, q, lit) }
    static func rim(_ c: inout GraphicsContext, _ size: CGSize) { PlateDrawing.rim(&c, size) }
}

/// Training rings: one per week, thicker the more you trained; a week off is thin and grey. The seed gives each person their own shape.
struct RingsView: View {
    let weeks: [Int], seed: String
    var body: some View {
        Canvas { c, size in
            var dice = Dice(seed)
            let ph = (0..<3).map { _ in dice.next() * 6 }, am = [2 + dice.next() * 3, 1.5 + dice.next() * 2, 1 + dice.next()]
            let hue = 0.94 + dice.next() * 0.035
            let k = min(size.width, size.height) / 340, o = CGPoint(x: size.width / 2, y: size.height / 2)
            let widths = weeks.map { w in weeks.count < 4 ? 4 + Double(min(w, 6)) : 1 + Double(min(w, 6)) * 0.62 }
            let gap = weeks.count < 4 ? 3.0 : 1.1
            let total = widths.reduce(0) { $0 + $1 + gap }, fit = min(1.6, 122 / max(total, 1))
            var rad = 36.0
            for (i, w) in widths.enumerated() {
                rad += (w / 2 + gap) * fit
                var p = Path()
                for s in 0...72 {
                    let f = Double(s) / 72 * 2 * .pi
                    let bump = am[0] * sin(2 * f + ph[0]) + am[1] * sin(3 * f + ph[1] + Double(i) * 0.03) + am[2] * sin(5 * f + ph[2])
                    let r = CGFloat(rad + bump * rad / 110) * k
                    let q = CGPoint(x: o.x + r * CGFloat(cos(f)), y: o.y + r * CGFloat(sin(f)))
                    if s == 0 { p.move(to: q) } else { p.addLine(to: q) }
                }
                p.closeSubpath()
                let n = weeks[i]
                c.stroke(p, with: .color(n == 0 ? Color(white: 0.36) : Color(hue: hue, saturation: 0.72 - Double(min(n, 6)) * 0.05, brightness: min(1, 0.58 + Double(min(n, 6)) * 0.075))), lineWidth: max(0.8, CGFloat(w * fit)) * k)
                rad += w / 2 * fit
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement().accessibilityLabel(tr("Training rings: {0} weeks", weeks.count))
    }
}

// MARK: - Numbers

/// A record: the old number breaks and falls, the new one drops in. About two seconds, once.
struct BreakNumber: View {
    let old: String, new: String
    var size: CGFloat = 150
    /// One still moment, for checking the look.
    var at: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?
    @State private var over = false
    private static let end = 2.4

    var body: some View {
        TimelineView(.animation(paused: over || start == nil)) { tl in
            let t = at ?? (over ? Self.end : start.map { tl.date.timeIntervalSince($0) } ?? 0)
            Canvas { c, s in draw(&c, s, t) }
        }
        .frame(height: size * 1.35)
        .onAppear {
            guard !over, at == nil else { return }
            if IronArt.still(reduceMotion) { over = true; return }
            start = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.end) { over = true }
        }
        .accessibilityElement().accessibilityLabel(tr("New record: {0}, before {1}", new, old))
    }

    private func draw(_ c: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        let mid = CGPoint(x: s.width / 2, y: s.height / 2)
        let hot = IronArt.metal(c, new, size, IronArt.emberHeat, at: mid), cold = IronArt.metal(c, old, size, IronArt.steelMetal, at: mid)
        let drop = min(1, max(0, (t - 1.2) / 0.5))
        if drop > 0 {
            var d = c
            let fall = 1 - drop * drop, after = max(0, t - 1.7), bounce = exp(-after * 9) * abs(sin(after * 14)) * 14
            d.translateBy(x: 0, y: -CGFloat(fall) * s.height * 0.95 - CGFloat(bounce))
            d.draw(hot, at: mid)
        }
        guard t < 2.2 else { return }
        let q = t - 0.75
        if q < 0 {
            var d = c
            if t > 0.55 { d.translateBy(x: CGFloat(sin(t * 90)) * 4, y: 0) }
            d.draw(cold, at: mid)
            return
        }
        var dice = Dice(77)
        let nx = 7, ny = 4
        for y in 0..<ny { for x in 0..<nx { for half in 0..<2 {
            let a = CGPoint(x: s.width * CGFloat(x) / CGFloat(nx), y: s.height * CGFloat(y) / CGFloat(ny)), w = s.width / CGFloat(nx), h = s.height / CGFloat(ny)
            var p = Path()
            if half == 0 { p.addLines([a, CGPoint(x: a.x + w, y: a.y), CGPoint(x: a.x, y: a.y + h)]) } else { p.addLines([CGPoint(x: a.x + w, y: a.y), CGPoint(x: a.x + w, y: a.y + h), CGPoint(x: a.x, y: a.y + h)]) }
            p.closeSubpath()
            let dx = (dice.next() - 0.5) * 190, spin = (dice.next() - 0.5) * 3.4, late = dice.next() * 0.12, u = max(0, q - late)
            var d = c
            let m = CGPoint(x: a.x + w / 2, y: a.y + h / 2)
            d.translateBy(x: m.x + CGFloat(dx * u), y: m.y + CGFloat(-60 * u + 620 * u * u))
            d.rotate(by: .radians(spin * u))
            d.translateBy(x: -m.x, y: -m.y)
            d.clip(to: p)
            d.draw(cold, at: mid)
        } } }
    }
}

/// A goal's number in steel, with more cracks the closer you are.
struct CrackedNumber: View {
    let text: String, cracks: Int
    var size: CGFloat = 170
    /// The colour behind it (the cracks show it).
    var behind: Color = Brand.card
    var body: some View {
        Canvas { c, s in
            let mid = CGPoint(x: s.width / 2, y: s.height / 2)
            c.draw(IronArt.metal(c, text, size, IronArt.steelMetal, at: mid), at: mid)
            var dice = Dice(77)
            let span = min(s.width, size * 0.5 * CGFloat(max(text.count, 2))), left = (s.width - span) / 2
            for _ in 0..<max(0, min(cracks, 24)) {
                var x = left + CGFloat(dice.next()) * span
                let top = dice.next() < 0.5, dir: CGFloat = top ? 1 : -1
                var y = top ? s.height * 0.04 : s.height * 0.96
                var p = Path(); p.move(to: CGPoint(x: x, y: y))
                for _ in 0..<5 {
                    x += CGFloat(dice.next() - 0.5) * size * 0.3; y += dir * size * CGFloat(0.09 + dice.next() * 0.12)
                    p.addLine(to: CGPoint(x: x, y: y))
                    if dice.next() > 0.5 { p.addLine(to: CGPoint(x: x + CGFloat(dice.next() - 0.5) * size * 0.35, y: y + dir * CGFloat(dice.next()) * size * 0.15)); p.move(to: CGPoint(x: x, y: y)) }
                }
                c.stroke(p, with: .color(behind), style: StrokeStyle(lineWidth: size * CGFloat(0.012 + dice.next() * 0.014), lineJoin: .round))
            }
        }
        .frame(height: size * 1.12)
        .accessibilityElement().accessibilityLabel(text)
    }
}

/// Your next level number, filling with hot metal.
struct LevelPour: View {
    let level: Int, part: Double
    var size: CGFloat = 200
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0
    var body: some View {
        let t = Text("\(level)").font(.custom("BarlowCondensed-Bold", fixedSize: size))
        t.foregroundStyle(Brand.line)
            .overlay {
                t.foregroundStyle(IronArt.ember)
                    .mask(alignment: .bottom) { GeometryReader { g in Rectangle().frame(height: g.size.height * (0.14 + 0.72 * min(max(shown, 0), 1))).frame(maxHeight: .infinity, alignment: .bottom) } }
            }
            .frame(maxWidth: .infinity).frame(height: size * 0.95)
            .onAppear { if IronArt.still(reduceMotion) { shown = part } else { withAnimation(.easeOut(duration: 1.4)) { shown = part } } }
            .accessibilityElement().accessibilityLabel(tr("Level {0}, {1}% there", level, Int((min(max(part, 0), 1) * 100).rounded())))
    }
}

/// Heat from the bottom of the screen: rises with sets, sinks while you rest.
struct HeatFill: View {
    let part: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        GeometryReader { g in
            LinearGradient(stops: [.init(color: Color(hex: 0xE0662B).opacity(0), location: 0), .init(color: Color(hex: 0xD9552C).opacity(0.94), location: 0.3), .init(color: Color(hex: 0xB92D3A), location: 0.55), .init(color: Color(hex: 0x8C1F30), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: g.size.height * CGFloat(min(max(part, 0), 1)))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .animation(reduceMotion ? nil : .easeOut(duration: 1), value: part)
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: - Workout and progress

/// Today's workout as one bar: longer parts take more minutes.
struct WorkoutStrip: View {
    let minutes: [Int]
    @Binding var selected: Int
    let names: [String]
    var body: some View {
        GeometryReader { g in
            let gap: CGFloat = 4, weights = minutes.enumerated().map { CGFloat(max($0.element, 1)) * ($0.offset == selected ? 1.25 : 1) }
            let unit = (g.size.width - gap * CGFloat(max(0, minutes.count - 1))) / max(weights.reduce(0, +), 1)
            HStack(spacing: gap) {
                ForEach(Array(minutes.enumerated()), id: \.offset) { i, m in
                    let on = i == selected
                    Button { withAnimation(.easeOut(duration: 0.25)) { selected = i } } label: {
                        Text("\(m)").font(Typo.jakarta(14, .heavy)).foregroundStyle(on ? .white : Brand.blueInk).lineLimit(1).minimumScaleFactor(0.5)
                            .frame(width: max(2, unit * weights[i]), height: g.size.height)
                            .background(on ? Brand.blue : Brand.blueBorder.opacity(0.75), in: RoundedRectangle(cornerRadius: min(12, unit * weights[i] / 3)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel((i < names.count ? names[i] + ", " : "") + tr("{0} min", m)).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .frame(height: 104)
    }
}

/// A lift a month ago and today, on the way to a goal.
struct RaceLane: View {
    let name: String, then: Double, now: Double, goal: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1); Spacer(); Text(tr("Goal {0}", Units.w(goal))).font(Typo.small).foregroundStyle(Brand.muted) }
            GeometryReader { g in
                let r: CGFloat = 21, w = g.size.width - 2 * r
                let b = r + w * LiftRace.at(now, from: then, goal: goal), raw = r + w * LiftRace.at(then, from: then, goal: goal)
                // Side by side when they'd cover each other; the bar between them stays true.
                let a = abs(b - raw) < 2 * r + 2 ? (now >= then ? max(r, b - 2 * r - 2) : min(g.size.width - r, b + 2 * r + 2)) : raw
                Capsule().fill(Brand.line).frame(height: 6).position(x: g.size.width / 2, y: 22)
                Capsule().fill(Brand.blue).frame(width: max(2, abs(b - a)), height: 6).position(x: (a + b) / 2, y: 22)
                dot(then, false).position(x: a, y: 22)
                dot(now, true).position(x: b, y: 22)
            }
            .frame(height: 44)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("{0}: {1} a month ago, {2} today, goal {3}", name, Units.w(then), Units.w(now), Units.w(goal)))
    }
    private func dot(_ kg: Double, _ me: Bool) -> some View {
        Text(Units.num(kg)).font(Typo.jakarta(12, .heavy)).foregroundStyle(me ? .white : Brand.muted).lineLimit(1).minimumScaleFactor(0.6).padding(2)
            .frame(width: 42, height: 42).background(me ? Brand.blue : Brand.card, in: Circle())
            .overlay { if !me { Circle().strokeBorder(Brand.muted, style: StrokeStyle(lineWidth: 2, dash: [4, 4])) } }
    }
}

/// Every workout with this lift is a step up the mountain; the flag is your best.
struct ClimbChart: View {
    let kg: [Double]
    var next: Double? = nil
    var body: some View {
        Canvas { c, s in
            guard let lo = kg.min(), let hi = kg.max(), kg.count > 1 else { return }
            let span = max(hi - lo, hi * 0.05, 0.1), topRoom: CGFloat = 58, right: CGFloat = 46
            func y(_ v: Double) -> CGFloat { topRoom + (s.height - topRoom) * CGFloat(0.12 + 0.62 * (1 - (v - lo) / span)) }
            func x(_ i: Int) -> CGFloat { (s.width - right) * CGFloat(i) / CGFloat(kg.count - 1) }
            var far = Path()
            far.addLines([CGPoint(x: 0, y: s.height), CGPoint(x: 0, y: s.height * 0.62), CGPoint(x: s.width * 0.18, y: s.height * 0.36), CGPoint(x: s.width * 0.31, y: s.height * 0.52), CGPoint(x: s.width * 0.5, y: s.height * 0.24), CGPoint(x: s.width * 0.7, y: s.height * 0.5), CGPoint(x: s.width * 0.84, y: s.height * 0.32), CGPoint(x: s.width, y: s.height * 0.5), CGPoint(x: s.width, y: s.height)])
            c.fill(far, with: .color(Brand.blueBorder.opacity(0.3)))
            var ridge = Path(); ridge.move(to: CGPoint(x: 0, y: y(kg[0])))
            for i in 1..<kg.count {
                // A little dip before each step, so it reads as a ridge and not a chart line.
                let a = CGPoint(x: x(i - 1), y: y(kg[i - 1])), b = CGPoint(x: x(i), y: y(kg[i]))
                ridge.addLine(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 + min(7, (s.width / CGFloat(kg.count)) * 0.3))); ridge.addLine(to: b)
            }
            var land = ridge
            land.addLine(to: CGPoint(x: s.width, y: s.height)); land.addLine(to: CGPoint(x: 0, y: s.height)); land.closeSubpath()
            c.fill(land, with: .color(Brand.blue))
            c.stroke(ridge, with: .color(Color(hex: 0x6D1424)), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            let best = kg.lastIndex(of: hi) ?? kg.count - 1, f = CGPoint(x: x(best), y: y(hi))
            var pole = Path(); pole.move(to: f); pole.addLine(to: CGPoint(x: f.x, y: f.y - 38))
            c.stroke(pole, with: .color(Brand.ink), lineWidth: 3)
            let dir: CGFloat = best < kg.count / 4 ? 1 : -1
            var flag = Path(); flag.addLines([CGPoint(x: f.x, y: f.y - 38), CGPoint(x: f.x + dir * 26, y: f.y - 29), CGPoint(x: f.x, y: f.y - 20)]); flag.closeSubpath()
            c.fill(flag, with: .color(Brand.ink))
            let label = c.resolve(Text(Units.w(hi)).font(Typo.bodyBold).foregroundStyle(Brand.ink)), w = label.measure(in: s).width
            c.draw(label, at: CGPoint(x: min(max(f.x, w / 2), s.width - w / 2), y: f.y - 50))
            if next != nil {
                let e = CGPoint(x: min(s.width - 10, x(kg.count - 1) + 32), y: max(12, y(kg[kg.count - 1]) - 26))
                var d = Path(); d.move(to: CGPoint(x: x(kg.count - 1), y: y(kg[kg.count - 1]))); d.addLine(to: e)
                c.stroke(d, with: .color(Brand.blue), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [3, 7]))
                let ring = Path(ellipseIn: CGRect(x: e.x - 7, y: e.y - 7, width: 14, height: 14))
                c.fill(ring, with: .color(Brand.card)); c.stroke(ring, with: .color(Brand.blue), lineWidth: 3)
            }
        }
        .frame(height: 200)
        .accessibilityElement().accessibilityLabel(tr("{0} workouts, from {1} to {2}", kg.count, Units.w(kg.first ?? 0), Units.w(kg.max() ?? 0)))
    }
}

/// Each workout is a building: taller for more weight, a lit window for every set. Newest on the right.
struct Skyline: View {
    struct House: Identifiable { let id: Int64, day: String, kg: Double, sets: Int }
    let houses: [House]
    var body: some View {
        Canvas { c, s in
            c.fill(Path(ellipseIn: CGRect(x: s.width * 0.66, y: 18, width: 30, height: 30)), with: .color(Color(hex: 0xF6E3C6)))
            let ground = s.height - 20, shown = Array(houses.suffix(9)), n = max(shown.count, 1)
            let top = max(shown.map(\.kg).max() ?? 1, 1), slot = min(52, (s.width - 20) / CGFloat(n)), start = (s.width - slot * CGFloat(n)) / 2
            for x in stride(from: CGFloat(6), to: s.width - 6, by: 11) { c.fill(Path(CGRect(x: x, y: ground - 8, width: 8, height: 8)), with: .color(Color(hex: 0x2A1626))) }
            if shown.isEmpty {
                c.stroke(Path(CGRect(x: s.width / 2 - 25, y: ground - 120, width: 50, height: 120)), with: .color(Color(hex: 0xFFCB6B)), style: StrokeStyle(lineWidth: 2.5, dash: [6, 6]))
            }
            for (i, h) in shown.enumerated() {
                let w = slot - 7, tall = max(34, (s.height - 74) * CGFloat(h.kg > 0 ? h.kg / top : 0.25)), x = start + slot * CGFloat(i) + 3.5
                c.fill(Path(CGRect(x: x, y: ground - tall, width: w, height: tall)), with: .color(Color(hex: 0x140B17)))
                let cols = max(2, Int((w - 6) / 10)), rows = max(1, Int((tall - 16) / 13)), lit = min(h.sets, cols * rows)
                let step = (w - 8) / CGFloat(cols)
                for k in 0..<lit { c.fill(Path(CGRect(x: x + 4 + CGFloat(k % cols) * step + (step - 6) / 2, y: ground - tall + 8 + CGFloat(k / cols) * 13, width: 6, height: 8)), with: .color(Color(hex: 0xFFCB6B))) }
                c.draw(Text(h.day).font(Typo.jakarta(12, .bold)).foregroundStyle(.white), at: CGPoint(x: x + w / 2, y: ground - tall - 10))
            }
            c.fill(Path(CGRect(x: 0, y: ground, width: s.width, height: 20)), with: .color(Color(hex: 0x0D070F)))
        }
        .frame(height: 230)
        .background(LinearGradient(stops: [.init(color: Color(hex: 0x1C1230), location: 0), .init(color: Color(hex: 0x5B1F3C), location: 0.62), .init(color: Color(hex: 0xB8434F), location: 1)], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .accessibilityElement().accessibilityLabel(houses.isEmpty ? tr("An empty city, waiting for your first workout") : tr("{0} workouts as buildings", min(houses.count, 9)))
    }
}

/// Records as banners hanging from the roof.
struct RecordBanners: View {
    struct Banner: Identifiable { let id: Int64, name: String, value: String, unit: String, day: String }
    let banners: [Banner]
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(Color(hex: scheme == .dark ? 0x6A6C78 : 0x3B3C45)).frame(height: 10).padding(.horizontal, -18)
            HStack(alignment: .top, spacing: 10) {
                ForEach(Array(banners.prefix(3).enumerated()), id: \.element.id) { i, b in
                    VStack(spacing: 2) {
                        Text(b.name).font(Typo.jakarta(12.5, .bold)).multilineTextAlignment(.center).lineLimit(3).frame(minHeight: 48)
                        Text(b.value).font(Typo.number(58)).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 10)
                        Text(b.unit).font(Typo.jakarta(13, .bold))
                        Text(b.day).font(Typo.jakarta(12.5, .bold)).padding(.top, 14)
                    }
                    .foregroundStyle(.white).padding(.horizontal, 6).padding(.top, 14).padding(.bottom, 52).frame(maxWidth: .infinity)
                    .background(i == 1 ? LinearGradient(colors: [Color(hex: scheme == .dark ? 0x565864 : 0x2B2C33), Color(hex: scheme == .dark ? 0x3A3B44 : 0x17181C)], startPoint: .top, endPoint: .bottom) : LinearGradient(colors: [Color(hex: 0xAA3847), Color(hex: 0x8C2435)], startPoint: .top, endPoint: .bottom))
                    .clipShape(Tail())
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
    private struct Tail: Shape {
        func path(in r: CGRect) -> Path { var p = Path(); p.addLines([.zero, CGPoint(x: r.maxX, y: 0), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.midX, y: r.maxY - 34), CGPoint(x: 0, y: r.maxY)]); p.closeSubpath(); return p }
    }
}

/// A program as a ticket: your week, how many days, and the piece it makes.
struct TicketCard: View {
    let title: String, sub: String
    /// Seven days, Monday first: a letter on training days.
    let week: [String?]
    let piece: IronPiece?
    var on = false
    var body: some View {
        let ink: Color = on ? .white : Brand.ink, days = week.compactMap { $0 }.count
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Typo.jakarta(19, .heavy)).foregroundStyle(ink).multilineTextAlignment(.leading)
                Text(sub).font(Typo.small).foregroundStyle(on ? .white : Brand.muted).multilineTextAlignment(.leading)
                HStack(spacing: 4) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, d in
                        Text(d ?? "·").font(Typo.jakarta(12, .heavy)).lineLimit(1).foregroundStyle(d == nil ? (on ? .white : Brand.muted) : Color(hex: on ? 0x8A2636 : 0x8A2636))
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(d == nil ? (on ? Color.white.opacity(0.2) : Brand.line.opacity(0.6)) : (on ? .white : Color(hex: 0xF7E3E7)), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(.top, 8).accessibilityHidden(true)
            }
            .padding(15)
            VStack(spacing: 0) {
                if let piece { IronImage(name: IronArt.forge(piece, Forge.stages)).frame(width: 56, height: 56) }
                Text("\(days)").font(Typo.number(32)).foregroundStyle(ink)
                Text(days == 1 ? tr("day") : tr("days")).font(Typo.jakarta(12, .bold)).foregroundStyle(ink)
            }
            .frame(width: 88).frame(maxHeight: .infinity)
            .overlay(alignment: .leading) { Line2().stroke(on ? Color.white.opacity(0.6) : Brand.line, style: StrokeStyle(lineWidth: 2, dash: [5, 5])).frame(width: 2) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(on ? Brand.blue : Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay { if !on { RoundedRectangle(cornerRadius: 18).stroke(Brand.line) } }
        .accessibilityElement(children: .combine)
    }
    private struct Line2: Shape { func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: 1, y: 6)); p.addLine(to: CGPoint(x: 1, y: r.maxY - 6)); return p } }
}

/// Things on a shelf.
struct ShelfRow<C: View>: View {
    @ViewBuilder let content: () -> C
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 6, content: content).frame(maxWidth: .infinity)
            RoundedRectangle(cornerRadius: 3).fill(Color(light: 0xC9C9D1, dark: 0x44454F)).frame(height: 9)
        }
    }
}

// MARK: - Together

/// The crew's plate this week: one part each. A part is rough and small until its owner has done their week.
struct CrewPlateView: View {
    let parts: [Double]
    var body: some View {
        Canvas { c, s in
            let n = max(1, min(parts.count, 8)), R = min(s.width, s.height) / 2 * 0.97, o = CGPoint(x: s.width / 2, y: s.height / 2)
            for i in 0..<n {
                let v = min(max(parts[i], 0), 1), rough = 1 - v
                var dice = Dice(UInt64(91 + i * 37))
                let pad = n == 1 ? 0 : 0.045 + 0.06 * rough, a0 = -Double.pi / 2 + Double(i) * 2 * .pi / Double(n) + pad, a1 = -Double.pi / 2 + Double(i + 1) * 2 * .pi / Double(n) - pad
                func shape(_ inner: CGFloat, _ outer: CGFloat, _ bump: Double) -> Path {
                    var p = Path(); let steps = 26
                    for k in 0...steps { let a = a0 + (a1 - a0) * Double(k) / Double(steps), r = outer * CGFloat(1 - bump * dice.next()); let q = CGPoint(x: o.x + r * CGFloat(cos(a)), y: o.y + r * CGFloat(sin(a))); if k == 0 { p.move(to: q) } else { p.addLine(to: q) } }
                    for k in (0...steps).reversed() { let a = a0 + (a1 - a0) * Double(k) / Double(steps), r = inner * CGFloat(1 + bump * 0.6 * dice.next()); p.addLine(to: CGPoint(x: o.x + r * CGFloat(cos(a)), y: o.y + r * CGFloat(sin(a)))) }
                    p.closeSubpath(); return p
                }
                func mix(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Color { Color(red: a.0 + (b.0 - a.0) * v, green: a.1 + (b.1 - a.1) * v, blue: a.2 + (b.2 - a.2) * v) }
                let hi = mix((0.42, 0.38, 0.40), (0.91, 0.36, 0.45)), lo = mix((0.12, 0.10, 0.11), (0.45, 0.08, 0.15))
                let grad = GraphicsContext.Shading.linearGradient(Gradient(colors: [hi, lo]), startPoint: CGPoint(x: o.x - R * 0.6, y: o.y - R), endPoint: CGPoint(x: o.x + R * 0.6, y: o.y + R))
                let outer = R * CGFloat(0.76 + 0.24 * v)
                c.fill(shape(R * 0.24, outer, 0.17 * rough), with: grad)
                if v >= 1 {
                    c.fill(shape(R * 0.80, R * 0.99, 0), with: .linearGradient(Gradient(colors: [Color(hex: 0xFF8B9B), Color(hex: 0x8C1F33), Color(hex: 0xC63A50)]), startPoint: CGPoint(x: o.x - R, y: o.y - R), endPoint: CGPoint(x: o.x + R, y: o.y + R)))
                    c.stroke(shape(R * 0.27, R * 0.34, 0), with: .color(Color(hex: 0x5C0F1D)), lineWidth: 2)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement().accessibilityLabel(tr("Crew plate: {0} of {1} parts finished", parts.filter { $0 >= 1 }.count, parts.count))
    }
}

/// Two halves of a plate: yours, and the one a friend brings.
struct HalvesView: View {
    var joined = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            IronImage(name: "hl").offset(x: joined ? 14 : -10).opacity(joined ? 0 : 1)
            IronImage(name: "hr").offset(x: joined ? -14 : 10).opacity(joined ? 0 : 1)
            IronImage(name: "h1").opacity(joined ? 1 : 0)
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.6), value: joined)
        .accessibilityElement().accessibilityLabel(joined ? tr("Two halves of a plate, joined") : tr("Your half of a plate, waiting for a friend's"))
    }
}

/// Training together: each set puts a plate on your side; the bar leans to whoever is ahead.
struct TiltBar: View {
    let left: Int, right: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let lean = Double(min(max(right - left, -4), 4)) * 2.6
        ZStack {
            Capsule().fill(LinearGradient(colors: [Color(hex: 0xE9E9EE), Color(hex: 0x8B8C96), Color(hex: 0x5C5D67)], startPoint: .top, endPoint: .bottom)).frame(height: 10).padding(.horizontal, 10)
            HStack { side(left, Color(hex: 0x7C4DBC)).environment(\.layoutDirection, .rightToLeft); Spacer(minLength: 30); side(right, Color(hex: 0xC43A50)) }.padding(.horizontal, 24)
        }
        .frame(height: 150).rotationEffect(.degrees(lean))
        .animation(reduceMotion ? nil : .spring(duration: 0.7), value: lean)
        .accessibilityElement().accessibilityLabel(tr("{0} sets on their side, {1} on yours", left, right))
    }
    private func side(_ n: Int, _ color: Color) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<min(n, 6), id: \.self) { i in
                RoundedRectangle(cornerRadius: 6).fill(LinearGradient(colors: [color.opacity(0.65), color, color.opacity(0.6)], startPoint: .leading, endPoint: .trailing)).background(Color.black, in: RoundedRectangle(cornerRadius: 6))
                    .frame(width: 15, height: 124 - CGFloat(i) * 13).transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }
}

/// Plates stacked by workouts done.
struct PlateStack: View {
    let count: Int, most: Int, mine: Bool
    var body: some View {
        let n = min(count, 24), h = min(13, 190 / CGFloat(max(min(most, 24), 1)) - 3)
        VStack(spacing: 3) {
            Text("\(count)").font(Typo.number(30)).foregroundStyle(Brand.ink)
            ForEach(0..<n, id: \.self) { _ in
                Capsule().fill(LinearGradient(colors: mine ? [Color(hex: 0x6D1424), Color(hex: 0xD2465A), Color(hex: 0x5A101D)] : [Color(hex: 0x4D4E58), Color(hex: 0xB9BAC4), Color(hex: 0x43444D)], startPoint: .leading, endPoint: .trailing)).frame(height: max(3, h))
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// A duel: the plate sits closer to whoever is behind, because the leader pushes it there. `part`: your share, 0 to 1.
struct DuelLane: View {
    let part: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.5
    var body: some View {
        GeometryReader { g in
            let x = 40 + (g.size.width - 80) * CGFloat(min(max(shown, 0.06), 0.94))
            HStack(spacing: 0) { Color(hex: 0xAA3847).frame(width: x); Color(hex: 0x7C4DBC) }.frame(height: 8).clipShape(Capsule()).position(x: g.size.width / 2, y: 40)
            PlateView(grooves: [3, 2, 4, 1, 3, 2, 4, 2]).frame(width: 80, height: 80).position(x: x, y: 40)
        }
        .frame(height: 80)
        .onAppear { if IronArt.still(reduceMotion) { shown = part } else { withAnimation(.spring(duration: 0.9).delay(0.15)) { shown = part } } }
        .onChange(of: part) { _, p in withAnimation(reduceMotion ? nil : .spring(duration: 0.9)) { shown = p } }
        .accessibilityHidden(true)
    }
}

/// Two people side by side: longer is more.
struct MirrorRow: View {
    let title: String, a: Double, b: Double, textA: String, textB: String
    var body: some View {
        let top = max(a, b, 0.0001)
        VStack(spacing: 5) {
            Text(title).font(Typo.small.weight(.bold)).foregroundStyle(Brand.muted)
            GeometryReader { g in
                let half = (g.size.width - 3) / 2
                HStack(spacing: 3) {
                    bar(textA, .leading, Brand.blue, half * CGFloat(a / top)).frame(width: half, alignment: .trailing)
                    bar(textB, .trailing, Color(hex: 0x6A3DB0), half * CGFloat(b / top)).frame(width: half, alignment: .leading)
                }
            }
            .frame(height: 32)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(title): \(tr("You")) \(textA), \(textB)")
    }
    private func bar(_ t: String, _ align: Alignment, _ color: Color, _ w: CGFloat) -> some View {
        Text(t).font(Typo.number(18)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 9)
            .frame(width: max(w, 52), height: 32, alignment: align).background(color, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// A jar with a ball for each step done.
struct JarView: View {
    let filled: Int, total: Int
    var body: some View {
        Canvas { c, s in
            let k = min(s.width / 300, s.height / 300), ox = (s.width - 300 * k) / 2
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * k, y: y * k) }
            var jar = Path()
            jar.move(to: p(70, 52)); jar.addLine(to: p(70, 74)); jar.addQuadCurve(to: p(44, 118), control: p(44, 88)); jar.addLine(to: p(44, 262)); jar.addQuadCurve(to: p(70, 288), control: p(44, 288))
            jar.addLine(to: p(230, 288)); jar.addQuadCurve(to: p(256, 262), control: p(256, 288)); jar.addLine(to: p(256, 118)); jar.addQuadCurve(to: p(230, 74), control: p(256, 88)); jar.addLine(to: p(230, 52)); jar.closeSubpath()
            c.fill(jar, with: .color(Color(light: 0xF4F6FA, dark: 0x25262D))); c.stroke(jar, with: .color(Color(hex: 0xA9AAB5)), lineWidth: 4 * k)
            // The balls get smaller when there are more to fit.
            let n = max(1, min(total, 40)), cols = n <= 12 ? 4 : n <= 24 ? 6 : 8, rows = Int((Double(n) / Double(cols)).rounded(.up))
            let d = min(CGFloat(196) / CGFloat(cols), CGFloat(190) / CGFloat(rows)), colors = [0xAA3847, 0xC9596A, 0x8C2435]
            for i in 0..<min(max(filled, 0), n) {
                let row = i / cols, o = p(52 + d * (CGFloat(i % cols) + 0.5) + (196 - d * CGFloat(cols)) / 2, 282 - d * (CGFloat(row) + 0.5))
                let r = d / 2 * 0.96 * k
                c.fill(Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: 2 * r, height: 2 * r)), with: .color(Color(hex: UInt32(colors[(i * 7) % 3]))))
                c.fill(Path(ellipseIn: CGRect(x: o.x - r * 0.55, y: o.y - r * 0.6, width: r * 0.5, height: r * 0.5)), with: .color(.white.opacity(0.45)))
            }
            c.fill(Path(roundedRect: CGRect(x: ox + 60 * k, y: 26 * k, width: 180 * k, height: 28 * k), cornerRadius: 8 * k), with: .color(Color(light: 0x3B3C45, dark: 0x5A5B66)))
        }
        .frame(height: 250)
        .accessibilityElement().accessibilityLabel(tr("{0} of {1} balls in the jar", filled, total))
    }
}

// MARK: - Posts

/// Sets per muscle as one bar with names under it.
struct MuscleStrip: View {
    let muscles: [(name: String, sets: Int)]
    private static let shades = [0x8C2435, 0xAA3847, 0xC05A68, 0xD58793, 0xE6B3BB, 0xCB9AA2]
    var body: some View {
        let m = Array(muscles.filter { $0.sets > 0 }.prefix(5)), total = CGFloat(max(m.reduce(0) { $0 + $1.sets }, 1))
        GeometryReader { g in
            let w = g.size.width - 3 * CGFloat(max(0, m.count - 1))
            HStack(alignment: .top, spacing: 3) {
                ForEach(Array(m.enumerated()), id: \.offset) { i, x in
                    VStack(alignment: .leading, spacing: 4) {
                        RoundedRectangle(cornerRadius: 5).fill(Color(hex: UInt32(Self.shades[i]))).frame(height: 16)
                        Text(x.name).font(Typo.jakarta(12, .semibold)).foregroundStyle(Brand.muted).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(width: max(1, w * CGFloat(x.sets) / total), alignment: .leading)
                }
            }
        }
        .frame(height: m.isEmpty ? 0 : 38)
        .accessibilityElement().accessibilityLabel(m.map { "\($0.name) \($0.sets)" }.joined(separator: ", "))
    }
}

enum StampWord: String, CaseIterable, Identifiable {
    case huge, beast, clean, respect, nice, strong
    var id: String { rawValue }
    var word: String {
        switch self {
        case .huge: return tr("HUGE"); case .beast: return tr("BEAST"); case .clean: return tr("CLEAN")
        case .respect: return tr("RESPECT"); case .nice: return tr("NICE LIFT"); case .strong: return tr("SO STRONG")
        }
    }
    var color: Color {
        switch self {
        case .huge, .clean: return Color(light: 0xAA3847, dark: 0xF0637A)
        case .beast, .nice: return Color(light: 0x17181C, dark: 0xF5F5F7)
        case .respect, .strong: return Color(light: 0x6A3DB0, dark: 0xB794F0)
        }
    }
    var tilt: Double { [-5, 3, -2, 4, 2, -3][Self.allCases.firstIndex(of: self)!] }
}

struct StampView: View {
    let stamp: StampWord, count: Int
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(stamp.word).font(Typo.number(36))
            if count > 1 { Text("×\(count)").font(Typo.number(20)) }
        }
        .foregroundStyle(stamp.color).padding(.horizontal, 12).padding(.vertical, 3)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(stamp.color, lineWidth: 4))
        .rotationEffect(.degrees(stamp.tilt))
        .accessibilityElement().accessibilityLabel("\(stamp.word), \(count)")
    }
}
