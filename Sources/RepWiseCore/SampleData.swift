import Foundation

/// "Add sample workouts" (test builds only): eight weeks of realistic past sessions so the charts, records,
/// forecasts and recaps can be tried without weeks of real logging. Same plan as Android's SampleData.kt.
/// Sample workouts are flagged and never mixed up with real ones.
public enum SampleData {
    public struct Lift: Sendable {
        public let name: String
        public let startKg: Double
        public let step: Double
    }

    /// Three rotating full-body sessions (English exercise names; ids are looked up in the catalog).
    public static let sessions: [[Lift]] = [
        [Lift(name: "Back Squat", startKg: 60, step: 2.5), Lift(name: "Barbell Bench Press", startKg: 50, step: 2.5),
         Lift(name: "Barbell Row", startKg: 45, step: 2.5), Lift(name: "Dumbbell Curl", startKg: 10, step: 1)],
        [Lift(name: "Romanian Deadlift", startKg: 70, step: 2.5), Lift(name: "Overhead Press", startKg: 32.5, step: 2.5),
         Lift(name: "Lat Pulldown", startKg: 45, step: 2.5), Lift(name: "Cable Pushdown", startKg: 20, step: 2.5)],
        [Lift(name: "Leg Press", startKg: 100, step: 5), Lift(name: "Incline Dumbbell Press", startKg: 18, step: 1),
         Lift(name: "Seated Cable Row", startKg: 45, step: 2.5), Lift(name: "Dumbbell Lateral Raise", startKg: 7, step: 1)],
    ]

    /// Weight for a lift in week w (0 = oldest): about +2.5% a week, a lighter week every 4th week.
    public static func weight(_ lift: Lift, week: Int) -> Double {
        let gain = 1 + 0.025 * Double(week)
        let deload = (week + 1) % 4 == 0 ? 0.9 : 1.0
        let raw = lift.startKg * gain * deload
        return (raw / lift.step).rounded() * lift.step
    }
}

extension RepWiseStore {
    public var hasSampleWorkouts: Bool { data.workouts.contains { $0.sample == true } }

    /// Adds `weeks` weeks of finished sample workouts ending yesterday. Returns how many were added.
    @discardableResult
    public func addSampleWorkouts(weeks: Int = 8) -> Int {
        removeSampleWorkouts()
        let ids = Dictionary(exercises.map { (I18n.english($0.name), $0.id) }, uniquingKeysWith: { a, _ in a })
        let perWeek = min(max(data.profile?.daysPerWeek ?? 3, 2), 5)
        let gaps = [0, 2, 4, 1, 3]          // day offsets inside a week for 2–5 sessions
        let day: Int64 = 86_400_000
        let cal = Calendar.current
        let todayStart = Int64(cal.startOfDay(for: Date(timeIntervalSince1970: Double(clock()) / 1000)).timeIntervalSince1970 * 1000)
        let firstDay = todayStart - Int64(weeks * 7) * day
        var added = 0
        var session = 0
        for w in 0..<weeks {
            for k in gaps.prefix(perWeek).sorted() {
                let start = firstDay + Int64(w * 7 + k) * day + 18 * 3_600_000
                guard start < todayStart else { continue }
                let lifts = SampleData.sessions[session % SampleData.sessions.count]
                var wk = Workout(id: newId(), title: tr("Sample workout {0}", ["A", "B", "C"][session % 3]),
                                 startedAt: start, finishedAt: start + 55 * 60_000)
                wk.sample = true
                for (order, lift) in lifts.enumerated() {
                    guard let exId = ids[lift.name] else { continue }
                    let kg = SampleData.weight(lift, week: w)
                    for (i, reps) in [8, 8, 7].enumerated() {
                        wk.sets.append(WorkoutSet(id: newId(), exerciseId: exId, order: order, index: i, weightKg: kg, reps: reps,
                                                  rir: i == 2 ? 1 : 2, completed: true, targetWeightKg: kg, targetReps: 8,
                                                  targetRir: 2, supersetGroup: nil))
                    }
                }
                session += 1
                if !wk.sets.isEmpty { data.workouts.append(wk); added += 1 }
            }
        }
        save()
        return added
    }

    public func removeSampleWorkouts() {
        data.workouts.removeAll { $0.sample == true }
        save()
    }
}
