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

/// Pre-rendered pictures (Resources/Bar): l00…l36 slide four plates on, sPNN turn P plates by a third.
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

/// One still picture of the barbell.
struct BarbellPicture: View {
    let name: String
    @State private var img: UIImage?
    var body: some View {
        Group { if let img { Image(uiImage: img).resizable().scaledToFit() } else { Color.clear } }
            .modifier(MetalOnLight()).accessibilityHidden(true)
            .task(id: name) { img = await BarbellArt.load(name) }
    }
}

/// Home: each workout this week slides a plate onto the bar; a met goal fills it. Tap to spin the plates.
struct BarbellHero: View {
    let done: Int, target: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var img: UIImage?
    @State private var spin = 0
    private var plates: Int { PlateCount.on(done: done, target: target) }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group { if let img { Image(uiImage: img).resizable().scaledToFill() } else { Color.clear } }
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
        .task(id: plates) {
            let from = BarbellArt.shown
            if reduceMotion || from >= plates { await show(rest) }
            else { await play((from * 9...plates * 9).map { String(format: "l%02d", $0) }) { _ in 0.033 } }
            BarbellArt.shown = plates
        }
        .task(id: spin) {
            guard spin > 0, plates > 0, !reduceMotion else { return }
            // Four thirds of a turn, slowing down.
            await play((0...48).map { String(format: "s%d%02d", plates, $0 % 12) }) { 0.022 + Double($0 * $0) / 28_000 }
            await show(rest)
        }
    }

    private var rest: String { String(format: "l%02d", plates * 9) }

    private func show(_ name: String) async {
        if let i = await BarbellArt.load(name), !Task.isCancelled { img = i }
    }

    /// A slow phone skips some pictures instead of lagging.
    private func play(_ names: [String], step: (Int) -> Double) async {
        var due = Date().timeIntervalSinceReferenceDate
        var i = 0
        while i < names.count, !Task.isCancelled {
            await show(names[i])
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
