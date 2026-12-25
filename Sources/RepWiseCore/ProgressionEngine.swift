import Foundation

/// The coach: a transparent, rules-based engine built on established strength-training methods,
/// tuned per user by `PersonalModel`. Port of ProgressionEngine.kt; behaviour must match.
public enum ProgressionEngine {
    static let hourMs: Int64 = 3_600_000
    static let maxExercises = 7

    public struct Scheme: Equatable, Sendable {
        public var repMin: Int
        public var repMax: Int
        public var sets: Int
        public var targetRir: Int

        public init(_ repMin: Int, _ repMax: Int, _ sets: Int, _ targetRir: Int) {
            self.repMin = repMin
            self.repMax = repMax
            self.sets = sets
            self.targetRir = targetRir
        }
    }

    public static func scheme(_ goal: Goal, _ experience: Experience, compound: Bool) -> Scheme {
        var base: Scheme
        switch goal {
        case .strength: base = compound ? Scheme(3, 6, 4, 2) : Scheme(6, 10, 3, 2)
        case .hypertrophy: base = compound ? Scheme(6, 10, 3, 2) : Scheme(10, 15, 3, 1)
        case .endurance: base = compound ? Scheme(12, 15, 3, 2) : Scheme(15, 20, 2, 2)
        }
        switch experience {
        case .beginner:
            base.sets = max(2, base.sets - 1)
            base.targetRir += 1
        case .intermediate: break
        case .advanced:
            base.sets += 1
            base.targetRir = max(0, base.targetRir - 1)
        }
        return base
    }

    /// Hard sets per muscle per week the coach aims for.
    public static func weeklyTarget(_ goal: Goal?) -> Int {
        switch goal {
        case .hypertrophy, .none: return 12
        case .strength, .endurance: return 9
        }
    }

    /// Epley estimate, counting reps left in reserve as reps you could have done.
    public static func e1rm(_ weightKg: Double, _ reps: Int, _ rir: Int?) -> Double {
        (weightKg <= 0 || reps <= 0) ? 0 : weightKg * (1.0 + Double(reps + (rir ?? 0)) / 30.0)
    }

    public static func bestE1rm(_ s: ExerciseSession) -> Double {
        s.sets.map { e1rm($0.weightKg, $0.reps, $0.rir) }.max() ?? 0
    }

    public static func recoveryHours(_ m: Muscle) -> Double { m.large ? 72 : 48 }

    public static func freshness(_ m: Muscle, _ lastTrained: [Muscle: Int64], _ now: Int64) -> Double {
        guard let t = lastTrained[m] else { return 1 }
        let hours = Double(now - t) / Double(hourMs)
        return min(max(hours / recoveryHours(m), 0), 1)
    }

    public static func dayOptions(_ daysPerWeek: Int) -> [DayType] {
        if daysPerWeek <= 3 { return [.fullBody] }
        if daysPerWeek == 4 { return [.upper, .lower] }
        return [.push, .pull, .legs]
    }

    // MARK: - plan

    public static func generate(
        profile: CoachProfile,
        exercises: [ExerciseInfo],
        history: [Int64: [ExerciseSession]],
        personal: [Int64: PersonalStats] = [:],
        options: SessionOptions = SessionOptions(),
        now: Int64 = Clock.nowMs()
    ) -> WorkoutPlan {
        let byId = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let weekAgo = now - 7 * 24 * hourMs
        var lastTrained: [Muscle: Int64] = [:]
        var weeklySets: [Muscle: Int] = [:]

        for (exerciseId, sessions) in history {
            guard let ex = byId[exerciseId] else { continue }
            for s in sessions {
                if let prev = lastTrained[ex.muscle] { if s.timestamp > prev { lastTrained[ex.muscle] = s.timestamp } }
                else { lastTrained[ex.muscle] = s.timestamp }
                if s.timestamp >= weekAgo {
                    let hard = s.sets.filter { ($0.rir ?? 2) <= 4 }.count
                    weeklySets[ex.muscle, default: 0] += hard
                }
            }
        }
        let hasAnyHistory = history.values.contains { !$0.isEmpty }
        let avoid = options.avoid
        var notes: [String] = []

        func avgFresh(_ d: DayType) -> Double {
            let f = d.muscles.map { freshness($0, lastTrained, now) }
            return f.reduce(0, +) / Double(f.count)
        }
        let program = options.programDay
        let day = program?.day.dayType ?? options.forcedDay ?? dayOptions(profile.daysPerWeek).max { avgFresh($0) < avgFresh($1) }!
        let readiness = roundToInt(avgFresh(day) * 100)

        // ---- exercise selection (equipment + areas to avoid today)
        let equipmentOk = exercises.filter { profile.equipment.allows($0.equipType) && profile.equipment.allowsGear($0.gear) }
        let available = equipmentOk.filter { !SessionPlanner.loadsAvoided($0, avoid) }
        // What the coach may pick on its own: the original library, plus any extra exercise you've already logged.
        let autoPool = available.filter { !$0.extra || !(history[$0.id] ?? []).isEmpty }
        let autoIds = Set(autoPool.map(\.id))
        var picks: [(ExerciseInfo, Bool)] = [] // exercise, isPrimary
        var slotFor: [Int64: ProgramSlot] = [:]
        if let program {
            for slot in program.slots {
                let taken = Set(picks.map { $0.0.id })
                let free = available.filter { !taken.contains($0.id) }
                var ex = slot.names.lazy.compactMap { n in free.first { $0.name.caseInsensitiveCompare(n) == .orderedSame } }.first
                if ex == nil, let pat = (ExerciseCatalog.byName[slot.names[0]] ?? ExerciseCatalog.byName[I18n.english(slot.names[0])])?.pattern {
                    let same = free.filter { $0.pattern == pat && autoIds.contains($0.id) }
                    if !same.isEmpty { ex = pickPrimary(same, history) }
                }
                guard let ex else { continue }
                picks.append((ex, slot.primary))
                slotFor[ex.id] = slot
            }
        } else { for m in day.muscles {
            if picks.count >= maxExercises { break }
            let taken = Set(picks.map { $0.0.id })
            let candidates = autoPool.filter { $0.muscle == m && !taken.contains($0.id) }
            if candidates.isEmpty { continue }
            let first = pickPrimary(candidates, history)
            // Main lifts = the first pick for each large muscle (kept longest when time is short).
            picks.append((first, m.large || picks.isEmpty))
            if day.doubled.contains(m) && picks.count < maxExercises,
               let acc = pickAccessory(candidates.filter { $0.id != first.id }, history) {
                picks.append((acc, false))
            }
        } }

        // ---- user swaps ("equipment taken" / preference)
        var inPlan = Set(picks.map { $0.0.id })
        let chosen: [(ExerciseInfo, Bool, ExerciseInfo?)] = picks.map { ex, primary in
            // Never the same exercise twice: a swap to one that's already in today's plan is left out.
            if let toId = options.swaps[ex.id], !inPlan.contains(toId), let to = available.first(where: { $0.id == toId }) {
                inPlan.insert(toId)
                if let slot = slotFor[ex.id] { slotFor[to.id] = slot }
                return (to, primary, ex)
            }
            return (ex, primary, nil)
        }

        // ---- prescriptions
        let target = weeklyTarget(profile.goal)
        var bumped = Set<Muscle>()
        var items: [PlannedExercise] = chosen.map { ex, primary, swappedFrom in
            let sch: Scheme
            if let sl = slotFor[ex.id] {
                if sl.repMin == 0 {
                    var own = scheme(profile.goal, profile.experience, compound: ex.isCompound)
                    own.sets = sl.sets
                    sch = own
                } else {
                    sch = Scheme(sl.repMin, sl.repMax, sl.sets, sl.rir)
                }
            } else {
                sch = scheme(profile.goal, profile.experience, compound: ex.isCompound)
            }
            let exHistory = history[ex.id] ?? []
            var planned: PlannedExercise
            if let from = swappedFrom, exHistory.isEmpty {
                planned = swappedPrescription(from, ex, profile, history, personal, options.starting)
            } else {
                planned = prescribe(ex, sch, exHistory, personal[ex.id], options.starting)
                if let from = swappedFrom { planned.reason = tr("Swapped in for {0}. {1}", from.name, planned.reason) }
            }
            planned.primary = primary
            planned.details = explain(ex, sch, exHistory, personal[ex.id])

            let done = weeklySets[ex.muscle] ?? 0
            if program == nil && hasAnyHistory && !bumped.contains(ex.muscle) && done < target / 2 && !planned.sets.isEmpty {
                bumped.insert(ex.muscle)
                planned.sets.append(planned.sets.last!)
                planned.reason += tr(" {0} volume is low this week ({1} hard sets vs ~{2}) → +1 set.", ex.muscle.label, done, target)
            }
            return planned
        }

        // ---- comeback mode: weights restart at a share of the pre-break weights and rise over the next sessions
        let comeback = Comeback.status(history.values.flatMap { $0 }.map(\.timestamp), now: now)
        items = items.map { p in
            let step = stepOf(p.exercise)
            let sessions = history[p.exercise.id] ?? []
            var q = p
            if let cb = comeback {
                guard let ref = Comeback.referenceKg(sessions, lastBefore: cb.lastBefore) else { return p }
                let target = max(step, roundTo(ref * cb.factor, step))
                let lastTop = sessions.filter { !$0.sets.isEmpty }.max { $0.timestamp < $1.timestamp }?.sets.map(\.weightKg).max() ?? 0
                // Rise at most 2 steps and, like every jump, not more than about 10% above last time.
                let rise = lastTop + maxJump(lastTop, step)
                q.sets = p.sets.map { s in
                    guard let w = s.weightKg, w > 0 else { return s }
                    var t = s
                    t.weightKg = min(target, max(w, min(w + 2 * step, rise)))
                    return t
                }
                q.reason += tr(" Comeback: {0}% of your pre-break weight ({1}).", roundToInt(cb.factor * 100), Units.w(ref))
                return q
            }
            guard let days = Comeback.daysSince(sessions, now) else { return p }
            let f = Comeback.factor(days)
            if f >= 1.0 { return p }
            q.sets = p.sets.map { s in
                guard let w = s.weightKg, w > 0 else { return s }
                var t = s
                t.weightKg = max(step, roundTo(w * f, step))
                return t
            }
            q.reason += tr(" Back after {0} weeks off this lift: {1}% lighter today to ease back in.", days / 7, roundToInt((1 - f) * 100))
            return q
        }
        if comeback == nil, let latest = history.values.flatMap({ $0 }).map(\.timestamp).max() {
            let sinceAny = (now - latest) / (24 * hourMs)
            if sinceAny >= 14 {
                notes.append(tr("Welcome back! It's been {0} weeks, so weights start lighter today and return to normal next session.", sinceAny / 7))
            }
        }
        if let cb = comeback {
            notes.append(cb.sessionsDone == 0
                ? tr("Welcome back! {0} days off, so comeback mode is on: weights start at {1}% of what you lifted before and rise over your next {2} sessions.", cb.breakDays, roundToInt(cb.factor * 100), cb.sessionsTotal)
                : tr("Comeback mode: session {0} of {1} back after {2} days off. Weights at {3}% today, back to full after session {1}.", cb.sessionsDone + 1, cb.sessionsTotal, cb.breakDays, roundToInt(cb.factor * 100)))
        }

        // ---- "too heavy" / "too light" taps for today
        items = items.map { p in
            let steps = options.loadAdjust[p.exercise.id] ?? 0
            if steps == 0 { return p }
            var q = p
            let step = stepOf(p.exercise)
            let delta = Double(steps) * step
            q.sets = p.sets.map { s in
                guard let w = s.weightKg, w > 0 else { return s }
                var t = s
                t.weightKg = max(step, w + delta)
                return t
            }
            q.reason += tr(" Adjusted {0}{1} from your feedback.", delta < 0 ? "−" : "+", Units.w(abs(delta)))
            return q
        }

        // ---- feeling off today: lighter, fewer sets, further from failure
        if options.feelingOff {
            items = items.map { p in
                var q = p
                let step = stepOf(p.exercise)
                q.sets = Array(p.sets.prefix(max(2, p.sets.count - 1))).map { s in
                    var t = s
                    if let w = s.weightKg, w > 0 { t.weightKg = max(step, roundTo(w * 0.9, step)) }
                    t.rir = s.rir + 1
                    return t
                }
                return q
            }
            notes.append(tr("Feeling off: loads −10%, one set fewer, stopping 1 rep further from failure. Showing up still counts."))
        }

        // ---- program block: lighter week / test week
        if let blk = options.block {
            if blk.phase == .lighter && !options.feelingOff {
                items = items.map { p in
                    var q = p
                    let step = stepOf(p.exercise)
                    q.sets = Array(p.sets.prefix(max(2, p.sets.count - 1))).map { s in
                        var t = s
                        if let w = s.weightKg, w > 0 { t.weightKg = max(step, roundTo(w * 0.9, step)) }
                        return t
                    }
                    return q
                }
            }
            if blk.phase == .test && !options.feelingOff {
                items = items.map { p in
                    // No heavy test after a break, or on a lift you said was too heavy today: the lighter weight stands.
                    let away = Comeback.daysSince(history[p.exercise.id] ?? [], now).map { Comeback.factor($0) < 1.0 } ?? true
                    guard p.primary, !p.sets.isEmpty, comeback == nil, !away, (options.loadAdjust[p.exercise.id] ?? 0) >= 0,
                          let top = Programs.topSetKg(p.exercise, history[p.exercise.id] ?? []) else { return p }
                    var q = p
                    q.sets = [PlannedSet(top, 3, 1)] + p.sets.dropFirst()
                    q.reason += tr(" Test week: first set is a heavy 3 at {0} (stop with 1 rep left), then your normal sets.", Units.w(top))
                    return q
                }
            }
            notes.append(Programs.note(blk))
        }

        // ---- program lighter week: same as a block's lighter week
        if program?.deload == true && !options.feelingOff {
            items = items.map { p in
                var q = p
                let step = stepOf(p.exercise)
                q.sets = Array(p.sets.prefix(max(2, p.sets.count - 1))).map { s in
                    var t = s
                    if let w = s.weightKg, w > 0 { t.weightKg = max(step, roundTo(w * 0.9, step)) }
                    return t
                }
                return q
            }
            notes.append(tr("Lighter week: about 10% lighter and one set fewer, so you recover and come back stronger."))
        }

        // ---- areas to avoid today: no scores, no history, no diagnosis; just skip and point to a professional
        if !avoid.isEmpty {
            let areas = Joint.allCases.filter { avoid.contains($0) }.map { $0.label.lowercased() }.joined(separator: tr(" and "))
            notes.append(tr("Avoiding your {0} today: exercises that load it are left out. ", areas) +
                tr("Pain that is sharp, sudden, spreading or doesn't go away should be checked by a health professional."))
        }

        // ---- change vs last session (shown as "↑ 2.5 kg" in the UI)
        items = items.map { p in
            var q = p
            let last = history[p.exercise.id]?.max { $0.timestamp < $1.timestamp }?.sets.map(\.weightKg).max()
            if let last, last > 0, let planned = p.sets.first?.weightKg, planned > 0 { q.deltaKg = planned - last }
            return q
        }

        // ---- time budget
        if let budget = options.minutes {
            let (fitted, timeNotes) = SessionPlanner.fitToTime(items, budget)
            items = fitted
            if !timeNotes.isEmpty { notes.append(tr("Your {0} min: {1}.", budget, timeNotes.joined(separator: "; "))) }
        }

        let minutes = roundToInt(SessionPlanner.estimateMinutes(items))
        let firstNote: String
        if !hasAnyHistory {
            firstNote = options.starting != nil
                ? tr("First session: weights are estimated from people with your build and experience, set light on purpose. Ironcue calibrates from what you log.")
                : tr("First session: choose weights that leave 2–3 reps in the tank. Ironcue calibrates from what you log.")
        } else if let program {
            firstNote = programNote(program)
        } else {
            firstNote = options.syncedWith.map { tr("{0} day for you and {1}: your programs are synced. Weights are your own.", day.label, $0) }
                ?? tr("{0} day picked because those muscles are the most recovered ({1}% fresh).", day.label, readiness)
        }
        notes.insert(firstNote, at: 0)
        if !hasAnyHistory, let partner = options.syncedWith {
            notes.insert(tr("{0} day for you and {1}: your programs are synced. Weights are your own.", day.label, partner), at: 1)
        }
        if hasAnyHistory && readiness < 60 { notes.append(tr("Recovery is still low. Consider a lighter session or a rest day.")) }
        if items.isEmpty { notes.append(tr("No exercises fit your equipment and the areas you're avoiding today. Consider a rest day.")) }
        if !hasAnyHistory, let program { notes.insert(programNote(program), at: 1) }
        return WorkoutPlan(day: day, readinessPct: readiness, items: items, notes: notes, estimatedMinutes: minutes, program: program)
    }

    /// "Push Pull Legs, week 3 of 12: Pull. The program sets the exercises; I suggest your weights."
    public static func programNote(_ p: ProgramDayPlan) -> String {
        if p.joined { return tr("{0}. Same exercises, your own weights. It's an extra session; your program waits.", p.programName) }
        let bonus = p.bonusCount > 0 ? tr(" Bonus block: {0} extra exercises at the end for you.", p.bonusCount) : ""
        let at = p.weeks.map { tr("{0}, week {1} of {2}: {3}.", p.programName, p.week, $0, p.day.title) }
            ?? tr("{0}: {1}.", p.programName, p.day.title)
        let phase = p.phaseName.map { " \($0)." } ?? ""
        return at + phase + tr(" The program sets the exercises; I suggest your weights.") + bonus
    }

    /// Prescription for an exercise you've never done, converted from the one it replaces.
    static func swappedPrescription(
        _ from: ExerciseInfo, _ to: ExerciseInfo, _ profile: CoachProfile,
        _ history: [Int64: [ExerciseSession]], _ personal: [Int64: PersonalStats], _ starting: StartingEstimates?
    ) -> PlannedExercise {
        let fromScheme = scheme(profile.goal, profile.experience, compound: from.isCompound)
        let toScheme = scheme(profile.goal, profile.experience, compound: to.isCompound)
        if to.timed || from.timed {
            // Seconds and reps don't convert: start the new exercise fresh.
            var p = prescribe(to, toScheme, history[to.id] ?? [], personal[to.id], starting)
            p.reason = tr("Swapped in for {0}. {1}", from.name, p.reason)
            return p
        }
        if (history[from.id] ?? []).isEmpty, starting != nil,
           let est = StartingWeights.forExercise(to, starting, reps: toScheme.repMax, rir: toScheme.targetRir) {
            // Neither lift has history: estimate the new exercise directly.
            return PlannedExercise(
                to, Array(repeating: PlannedSet(est, toScheme.repMax, toScheme.targetRir), count: toScheme.sets),
                tr("Swapped in for {0}. First time: about {1}, estimated on the light side. Ironcue calibrates after this session.", from.name, Units.w(est))
            )
        }
        let base = prescribe(from, fromScheme, history[from.id] ?? [], personal[from.id], starting)
        let baseWeight = base.sets.first?.weightKg
        let converted = SessionPlanner.convertLoad(from, to, baseWeight)
        let reps = to.isCompound == from.isCompound ? base.sets[0].reps : toScheme.repMax
        let sets = Array(repeating: PlannedSet(converted, reps, toScheme.targetRir), count: toScheme.sets)
        let reason: String
        if converted == nil {
            reason = tr("Swapped in for {0}. New exercise, so pick a weight for {1} reps with ~{2} left in the tank.", from.name, reps, toScheme.targetRir)
        } else if converted == 0 {
            reason = tr("Swapped in for {0}. Bodyweight: aim for {1} clean reps.", from.name, reps)
        } else {
            reason = tr("Swapped in for {0}: {1} converts to about {2}", from.name, Units.w(baseWeight ?? 0), Units.w(converted!)) +
                (to.equipType == .dumbbell ? tr(" per dumbbell") : "") +
                tr(". Rounded down to be safe; the coach recalibrates after this session.")
        }
        return PlannedExercise(to, sets, reason)
    }

    /// Main lift: compound first, then the one the user has the most history with (stable for ties).
    static func pickPrimary(_ c: [ExerciseInfo], _ h: [Int64: [ExerciseSession]]) -> ExerciseInfo {
        stableSorted(c) { a, b in
            if a.isCompound != b.isCompound { return a.isCompound }
            return (h[a.id]?.count ?? 0) > (h[b.id]?.count ?? 0)
        }[0]
    }

    /// Accessory: rotate to the least-recently-used option for variety (first on ties).
    static func pickAccessory(_ c: [ExerciseInfo], _ h: [Int64: [ExerciseSession]]) -> ExerciseInfo? {
        c.min { lastUsed($0, h) < lastUsed($1, h) }
    }

    private static func lastUsed(_ ex: ExerciseInfo, _ h: [Int64: [ExerciseSession]]) -> Int64 {
        h[ex.id]?.map(\.timestamp).max() ?? 0
    }

    // MARK: - "Why?" breakdown

    public static func explain(_ ex: ExerciseInfo, _ sch: Scheme, _ sessions: [ExerciseSession], _ personal: PersonalStats?) -> [String] {
        if ex.timed { return explainTimed(sessions) }
        var lines: [String] = []
        lines.append(tr("Target: {0}–{1} reps, {2} sets, stop ~{3} reps before failure.", sch.repMin, sch.repMax, sch.sets, sch.targetRir))
        if let last = sessions.filter({ !$0.sets.isEmpty }).max(by: { $0.timestamp < $1.timestamp }) {
            let setsTxt = last.sets.map { s in
                (s.weightKg > 0 ? "\(Units.num(s.weightKg))×\(s.reps)" : "\(s.reps)") + (s.rir.map { " @\($0)" } ?? "")
            }.joined(separator: ", ")
            lines.append(tr("Last time: {0}", setsTxt))
            let best = sessions.map(bestE1rm).max() ?? 0
            if best > 0 { lines.append(tr("Best estimated 1RM: {0}", Units.w(best))) }
        }
        lines.append(personal?.summary ?? tr("Still learning how you respond to this lift."))
        lines.append(tr("Progression: hit {0} reps on every set → weight goes up; miss {1} twice → weight comes down.", sch.repMax, sch.repMin))
        return lines
    }

    // MARK: - holds and carries (logged in seconds)

    /// Seconds per set for timed exercises: start at the bottom, add 5 s a session, settle at the top.
    public static let timedStart = 20
    public static let timedStep = 5
    public static let timedCap = 90

    static func explainTimed(_ sessions: [ExerciseSession]) -> [String] {
        var lines = [tr("Target: hold each set for the time shown, with good form.")]
        if let last = sessions.filter({ !$0.sets.isEmpty }).max(by: { $0.timestamp < $1.timestamp }) {
            lines.append(tr("Last time: {0}", last.sets.map { tr("{0} s", $0.reps) }.joined(separator: ", ")))
        }
        lines.append(tr("Progression: about {0} seconds more each session, up to {1} seconds.", timedStep, timedCap))
        return lines
    }

    static func prescribeTimed(_ ex: ExerciseInfo, _ sch: Scheme, _ sessions: [ExerciseSession]) -> PlannedExercise {
        let n = min(4, max(2, sch.sets))
        func sets(_ sec: Int) -> [PlannedSet] { Array(repeating: PlannedSet(0.0, sec, sch.targetRir), count: n) }
        guard let last = sessions.filter({ !$0.sets.isEmpty }).max(by: { $0.timestamp < $1.timestamp }) else {
            return PlannedExercise(ex, sets(timedStart),
                                   tr("New exercise: hold for about {0} seconds per set, and stop early if your form slips.", timedStart))
        }
        let shortest = max(0, last.sets.map(\.reps).min() ?? 0)
        if shortest >= timedCap {
            return PlannedExercise(ex, sets(timedCap), tr("You held {0} seconds or more. Keep it there, or try a harder variation.", timedCap))
        }
        let target = shortest < timedStart ? timedStart : min(timedCap, shortest + timedStep)
        return PlannedExercise(ex, sets(target),
                               tr("Last time your shortest set was {0} seconds → aim for {1} seconds on every set.", shortest, target))
    }

    // MARK: - per-exercise progression

    public static func prescribe(
        _ ex: ExerciseInfo, _ sch: Scheme, _ sessions: [ExerciseSession],
        _ personal: PersonalStats? = nil, _ starting: StartingEstimates? = nil
    ) -> PlannedExercise {
        if ex.timed { return prescribeTimed(ex, sch, sessions) }
        var p = prescribeRaw(ex, sch, sessions, personal, starting)
        if let line = safetyLine(ex) { p.reason += " " + line }
        if !Units.lbs { return p }
        // In lb mode, land every prescribed weight on a loadable 5 lb step.
        let step = stepOf(ex)
        p.sets = p.sets.map { s in
            guard let w = s.weightKg, w > 0 else { return s }
            var t = s
            t.weightKg = roundTo(w, step)
            return t
        }
        return p
    }

    /// Barbell squats, bench presses and deadlifts carry a short safety line.
    public static func safetyLine(_ ex: ExerciseInfo) -> String? {
        guard ex.equipType == .barbell else { return nil }
        switch ex.pattern {
        case .squat, .horizontalPush: return tr("Use safety bars or a spotter, and don't add weight if your form breaks.")
        case .hinge: return tr("Don't add weight if your form breaks (a rounding back is the sign to stop).")
        default: return nil
        }
    }

    public static let maxJumpShare = 0.10

    /// The biggest jump from `top`: about 10%, landing on a loadable step, but always at least one step.
    public static func maxJump(_ top: Double, _ step: Double) -> Double {
        step <= 0 ? top * maxJumpShare : max(step, (top * maxJumpShare / step).rounded(.down) * step)
    }

    /// Bar weight in kg (20 kg, or 45 lb in lb mode).
    public static func emptyBar() -> Double { Units.lbs ? 45 * Units.kgPerLb : 20.0 }

    static func prescribeRaw(
        _ ex: ExerciseInfo, _ sch: Scheme, _ sessions: [ExerciseSession],
        _ personal: PersonalStats?, _ starting: StartingEstimates?
    ) -> PlannedExercise {
        let sorted = stableSorted(sessions.filter { !$0.sets.isEmpty }) { $0.timestamp > $1.timestamp }
        let bodyweight = ex.equipType == .bodyweight
        func sets(_ w: Double?, _ reps: Int) -> [PlannedSet] {
            Array(repeating: PlannedSet(w, reps, sch.targetRir), count: sch.sets)
        }

        guard let last = sorted.first else {
            if bodyweight {
                return PlannedExercise(
                    ex, sets(0, sch.repMin),
                    tr("New exercise: do clean reps up to {0}, stopping ~{1} reps short of failure.", sch.repMax, sch.targetRir)
                )
            }
            if let est = StartingWeights.forExercise(ex, starting, reps: sch.repMax, rir: sch.targetRir) {
                return PlannedExercise(
                    ex, sets(est, sch.repMax),
                    tr("First time: about {0}", planned(est, stepOf(ex))) + (ex.equipType == .dumbbell ? tr(" per dumbbell") : "") +
                        tr(", estimated from people with your build and experience, and set on the light side on purpose. ") +
                        tr("If {0} reps feel easy, go up a step. Ironcue calibrates after this session.", sch.repMax)
                )
            }
            if ex.equipType == .barbell {
                // Careful first weights: the empty bar, then more only while every rep looks the same.
                return PlannedExercise(
                    ex, sets(emptyBar(), sch.repMax),
                    tr("First time: start with the empty bar ({0}) to learn the movement. ", Units.w(emptyBar())) +
                        tr("Add weight only if every rep looks the same. Next time Ironcue sets the weight for you.")
                )
            }
            return PlannedExercise(
                ex, sets(nil, sch.repMax),
                tr("New exercise: start light. Pick a weight you could lift for {0} reps with ~{1} left in the tank. ", sch.repMax, sch.targetRir) +
                    tr("Next time Ironcue sets the weight for you.")
            )
        }

        // Reps-only exercises ignore any weight typed in the past (there's no weight box for them now).
        let top = ex.repsOnly ? 0 : last.sets.map(\.weightKg).max()!
        let topSets = ex.repsOnly ? last.sets : last.sets.filter { $0.weightKg == top }
        let minReps = topSets.map(\.reps).min()!
        let rirs = last.sets.compactMap(\.rir)
        let avgRir = rirs.isEmpty ? Double(sch.targetRir) : Double(rirs.reduce(0, +)) / Double(rirs.count)
        let rirTxt = rirs.isEmpty ? "" : tr(" at ~{0} RIR", Fmt.oneDecimal(avgRir))
        let step = stepOf(ex)

        // ---- pure bodyweight: progress reps
        if bodyweight && top == 0 {
            let tooHard = !rirs.isEmpty && avgRir < Double(sch.targetRir - 1)
            let reps = max(1, tooHard ? minReps : minReps + 1)
            var reason = tooHard
                ? tr("Last time was a grind ({0} reps{1}). Match it today with better form.", minReps, rirTxt)
                : tr("Last time your weakest set was {0} reps{1} → aim for {2} on every set.", minReps, rirTxt, reps)
            if minReps >= sch.repMax + 5 {
                reason += ex.repsOnly ? tr(" You're past {0} reps; try a harder variation.", sch.repMax + 5)
                    : tr(" You're past {0} reps; move to a harder variation or add weight.", sch.repMax + 5)
            }
            return PlannedExercise(ex, sets(0, reps), reason)
        }

        func topOf(_ s: ExerciseSession) -> Double { s.sets.map(\.weightKg).max()! }

        // ---- coming back from a deload: return to the previous working weight
        if sorted.count > 1 {
            let prevTop = topOf(sorted[1])
            if top < prevTop * 0.93 {
                let back = min(prevTop, top + maxJump(top, step))
                return PlannedExercise(
                    ex, sets(back, sch.repMin),
                    back >= prevTop
                        ? tr("Deload done. Back to {0} for {1} reps; you should feel fresher.", planned(prevTop, step), sch.repMin)
                        : tr("Deload done. Heading back to {0}: {1} today for {2} reps (at most about 10% more than last time).", Units.w(prevTop), planned(back, step), sch.repMin)
                )
            }
        }

        // ---- stall detection (skipped if a deload already happened in the window)
        let window = min(3, sorted.count - 1)
        let recentDeload = window > 0 && (0..<window).contains { i in topOf(sorted[i]) < topOf(sorted[i + 1]) * 0.93 }
        if sorted.count >= 4 && !recentDeload {
            let recent = sorted.prefix(3).map(bestE1rm).max()!
            let before = bestE1rm(sorted[3])
            if before > 0 && recent <= before * 1.005 {
                let w = lower(roundTo(top * 0.9, step), top, step)
                return PlannedExercise(
                    ex, sets(w, sch.repMin + 1),
                    tr("Estimated 1RM hasn't improved in 3 sessions ({0} → {1}). ", Units.num(before), Units.w(recent)) +
                        tr("Deload ~10% to {0} this session, then build back up.", planned(w, step))
                )
            }
        }

        // ---- missed the bottom of the rep range
        if minReps < sch.repMin {
            var prevMissed = false
            if sorted.count > 1 {
                let prev = sorted[1]
                prevMissed = topOf(prev) == top && prev.sets.filter { $0.weightKg == top }.map(\.reps).min()! < sch.repMin
            }
            if prevMissed {
                let w = lower(roundTo(top * 0.95, step), top, step)
                return PlannedExercise(
                    ex, sets(w, sch.repMin),
                    tr("Missed {0} reps at {1} two sessions in a row → drop to {2} and rebuild.", sch.repMin, Units.w(top), planned(w, step))
                )
            }
            return PlannedExercise(
                ex, sets(top, sch.repMin),
                tr("Fell short of {0} reps last time ({1}). Same weight; aim for {2} clean reps per set.", sch.repMin, minReps, sch.repMin)
            )
        }

        // ---- hit the top of the range on every set → add weight (personalised)
        if minReps >= sch.repMax {
            if (personal?.confirmSessions ?? 1) >= 2 {
                var prevAlsoTop = false
                if sorted.count > 1 {
                    let prev = sorted[1]
                    prevAlsoTop = topOf(prev) == top && prev.sets.filter { $0.weightKg == top }.map(\.reps).min()! >= sch.repMax
                }
                if !prevAlsoTop {
                    return PlannedExercise(
                        ex, sets(top, sch.repMax),
                        tr("Hit {0} reps at {1}. Jumps have been tough on this lift, ", sch.repMax, Units.w(top)) +
                            tr("so confirm it once more before the weight goes up.")
                    )
                }
            }
            let easy = !rirs.isEmpty && avgRir >= Double(sch.targetRir + 2)
            let learned = personal?.incrementSteps ?? 1
            let multiplier = max(learned, easy ? 2 : 1)
            let cap = maxJump(top, step)
            let capped = step * Double(multiplier) > cap
            let inc = capped ? cap : step * Double(multiplier)
            let why = capped ? tr(" (kept to about 10% so the jump stays safe)")
                : learned >= 2 ? tr(" (bigger jump: you progress fast on this lift)") : (easy ? tr(" (double jump: it looked easy)") : "")
            return PlannedExercise(
                ex, sets(top + inc, sch.repMin),
                tr("Hit {0}+ reps on every set at {1}{2} → +{3}{4}. Reps reset to {5}.", sch.repMax, Units.w(top), rirTxt, Units.w(inc), why, sch.repMin)
            )
        }

        // ---- inside the range → add a rep (double progression)
        let tooHard = !rirs.isEmpty && avgRir < Double(sch.targetRir - 1)
        let reps = tooHard ? minReps : min(minReps + 1, sch.repMax)
        let reason = tooHard
            ? tr("Last session was a grind{0}. Same weight and reps; own them before adding more.", rirTxt)
            : tr("{0} × {1} last time{2} → aim for {3} reps. Weight goes up once you hit {4} on all sets.", Units.w(top), minReps, rirTxt, reps, sch.repMax)
        return PlannedExercise(ex, sets(top, reps), reason)
    }

    // MARK: - helpers

    public static func stepOf(_ ex: ExerciseInfo) -> Double { Units.stepKg(ex.equipType, ex.incrementKg) }

    /// "Too heavy today": about 5% lighter, at least one step, landing on a loadable step, never below one step.
    public static func lighterToday(_ current: Double, _ step: Double) -> Double {
        if step <= 0 || current <= step { return current }
        let target = (current * 0.95 / step).rounded(.down) * step
        let next = target >= current ? current - step : min(target, current - step)
        return max(step, next)
    }

    /// The weight as `prescribe` will plan it, so the coach's words and the plan show the same number.
    private static func planned(_ kg: Double, _ step: Double) -> String { Units.w(Units.lbs && kg > 0 ? roundTo(kg, step) : kg) }

    /// Kotlin's kotlin.math.round rounds halves to even; match it exactly.
    public static func roundTo(_ value: Double, _ step: Double) -> Double {
        step <= 0 ? value : max(0, (value / step).rounded(.toNearestOrEven) * step)
    }

    static func lower(_ candidate: Double, _ current: Double, _ step: Double) -> Double {
        candidate < current ? candidate : max(0, current - step)
    }
}

/// Kotlin's roundToInt: halves round up (toward +∞).
func roundToInt(_ v: Double) -> Int { Int((v + 0.5).rounded(.down)) }

/// Stable sort (Kotlin's sortedWith is stable; keep tie order identical).
func stableSorted<T>(_ a: [T], by areInIncreasingOrder: (T, T) -> Bool) -> [T] {
    a.enumerated().sorted { l, r in
        if areInIncreasingOrder(l.element, r.element) { return true }
        if areInIncreasingOrder(r.element, l.element) { return false }
        return l.offset < r.offset
    }.map(\.element)
}

public enum Clock {
    public static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
}
