import SwiftUI
import UIKit
import RepWiseCore

// Parts of the approved look (Dec 21) used on many screens. Same as Android's RedKit.kt and Barbell.kt.

/// A soft red square with an icon.
struct IconTile: View {
    let icon: String
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: icon).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(Brand.link)
            .frame(width: size, height: size)
            .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: size * 0.3))
            .accessibilityHidden(true)
    }
}

/// One choice in a list: icon, title, line, and a round tick.
struct ChoiceCard: View {
    let icon: String, title: String, sub: String, selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.headline).foregroundStyle(Brand.ink)
                    Text(sub).font(Typo.small).foregroundStyle(Brand.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.system(size: 26))
                    .foregroundStyle(selected ? Brand.blue : Brand.muted.opacity(0.6))
            }
            .padding(16)
            .background(selected ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? Brand.blueBorder : Brand.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A row of short options in one capsule (days, Yes/No).
struct Segments<T: Hashable>: View {
    let options: [(T, String)]
    let selected: T?
    let onSelect: (T) -> Void
    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { v, label in
                let on = v == selected
                Button { onSelect(v) } label: {
                    Text(label).font(Typo.bodyBold).foregroundStyle(on ? Brand.blueInk : Brand.muted)
                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(on ? Brand.blueSoft : .clear, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? Brand.blueBorder : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
}

/// Progress line for the setup questions.
struct StepLine: View {
    let step: Int, of: Int
    var body: some View {
        GeometryReader { g in
            Capsule().fill(Brand.line)
            Capsule().fill(Brand.blue).frame(width: g.size.width * CGFloat(step) / CGFloat(of))
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// The app's language, changeable before signing in. Names stay in their own language so people can find theirs.
struct LanguageButton: View {
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system.rawValue
    var body: some View {
        Menu {
            ForEach([AppLanguage.en, .fr, .es]) { l in Button(l.label) { language = l.rawValue } }
        } label: {
            Label((AppLanguage(rawValue: I18n.lang) ?? .en).label, systemImage: "globe")
                .font(Typo.label).foregroundStyle(Brand.ink)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(Brand.card.opacity(0.85), in: Capsule()).overlay(Capsule().stroke(Brand.line))
        }
        .accessibilityLabel(tr("Language"))
    }
}

/// A small shortcut under Today's card.
struct QuickChip: View {
    let icon: String, label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(Brand.link)
                Text(label).foregroundStyle(Brand.ink)
            }
            .font(Typo.label).padding(.horizontal, 16).frame(minHeight: 46)
            .background(Brand.card, in: Capsule()).overlay(Capsule().stroke(Brand.line))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The 3D barbell

/// Pre-rendered pictures (Resources/Bar): l00…l36 slide four plates on; tPNN (and tcrew, tlow, tface) turn the plates by a third.
enum BarbellArt {
    static func load(_ name: String) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let url = Bundle.main.url(forResource: "bar_" + name, withExtension: "webp"), let d = try? Data(contentsOf: url),
                  let img = UIImage(data: d) else { return nil as UIImage? }
            return img.preparingForDisplay() ?? img
        }.value
    }
    /// Read at once: share pictures are drawn in one go and can't wait for a picture to load.
    static func now(_ name: String) -> UIImage {
        Bundle.main.url(forResource: "bar_" + name, withExtension: "webp").flatMap { try? Data(contentsOf: $0) }.flatMap { UIImage(data: $0) } ?? UIImage()
    }
    static let night = LinearGradient(colors: [Color(hex: 0x5A1626), Color(hex: 0x16090D)], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Plates shown last time (this app run), so they only slide on when something changed.
    @MainActor static var shown = 0
}

/// On the light theme the metal is a little darker, so it stands out from the page.
private struct MetalOnLight: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.brightness(scheme == .dark ? 0 : -0.07).contrast(scheme == .dark ? 1 : 1.12)
    }
}

/// The plates turning slowly: two pictures at a time, the next one fading in over the last.
@MainActor @Observable private final class BarbellTurn {
    static let steps = 24, step = 5.0 / 24
    private(set) var img: UIImage?
    private(set) var next: UIImage?
    private(set) var start = Date()
    /// Where the plates are in the third of a turn, so a tap carries on from there.
    @ObservationIgnored var at = 0

    /// Still pictures when motion is reduced or the phone is saving battery.
    static func still(_ reduceMotion: Bool) -> Bool { reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled }

    func show(_ name: String) async {
        if let i = await BarbellArt.load(name), !Task.isCancelled { next = nil; img = i }
    }

    /// Runs until the screen goes away (the view's task is cancelled).
    func turn(_ key: String) async {
        func name(_ i: Int) -> String { "t" + key + String(format: "%02d", i % Self.steps) }
        guard let first = await BarbellArt.load(name(at)), var coming = await BarbellArt.load(name(at + 1)), !Task.isCancelled else { return }
        img = first
        var due = Date()
        while !Task.isCancelled {
            start = due; next = coming
            guard let after = await BarbellArt.load(name(at + 2)) else { return }
            due = due.addingTimeInterval(Self.step)
            // Back from the background or a slow moment: carry on from now instead of racing to catch up.
            if due < Date() { due = Date() }
            try? await Task.sleep(for: .seconds(max(0.001, due.timeIntervalSinceNow)))
            if Task.isCancelled { return }
            img = coming; at = (at + 1) % Self.steps
            coming = after
        }
    }
}

private struct BarbellFrames: View {
    let bar: BarbellTurn
    var mode: ContentMode = .fit
    var body: some View {
        if let img = bar.img {
            Image(uiImage: img).resizable().aspectRatio(contentMode: mode)
                .overlay {
                    if let next = bar.next {
                        TimelineView(.animation(minimumInterval: 1.0 / 30)) { t in
                            Image(uiImage: next).resizable().aspectRatio(contentMode: mode)
                                .opacity(min(1, max(0, t.date.timeIntervalSince(bar.start) / BarbellTurn.step)))
                        }
                    }
                }
        } else { Color.clear }
    }
}

/// The barbell with its plates slowly turning. An empty bar has nothing to turn.
struct BarbellPicture: View {
    let name: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bar = BarbellTurn()

    private var key: String? {
        if ["crew", "low", "face"].contains(name) { return name }
        guard name.hasPrefix("l"), let n = Int(name.dropFirst()), (1...4).contains(n / 9) else { return nil }
        return String(n / 9)
    }

    var body: some View {
        BarbellFrames(bar: bar)
            .modifier(MetalOnLight()).accessibilityHidden(true)
            .task(id: name) {
                bar.at = 0
                await bar.show(name)
                if let key, !BarbellTurn.still(reduceMotion), !Task.isCancelled { await bar.turn(key) }
            }
    }
}

/// Home: each workout this week slides a plate onto the bar; a met goal fills it. The plates turn slowly; tap to spin them.
struct BarbellHero: View {
    let done: Int, target: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bar = BarbellTurn()
    @State private var spin = 0
    @State private var spun = 0
    private var plates: Int { PlateCount.on(done: done, target: target) }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            BarbellFrames(bar: bar, mode: .fill)
                .frame(maxWidth: .infinity).aspectRatio(780.0 / 380.0, contentMode: .fit)
                .modifier(MetalOnLight())
                .contentShape(Rectangle())
                .onTapGesture { spin += 1; UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                .accessibilityElement()
                .accessibilityLabel(tr("Barbell with {0} of 4 plates: {1} of {2} workouts this week", plates, done, target))
            Text(tr("{0} of 4 plates on", plates)).font(Typo.label).foregroundStyle(Brand.ink)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Brand.card, in: Capsule()).overlay(Capsule().stroke(Brand.line))
                .padding(.trailing, 16)
                .accessibilityHidden(true)
        }
        .task(id: [plates, spin]) { await run() }
    }

    private func run() async {
        let still = BarbellTurn.still(reduceMotion)
        let from = BarbellArt.shown
        BarbellArt.shown = plates
        if spin != spun {
            spun = spin
            // Four thirds of a turn from where the plates are, slowing down.
            if !still, plates > 0 {
                let at = bar.at
                await play((0...48).map { String(format: "t%d%02d", plates, (at + $0 * 2) % BarbellTurn.steps) }) { 0.022 + Double($0 * $0) / 28_000 }
            }
        } else {
            bar.at = 0
            if still || from >= plates { await bar.show(String(format: "l%02d", plates * 9)) }
            else { await play((from * 9...plates * 9).map { String(format: "l%02d", $0) }) { _ in 0.033 } }
        }
        if !still, plates > 0, !Task.isCancelled { await bar.turn(String(plates)) }
    }

    /// A slow phone skips some pictures instead of lagging.
    private func play(_ names: [String], step: (Int) -> Double) async {
        var due = Date().timeIntervalSinceReferenceDate
        var i = 0
        while i < names.count, !Task.isCancelled {
            await bar.show(names[i])
            due += step(i)
            let wait = due - Date().timeIntervalSinceReferenceDate
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            else { while due < Date().timeIntervalSinceReferenceDate, i < names.count - 2 { i += 1; due += step(i) } }
            i += 1
        }
    }
}

// MARK: - Cards and rows

/// A plain card in the approved shape.
struct RedCard<C: View>: View {
    var hot = false
    @ViewBuilder let content: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(hot ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(hot ? Brand.blueBorder : Brand.line))
    }
}

/// One row in a card: icon tile, title, line, arrow.
struct CardRow: View {
    let icon: String, title: String, sub: String?
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    if let sub { Text(sub).font(Typo.small).foregroundStyle(Brand.muted) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
            }
            .padding(.vertical, 10).frame(minHeight: 64).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A titled card holding rows, with a thin line between them.
struct RowGroup: View {
    let title: String
    let rows: [CardRow]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Typo.small.weight(.heavy)).foregroundStyle(Brand.muted)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    if i > 0 { Divider() }
                    row
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
        }
    }
}

/// The quiet second button (Edit profile, Share card).
struct QuietButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 48).background(Brand.line, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

/// The bar loaded for a weight, with the plates on each side in words.
struct LoadedBar: View {
    let kg: Double
    var body: some View {
        let side = Plates.load(kg).perSide
        VStack(spacing: 6) {
            BarbellPicture(name: String(format: "l%02d", min(side.count, 4) * 9)).frame(maxWidth: .infinity).frame(height: 130)
            Text(side.isEmpty ? tr("Just the bar") : tr("Each side: {0}", side.map { $0.truncatingRemainder(dividingBy: 1) == 0 ? String(Int($0)) : String($0) }.joined(separator: " + ")))
                .font(Typo.body).foregroundStyle(Brand.muted).frame(maxWidth: .infinity)
        }
    }
}
