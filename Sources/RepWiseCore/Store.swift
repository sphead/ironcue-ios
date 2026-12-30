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
    /// A drop set: right after the set before it, lighter, no rest. Counted with it, not on its own.
    public var drop: Bool? = nil
}

public struct Workout: Codable, Hashable, Identifiable, Sendable {
    public var id: Int64
    public var title: String
    public var startedAt: Int64
    public var finishedAt: Int64?
    public var sets: [WorkoutSet] = []
    /// exerciseId → coach's note for this workout.
    public var notes: [Int64: String] = [:]
    /// True for workouts made by "Add sample workouts" (testing); they can be removed in one go.
    public var sample: Bool?

    /// Exercise blocks in order: (order, sets sorted by index).
    public var blocks: [(order: Int, sets: [WorkoutSet])] {
        Dictionary(grouping: sets, by: \.order).keys.sorted().map { o in
            (o, sets.filter { $0.order == o }.sorted { $0.index < $1.index })
        }
    }
}

/// The workout you deleted last, kept on this phone for 24 hours so a mistake can be undone.
public struct DeletedWorkout: Codable, Hashable, Sendable {
    public var at: Int64
    public var workout: Workout
    /// It came from your program (restoring it counts for the program again).
    public var program: Bool
    public static let keep: Int64 = 86_400_000
    public func open(_ now: Int64) -> Bool { now >= at && now - at < Self.keep }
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
    /// The account accepted an older version on another install.
    public var acceptedBeforeOnAccount: Bool? = nil
    /// Accepted SOME version before: a newer one is then asked in the app, not at setup.
    public var acceptedBefore: Bool { acceptedVersion != nil || acceptedBeforeOnAccount == true }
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
    // v0.2 (iOS) additions. Decoded with defaults so older saved files still load.
    public var customExercises: [ExerciseInfo] = []
    public var block: ProgramBlock?
    public var goals: [StrengthGoal] = []
    public var pro = false
    /// Your own programs (Pro).
    public var routines: [Routine] = []
    /// Body weight and measurements log.
    public var body: [BodyEntry] = []
    /// The Ironcue program you follow (nil = the coach picks each day).
    public var program: ActiveProgram?
    /// The workout started from today's program day; finishing it moves the program on by one.
    public var programWorkoutId: Int64?
    /// Deletions to pass on through the backup ("w:<startedAt>", "b:<metric>:<takenAt>", "r:<id>").
    public var deleted: Set<String> = []
    /// The one-time free trial (first 5 workouts) of a Pro program (kept after it ends, so it isn't offered again).
    public var trial: ProgramTrial?
    /// Exercises picked to add to the next workout (tap a muscle → +, or "Fix the gap"). At most 6; used up when a workout starts.
    public var upNext: [Int64] = []
    /// Counts some badges need (BadgeFacts, encoded).
    public var badgeFacts: String?
    /// Finished programs' pieces, oldest first.
    public var shelf: [ShelfPiece] = []
    /// Your own exercises that were joined with ours, with what it takes to undo it.
    public var joined: [JoinedExercise] = []
    /// The last deleted workout, for 24 hours.
    public var trash: DeletedWorkout?
    public init() {}

    enum CodingKeys: String, CodingKey {
        case profile, workouts, feedback, account, signInSkipped, legal, nextId, customExercises, block, goals, pro, routines, body
        case program, programWorkoutId, deleted, trial, upNext, badgeFacts, shelf, joined, trash
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile)
        workouts = try c.decodeIfPresent([Workout].self, forKey: .workouts) ?? []
        feedback = try c.decodeIfPresent([Feedback].self, forKey: .feedback) ?? []
        account = try c.decodeIfPresent(Account.self, forKey: .account)
        signInSkipped = try c.decodeIfPresent(Bool.self, forKey: .signInSkipped) ?? false
        legal = try c.decodeIfPresent(LegalState.self, forKey: .legal) ?? LegalState()
        nextId = try c.decodeIfPresent(Int64.self, forKey: .nextId) ?? 1
        customExercises = try c.decodeIfPresent([ExerciseInfo].self, forKey: .customExercises) ?? []
        block = try c.decodeIfPresent(ProgramBlock.self, forKey: .block)
        goals = try c.decodeIfPresent([StrengthGoal].self, forKey: .goals) ?? []
        pro = try c.decodeIfPresent(Bool.self, forKey: .pro) ?? false
        routines = try c.decodeIfPresent([Routine].self, forKey: .routines) ?? []
        body = try c.decodeIfPresent([BodyEntry].self, forKey: .body) ?? []
        program = try c.decodeIfPresent(ActiveProgram.self, forKey: .program)
        trash = (try? c.decodeIfPresent(DeletedWorkout.self, forKey: .trash)) ?? nil
        programWorkoutId = try c.decodeIfPresent(Int64.self, forKey: .programWorkoutId)
        deleted = try c.decodeIfPresent(Set<String>.self, forKey: .deleted) ?? []
        trial = try c.decodeIfPresent(ProgramTrial.self, forKey: .trial)
        upNext = Array((try c.decodeIfPresent([Int64].self, forKey: .upNext) ?? []).prefix(6))
        badgeFacts = try c.decodeIfPresent(String.self, forKey: .badgeFacts)
        shelf = try c.decodeIfPresent([ShelfPiece].self, forKey: .shelf) ?? []
        joined = try c.decodeIfPresent([JoinedExercise].self, forKey: .joined) ?? []
    }
}

/// Shown after finishing a workout: new personal records + a summary for the share card.
public struct ShareSummary: Hashable, Sendable {
    public var title: String
    public var subtitle: String
    public var lines: [String]
    public var records: [String]
}

public struct Celebration: Sendable {
    public var records: [PersonalRecord]
    public var share: ShareSummary
    public var badges: [EarnedBadge] = []
    /// Totals, change since last time, XP and level for the post-workout summary.
    public var facts: WorkoutFacts? = nil
    /// Set when this workout finished a program: the piece that goes on your shelf.
    public var finished: ShelfPiece? = nil
    /// What you earned, in the order it is shown after the summary: your week, strength goals, your best new badge.
    public var wins: [Win] = []
}

public struct GoalView: Identifiable, Sendable {
    public var goal: StrengthGoal
    public var name: String
    public var status: GoalStatus
    public var id: Int64 { goal.exerciseId }
}

/// A history row for the History screen.
public struct HistoryItem: Identifiable, Sendable {
    public var workout: Workout
    public var durationMin: Int64
    public var volumeKg: Double
    public var setCount: Int
    public var lines: [String]
    /// Exercise names in order (for the short history row).
    public var exercises: [String] = []
    public var id: Int64 { workout.id }
}

// MARK: - Store (port of RepWiseRepository + AccountStore + LegalStore)

/// All app data and every operation on it. Not thread-safe: use from the main actor.
public final class RepWiseStore {
    public internal(set) var data: AppData
    let catalog: [ExerciseInfo]
    /// Built-in exercises plus your own.
    /// Built-in names are shown in the phone's language; your own exercises keep the name you gave them.
    /// Ids of the exercises logged in seconds (plank, side plank, farmer's walk).
    public var timedIds: Set<Int64> { Set(catalog.filter(\.timed).map(\.id)) }

    /// An exercise you created before a built-in one got the same name keeps your history; the built-in one is hidden.
    public var exercises: [ExerciseInfo] {
        let mine = Set(data.customExercises.map { $0.name.lowercased() })
        return catalog.filter { !mine.contains($0.name.lowercased()) }.map { e in
            var t = e
            t.name = tr(e.name)
            return t
        } + data.customExercises
    }
    private let fileURL: URL?
    let clock: () -> Int64

    public init(fileURL: URL?, clock: @escaping () -> Int64 = Clock.nowMs) {
        self.fileURL = fileURL
        self.clock = clock
        self.catalog = ExerciseCatalog.library()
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

    /// Every write goes through this queue, in the order it was asked for, so an older copy can never land on a newer one.
    private let writer = DispatchQueue(label: "ironcue.save", qos: .userInitiated)
    private var holding = false, dirty = false

    func save() {
        if holding { dirty = true; return }
        guard let url = fileURL else { return }
        let copy = data
        writer.sync { Self.write(copy, to: url) }
    }

    /// Several changes, saved once, behind the screen: a logged set must not hold up what you see.
    public func saveBehind(_ changes: () -> Void) {
        guard !holding else { changes(); return }
        holding = true; dirty = false
        changes()
        holding = false
        guard dirty, let url = fileURL else { return }
        let copy = data
        writer.async { Self.write(copy, to: url) }
    }

    /// Waits until everything is on the phone (before the app goes away).
    public func flush() { writer.sync {} }

    private static func write(_ data: AppData, to url: URL) {
        guard let raw = try? JSONEncoder().encode(data) else { return }
        #if os(iOS)
        try? raw.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try? raw.write(to: url, options: .atomic)
        #endif
    }

    func newId() -> Int64 {
        defer { data.nextId += 1 }
        return data.nextId
    }

    public func exercise(_ id: Int64) -> ExerciseInfo? { exercises.first { $0.id == id } }

    // MARK: account & legal

    public func signedIn(_ account: Account) { data.account = account; data.signInSkipped = false; save() }
    public func skipSignIn() { data.signInSkipped = true; save() }
    /// Sign out / back to step 1. Data on the phone is kept.
    public func signOut() { data.account = nil; data.trash = nil; data.signInSkipped = false; save() }
    public func acceptTerms() { data.legal.acceptedVersion = LegalText.version; data.legal.acceptedAt = clock(); save() }
    public func completeHealthCheck(clearanceAdvised: Bool) {
        data.legal.healthDone = true
        data.legal.clearanceAdvised = clearanceAdvised
        save()
    }
    public func resetHealthCheck() { data.legal.healthDone = false; save() }
    public func markAcceptedBefore() { data.legal.acceptedBeforeOnAccount = true; save() }

    public func stage() -> AppStage {
        stageOf(loading: false, signedIn: data.account != nil, skippedSignIn: data.signInSkipped,
                termsAccepted: data.legal.termsAccepted, healthDone: data.legal.healthDone, hasProfile: data.profile != nil,
                acceptedBefore: data.legal.acceptedBefore)
    }

    /// Removes every piece of personal data Ironcue stores, including the account and consents.
    public func deleteAllData() {
        data = AppData()
        Units.lbs = false
        if let url = fileURL { writer.sync { try? FileManager.default.removeItem(at: url) } }
    }

    // MARK: body log

    public var bodyLog: [BodyEntry] { data.body }

    /// Logs a value; a newer bodyweight also updates the profile so starting-weight estimates stay current.
    @discardableResult
    public func addBody(_ metric: BodyMetric, value: Double, takenAt: Int64) -> BodyEntry {
        let e = BodyEntry(id: newId(), metric: metric, value: value, takenAt: takenAt)
        data.body.append(e)
        if metric == .weight, BodyLog.latest(data.body, .weight)?.id == e.id, data.profile != nil {
            data.profile?.bodyweightKg = value
        }
        save()
        return e
    }

    public func deleteBody(_ id: Int64) {
        if let b = data.body.first(where: { $0.id == id }) { tombstone("b:\(b.metric.rawValue):\(b.takenAt)") }
        data.body.removeAll { $0.id == id }
        save()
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
            w.sets.filter { $0.completed && $0.drop != true }
                .sorted { ($0.order, $0.index) < ($1.order, $1.index) }
                .map { LoggedSet(exerciseId: $0.exerciseId, workoutId: w.id, weightKg: $0.weightKg, reps: $0.reps,
                                 rir: $0.rir, startedAt: w.startedAt) }
        }
    }

    /// exerciseId → sessions (newest first). Port of RepWiseRepository.buildHistory.
    public var history: [Int64: [ExerciseSession]] {
        var out: [Int64: [ExerciseSession]] = [:]
        for w in finishedWorkouts {
            let done = w.sets.filter { $0.completed && $0.drop != true }.sorted { ($0.order, $0.index) < ($1.order, $1.index) }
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
        o.block = data.pro && o.programDay == nil ? blockStatus : nil
        return ProgressionEngine.generate(profile: profile.coach, exercises: exercises, history: h,
                                          personal: personal, options: o, now: clock())
    }

    public func historyItems() -> [HistoryItem] {
        finishedWorkouts.map { w in
            let ss = w.sets
            let lines = w.blocks.map { block -> String in
                let best = block.sets.max { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }!
                let bestTxt = best.weightKg > 0 ? "\(Units.w(best.weightKg)) × \(best.reps)" : "\(best.reps) reps"
                return tr("{0}: {1} sets · best {2}", exercise(block.sets[0].exerciseId)?.name ?? tr("Exercise"), block.sets.count, bestTxt)
            }
            return HistoryItem(workout: w, durationMin: ((w.finishedAt ?? w.startedAt) - w.startedAt) / 60_000,
                               volumeKg: ss.reduce(0) { $0 + $1.weightKg * Double($1.reps) }, setCount: ss.count, lines: lines,
                               exercises: w.blocks.map { exercise($0.sets[0].exerciseId)?.name ?? tr("Exercise") })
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
        var w = Workout(id: newId(), title: plan.title, startedAt: clock())
        for (order, item) in plan.items.enumerated() {
            for (i, s) in item.sets.enumerated() { w.sets.append(entity(item.exercise.id, order, i, s, item.supersetGroup)) }
            w.notes[item.exercise.id] = item.reason
        }
        data.workouts.append(w)
        appendUpNext(w.id)
        // Only a workout from your own program moves it on ("Join their workout" is an extra session).
        data.programWorkoutId = plan.program.map { !$0.joined } == true ? w.id : nil
        save()
        return w.id
    }

    @discardableResult
    public func startEmpty() -> Int64 {
        if let active = activeWorkout { return active.id }
        let w = Workout(id: newId(), title: tr("Workout"), startedAt: clock())
        data.workouts.append(w)
        appendUpNext(w.id)
        save()
        return w.id
    }

    // MARK: Up next (exercises queued for the next workout)

    public var upNext: [Int64] { data.upNext }

    /// Adds to the live workout if one is running, otherwise queues it for the next one. False if unknown or already queued/full.
    @discardableResult
    public func queueNext(_ exerciseId: Int64) -> Bool {
        guard exercise(exerciseId) != nil else { return false }
        if let a = activeWorkout {
            if a.sets.contains(where: { $0.exerciseId == exerciseId }) { return false }
            addExercise(exerciseId); return true
        }
        guard !data.upNext.contains(exerciseId), data.upNext.count < 6 else { return false }
        data.upNext.append(exerciseId); save(); return true
    }

    public func unqueueNext(_ exerciseId: Int64) { data.upNext.removeAll { $0 == exerciseId }; save() }

    /// The queued exercises go into the workout that just started (skipping ones already in it), then the queue is cleared.
    private func appendUpNext(_ workoutId: Int64) {
        let queued = data.upNext
        guard !queued.isEmpty else { return }
        data.upNext = []
        for id in queued {
            guard let a = activeWorkout, a.id == workoutId, !a.sets.contains(where: { $0.exerciseId == id }) else { continue }
            addExercise(id)
        }
    }

    /// Adds an exercise to the live workout, pre-filled with the coach's prescription.
    /// What the coach would give you for this exercise next time (exercise page), or nil with no profile yet.
    public func nextFor(_ exerciseId: Int64) -> PlannedExercise? {
        guard let ex = exercise(exerciseId), let p = data.profile else { return nil }
        Units.lbs = p.useLbs
        let sch = ProgressionEngine.scheme(p.goal, p.experience, compound: ex.isCompound)
        let h = history[exerciseId] ?? []
        let personal = PersonalModel.statsFor(exerciseId: exerciseId, sessions: h,
                                              feedback: data.feedback.filter { $0.exerciseId == exerciseId })
        return ProgressionEngine.prescribe(ex, sch, h, personal, startingEstimates)
    }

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
            note = tr("Swapped in for {0}. {1}", oldEx.name, pr.reason)
        } else if newEx.timed || oldEx.timed {
            // Seconds and reps don't convert: the new exercise starts fresh.
            let sch = data.profile.map { ProgressionEngine.scheme($0.goal, $0.experience, compound: newEx.isCompound) }
                ?? ProgressionEngine.Scheme(8, 12, 3, 2)
            let pr = ProgressionEngine.prescribe(newEx, sch, [])
            newSets = (0..<count).map { pr.sets[min($0, pr.sets.count - 1)] }
            note = tr("Swapped in for {0}. {1}", oldEx.name, pr.reason)
        } else {
            let ref = todo.first ?? block.last!
            let refWeight = ref.targetWeightKg ?? (ref.weightKg > 0 ? ref.weightKg : nil)
            let converted = SessionPlanner.convertLoad(oldEx, newEx, refWeight)
            let reps = ref.targetReps ?? (ref.reps > 0 ? ref.reps : 10)
            newSets = Array(repeating: PlannedSet(converted, reps, ref.targetRir ?? 2), count: count)
            if converted == nil {
                note = tr("Swapped in for {0}. Pick a weight for {1} reps with ~2 in the tank.", oldEx.name, reps)
            } else if converted == 0 {
                note = tr("Swapped in for {0}. Bodyweight: aim for {1} clean reps.", oldEx.name, reps)
            } else {
                note = tr("Swapped in for {0}: {1} ≈ {2}", oldEx.name, Units.w(refWeight ?? 0), Units.w(converted!)) +
                    (newEx.equipType == .dumbbell ? tr(" per dumbbell") : "") + tr(". Rounded down to be safe.")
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
        guard var last = block.last(where: { $0.drop != true }) ?? block.last else { return }
        last.id = newId()
        last.index = block.count
        last.completed = false
        last.rir = nil
        last.drop = nil
        mutateActive { $0.sets.append(last) }
    }

    public func removeLastSet(order: Int) {
        mutateActive { w in
            let block = w.sets.filter { $0.order == order }.sorted { $0.index < $1.index }
            if block.count > 1, let last = block.last { w.sets.removeAll { $0.id == last.id } }
        }
    }

    /// The workout clock starts at `at` (first set logged, or Start tapped).
    public func startClock(at: Int64) { mutateActive { $0.startedAt = at } }

    public func removeExercise(order: Int) { mutateActive { $0.sets.removeAll { $0.order == order } } }

    /// Supersets the exercise at `order` with the next one (joining its group if it has one). False when there's none.
    @discardableResult
    public func supersetWithNext(order: Int) -> Bool {
        guard let w = activeWorkout else { return false }
        guard let next = Set(w.sets.map(\.order)).filter({ $0 > order }).min() else { return false }
        let mine = w.sets.first { $0.order == order }?.supersetGroup, theirs = w.sets.first { $0.order == next }?.supersetGroup
        let group = mine ?? theirs ?? ((w.sets.compactMap(\.supersetGroup).max() ?? 0) + 1)
        mutateActive { w in for i in w.sets.indices where w.sets[i].order == order || w.sets[i].order == next { w.sets[i].supersetGroup = group } }
        return true
    }

    /// Takes the exercise out of its superset; a pair left with one exercise becomes normal again.
    public func leaveSuperset(order: Int) {
        mutateActive { w in
            guard let g = w.sets.first(where: { $0.order == order })?.supersetGroup else { return }
            for i in w.sets.indices where w.sets[i].order == order { w.sets[i].supersetGroup = nil }
            if Set(w.sets.filter { $0.supersetGroup == g }.map(\.order)).count < 2 {
                for i in w.sets.indices where w.sets[i].supersetGroup == g { w.sets[i].supersetGroup = nil }
            }
        }
    }

    /// Adds a drop right after `after` (or after the last drop of its chain): about 20 % lighter, same reps.
    public func addDrop(after: WorkoutSet, increment: Double) {
        let nid = newId()
        mutateActive { w in
            let block = w.sets.filter { $0.order == after.order }.sorted { $0.index < $1.index }
            guard var at = block.firstIndex(where: { $0.id == after.id }) else { return }
            while at + 1 < block.count, block[at + 1].drop == true { at += 1 }
            var d = block[at]
            let later = Set(block.dropFirst(at + 1).map(\.id))
            for i in w.sets.indices where later.contains(w.sets[i].id) { w.sets[i].index += 1 }
            let kg = RestRules.dropWeight(d.weightKg, increment: increment)
            d.id = nid; d.index += 1; d.weightKg = kg; d.completed = false; d.rir = nil
            d.targetWeightKg = kg; d.targetReps = d.reps; d.targetRir = 0; d.drop = true
            w.sets.append(d)
        }
    }

    /// What a "Too heavy today" tap changed, so it can be undone.
    public struct TooHeavyResult: Sendable {
        public let weightKg: Double
        let before: [WorkoutSet]
        let exerciseId: Int64
        let feedbackAt: Int64
    }

    /// "Too heavy today" during a workout: the rest of this exercise's sets today go one step lighter (about 5%, at
    /// least one step), and the tap is saved as feedback. After two of these in 30 days the coach gets more careful
    /// with that exercise. nil when there's nothing to lower (holds, bodyweight, already at the lightest step).
    public func tooHeavyToday(order: Int) -> TooHeavyResult? {
        guard let w = activeWorkout else { return nil }
        let open = w.sets.filter { $0.order == order && !$0.completed }.sorted { $0.index < $1.index }
        guard let first = open.first, let ex = exercise(first.exerciseId), !ex.timed else { return nil }
        let step = ProgressionEngine.stepOf(ex)
        var before: [WorkoutSet] = []
        var after: [WorkoutSet] = []
        for s in open {
            guard let current = s.weightKg > 0 ? s.weightKg : s.targetWeightKg, current > step else { continue }
            let next = ProgressionEngine.lighterToday(current, step)
            var t = s
            t.targetWeightKg = next
            if s.weightKg > 0 { t.weightKg = next }
            before.append(s)
            after.append(t)
        }
        guard let shown = after.first else { return nil }
        mutateActive { w in
            for t in after { if let i = w.sets.firstIndex(where: { $0.id == t.id }) { w.sets[i] = t } }
        }
        let at = clock()
        data.feedback.append(Feedback(exerciseId: first.exerciseId, kind: .tooHeavy, at: at))
        save()
        return TooHeavyResult(weightKg: shown.weightKg > 0 ? shown.weightKg : (shown.targetWeightKg ?? 0),
                              before: before, exerciseId: first.exerciseId, feedbackAt: at)
    }

    /// Puts the weights back (only on sets not logged since) and forgets the feedback.
    public func undoTooHeavy(_ r: TooHeavyResult) {
        mutateActive { w in
            for old in r.before {
                if let i = w.sets.firstIndex(where: { $0.id == old.id }), !w.sets[i].completed {
                    w.sets[i].targetWeightKg = old.targetWeightKg
                    w.sets[i].weightKg = old.weightKg
                }
            }
        }
        if let i = data.feedback.lastIndex(where: { $0.exerciseId == r.exerciseId && $0.at == r.feedbackAt && $0.kind == .tooHeavy }) {
            data.feedback.remove(at: i)
        }
        save()
    }

    public func updateSet(_ s: WorkoutSet) {
        mutateActive { w in if let i = w.sets.firstIndex(where: { $0.id == s.id }) { w.sets[i] = s } }
    }

    /// Drops unchecked sets; discards the workout entirely if nothing was completed.
    /// Drops unchecked sets; discards the workout entirely if nothing was completed.
    /// Returns the personal records and share summary when something was saved.
    /// Counts for badges your sets can't tell (warm-ups, sessions together, lighter weeks, programs, duels, crew weeks).
    public var badgeFacts: BadgeFacts {
        get { BadgeFacts.decode(data.badgeFacts) }
        set { let e = newValue.encode(); if e != data.badgeFacts { data.badgeFacts = e; save() } }
    }

    /// "Do it again": a new workout with the same exercises, sets and reps; your coach fills in the weights.
    public func repeatWorkout(_ id: Int64) {
        guard activeWorkout == nil, let w = workout(id) else { return }
        let items = w.blocks.compactMap { b -> RoutineItem? in
            let d = b.sets.filter(\.completed)
            guard let first = d.first else { return nil }
            let reps = d.map(\.reps).sorted()[d.count / 2]
            return RoutineItem(exerciseId: first.exerciseId, sets: min(max(d.count, Routine.setRange.lowerBound), Routine.setRange.upperBound),
                               reps: min(max(reps, Routine.repRange.lowerBound), Routine.repRange.upperBound))
        }
        guard !items.isEmpty else { return }
        _ = startRoutine(Routine(id: 0, name: w.title, items: Array(items.prefix(Routine.maxItems))))
    }

    @discardableResult
    public func finishWorkout(warmedUp: Bool = false, trainedLive: Bool = false) -> Celebration? {
        guard let id = activeWorkout?.id, let i = data.workouts.firstIndex(where: { $0.id == id }) else { return nil }
        let before = completedSets
        let fromProgram = data.programWorkoutId == id
        if fromProgram { data.programWorkoutId = nil }
        data.workouts[i].sets.removeAll { !$0.completed }
        if data.workouts[i].sets.isEmpty {
            data.workouts.remove(at: i)
            save()
            return nil
        }
        let factsBefore = badgeFacts
        var badgeCounts = factsBefore
        if warmedUp { badgeCounts = badgeCounts.plus(.warmedUp, now: clock()) }
        if trainedLive { badgeCounts = badgeCounts.plus(.gymPartner, now: clock()) }
        var finishedPiece: ShelfPiece?
        if fromProgram, let p = data.program {
            if let program = ProgramCatalog.byId(p.id) {
                let was = ProgramCatalog.progress(program, p), next = ProgramCatalog.progress(program, ProgramCatalog.advance(p))
                if was.deload, next.finished || next.week != was.week { badgeCounts = badgeCounts.plus(.easyWeek, now: clock()) }
                if next.finished, !was.finished {
                    badgeCounts = badgeCounts.plus(.finisher, now: clock())
                    let piece = ShelfPiece(program: p.id, at: clock(), workouts: p.completed + 1)
                    finishedPiece = piece
                    data.shelf = Array((data.shelf + [piece]).suffix(100))
                }
            }
            data.program = ProgramCatalog.advance(p)
            // A workout of the program on trial uses up one of the free trial workouts.
            if var t = data.trial, t.programId == p.id, t.workouts < ProgramCatalog.trialWorkouts {
                t.workouts += 1
                data.trial = t
            }
        }
        let now = clock()
        data.workouts[i].finishedAt = now
        data.badgeFacts = badgeCounts.encode()
        save()
        let w = data.workouts[i]
        let names = Dictionary(exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let logged = w.sets.map { LoggedSet(exerciseId: $0.exerciseId, workoutId: w.id, weightKg: $0.weightKg, reps: $0.reps, rir: $0.rir, startedAt: w.startedAt) }
        let records = Records.detect(logged, before: before, names: names, timed: timedIds)
        let lines = w.blocks.map { b -> String in
            let best = b.sets.max { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }!
            let bt = timedIds.contains(best.exerciseId) ? tr("{0} s", best.reps)
                : best.weightKg > 0 ? "\(Units.w(best.weightKg)) × \(best.reps)" : "\(best.reps) reps"
            return tr("{0} · {1} sets · {2}", names[b.sets[0].exerciseId] ?? tr("Exercise"), b.sets.count, bt)
        }
        let volume = w.sets.reduce(0) { $0 + $1.weightKg * Double($1.reps) }
        let summary = ShareSummary(title: w.title, subtitle: tr("{0} min · {1} sets · {2}", (now - w.startedAt) / 60_000, w.sets.count, Units.whole(volume)),
                                   lines: Array(lines.prefix(6)), records: records.map(\.text))
        let infos = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let goal = data.profile?.daysPerWeek ?? 3
        let badges = Achievements.newlyEarned(before: Achievements.compute(before, infos: infos, weeklyGoal: goal, facts: factsBefore),
                                              after: Achievements.compute(before + logged, infos: infos, weeklyGoal: goal, facts: badgeCounts))
        let facts = WorkoutSummary.compute(workout: logged, history: before, infos: infos, records: records.count)
        var wins = [Wins.week(history: before, logged: logged, daysPerWeek: goal)].compactMap { $0 }
        wins += data.goals.compactMap { g in
            Wins.strength(g, name: names[g.exerciseId] ?? tr("Exercise"), before: goalPoints(before, g.exerciseId), today: goalPoints(logged, g.exerciseId).first, now: now)
        }
        if let b = badges.max(by: { $0.def.tier < $1.def.tier }) { wins.append(Wins.badge(b)) }
        return Celebration(records: records, share: summary, badges: badges, facts: facts, finished: finishedPiece, wins: wins)
    }

    // MARK: past workouts (edit after the fact)

    public func workout(_ id: Int64) -> Workout? { data.workouts.first { $0.id == id } }

    public func editSet(workoutId: Int64, _ s: WorkoutSet) {
        guard let wi = data.workouts.firstIndex(where: { $0.id == workoutId }),
              let si = data.workouts[wi].sets.firstIndex(where: { $0.id == s.id }) else { return }
        data.workouts[wi].sets[si] = s
        save()
    }

    public func deleteSet(workoutId: Int64, setId: Int64) {
        guard let wi = data.workouts.firstIndex(where: { $0.id == workoutId }) else { return }
        data.workouts[wi].sets.removeAll { $0.id == setId }
        if data.workouts[wi].sets.isEmpty { data.workouts.remove(at: wi) }
        save()
    }

    /// Puts a deleted set back (Undo). Works for the live workout and past ones.
    public func restoreSet(workoutId: Int64, _ set: WorkoutSet) {
        guard let wi = data.workouts.firstIndex(where: { $0.id == workoutId }),
              !data.workouts[wi].sets.contains(where: { $0.id == set.id }) else { return }
        data.workouts[wi].sets.append(set)
        save()
    }

    /// Deletes a set from the live workout, even the last one of an exercise (the checklist can undo it).
    public func deleteActiveSet(_ setId: Int64) { mutateActive { $0.sets.removeAll { $0.id == setId } } }

    /// Moves a set to another exercise already in the workout ("logged it under the wrong exercise").
    /// Weight, reps, effort and done state are kept; it becomes the last set of that exercise.
    public func moveSet(workoutId: Int64, setId: Int64, toOrder: Int) {
        guard let wi = data.workouts.firstIndex(where: { $0.id == workoutId }),
              let si = data.workouts[wi].sets.firstIndex(where: { $0.id == setId }) else { return }
        let w = data.workouts[wi]
        guard w.sets[si].order != toOrder, let first = w.sets.filter({ $0.order == toOrder }).min(by: { $0.index < $1.index }) else { return }
        var moved = w.sets[si]
        moved.exerciseId = first.exerciseId
        moved.order = toOrder
        moved.index = (w.sets.filter { $0.order == toOrder }.map(\.index).max() ?? -1) + 1
        moved.supersetGroup = first.supersetGroup
        moved.targetWeightKg = nil; moved.targetReps = nil; moved.targetRir = nil
        data.workouts[wi].sets[si] = moved
        save()
    }

    /// Moves a set to an exercise that isn't in the workout yet (added at the end).
    public func moveSetToNewExercise(workoutId: Int64, setId: Int64, exerciseId: Int64) {
        guard exercise(exerciseId) != nil, let wi = data.workouts.firstIndex(where: { $0.id == workoutId }),
              let si = data.workouts[wi].sets.firstIndex(where: { $0.id == setId }) else { return }
        var moved = data.workouts[wi].sets[si]
        moved.exerciseId = exerciseId
        moved.order = (data.workouts[wi].sets.map(\.order).max() ?? -1) + 1
        moved.index = 0
        moved.supersetGroup = nil
        moved.targetWeightKg = nil; moved.targetReps = nil; moved.targetRir = nil
        data.workouts[wi].sets[si] = moved
        save()
    }

    public func renameWorkout(_ id: Int64, _ title: String) {
        guard let wi = data.workouts.firstIndex(where: { $0.id == id }) else { return }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        data.workouts[wi].title = t.isEmpty ? tr("Workout") : String(t.prefix(40))
        save()
    }

    public func shareSummary(_ item: HistoryItem) -> ShareSummary {
        ShareSummary(title: item.workout.title, subtitle: tr("{0} min · {1} sets · {2}", item.durationMin, item.setCount, Units.whole(item.volumeKg)),
                     lines: Array(item.lines.prefix(6)), records: [])
    }

    // MARK: custom exercises

    /// nil on success, otherwise a message for the user.
    public func addCustomExercise(name: String, muscle: Muscle, equip: EquipType, compound: Bool) -> String? {
        let clean = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if clean.count < 3 { return tr("Give it a name of at least 3 letters.") }
        if clean.count > 40 { return tr("Keep the name under 40 characters.") }
        if exercises.contains(where: { $0.name.lowercased() == clean.lowercased() })
            || catalog.contains(where: { $0.name.lowercased() == clean.lowercased() }) { return tr("You already have an exercise called \"{0}\".", clean) }
        let inc: Double = equip == .dumbbell ? 2.0 : (equip == .bodyweight ? 2.5 : (compound ? 2.5 : 1.25))
        let id = 100_000 + newId()
        let meta = ExerciseCatalog.lookup(clean, muscle)
        data.customExercises.append(ExerciseInfo(id: id, name: clean, muscle: muscle, equipType: equip, isCompound: compound, incrementKg: inc,
                                                 pattern: meta.pattern, loadFactor: meta.loadFactor, stress: meta.stress))
        save()
        if activeWorkout != nil { addExercise(id) }
        return nil
    }

    // MARK: Pro, programs, goals

    public func setPro(_ on: Bool) { data.pro = on; save() }

    public func startBlock(weeks: Int) {
        data.block = ProgramBlock(startedAt: clock(), weeks: min(8, max(4, weeks)))
        save()
    }

    public func endBlock() { data.block = nil; save() }

    // MARK: Ironcue programs

    /// Today's program workout, or nil when the coach picks (no program, a Pro program without Pro, or finished).
    public func programDayToday(pro: Bool, crewUnlocked: Bool = false) -> ProgramDayPlan? {
        guard let a = data.program, let p = ProgramCatalog.byId(a.id), canFollow(p, pro: pro, crewUnlocked: crewUnlocked),
              !ProgramCatalog.progress(p, a).finished else { return nil }
        return ProgramCatalog.dayPlan(p, a, experience: data.profile?.experience ?? .intermediate)
    }

    public func canFollow(_ p: TrainingProgram, pro: Bool, crewUnlocked: Bool = false) -> Bool {
        ProgramCatalog.canFollow(p, pro: pro, trial: data.trial, now: clock(), crewUnlocked: crewUnlocked)
    }

    /// Starts (or switches to) a program. Your history and weights carry over. Returns false when Pro is needed.
    /// `trial` uses the one-time free trial (first 5 workouts); `together` follows your crew's program (from `startedAt`).
    @discardableResult
    public func startProgram(_ program: TrainingProgram, daysPerWeek: Int, pro: Bool, trial: Bool = false, together: Bool = false,
                             crewUnlocked: Bool = false, startedAt: Int64? = nil) -> Bool {
        if trial && ProgramCatalog.canStartTrial(program, pro: pro, trial: data.trial) {
            data.trial = ProgramTrial(programId: program.id, startedAt: clock())
        }
        guard canFollow(program, pro: pro, crewUnlocked: crewUnlocked) else { save(); return false }
        data.block = nil
        var next = ProgramCatalog.start(program, daysPerWeek: daysPerWeek, now: startedAt ?? clock())
        next.together = together
        data.program = next
        data.programWorkoutId = nil
        save()
        return true
    }

    /// Following alone again (the crew stopped its program).
    public func leaveTogether() {
        guard data.program?.together == true else { return }
        data.program?.together = false
        save()
    }

    /// Adds workouts from a CSV import (nothing is overwritten; duplicates are skipped). Returns how many were added.
    @discardableResult
    public func importCsv(_ p: CsvImport.Parsed, mapping: [String: String?], lbs: Bool) -> Int {
        mergeBackup(CsvImport.toBackup(p, mapping: mapping, lbs: lbs, now: clock()))
    }

    public func stopProgram() { data.program = nil; data.programWorkoutId = nil; save() }

    /// "Do a different day": the program day at `position` today; today's day moves to that slot.
    @discardableResult public func swapProgramDay(position: Int) -> Bool {
        guard activeWorkout == nil, let a = data.program, let p = ProgramCatalog.byId(a.id),
              let next = ProgramCatalog.swapToday(p, a, position: position) else { return false }
        data.program = next
        save()
        return true
    }

    /// A friend's workout you chose to count as today's program day: finishing it moves your program on.
    public func countAsProgramDay(_ workoutId: Int64) {
        guard data.program != nil else { return }
        data.programWorkoutId = workoutId
        save()
    }

    public var blockStatus: BlockStatus? { data.block.flatMap { Programs.status($0, clock()) } }

    public func addGoal(exerciseId: Int64, targetKg: Double, deadline: Int64) {
        data.goals.removeAll { $0.exerciseId == exerciseId }
        data.goals.append(StrengthGoal(exerciseId: exerciseId, targetKg: targetKg, deadline: deadline, createdAt: clock()))
        save()
    }

    public func removeGoal(_ exerciseId: Int64) { data.goals.removeAll { $0.exerciseId == exerciseId }; save() }

    public func goalViews() -> [GoalView] {
        let rows = completedSets
        return data.goals.map { g in
            let name = exercise(g.exerciseId)?.name ?? tr("Exercise")
            return GoalView(goal: g, name: name, status: Goals.status(g, name: name, points: goalPoints(rows, g.exerciseId), now: clock()))
        }
    }

    /// The best estimated max of each workout with this exercise.
    private func goalPoints(_ rows: [LoggedSet], _ exerciseId: Int64) -> [E1rmPoint] {
        var order: [Int64] = []
        var byW: [Int64: [LoggedSet]] = [:]
        for r in rows where r.exerciseId == exerciseId {
            if byW[r.workoutId] == nil { order.append(r.workoutId) }
            byW[r.workoutId, default: []].append(r)
        }
        return order.map { wid -> E1rmPoint in
            let r = byW[wid]!
            return E1rmPoint(r[0].startedAt, r.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max()!)
        }.filter { $0.value > 0 }
    }

    public func streak() -> Streak? {
        let ws = finishedWorkouts
        return ws.isEmpty ? nil : Streaks.compute(ws.map(\.startedAt), target: data.profile?.daysPerWeek ?? 3, now: clock())
    }

    /// This calendar month so far, in the phone's time zone.
    public func monthlyRecap(calendar: Calendar = .current) -> MonthlyRecap? {
        let rows = completedSets
        if rows.isEmpty { return nil }
        let now = Date(timeIntervalSince1970: TimeInterval(clock()) / 1000)
        guard let start = calendar.dateInterval(of: .month, for: now)?.start,
              let end = calendar.date(byAdding: .month, value: 1, to: start),
              let prev = calendar.date(byAdding: .month, value: -1, to: start) else { return nil }
        func ms(_ d: Date) -> Int64 { Int64(d.timeIntervalSince1970 * 1000) }
        return Recaps.month(rows, exercises: exercises, start: ms(start), end: ms(end), prevStart: ms(prev))
    }

    // MARK: ask the coach

    public func ask(_ question: String) -> CoachAnswer {
        CoachQA.answer(question, exercises: exercises, history: history, profile: data.profile?.coach, now: clock())
    }

    // MARK: export

    public func csv(calendar: Calendar = .current) -> String {
        let names = Dictionary(exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = calendar.timeZone
        fmt.dateFormat = "yyyy-MM-dd"
        let full = DateFormatter()
        full.calendar = fmt.calendar
        full.locale = fmt.locale
        full.timeZone = fmt.timeZone
        full.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        var rows: [CsvExport.Row] = []
        for w in finishedWorkouts.reversed() {
            let date = Date(timeIntervalSince1970: TimeInterval(w.startedAt) / 1000)
            let day = fmt.string(from: date)
            let started = full.string(from: date)
            for b in w.blocks {
                for s in b.sets where s.completed {
                    rows.append(CsvExport.Row(dateIso: day, workout: w.title, exercise: names[s.exerciseId] ?? tr("Exercise"),
                                              setNumber: s.index + 1, weightKg: s.weightKg, reps: s.reps, rir: s.rir, startedAt: started))
                }
            }
        }
        return CsvExport.build(rows)
    }

    public func deleteWorkout(_ id: Int64) {
        if let w = workout(id), w.finishedAt != nil { tombstone(BackupMerge.workoutKey(w.startedAt)) }
        data.workouts.removeAll { $0.id == id }
        save()
    }

    public func discardActiveWorkout() {
        if let w = activeWorkout {
            // Kept for 24 hours: a mistake must never cost a workout.
            if !w.sets.isEmpty { data.trash = DeletedWorkout(at: clock(), workout: w, program: data.programWorkoutId == w.id) }
            if data.programWorkoutId == w.id { data.programWorkoutId = nil }
            deleteWorkout(w.id)
        }
    }

    /// The deleted workout you can still bring back. After 24 hours the copy is erased.
    public func deletedWorkout() -> DeletedWorkout? {
        guard let t = data.trash else { return nil }
        if t.open(clock()) { return t }
        data.trash = nil; save()
        return nil
    }

    /// Puts it back as the open workout (never over another one). The clock goes on from where it was.
    @discardableResult
    public func restoreDeleted() -> Bool {
        guard activeWorkout == nil, let t = deletedWorkout() else { return false }
        var w = t.workout
        if data.workouts.contains(where: { $0.id == w.id }) { w.id = newId() }
        w.finishedAt = nil
        w.startedAt += max(0, clock() - t.at)
        w.sets = w.sets.filter { exercise($0.exerciseId) != nil }
        data.workouts.append(w)
        if t.program, data.program != nil { data.programWorkoutId = w.id }
        data.trash = nil
        save()
        return true
    }
}
