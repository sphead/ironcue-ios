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
