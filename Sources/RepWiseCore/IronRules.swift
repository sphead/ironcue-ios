import Foundation

/// The iron pictures' rules, the same on Android (IronRules.kt): which piece a program makes, how far it is forged,
/// the plate a workout makes, one ring per week, what a weight compares to, and how far a goal has cracked.
public enum IronPiece: String, CaseIterable, Codable, Sendable {
    case kettlebell = "kb", dumbbell = "db", plate = "pl", handle = "hd"

    /// Each program always makes the same piece. Without a program it's the kettlebell.
    public static func of(program id: String?) -> IronPiece {
        guard let id else { return .kettlebell }
        switch id {
        case "upper_lower_12", "busy_week": return .kettlebell
        case "push_pull_legs", "dumbbells_only", "lean_strong": return .dumbbell
        case "first_steps", "strength_foundations", "glute_focus": return .plate
        default:
            let sum = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 100_003 }
            return allCases[sum % allCases.count]
        }
    }

    /// Without a program, your goal picks it: the same piece the starting pages promised.
    public static func of(program id: String?, goal: Goal?) -> IronPiece { if id == nil, let goal { return of(goal: goal) }; return of(program: id) }
    public static func of(goal: Goal) -> IronPiece {
        switch goal { case .strength: return .plate; case .hypertrophy: return .dumbbell; case .endurance: return .kettlebell }
    }
}

public enum Forge {
    public static let stages = 12

    /// The turning pictures come in five half-made shapes: 0 is raw iron, then 2, 4, 6, 8, 10.
    public static func turning(_ stage: Int) -> Int { stage <= 0 ? 0 : min(10, (stage + 1) / 2 * 2) }

    /// Which of the 13 pictures: 0 is raw iron, 12 is finished. It only looks finished when it is.
    public static func stage(_ part: Double) -> Int {
        guard part.isFinite, part > 0 else { return 0 }
        if part >= 1 { return stages }
        return min(max(Int(part * Double(stages)), 1), stages - 1)
    }

    /// How far a program is. An open-ended one (or none) goes round every 12 weeks' worth of workouts.
    public static func part(completed: Int, daysPerWeek: Int, weeks: Int?) -> Double {
        let total = max(1, max(1, daysPerWeek) * max(1, weeks ?? 12)), n = max(0, completed)
        if weeks != nil { return min(1, Double(n) / Double(total)) }
        return n > 0 && n % total == 0 ? 1 : Double(n % total) / Double(total)
    }
}

/// A finished piece on the shelf.
public struct ShelfPiece: Codable, Hashable, Sendable {
    public let program: String, at: Int64, workouts: Int
    public init(program: String, at: Int64, workouts: Int) { self.program = program; self.at = at; self.workouts = workouts }
    public var piece: IronPiece { IronPiece.of(program: program) }
}

/// The plate a workout makes: eight parts, one per muscle area, with a groove for each set (at most six).
public enum IronPlate {
    public static let parts = 8, maxGrooves = 6

    public static func part(_ m: Muscle) -> Int {
        switch m {
        case .chest: return 0
        case .back: return 1
        case .shoulders: return 2
        case .biceps: return 3
        case .triceps: return 4
        case .core: return 5
        case .quads, .hamstrings, .glutes: return 6
        case .calves: return 7
        }
    }

    public static func grooves(_ sets: [(Muscle, Int)]) -> [Int] {
        var out = [Int](repeating: 0, count: parts)
        for (m, n) in sets where n > 0 { out[part(m)] = min(maxGrooves, out[part(m)] + min(n, maxGrooves)) }
        return out
    }

    /// From a post: muscle keys as the server keeps them ("chest", "quads"). Unknown keys are left out.
    public static func grooves(keys: [(String, Int)]) -> [Int] {
        grooves(keys.compactMap { k, n in Muscle(rawValue: k.uppercased()).map { ($0, n) } })
    }
}

/// Training rings: one per week (Monday to Sunday), oldest first, at most 52. A week off is a 0.
public enum WeekRings {
    public static let keep = 52, week: Int64 = 604_800_000

    public static func of(_ starts: [Int64], now: Int64, timeZone: TimeZone = .current) -> [Int] {
        let past = starts.filter { $0 > 0 && $0 <= now }
        guard let first = past.min() else { return [] }
        let this = WeekGoal.weekStart(now, timeZone: timeZone), start = WeekGoal.weekStart(first, timeZone: timeZone)
        // Half a week added, so a clock change can't move a week.
        let count = min(keep, max(1, Int((this - start + week / 2) / week) + 1))
        var out = [Int](repeating: 0, count: count)
        for s in past {
            let back = Int((this - WeekGoal.weekStart(s, timeZone: timeZone) + week / 2) / week)
            if back >= 0, back < count { out[count - 1 - back] = min(7, out[count - 1 - back] + 1) }
        }
        return out
    }
}

/// "About one elephant": a weight as something real. Rough averages, never exact.
public enum RealThing: CaseIterable, Sendable {
    case dog, piano, horse, car, elephant, bus

    public var kg: Double {
        switch self { case .dog: return 32; case .piano: return 227; case .horse: return 454; case .car: return 1361; case .elephant: return 4536; case .bus: return 11_793 }
    }
    public var emoji: String {
        switch self { case .dog: return "🐕"; case .piano: return "🎹"; case .horse: return "🐎"; case .car: return "🚗"; case .elephant: return "🐘"; case .bus: return "🚌" }
    }

    /// The biggest thing it reaches, and how many. Nil for weights too small to compare.
    public static func of(_ kg: Double) -> (thing: RealThing, count: Int)? {
        guard kg.isFinite, kg >= dog.kg * 0.92, kg < 10_000_000, let t = allCases.last(where: { kg >= $0.kg * 0.92 }) else { return nil }
        return (t, max(1, Int((kg / t.kg).rounded())))
    }

    public static func text(_ kg: Double) -> String? {
        guard let (t, n) = of(kg) else { return nil }
        switch t {
        case .dog: return n == 1 ? tr("About one big dog") : tr("About {0} big dogs", n)
        case .piano: return n == 1 ? tr("About one piano") : tr("About {0} pianos", n)
        case .horse: return n == 1 ? tr("About one horse") : tr("About {0} horses", n)
        case .car: return n == 1 ? tr("About one small car") : tr("About {0} small cars", n)
        case .elephant: return n == 1 ? tr("About one elephant") : tr("About {0} elephants", n)
        case .bus: return n == 1 ? tr("About one city bus") : tr("About {0} city buses", n)
        }
    }
}

public enum GoalCracks {
    /// Cracks in the goal's number: none until you're at 60%, then more the closer you get. 100% breaks it.
    public static func count(_ current: Double, _ goal: Double) -> Int {
        guard current.isFinite, goal.isFinite, goal > 0, current > 0 else { return 0 }
        let p = min(1, current / goal)
        return p < 0.6 ? 0 : max(1, Int(((p - 0.6) / 0.4 * 16).rounded()))
    }
}

public enum LiftRace {
    /// Where a weight sits on the lane (0 to 1). The lane starts at 60% of the goal, or lower when the lift started lower.
    public static func at(_ kg: Double, from: Double, goal: Double) -> Double {
        let lo = min(goal * 0.6, from * 0.95), span = goal - lo
        guard span > 0, kg.isFinite else { return kg >= goal ? 1 : 0 }
        return min(1, max(0, (kg - lo) / span))
    }

    /// The heaviest set in the last 30 days, and the heaviest before that. `sets`: when (ms) and how heavy.
    public static func pair(_ sets: [(Int64, Double)], now: Int64) -> (then: Double, now: Double)? {
        let cut = now - 30 * 86_400_000
        let old = sets.filter { $0.0 <= cut && $0.1 > 0 }.map(\.1).max(), new = sets.filter { $0.0 > cut && $0.0 <= now && $0.1 > 0 }.map(\.1).max()
        guard let old, let new else { return nil }
        return (old, new)
    }
}

/// "Today you lift about 9,800 lb": every planned set with a weight, in kg. Nil when the plan has no weights yet.
public enum TodayLift {
    public static func kg(_ plan: WorkoutPlan?) -> Double? {
        let v = (plan?.items ?? []).filter { !$0.exercise.timed }.reduce(0.0) { a, e in
            a + e.sets.reduce(0.0) { b, s in
                guard let w = s.weightKg, w.isFinite, w > 0, s.reps > 0 else { return b }
                return b + w * Double(s.reps)
            }
        }
        return v >= 100 ? v : nil
    }
    /// Rounded, because it's a guess: to 100 above a thousand, else to 10.
    public static func round(_ shown: Double) -> Int { let by = shown >= 1000 ? 100.0 : 10; return Int((shown / by).rounded() * by) }
}
