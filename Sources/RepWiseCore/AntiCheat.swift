import Foundation

/// Keeps competitions fair without accusing anyone. Same rules as Android AntiCheat.kt.
public enum AntiCheat {
    public static let minMinutes = 10, maxPerDay = 2, maxReps = 100
    public static let maxKg = 450.0
    /// A new best this much above the old one (+25 %) is checked before it counts.
    public static let jump = 1.25

    /// Logged as it happened (not typed in later): at least ~20 s per set and a few minutes overall.
    public static func loggedLive(minutes: Int, sets: Int) -> Bool { sets <= 0 || (minutes >= 3 && sets <= minutes * 3) }

    /// Counts toward boards, challenges and duels.
    public static func countsForCompetition(minutes: Int, sets: Int) -> Bool {
        minutes >= minMinutes && sets >= 1 && sets <= minutes * 3 / 2 + 3 && loggedLive(minutes: minutes, sets: sets)
    }

    public struct W: Equatable, Sendable {
        public var id: Int64, startedAt: Int64, minutes: Int, sets: Int
        public init(id: Int64, startedAt: Int64, minutes: Int, sets: Int) { self.id = id; self.startedAt = startedAt; self.minutes = minutes; self.sets = sets }
    }

    /// The workouts that count, at most `maxPerDay` per local day (the first ones of the day).
    public static func competitionWorkouts(_ ws: [W], calendar: Calendar = .current) -> [W] {
        let ok = ws.filter { countsForCompetition(minutes: $0.minutes, sets: $0.sets) }.sorted { $0.startedAt < $1.startedAt }
        var perDay: [DateComponents: Int] = [:]
        return ok.filter { w in
            let d = calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(w.startedAt) / 1000))
            perDay[d, default: 0] += 1
            return perDay[d]! <= maxPerDay
        }
    }

    /// A record worth a gold tag: within human limits and not a huge jump over your previous best.
    public static func plausibleRecord(weightKg: Double, reps: Int, previousBestKg: Double?) -> Bool {
        if weightKg > maxKg || reps > maxReps || weightKg < 0 || reps < 1 { return false }
        guard let prev = previousBestKg, prev >= 20 else { return true }
        return weightKg <= prev * jump
    }
}

/// Catches typos while logging. Same rules as Android TypoCheck.
public enum TypoCheck {
    public enum Result: Equatable {
        case ok
        case blocked(reason: String, suggestion: Double?)
        case suspicious(suggestion: Double)
    }

    public static func check(weightKg: Double, reps: Int, lastKg: Double?, bestKg: Double?, lbs: Bool) -> Result {
        let ref = lastKg.flatMap { $0 > 0 ? $0 : nil }
        if weightKg < 0 || reps < 0 { return .blocked(reason: tr("Numbers can't be negative."), suggestion: nil) }
        if weightKg > AntiCheat.maxKg {
            return .blocked(reason: tr("That's over {0}. Check the weight.", Units.w(AntiCheat.maxKg)), suggestion: ref.map { guess(weightKg, $0, lbs) })
        }
        if reps > AntiCheat.maxReps { return .blocked(reason: tr("That's over {0} reps. Check the reps.", AntiCheat.maxReps), suggestion: nil) }
        guard let ref, weightKg > 0 else { return .ok }
        let best = max(bestKg ?? 0, ref)
        let far = weightKg > best * 2 || weightKg > ref * 3 || weightKg < ref / 3
        return far ? .suspicious(suggestion: guess(weightKg, ref, lbs)) : .ok
    }

    private static func guess(_ weightKg: Double, _ ref: Double, _ lbs: Bool) -> Double {
        let lb = 0.45359237
        let c = [weightKg / 10, weightKg * 10, lbs ? weightKg * lb : weightKg / lb, lbs ? weightKg / lb : weightKg * lb]
            .filter { $0 > 0 && $0 <= AntiCheat.maxKg }
        let g = c.min { abs($0 - ref) < abs($1 - ref) } ?? ref
        return abs(g - ref) <= ref * 0.35 ? g : ref
    }
}

/// The workout clock: building a workout is planning; the clock starts at the first logged set or Start.
public enum WorkoutClock {
    public static let firstSetMs: Int64 = 60_000
    public static func started(anyLogged: Bool, startTapped: Bool) -> Bool { anyLogged || startTapped }
    public static func startFor(firstSetAt: Int64, createdAt: Int64) -> Int64 { max(createdAt, firstSetAt - firstSetMs) }
}

/// Badges on community posts: a safe key per badge ("streak_4"), and which badges a workout earned.
public enum PostBadges {
    public static func key(_ d: BadgeDef) -> String { d.id.replacingOccurrences(of: "-", with: "_") }
    public static func fromKey(_ k: String) -> BadgeDef? { Achievements.all.first { key($0) == k } }
    public static func earnedIn(_ earned: [EarnedBadge], startedAt: Int64, finishedAt: Int64) -> [BadgeDef] {
        Array(earned.filter { $0.earnedAt >= startedAt && $0.earnedAt <= finishedAt + 60_000 }.sorted { $0.def.tier > $1.def.tier }.map(\.def).prefix(5))
    }
}
