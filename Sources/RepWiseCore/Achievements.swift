import Foundation

// MARK: - Badges: earned from what you've logged; nothing extra is stored. Same rules as Android Achievements.kt.

public enum BadgeKind: String, CaseIterable, Sendable { case workouts, streak, volume, records, plateClub = "plate_club", explorer, legDays = "leg_days", chinUp = "chin_up", comeback, year,
    warmedUp = "warmed_up", balanced, easyWeek = "easy_week", gymPartner = "gym_partner", crewGoal = "crew_goal", goodSport = "good_sport", finisher }

/// One badge. `threshold` is workouts, streak weeks, kg lifted, PR count, or plates per side.
public struct BadgeDef: Hashable, Sendable {
    public let kind: BadgeKind
    public let threshold: Int64
    public let tier: Int

    public var id: String { "\(kind.rawValue)-\(threshold)" }

    private func pounds() -> String {
        let n = Int64((Double(threshold) * Units.lbPerKg / 1000).rounded()) * 1000
        // Thousands separators by hand (same on every platform).
        var digits = Array(String(n)), out = ""
        while digits.count > 3 { out = "," + String(digits.suffix(3)) + out; digits.removeLast(3) }
        return String(digits) + out
    }

    /// Big text inside the hex medal.
    public func medal(lbs: Bool = Units.lbs) -> String {
        switch kind {
        case .workouts, .records, .plateClub, .explorer, .legDays, .chinUp, .warmedUp, .easyWeek, .gymPartner, .goodSport, .finisher: return "\(threshold)"
        case .balanced: return tr("{0} d", 30)
        case .crewGoal: return tr("{0} wk", threshold)
        case .comeback: return tr("{0} wk", threshold / 7)
        case .year: return tr("1 yr")
        case .streak: return tr("{0} wk", threshold)
        case .volume: return lbs ? "\(Int64((Double(threshold) * Units.lbPerKg / 1000).rounded()))k" : "\(threshold / 1000)t"
        }
    }

    public func title(lbs: Bool = Units.lbs) -> String {
        switch kind {
        case .workouts: return threshold == 1 ? tr("First workout") : tr("{0} workouts", threshold)
        case .streak: return tr("{0}-week streak", threshold)
        case .volume: return lbs ? tr("{0} lb lifted", pounds()) : tr("{0} tonnes lifted", threshold / 1000)
        case .records: return threshold == 1 ? tr("First personal record") : tr("{0} personal records", threshold)
        case .plateClub: return tr("{0}-plate club", threshold)
        case .explorer: return tr("Explorer")
        case .legDays: return tr("Leg day")
        case .chinUp: return tr("First chin-up")
        case .comeback: return tr("Comeback")
        case .year: return tr("One year")
        case .warmedUp: return tr("Warmed up")
        case .balanced: return tr("Balanced")
        case .easyWeek: return tr("Easy week")
        case .gymPartner: return tr("Gym partner")
        case .crewGoal: return tr("Crew goal")
        case .goodSport: return tr("Good sport")
        case .finisher: return tr("Finisher")
        }
    }

    public func description(lbs: Bool = Units.lbs) -> String {
        switch kind {
        case .workouts: return threshold == 1 ? tr("You logged your first workout.") : tr("You've finished {0} workouts.", threshold)
        case .streak: return tr("You hit your weekly goal {0} weeks in a row.", threshold)
        case .volume: return lbs ? tr("Every set you've logged adds up to {0} lb.", pounds())
                                 : tr("Every set you've logged adds up to {0} tonnes.", threshold / 1000)
        case .records: return threshold == 1 ? tr("You beat one of your own bests.") : tr("You've beaten your own bests {0} times.", threshold)
        case .plateClub: return tr("You lifted {0} on a barbell: {1} big plates on each side.",
                                   Units.w(Achievements.plateClubKg(Int(threshold), lbs: lbs)), threshold)
        case .explorer: return tr("You've logged {0} different exercises.", threshold)
        case .legDays: return tr("You've finished {0} leg workouts.", threshold)
        case .chinUp: return tr("You logged your first chin-up.")
        case .comeback: return tr("You came back after {0} weeks off.", threshold / 7)
        case .year: return tr("You've trained with Ironcue for a year.")
        case .warmedUp: return tr("You did your warm-up sets in {0} workouts.", threshold)
        case .balanced: return tr("No muscle group fell behind for 30 days.")
        case .easyWeek: return tr("You finished a lighter week. Recovery is part of the plan.")
        case .gymPartner: return tr("You trained live with someone {0} times.", threshold)
        case .crewGoal: return tr("Your crew hit its weekly goal {0} weeks in a row.", threshold)
        case .goodSport: return tr("You finished {0} duels, win or lose.", threshold)
        case .finisher: return tr("You finished a whole program.")
        }
    }
}

public struct EarnedBadge: Hashable, Sendable {
    public let def: BadgeDef
    public let earnedAt: Int64
    public init(def: BadgeDef, earnedAt: Int64) { self.def = def; self.earnedAt = earnedAt }
}

/// Where you stand on a badge you haven't earned yet (`current` and `target` in the badge's own unit).
public struct BadgeProgress: Hashable, Sendable {
    public let def: BadgeDef
    public let current: Double
    public let target: Double
    public var fraction: Double { target <= 0 ? 0 : min(1, max(0, current / target)) }
}

public struct Trophies: Sendable {
    public let earned: [EarnedBadge]
    public let next: [BadgeProgress]
}

public enum Achievements {
    private static let chinUps: Set<String> = ["Chin-Up", "Chin Ups", "Weighted Chin Ups"]
    public static let all: [BadgeDef] = {
        var a: [BadgeDef] = []
        for (i, n) in [1, 10, 25, 50, 100, 250, 500].enumerated() { a.append(BadgeDef(kind: .workouts, threshold: Int64(n), tier: i)) }
        for (i, n) in [2, 4, 8, 12, 26, 52].enumerated() { a.append(BadgeDef(kind: .streak, threshold: Int64(n), tier: i)) }
        for (i, n) in [10_000, 50_000, 100_000, 250_000, 500_000, 1_000_000].enumerated() { a.append(BadgeDef(kind: .volume, threshold: Int64(n), tier: i)) }
        for (i, n) in [1, 10, 25, 50, 100].enumerated() { a.append(BadgeDef(kind: .records, threshold: Int64(n), tier: i)) }
        for (i, n) in [1, 2, 3, 4].enumerated() { a.append(BadgeDef(kind: .plateClub, threshold: Int64(n), tier: i + 1)) }
        a += [BadgeDef(kind: .explorer, threshold: 25, tier: 0), BadgeDef(kind: .legDays, threshold: 10, tier: 1), BadgeDef(kind: .chinUp, threshold: 1, tier: 2),
              BadgeDef(kind: .comeback, threshold: 14, tier: 0), BadgeDef(kind: .year, threshold: 365, tier: 4)]
        a += [BadgeDef(kind: .warmedUp, threshold: 10, tier: 1), BadgeDef(kind: .balanced, threshold: 1, tier: 2), BadgeDef(kind: .easyWeek, threshold: 1, tier: 0)]
        a += [BadgeDef(kind: .gymPartner, threshold: 10, tier: 2), BadgeDef(kind: .crewGoal, threshold: 4, tier: 3), BadgeDef(kind: .goodSport, threshold: 5, tier: 2), BadgeDef(kind: .finisher, threshold: 1, tier: 4)]
        return a
    }()

    /// Bar + n big plates per side: 20 kg bar with 20 kg plates, or 45 lb bar with 45 lb plates.
    public static func plateClubKg(_ plates: Int, lbs: Bool) -> Double {
        lbs ? (45 + 90 * Double(plates)) * Units.kgPerLb : 20 + 40 * Double(plates)
    }

    /// Replays your history workout by workout and records when each badge was first earned.
    public static func compute(_ sets: [LoggedSet], infos: [Int64: ExerciseInfo], weeklyGoal: Int, lbs: Bool = Units.lbs,
                               facts: BadgeFacts = BadgeFacts(), offsetMs: (Int64) -> Int64 = Streaks.localOffset) -> Trophies {
        let goal = max(1, weeklyGoal)
        var earned: [String: EarnedBadge] = [:]
        let workouts = Dictionary(grouping: sets, by: \.workoutId).values
            .map { w in (w.map(\.startedAt).min() ?? 0, w) }
            .sorted { $0.0 < $1.0 }

        var count = 0.0, volume = 0.0, records = 0.0, heaviestBarbell = 0.0, bestStreak = 0.0
        var perWeek: [Int64: Int] = [:]
        var before: [LoggedSet] = []
        var tried = Set<Int64>(), legDays = 0.0, lastAt: Int64?
        let legs: Set<Muscle> = [.quads, .hamstrings, .glutes, .calves], dayMs: Int64 = 86_400_000
        let firstAt = workouts.first?.0 ?? 0
        var groupsOk = 0

        func award(_ kind: BadgeKind, _ value: Double, _ at: Int64) {
            for d in all where d.kind == kind && earned[d.id] == nil {
                let reached = kind == .plateClub ? value + 0.01 >= plateClubKg(Int(d.threshold), lbs: lbs) : value >= Double(d.threshold)
                if reached { earned[d.id] = EarnedBadge(def: d, earnedAt: at) }
            }
        }

        for (at, w) in workouts {
            count += 1
            volume += w.reduce(0) { $0 + $1.weightKg * Double($1.reps) }
            records += Double(Records.detect(w, before: before, names: [:]).filter { $0.kind != .heaviest }.count)
            if let top = w.filter({ infos[$0.exerciseId]?.equipType == .barbell }).map(\.weightKg).max() {
                heaviestBarbell = max(heaviestBarbell, top)
            }
            let wk = Streaks.weekIndex(at, offsetMs: offsetMs)
            perWeek[wk, default: 0] += 1
            if perWeek[wk, default: 0] >= goal {
                var run = 0.0, k = wk
                while perWeek[k, default: 0] >= goal { run += 1; k -= 1 }
                bestStreak = max(bestStreak, run)
            }
            award(.workouts, count, at)
            award(.volume, volume, at)
            award(.records, records, at)
            award(.streak, bestStreak, at)
            award(.plateClub, heaviestBarbell, at)
            tried.formUnion(w.map(\.exerciseId))
            // A leg workout: at least half of its sets train legs.
            if w.filter({ s in infos[s.exerciseId].map { legs.contains($0.muscle) } ?? false }).count * 2 >= w.count { legDays += 1 }
            award(.explorer, Double(tried.count), at)
            award(.legDays, legDays, at)
            if w.contains(where: { s in s.reps > 0 && chinUps.contains(infos[s.exerciseId]?.name ?? "") }) { award(.chinUp, 1, at) }
            if let l = lastAt { award(.comeback, Double((at - l) / dayMs), at) }
            award(.year, Double((at - firstAt) / dayMs), at)
            lastAt = at
            before += w
            if earned["balanced-1"] == nil {
                groupsOk = balancedGroups(before, infos: infos, daysPerWeek: goal, now: at)
                award(.balanced, groupsOk == Radar.axes.count ? 1 : 0, at)
            }
        }
        for k in BadgeFacts.kinds { award(k, Double(facts.count(k)), facts.reachedAt[k] ?? lastAt ?? 0) }

        let next: [BadgeProgress] = BadgeKind.allCases.compactMap { kind in
            guard let d = all.first(where: { $0.kind == kind && earned[$0.id] == nil }) else { return nil }
            switch kind {
            case .workouts: return BadgeProgress(def: d, current: count, target: Double(d.threshold))
            case .volume: return BadgeProgress(def: d, current: volume, target: Double(d.threshold))
            case .records: return BadgeProgress(def: d, current: records, target: Double(d.threshold))
            case .streak: return BadgeProgress(def: d, current: bestStreak, target: Double(d.threshold))
            case .plateClub: return BadgeProgress(def: d, current: heaviestBarbell, target: plateClubKg(Int(d.threshold), lbs: lbs))
            case .explorer: return BadgeProgress(def: d, current: Double(tried.count), target: Double(d.threshold))
            case .legDays: return BadgeProgress(def: d, current: legDays, target: Double(d.threshold))
            case .balanced: return BadgeProgress(def: d, current: Double(groupsOk), target: Double(Radar.axes.count))
            case .warmedUp, .gymPartner, .crewGoal, .goodSport:
                return facts.count(kind) == 0 ? nil : BadgeProgress(def: d, current: Double(facts.count(kind)), target: Double(d.threshold))
            // Surprises: not listed as something to work toward (nobody should stop training for a badge).
            case .chinUp, .comeback, .year, .easyWeek, .finisher: return nil
            }
        }
        return Trophies(earned: earned.values.sorted { $0.earnedAt > $1.earnedAt }, next: next)
    }

    /// How many of the 6 muscle groups got enough sets over the last 30 days (at least 60% of what your week needs).
    /// Zero until there are 8 workouts in those 30 days, so a single full-body day doesn't count.
    public static func balancedGroups(_ sets: [LoggedSet], infos: [Int64: ExerciseInfo], daysPerWeek: Int, now: Int64) -> Int {
        let from = now - 30 * 86_400_000
        let recent = sets.filter { $0.startedAt > from && $0.startedAt <= now }
        guard Set(recent.map(\.workoutId)).count >= 8 else { return 0 }
        let counts = Radar.counts(recent, muscleOf: infos.mapValues(\.muscle), from: from, to: now + 1)
        return Radar.target(daysPerWeek: daysPerWeek).filter { Double(counts[$0.key] ?? 0) >= Double($0.value) * 0.6 * 30 / 7 }.count
    }

    /// Badges earned by the workout that was just finished.
    public static func newlyEarned(before: Trophies, after: Trophies) -> [EarnedBadge] {
        let had = Set(before.earned.map(\.def.id))
        return after.earned.filter { !had.contains($0.def.id) }
            .sorted { (all.firstIndex(of: $0.def) ?? 0) < (all.firstIndex(of: $1.def) ?? 0) }
    }
}

// MARK: - All-time bests per exercise (the Records list)

public struct BestLift: Hashable, Sendable {
    public let exerciseId: Int64
    public let name: String
    /// Best estimated one-rep max, kg (0 for bodyweight-only exercises).
    public let bestMaxKg: Double
    public let weightKg: Double
    public let reps: Int
    public let at: Int64
    public let bodyweightOnly: Bool
}

public enum BestLifts {
    public static func compute(_ sets: [LoggedSet], names: [Int64: String]) -> [BestLift] {
        Dictionary(grouping: sets, by: \.exerciseId).compactMap { id, s -> BestLift? in
            guard let name = names[id] else { return nil }
            if s.allSatisfy({ $0.weightKg <= 0 }) {
                let top = s.max { $0.reps < $1.reps }!
                return BestLift(exerciseId: id, name: name, bestMaxKg: 0, weightKg: 0, reps: top.reps, at: top.startedAt, bodyweightOnly: true)
            }
            let top = s.filter { $0.weightKg > 0 }.max {
                ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) < ProgressionEngine.e1rm($1.weightKg, $1.reps, $1.rir)
            }!
            return BestLift(exerciseId: id, name: name, bestMaxKg: ProgressionEngine.e1rm(top.weightKg, top.reps, top.rir),
                            weightKg: top.weightKg, reps: top.reps, at: top.startedAt, bodyweightOnly: false)
        }.sorted {
            if $0.bodyweightOnly != $1.bodyweightOnly { return !$0.bodyweightOnly }
            if $0.bestMaxKg != $1.bestMaxKg { return $0.bestMaxKg > $1.bestMaxKg }
            return $0.reps > $1.reps
        }
    }
}


/// The Records wall: your top 3 lifts, newest records first, and a filter by muscle group.
public enum RecordsWall {
    /// The three heaviest lifts by estimated max (weighted exercises only).
    public static func top3(_ best: [BestLift]) -> [BestLift] {
        Array(best.filter { !$0.bodyweightOnly && $0.bestMaxKg > 0 }.sorted { $0.bestMaxKg > $1.bestMaxKg }.prefix(3))
    }

    /// Newest first, optionally only one muscle group.
    public static func list(_ best: [BestLift], muscleOf: [Int64: Muscle], group: MuscleGroup?) -> [BestLift] {
        best.filter { r in group == nil || muscleOf[r.exerciseId].map(MuscleGroup.of) == group }.sorted { $0.at > $1.at }
    }

    /// Set in the last 7 days.
    public static func isNew(_ r: BestLift, now: Int64) -> Bool { (0...7 * 86_400_000).contains(now - r.at) }
}

/// One lift's story for the Records wall: best set, most reps, biggest workout, best each month. Same as Android.
public struct LiftStory: Equatable, Sendable {
    public let exerciseId: Int64
    public let bestWeightKg: Double?, bestReps: Int?, bestAt: Int64?, bestMaxKg: Double
    public let mostReps: Int, mostRepsWeightKg: Double, mostRepsAt: Int64?
    public let bestWorkoutKg: Double, bestWorkoutAt: Int64?
    /// Best estimated max per calendar month, oldest first; 0 for months with no sets.
    public let monthly: [Double]
}

public enum LiftStories {
    public static func of(_ sets: [LoggedSet], exerciseId: Int64, now: Int64, months: Int = 8, calendar: Calendar = .current) -> LiftStory? {
        let mine = sets.filter { $0.exerciseId == exerciseId && $0.reps > 0 && $0.startedAt <= now }
        guard !mine.isEmpty else { return nil }
        let e = { (s: LoggedSet) in ProgressionEngine.e1rm(s.weightKg, s.reps, nil) }
        let best = mine.filter { $0.weightKg > 0 }.max { e($0) < e($1) }
        let mostReps = mine.max { ($0.reps, $0.weightKg) < ($1.reps, $1.weightKg) }!
        let byWorkout = Dictionary(grouping: mine, by: \.workoutId).mapValues { $0.reduce(0) { $0 + $1.weightKg * Double($1.reps) } }
        let top = byWorkout.max { $0.value < $1.value }
        let nowDate = Date(timeIntervalSince1970: Double(now) / 1000)
        let thisMonth = calendar.dateInterval(of: .month, for: nowDate)!.start
        let monthly: [Double] = (0..<months).reversed().map { back in
            let start = calendar.date(byAdding: .month, value: -back, to: thisMonth)!
            let end = calendar.date(byAdding: .month, value: 1, to: start)!
            let from = Int64(start.timeIntervalSince1970 * 1000), to = Int64(end.timeIntervalSince1970 * 1000)
            return mine.filter { $0.startedAt >= from && $0.startedAt < to && $0.weightKg > 0 }.map(e).max() ?? 0
        }
        return LiftStory(exerciseId: exerciseId, bestWeightKg: best?.weightKg, bestReps: best?.reps, bestAt: best?.startedAt, bestMaxKg: best.map(e) ?? 0,
                         mostReps: mostReps.reps, mostRepsWeightKg: mostReps.weightKg, mostRepsAt: mostReps.startedAt,
                         bestWorkoutKg: top?.value ?? 0, bestWorkoutAt: top.flatMap { t in mine.first { $0.workoutId == t.key }?.startedAt },
                         monthly: monthly)
    }
}
