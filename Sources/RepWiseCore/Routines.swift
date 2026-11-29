import Foundation

/// "Your own programs" (free): routines you build from any exercises, with your own sets and reps.
/// Starting one creates a normal workout; the coach fills in the weights from your history and re-fits
/// them to the reps you chose, so they keep moving as you get stronger.
/// Same rules as Android Routines.kt.
public struct RoutineItem: Codable, Hashable, Sendable {
    public var exerciseId: Int64
    public var sets: Int
    public var reps: Int
    public init(exerciseId: Int64, sets: Int = 3, reps: Int = 10) {
        self.exerciseId = exerciseId
        self.sets = sets
        self.reps = reps
    }
}

public struct Routine: Codable, Hashable, Identifiable, Sendable {
    public var id: Int64
    public var name: String
    public var items: [RoutineItem]
    public init(id: Int64 = 0, name: String = "", items: [RoutineItem] = []) {
        self.id = id
        self.name = name
        self.items = items
    }

    public static let maxItems = 12
    public static let setRange = 1...10
    public static let repRange = 1...50
    /// Free users can keep this many programs; Pro is unlimited.
    public static let freeLimit = 3

    /// Whether a new program can be created. Existing ones always stay usable.
    public static func canCreate(count: Int, pro: Bool) -> Bool { pro || count < freeLimit }

    /// The coach's weight is for its own rep target; re-fit it to the reps in the program using the
    /// same estimated-max rule as the rest of the app (heavier for fewer reps, lighter for more).
    public static func weightForReps(_ weightKg: Double?, coachReps: Int?, programReps: Int, stepKg: Double) -> Double? {
        guard let w = weightKg, w > 0, let c = coachReps, c > 0, c != programReps else { return weightKg }
        let max = w * (1 + Double(c) / 30)
        return ProgressionEngine.roundTo(max / (1 + Double(programReps) / 30), stepKg)
    }
}

extension RepWiseStore {
    public var routines: [Routine] { data.routines }

    /// Saves (creates when id == 0). Returns nil, or a message for the user.
    @discardableResult
    public func saveRoutine(_ r: Routine) -> String? {
        let name = r.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return tr("Give your program a name.") }
        let known = Set(exercises.map(\.id))
        let items = r.items.filter { known.contains($0.exerciseId) }.prefix(Routine.maxItems).map {
            RoutineItem(exerciseId: $0.exerciseId,
                        sets: min(max($0.sets, Routine.setRange.lowerBound), Routine.setRange.upperBound),
                        reps: min(max($0.reps, Routine.repRange.lowerBound), Routine.repRange.upperBound))
        }
        if items.isEmpty { return tr("Add at least one exercise.") }
        var clean = Routine(id: r.id, name: String(name.prefix(40)), items: Array(items))
        if let i = data.routines.firstIndex(where: { $0.id == r.id && r.id != 0 }) {
            data.routines[i] = clean
        } else {
            // A time-based id, unique across phones (same as Android), so backups can match routines.
            var id = clock()
            while data.routines.contains(where: { $0.id == id }) { id += 1 }
            clean.id = id
            data.routines.append(clean)
        }
        save()
        return nil
    }

    public func deleteRoutine(_ id: Int64) {
        tombstone(BackupMerge.routineKey(id))
        data.routines.removeAll { $0.id == id }
        save()
    }

    /// Starts a workout from a routine: your sets and reps, the coach's weights. Returns the workout id.
    @discardableResult
    public func startRoutine(_ r: Routine) -> Int64? {
        guard activeWorkout == nil, !r.items.isEmpty else { return activeWorkout?.id }
        let id = startEmpty()
        if let i = data.workouts.firstIndex(where: { $0.id == id }) { data.workouts[i].title = r.name }
        for item in r.items {
            guard let ex = exercise(item.exerciseId) else { continue }
            addExercise(item.exerciseId)
            guard let wi = data.workouts.firstIndex(where: { $0.id == id }),
                  let order = data.workouts[wi].sets.map(\.order).max() else { continue }
            let template = data.workouts[wi].sets.filter { $0.order == order }.min { $0.index < $1.index }
            let weight = Routine.weightForReps(template?.targetWeightKg, coachReps: template?.targetReps, programReps: item.reps,
                                               stepKg: ProgressionEngine.stepOf(ex))
            data.workouts[wi].sets.removeAll { $0.order == order }
            for k in 0..<item.sets {
                data.workouts[wi].sets.append(WorkoutSet(
                    id: newId(), exerciseId: item.exerciseId, order: order, index: k, weightKg: weight ?? 0, reps: item.reps,
                    rir: nil, completed: false, targetWeightKg: weight, targetReps: item.reps,
                    targetRir: template?.targetRir ?? 2, supersetGroup: nil))
            }
        }
        save()
        return id
    }
}
