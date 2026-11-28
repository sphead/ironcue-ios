import Foundation

// MARK: - Fair fight: partners compare how much each improved on their own lifts.

public struct FairScore: Equatable, Sendable {
    public let pct: Double?
    public let lifts: Int
    public let sessions: Int
    public init(pct: Double?, lifts: Int, sessions: Int) { self.pct = pct; self.lifts = lifts; self.sessions = sessions }
}

/// Same rules as Android's FairFight.
public enum FairFight {
    public static let baselineDays: Int64 = 84
    public static let cap = 0.5

    public static func score(_ history: [Int64: [ExerciseSession]], periodStart: Int64, periodEnd: Int64) -> FairScore {
        let baseStart = periodStart - baselineDays * 86_400_000
        let changes: [Double] = history.values.compactMap { sessions in
            guard let base = sessions.filter({ $0.timestamp >= baseStart && $0.timestamp < periodStart }).map(ProgressionEngine.bestE1rm).max(),
                  let now = sessions.filter({ $0.timestamp >= periodStart && $0.timestamp < periodEnd }).map(ProgressionEngine.bestE1rm).max(),
                  base > 0, now > 0 else { return nil }
            return min(cap, max(-cap, (now - base) / base))
        }
        let sessions = Set(history.values.flatMap { $0 }.filter { $0.timestamp >= periodStart && $0.timestamp < periodEnd }.map(\.timestamp)).count
        let pct = changes.isEmpty ? nil : Double(roundToInt(changes.reduce(0, +) / Double(changes.count) * 1000)) / 10
        return FairScore(pct: pct, lifts: changes.count, sessions: sessions)
    }

    /// Crew leaderboard: highest improvement first; within 0.2% the one who trained more often ranks higher.
    /// People without a score yet go last, in the given order.
    public static func ranking<K>(_ entries: [(K, FairScore?)]) -> [(K, FairScore?)] {
        let scored = entries.filter { $0.1?.pct != nil }.sorted { a, b in
            let pa = a.1!.pct!, pb = b.1!.pct!
            if abs(pa - pb) >= 0.2 { return pa > pb }
            return a.1!.sessions > b.1!.sessions
        }
        return scored + entries.filter { $0.1?.pct == nil }
    }

    public enum Verdict: Sendable { case me, partner, tie, notYet }

    public static func verdict(mine: FairScore?, theirs: FairScore?) -> Verdict {
        guard let m = mine, let t = theirs, let a = m.pct, let b = t.pct else { return .notYet }
        if abs(a - b) >= 0.2 { return a > b ? .me : .partner }
        if m.sessions == t.sessions { return .tie }
        return m.sessions > t.sessions ? .me : .partner
    }
}

// MARK: - Synced program: shared training days and day type; each keeps their own weights.

public enum SyncSplit: String, CaseIterable, Sendable {
    case fullBody = "FULL_BODY", upperLower = "UPPER_LOWER", pushPullLegs = "PUSH_PULL_LEGS"

    public var days: [DayType] {
        switch self {
        case .fullBody: return [.fullBody]
        case .upperLower: return [.upper, .lower]
        case .pushPullLegs: return [.push, .pull, .legs]
        }
    }

    public var label: String {
        switch self {
        case .fullBody: return tr("Full body")
        case .upperLower: return tr("Upper / Lower")
        case .pushPullLegs: return tr("Push / Pull / Legs")
        }
    }

    public static func suggested(_ a: Int, _ b: Int) -> SyncSplit {
        let d = min(a, b)
        return d <= 3 ? .fullBody : (d == 4 ? .upperLower : .pushPullLegs)
    }
}

public struct SyncedDay: Equatable, Sendable {
    public let date: Date
    public let day: DayType
    public let trainingDay: Bool
}

/// Weekdays use ISO numbers: 1 = Monday … 7 = Sunday (same as the server and Android).
public enum SyncedSchedule {
    static func calendar(_ tz: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        return c
    }

    public static func isoWeekday(_ date: Date, _ cal: Calendar) -> Int {
        let w = cal.component(.weekday, from: date) // 1 = Sunday
        return w == 1 ? 7 : w - 1
    }

    public static func mondayOf(_ date: Date, timeZone: TimeZone = .current) -> Date {
        let cal = calendar(timeZone)
        let d = cal.startOfDay(for: date)
        return cal.date(byAdding: .day, value: -(isoWeekday(d, cal) - 1), to: d)!
    }

    public static func dayFor(_ split: SyncSplit, days: Set<Int>, anchor: Date, date: Date, timeZone: TimeZone = .current) -> SyncedDay {
        let cal = calendar(timeZone)
        let a = cal.startOfDay(for: anchor), d0 = cal.startOfDay(for: date)
        let rotation = split.days
        let isTraining = days.contains(isoWeekday(d0, cal))
        guard !days.isEmpty, d0 >= a else { return SyncedDay(date: d0, day: rotation[0], trainingDay: isTraining) }
        let span = cal.dateComponents([.day], from: a, to: d0).day ?? 0
        let weeks = span / 7
        var count = weeks * days.count
        var d = cal.date(byAdding: .day, value: weeks * 7, to: a)!
        while d < d0 {
            if days.contains(isoWeekday(d, cal)) { count += 1 }
            d = cal.date(byAdding: .day, value: 1, to: d)!
        }
        return SyncedDay(date: d0, day: rotation[count % rotation.count], trainingDay: isTraining)
    }

    public static func upcoming(_ split: SyncSplit, days: Set<Int>, anchor: Date, from: Date, count n: Int = 4, timeZone: TimeZone = .current) -> [SyncedDay] {
        guard !days.isEmpty else { return [] }
        let cal = calendar(timeZone)
        var out: [SyncedDay] = []
        var d = cal.startOfDay(for: from)
        while out.count < n {
            if days.contains(isoWeekday(d, cal)) { out.append(dayFor(split, days: days, anchor: anchor, date: d, timeZone: timeZone)) }
            d = cal.date(byAdding: .day, value: 1, to: d)!
        }
        return out
    }
}

/// One thing a person did in a live session (a set logged or undone, a rest started, finishing).
public struct LiveMark: Hashable, Sendable {
    public let type: String, userId: String, name: String, at: Int64
    public var exercise: String?, set: Int?, weightKg: Double?, reps: Int?, seconds: Int?
    public init(type: String, userId: String, name: String, at: Int64, exercise: String? = nil, set: Int? = nil,
                weightKg: Double? = nil, reps: Int? = nil, seconds: Int? = nil) {
        self.type = type; self.userId = userId; self.name = name; self.at = at
        self.exercise = exercise; self.set = set; self.weightKg = weightKg; self.reps = reps; self.seconds = seconds
    }
}

public struct LiveSetDone: Hashable, Sendable {
    public let set: Int, weightKg: Double, reps: Int
    public init(set: Int, weightKg: Double, reps: Int) { self.set = set; self.weightKg = weightKg; self.reps = reps }
}

public struct LiveExercise: Hashable, Sendable {
    public let name: String, done: [LiveSetDone], planned: Int?
    public var complete: Bool { planned.map { done.count >= $0 } ?? false }
}

/// Where someone is in a live session: what they're on, whether they're resting, and everything done so far.
public struct LiveProgress: Hashable, Sendable {
    public let userId: String, name: String
    public let current: String?
    public let currentDone: Int, currentOf: Int?
    public let last: LiveSetDone?
    /// Seconds of rest left; nil when not resting (a set logged after the rest ends it).
    public let restLeft: Int?
    public let finished: Bool
    /// Plan exercises first (in plan order), then any others they did.
    public let exercises: [LiveExercise]
    public var setsDone: Int { exercises.reduce(0) { $0 + $1.done.count } }
}

public enum LiveTracker {
    /// `plan` is the session plan (exercise, planned sets) in order.
    public static func progress(_ events: [LiveMark], userId: String, fallbackName: String,
                                plan: [(String, Int)], now: Int64) -> LiveProgress {
        let theirs = events.filter { $0.userId == userId }.sorted { $0.at < $1.at }
        var sets: [String: [Int: LiveSetDone]] = [:]
        var order: [String] = []
        var current: String?
        var last: LiveSetDone?
        var restUntil: Int64?
        var finished = false
        for e in theirs {
            switch e.type {
            case "set":
                guard let ex = e.exercise else { continue }
                let s = LiveSetDone(set: e.set ?? 0, weightKg: e.weightKg ?? 0, reps: e.reps ?? 0)
                if sets[ex] == nil { order.append(ex) }
                sets[ex, default: [:]][s.set] = s
                current = ex; last = s
                restUntil = nil                  // logging a set ends any rest
            case "unset":
                guard let ex = e.exercise else { continue }
                sets[ex]?[e.set ?? 0] = nil
                if ex == current { last = sets[ex]?.values.max { $0.set < $1.set } }
            case "rest": restUntil = e.at + Int64(e.seconds ?? 0) * 1000
            case "finish": finished = true; restUntil = nil
            default: break
            }
        }
        let planned = Dictionary(plan, uniquingKeysWith: { a, _ in a })
        let names = plan.map(\.0) + order.filter { planned[$0] == nil }
        let exercises = names.map { n in
            LiveExercise(name: n, done: (sets[n].map { Array($0.values) } ?? []).sorted { $0.set < $1.set }, planned: planned[n])
        }
        let cur = current ?? plan.first?.0
        let left = restUntil.map { Int(($0 - now + 999) / 1000) }.flatMap { $0 > 0 && !finished ? $0 : nil }
        return LiveProgress(
            userId: userId,
            name: theirs.last { !$0.name.isEmpty }?.name ?? fallbackName,
            current: cur,
            currentDone: cur.flatMap { sets[$0]?.count } ?? 0,
            currentOf: cur.flatMap { planned[$0] },
            last: last, restLeft: left, finished: finished, exercises: exercises
        )
    }
}
