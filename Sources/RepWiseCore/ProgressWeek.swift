import Foundation

/// Progress → This week: the two numbers and the "Muscles this week" card. Same rules on Android (ProgressWeek.kt).
public struct ProgressWeek: Hashable, Sendable {
    public let workouts: Int
    public let liftedKg: Double
    /// Lifted vs the same days of last week, in whole %. Nil when last week had nothing to compare with.
    public let changePct: Int?

    /// `items`: (started at ms, volume kg) per finished workout. Last week is compared up to the same moment,
    /// so a Tuesday isn't measured against a whole week.
    public static func compute(_ items: [(startedAt: Int64, volumeKg: Double)], now: Int64, timeZone: TimeZone = .current) -> ProgressWeek {
        let monday = WeekGoal.weekStart(now, timeZone: timeZone)
        let week: Int64 = 7 * 86_400_000
        let this = items.filter { $0.startedAt >= monday && $0.startedAt <= now }
        let last = items.filter { $0.startedAt >= monday - week && $0.startedAt <= now - week }
        let lifted = this.reduce(0) { $0 + $1.volumeKg }
        let before = last.reduce(0) { $0 + $1.volumeKg }
        let pct: Int? = before > 0 && lifted > 0 ? Int(((lifted - before) / before * 100).rounded()) : nil
        return ProgressWeek(workouts: this.count, liftedKg: lifted, changePct: pct)
    }
}

/// How much each body area got this week, for the coloured body picture.
public enum MuscleWeek {
    public enum Level: Int, Sendable { case none = 0, some = 1, done = 2 }

    /// Areas of the body pictures (front and back) each muscle colours in.
    public static func areas(_ m: Muscle) -> [String] {
        switch m {
        case .chest: return ["front_chest"]
        case .shoulders: return ["front_shoulders", "back_shoulders"]
        case .biceps: return ["front_arms"]
        case .triceps: return ["back_armsback"]
        case .core: return ["front_core"]
        case .quads: return ["front_legs"]
        case .hamstrings: return ["back_legsback"]
        case .glutes: return ["back_glutes"]
        case .calves: return ["front_calves", "back_calves"]
        case .back: return ["back_back", "back_upperback", "front_upperback"]
        }
    }

    /// Per muscle: done at half the weekly target or more, some when it got at least one set.
    public static func levels(_ weeklySets: [(Muscle, Int)], target: Int) -> [Muscle: Level] {
        let half = max(1, (max(1, target) + 1) / 2)
        var out: [Muscle: Level] = [:]
        for (m, n) in weeklySets { out[m] = n >= half ? .done : n > 0 ? .some : Level.none }
        return out
    }

    /// Muscle groups of the 3D bodies each muscle colours in (the texture's region names).
    public static func bodyGroups(_ m: Muscle) -> [String] {
        switch m {
        case .chest: return ["chest"]
        case .shoulders: return ["shoulders"]
        case .biceps: return ["arms"]
        case .triceps: return ["armsback"]
        case .core: return ["core"]
        case .quads: return ["legs"]
        case .hamstrings: return ["legsback"]
        case .glutes: return ["glutes"]
        case .calves: return ["calves"]
        case .back: return ["back", "upperback"]
        }
    }

    /// Sets per muscle between two times (e.g. last week, for the 3D bodies' "Last week").
    public static func setsPerMuscle(_ sets: [LoggedSet], muscleOf: [Int64: Muscle], from: Int64, to: Int64) -> [(Muscle, Int)] {
        var n: [Muscle: Int] = [:]
        for s in sets where s.startedAt >= from && s.startedAt < to { if let m = muscleOf[s.exerciseId] { n[m, default: 0] += 1 } }
        return Muscle.allCases.map { ($0, n[$0] ?? 0) }
    }

    /// How deep each 3D group's colour is: sets against the weekly target (0...1), strongest muscle per group.
    public static func bodyHeat(_ weeklySets: [(Muscle, Int)], target: Int) -> [String: Double] {
        var out: [String: Double] = [:]
        for (m, n) in weeklySets where n > 0 {
            let h = min(1, Double(n) / Double(max(1, target)))
            for g in bodyGroups(m) where (out[g] ?? 0) < h { out[g] = h }
        }
        return out
    }

    /// Big groups (chest, back, legs) with nothing yet this week: they pulse gently as a nudge.
    public static func behind(_ heat: [String: Double], workoutsThisWeek: Int) -> Set<String> {
        guard workoutsThisWeek > 0 else { return [] }
        return Set(["chest", "back", "legs"].filter { (heat[$0] ?? 0) == 0 })
    }

    /// Strongest level per 3D muscle group.
    public static func bodyLevels(_ levels: [Muscle: Level]) -> [String: Level] {
        var out: [String: Level] = [:]
        for (m, l) in levels where l != .none {
            for g in bodyGroups(m) where (out[g]?.rawValue ?? 0) < l.rawValue { out[g] = l }
        }
        return out
    }

    /// Strongest level per picture area.
    public static func areaLevels(_ levels: [Muscle: Level]) -> [String: Level] {
        var out: [String: Level] = [:]
        for (m, l) in levels where l != .none {
            for a in areas(m) where (out[a]?.rawValue ?? 0) < l.rawValue { out[a] = l }
        }
        return out
    }

    /// "Chest, shoulders and legs done." plus the big group (chest, back, legs) with nothing yet.
    public static func line(_ levels: [Muscle: Level]) -> String? {
        var groups: [MuscleGroup: Level] = [:]
        for (m, l) in levels {
            let g = MuscleGroup.of(m)
            if (groups[g]?.rawValue ?? 0) < l.rawValue { groups[g] = l }
        }
        if groups.values.allSatisfy({ $0 == .none }) { return nil }
        let done = MuscleGroup.allCases.filter { groups[$0] == .done }.map { $0.label.lowercased() }
        let behind = [MuscleGroup.chest, .back, .legs].first { (groups[$0] ?? .none) == .none }
        var parts: [String] = []
        if !done.isEmpty {
            let list = done.count == 1 ? done[0] : done.dropLast().joined(separator: ", ") + " " + tr("and") + " " + done.last!
            parts.append(tr("{0} done.", list.prefix(1).uppercased() + list.dropFirst()))
        } else {
            parts.append(tr("A start on a few muscles."))
        }
        if let b = behind { parts.append(tr("{0} hasn't had any sets yet.", b.label)) }
        return parts.joined(separator: " ")
    }
}
