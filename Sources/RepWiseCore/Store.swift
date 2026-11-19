import Foundation

// MARK: - Saved data (one JSON file in the app's private Application Support folder)

public struct Profile: Codable, Hashable, Sendable {
    public var goal: Goal
    public var experience: Experience
    public var daysPerWeek: Int
    public var equipment: Equipment
    public var bodyweightKg: Double?
    public var sessionMinutes: Int?
    public var useLbs: Bool
    /// "M" / "F" / nil. Only used for starting-weight estimates.
    public var sex: String?
    public var age: Int?
    public var displayName: String?
    public var createdAt: Int64?

    public init(goal: Goal = .hypertrophy, experience: Experience = .beginner, daysPerWeek: Int = 3,
                equipment: Equipment = .fullGym, bodyweightKg: Double? = nil, sessionMinutes: Int? = nil,
                useLbs: Bool = false, sex: String? = nil, age: Int? = nil, displayName: String? = nil,
                createdAt: Int64? = nil) {
        self.goal = goal
        self.experience = experience
        self.daysPerWeek = daysPerWeek
        self.equipment = equipment
        self.bodyweightKg = bodyweightKg
        self.sessionMinutes = sessionMinutes
        self.useLbs = useLbs
        self.sex = sex
        self.age = age
        self.displayName = displayName
        self.createdAt = createdAt
    }

    public var coach: CoachProfile {
        CoachProfile(goal: goal, experience: experience, daysPerWeek: daysPerWeek, equipment: equipment)
    }
}

public struct WorkoutSet: Codable, Hashable, Identifiable, Sendable {
    public var id: Int64
    public var exerciseId: Int64
    /// Position of the exercise block inside the workout.
    public var order: Int
    public var index: Int
    public var weightKg: Double
    public var reps: Int
    public var rir: Int?
    public var completed: Bool
    public var targetWeightKg: Double?
    public var targetReps: Int?
    public var targetRir: Int?
    public var supersetGroup: Int?
}

public struct Workout: Codable, Hashable, Identifiable, Sendable {
    public var id: Int64
    public var title: String
    public var startedAt: Int64
    public var finishedAt: Int64?
    public var sets: [WorkoutSet] = []
    /// exerciseId → coach's note for this workout.
    public var notes: [Int64: String] = [:]

    /// Exercise blocks in order: (order, sets sorted by index).
    public var blocks: [(order: Int, sets: [WorkoutSet])] {
        Dictionary(grouping: sets, by: \.order).keys.sorted().map { o in
            (o, sets.filter { $0.order == o }.sorted { $0.index < $1.index })
        }
    }
}

public struct Account: Codable, Hashable, Sendable {
    public var userId: String
    public var name: String?
    public var email: String?
    public var provider: String
    public init(userId: String, name: String?, email: String?, provider: String = "apple") {
        self.userId = userId
        self.name = name
        self.email = email
        self.provider = provider
    }
}

public struct LegalState: Codable, Hashable, Sendable {
    public var acceptedVersion: String?
    public var acceptedAt: Int64?
    public var healthDone = false
    /// True if any health-check answer was "yes" (we only keep this flag, never the answers).
    public var clearanceAdvised = false
    public var termsAccepted: Bool { acceptedVersion == LegalText.version }
    public init() {}
}

public struct AppData: Codable, Sendable {
    public var profile: Profile?
    public var workouts: [Workout] = []
    public var feedback: [Feedback] = []
    public var account: Account?
    public var signInSkipped = false
    public var legal = LegalState()
    public var nextId: Int64 = 1
    public init() {}
}

/// A history row for the History screen.
public struct HistoryItem: Identifiable, Sendable {
    public var workout: Workout
    public var durationMin: Int64
    public var volumeKg: Double
    public var setCount: Int
    public var lines: [String]
    public var id: Int64 { workout.id }
}

// MARK: - Store (port of RepWiseRepository + AccountStore + LegalStore)

/// All app data and every operation on it. Not thread-safe: use from the main actor.
public final class RepWiseStore {
    public private(set) var data: AppData
    public let exercises: [ExerciseInfo]
    private let fileURL: URL?
    private let clock: () -> Int64

    public init(fileURL: URL?, clock: @escaping () -> Int64 = Clock.nowMs) {
        self.fileURL = fileURL
        self.clock = clock
        self.exercises = ExerciseCatalog.library()
        if let url = fileURL, let raw = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(AppData.self, from: raw) {
            data = decoded
        } else {
            data = AppData()
        }
        Units.lbs = data.profile?.useLbs == true
    }

    public static func defaultURL() -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("repwise.json")
    }

    private func save() {
        guard let url = fileURL else { return }
        if let raw = try? JSONEncoder().encode(data) {
            #if os(iOS)
            try? raw.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try? raw.write(to: url, options: .atomic)
            #endif
        }
    }

    private func newId() -> Int64 {
        defer { data.nextId += 1 }
        return data.nextId
    }

    public func exercise(_ id: Int64) -> ExerciseInfo? { exercises.first { $0.id == id } }

    // MARK: account & legal

    public func signedIn(_ account: Account) { data.account = account; data.signInSkipped = false; save() }
    public func skipSignIn() { data.signInSkipped = true; save() }
    /// Sign out / back to step 1. Data on the phone is kept.
    public func signOut() { data.account = nil; data.signInSkipped = false; save() }
    public func acceptTerms() { data.legal.acceptedVersion = LegalText.version; data.legal.acceptedAt = clock(); save() }
    public func completeHealthCheck(clearanceAdvised: Bool) {
        data.legal.healthDone = true
        data.legal.clearanceAdvised = clearanceAdvised
        save()
    }
    public func resetHealthCheck() { data.legal.healthDone = false; save() }

    public func stage() -> AppStage {
        stageOf(loading: false, signedIn: data.account != nil, skippedSignIn: data.signInSkipped,
                termsAccepted: data.legal.termsAccepted, healthDone: data.legal.healthDone, hasProfile: data.profile != nil)
    }

    /// Removes every piece of personal data RepWise stores, including the account and consents.
    public func deleteAllData() {
        data = AppData()
        Units.lbs = false
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
    }

    // MARK: profile

    public func saveProfile(_ p: Profile) {
        var p = p
        if p.createdAt == nil { p.createdAt = clock() }
        data.profile = p
        Units.lbs = p.useLbs
        save()
    }

    public func toggleUnits() {
        guard var p = data.profile else { return }
        p.useLbs.toggle()
        saveProfile(p)
    }

    public func setSessionMinutes(_ minutes: Int?) {
        guard var p = data.profile else { return }
        p.sessionMinutes = minutes
        saveProfile(p)
    }

    public func addFeedback(_ exerciseId: Int64, _ kind: FeedbackKind) {
        data.feedback.append(Feedback(exerciseId: exerciseId, kind: kind, at: clock()))
        save()
    }

    // MARK: derived data

    public var activeWorkout: Workout? {
        data.workouts.filter { $0.finishedAt == nil }.max { $0.startedAt < $1.startedAt }
    }

    public var finishedWorkouts: [Workout] {
        data.workouts.filter { $0.finishedAt != nil }.sorted { $0.startedAt > $1.startedAt }
    }

    /// Completed sets of finished workouts, newest workout first (same order as the Android query).
    public var completedSets: [LoggedSet] {
        finishedWorkouts.flatMap { w in
            w.sets.filter(\.completed)
                .sorted { ($0.order, $0.index) < ($1.order, $1.index) }
                .map { LoggedSet(exerciseId: $0.exerciseId, workoutId: w.id, weightKg: $0.weightKg, reps: $0.reps,
                                 rir: $0.rir, startedAt: w.startedAt) }
        }
    }

    /// exerciseId → sessions (newest first). Port of RepWiseRepository.buildHistory.
    public var history: [Int64: [ExerciseSession]] {
        var out: [Int64: [ExerciseSession]] = [:]
        for w in finishedWorkouts {
            let done = w.sets.filter(\.completed).sorted { ($0.order, $0.index) < ($1.order, $1.index) }
            var order: [Int64] = []
            var byEx: [Int64: [WorkoutSet]] = [:]
            for s in done {
                if byEx[s.exerciseId] == nil { order.append(s.exerciseId) }
                byEx[s.exerciseId, default: []].append(s)
            }
            for exId in order {
                let sets = byEx[exId]!.map { SetLog($0.weightKg, $0.reps, $0.rir, targetReps: $0.targetReps, targetRir: $0.targetRir) }
                out[exId, default: []].append(ExerciseSession(exerciseId: exId, timestamp: w.startedAt, sets: sets))
            }
        }
        return out
    }

    public var startingEstimates: StartingEstimates? {
        guard let p = data.profile else { return nil }
        return StartingWeightModel.estimate(sex: p.sex, age: p.age, bodyweightKg: p.bodyweightKg, experience: p.experience)
    }

    public func generatePlan(_ options: SessionOptions) -> WorkoutPlan? {
        guard let profile = data.profile else { return nil }
        Units.lbs = profile.useLbs
        let h = history
        let personal = PersonalModel.compute(history: h, feedback: data.feedback, now: clock())
        var o = options
        o.minutes = profile.sessionMinutes
        o.starting = startingEstimates
        return ProgressionEngine.generate(profile: profile.coach, exercises: exercises, history: h,
                                          personal: personal, options: o, now: clock())
    }

    public func historyItems() -> [HistoryItem] {
        finishedWorkouts.map { w in
            let ss = w.sets
            let lines = w.blocks.map { block -> String in
                let best = block.sets.max { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }!
                let bestTxt = best.weightKg > 0 ? "\(Units.w(best.weightKg)) × \(best.reps)" : "\(best.reps) reps"
                return "\(exercise(block.sets[0].exerciseId)?.name ?? "Exercise"): \(block.sets.count) sets · best \(bestTxt)"
            }
            return HistoryItem(workout: w, durationMin: ((w.finishedAt ?? w.startedAt) - w.startedAt) / 60_000,
                               volumeKg: ss.reduce(0) { $0 + $1.weightKg * Double($1.reps) }, setCount: ss.count, lines: lines)
        }
    }

    public func stats() -> StatsState {
        Units.lbs = data.profile?.useLbs == true
        return StatsCalculator.compute(
            sets: completedSets, exercises: exercises,
            workouts: finishedWorkouts.map { WorkoutRecord(id: $0.id, title: $0.title, startedAt: $0.startedAt) },
            profile: data.profile?.coach, now: clock())
    }

    // MARK: workout logging

    private func mutateActive(_ body: (inout Workout) -> Void) {
        guard let id = activeWorkout?.id, let i = data.workouts.firstIndex(where: { $0.id == id }) else { return }
        body(&data.workouts[i])
        save()
    }

    private func entity(_ exerciseId: Int64, _ order: Int, _ index: Int, _ s: PlannedSet, _ group: Int?) -> WorkoutSet {
        WorkoutSet(id: newId(), exerciseId: exerciseId, order: order, index: index, weightKg: s.weightKg ?? 0, reps: s.reps,
                   rir: nil, completed: false, targetWeightKg: s.weightKg, targetReps: s.reps > 0 ? s.reps : nil,
                   targetRir: s.rir, supersetGroup: group)
    }

    @discardableResult
    public func startFromPlan(_ plan: WorkoutPlan) -> Int64 {
        if let active = activeWorkout { return active.id }
        var w = Workout(id: newId(), title: "\(plan.day.label) day", startedAt: clock())
        for (order, item) in plan.items.enumerated() {
            for (i, s) in item.sets.enumerated() { w.sets.append(entity(item.exercise.id, order, i, s, item.supersetGroup)) }
            w.notes[item.exercise.id] = item.reason
        }
        data.workouts.append(w)
        save()
        return w.id
    }

    @discardableResult
    public func startEmpty() -> Int64 {
        if let active = activeWorkout { return active.id }
        let w = Workout(id: newId(), title: "Workout", startedAt: clock())
        data.workouts.append(w)
        save()
        return w.id
    }

    /// Adds an exercise to the live workout, pre-filled with the coach's prescription.
    public func addExercise(_ exerciseId: Int64) {
        guard let ex = exercise(exerciseId), activeWorkout != nil else { return }
        var planned: PlannedExercise?
        if let p = data.profile {
            Units.lbs = p.useLbs
            let sch = ProgressionEngine.scheme(p.goal, p.experience, compound: ex.isCompound)
            let h = history[exerciseId] ?? []
            let personal = PersonalModel.statsFor(exerciseId: exerciseId, sessions: h,
                                                  feedback: data.feedback.filter { $0.exerciseId == exerciseId })
            planned = ProgressionEngine.prescribe(ex, sch, h, personal, startingEstimates)
        }
        let order = (activeWorkout!.sets.map(\.order).max() ?? -1) + 1
        let rows = (planned?.sets ?? [PlannedSet(nil, 0, 2)]).enumerated().map { entity(exerciseId, order, $0.offset, $0.element, nil) }
        mutateActive { w in
            w.sets += rows
            if let planned { w.notes[exerciseId] = planned.reason }
        }
    }

    /// Gym-crowd swap inside a live workout. Unfinished sets move to the new exercise with the load converted
    /// (or the coach's own prescription if you've done it before). Completed sets of the old exercise are kept.
    public func swapInWorkout(order: Int, newExerciseId: Int64) {
        guard let w = activeWorkout, let newEx = exercise(newExerciseId) else { return }
        let block = w.sets.filter { $0.order == order }.sorted { $0.index < $1.index }
        guard let first = block.first, let oldEx = exercise(first.exerciseId) else { return }
        let done = block.filter(\.completed)
        let todo = block.filter { !$0.completed }
        let count = max(todo.count, 1)
        let group = first.supersetGroup
        let newOrder = done.isEmpty ? order : (w.sets.map(\.order).max() ?? order) + 1

        let h = history[newExerciseId] ?? []
        let newSets: [PlannedSet]
        let note: String
        if !h.isEmpty, let p = data.profile {
            let sch = ProgressionEngine.scheme(p.goal, p.experience, compound: newEx.isCompound)
            let pr = ProgressionEngine.prescribe(newEx, sch, h)
            newSets = (0..<count).map { pr.sets[min($0, pr.sets.count - 1)] }
            note = "Swapped in for \(oldEx.name). \(pr.reason)"
        } else {
            let ref = todo.first ?? block.last!
            let refWeight = ref.targetWeightKg ?? (ref.weightKg > 0 ? ref.weightKg : nil)
            let converted = SessionPlanner.convertLoad(oldEx, newEx, refWeight)
            let reps = ref.targetReps ?? (ref.reps > 0 ? ref.reps : 10)
            newSets = Array(repeating: PlannedSet(converted, reps, ref.targetRir ?? 2), count: count)
            if converted == nil {
                note = "Swapped in for \(oldEx.name). Pick a weight for \(reps) reps with ~2 in the tank."
            } else if converted == 0 {
                note = "Swapped in for \(oldEx.name). Bodyweight: aim for \(reps) clean reps."
            } else {
                note = "Swapped in for \(oldEx.name): \(Units.w(refWeight ?? 0)) ≈ \(Units.w(converted!))" +
                    (newEx.equipType == .dumbbell ? " per dumbbell" : "") + ". Rounded down to be safe."
            }
        }
        let rows = newSets.enumerated().map { entity(newExerciseId, newOrder, $0.offset, $0.element, group) }
        mutateActive { w in
            w.sets.removeAll { $0.order == order && !$0.completed }
            w.sets += rows
            w.notes[newExerciseId] = note
        }
    }

    public func addSet(order: Int) {
        guard let w = activeWorkout else { return }
        let block = w.sets.filter { $0.order == order }.sorted { $0.index < $1.index }
        guard var last = block.last else { return }
        last.id = newId()
        last.index = block.count
        last.completed = false
        last.rir = nil
        mutateActive { $0.sets.append(last) }
    }

    public func removeLastSet(order: Int) {
        mutateActive { w in
            let block = w.sets.filter { $0.order == order }.sorted { $0.index < $1.index }
            if block.count > 1, let last = block.last { w.sets.removeAll { $0.id == last.id } }
        }
    }

    public func removeExercise(order: Int) { mutateActive { $0.sets.removeAll { $0.order == order } } }

    public func updateSet(_ s: WorkoutSet) {
        mutateActive { w in if let i = w.sets.firstIndex(where: { $0.id == s.id }) { w.sets[i] = s } }
    }

    /// Drops unchecked sets; discards the workout entirely if nothing was completed.
    public func finishWorkout() {
        guard let id = activeWorkout?.id, let i = data.workouts.firstIndex(where: { $0.id == id }) else { return }
        data.workouts[i].sets.removeAll { !$0.completed }
        if data.workouts[i].sets.isEmpty {
            data.workouts.remove(at: i)
        } else {
            data.workouts[i].finishedAt = clock()
        }
        save()
    }

    public func deleteWorkout(_ id: Int64) {
        data.workouts.removeAll { $0.id == id }
        save()
    }

    public func discardActiveWorkout() { if let id = activeWorkout?.id { deleteWorkout(id) } }
}
