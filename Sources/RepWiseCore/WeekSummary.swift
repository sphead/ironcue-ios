import Foundation

/// Six easy-to-read groups for the muscle-balance donut. Same rules as Android WeekSummary.kt.
public enum MuscleGroup: String, CaseIterable, Sendable {
    case chest, back, shoulders, arms, legs, core

    public var label: String {
        switch self {
        case .chest: return tr("Chest")
        case .back: return tr("Back")
        case .shoulders: return tr("Shoulders")
        case .arms: return tr("Arms")
        case .legs: return tr("Legs")
        case .core: return tr("Core")
        }
    }

    var weight: Int { self == .arms ? 2 : self == .legs ? 3 : 1 }

    public static func of(_ m: Muscle) -> MuscleGroup {
        switch m {
        case .chest: return .chest
        case .back: return .back
        case .shoulders: return .shoulders
        case .biceps, .triceps: return .arms
        case .quads, .hamstrings, .glutes, .calves: return .legs
        case .core: return .core
        }
    }
}

public struct BalanceSlice: Hashable, Sendable {
    public let group: MuscleGroup
    public let sets: Int
    public let share: Double
}

public struct MuscleBalance: Sendable {
    public let slices: [BalanceSlice]
    public let total: Int
    public let lagging: MuscleGroup?

    /// One coach line under the donut, or nil when there's nothing to say.
    public var headline: String? {
        if total == 0 { return nil }
        if let g = lagging {
            let pct = Int((slices.first { $0.group == g }?.share ?? 0) * 100 + 0.5)
            return tr("Falling behind: {0}, only {1}% of your sets. The coach will add more.", g.label, pct)
        }
        return tr("Nicely balanced. Keep it up.")
    }

    /// Completed sets per muscle group over the last `days` days (largest first, empty groups dropped).
    public static func compute(_ sets: [LoggedSet], muscleOf: [Int64: Muscle], days: Int, now: Int64) -> MuscleBalance {
        let from = now - Int64(days) * 86_400_000
        var counts: [MuscleGroup: Int] = [:]
        for s in sets where s.startedAt >= from && s.startedAt <= now {
            if let m = muscleOf[s.exerciseId] { counts[MuscleGroup.of(m), default: 0] += 1 }
        }
        let total = counts.values.reduce(0, +)
        let slices = MuscleGroup.allCases.compactMap { g -> BalanceSlice? in
            let n = counts[g] ?? 0
            return n > 0 ? BalanceSlice(group: g, sets: n, share: Double(n) / Double(total)) : nil
        }.sorted { $0.sets > $1.sets }
        // Lagging = chest, back or legs furthest below its fair share of those three. Shoulders, arms and
        // core get plenty of indirect work, so they're never flagged.
        let big: [MuscleGroup] = [.chest, .back, .legs]
        let bigTotal = big.reduce(0) { $0 + (counts[$1] ?? 0) }
        let weightSum = Double(big.reduce(0) { $0 + $1.weight })
        var lagging: MuscleGroup? = nil
        if bigTotal >= 12 {
            lagging = big.map { g in (g, (Double(counts[g] ?? 0) / Double(bigTotal)) / (Double(g.weight) / weightSum)) }
                .filter { $0.1 < 0.5 }
                .min { $0.1 < $1.1 }?.0
        }
        return MuscleBalance(slices: slices, total: total, lagging: lagging)
    }
}

/// The weekly goal ring: workouts this calendar week (Monday start) against the user's days per week.
public struct WeekGoal: Hashable, Sendable {
    public let workouts: Int
    public let target: Int
    public let sets: Int

    public var progress: Double { target <= 0 ? 0 : min(1, Double(workouts) / Double(target)) }
    public var done: Bool { workouts >= target }

    public static func compute(_ sets: [LoggedSet], daysPerWeek: Int, now: Int64, timeZone: TimeZone = .current) -> WeekGoal {
        let monday = weekStart(now, timeZone: timeZone)
        let week = sets.filter { $0.startedAt >= monday && $0.startedAt <= now }
        return WeekGoal(workouts: Set(week.map(\.workoutId)).count, target: min(7, max(1, daysPerWeek)), sets: week.count)
    }

    /// Monday 00:00 of the week containing `now`, in ms.
    public static func weekStart(_ now: Int64, timeZone: TimeZone = .current) -> Int64 {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = timeZone
        let d = Date(timeIntervalSince1970: Double(now) / 1000)
        let start = cal.dateInterval(of: .weekOfYear, for: d)?.start ?? d
        return Int64(start.timeIntervalSince1970 * 1000)
    }
}
