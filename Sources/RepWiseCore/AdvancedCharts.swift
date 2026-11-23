import Foundation

/// Pro "Advanced charts": the numbers behind the chart picker, rep-max table, weekly sets per muscle
/// and the training calendar. Same rules as Android AdvancedCharts.kt. The basic estimated-max chart stays free.
public enum ChartMetric: String, CaseIterable, Sendable {
    case estimatedMax, heaviest, mostReps, volume

    public var label: String {
        switch self {
        case .estimatedMax: return tr("Est. max")
        case .heaviest: return tr("Heaviest")
        case .mostReps: return tr("Most reps")
        case .volume: return tr("Volume")
        }
    }

    /// Whether the values are weights (shown in kg/lb) or plain counts.
    public var isWeight: Bool { self != .mostReps }
}

public enum ChartRange: String, CaseIterable, Sendable {
    case month, quarter, year, all

    public var label: String {
        switch self {
        case .month: return tr("1M")
        case .quarter: return tr("3M")
        case .year: return tr("1Y")
        case .all: return tr("All")
        }
    }

    public var days: Int? {
        switch self {
        case .month: return 30
        case .quarter: return 91
        case .year: return 365
        case .all: return nil
        }
    }
}

public struct ChartPoint: Hashable, Sendable {
    public let timestamp: Int64
    public let value: Double
    public init(_ timestamp: Int64, _ value: Double) {
        self.timestamp = timestamp
        self.value = value
    }
}

public struct RepMax: Hashable, Sendable {
    public let reps: Int
    public let kg: Double
}

public enum AdvancedCharts {
    static let dayMs: Int64 = 86_400_000

    /// One point per session of the exercise, oldest first, inside the range.
    public static func series(_ sets: [LoggedSet], exerciseId: Int64, metric: ChartMetric, range: ChartRange, now: Int64) -> [ChartPoint] {
        let from = range.days.map { now - Int64($0) * dayMs } ?? Int64.min
        let rows = sets.filter { $0.exerciseId == exerciseId && $0.startedAt >= from }
        let byWorkout = Dictionary(grouping: rows, by: \.workoutId)
        return byWorkout.values.compactMap { r -> ChartPoint? in
            let v: Double
            switch metric {
            case .estimatedMax: v = r.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max() ?? 0
            case .heaviest: v = r.map(\.weightKg).max() ?? 0
            case .mostReps: v = Double(r.map(\.reps).max() ?? 0)
            case .volume: v = r.reduce(0) { $0 + $1.weightKg * Double($1.reps) }
            }
            return v > 0 ? ChartPoint(r[0].startedAt, v) : nil
        }
        .sorted { $0.timestamp < $1.timestamp }
    }

    /// Estimated 1, 3, 5, 8 and 10-rep maxes from the best estimated max of the last 90 days (all time if none).
    public static func repMaxes(_ sets: [LoggedSet], exerciseId: Int64, now: Int64) -> [RepMax] {
        let rows = sets.filter { $0.exerciseId == exerciseId && $0.weightKg > 0 }
        let recent = rows.filter { $0.startedAt >= now - 90 * dayMs }
        let best = (recent.isEmpty ? rows : recent).map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max() ?? 0
        guard best > 0 else { return [] }
        return [1, 3, 5, 8, 10].map { n in RepMax(reps: n, kg: n == 1 ? best : best / (1 + Double(n) / 30)) }
    }

    /// Completed sets per week for one muscle, `weeks` weeks ending now (oldest first). Timestamp = week start.
    public static func weeklySets(_ sets: [LoggedSet], exercises: [ExerciseInfo], muscle: Muscle, weeks: Int = 12, now: Int64) -> [ChartPoint] {
        let ids = Set(exercises.filter { $0.muscle == muscle }.map(\.id))
        let start = now - Int64(weeks) * 7 * dayMs
        var counts = Array(repeating: 0, count: weeks)
        for s in sets where ids.contains(s.exerciseId) && s.startedAt >= start && s.startedAt < now {
            let i = Int((s.startedAt - start) / (7 * dayMs))
            if i >= 0 && i < weeks { counts[i] += 1 }
        }
        return counts.enumerated().map { ChartPoint(start + Int64($0.offset) * 7 * dayMs, Double($0.element)) }
    }

    /// Training calendar: `weeks` columns of Monday–Sunday, ending with the current week.
    /// Each value is the number of workouts that day; -1 marks days after today.
    public static func calendar(_ sets: [LoggedSet], weeks: Int = 16, now: Int64, calendar cal: Calendar = .current) -> (firstDay: Date, days: [Int]) {
        var c = cal
        c.firstWeekday = 2   // Monday
        let today = c.startOfDay(for: Date(timeIntervalSince1970: Double(now) / 1000))
        let weekStart = c.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let first = c.date(byAdding: .day, value: -7 * (weeks - 1), to: weekStart) ?? weekStart
        var perDay: [Int: Set<Int64>] = [:]
        for s in sets {
            let d = c.startOfDay(for: Date(timeIntervalSince1970: Double(s.startedAt) / 1000))
            guard let i = c.dateComponents([.day], from: first, to: d).day, i >= 0, i < weeks * 7 else { continue }
            perDay[i, default: []].insert(s.workoutId)
        }
        let todayIndex = c.dateComponents([.day], from: first, to: today).day ?? 0
        let days = (0..<(weeks * 7)).map { i in i > todayIndex ? -1 : (perDay[i]?.count ?? 0) }
        return (first, days)
    }
}
