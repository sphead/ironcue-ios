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
    @Namespace private var mark
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { v, label in
                let on = v == selected
                Button { onSelect(v) } label: {
                    Text(label).font(Typo.bodyBold).foregroundStyle(on ? Brand.blueInk : Brand.muted)
                        .multilineTextAlignment(.center).lineLimit(label.contains(" ") ? 2 : 1).minimumScaleFactor(0.65)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background {
                            // One mark that slides to what you pick.
                            if on { RoundedRectangle(cornerRadius: 12).fill(Brand.blueSoft).overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.blueBorder)).matchedGeometryEffect(id: "mark", in: mark) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(still ? nil : .snappy(duration: 0.28), value: selected)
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
