import Foundation

public enum WinKind: String, Sendable { case week, strength, badge }

/// Something you just earned, told on one full screen (a slab of iron) with a picture to share.
/// `hiddenLines` and `hiddenSub` say the same without your weights. Same rules on Android (Wins.kt).
public struct Win: Hashable, Sendable {
    public let kind: WinKind
    public let lines: [String], top: String, sub: String
    public let hiddenLines: [String], hiddenSub: String
    public let medal: String?, tier: Int

    public init(kind: WinKind, lines: [String], top: String, sub: String, hiddenLines: [String]? = nil, hiddenSub: String? = nil, medal: String? = nil, tier: Int = 0) {
        self.kind = kind; self.lines = lines; self.top = top; self.sub = sub
        self.hiddenLines = hiddenLines ?? lines; self.hiddenSub = hiddenSub ?? sub
        self.medal = medal; self.tier = tier
    }
}

/// One line on the "My records" slab: the weight, or how much stronger when weights are hidden.
public struct WinRecord: Hashable, Sendable {
    public let name: String, shown: String, hidden: String
    public init(name: String, shown: String, hidden: String) { self.name = name; self.shown = shown; self.hidden = hidden }
}

public enum Wins {
    private static let weekMs = 604_800_000.0

    /// A long exercise name on two lines, split where the two halves are closest in length.
    public static func split(_ name: String) -> [String] {
        let t = Array(name.trimmingCharacters(in: .whitespaces).uppercased(with: Locale(identifier: I18n.lang)))
        guard t.count > 14, let at = t.indices.filter({ t[$0] == " " }).min(by: { max($0, t.count - $0 - 1) < max($1, t.count - $1 - 1) }) else { return [String(t)] }
        return [String(t[..<at]), String(t[(at + 1)...])]
    }

    /// The workout that completed your week: the one that brings the count to exactly your goal, so it shows once.
    public static func week(history: [LoggedSet], logged: [LoggedSet], daysPerWeek: Int, timeZone: TimeZone = .current) -> Win? {
        guard let done = logged.first else { return nil }
        let target = min(7, max(1, daysPerWeek))
        var starts: [Int64: Int64] = [:]
        for s in history where s.workoutId != done.workoutId { starts[s.workoutId] = s.startedAt }
        starts[done.workoutId] = done.startedAt
        let monday = WeekGoal.weekStart(done.startedAt, timeZone: timeZone)
        let week = starts.values.filter { WeekGoal.weekStart($0, timeZone: timeZone) == monday }.sorted()
        guard week.count == target else { return nil }
        let offset: (Int64) -> Int64 = { Int64(timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: Double($0) / 1000))) * 1000 }
        let streak = Streaks.compute(Array(starts.values), target: target, now: done.startedAt, offsetMs: offset).weeks
        let f = DateFormatter()
        f.locale = Locale(identifier: I18n.lang); f.timeZone = timeZone; f.dateFormat = "EEE"
        var days: [String] = []
        for t in week {
            let raw = f.string(from: Date(timeIntervalSince1970: Double(t) / 1000)).trimmingCharacters(in: CharacterSet(charactersIn: "."))
            let d = raw.prefix(1).uppercased() + raw.dropFirst()
            if days.last != d { days.append(d) }
        }
        return Win(kind: .week, lines: [streak > 1 ? tr("WEEK {0}", streak) : tr("WEEK"), tr("DONE")],
                   top: days.joined(separator: "  "), sub: tr("{0} of {1} workouts", week.count, target))
    }

    /// A strength goal this workout reached: it wasn't reached before, and it is now.
    public static func strength(_ goal: StrengthGoal, name: String, before: [E1rmPoint], today: E1rmPoint?, now: Int64) -> Win? {
        guard let today, today.value > 0, Goals.status(goal, name: name, points: before, now: now).state != .achieved else { return nil }
        let after = Goals.status(goal, name: name, points: before + [today], now: now)
        guard after.state == .achieved, let best = after.currentKg else { return nil }
        let sorted = before.sorted { $0.timestamp < $1.timestamp }
        let start = sorted.last { $0.timestamp <= goal.createdAt } ?? sorted.first
        let pct = start.flatMap { $0.value > 0 ? Int(((best / $0.value - 1) * 100).rounded()) : nil } ?? 0
        let weeks = max(1, Int((Double(now - goal.createdAt) / weekMs).rounded()))
        let lines = split(name)
        return Win(kind: .strength, lines: lines + [String(Int(Units.toDisplay(best).rounded()))], top: tr("Goal reached"), sub: tr("{0} estimated max", Units.label),
                   hiddenLines: lines + [pct > 0 ? "+\(pct)%" : tr("REACHED")],
                   hiddenSub: pct <= 0 ? tr("Goal reached") : weeks == 1 ? tr("Stronger in 1 week") : tr("Stronger in {0} weeks", weeks))
    }

    public static func badge(_ b: EarnedBadge) -> Win {
        Win(kind: .badge, lines: [], top: tr("New badge"), sub: b.def.title(), medal: b.def.medal(), tier: b.def.tier)
    }

    /// Your three strongest lifts. Hidden: how much your estimated max grew since your first workout with it.
    public static func records(_ sets: [LoggedSet], names: [Int64: String]) -> [WinRecord] {
        RecordsWall.top3(BestLifts.compute(sets, names: names)).map { b in
            let mine = sets.filter { $0.exerciseId == b.exerciseId && $0.weightKg > 0 }
            let first = mine.min { $0.startedAt < $1.startedAt }?.workoutId
            let start = mine.filter { $0.workoutId == first }.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max() ?? 0
            let pct = start > 0 ? Int(((b.bestMaxKg / start - 1) * 100).rounded()) : 0
            return WinRecord(name: b.name, shown: Units.w(b.weightKg), hidden: pct > 0 ? "+\(pct)%" : b.reps == 1 ? tr("1 rep") : tr("{0} reps", b.reps))
        }
    }
}
