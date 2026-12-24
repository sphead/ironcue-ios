import Foundation

// The "ironcue-backup" format (v1), shared with Android (shared/backup-format.md in the Android repo),
// and the rules for merging a backup from the server into what's on this phone.
// Same rules as Android engine/BackupMerge.kt and sync/BackupCodec.kt.
//
// Records are matched by natural keys that are the same on every phone: a workout by its start time
// (ms), a body entry by metric + time, feedback by exercise + time, a routine by its id, an exercise
// by its English name. Deletions travel as tombstones ("w:<startedAt>", "b:<metric>:<takenAt>",
// "r:<id>") so a workout deleted on one phone doesn't come back from another.
// Merging only ever adds missing records and applies deletions; it never overwrites a record that
// exists on both sides (the phone's own copy wins).

public struct BExercise: Equatable, Sendable {
    public var name: String, muscle: String, equip: String, compound: Bool, incrementKg: Double, custom: Bool
}

public struct BSet: Equatable, Sendable {
    public var exercise: String, order: Int, index: Int, weightKg: Double, reps: Int, rir: Int?, completed: Bool
    public var targetWeightKg: Double?, targetReps: Int?, targetRir: Int?, superset: Int?
    public var drop: Bool = false
}

public struct BNote: Equatable, Sendable { public var exercise: String, text: String }

public struct BWorkout: Equatable, Sendable {
    public var startedAt: Int64, finishedAt: Int64?, title: String, sets: [BSet], notes: [BNote]
}

public struct BBody: Equatable, Sendable { public var metric: String, value: Double, takenAt: Int64 }

public struct BFeedback: Equatable, Sendable { public var exercise: String, kind: String, createdAt: Int64 }

public struct BRoutineItem: Equatable, Sendable { public var exercise: String, sets: Int, reps: Int }

public struct BRoutine: Equatable, Sendable { public var id: Int64, name: String, items: [BRoutineItem] }

public struct BProfile: Equatable, Sendable {
    public var goal: String, experience: String, daysPerWeek: Int, equipment: String
    public var bodyweightKg: Double?, sessionMinutes: Int?, useLbs: Bool, sex: String?, age: Int?
    public var displayName: String?, createdAt: Int64?
}

/// The Ironcue program you follow, and your one-time program trial (first 5 workouts).
public struct BProgram: Equatable, Sendable { public var id: String, daysPerWeek: Int, startedAt: Int64, completed: Int, together: Bool }

public struct BTrial: Equatable, Sendable {
    public var programId: String, startedAt: Int64, workouts: Int = 0
    public init(programId: String, startedAt: Int64, workouts: Int = 0) { self.programId = programId; self.startedAt = startedAt; self.workouts = workouts }
}

public struct Backup: Equatable, Sendable {
    public var createdAt: Int64
    public var platform: String
    public var profile: BProfile?
    public var exercises: [BExercise]
    public var workouts: [BWorkout]
    public var body: [BBody]
    public var feedback: [BFeedback]
    public var routines: [BRoutine]
    public var deleted: Set<String>
    public var program: BProgram? = nil
    public var trial: BTrial? = nil
    /// Finished programs' pieces.
    public var shelf: [ShelfPiece] = []

    public static let format = "ironcue-backup"
    public static let formatVersion = 1
    /// Oldest tombstones are dropped past this many (they only need to outlive the other phones' next sync).
    public static let maxTombstones = 5000
}

public enum BackupError: Error, Equatable {
    case notABackup
    case newerVersion
}

public enum BackupMerge {
    public static func workoutKey(_ startedAt: Int64) -> String { "w:\(startedAt)" }
    public static func bodyKey(_ b: BBody) -> String { "b:\(b.metric):\(b.takenAt)" }
    public static func routineKey(_ id: Int64) -> String { "r:\(id)" }
    static func feedbackKey(_ f: BFeedback) -> String { "\(f.exercise.lowercased())@\(f.createdAt)" }

    public struct Plan: Sendable {
        public var addExercises: [BExercise]
        public var addWorkouts: [BWorkout]
        /// Start times of workouts on this phone to delete (deleted on another phone).
        public var deleteWorkouts: [Int64]
        public var addBody: [BBody]
        public var deleteBody: [BBody]
        public var addFeedback: [BFeedback]
        public var addRoutines: [BRoutine]
        public var deleteRoutines: [Int64]
        /// Set only when this phone has no profile yet (a fresh install restoring its backup).
        public var profile: BProfile?
        public var tombstones: Set<String>
        /// The program to follow: the backup's when this phone has none, or more progress on the same program.
        public var program: BProgram? = nil
        /// The trial already used (so a reinstall doesn't give a second one).
        public var trial: BTrial? = nil
        /// Shelf pieces this phone doesn't have.
        public var addShelf: [ShelfPiece] = []

        public var isEmpty: Bool {
            addExercises.isEmpty && addWorkouts.isEmpty && deleteWorkouts.isEmpty && addBody.isEmpty && deleteBody.isEmpty
                && addFeedback.isEmpty && addRoutines.isEmpty && deleteRoutines.isEmpty && profile == nil && program == nil && trial == nil && addShelf.isEmpty
        }
    }

    private static func distinct<T, K: Hashable>(_ list: [T], _ key: (T) -> K) -> [T] {
        var seen = Set<K>()
        return list.filter { seen.insert(key($0)).inserted }
    }

    /// `b` with the exercises you joined under our names, so a backup made before the join doesn't bring yours back.
    public static func renamed(_ b: Backup, _ joined: [String: String]) -> Backup {
        if joined.isEmpty { return b }
        let to = Dictionary(joined.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { _, new in new })
        func n(_ s: String) -> String { to[s.lowercased()] ?? s }
        var out = b
        out.exercises.removeAll { $0.custom && to[$0.name.lowercased()] != nil }
        for w in out.workouts.indices {
            for i in out.workouts[w].sets.indices { out.workouts[w].sets[i].exercise = n(out.workouts[w].sets[i].exercise) }
            for i in out.workouts[w].notes.indices { out.workouts[w].notes[i].exercise = n(out.workouts[w].notes[i].exercise) }
        }
        for i in out.feedback.indices { out.feedback[i].exercise = n(out.feedback[i].exercise) }
        for r in out.routines.indices {
            for i in out.routines[r].items.indices { out.routines[r].items[i].exercise = n(out.routines[r].items[i].exercise) }
        }
        return out
    }

    /// `local` is this phone's data (its exercises = every exercise in the phone's library).
    public static func plan(local: Backup, remote: Backup) -> Plan {
        let tomb = local.deleted.union(remote.deleted)

        let localW = Set(local.workouts.map(\.startedAt))
        let addWorkouts = distinct(remote.workouts.filter { !localW.contains($0.startedAt) && !tomb.contains(workoutKey($0.startedAt)) }, \.startedAt)
        let deleteWorkouts = local.workouts.map(\.startedAt).filter { remote.deleted.contains(workoutKey($0)) }

        let localB = Set(local.body.map(bodyKey))
        let addBody = distinct(remote.body.filter { !localB.contains(bodyKey($0)) && !tomb.contains(bodyKey($0)) }, bodyKey)
        let deleteBody = local.body.filter { remote.deleted.contains(bodyKey($0)) }

        let localF = Set(local.feedback.map(feedbackKey))
        let addFeedback = distinct(remote.feedback.filter { !localF.contains(feedbackKey($0)) }, feedbackKey)

        let localR = Set(local.routines.map(\.id))
        let addRoutines = distinct(remote.routines.filter { !localR.contains($0.id) && !tomb.contains(routineKey($0.id)) }, \.id)
        let deleteRoutines = local.routines.map(\.id).filter { remote.deleted.contains(routineKey($0)) }

        // Exercises the new records need that this phone doesn't have (custom ones, or a newer library).
        var neededNames: [String] = []
        for w in addWorkouts { neededNames += w.sets.map(\.exercise); neededNames += w.notes.map(\.exercise) }
        neededNames += addFeedback.map(\.exercise)
        for r in addRoutines { neededNames += r.items.map(\.exercise) }
        neededNames += remote.exercises.filter(\.custom).map(\.name)
        let needed = Set(neededNames.map { $0.lowercased() })
        let have = Set(local.exercises.map { $0.name.lowercased() })
        let addExercises = distinct(remote.exercises.filter { needed.contains($0.name.lowercased()) && !have.contains($0.name.lowercased()) }) {
            $0.name.lowercased()
        }

        var program: BProgram? = nil
        if let r = remote.program {
            if let l = local.program {
                if l.id == r.id && l.startedAt == r.startedAt && r.completed > l.completed { program = r }
            } else if local.profile == nil {
                program = r
            }
        }
        return Plan(addExercises: addExercises, addWorkouts: addWorkouts, deleteWorkouts: deleteWorkouts, addBody: addBody,
                    deleteBody: deleteBody, addFeedback: addFeedback, addRoutines: addRoutines, deleteRoutines: deleteRoutines,
                    profile: local.profile == nil ? remote.profile : nil, tombstones: trimTombstones(tomb),
                    program: program, trial: local.trial == nil ? remote.trial : nil,
                    addShelf: { let have = Set(local.shelf.map(\.at)); return distinct(remote.shelf.filter { !have.contains($0.at) }, \.at) }())
    }

    /// Keeps the newest tombstones (by the time in their key) when there are too many.
    public static func trimTombstones(_ t: Set<String>) -> Set<String> {
        if t.count <= Backup.maxTombstones { return t }
        func time(_ k: String) -> Int64 { Int64(k.split(separator: ":").last ?? "") ?? 0 }
        return Set(t.sorted { time($0) > time($1) }.prefix(Backup.maxTombstones))
    }
}

// MARK: - JSON (gzip is added by the app)

public enum BackupCodec {
    public static func encodeJSON(_ b: Backup, appVersion: String) -> Data {
        func n(_ v: Any?) -> Any { v ?? NSNull() }
        var o: [String: Any] = [
            "format": Backup.format, "formatVersion": Backup.formatVersion, "createdAt": b.createdAt,
            "platform": b.platform, "appVersion": appVersion,
        ]
        o["profile"] = b.profile.map { p -> [String: Any] in
            ["goal": p.goal, "experience": p.experience, "daysPerWeek": p.daysPerWeek, "equipment": p.equipment,
             "bodyweightKg": n(p.bodyweightKg), "sessionMinutes": n(p.sessionMinutes), "useLbs": p.useLbs, "sex": n(p.sex),
             "age": n(p.age), "displayName": n(p.displayName), "createdAt": n(p.createdAt)]
        } ?? NSNull()
        o["program"] = b.program.map { p -> [String: Any] in
            ["id": p.id, "daysPerWeek": p.daysPerWeek, "startedAt": p.startedAt, "completed": p.completed, "together": p.together]
        } ?? NSNull()
        o["trial"] = b.trial.map { ["programId": $0.programId, "startedAt": $0.startedAt, "workouts": $0.workouts] as [String: Any] } ?? NSNull()
        o["shelf"] = b.shelf.map { ["program": $0.program, "at": $0.at, "workouts": $0.workouts] as [String: Any] }
        o["exercises"] = b.exercises.map {
            ["name": $0.name, "muscle": $0.muscle, "equip": $0.equip, "compound": $0.compound, "incrementKg": $0.incrementKg, "custom": $0.custom] as [String: Any]
        }
        o["workouts"] = b.workouts.map { w -> [String: Any] in
            ["startedAt": w.startedAt, "finishedAt": n(w.finishedAt), "title": w.title,
             "sets": w.sets.map { s -> [String: Any] in
                 ["exercise": s.exercise, "order": s.order, "index": s.index, "weightKg": s.weightKg, "reps": s.reps, "rir": n(s.rir),
                  "completed": s.completed, "targetWeightKg": n(s.targetWeightKg), "targetReps": n(s.targetReps),
                  "targetRir": n(s.targetRir), "superset": n(s.superset), "drop": s.drop]
             },
             "notes": w.notes.map { ["exercise": $0.exercise, "text": $0.text] }]
        }
        o["body"] = b.body.map { ["metric": $0.metric, "value": $0.value, "takenAt": $0.takenAt] as [String: Any] }
        o["feedback"] = b.feedback.map { ["exercise": $0.exercise, "kind": $0.kind, "createdAt": $0.createdAt] as [String: Any] }
        o["routines"] = b.routines.map { r -> [String: Any] in
            ["id": r.id, "name": r.name, "items": r.items.map { ["exercise": $0.exercise, "sets": $0.sets, "reps": $0.reps] as [String: Any] }]
        }
        o["deleted"] = b.deleted.sorted()
        return (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])) ?? Data()
    }

    public static func decodeJSON(_ data: Data) throws -> Backup {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              o["format"] as? String == Backup.format else { throw BackupError.notABackup }
        let v = int(o["formatVersion"]) ?? 0
        guard v >= 1 else { throw BackupError.notABackup }
        guard v <= Backup.formatVersion else { throw BackupError.newerVersion }

        let profile: BProfile? = (o["profile"] as? [String: Any]).flatMap { p in
            guard let goal = p["goal"] as? String, let exp = p["experience"] as? String, let days = int(p["daysPerWeek"]),
                  let eq = p["equipment"] as? String else { return nil }
            return BProfile(goal: goal, experience: exp, daysPerWeek: days, equipment: eq, bodyweightKg: dbl(p["bodyweightKg"]),
                            sessionMinutes: int(p["sessionMinutes"]), useLbs: p["useLbs"] as? Bool ?? false, sex: str(p["sex"]),
                            age: int(p["age"]), displayName: str(p["displayName"]), createdAt: lng(p["createdAt"]))
        }
        return Backup(
            createdAt: lng(o["createdAt"]) ?? 0,
            platform: o["platform"] as? String ?? "",
            profile: profile,
            exercises: arr(o["exercises"]).compactMap { e in
                guard let name = e["name"] as? String, let m = e["muscle"] as? String, let eq = e["equip"] as? String else { return nil }
                return BExercise(name: name, muscle: m, equip: eq, compound: e["compound"] as? Bool ?? false,
                                 incrementKg: dbl(e["incrementKg"]) ?? 2.5, custom: e["custom"] as? Bool ?? false)
            },
            workouts: arr(o["workouts"]).compactMap { w in
                guard let start = lng(w["startedAt"]) else { return nil }
                return BWorkout(
                    startedAt: start, finishedAt: lng(w["finishedAt"]), title: w["title"] as? String ?? "",
                    sets: arr(w["sets"]).compactMap { s in
                        guard let ex = s["exercise"] as? String, let order = int(s["order"]), let index = int(s["index"]),
                              let weight = dbl(s["weightKg"]), let reps = int(s["reps"]) else { return nil }
                        return BSet(exercise: ex, order: order, index: index, weightKg: weight, reps: reps, rir: int(s["rir"]),
                                    completed: s["completed"] as? Bool ?? true, targetWeightKg: dbl(s["targetWeightKg"]),
                                    targetReps: int(s["targetReps"]), targetRir: int(s["targetRir"]), superset: int(s["superset"]), drop: s["drop"] as? Bool ?? false)
                    },
                    notes: arr(w["notes"]).compactMap { n in
                        guard let ex = n["exercise"] as? String, let t = n["text"] as? String else { return nil }
                        return BNote(exercise: ex, text: t)
                    })
            },
            body: arr(o["body"]).compactMap { b in
                guard let m = b["metric"] as? String, let v = dbl(b["value"]), let t = lng(b["takenAt"]) else { return nil }
                return BBody(metric: m, value: v, takenAt: t)
            },
            feedback: arr(o["feedback"]).compactMap { f in
                guard let ex = f["exercise"] as? String, let k = f["kind"] as? String, let t = lng(f["createdAt"]) else { return nil }
                return BFeedback(exercise: ex, kind: k, createdAt: t)
            },
            routines: arr(o["routines"]).compactMap { r in
                guard let id = lng(r["id"]) else { return nil }
                return BRoutine(id: id, name: r["name"] as? String ?? "", items: arr(r["items"]).compactMap { i in
                    guard let ex = i["exercise"] as? String, let sets = int(i["sets"]), let reps = int(i["reps"]) else { return nil }
                    return BRoutineItem(exercise: ex, sets: sets, reps: reps)
                })
            },
            deleted: Set((o["deleted"] as? [Any] ?? []).compactMap { $0 as? String }),
            program: (o["program"] as? [String: Any]).flatMap { p in
                guard let id = p["id"] as? String, let d = int(p["daysPerWeek"]), let s = lng(p["startedAt"]) else { return nil }
                return BProgram(id: id, daysPerWeek: d, startedAt: s, completed: int(p["completed"]) ?? 0, together: p["together"] as? Bool ?? false)
            },
            trial: (o["trial"] as? [String: Any]).flatMap { t in
                guard let id = t["programId"] as? String, let s = lng(t["startedAt"]) else { return nil }
                return BTrial(programId: id, startedAt: s, workouts: int(t["workouts"]) ?? 0)
            },
            shelf: (o["shelf"] as? [[String: Any]] ?? []).prefix(100).compactMap { p in
                guard let id = p["program"] as? String, !id.isEmpty, let at = lng(p["at"]) else { return nil }
                return ShelfPiece(program: id, at: at, workouts: max(0, int(p["workouts"]) ?? 0))
            }
        )
    }

    private static func arr(_ v: Any?) -> [[String: Any]] { (v as? [Any] ?? []).compactMap { $0 as? [String: Any] } }
    private static func str(_ v: Any?) -> String? { (v as? String).flatMap { $0.isEmpty ? nil : $0 } }
    private static func num(_ v: Any?) -> NSNumber? {
        guard let n = v as? NSNumber, !(v is NSNull) else { return nil }
        return n
    }
    private static func int(_ v: Any?) -> Int? { num(v).map { $0.intValue } }
    private static func lng(_ v: Any?) -> Int64? { num(v).map { $0.int64Value } }
    private static func dbl(_ v: Any?) -> Double? { num(v).map { $0.doubleValue }.flatMap { $0.isNaN ? nil : $0 } }
}

// MARK: - Store <-> backup

extension RepWiseStore {
    /// English name for matching across phones (your own exercises keep their name).
    func canonicalName(_ id: Int64) -> String? {
        if let c = data.customExercises.first(where: { $0.id == id }) { return c.name }
        return ExerciseCatalog.library().first { $0.id == id }?.name
    }

    /// This phone's data. For upload: only exercises that are custom or used. For merging: the whole library.
    public func backupSnapshot(forUpload: Bool, platform: String = "ios") -> Backup {
        let library = ExerciseCatalog.library()
        var nameOf: [Int64: String] = [:]
        for e in library { nameOf[e.id] = e.name }
        for e in data.customExercises { nameOf[e.id] = e.name }

        let workouts = data.workouts.filter { $0.finishedAt != nil && $0.sample != true }.map { w in
            BWorkout(
                startedAt: w.startedAt, finishedAt: w.finishedAt, title: w.title,
                sets: w.sets.compactMap { s in
                    nameOf[s.exerciseId].map {
                        BSet(exercise: $0, order: s.order, index: s.index, weightKg: s.weightKg, reps: s.reps, rir: s.rir,
                             completed: s.completed, targetWeightKg: s.targetWeightKg, targetReps: s.targetReps,
                             targetRir: s.targetRir, superset: s.supersetGroup, drop: s.drop ?? false)
                    }
                },
                notes: w.notes.sorted { $0.key < $1.key }.compactMap { k, v in nameOf[k].map { BNote(exercise: $0, text: v) } })
        }
        let feedback = data.feedback.compactMap { f in nameOf[f.exerciseId].map { BFeedback(exercise: $0, kind: f.kind.rawValue, createdAt: f.at) } }
        let routines = data.routines.map { r in
            BRoutine(id: r.id, name: r.name, items: r.items.compactMap { i in nameOf[i.exerciseId].map { BRoutineItem(exercise: $0, sets: i.sets, reps: i.reps) } })
        }
        var usedNames: [String] = feedback.map(\.exercise)
        for w in workouts { usedNames += w.sets.map(\.exercise) }
        for r in routines { usedNames += r.items.map(\.exercise) }
        let used = Set(usedNames)
        let all = library.map { ($0, false) } + data.customExercises.map { ($0, true) }
        let exList = all.filter { e, custom in !forUpload || custom || used.contains(e.name) }.map { e, custom in
            BExercise(name: e.name, muscle: e.muscle.rawValue, equip: e.equipType.rawValue, compound: e.isCompound, incrementKg: e.incrementKg, custom: custom)
        }
        return Backup(
            createdAt: clock(), platform: platform,
            profile: data.profile.map { p in
                BProfile(goal: p.goal.rawValue, experience: p.experience.rawValue, daysPerWeek: p.daysPerWeek, equipment: p.equipment.rawValue,
                         bodyweightKg: p.bodyweightKg, sessionMinutes: p.sessionMinutes, useLbs: p.useLbs, sex: p.sex, age: p.age,
                         displayName: p.displayName, createdAt: p.createdAt)
            },
            exercises: exList, workouts: workouts,
            // The body log stays on this phone: it isn't sent to the server (privacy: less sensitive data stored).
            body: forUpload ? [] : data.body.map { BBody(metric: $0.metric.rawValue, value: $0.value, takenAt: $0.takenAt) },
            feedback: feedback, routines: routines,
            deleted: forUpload ? data.deleted.filter { !$0.hasPrefix("b:") } : data.deleted,
            program: data.program.map { BProgram(id: $0.id, daysPerWeek: $0.daysPerWeek, startedAt: $0.startedAt, completed: $0.completed, together: $0.together) },
            trial: data.trial.map { BTrial(programId: $0.programId, startedAt: $0.startedAt, workouts: $0.workouts) },
            shelf: data.shelf)
    }

    /// Applies a backup to this phone. Returns how many workouts were added.
    @discardableResult
    public func mergeBackup(_ remote: Backup) -> Int {
        let plan = BackupMerge.plan(local: backupSnapshot(forUpload: false), remote: BackupMerge.renamed(remote, joinedNames))
        if !plan.isEmpty {
            for e in plan.addExercises {
                guard let m = Muscle(rawValue: e.muscle), let eq = EquipType(rawValue: e.equip) else { continue }
                let meta = ExerciseCatalog.lookup(e.name, m)
                data.customExercises.append(ExerciseInfo(id: 100_000 + newId(), name: e.name, muscle: m, equipType: eq, isCompound: e.compound,
                                                         incrementKg: e.incrementKg, pattern: meta.pattern, loadFactor: meta.loadFactor, stress: meta.stress))
            }
            var idOf: [String: Int64] = [:]
            for e in ExerciseCatalog.library() { idOf[e.name.lowercased()] = e.id }
            for e in data.customExercises { idOf[e.name.lowercased()] = e.id }
            for w in plan.addWorkouts {
                let sets = w.sets.compactMap { s -> WorkoutSet? in
                    guard let id = idOf[s.exercise.lowercased()] else { return nil }
                    return WorkoutSet(id: newId(), exerciseId: id, order: s.order, index: s.index, weightKg: s.weightKg, reps: s.reps,
                                      rir: s.rir, completed: s.completed, targetWeightKg: s.targetWeightKg, targetReps: s.targetReps,
                                      targetRir: s.targetRir, supersetGroup: s.superset, drop: s.drop ? true : nil)
                }
                if sets.isEmpty { continue }
                var notes: [Int64: String] = [:]
                for n in w.notes { if let id = idOf[n.exercise.lowercased()] { notes[id] = n.text } }
                data.workouts.append(Workout(id: newId(), title: w.title, startedAt: w.startedAt, finishedAt: w.finishedAt ?? w.startedAt,
                                             sets: sets, notes: notes))
            }
            let gone = Set(plan.deleteWorkouts)
            data.workouts.removeAll { $0.finishedAt != nil && gone.contains($0.startedAt) }
            for b in plan.addBody {
                guard let m = BodyMetric(rawValue: b.metric) else { continue }
                data.body.append(BodyEntry(id: newId(), metric: m, value: b.value, takenAt: b.takenAt))
            }
            let bodyGone = Set(plan.deleteBody.map(BackupMerge.bodyKey))
            data.body.removeAll { bodyGone.contains("b:\($0.metric.rawValue):\($0.takenAt)") }
            for f in plan.addFeedback {
                guard let id = idOf[f.exercise.lowercased()], let k = FeedbackKind(rawValue: f.kind) else { continue }
                data.feedback.append(Feedback(exerciseId: id, kind: k, at: f.createdAt))
            }
            let routinesGone = Set(plan.deleteRoutines)
            data.routines.removeAll { routinesGone.contains($0.id) }
            for r in plan.addRoutines {
                data.routines.append(Routine(id: r.id, name: r.name, items: r.items.compactMap { i in
                    idOf[i.exercise.lowercased()].map { RoutineItem(exerciseId: $0, sets: i.sets, reps: i.reps) }
                }))
            }
            if let p = plan.profile, let goal = Goal(rawValue: p.goal), let exp = Experience(rawValue: p.experience),
               let eq = Equipment(rawValue: p.equipment) {
                data.profile = Profile(goal: goal, experience: exp, daysPerWeek: p.daysPerWeek, equipment: eq, bodyweightKg: p.bodyweightKg,
                                       sessionMinutes: p.sessionMinutes, useLbs: p.useLbs, sex: p.sex, age: p.age,
                                       displayName: p.displayName, createdAt: p.createdAt)
                Units.lbs = p.useLbs
            }
            if let p = plan.program {
                data.program = ActiveProgram(id: p.id, daysPerWeek: p.daysPerWeek, startedAt: p.startedAt, completed: p.completed, together: p.together)
            }
            if !plan.addShelf.isEmpty { data.shelf = Array((data.shelf + plan.addShelf).sorted { $0.at < $1.at }.suffix(100)) }
            if let t = plan.trial { data.trial = ProgramTrial(programId: t.programId, startedAt: t.startedAt, workouts: t.workouts) }
        }
        data.deleted = plan.tombstones
        save()
        return plan.addWorkouts.count
    }

    /// Records a deletion so it reaches your other phones through the backup.
    func tombstone(_ key: String) { data.deleted.insert(key) }
}
