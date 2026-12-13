import Foundation

/// Weights on posts are shown in the poster's unit for everyone (the post says "kg" or "lb").
/// Older posts have no unit: their best sets were written in kg, so they're shown in the viewer's unit.
public enum PostUnits {
    /// The unit a post is shown in: the poster's, or the viewer's for older posts.
    public static func lbs(_ postUnit: String?) -> Bool {
        switch postUnit { case "lb": return true; case "kg": return false; default: return Units.lbs }
    }

    /// The unit to send with a new post: yours.
    public static var mine: String { Units.lbs ? "lb" : "kg" }

    /// "52.5 kg × 10" / "115 lb × 10", written in the poster's unit when the post is made.
    public static func bestText(kg: Double, reps: Int, lbs: Bool) -> String {
        let v = lbs ? (kg * Units.lbPerKg * 10).rounded() / 10 : (kg * 10).rounded() / 10
        let t = v == v.rounded() ? String(Int(v)) : String(v)
        return "\(t) \(lbs ? "lb" : "kg") × \(reps)"
    }

    /// The best-set text to show. New posts are already in the poster's unit; older ones are kg and are
    /// converted to the viewer's unit. Anything that isn't a weight ("12 reps", "45 s") is shown as is.
    public static func best(_ text: String, postUnit: String?) -> String {
        if postUnit == "kg" || postUnit == "lb" { return text }
        guard Units.lbs, let b = PostRestore.parseBest(text), b.kg > 0, text.contains("kg") else { return text }
        return bestText(kg: b.kg, reps: b.reps, lbs: true)
    }

    /// The post's total lifted, in the post's unit.
    public static func whole(_ kg: Double, postUnit: String?) -> String { Units.whole(kg, lbs: lbs(postUnit)) }
}
