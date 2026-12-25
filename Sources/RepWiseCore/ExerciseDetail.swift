import Foundation

/// Everything the exercise page shows about your history with one exercise (mirror of Android's ExerciseDetail.kt).
public struct ExerciseStats: Sendable {
    public let sessions: [ExerciseDay]
    /// Best estimated max (kg), 0 for bodyweight-only.
    public let bestMaxKg: Double
    public let heaviest: LoggedSet?
    public let mostReps: LoggedSet?
    public let totalVolumeKg: Double
    public let totalSets: Int
    /// Best estimated max per session, oldest first.
    public let maxSeries: [E1rmPoint]
    /// Heaviest weight for each rep count you've done (from RECORD_REPS), fewest reps first.
    public let repRecords: [LoggedSet]
    public var bodyweightOnly: Bool { heaviest == nil }
}

public struct ExerciseDay: Sendable, Identifiable {
    public let workoutId: Int64
    public let at: Int64
    public let sets: [LoggedSet]
    public var id: Int64 { workoutId }
    public var volumeKg: Double { sets.reduce(0) { $0 + $1.weightKg * Double($1.reps) } }
    public var bestMaxKg: Double { sets.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, nil) }.max() ?? 0 }
}

public enum ExerciseDetail {
    public static let recordReps = [1, 3, 5, 8, 10, 12, 15]

    public static func compute(_ sets: [LoggedSet], exerciseId: Int64) -> ExerciseStats {
        let mine = sets.filter { $0.exerciseId == exerciseId && $0.reps > 0 }
        var byWorkout: [Int64: [LoggedSet]] = [:]
        var order: [Int64] = []
        for s in mine {
            if byWorkout[s.workoutId] == nil { order.append(s.workoutId) }
            byWorkout[s.workoutId, default: []].append(s)
        }
        let days = order.map { ExerciseDay(workoutId: $0, at: byWorkout[$0]![0].startedAt, sets: byWorkout[$0]!) }
            .sorted { $0.at < $1.at }
        let weighted = mine.filter { $0.weightKg > 0 }
        let series = days.compactMap { d -> E1rmPoint? in d.bestMaxKg > 0 ? E1rmPoint(d.at, d.bestMaxKg) : nil }
        var records: [LoggedSet] = []
        for r in recordReps {
            if let best = weighted.filter({ $0.reps == r }).max(by: { $0.weightKg != $1.weightKg ? $0.weightKg < $1.weightKg : $0.startedAt > $1.startedAt }) {
                records.append(best)
            }
        }
        let heaviest = weighted.max { $0.weightKg != $1.weightKg ? $0.weightKg < $1.weightKg : $0.reps < $1.reps }
        let mostReps = mine.max { $0.reps != $1.reps ? $0.reps < $1.reps : $0.weightKg < $1.weightKg }
        var volume = 0.0
        for s in weighted { volume += s.weightKg * Double(s.reps) }
        return ExerciseStats(
            sessions: days.reversed(),
            bestMaxKg: series.map(\.value).max() ?? 0,
            heaviest: heaviest,
            mostReps: mostReps,
            totalVolumeKg: volume,
            totalSets: mine.count,
            maxSeries: series,
            repRecords: records
        )
    }

    /// Points in the last `days` days (nil = all).
    public static func window(_ series: [E1rmPoint], now: Int64, days: Int?) -> [E1rmPoint] {
        guard let days else { return series }
        let from = now - Int64(days) * 86_400_000
        return series.filter { $0.timestamp >= from }
    }
}

/// Adjusting the rest of an exercise during the workout from the set just logged (mirror of InSession.kt).
/// The first set of a new exercise is a "find your weight" set.
public enum InSession {
    public static let maxUp = 0.10
    public static let maxUpFinding = 0.30
    public static let maxDown = 0.25

    public static func nextWeight(loggedKg: Double, loggedReps: Int, loggedRir: Int?, targetReps: Int, targetRir: Int,
                                  plannedKg: Double, step: Double, finding: Bool) -> Double? {
        guard loggedKg > 0, plannedKg > 0, targetReps > 0, step > 0 else { return nil }
        let rir = loggedRir ?? (loggedReps >= targetReps ? targetRir : 0)
        if loggedReps <= 0 { return roundDown(min(loggedKg, plannedKg) * (1 - maxDown), step) } // not one rep: lighter than whatever was tried
        let capable = ProgressionEngine.e1rm(loggedKg, loggedReps, min(rir, 5))
        var next = capable / (1.0 + Double(targetReps + targetRir) / 30.0)
        // "3+ left" on a find-your-weight set: clearly light, but we don't know how light. Go up 20%.
        if finding && rir >= 3 && loggedReps >= targetReps { next = max(next, plannedKg * 1.2) }
        let up = finding ? maxUpFinding : maxUp
        // Limits are from what you actually lifted, not from the coach's number: if you went heavier than suggested,
        // that's the weight you proved.
        next = min(max(next, loggedKg * (1 - maxDown)), loggedKg * (1 + up))
        // You chose more than suggested and it went at least as planned: the next sets never drop below it.
        if loggedKg > plannedKg && loggedReps >= targetReps && rir >= targetRir { next = max(next, loggedKg) }
        next = roundDown(next, step)
        // You chose your own weight (a full step from the coach's): the rest never goes back below what you used, whatever the reps
        // were. (A set with no reps at all still lowers, above.) Going up from what you lifted is still allowed. Same as Android.
        if abs(loggedKg - plannedKg) >= step - 1e-6 && next < loggedKg { next = roundDown(loggedKg, step) }
        // The remaining sets are still at the coach's weight: change them only for at least one full step.
        if abs(next - plannedKg) < step - 1e-6 { return nil }
        return next
    }

    public enum Why: Sendable { case lower, sameAsYours, higher, found }

    /// What to tell you about the new weight, measured against what you just lifted. Same as Android.
    public static func why(nextKg: Double, loggedKg: Double, finding: Bool) -> Why {
        if finding { return .found }
        if nextKg < loggedKg - 1e-6 { return .lower }
        if nextKg > loggedKg + 1e-6 { return .higher }
        return .sameAsYours
    }

    private static func roundDown(_ kg: Double, _ step: Double) -> Double {
        (Foundation.floor(kg / step + 1e-6) * step * 100).rounded() / 100
    }
}
