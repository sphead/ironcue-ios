import SwiftUI
import UIKit
import RepWiseCore

// The approved look (Dec 21) for the parts every page uses. Same as Android's RedMaterial.kt and BodyThumb.kt.

extension Brand {
    static let quiet = Color(light: 0xE9E6EC, dark: 0x26272E)
    static let edge = Color(light: 0xCFCBD4, dark: 0x3A3B44)
    static let chip = Color(light: 0xFFFFFF, dark: 0x1E1F25)
    static let track = Color(light: 0xDEDBE2, dark: 0x2B2C33)
    /// Hot metal: only for wins (a new record, best ever, a finished workout or program, today's number). Fills, with hotOn text.
    static let hot = Color(hex: 0xFF9F45)
    static let hotOn = Color(hex: 0x3A1A00)
    /// Hot metal as text or a thin line, readable on both themes.
    static let hotInk = Color(light: 0xA04000, dark: 0xFF9F45)
}

// MARK: - Buttons

/// Full-width main and second buttons.
struct BigButton: View {
    let title: String
    var enabled = true
    var quiet = false
    let action: () -> Void
    init(_ title: String, enabled: Bool = true, quiet: Bool = false, action: @escaping () -> Void) { self.title = title; self.enabled = enabled; self.quiet = quiet; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(title).font(Typo.jakarta(16, .heavy)).multilineTextAlignment(.center).minimumScaleFactor(0.8)
                .foregroundStyle(quiet ? Brand.ink : enabled ? Color.white : Brand.muted)
                .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 54)
                .background(quiet || !enabled ? Brand.quiet : Brand.blue, in: RoundedRectangle(cornerRadius: 17))
        }
        .buttonStyle(SquishStyle()).disabled(!enabled)
    }
}

/// Only an outline: "Not now", "Cancel", "Leave".
struct LineButton: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(title).font(Typo.jakarta(16, .heavy)).foregroundStyle(Brand.ink).multilineTextAlignment(.center)
                .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 54)
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(Brand.edge)).contentShape(Rectangle())
        }
        .buttonStyle(SquishStyle())
    }
}

/// A small red button at the end of a row or a title (Save, Add, Accept).
struct SmallButton: View {
    let title: String
    var enabled = true
    var quiet = false
    let action: () -> Void
    init(_ title: String, enabled: Bool = true, quiet: Bool = false, action: @escaping () -> Void) { self.title = title; self.enabled = enabled; self.quiet = quiet; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(title).font(Typo.bodyBold).lineLimit(1).foregroundStyle(quiet ? Brand.ink : enabled ? Color.white : Brand.muted)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(quiet || !enabled ? Brand.quiet : Brand.blue, in: RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(SquishStyle()).disabled(!enabled)
    }
}

// MARK: - Words

struct Caption: View {
    let text: String
    var color: Color = Brand.muted
    init(_ text: String, _ color: Color = Brand.muted) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased()).font(Typo.caps).kerning(0.7).foregroundStyle(color).padding(.top, 4)
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

struct Small: View {
    let text: String
    var color: Color = Brand.muted
    var center = false
    init(_ text: String, _ color: Color = Brand.muted, center: Bool = false) { self.text = text; self.color = color; self.center = center }
    var body: some View {
        Text(text).font(Typo.small).foregroundStyle(color).multilineTextAlignment(center ? .center : .leading)
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: center ? .infinity : nil)
    }
}

// MARK: - Chips, meters, rings

/// Puts views next to each other and starts a new line when they don't fit.
struct Flow: Layout {
    var spacing: CGFloat = 8
    private func lines(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, at: [CGPoint]) {
        var at: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + s.width > width + 0.5 { x = 0; y += line + spacing; line = 0 }
            at.append(CGPoint(x: x, y: y)); x += s.width + spacing; line = max(line, s.height); widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + line), at)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { lines(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let p = lines(max(proposal.width ?? 0, bounds.width), subviews).at   // the width it was measured with, or the lines move
        for (i, v) in subviews.enumerated() { v.place(at: CGPoint(x: bounds.minX + p[i].x, y: bounds.minY + p[i].y), proposal: ProposedViewSize(width: bounds.width, height: nil)) }
    }
}

/// A round choice: red when chosen.
struct Chip: View {
    let label: String, selected: Bool
    let action: () -> Void
    init(_ label: String, _ selected: Bool, action: @escaping () -> Void) { self.label = label; self.selected = selected; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(label).font(Typo.jakarta(14, .semibold)).lineLimit(1).foregroundStyle(selected ? Color.white : Brand.ink)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(selected ? Brand.blue : Brand.chip, in: Capsule()).overlay(Capsule().stroke(selected ? Brand.blue : Brand.line))
        }
        .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct Chips<T: Hashable>: View {
    let options: [(T, String)]
    let selected: (T) -> Bool
    let onSelect: (T) -> Void
    var body: some View { Flow { ForEach(options, id: \.0) { v, l in Chip(l, selected(v)) { onSelect(v) } } }.frame(maxWidth: .infinity, alignment: .leading) }
}

/// Chips in one row that scrolls sideways.
struct ChipRow<T: Hashable>: View {
    let options: [(T, String)]
    let selected: T?
    let onSelect: (T) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(options, id: \.0) { v, l in Chip(l, v == selected) { onSelect(v) } } }.padding(.horizontal, 18) }.padding(.horizontal, -18)
    }
}

struct Meter: View {
    let part: Double
    var color: Color = Brand.blue
    var height: CGFloat = 8
    /// Fills up once when it appears; nil = already full (Reduce Motion, share pictures).
    @State private var shown: Double?
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        GeometryReader { g in
            Capsule().fill(Brand.track)
            Capsule().fill(color).frame(width: g.size.width * CGFloat(min(1, max(0, shown ?? part))))
        }
        .frame(height: height).accessibilityHidden(true)
        .onAppear {
            guard !still, shown == nil else { return }
            shown = 0
            DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.5)) { shown = part } }
        }
        .onChange(of: part) { _, p in if shown != nil { withAnimation(.easeOut(duration: 0.4)) { shown = p } } }
    }
}

/// One piece per set: green = done, red = the one you're on.
struct SetPieces: View {
    let done: Int, total: Int
    var body: some View {
        HStack(spacing: 5) { ForEach(0..<min(max(total, 1), 20), id: \.self) { i in Capsule().fill(i < done ? Brand.up : i == done ? Brand.blue : Brand.track).frame(height: 8) } }.accessibilityHidden(true)
    }
}

struct Ring<C: View>: View {
    let part: Double
    let size: CGFloat
    var color: Color = Brand.blue
    var width: CGFloat = 10
    @ViewBuilder let content: () -> C
    var body: some View {
        ZStack {
            Circle().inset(by: width / 2).stroke(Brand.track, lineWidth: width)
            Circle().inset(by: width / 2).trim(from: 0, to: CGFloat(min(1, max(0, part)))).stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
            content()
        }
        .frame(width: size, height: size)
    }
}

/// A ring with an icon: backup, health, delete account.
struct RingIcon: View {
    let icon: String
    var color: Color = Brand.link
    var size: CGFloat = 128
    var body: some View {
        Ring(part: 1, size: size, color: color) { Image(systemName: icon).font(.system(size: size * 0.28, weight: .semibold)).foregroundStyle(color) }
            .frame(maxWidth: .infinity).padding(.vertical, 6).accessibilityHidden(true)
    }
}

struct Tick: View {
    let on: Bool
    var body: some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 26)).foregroundStyle(on ? Brand.blue : Brand.muted.opacity(0.6)).accessibilityHidden(true)
    }
}

// MARK: - Rows

/// Rows in one card with a thin line between them. Give it a list of views.
struct Rows: View {
    var hot = false
    let rows: [AnyView]
    init(hot: Bool = false, _ rows: [AnyView?]) { self.hot = hot; self.rows = rows.compactMap { $0 } }
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                if i > 0 { Rectangle().fill(Brand.line).frame(height: 1) }
                r
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4).frame(maxWidth: .infinity)
        .background(hot ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(hot ? Brand.blueBorder : Brand.line))
    }
}

extension View { func any() -> AnyView { AnyView(self) } }

/// Icon, title, a line, and something at the end (an arrow when it opens a page).
struct Line<End: View>: View {
    let icon: String?, title: String, sub: String?
    let action: (() -> Void)?
    @ViewBuilder let end: () -> End
    init(_ icon: String?, _ title: String, _ sub: String? = nil, action: (() -> Void)? = nil, @ViewBuilder end: @escaping () -> End) { self.icon = icon; self.title = title; self.sub = sub; self.action = action; self.end = end }
    private var row: some View {
        HStack(spacing: 14) {
            if let icon { IconTile(icon: icon) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                if let sub, !sub.isEmpty { Text(sub).font(Typo.small).foregroundStyle(Brand.muted) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            end()
        }
        .padding(.vertical, 9).frame(minHeight: 60).contentShape(Rectangle())
    }
    var body: some View { if let action { Button(action: action) { row }.buttonStyle(.plain) } else { row } }
}

struct Arrow: View { var body: some View { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted).accessibilityHidden(true) } }

extension Line where End == Arrow {
    init(_ icon: String?, _ title: String, _ sub: String? = nil, action: @escaping () -> Void) { self.init(icon, title, sub, action: action) { Arrow() } }
}

struct SwitchLine: View {
    let icon: String?, title: String, sub: String?
    let on: Bool
    var enabled = true
    let change: (Bool) -> Void
    init(_ icon: String?, _ title: String, _ sub: String? = nil, on: Bool, enabled: Bool = true, change: @escaping (Bool) -> Void) { self.icon = icon; self.title = title; self.sub = sub; self.on = on; self.enabled = enabled; self.change = change }
    var body: some View {
        Toggle(isOn: Binding(get: { on }, set: change)) {
            HStack(spacing: 14) {
                if let icon { IconTile(icon: icon) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    if let sub, !sub.isEmpty { Text(sub).font(Typo.small).foregroundStyle(Brand.muted) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Brand.blue).disabled(!enabled).opacity(enabled ? 1 : 0.5).padding(.vertical, 9).frame(minHeight: 60)
    }
}

/// One icon, words beside it, in a card.
struct NoteBox: View {
    let icon: String, text: String
    var sub: String? = nil
    var hot = false
    init(_ icon: String, _ text: String, _ sub: String? = nil, hot: Bool = false) { self.icon = icon; self.text = text; self.sub = sub; self.hot = hot }
    var body: some View {
        RedCard(hot: hot) {
            HStack(spacing: 14) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 2) { Text(text).font(Typo.bodyBold).foregroundStyle(Brand.ink); if let sub { Small(sub) } }
            }
        }
    }
}

/// A big number with − and + either side.
struct BigStepper: View {
    var label: String? = nil
    let value: String
    var unit: String? = nil
    var note: String? = nil
    var size: CGFloat = 58
    let less: () -> Void
    let more: () -> Void
    var tap: (() -> Void)? = nil
    var body: some View {
        RedCard {
            if let label { Caption(label) }
            HStack {
                RoundKey("minus", tr("Less"), action: less)
                Button { tap?() } label: {
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text(value).font(Typo.number(size)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.6)
                        if let unit { Small(unit) }
                    }
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(tap == nil)
                RoundKey("plus", tr("More"), action: more)
            }
            if let note { Small(note, center: true) }
        }
    }
}

struct RoundKey: View {
    let icon: String, label: String
    let action: () -> Void
    init(_ icon: String, _ label: String, action: @escaping () -> Void) { self.icon = icon; self.label = label; self.action = action }
    var body: some View {
        Button(action: action) { Image(systemName: icon).font(.title3.weight(.bold)).foregroundStyle(Brand.ink).frame(width: 54, height: 54).background(Brand.quiet, in: RoundedRectangle(cornerRadius: 15)) }
            .buttonStyle(SquishStyle()).accessibilityLabel(label)
    }
}

/// A box to type in, in the approved shape.
struct BoxField: ViewModifier {
    func body(content: Content) -> some View {
        content.font(Typo.bodyBold).foregroundStyle(Brand.ink).padding(.horizontal, 16).frame(minHeight: 54)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 15)).overlay(RoundedRectangle(cornerRadius: 15).stroke(Brand.line))
    }
}
extension View { func box() -> some View { modifier(BoxField()) } }

// MARK: - Pages and sheets

/// The scrolling body of a page that was pushed: glow, 18 at the sides, 12 between cards.
struct RedPage<C: View>: View {
    let title: String
    @ViewBuilder let content: () -> C
    init(_ title: String, @ViewBuilder content: @escaping () -> C) { self.title = title; self.content = content }
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 12, content: content).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 28) }
            .background(TabPageBackground())
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)   // the bar turns solid once you scroll
    }
}

/// A page that opens over the app, with its own title and back button, and (when given) buttons pinned at the bottom.
struct FullPage<C: View, A: View, B: View>: View {
    let title: String
    @Environment(\.dismiss) private var dismiss
    var back: (() -> Void)?
    @ViewBuilder let content: () -> C
    @ViewBuilder let actions: () -> A
    @ViewBuilder let bottom: () -> B
    init(_ title: String, back: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C, @ViewBuilder actions: @escaping () -> A = { EmptyView() }, @ViewBuilder bottom: @escaping () -> B = { EmptyView() }) {
        self.title = title; self.back = back; self.content = content; self.actions = actions; self.bottom = bottom
    }
    var body: some View {
        NavigationStack {
            RedPage(title, content: content)
                .safeAreaInset(edge: .bottom) {
                    if B.self != EmptyView.self { VStack(spacing: 10, content: bottom).padding(.horizontal, 18).padding(.vertical, 10)
                        .background { GeometryReader { g in Brand.page.opacity(g.size.width > 40 ? 1 : 0) }.ignoresSafeArea(edges: .bottom) } }   // nothing in it: no strip
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button { if let back { back() } else { dismiss() } } label: { Image(systemName: "chevron.left").fontWeight(.semibold) }.accessibilityLabel(tr("Back")) }
                    ToolbarItem(placement: .confirmationAction) { actions() }
                }
        }
        .tint(Brand.link)
    }
}

private struct SheetHeight: PreferenceKey { static let defaultValue: CGFloat = 0; static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) } }

/// A sheet from the bottom, as tall as what's in it.
struct BottomSheet<C: View>: View {
    let title: String?
    @ViewBuilder let content: () -> C
    @State private var height: CGFloat = 320
    init(_ title: String?, @ViewBuilder content: @escaping () -> C) { self.title = title; self.content = content }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let title { Text(title).font(Typo.title).foregroundStyle(Brand.ink).accessibilityAddTraits(.isHeader) }
                content()
            }
            .padding(.horizontal, 18).padding(.top, 26).padding(.bottom, 18)
            .background(GeometryReader { g in Color.clear.preference(key: SheetHeight.self, value: g.size.height) })
        }
        .scrollBounceBehavior(.basedOnSize)
        .onPreferenceChange(SheetHeight.self) { height = $0 }
        .presentationDetents([.height(min(max(height, 180), 720)), .large])
        .presentationDragIndicator(.visible).presentationCornerRadius(30).presentationBackground(Brand.card)
        .tint(Brand.link)
    }
}

struct SheetOption: Identifiable {
    let icon: String, title: String, sub: String?
    let go: () -> Void
    var id: String { title }
    init(_ icon: String, _ title: String, _ sub: String? = nil, go: @escaping () -> Void) { self.icon = icon; self.title = title; self.sub = sub; self.go = go }
}

/// What you can do here, as big rows from the bottom. What you pick runs once the sheet is gone, so it can open the next one.
struct OptionsSheet: View {
    let title: String
    let options: [SheetOption]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        BottomSheet(title) {
            Rows(options.map { o in Line(o.icon, o.title, o.sub) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: o.go) }.any() })
            BigButton(tr("Close"), quiet: true) { dismiss() }
        }
    }
}

/// What's coming, in grey shapes, while a page loads (instead of a spinner).
struct Skeleton: View {
    var cards = 2
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false
    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<cards, id: \.self) { i in
                RedCard {
                    HStack(spacing: 12) {
                        Circle().fill(Brand.track).frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 8) { Capsule().fill(Brand.track).frame(width: 150, height: 13); Capsule().fill(Brand.track).frame(width: 100, height: 11) }
                    }
                    RoundedRectangle(cornerRadius: 14).fill(Brand.track).frame(height: i == 0 ? 92 : 62)
                }
            }
        }
        .opacity(on || reduceMotion ? 1 : 0.45)
        .onAppear { if !reduceMotion { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { on = true } } }
        .accessibilityElement(children: .ignore).accessibilityLabel(tr("Loading…"))
    }
}

/// "You're offline": what still works, and Try again.
struct OfflineCard: View {
    var message: String? = nil
    let retry: () -> Void
    var body: some View {
        VStack(spacing: 12) { NoteBox("icloud.slash", message ?? tr("You're offline"), tr("Your workouts still save on this phone."), hot: true); BigButton(tr("Try again"), quiet: true, action: retry) }
    }
}

// MARK: - Small body, small plate, trend line

/// Your body from the front and the back with muscles coloured in: a small picture for cards and lists.
struct BodyThumb: View {
    let heat: [String: Double]
    var female = false
    var fixed: [String: Color] = [:]
    var label: String = tr("Muscles worked")
    private static let cache = NSCache<NSString, UIImage>()
    private static func pic(_ n: String) -> UIImage? {
        if let i = cache.object(forKey: n as NSString) { return i }
        guard let u = Bundle.main.url(forResource: "bt_" + n, withExtension: "webp"), let d = try? Data(contentsOf: u), let i = UIImage(data: d) else { return nil }
        cache.setObject(i, forKey: n as NSString); return i
    }
    var body: some View {
        let x = female ? "f" : "m"
        let on = Set(heat.filter { $0.value > 0 }.keys).union(fixed.keys).intersection(BodyMaps.groups).sorted()
        let accent = BodyScene.rgb(UIColor(Brand.blue))
        ZStack {
            if let base = Self.pic(x + "_base") { Image(uiImage: base).resizable().interpolation(.high).scaledToFit() }
            ForEach(on, id: \.self) { g in
                if let p = Self.pic(x + "_" + g) { Image(uiImage: p).resizable().interpolation(.high).scaledToFit().colorMultiply(fixed[g] ?? Color(rgb: BodyMaps.shade(accent, heat[g] ?? 0))) }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(label + ": " + on.map(BodyMaps.label).joined(separator: ", "))
    }
}

/// Colours for a list of exercises: main muscles full, helpers light.
func heatOf(_ list: [ExerciseInfo]) -> [String: Double] {
    var m: [String: Double] = [:]
    for e in list { let w = BodyMaps.works(e); for g in w.main { m[g] = 1 }; for g in w.helps { m[g] = max(m[g] ?? 0, 0.3) } }
    return m
}

/// Colours for a post's "sets per muscle" (keys like "chest", "biceps").
func heatOfMuscles(_ list: [(String, Int)]) -> [String: Double] {
    guard let top = list.map(\.1).max(), top > 0 else { return [:] }
    var m: [String: Double] = [:]
    for (k, n) in list {
        let key = k.lowercased()
        let groups = Muscle.allCases.first { $0.rawValue.lowercased() == key }.map(MuscleWeek.bodyGroups)
            ?? (key == "legs" ? ["legs", "legsback"] : key == "arms" ? ["arms", "armsback"] : key == "back" ? ["back", "upperback"] : [key])
        for g in groups where BodyMaps.groups.contains(g) { m[g] = max(m[g] ?? 0, 0.35 + 0.65 * Double(n) / Double(top)) }
    }
    return m
}

/// A small plate with a number in its middle (dates, places on a list).
struct MiniPlate: View {
    let text: String
    var gold = false
    var size: CGFloat = 44
    var body: some View { ZStack { HexMedal(text: "", tier: gold ? 4 : 3, size: size); Text(text).font(Typo.number(size * 0.36)).foregroundStyle(.white) } }
}

/// A line you can read at a glance: soft fill under it, a white dot on the newest point.
struct TrendChart: View {
    let values: [Double]
    var body: some View {
        Canvas { ctx, size in
            guard values.count >= 2, let lo = values.min(), let hi = values.max() else { return }
            let span = hi - lo > 0 ? hi - lo : 1, dot = min(8, size.height * 0.18), pad = dot + 1, step = (size.width - pad - 4) / CGFloat(values.count - 1)
            let pts = values.enumerated().map { i, v in CGPoint(x: 4 + CGFloat(i) * step, y: size.height - pad - CGFloat((v - lo) / span) * (size.height - 2 * pad)) }
            var line = Path(); line.addLines(pts)
            var fill = line; fill.addLine(to: CGPoint(x: pts.last!.x, y: size.height)); fill.addLine(to: CGPoint(x: pts[0].x, y: size.height)); fill.closeSubpath()
            ctx.fill(fill, with: .color(Brand.link.opacity(0.18)))
            ctx.stroke(line, with: .color(Brand.link), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            let e = pts.last!
            ctx.fill(Path(ellipseIn: CGRect(x: e.x - dot, y: e.y - dot, width: 2 * dot, height: 2 * dot)), with: .color(Brand.link))
            ctx.fill(Path(ellipseIn: CGRect(x: e.x - dot * 0.68, y: e.y - dot * 0.68, width: dot * 1.36, height: dot * 1.36)), with: .color(.white))
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(tr("Chart") + ": " + values.map { trimNum($0) }.joined(separator: ", "))
    }
}

/// Soft bars, the newest one bright.
struct WeekBars: View {
    let values: [Double], labels: [String]
    var body: some View {
        let top = max(values.max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 8).fill(i == values.count - 1 ? Brand.blue : Brand.blue.opacity(0.35)).frame(height: max(4, 112 * v / top))
                    Text(labels.indices.contains(i) ? labels[i] : "").font(Typo.caps).foregroundStyle(Brand.muted).lineLimit(1)
                }
                .frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel((labels.indices.contains(i) ? labels[i] : "") + ": " + Units.whole(v))
            }
        }
        .frame(height: 140, alignment: .bottom)
    }
}

/// "145" or "62.5".
/// A plate's or a bar's weight, 1.25 included.
func plateNo(_ v: Double) -> String { (v * 100).rounded().truncatingRemainder(dividingBy: 10) == 0 ? Fmt.number(v) : v.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: I18n.lang))) }
func trimNum(_ v: Double) -> String {
    let r = (v * 10).rounded() / 10
    if r == r.rounded() { return String(Int64(r)) }
    let f = NumberFormatter(); f.locale = Locale(identifier: I18n.lang); f.minimumFractionDigits = 1; f.maximumFractionDigits = 1
    return f.string(from: NSNumber(value: r)) ?? String(r)
}

func shortDay(_ ms: Int64) -> String { dateText(ms, .dateTime.month(.abbreviated).day()) }
func monthLabel(_ d: Date, short: Bool = false) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: I18n.lang); f.setLocalizedDateFormatFromTemplate(short ? "LLL" : "LLLL")
    let t = f.string(from: d); return t.prefix(1).uppercased() + t.dropFirst()
}
