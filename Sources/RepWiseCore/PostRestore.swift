import Foundation

/// Rebuilds workouts from your own posts, for when a workout is gone from the phone but its post still exists
/// (for example after reinstalling before it was backed up). A post keeps, for each exercise, the name, how many
/// sets and the best set, so the rebuilt workout has the right exercises and number of sets, each at the best
/// set's weight. It goes through the normal backup merge: workouts already in your history are never doubled.
/// Same rules as Android engine/PostRestore.kt.
public enum PostRestore {
    public struct PostExercise: Equatable, Sendable {
        public var name: String, sets: Int, reps: Int?, best: String
        public init(name: String, sets: Int, reps: Int?, best: String) { self.name = name; self.sets = sets; self.reps = reps; self.best = best }
    }
    public struct PostWorkout: Equatable, Sendable {
        public var startedAt: Int64, minutes: Int, title: String, exercises: [PostExercise]
        public init(startedAt: Int64, minutes: Int, title: String, exercises: [PostExercise]) {
            self.startedAt = startedAt; self.minutes = minutes; self.title = title; self.exercises = exercises
        }
    }
    public struct Best: Equatable, Sendable { public let kg: Double, reps: Int }

    /// "49.9 kg × 10", "12 reps" or "45 s" (timed: seconds are kept as reps, as when logging).
    public static func parseBest(_ s: String) -> Best? {
        let t = s.replacingOccurrences(of: "×", with: "x").replacingOccurrences(of: ",", with: ".").lowercased()
            .trimmingCharacters(in: .whitespaces)
        let parts = t.split(separator: " ").map(String.init)
        // Newer posts are written in the poster's unit ("115 lb × 10").
        if parts.count == 4, parts[1] == "kg" || parts[1] == "lb", parts[2] == "x", let v = Double(parts[0]), let r = Int(parts[3]),
           v.isFinite, r > 0, r <= 100 {
            let kg = parts[1] == "lb" ? v * Units.kgPerLb : v
            if kg > 0, kg < 1000 { return Best(kg: kg, reps: r) }
        }
        if parts.count == 2, (parts[1] == "reps" || parts[1] == "s"), let r = Int(parts[0]), r > 0, r <= 3600 {
            return Best(kg: 0, reps: r)
        }
        return nil
    }

    /// Posts whose workout isn't on the phone (matched by start time).
    public static func missing(_ posts: [PostWorkout], existingStarts: Set<Int64>) -> [PostWorkout] {
        var seen = Set<Int64>()
        return posts.filter { !existingStarts.contains($0.startedAt) && seen.insert($0.startedAt).inserted && !$0.exercises.isEmpty }
            .sorted { $0.startedAt < $1.startedAt }
    }

    /// The posts as an import: the best set first, then the other sets at the same weight and the usual reps.
    public static func toImport(_ posts: [PostWorkout]) -> CsvImport.Parsed {
        var names: [String] = []
        var seen = Set<String>()
        let workouts = posts.compactMap { p -> CsvImport.ImportedWorkout? in
            var sets: [CsvImport.ImportedSet] = []
            for e in p.exercises.prefix(20) {
                let name = e.name.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty, let b = parseBest(e.best) else { continue }
                let n = min(max(e.sets, 1), 20)
                let usual = min(e.reps.map { max($0, 1) } ?? b.reps, b.reps)
                sets.append(CsvImport.ImportedSet(exercise: name, weight: b.kg, reps: b.reps, rir: nil))
                for _ in 1..<n { sets.append(CsvImport.ImportedSet(exercise: name, weight: b.kg, reps: usual, rir: nil)) }
                if seen.insert(name.lowercased()).inserted { names.append(name) }
            }
            if sets.isEmpty { return nil }
            let minutes = min(max(p.minutes, 1), 600)
            return CsvImport.ImportedWorkout(startedAt: p.startedAt, finishedAt: p.startedAt + Int64(minutes) * 60_000,
                                             title: String(p.title.prefix(80)), sets: sets)
        }
        return CsvImport.Parsed(source: .ironcue, workouts: workouts, exercises: names, lbs: false, skippedRows: 0)
    }
}

extension RepWiseStore {
    /// Of these posts, the ones whose workout isn't in your history.
    public func postsMissingFromHistory(_ posts: [PostRestore.PostWorkout]) -> [PostRestore.PostWorkout] {
        PostRestore.missing(posts, existingStarts: Set(data.workouts.map(\.startedAt)))
    }

    /// Adds the missing ones to your history. Returns how many were added.
    @discardableResult
    public func restoreFromPosts(_ posts: [PostRestore.PostWorkout]) -> Int {
        let missing = postsMissingFromHistory(posts)
        if missing.isEmpty { return 0 }
        let parsed = PostRestore.toImport(missing)
        var known = Set<String>()
        for e in ExerciseCatalog.library() { known.insert(e.name.lowercased()) }
        for e in data.customExercises { known.insert(e.name.lowercased()) }
        var mapping: [String: String?] = [:]
        for n in parsed.exercises where known.contains(n.lowercased()) { mapping[n] = n }
        return importCsv(parsed, mapping: mapping, lbs: false)
    }
}
