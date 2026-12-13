import Foundation

/// Weight units. Everything is STORED in kg; only display, input and rounding steps change.
/// In lb mode the coach rounds to 5 lb steps so prescriptions land on loadable numbers (135, 140, 145 lb…).
public enum Units {
    public static let kgPerLb = 0.45359237
    public static let lbPerKg = 1 / kgPerLb

    /// App-wide unit setting, mirrored from the profile.
    nonisolated(unsafe) public static var lbs = false

    public static var label: String { lbs ? "lb" : "kg" }

    /// Rounding step in kg for an equipment type, in the current unit.
    public static func stepKg(_ type: EquipType, _ kgIncrement: Double) -> Double {
        lbs ? 5 * kgPerLb : (kgIncrement > 0 ? kgIncrement : 2.5)
    }

    /// kg → number in the current unit (rounded to 0.1).
    public static func toDisplay(_ kg: Double) -> Double { lbs ? (kg * lbPerKg * 10).rounded() / 10 : kg }

    /// Number typed in the current unit → kg.
    public static func fromDisplay(_ value: Double) -> Double { lbs ? value * kgPerLb : value }

    /// "62.5" / "135": number only.
    public static func num(_ kg: Double) -> String { Fmt.number(toDisplay(kg)) }

    /// "62.5 kg" / "135 lb".
    public static func w(_ kg: Double) -> String { "\(num(kg)) \(label)" }

    /// A run or ride distance: miles in lb mode, else km (one decimal).
    public static func distance(_ km: Double) -> String {
        let v = lbs ? km * 0.621371 : km
        let t = Fmt.comma(String(format: "%.1f", locale: Locale(identifier: "en_US"), v))
        return lbs ? tr("{0} mi", t) : tr("{0} km", t)
    }

    /// A big total as a short number, no unit: "840", "8.4k", "12k", "1.2M" (current unit). Same as Android Units.short.
    public static func short(_ kg: Double) -> String {
        let v = abs(lbs ? kg * lbPerKg : kg)
        var t: String
        if v < 1_000 { t = String(Int(v.rounded())) }
        else if v < 10_000 { t = String(format: "%.1fk", (v / 100).rounded(.down) / 10).replacingOccurrences(of: ".0k", with: "k") }
        else if v < 1_000_000 { t = "\(Int(v / 1_000))k" }
        else { t = String(format: "%.1fM", (v / 100_000).rounded(.down) / 10).replacingOccurrences(of: ".0M", with: "M") }
        if I18n.decimalComma { t = t.replacingOccurrences(of: ".", with: ",") }
        return t
    }

    /// Large totals (volume): "12,340 kg".
    public static func whole(_ kg: Double) -> String { whole(kg, lbs: lbs) }

    /// Large totals in a given unit (a post is shown in the poster's unit).
    public static func whole(_ kg: Double, lbs useLbs: Bool) -> String {
        let v = Int((useLbs ? kg * lbPerKg : kg).rounded())
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        var grouped = f.string(from: NSNumber(value: v)) ?? String(v)
        if I18n.lang == "fr" { grouped = grouped.replacingOccurrences(of: ",", with: "\u{202F}") }
        if I18n.lang == "es" { grouped = grouped.replacingOccurrences(of: ",", with: ".") }
        return "\(grouped) \(useLbs ? "lb" : "kg")"
    }
}

/// Number formatting identical to the Kotlin engine (US locale, no trailing ".0").
public enum Fmt {
    public static func number(_ v: Double) -> String {
        if v.truncatingRemainder(dividingBy: 1) == 0 { return String(Int64(v)) }
        return comma(String(format: "%.1f", locale: Locale(identifier: "en_US"), v))
    }

    public static func oneDecimal(_ v: Double) -> String {
        comma(String(format: "%.1f", locale: Locale(identifier: "en_US"), v))
    }

    /// French and Spanish write 62,5.
    static func comma(_ s: String) -> String { I18n.decimalComma ? s.replacingOccurrences(of: ".", with: ",") : s }

    public static func signedOneDecimal(_ v: Double) -> String {
        String(format: "%+.1f", locale: Locale(identifier: "en_US"), v)
    }
}
