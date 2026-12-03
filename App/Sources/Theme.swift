import SwiftUI
import RepWiseCore

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

extension Color {
    /// A colour that follows the current light/dark appearance (the theme setting or the phone).
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { trait in
            let hex = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

/// "Coach chat" palette: Coach, History, Progress, Account, onboarding (same values as Android Theme.kt).
enum Brand {
    static let blue = Color(hex: 0x2563EB)
    static let blueSoft = Color(light: 0xEEF2FF, dark: 0x1C2742)
    static let blueBorder = Color(light: 0xC7D2FE, dark: 0x2E3D66)
    static let blueInk = Color(light: 0x1E3A8A, dark: 0xC3D4FF)
    static let link = Color(light: 0x1D4ED8, dark: 0x8AB4FF)
    static let page = Color(light: 0xF4F6FA, dark: 0x101216)
    static let card = Color(light: 0xFFFFFF, dark: 0x1A1D23)
    static let line = Color(light: 0xE5E8EF, dark: 0x2D3139)
    static let divider = Color(light: 0xEEF0F4, dark: 0x252830)
    static let ink = Color(light: 0x111827, dark: 0xF2F3F5)
    static let muted = Color(light: 0x4B5563, dark: 0xA3A7AF)
    static let up = Color(light: 0x15803D, dark: 0x4ADE80)
    /// Below target / behind (orange), readable on both themes.
    static let behind = Color(light: 0xC2410C, dark: 0xFB923C)
    static let down = Color(light: 0xB91C1C, dark: 0xF87171)
    static let warnBg = Color(light: 0xFEE2E2, dark: 0x3A1D1D)
    static let warnInk = Color(light: 0x7F1D1D, dark: 0xFCA5A5)
}

/// The appearance setting in Account. The live workout is always dark.
enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    static let key = "appTheme"
    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return tr("Follow phone")
        case .light: return tr("Light")
        case .dark: return tr("Dark")
        }
    }

    private var style: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// Applied on the window (not preferredColorScheme), so sheets follow and "Follow phone" reliably switches back.
    func apply() {
        for scene in UIApplication.shared.connectedScenes {
            (scene as? UIWindowScene)?.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}

/// Dark "instrument panel" palette for the live workout.
enum Focus {
    static let bg = Color(hex: 0x0E0F11)
    static let card = Color(hex: 0x17191C)
    static let control = Color(hex: 0x24272C)
    static let track = Color(hex: 0x2A2D33)
    static let border = Color(hex: 0x33363D)
    static let text = Color(hex: 0xF2F3F5)
    static let muted = Color(hex: 0xA3A7AF)
    static let accent = Color(hex: 0x6EA8FF)
    static let onAccent = Color(hex: 0x0E0F11)
    static let done = Color(hex: 0x4ADE80)
}

/// Bundled fonts (OFL). Falls back to the system font if a file is missing. Scales with Dynamic Type.
enum Typo {
    static func jakarta(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let name: String
        switch weight {
        case .heavy, .black: name = "PlusJakartaSans-ExtraBold"
        case .bold: name = "PlusJakartaSans-Bold"
        case .semibold, .medium: name = "PlusJakartaSans-SemiBold"
        default: name = "PlusJakartaSans-Regular"
        }
        return .custom(name, size: size, relativeTo: style)
    }

    /// Big condensed numbers for the workout screen.
    static func number(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        .custom("BarlowCondensed-Bold", size: size, relativeTo: style)
    }

    static let title = jakarta(22, .heavy, relativeTo: .title2)
    static let headline = jakarta(17, .bold, relativeTo: .headline)
    static let body = jakarta(15, .regular, relativeTo: .body)
    static let bodyBold = jakarta(15, .bold, relativeTo: .body)
    static let small = jakarta(13, .regular, relativeTo: .footnote)
    static let label = jakarta(14, .semibold, relativeTo: .subheadline)
    static let caps = jakarta(11, .bold, relativeTo: .caption)
}

// MARK: - Shared building blocks

struct PrimaryButton: View {
    let title: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Typo.headline)
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(.white)
                .background(enabled ? Brand.blue : Brand.blue.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
        }
        .disabled(!enabled)
    }
}

struct SecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Typo.headline)
                .foregroundStyle(Brand.ink)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
        }
    }
}

/// One-tap kg ⇄ lb switch.
struct UnitSwitch: View {
    let useLbs: Bool
    var dark = false
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 0) {
                segment("kg", on: !useLbs)
                segment("lb", on: useLbs)
            }
            .padding(3)
            .background(dark ? Focus.control : Brand.page, in: Capsule())
            .overlay(Capsule().stroke(dark ? Focus.border : Brand.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(useLbs ? tr("Units: pounds. Tap for kilograms") : tr("Units: kilograms. Tap for pounds"))
    }

    private func segment(_ t: String, on: Bool) -> some View {
        Text(t)
            .font(Typo.label)
            .frame(width: 34, height: 30)
            .foregroundStyle(on ? (dark ? Focus.onAccent : .white) : (dark ? Focus.muted : Brand.muted))
            .background(on ? (dark ? Focus.accent : Brand.blue) : .clear, in: Capsule())
    }
}

/// "Step 2 of 4 · Health check" header used in onboarding.
struct StepHeader: View {
    let step: Int
    let title: String
    static let total = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("STEP {0} OF {1} · {2}", step, Self.total, title.uppercased()))
                .font(Typo.caps)
                .foregroundStyle(Brand.blue)
            HStack(spacing: 6) {
                ForEach(1...Self.total, id: \.self) { i in
                    Capsule().fill(i <= step ? Brand.blue : Brand.line).frame(height: 4)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Step {0} of {1}: {2}", step, Self.total, title))
    }
}

struct CheckRow: View {
    let text: String
    @Binding var checked: Bool

    var body: some View {
        Button { checked.toggle() } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: checked ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(checked ? Brand.blue : Brand.muted)
                Text(text).font(Typo.body).foregroundStyle(Brand.ink).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked ? .isSelected : [])
    }
}

struct Card<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }
}

/// Swaps coaching jargon for everyday words in coach messages (same rules as Android).
func plainLanguage(_ s: String) -> String {
    var out = s.replacingOccurrences(of: #"at ~(\d+(\.\d)?) RIR"#, with: "with ~$1 reps left", options: .regularExpression)
    for (a, b) in [("RIR", tr("reps left")), (tr("estimated 1RM"), tr("estimated max")), (tr("Estimated 1RM"), tr("Estimated max")),
                   ("e1RM", "estimated max"), ("Deload", "Lighter week"), ("deload", "lighter session")] {
        out = out.replacingOccurrences(of: a, with: b)
    }
    return out
}

func loadText(_ w: Double?, perHand: Bool) -> String {
    guard let w else { return tr("Your pick") }
    if w == 0 { return tr("Bodyweight") }
    return perHand ? "\(Units.w(w)) each" : Units.w(w)
}

func fmtDuration(_ seconds: Int) -> String {
    let s = max(0, seconds)
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

func dateText(_ ms: Int64, _ style: Date.FormatStyle = .dateTime.weekday(.abbreviated).month(.abbreviated).day()) -> String {
    Date(timeIntervalSince1970: TimeInterval(ms) / 1000).formatted(style)
}

/// Testing tools (sample workouts, Pro test switch) exist only in builds compiled with the TEST_TOOLS flag
/// (the CI test builds) or in Xcode debug builds. App Store archives never set it, so a store install can't
/// show them, even on a restored phone with no receipt yet.
enum BuildInfo {
    #if TEST_TOOLS || DEBUG
    static let isTestBuild = true
    #else
    static let isTestBuild = false
    #endif
}

/// The language setting in Account: follow the phone, or English / French / Spanish whatever the phone uses.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, fr, es
    static let key = "appLanguage"
    var id: String { rawValue }

    /// Language names stay in their own language so people can always find theirs.
    var label: String {
        switch self {
        case .system: return tr("Follow phone")
        case .en: return "English"
        case .fr: return "Français"
        case .es: return "Español"
        }
    }

    static func apply(_ raw: String?) {
        let choice = AppLanguage(rawValue: raw ?? "") ?? .system
        if choice == .system { I18n.setFromSystem() } else { I18n.setLanguage(choice.rawValue) }
    }

    static var current: AppLanguage { AppLanguage(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system }
}
