import Foundation

/// The muscle tabs in the exercise picker: a few big groups instead of ten muscles.
public enum MuscleTab: String, CaseIterable, Sendable, Identifiable {
    case all, chest, back, shoulders, arms, legs, core
    public var id: String { rawValue }

    public var muscles: Set<Muscle> {
        switch self {
        case .all: return []
        case .chest: return [.chest]
        case .back: return [.back]
        case .shoulders: return [.shoulders]
        case .arms: return [.biceps, .triceps]
        case .legs: return [.quads, .hamstrings, .glutes, .calves]
        case .core: return [.core]
        }
    }

    public var label: String {
        switch self {
        case .all: return tr("All")
        case .chest: return tr("Chest")
        case .back: return tr("Back")
        case .shoulders: return tr("Shoulders")
        case .arms: return tr("Arms")
        case .legs: return tr("Legs")
        case .core: return tr("Core")
        }
    }

    public func matches(_ m: Muscle) -> Bool { self == .all || muscles.contains(m) }
    public static func of(_ m: Muscle) -> MuscleTab { allCases.first { $0 != .all && $0.muscles.contains(m) } ?? .all }
}

extension ExerciseSearch {
    /// Same as `filter`, with a muscle tab (several muscles) and any number of equipment kinds (empty = any).
    public static func filterMany(_ exercises: [ExerciseInfo], query: String, tab: MuscleTab, gears: Set<Gear>, myGym: Equipment?) -> [ExerciseInfo] {
        filter(exercises, query: query, muscle: nil, gear: nil, myGym: myGym)
            .filter { tab.matches($0.muscle) && (gears.isEmpty || gears.contains($0.gear)) }
    }
}

/// What you've done with each exercise, for the picker cards: how often, the top of each recent workout (weight, or
/// reps when there's no weight) and your best set last time.
public struct ExerciseTrend: Sendable, Equatable {
    public let workouts: Int
    public let tops: [Double]
    public let last: LoggedSet
    public let lastAt: Int64
}

public enum ExerciseTrends {
    /// `keep`: how many recent workouts go into the little trend line.
    public static func compute(_ sets: [LoggedSet], keep: Int = 6) -> [Int64: ExerciseTrend] {
        var out: [Int64: ExerciseTrend] = [:]
        for (ex, rows) in Dictionary(grouping: sets.filter { $0.reps > 0 }, by: \.exerciseId) {
            let byWorkout = Dictionary(grouping: rows, by: \.workoutId).values
                .sorted { ($0.map(\.startedAt).min() ?? 0) < ($1.map(\.startedAt).min() ?? 0) }
            let weighted = rows.contains { $0.weightKg > 0 }
            let tops = byWorkout.suffix(keep).map { w in weighted ? (w.map(\.weightKg).max() ?? 0) : Double(w.map(\.reps).max() ?? 0) }
            guard let lastW = byWorkout.last,
                  let best = lastW.max(by: { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }) else { continue }
            out[ex] = ExerciseTrend(workouts: byWorkout.count, tops: Array(tops), last: best, lastAt: lastW.map(\.startedAt).min() ?? 0)
        }
        return out
    }

    /// Exercises you do often, most first (at least 2 workouts), for "You do these often".
    public static func often(_ trends: [Int64: ExerciseTrend], limit: Int = 8) -> [Int64] {
        trends.filter { $0.value.workouts >= 2 }
            .sorted { a, b in a.value.workouts != b.value.workouts ? a.value.workouts > b.value.workouts : a.value.lastAt > b.value.lastAt }
            .prefix(limit).map(\.key)
    }
}

/// What the exercise page's progress chart shows.
public enum ProgressMetric: String, CaseIterable, Sendable { case heaviest, estMax, volume, reps }

public enum ExerciseProgress {
    /// One value per workout, oldest first, for the chosen metric (workouts without that value are skipped).
    public static func series(_ days: [ExerciseDay], _ metric: ProgressMetric) -> [E1rmPoint] {
        days.sorted { $0.at < $1.at }.compactMap { d in
            let v: Double
            switch metric {
            case .heaviest: v = d.sets.map(\.weightKg).max() ?? 0
            case .estMax: v = d.bestMaxKg
            case .volume: v = d.volumeKg
            case .reps: v = Double(d.sets.map(\.reps).max() ?? 0)
            }
            return v > 0 ? E1rmPoint(d.at, v) : nil
        }
    }

    /// Workouts that set a record: a new best estimated max (or, with no weight, more reps than ever before). The
    /// first workout is never marked (there's nothing to beat yet).
    public static func recordWorkouts(_ days: [ExerciseDay]) -> Set<Int64> {
        let sorted = days.sorted { $0.at < $1.at }
        let weighted = sorted.contains { d in d.sets.contains { $0.weightKg > 0 } }
        var best: Double?
        var out: Set<Int64> = []
        for d in sorted {
            let v = weighted ? d.bestMaxKg : Double(d.sets.map(\.reps).max() ?? 0)
            if let b = best, v > b + 1e-9 { out.insert(d.workoutId) }
            if best == nil || v > best! { best = v }
        }
        return out
    }
}
