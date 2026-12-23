import Foundation

/// One member's week. `hit`: they reached their own goal (or their share of the crew's, when they don't show theirs).
public struct RecapRow: Hashable, Sendable {
    public let id: String, done: Int, hit: Bool, record: String?
    public init(id: String, done: Int, hit: Bool, record: String?) { self.id = id; self.done = done; self.hit = hit; self.record = record }
}

/// The crew's finished week.
public struct CrewWeekRecap: Hashable, Sendable {
    public let monday: Date, total: Int, goal: Int, streakWeeks: Int, rows: [RecapRow]
    public init(monday: Date, total: Int, goal: Int, streakWeeks: Int, rows: [RecapRow]) { self.monday = monday; self.total = total; self.goal = goal; self.streakWeeks = streakWeeks; self.rows = rows }
    /// Everyone's plate is on the bar.
    public var full: Bool { !rows.isEmpty && rows.allSatisfy(\.hit) }
    public var reached: Bool { total >= goal }
}

/// The crew's recap: from Sunday 18:00 for the week that's ending, until Tuesday night. Same as Android CrewRecap.
public enum CrewRecap {
    public struct Session: Hashable, Sendable {
        public let userId: String, startedAt: Int64, record: String?
        public init(userId: String, startedAt: Int64, record: String? = nil) { self.userId = userId; self.startedAt = startedAt; self.record = record }
    }
    public struct Member: Hashable, Sendable {
        public let id: String, target: Int?
        public init(id: String, target: Int?) { self.id = id; self.target = target }
    }

    private static func iso(_ zone: TimeZone) -> Calendar { var c = Calendar(identifier: .iso8601); c.timeZone = zone; return c }

    /// The Monday of the week to look back on, or nil when it isn't time.
    public static func week(now: Int64, zone: TimeZone = .current) -> Date? {
        let cal = iso(zone), t = Date(timeIntervalSince1970: Double(now) / 1000)
        guard let monday = cal.dateInterval(of: .weekOfYear, for: t)?.start else { return nil }
        switch cal.component(.weekday, from: t) {   // 1 = Sunday
        case 1: return cal.component(.hour, from: t) >= 18 ? monday : nil
        case 2, 3: return cal.date(byAdding: .day, value: -7, to: monday)
        default: return nil
        }
    }

    /// Nil when nobody trained, for a crew of one, or for a crew made after that week.
    public static func make(sessions: [Session], members: [Member], weeklyGoal: Int, monday: Date, since: Int64, zone: TimeZone = .current) -> CrewWeekRecap? {
        guard members.count >= 2, let next = iso(zone).date(byAdding: .day, value: 7, to: monday) else { return nil }
        let from = Int64(monday.timeIntervalSince1970 * 1000), end = Int64(next.timeIntervalSince1970 * 1000) - 1
        guard since <= end else { return nil }
        let goal = min(42, max(1, weeklyGoal))
        let share = (goal + members.count - 1) / members.count
        var seen = Set<String>()
        let week = sessions.filter { $0.startedAt >= from && $0.startedAt <= end && seen.insert("\($0.userId) \($0.startedAt)").inserted }
        let rows = members.map { m -> RecapRow in
            let mine = week.filter { $0.userId == m.id }.sorted { $0.startedAt > $1.startedAt }
            return RecapRow(id: m.id, done: mine.count, hit: mine.count >= max(1, m.target ?? share), record: mine.compactMap(\.record).first)
        }
        let total = rows.reduce(0) { $0 + $1.done }
        guard total > 0 else { return nil }
        let streak = CrewGoals.compute(sessions.map { PairSession(userId: $0.userId, startedAt: $0.startedAt) }, members: members.map(\.id), weeklyGoal: goal, now: end, timeZone: zone, since: since).streakWeeks
        return CrewWeekRecap(monday: monday, total: total, goal: goal, streakWeeks: streak, rows: rows)
    }
}
