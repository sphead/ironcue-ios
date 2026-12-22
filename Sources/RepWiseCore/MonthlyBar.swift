import Foundation

/// The heaviest weight on one lift per month: "your bar, then and now".
public enum MonthlyBar {
    public struct Month: Equatable, Sendable { public let year: Int, month: Int, kg: Double }

    /// The last `keep` months with this lift, oldest first. `sets`: when (ms) and how heavy.
    public static func of(_ sets: [(Int64, Double)], calendar: Calendar = .current, keep: Int = 3) -> [Month] {
        var best: [Int: Double] = [:]
        for (at, kg) in sets where kg > 0 {
            let c = calendar.dateComponents([.year, .month], from: Date(timeIntervalSince1970: Double(at) / 1000))
            let k = (c.year ?? 0) * 12 + (c.month ?? 1) - 1
            best[k] = max(best[k] ?? 0, kg)
        }
        return best.keys.sorted().suffix(keep).map { Month(year: $0 / 12, month: $0 % 12 + 1, kg: best[$0]!) }
    }

    /// How much heavier the newest month is than the oldest; nil when it isn't, or with one month only.
    public static func gain(_ months: [Month]) -> Double? {
        guard months.count > 1, let a = months.first, let b = months.last, b.kg - a.kg > 0.01 else { return nil }
        return b.kg - a.kg
    }
}
