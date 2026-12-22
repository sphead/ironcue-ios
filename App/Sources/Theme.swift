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

/// The colour chosen in Account → Appearance: buttons, links, highlights and progress bars. Green for "done" and red
/// for warnings never change. Each preset is checked for contrast (white on the main colour, ink on the soft colour,
/// links on cards, dark text on the workout accent: 4.5:1 or more). Same values as Android Theme.kt.
enum AccentPreset: String, CaseIterable, Identifiable {
    /// The Ironcue red (approved Dec 21) is what everyone gets unless they picked a colour.
    case iron, blue, teal, purple, orange, green, rose
    var id: String { rawValue }

    var label: String {
        switch self {
        case .iron: return tr("Iron red")
        case .blue: return tr("Blue")
        case .teal: return tr("Teal")
        case .purple: return tr("Purple")
        case .orange: return tr("Orange")
        case .green: return tr("Green")
        case .rose: return tr("Rose")
        }
    }

    /// main, soft (light/dark), border (light/dark), ink (light/dark), link (light/dark), workout accent
    var values: (main: UInt32, soft: (UInt32, UInt32), border: (UInt32, UInt32), ink: (UInt32, UInt32), link: (UInt32, UInt32), focus: UInt32) {
        switch self {
        case .iron: return (0xB82A43, (0xFFF1F3, 0x2C1A20), (0xEFB4C0, 0x7A2436), (0x8E1B31, 0xFFC2CB), (0xB3243E, 0xF0637A), 0xF0637A)
        case .blue: return (0x2563EB, (0xEEF2FF, 0x1C2742), (0xC7D2FE, 0x2E3D66), (0x1E3A8A, 0xC3D4FF), (0x1D4ED8, 0x8AB4FF), 0x6EA8FF)
        case .teal: return (0x0F766E, (0xF0FDFA, 0x132B2A), (0x99F6E4, 0x1F4A47), (0x134E4A, 0xA7F3E4), (0x0F766E, 0x5EEAD4), 0x2DD4BF)
        case .purple: return (0x7C3AED, (0xF5F3FF, 0x251C3D), (0xDDD6FE, 0x3E2E66), (0x4C1D95, 0xDDD6FE), (0x6D28D9, 0xC4B5FD), 0xA78BFA)
        case .orange: return (0xC2410C, (0xFFF7ED, 0x3A2414), (0xFED7AA, 0x5C3519), (0x7C2D12, 0xFED7AA), (0xC2410C, 0xFDBA74), 0xFB923C)
        case .green: return (0x15803D, (0xF0FDF4, 0x15291C), (0xBBF7D0, 0x1F4A2C), (0x14532D, 0xBBF7D0), (0x15803D, 0x86EFAC), 0x4ADE80)
        case .rose: return (0xBE123C, (0xFFF1F2, 0x3A1A22), (0xFECDD3, 0x5C2433), (0x881337, 0xFECDD3), (0xBE123C, 0xFDA4AF), 0xFB7185)
        }
    }
}

/// The chosen accent. Observable, so every screen that reads a Brand accent colour redraws when it changes.
@Observable final class AccentStore {
    static let shared = AccentStore()
    static let key = "accentColor"
    var current: AccentPreset {
        didSet { UserDefaults.standard.set(current.rawValue, forKey: Self.key) }
    }
    private init() { current = AccentPreset(rawValue: UserDefaults.standard.string(forKey: Self.key) ?? "") ?? .iron }
}

/// "Coach chat" palette: Coach, History, Progress, Account, onboarding (same values as Android Theme.kt).
enum Brand {
    // The accent ("blue" in names, whatever colour is chosen in Appearance).
    private static var a: AccentPreset { AccentStore.shared.current }
    static var blue: Color { Color(hex: a.values.main) }
    static var blueSoft: Color { Color(light: a.values.soft.0, dark: a.values.soft.1) }
    static var blueBorder: Color { Color(light: a.values.border.0, dark: a.values.border.1) }
    static var blueInk: Color { Color(light: a.values.ink.0, dark: a.values.ink.1) }
    static var link: Color { Color(light: a.values.link.0, dark: a.values.link.1) }
    static let page = Color(light: 0xF4F2F5, dark: 0x111216)
    static let card = Color(light: 0xFFFFFF, dark: 0x1B1C21)
    static let line = Color(light: 0xE4E1E7, dark: 0x2B2C33)
    static let divider = Color(light: 0xECE9EE, dark: 0x26272E)
    static let ink = Color(light: 0x17181C, dark: 0xF5F5F7)
    static let muted = Color(light: 0x5B5D67, dark: 0xA8A9B2)
    static let up = Color(light: 0x15803D, dark: 0x4ADE80)
    /// Below target / behind (orange), readable on both themes.
    static let behind = Color(light: 0xC2410C, dark: 0xFB923C)
    static let down = Color(light: 0xB91C1C, dark: 0xF87171)
    static let warnBg = Color(light: 0xFEE2E2, dark: 0x3A1D1D)
    static let warnInk = Color(light: 0x7F1D1D, dark: 0xFCA5A5)
}

/// The appearance setting in Look and units.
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

/// The live workout's palette: light or dark like the phone, or always dark (WorkoutLook).
enum Focus {
    // Follows the phone's light or dark mode (or stays dark: Look and units → Workout screen → Always dark).
    static let bg = Color(light: 0xF6F5F7, dark: 0x111216)
    static let card = Color(light: 0xFFFFFF, dark: 0x1B1C21)
    static let control = Color(light: 0xEEF0F3, dark: 0x2B2C33)
    static let track = Color(light: 0xE2E5EA, dark: 0x2B2C33)
    static let border = Color(light: 0xD7DAE0, dark: 0x2E2F37)
    static let text = Color(light: 0x111318, dark: 0xF2F3F5)
    static let muted = Color(light: 0x5B616B, dark: 0xA3A7AF)
    /// Light: the accent's main colour (white text on it). Dark: its brighter workout shade (dark text on it).
    static var accent: Color { let v = AccentStore.shared.current.values; return Color(light: v.main, dark: v.focus) }
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x0E0F11)
    /// Buttons and progress: the accent itself with white text, in both looks.
    static var fill: Color { Color(hex: AccentStore.shared.current.values.main) }
    static let onFill = Color.white
    static var soft: Color { fill.opacity(0.24) }
    static let done = Color(light: 0x16A34A, dark: 0x4ADE80)
    static let warn = Color(light: 0xB45309, dark: 0xFDE68A)
}

/// Look and units → Workout screen: follow the phone, or always dark (easier to read under bright gym lights).
enum WorkoutLook {
    static let key = "workoutAlwaysDark"
}

/// "Hide" on the how-to pictures in a workout (Look and units can turn them back on).
enum HowToCardPref {
    static let key = "howToCards"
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
                .background(enabled ? Brand.blue : Brand.blue.opacity(0.35), in: RoundedRectangle(cornerRadius: 17))
        }
        .buttonStyle(SquishStyle())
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
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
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
    Date(timeIntervalSince1970: TimeInterval(ms) / 1000).formatted(style.locale(Locale(identifier: I18n.lang)))   // dates in the app's language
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

/// Alternate app icons (Account → Appearance). The icon sets are in the asset catalog; nil name = the main icon.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case classic, midnight, teal, purple, sunset
    var id: String { rawValue }
    var iconName: String? { self == .classic ? nil : "AppIcon-" + rawValue.capitalized }
    var preview: String { "IconPreview" + rawValue.capitalized }
    var label: String {
        switch self {
        case .classic: return tr("Classic")
        case .midnight: return tr("Midnight")
        case .teal: return tr("Teal")
        case .purple: return tr("Purple")
        case .sunset: return tr("Sunset")
        }
    }
    static var current: AppIconChoice {
        allCases.first { $0.iconName == UIApplication.shared.alternateIconName } ?? .classic
    }
}
