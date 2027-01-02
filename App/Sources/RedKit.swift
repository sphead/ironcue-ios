import SwiftUI
import UIKit
import RepWiseCore

// Parts of the approved look (Dec 21) used on many screens. Same as Android's RedKit.kt and Barbell.kt.

private struct BoxedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var boxed: Bool { get { self[BoxedKey.self] } set { self[BoxedKey.self] = newValue } } }
extension View {
    /// The screens Seemant chose to keep (Jan 1) still have their boxes. Everywhere else, groups sit on the page with thin lines between them.
    func boxed(_ on: Bool = true) -> some View { environment(\.boxed, on) }
}

/// Icons in tinted squares are gone: the words say it. Kept as a name so rows can still say what they're about in code.
struct IconTile: View {
    let icon: String
    var size: CGFloat = 44
    var body: some View { EmptyView() }
}

/// A group of things: on the page with a thin line under it, in a box on `boxed()` screens, or on soft red when it needs your eye.
struct GroupLook: ViewModifier {
    var hot = false
    var pad: CGFloat = 18
    @Environment(\.boxed) private var boxed
    func body(content: Content) -> some View {
        if hot || boxed {
            content.padding(.horizontal, 16).padding(.vertical, pad).frame(maxWidth: .infinity, alignment: .leading)
                .background(hot ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 16))
        } else {
            content.padding(.top, pad * 0.35).padding(.bottom, pad * 0.8).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { Rectangle().fill(Brand.divider).frame(height: 1) }
        }
    }
}

extension View {
    /// The big condensed letters stand close together when a title takes two lines.
    func tightLines() -> some View { environment(\._lineHeightMultiple, 0.84) }
}

/// The page's answer, in the big condensed letters, and a line under it.
struct PageTitle: View {
    let text: String
    var sub: String? = nil
    init(_ text: String, _ sub: String? = nil) { self.text = text; self.sub = sub }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(Typo.page()).foregroundStyle(Brand.ink).tightLines().fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if let sub, !sub.isEmpty { Text(sub).font(Typo.body).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One choice in a list: title, line, and a round tick. A thin line under it.
struct ChoiceCard: View {
    let icon: String, title: String, sub: String, selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    if !sub.isEmpty { Text(sub).font(Typo.small).foregroundStyle(Brand.muted) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Tick(on: selected)
            }
            .padding(.vertical, 11).frame(minHeight: 64)
            .overlay(alignment: .bottom) { Rectangle().fill(Brand.divider).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A row of short options (days, Yes/No, tabs): words with a red line under the chosen one.
struct Segments<T: Hashable>: View {
    let options: [(T, String)]
    let selected: T?
    let onSelect: (T) -> Void
    @Namespace private var mark
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { v, label in
                let on = v == selected
                Button { onSelect(v) } label: {
                    Text(label).font(Typo.bodyBold).foregroundStyle(on ? Brand.ink : Brand.muted)
                        .multilineTextAlignment(.center).lineLimit(label.contains(" ") ? 2 : 1).minimumScaleFactor(0.65)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .overlay(alignment: .bottom) {
                            // One line that slides to what you pick.
                            if on { Rectangle().fill(Brand.link).frame(height: 2.5).matchedGeometryEffect(id: "mark", in: mark) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(still ? nil : .snappy(duration: 0.28), value: selected)
        .background(alignment: .bottom) { Rectangle().fill(Brand.divider).frame(height: 1) }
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

/// The loaded bar (Resources/Bar): empty, or 1 to 4 plates a side. Still pictures; used by the plate calculator.
enum BarbellArt {
    static func load(_ name: String) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let url = Bundle.main.url(forResource: "bar_" + name, withExtension: "webp"), let d = try? Data(contentsOf: url),
                  let img = UIImage(data: d) else { return nil as UIImage? }
            return img.preparingForDisplay() ?? img
        }.value
    }
}

/// On the light theme the metal is a little darker, so it stands out from the page.
private struct MetalOnLight: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.brightness(scheme == .dark ? 0 : -0.07).contrast(scheme == .dark ? 1 : 1.12)
    }
}

struct BarbellPicture: View {
    let name: String
    @State private var img: UIImage?
    var body: some View {
        Group { if let img { Image(uiImage: img).resizable().scaledToFit() } else { Color.clear } }
            .modifier(MetalOnLight()).accessibilityHidden(true)
            .task(id: name) { if let i = await BarbellArt.load(name), !Task.isCancelled { img = i } }
    }
}

// MARK: - Cards and rows

/// A group in the approved shape (see GroupLook).
struct RedCard<C: View>: View {
    var hot = false
    @ViewBuilder let content: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .modifier(GroupLook(hot: hot))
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
            Caption(title)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    if i > 0 { Divider() }
                    row
                }
            }
            .modifier(GroupLook(pad: 4))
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
                .frame(maxWidth: .infinity, minHeight: 48).background(Brand.quiet, in: RoundedRectangle(cornerRadius: 12))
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
