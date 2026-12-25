import Foundation

/// One of your own exercises that is really one of ours (it was imported before our list had it).
public struct JoinOffer: Identifiable, Hashable, Sendable {
    public let mine: ExerciseInfo
    public let ours: ExerciseInfo
    /// Sets you logged with it.
    public let sets: Int
    public var id: Int64 { mine.id }
}

/// What was moved from your exercise to ours, so it can be put back exactly.
public struct JoinedExercise: Codable, Hashable, Sendable {
    public var mine: ExerciseInfo
    public var ours: Int64
    public var setIds: [Int64]
    public var noteWorkouts: [Int64]
    public var feedbackAt: [Int64]
    /// "routine id:position".
    public var routineSpots: [String]
    public var goal: StrengthGoal?
}

extension RepWiseStore {
    /// Your own exercises that match one of ours. Not during a workout, so nothing changes under your hands.
    public var joinOffers: [JoinOffer] {
        guard activeWorkout == nil else { return [] }
        return data.customExercises.compactMap { mine in
            guard let name = CsvImport.match(mine.name), let ours = catalog.first(where: { $0.name == name }), ours.id != mine.id else { return nil }
            let n = data.workouts.reduce(0) { $0 + $1.sets.filter { $0.exerciseId == mine.id && $0.completed }.count }
            var shown = ours
            shown.name = tr(ours.name)
            return JoinOffer(mine: mine, ours: shown, sets: n)
        }
    }

    /// Your name → our name, for every joined exercise.
    var joinedNames: [String: String] {
        var m: [String: String] = [:]
        for j in data.joined { if let o = catalog.first(where: { $0.id == j.ours }) { m[j.mine.name] = o.name } }
        return m
    }

    /// How many of your exercises are joined (for Undo).
    public var joinedCount: Int { data.joined.count }

    /// Moves everything logged with these exercises to ours. Weights, reps and dates stay exactly the same.
    public func join(_ ids: Set<Int64>) {
        for o in joinOffers where ids.contains(o.mine.id) {
            let from = o.mine.id, to = o.ours.id
            var log = JoinedExercise(mine: o.mine, ours: to, setIds: [], noteWorkouts: [], feedbackAt: [], routineSpots: [], goal: nil)
            for w in data.workouts.indices {
                for i in data.workouts[w].sets.indices where data.workouts[w].sets[i].exerciseId == from {
                    data.workouts[w].sets[i].exerciseId = to
                    log.setIds.append(data.workouts[w].sets[i].id)
                }
                if let note = data.workouts[w].notes[from], data.workouts[w].notes[to] == nil {
                    data.workouts[w].notes[to] = note
                    data.workouts[w].notes[from] = nil
                    log.noteWorkouts.append(data.workouts[w].id)
                }
            }
            for i in data.feedback.indices where data.feedback[i].exerciseId == from {
                data.feedback[i].exerciseId = to
                log.feedbackAt.append(data.feedback[i].at)
            }
            for r in data.routines.indices {
                for i in data.routines[r].items.indices where data.routines[r].items[i].exerciseId == from {
                    data.routines[r].items[i].exerciseId = to
                    log.routineSpots.append("\(data.routines[r].id):\(i)")
                }
            }
            if let g = data.goals.firstIndex(where: { $0.exerciseId == from }) {
                log.goal = data.goals[g]
                if data.goals.contains(where: { $0.exerciseId == to }) { data.goals.remove(at: g) } else { data.goals[g].exerciseId = to }
            }
            data.upNext = data.upNext.map { $0 == from ? to : $0 }
            data.customExercises.removeAll { $0.id == from }
            data.joined.append(log)
        }
        save()
    }

    /// Puts every joined exercise back the way it was. Sets logged since then stay with our exercise.
    public func undoJoin() {
        guard activeWorkout == nil else { return }
        for j in data.joined.reversed() {
            let sets = Set(j.setIds), notes = Set(j.noteWorkouts), felt = Set(j.feedbackAt), spots = Set(j.routineSpots)
            data.customExercises.append(j.mine)
            for w in data.workouts.indices {
                for i in data.workouts[w].sets.indices where data.workouts[w].sets[i].exerciseId == j.ours && sets.contains(data.workouts[w].sets[i].id) {
                    data.workouts[w].sets[i].exerciseId = j.mine.id
                }
                if notes.contains(data.workouts[w].id), let note = data.workouts[w].notes[j.ours] {
                    data.workouts[w].notes[j.mine.id] = note
                    data.workouts[w].notes[j.ours] = nil
                }
            }
            for i in data.feedback.indices where data.feedback[i].exerciseId == j.ours && felt.contains(data.feedback[i].at) {
                data.feedback[i].exerciseId = j.mine.id
            }
            for r in data.routines.indices {
                for i in data.routines[r].items.indices
                where data.routines[r].items[i].exerciseId == j.ours && spots.contains("\(data.routines[r].id):\(i)") {
                    data.routines[r].items[i].exerciseId = j.mine.id
                }
            }
            if let g = j.goal {
                data.goals.removeAll { $0.exerciseId == j.ours && $0.createdAt == g.createdAt }
                data.goals.append(g)
            }
        }
        data.joined = []
        save()
    }
}
