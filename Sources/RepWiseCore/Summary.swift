import Foundation

/// XP and levels (mirror of Android's Summary.kt): every finished workout counts. Derived from history.
public enum Xp {
    public static let perWorkout = 50
    public static let perSet = 5
    public static let maxSetXp = 150
    public static let perRecord = 25

    public struct Level: Equatable, Sendable {
        public let level: Int
        public let total: Int
        public let into: Int
        public let needed: Int
        public var fraction: Double { needed <= 0 ? 1 : Double(into) / Double(needed) }
    }

    public static func forWorkout(sets: Int, records: Int = 0) -> Int {
        sets <= 0 ? 0 : perWorkout + min(sets * perSet, maxSetXp) + records * perRecord
    }

    /// XP needed to reach `level` (1 = 0, 2 = 200, 3 = 600, 4 = 1200 …).
    public static func threshold(_ level: Int) -> Int { 100 * level * (level - 1) }

    public static func level(_ total: Int) -> Level {
        var l = 1
        while threshold(l + 1) <= total { l += 1 }
        return Level(level: l, total: total, into: total - threshold(l), needed: threshold(l + 1) - threshold(l))
    }

    public static func fromHistory(_ sets: [LoggedSet]) -> Int {
        var count: [Int64: Int] = [:]
        for s in sets where s.reps > 0 { count[s.workoutId, default: 0] += 1 }
        return count.values.reduce(0) { $0 + forWorkout(sets: $1) }
    }
}

/// The facts behind the post-workout summary; the app turns them into sentences.
public struct WorkoutFacts: Sendable {
    public let sets: Int
    public let volumeKg: Double
    public let previousVolumeKg: Double?
    public let topMuscles: [Muscle]
    public let xpGained: Int
    public let levelBefore: Xp.Level
    public let levelAfter: Xp.Level
    /// Sets per muscle, most first (top 3), for the muscle bar on posts.
    public var muscleSets: [(Muscle, Int)] = []
    public var changePct: Int? {
        guard let p = previousVolumeKg, p > 0, volumeKg > 0 else { return nil }
        return Int(((volumeKg - p) / p * 100).rounded())
    }
    public var leveledUp: Bool { levelAfter.level > levelBefore.level }
}

public enum WorkoutSummary {
    public static func compute(workout: [LoggedSet], history: [LoggedSet], infos: [Int64: ExerciseInfo], records: Int) -> WorkoutFacts {
        let done = workout.filter { $0.reps > 0 }
        var volume = 0.0
        for s in done { volume += s.weightKg * Double(s.reps) }
        let mine = Set(done.map(\.exerciseId))
        let today = done.first?.workoutId
        var byWorkout: [Int64: [LoggedSet]] = [:]
        for s in history where s.reps > 0 && s.workoutId != today { byWorkout[s.workoutId, default: []].append(s) }
        var previous: [LoggedSet]?
        for w in byWorkout.values {
            let ids = Set(w.map(\.exerciseId))
            guard !mine.isEmpty, ids.intersection(mine).count * 2 >= mine.count else { continue }
            if previous == nil || w[0].startedAt > previous![0].startedAt { previous = w }
        }
        var prevVolume: Double?
        if let previous {
            var v = 0.0
            for s in previous { v += s.weightKg * Double(s.reps) }
            prevVolume = v
        }
        var counts: [Muscle: Int] = [:]
        for s in done { if let m = infos[s.exerciseId]?.muscle { counts[m, default: 0] += 1 } }
        let order = Muscle.allCases
        let sorted = counts.sorted { $0.value != $1.value ? $0.value > $1.value : order.firstIndex(of: $0.key)! < order.firstIndex(of: $1.key)! }
        let muscles = sorted.prefix(2).map(\.key)
        let before = Xp.fromHistory(history)
        let gained = Xp.forWorkout(sets: done.count, records: records)
        var facts = WorkoutFacts(sets: done.count, volumeKg: volume, previousVolumeKg: prevVolume, topMuscles: Array(muscles),
                                 xpGained: gained, levelBefore: Xp.level(before), levelAfter: Xp.level(before + gained))
        facts.muscleSets = sorted.prefix(3).map { ($0.key, $0.value) }
        return facts
    }
}
