import Foundation

private let day: Int64 = 24 * 3_600_000

/// Floor division (Kotlin's Math.floorDiv).
func floorDiv(_ a: Int64, _ b: Int64) -> Int64 {
    let q = a / b
    return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
}

// MARK: - Weekly streaks (port of Insights.kt)

public struct Streak: Hashable, Sendable {
    public let weeks: Int
    public let best: Int
    public let thisWeek: Int
    public let target: Int
    /// Missed weeks inside the current streak that a monthly rest week covered (Monday-based week numbers).
    public var restWeeks: [Int64] = []
    /// Last week was covered by this month's rest week: tell the user their streak is safe.
    public var restWeekLastWeek: Bool = false
    public var thisWeekDone: Bool { thisWeek >= target }

    public init(weeks: Int, best: Int, thisWeek: Int, target: Int, restWeeks: [Int64] = [], restWeekLastWeek: Bool = false) {
        self.weeks = weeks; self.best = best; self.thisWeek = thisWeek; self.target = target
        self.restWeeks = restWeeks; self.restWeekLastWeek = restWeekLastWeek
    }
}

public enum Streaks {
    public static func localOffset(_ t: Int64) -> Int64 {
        Int64(TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(t) / 1000))) * 1000
    }

    /// Monday-based week number in local time.
    public static func weekIndex(_ t: Int64, offsetMs: (Int64) -> Int64 = localOffset) -> Int64 {
        floorDiv(floorDiv(t + offsetMs(t), day) + 3, 7)
    }

    /// Calendar month (year * 12 + month) of a week's Monday.
    public static func monthOfWeek(_ week: Int64) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let d = Date(timeIntervalSince1970: TimeInterval((week * 7 - 3) * 86_400))
        let c = cal.dateComponents([.year, .month], from: d)
        return c.year! * 12 + c.month!
    }

    /// A week counts when you hit your weekly target. The current week never breaks the streak while it's running.
    /// Streak protection: one missed week per calendar month (the month its Monday falls in) is a rest week. It keeps
    /// the streak alive without adding to it, is used automatically, only inside a streak (never two missed weeks in
    /// a row), and is worked out from your history alone, so every phone agrees. Mirrors Insights.kt.
    public static func compute(_ workoutTimes: [Int64], target: Int, now: Int64, offsetMs: (Int64) -> Int64 = localOffset) -> Streak {
        let goal = max(1, target)
        var perWeek: [Int64: Int] = [:]
        for t in workoutTimes { perWeek[weekIndex(t, offsetMs: offsetMs), default: 0] += 1 }
        let current = weekIndex(now, offsetMs: offsetMs)
        let thisWeek = perWeek[current] ?? 0
        var run = 0
        var best = 0
        var restInRun: [Int64] = []
        var usedMonths = Set<Int>()
        var lastWasRest = false
        if let first = perWeek.keys.filter({ $0 <= current }).min(), first < current {
            for w in first..<current {
                if (perWeek[w] ?? 0) >= goal {
                    run += 1
                    lastWasRest = false
                } else if run > 0 && !lastWasRest && usedMonths.insert(monthOfWeek(w)).inserted {
                    restInRun.append(w)
                    lastWasRest = true
                } else {
                    run = 0
                    restInRun = []
                    lastWasRest = false
                }
                best = max(best, run)
            }
        }
        if thisWeek >= goal { run += 1 }
        best = max(best, run)
        return Streak(weeks: run, best: best, thisWeek: thisWeek, target: goal,
                      restWeeks: run > 0 ? restInRun : [], restWeekLastWeek: run > 0 && restInRun.contains(current - 1))
    }
}

// MARK: - Personal records

public enum PrKind: Sendable { case estimatedMax, heaviest, mostReps, longestHold }

public struct PersonalRecord: Hashable, Sendable {
    public let exerciseId: Int64
    public let name: String
    public let kind: PrKind
    public let value: Double
    public let previous: Double

    public var text: String {
        switch kind {
        case .estimatedMax: return tr("{0}: new best estimated max {1} (was {2})", name, Units.w(value), Units.w(previous))
        case .heaviest: return tr("{0}: heaviest ever, {1} (was {2})", name, Units.w(value), Units.w(previous))
        case .mostReps: return tr("{0}: most reps ever, {1} (was {2})", name, Int(value), Int(previous))
        case .longestHold: return tr("{0}: longest ever, {1} s (was {2} s)", name, Int(value), Int(previous))
        }
    }
}

public enum Records {
    /// PRs set in one workout compared with everything logged before it. First-time exercises don't count.
    public static func detect(_ workout: [LoggedSet], before: [LoggedSet], names: [Int64: String], timed: Set<Int64> = []) -> [PersonalRecord] {
        var out: [PersonalRecord] = []
        var order: [Int64] = []
        for s in workout where !order.contains(s.exerciseId) { order.append(s.exerciseId) }
        for id in order {
            let sets = workout.filter { $0.exerciseId == id }
            let prior = before.filter { $0.exerciseId == id }
            if prior.isEmpty { continue }
            let name = names[id] ?? tr("Exercise")
            if timed.contains(id) {
                // Holds and carries: the reps field holds seconds, and there's no weight.
                let r = sets.map(\.reps).max() ?? 0
                if let pr = prior.map(\.reps).max(), r > pr {
                    out.append(PersonalRecord(exerciseId: id, name: name, kind: .longestHold, value: Double(r), previous: Double(pr)))
                }
                continue
            }
            if sets.contains(where: { $0.weightKg > 0 }) {
                let e = sets.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max()!
                let pe = prior.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max()!
                if pe > 0 && e > pe + 0.05 { out.append(PersonalRecord(exerciseId: id, name: name, kind: .estimatedMax, value: e, previous: pe)) }
                let h = sets.map(\.weightKg).max()!
                let ph = prior.map(\.weightKg).max()!
                if ph > 0 && h > ph + 0.01 { out.append(PersonalRecord(exerciseId: id, name: name, kind: .heaviest, value: h, previous: ph)) }
            } else {
                let r = sets.map(\.reps).max()!
                guard let pr = prior.filter({ $0.weightKg == 0 }).map(\.reps).max() else { continue }
                if r > pr { out.append(PersonalRecord(exerciseId: id, name: name, kind: .mostReps, value: Double(r), previous: Double(pr))) }
            }
        }
        return out
    }
}

// MARK: - Monthly recap

public struct MonthlyRecap: Sendable {
    public let workouts: Int
    public let sets: Int
    public let volumeKg: Double
    public let prevVolumeKg: Double
    public let prevWorkouts: Int
    public let records: Int
    public let bestLift: LiftChange?
    public let topMuscle: Muscle?

    public var volumeChangePct: Double? { prevVolumeKg > 0 ? (volumeKg - prevVolumeKg) / prevVolumeKg * 100 : nil }

    public func headline() -> String {
        if workouts == 0 { return tr("No workouts this month yet.") }
        let change = volumeChangePct.map { tr(" ({0}{1}% vs last month)", $0 >= 0 ? "+" : "", roundToInt($0)) } ?? ""
        return tr("{0} workouts, {1} sets, {2} lifted{3}.", workouts, sets, Units.whole(volumeKg), change)
    }
}

public enum Recaps {
    /// [start, end) is this month in local time; [prevStart, start) the month before.
    public static func month(_ rows: [LoggedSet], exercises: [ExerciseInfo], start: Int64, end: Int64, prevStart: Int64) -> MonthlyRecap {
        let byId = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let now = rows.filter { $0.startedAt >= start && $0.startedAt < end }
        let prev = rows.filter { $0.startedAt >= prevStart && $0.startedAt < start }
        func vol(_ r: [LoggedSet]) -> Double { r.reduce(0) { $0 + $1.weightKg * Double($1.reps) } }

        var workoutOrder: [Int64] = []
        for r in now where !workoutOrder.contains(r.workoutId) { workoutOrder.append(r.workoutId) }
        let workouts = stableSorted(workoutOrder.map { id in now.filter { $0.workoutId == id } }) { $0[0].startedAt < $1[0].startedAt }
        var prs = 0
        for w in workouts {
            let t = w[0].startedAt
            prs += Records.detect(w, before: rows.filter { $0.startedAt < t }, names: [:]).filter { $0.kind != .heaviest }.count
        }

        var exOrder: [Int64] = []
        for r in now where !exOrder.contains(r.exerciseId) { exOrder.append(r.exerciseId) }
        let changes: [LiftChange] = exOrder.compactMap { id in
            let b = rows.filter { $0.exerciseId == id && $0.startedAt < start }.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max() ?? 0
            let n = now.filter { $0.exerciseId == id }.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max()!
            return b > 0 && n > 0 ? LiftChange(exerciseId: id, name: byId[id]?.name ?? tr("Exercise"), before: b, now: n) : nil
        }
        var bestLift: LiftChange?
        for c in changes where c.now > c.before { if bestLift == nil || c.pct > bestLift!.pct { bestLift = c } }

        var muscleCounts: [Muscle: Int] = [:]
        var muscleOrder: [Muscle] = []
        for r in now {
            guard let m = byId[r.exerciseId]?.muscle else { continue }
            if muscleCounts[m] == nil { muscleOrder.append(m) }
            muscleCounts[m, default: 0] += 1
        }
        var top: Muscle?
        for m in muscleOrder where top == nil || muscleCounts[m]! > muscleCounts[top!]! { top = m }

        return MonthlyRecap(
            workouts: workoutOrder.count, sets: now.count, volumeKg: vol(now), prevVolumeKg: vol(prev),
            prevWorkouts: Set(prev.map(\.workoutId)).count, records: prs, bestLift: bestLift, topMuscle: top
        )
    }
}

// MARK: - CSV export

public enum CsvExport {
    /// started_at (local time) keeps two workouts on the same day apart when the file is imported again.
    public static let header = "date,workout,exercise,set,weight_kg,weight_lb,reps,reps_left,started_at"

    public struct Row: Sendable {
        public var dateIso: String
        public var workout: String
        public var exercise: String
        public var setNumber: Int
        public var weightKg: Double
        public var reps: Int
        public var rir: Int?
        public var startedAt: String
        public init(dateIso: String, workout: String, exercise: String, setNumber: Int, weightKg: Double, reps: Int, rir: Int?, startedAt: String = "") {
            self.startedAt = startedAt
            self.dateIso = dateIso
            self.workout = workout
            self.exercise = exercise
            self.setNumber = setNumber
            self.weightKg = weightKg
            self.reps = reps
            self.rir = rir
        }
    }

    public static func build(_ rows: [Row]) -> String {
        var out = header + "\n"
        for r in rows {
            out += [r.dateIso, esc(r.workout), esc(r.exercise), String(r.setNumber), num(r.weightKg),
                    num(r.weightKg * Units.lbPerKg), String(r.reps), r.rir.map(String.init) ?? "", r.startedAt].joined(separator: ",") + "\n"
        }
        return out
    }

    static func num(_ v: Double) -> String {
        let r = Double(roundToInt(v * 100)) / 100
        return r == r.rounded(.towardZero) ? String(Int64(r)) : String(r)
    }

    /// Quotes fields with commas, quotes or line breaks, and defuses names starting with = + - @ (or a tab),
    /// which spreadsheet apps would otherwise run as formulas when the file is opened.
    static func esc(_ raw: String) -> String {
        let s = raw.unicodeScalars.first.map { "=+-@\t\r".unicodeScalars.contains($0) } == true ? "'" + raw : raw
        let needsQuotes = s.unicodeScalars.contains { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }
        return needsQuotes ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }
}

// MARK: - Ask the coach (offline, answers from your own logs)

public struct CoachAnswer: Sendable {
    public let text: String
    public let suggestions: [String]
    public init(_ text: String, _ suggestions: [String] = []) { self.text = text; self.suggestions = suggestions }
}

public enum CoachQA {
    public static var pain: String { tr("What if something hurts?") }
    /// "Why did my <exercise> go down?", for the lifts you train most.
    public static func whyDrop(_ name: String) -> String { tr("Why did {0} go down?", name) }

    public static var starters: [String] { [
        tr("Why did my bench drop?"),
        tr("Can I train legs two days in a row?"),
        tr("How long should I rest?"),
        tr("Am I getting stronger?"),
        tr("I'm stuck. What now?"),
        tr("What does reps left mean?"),
        tr("What happens after a break?"),
        pain,
    ] }

    public static func answer(
        _ question: String, exercises: [ExerciseInfo], history: [Int64: [ExerciseSession]], profile: CoachProfile?, now: Int64
    ) -> CoachAnswer {
        let q = question.lowercased()
        func has(_ w: String...) -> Bool { w.contains { q.contains($0) } }
        let ex = findExercise(q, exercises, history)
        let muscle = findMuscle(q)

        if has("pain", "hurt", "injur", "sharp", "pop", "tingl", "numb", "chest pain", "dizzy", "faint", "douleur", "mal ", "mal à", "blessure", "blessé", "engourdi", "étourdi", "vertige", "dolor", "duele", "lesión", "lesion", "entumec", "mareo") {
            return CoachAnswer(
                tr("I can't assess pain or injuries. Stop the exercise that causes it. If pain is sharp, sudden, spreading, ") +
                    tr("comes with numbness, dizziness or chest pain, or doesn't go away, see a health professional. ") +
                    tr("You can tap \"Avoid an area\" on the Coach screen to leave out exercises that load it today."),
                [tr("How long should I rest?"), tr("What happens after a break?")])
        }
        if has("diet", "protein", "calorie", " eat", "food", "supplement", "creatine", "lose weight", "fat loss", "bulking", "cutting", "diète", "protéine", "calorie", "manger", "nutrition", "perdre du poids", "dieta", "proteína", "comer", "adelgazar") {
            return CoachAnswer(
                tr("Ironcue coaches your training, not your diet. Steady sleep and eating enough protein help recovery, ") +
                    tr("but for a personal nutrition plan talk to a registered dietitian or your doctor."))
        }
        if has("stuck", "plateau", "stall", "not progress", "no progress", "stagne", "bloqué", "plafonne", "estancad", "meseta") {
            let lift = ex ?? mostTrained(exercises, history)
            let extra = lift.map { trendLine($0, history[$0.id] ?? [], now) } ?? ""
            return CoachAnswer(
                (tr("When your estimated max hasn't improved for 3 sessions, I automatically drop the weight ~10% for one session, ") +
                    tr("then build back up. That usually breaks a plateau. A program block (Progress → Program) adds a planned lighter week too. ") +
                    tr("Sleep, stress and missed sessions are the most common causes. {0}", extra)).trimmingCharacters(in: .whitespaces),
                [tr("Am I getting stronger?"), tr("What happens after a break?")])
        }
        if has("drop", "went down", "lower", "lighter", "decrease", "less weight", "why did", "why is", "why was", "deload", "baissé", "baisse", "diminu", "plus léger", "pourquoi mon", "pourquoi ma", "bajó", "menos peso", "por qué bajó", "por qué mi") {
            if let ex {
                let sessions = history[ex.id] ?? []
                if sessions.isEmpty {
                    return CoachAnswer(tr("You haven't logged {0} yet, so there's nothing to explain. Log a session and I'll start adjusting it.", ex.name))
                }
                let prof = profile ?? CoachProfile(goal: .hypertrophy, experience: .beginner, daysPerWeek: 3, equipment: .fullGym)
                let sch = ProgressionEngine.scheme(prof.goal, prof.experience, compound: ex.isCompound)
                let next = ProgressionEngine.prescribe(ex, sch, sessions)
                return CoachAnswer(
                    tr("Here's what I see for {0}: {1} {2}", ex.name, next.reason, trendLine(ex, sessions, now)).trimmingCharacters(in: .whitespaces) +
                        tr(" Weights also go down after a break, on a lighter week, when you tap \"Feeling off\" or \"Too heavy\"."),
                    [tr("I'm stuck. What now?"), tr("Am I getting stronger?")])
            }
            return CoachAnswer(
                tr("Weights go down for a few reasons: you missed the bottom of the rep range twice, your estimated max stalled for 3 sessions ") +
                    tr("(a planned lighter session), you're back after 2+ weeks off, it's a program lighter week, or you tapped \"Feeling off\" or \"Too heavy\". ") +
                    tr("Pick an exercise below and I'll check your logs."),
                topTrained(exercises, history).map { whyDrop($0.name) })
        }
        if has("in a row", "two days", "2 days", "back to back", "every day", "consecutive", "same muscle", "again today", "de suite", "deux jours", "consécutif", "chaque jour", "seguidos", "dos días", "cada día", "todos los días") {
            let m = muscle ?? .quads
            let hours = Int(ProgressionEngine.recoveryHours(m))
            var status = ""
            if let last = lastTrained(m, exercises, history) {
                let h = Int((now - last) / 3_600_000)
                status = h >= hours
                    ? tr(" Your {0} were last trained {1} days ago, so they should be ready.", m.label.lowercased(), h / 24)
                    : tr(" Your {0} were trained {1} hours ago, so they're about {2}% recovered.", m.label.lowercased(), h, h * 100 / hours)
            }
            return CoachAnswer(
                tr("You can, but it's rarely the best use of your effort. I plan around ~{0} hours of recovery for {1} ", hours, m.label.lowercased()) +
                    tr("(72 h for big muscles, 48 h for small ones) and pick the most recovered day for you.{0} ", status) +
                    tr("Light work or a different muscle group on the next day is fine."))
        }
        if has("rest", "between sets", "how long", "repos", "reposer", "combien de temps", "descans", "cuánto tiempo") {
            return CoachAnswer(
                tr("Rest about 2–3 minutes between sets of big lifts (squats, presses, rows) and 60–90 seconds for smaller exercises. ") +
                    tr("Supersets rest after both exercises. The rest timer sets this for you; tap +30 s if you need more. ") +
                    tr("Resting longer is fine if it means better reps."))
        }
        if has("rir", "reps left", "reps in reserve", "in the tank", "failure", "réserve", "échec", "reserva", "fallo") {
            return CoachAnswer(
                tr("\"Reps left\" is how many more clean reps you could have done when you stopped. 2 left means you stopped with 2 in the tank. ") +
                    tr("I use it to set your next weights: if sets feel easier than planned, the weight goes up faster. ") +
                    tr("You don't need to go to failure to get stronger."))
        }
        if has("sore", "doms", "stiff", "ache", "courbature", "raide", "agujetas", "rígid") {
            return CoachAnswer(
                tr("Muscle soreness a day or two after training is normal, especially after new exercises or a break, and fades as you adapt. ") +
                    tr("Easy movement helps. Soreness isn't required for progress. Pain in a joint, or pain that is sharp or lasting, is different: see a health professional."))
        }
        if has("break", "vacation", "holiday", "missed", "sick", "time off", "came back", "coming back", "skip", "pause", "vacances", "malade", "manqué", "retour", "vacaciones", "enfermo", "volver", "dejo de entrenar", "semanas sin") {
            return CoachAnswer(
                tr("After 2–4 weeks away from a lift I start you about 10% lighter; after 4+ weeks, about 20% lighter. ") +
                    tr("If that feels easy, you're back to normal weights the next session. Missing a few days changes nothing: just pick up where you left off."))
        }
        if has("warm", "échauff", "calentam") {
            return CoachAnswer(
                tr("For big lifts I add warm-up sets that ramp up to your working weight (for example empty bar × 10, 50% × 8, 70% × 5, 85% × 3). ") +
                    tr("They're shown on the workout screen and don't count toward your progress. Small exercises usually don't need them."))
        }
        if has("how many sets", "volume", "enough sets", "sets per", "combien de séries", "volumen", "cuántas series") {
            let t = ProgressionEngine.weeklyTarget(profile?.goal)
            return CoachAnswer(
                tr("I aim for about {0} hard sets per muscle per week for your goal, and add a set when a muscle falls far behind. ", t) +
                    tr("You can see your sets per muscle on the Progress tab."))
        }
        if has("stronger", "progress", "how am i", "improv", "doing", "plus fort", "progrès", "progresse", "más fuerte", "progreso") {
            let rows: [(String, Double, Double)] = exercises.compactMap { e in
                let s = stableSorted((history[e.id] ?? []).filter { !$0.sets.isEmpty }) { $0.timestamp < $1.timestamp }
                guard s.count >= 2, !s.last!.sets.allSatisfy({ $0.weightKg == 0 }) else { return nil }
                let first = ProgressionEngine.bestE1rm(s[0])
                let last = s.suffix(3).map(ProgressionEngine.bestE1rm).max()!
                return first <= 0 ? nil : (e.name, first, last)
            }
            let lines = Array(stableSorted(rows) { abs($0.2 - $0.1) > abs($1.2 - $1.1) }.prefix(3))
            if lines.isEmpty { return CoachAnswer(tr("Log each lift at least twice and I'll show you how your strength is changing.")) }
            let txt = lines.map { n, a, b in
                let pct = roundToInt((b - a) / a * 100)
                return "\(n) \(Units.num(a)) → \(Units.w(b)) (\(pct >= 0 ? "+" : "")\(pct)%)"
            }.joined(separator: "; ")
            return CoachAnswer(tr("Estimated max since you started: {0}. More on the Progress tab.", txt), [tr("I'm stuck. What now?")])
        }
        return CoachAnswer(tr("I can answer questions about your training from your own logs. Try one of these:"), starters)
    }

    static func trendLine(_ ex: ExerciseInfo, _ sessions: [ExerciseSession], _ now: Int64) -> String {
        let pts = sessions.map { E1rmPoint($0.timestamp, ProgressionEngine.bestE1rm($0)) }.filter { $0.value > 0 }
        guard let f = StatsCalculator.forecast(pts, now: now) else { return "" }
        return f.flat ? tr("Your {0} trend is flat right now.", ex.name)
            : tr("Your {0} trend is {1}{2} {3}/week.", ex.name, f.kgPerWeek >= 0 ? "+" : "", Units.num(f.kgPerWeek), Units.label)
    }

    static func lastTrained(_ m: Muscle, _ exercises: [ExerciseInfo], _ history: [Int64: [ExerciseSession]]) -> Int64? {
        exercises.filter { $0.muscle == m }.flatMap { history[$0.id] ?? [] }.map(\.timestamp).max()
    }

    /// Up to three lifts you've logged most.
    static func topTrained(_ exercises: [ExerciseInfo], _ history: [Int64: [ExerciseSession]]) -> [ExerciseInfo] {
        let done = exercises.filter { (history[$0.id]?.count ?? 0) > 0 }
        return Array(stableSorted(done) { (history[$0.id]?.count ?? 0) > (history[$1.id]?.count ?? 0) }.prefix(3))
    }

    static func mostTrained(_ exercises: [ExerciseInfo], _ history: [Int64: [ExerciseSession]]) -> ExerciseInfo? {
        var best: ExerciseInfo?
        for e in exercises where e.equipType != .bodyweight {
            if best == nil || (history[e.id]?.count ?? 0) > (history[best!.id]?.count ?? 0) { best = e }
        }
        guard let b = best, (history[b.id]?.count ?? 0) > 0 else { return nil }
        return b
    }

    static let aliases: [(String, String)] = [
        ("bench", "bench press"), ("squat", "squat"), ("deadlift", "deadlift"), ("rdl", "romanian deadlift"),
        ("ohp", "overhead press"), ("row", "row"), ("pull-up", "pull-up"), ("pullup", "pull-up"), ("curl", "curl"),
        ("press", "press"), ("dip", "dips"),
        ("développé couché", "développé couché"), ("soulevé de terre", "soulevé de terre"), ("rowing", "rowing"),
        ("traction", "traction"), ("press de banca", "press de banca"), ("sentadilla", "sentadilla"),
        ("peso muerto", "peso muerto"), ("remo", "remo"), ("dominada", "dominada"), ("lunge", "lunge"), ("hip thrust", "hip thrust"), ("pulldown", "pulldown"),
    ]

    /// Matches an exercise named in the question; prefers the one you've logged most.
    public static func findExercise(_ q: String, _ exercises: [ExerciseInfo], _ history: [Int64: [ExerciseSession]]) -> ExerciseInfo? {
        let direct = exercises.filter { q.contains($0.name.lowercased()) }
        if !direct.isEmpty {
            var best = direct[0]
            for d in direct where d.name.count > best.name.count { best = d }
            return best
        }
        let keys = stableSorted(aliases.map(\.0)) { $0.count > $1.count }
        guard let key = keys.first(where: { q.contains($0) }), let term = aliases.first(where: { $0.0 == key })?.1 else { return nil }
        let matches = exercises.filter { $0.name.lowercased().contains(term) }
        func score(_ e: ExerciseInfo) -> (Int, Int) { (history[e.id]?.count ?? 0, e.equipType == .barbell ? 1 : 0) }
        var best: ExerciseInfo?
        for m in matches where best == nil || score(m) > score(best!) { best = m }  // first maximum, like Kotlin
        return best
    }

    static func findMuscle(_ q: String) -> Muscle? {
        if q.contains("calf") || q.contains("calves") || q.contains("mollet") || q.contains("gemelo") { return .calves }
        if q.contains("leg") || q.contains("jambe") || q.contains("pierna") || q.contains("quad") || q.contains("squat") { return .quads }
        if q.contains("hamstring") { return .hamstrings }
        if q.contains("glute") { return .glutes }
        if q.contains("chest") || q.contains("bench") { return .chest }
        if q.contains("back") && !q.contains("back to back") { return .back }
        if q.contains("shoulder") { return .shoulders }
        if q.contains("bicep") || q.contains("arm") { return .biceps }
        if q.contains("tricep") { return .triceps }
        if q.contains("abs") || q.contains("core") { return .core }
        return nil
    }
}
