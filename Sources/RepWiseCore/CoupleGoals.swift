import Foundation

/// A finished workout by one of the two partners (from the shared feed).
public struct PairSession: Hashable, Sendable {
    public let userId: String
    public let startedAt: Int64
    public init(userId: String, startedAt: Int64) { self.userId = userId; self.startedAt = startedAt }
}

public struct CoupleProgress: Equatable, Sendable {
    public let weeklyGoal: Int
    public let mine: Int
    public let theirs: Int
    public let streakWeeks: Int
    public let monthTogether: Int
    public let monthTarget: Int
    public let sameDays: Int
    public var together: Int { mine + theirs }
    public var weekDone: Bool { together >= weeklyGoal }
}

/// Same rules as Android's CoupleGoals: weeks run Monday to Sunday in the phone's time zone.
public enum CoupleGoals {
    public static func compute(
        _ sessions: [PairSession], me: String, partner: String, weeklyGoal: Int, now: Int64,
        timeZone: TimeZone = .current, linkedAt: Int64 = 0
    ) -> CoupleProgress {
        let goal = min(28, max(1, weeklyGoal))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        cal.firstWeekday = 2
        func day(_ ts: Int64) -> Date { cal.startOfDay(for: Date(timeIntervalSince1970: Double(ts) / 1000)) }
        func weekOf(_ d: Date) -> Date { cal.dateInterval(of: .weekOfYear, for: d)!.start }
        let ours = Array(Set(sessions.filter { ($0.userId == me || $0.userId == partner) && $0.startedAt <= now }))
        let today = day(now)
        let thisWeek = weekOf(today)
        let byWeek = Dictionary(grouping: ours) { weekOf(day($0.startedAt)) }
        let week = byWeek[thisWeek] ?? []

        let firstTs = max(linkedAt, ours.map(\.startedAt).min() ?? now)
        let firstWeek = weekOf(day(firstTs))
        var streak = 0
        var w = cal.date(byAdding: .weekOfYear, value: -1, to: thisWeek)!
        while w >= firstWeek, (byWeek[w]?.count ?? 0) >= goal {
            streak += 1
            w = cal.date(byAdding: .weekOfYear, value: -1, to: w)!
        }
        if week.count >= goal { streak += 1 }

        let monthStart = cal.dateInterval(of: .month, for: today)!.start
        let daysInMonth = cal.range(of: .day, in: .month, for: today)!.count
        let month = ours.filter { day($0.startedAt) >= monthStart }.count
        let sameDays = Dictionary(grouping: week) { day($0.startedAt) }.values
            .filter { s in s.contains { $0.userId == me } && s.contains { $0.userId == partner } }.count
        return CoupleProgress(
            weeklyGoal: goal,
            mine: week.filter { $0.userId == me }.count,
            theirs: week.filter { $0.userId == partner }.count,
            streakWeeks: streak,
            monthTogether: month,
            monthTarget: Int((Double(goal) * Double(daysInMonth) / 7).rounded(.up)),
            sameDays: sameDays
        )
    }
}
