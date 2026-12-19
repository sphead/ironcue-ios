import Foundation

/// One logged set with the workout it belongs to (Kotlin: SetWithDate).
public struct LoggedSet: Hashable, Codable, Sendable {
    public var exerciseId: Int64
    public var workoutId: Int64
    public var weightKg: Double
    public var reps: Int
    public var rir: Int?
    public var startedAt: Int64

    public init(exerciseId: Int64, workoutId: Int64, weightKg: Double, reps: Int, rir: Int?, startedAt: Int64) {
        self.exerciseId = exerciseId
        self.workoutId = workoutId
        self.weightKg = weightKg
        self.reps = reps
        self.rir = rir
        self.startedAt = startedAt
    }
}

public struct WorkoutRecord: Hashable, Codable, Sendable {
    public var id: Int64
    public var title: String
    public var startedAt: Int64
    public init(id: Int64, title: String, startedAt: Int64) {
        self.id = id
        self.title = title
        self.startedAt = startedAt
    }
}

public struct E1rmPoint: Hashable, Sendable {
    public var timestamp: Int64
    public var value: Double
    public init(_ timestamp: Int64, _ value: Double) { self.timestamp = timestamp; self.value = value }
}

/// Linear trend of estimated 1RM, and when the next round number is reached at that pace.
public struct Forecast: Hashable, Sendable {
    public var currentE1rm: Double
    public var kgPerWeek: Double
    public var milestone: Double?
    public var etaMillis: Int64?
    public var flat: Bool
}

public struct LiftChange: Hashable, Sendable {
    public var exerciseId: Int64
    public var name: String
    public var before: Double
    public var now: Double
    public var pct: Double { before > 0 ? (now - before) / before * 100 : 0 }
}

public struct WeeklyReview: Hashable, Sendable {
    public var sessions: Int
    public var prevSessions: Int
    public var targetSessions: Int
    public var volumeKg: Double
    public var prevVolumeKg: Double
    public var liftChanges: [LiftChange]
    public var undertrained: [Muscle]
    public var bestSessionTitle: String?
    public var bestSessionAt: Int64?
    public var focus: [String]
}

public struct StatsState: Sendable {
    public var totalWorkouts = 0
    public var workoutsThisWeek = 0
    public var volumeThisWeekKg = 0.0
    public var weeklySets: [(Muscle, Int)] = []
    public var weeklyTarget = 12
    public var e1rmSeries: [Int64: [E1rmPoint]] = [:]
    public var tracked: [ExerciseInfo] = []
    public var forecasts: [Int64: Forecast] = [:]
    public var review: WeeklyReview? = nil
    public init() {}
}

public enum StatsCalculator {
    static let dayMs: Int64 = 24 * 3_600_000
    static let weekMs: Int64 = 7 * dayMs

    public static func compute(
        sets: [LoggedSet], exercises: [ExerciseInfo], workouts: [WorkoutRecord],
        profile: CoachProfile?, now: Int64 = Clock.nowMs()
    ) -> StatsState {
        let weekAgo = now - weekMs
        let byId = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let recent = sets.filter { $0.startedAt >= weekAgo }

        var series: [Int64: [E1rmPoint]] = [:]
        for (exId, rows) in Dictionary(grouping: sets, by: \.exerciseId) {
            var order: [Int64] = []
            var byWorkout: [Int64: [LoggedSet]] = [:]
            for r in rows {
                if byWorkout[r.workoutId] == nil { order.append(r.workoutId) }
                byWorkout[r.workoutId, default: []].append(r)
            }
            let pts = order.map { wid -> E1rmPoint in
                let r = byWorkout[wid]!
                return E1rmPoint(r[0].startedAt, r.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max()!)
            }
            let kept = Array(stableSorted(pts.filter { $0.value > 0 }) { $0.timestamp < $1.timestamp }.suffix(20))
            if !kept.isEmpty { series[exId] = kept }
        }

        var s = StatsState()
        s.totalWorkouts = workouts.count
        s.workoutsThisWeek = workouts.filter { $0.startedAt >= weekAgo }.count
        s.volumeThisWeekKg = recent.reduce(0) { $0 + $1.weightKg * Double($1.reps) }
        s.weeklySets = Muscle.allCases.map { m in (m, recent.filter { byId[$0.exerciseId]?.muscle == m }.count) }
        s.weeklyTarget = ProgressionEngine.weeklyTarget(profile?.goal)
        s.e1rmSeries = series
        s.tracked = stableSorted(exercises.filter { series[$0.id] != nil }) {
            (series[$0.id]?.count ?? 0) > (series[$1.id]?.count ?? 0)
        }
        for (id, pts) in series { if let f = forecast(pts, now: now) { s.forecasts[id] = f } }
        s.review = weeklyReview(sets: sets, exercises: exercises, workouts: workouts, profile: profile, now: now)
        return s
    }

    // MARK: - plateau forecast

    public static func forecast(_ points: [E1rmPoint], now: Int64 = Clock.nowMs()) -> Forecast? {
        let pts = Array(stableSorted(points) { $0.timestamp < $1.timestamp }.suffix(8))
        if pts.count < 3 { return nil }
        let t0 = pts[0].timestamp
        let xs = pts.map { Double($0.timestamp - t0) / Double(dayMs) }
        let ys = pts.map(\.value)
        if xs.last! - xs.first! < 7 { return nil }

        let mx = xs.reduce(0, +) / Double(xs.count)
        let my = ys.reduce(0, +) / Double(ys.count)
        let denom = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        if denom == 0 { return nil }
        let slopePerDay = xs.indices.reduce(0.0) { $0 + (xs[$1] - mx) * (ys[$1] - my) } / denom
        let perWeek = slopePerDay * 7
        let current = pts.suffix(3).map(\.value).max()!

        if perWeek <= current * 0.002 {
            return Forecast(currentE1rm: current, kgPerWeek: perWeek, milestone: nil, etaMillis: nil, flat: true)
        }

        // Next round number in the unit the user sees (e.g. 100 kg, or 225 lb).
        let shown = Units.lbs ? current * Units.lbPerKg : current
        let step = Units.lbs ? (shown < 135 ? 10.0 : 25.0) : (current < 60 ? 5.0 : 10.0)
        let milestoneShown = ((shown / step).rounded(.down) + 1) * step
        let milestone = Units.lbs ? milestoneShown * Units.kgPerLb : milestoneShown
        let days = (milestone - current) / slopePerDay
        let eta: Int64? = days > 365 ? nil : now + Int64(days * Double(dayMs))
        return Forecast(currentE1rm: current, kgPerWeek: perWeek, milestone: milestone, etaMillis: eta, flat: false)
    }

    // MARK: - weekly review

    public static func weeklyReview(
        sets: [LoggedSet], exercises: [ExerciseInfo], workouts: [WorkoutRecord],
        profile: CoachProfile?, now: Int64 = Clock.nowMs()
    ) -> WeeklyReview? {
        if workouts.isEmpty { return nil }
        let weekStart = now - weekMs
        let prevStart = now - 2 * weekMs
        let byId = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let thisWeek = sets.filter { $0.startedAt >= weekStart }
        let prevWeek = sets.filter { $0.startedAt >= prevStart && $0.startedAt < weekStart }
        let before = sets.filter { $0.startedAt < weekStart }

        func vol(_ rows: [LoggedSet]) -> Double { rows.reduce(0) { $0 + $1.weightKg * Double($1.reps) } }
        func best(_ rows: [LoggedSet]) -> Double { rows.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max() ?? 0 }

        var exOrder: [Int64] = []
        for r in thisWeek where !exOrder.contains(r.exerciseId) { exOrder.append(r.exerciseId) }
        let raw: [LiftChange] = exOrder.compactMap { id in
            let prior = best(before.filter { $0.exerciseId == id })
            let now1 = best(thisWeek.filter { $0.exerciseId == id })
            // A jump of more than double (or less than half) in a week is a typo (e.g. 140 logged as 1,501.8): leave it out.
            return prior > 0 && now1 > 0 && now1 / prior >= 0.5 && now1 / prior <= 2.0 ? LiftChange(exerciseId: id, name: byId[id]?.name ?? tr("Exercise"), before: prior, now: now1) : nil
        }
        let changes = Array(stableSorted(raw) { abs($0.pct) > abs($1.pct) }.prefix(4))

        let target = ProgressionEngine.weeklyTarget(profile?.goal)
        var splitMuscles: [Muscle] = []
        if let p = profile {
            for m in ProgressionEngine.dayOptions(p.daysPerWeek).flatMap(\.muscles) where !splitMuscles.contains(m) {
                splitMuscles.append(m)
            }
        }
        let undertrained = splitMuscles.filter { m in
            thisWeek.filter { byId[$0.exerciseId]?.muscle == m }.count < target / 2
        }

        let weekWorkouts = workouts.filter { $0.startedAt >= weekStart }
        // Kotlin maxByOrNull keeps the first maximum.
        var bestWorkout: WorkoutRecord? = nil
        var bestVol = -Double.infinity
        for w in weekWorkouts {
            let v = vol(thisWeek.filter { $0.workoutId == w.id })
            if v > bestVol { bestVol = v; bestWorkout = w }
        }
        let targetSessions = profile?.daysPerWeek ?? 3

        var focus: [String] = []
        if weekWorkouts.count < targetSessions {
            focus.append(tr("Aim for {0} sessions next week (you did {1}).", targetSessions, weekWorkouts.count))
        }
        if !undertrained.isEmpty {
            focus.append(tr("Bring up {0}: the coach will add sets there.", undertrained.map { $0.label.lowercased() }.joined(separator: ", ")))
        }
        if let dip = changes.first(where: { $0.pct < -3 }) {
            focus.append(tr("{0} dipped. Check sleep and recovery; if something hurts, rest it and get it checked.", dip.name))
        }
        if focus.isEmpty { focus.append(tr("Solid week. Keep the plan as is.")) }

        return WeeklyReview(
            sessions: weekWorkouts.count,
            prevSessions: workouts.filter { $0.startedAt >= prevStart && $0.startedAt < weekStart }.count,
            targetSessions: targetSessions,
            volumeKg: vol(thisWeek),
            prevVolumeKg: vol(prevWeek),
            liftChanges: changes,
            undertrained: undertrained,
            bestSessionTitle: bestWorkout?.title,
            bestSessionAt: bestWorkout?.startedAt,
            focus: Array(focus.prefix(2))
        )
    }
}
