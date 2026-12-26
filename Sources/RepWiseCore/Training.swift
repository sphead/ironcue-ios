import Foundation

private let dayMs: Int64 = 24 * 3_600_000
private let weekMs: Int64 = 7 * dayMs

// MARK: - Warm-up sets (port of Training.kt)

public struct WarmupSet: Hashable, Sendable {
    public let weightKg: Double
    public let reps: Int
    public init(_ weightKg: Double, _ reps: Int) { self.weightKg = weightKg; self.reps = reps }
}

/// Ramp-up sets before a compound lift, sized from today's working weight.
public enum Warmups {
    /// Empty Olympic bar, in kg (45 lb when the user lifts in pounds).
    public static func barKg() -> Double { Units.lbs ? Plates.setup.barLb * Units.kgPerLb : Plates.setup.barKg }

    public static func forExercise(_ ex: ExerciseInfo, _ workingKg: Double?) -> [WarmupSet] {
        guard let w = workingKg, ex.isCompound, w > 0, ex.equipType != .bodyweight else { return [] }
        let step = ProgressionEngine.stepOf(ex)
        var out: [WarmupSet] = []
        let ramp: [(Double, Int)]
        var floorKg = 0.0
        if ex.equipType == .barbell {
            let bar = barKg()
            if w < bar + 2 * step { return [] }
            out.append(WarmupSet(bar, 10))
            floorKg = bar
            ramp = [(0.5, 8), (0.7, 5), (0.85, 3)]
        } else {
            ramp = [(0.5, 10), (0.75, 5)]
        }
        for (pct, reps) in ramp {
            let kg = (w * pct / step).rounded(.down) * step
            if kg <= floorKg || kg < step || kg >= w - step / 2 { continue }
            if let last = out.last, kg <= last.weightKg { continue }
            out.append(WarmupSet(kg, reps))
        }
        return out
    }
}

// MARK: - Plate calculator

/// All numbers in the unit the user sees (kg or lb).
public struct PlateLoad: Hashable, Sendable {
    public let bar: Double
    public let perSide: [Double]
    public let remainder: Double
    public let total: Double
    public var exact: Bool { remainder < 0.01 }
}

/// The user's own bar and plates (in their unit). Defaults: Olympic bar and the usual gym plates.
public struct PlateSetup: Codable, Hashable, Sendable {
    public var barKg: Double = 20
    public var barLb: Double = 45
    public var plateKg: Set<Double> = Set(Plates.kg)
    public var plateLb: Set<Double> = Set(Plates.lb)
    public init(barKg: Double = 20, barLb: Double = 45, plateKg: Set<Double> = Set(Plates.kg), plateLb: Set<Double> = Set(Plates.lb)) {
        self.barKg = barKg; self.barLb = barLb; self.plateKg = plateKg; self.plateLb = plateLb
    }
    public func bar(_ lbs: Bool) -> Double { lbs ? barLb : barKg }
    public func plates(_ lbs: Bool) -> [Double] { (lbs ? plateLb : plateKg).sorted(by: >) }
}

public enum Plates {
    public static let kg: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]
    public static let lb: [Double] = [45, 35, 25, 10, 5, 2.5]
    public static let barsKg: [Double] = [20, 15, 10, 7]
    public static let barsLb: [Double] = [45, 35, 25, 15]
    /// Set by the app from the user's saved choice.
    nonisolated(unsafe) public static var setup = PlateSetup()

    public static func load(_ totalKg: Double, lbs: Bool = Units.lbs, bar: Double? = nil, available: [Double]? = nil) -> PlateLoad {
        let bar = bar ?? setup.bar(lbs)
        let total = lbs ? (totalKg * Units.lbPerKg * 10).rounded(.toNearestOrEven) / 10 : (totalKg * 100).rounded(.toNearestOrEven) / 100
        var side = (total - bar) / 2
        var plates: [Double] = []
        if side > 0 {
            for p in (available ?? setup.plates(lbs)).sorted(by: >) {
                while side >= p - 1e-6 {
                    plates.append(p)
                    side -= p
                }
            }
        }
        return PlateLoad(bar: bar, perSide: plates, remainder: max(0, (side * 2 * 100).rounded(.toNearestOrEven) / 100), total: total)
    }
}

// MARK: - Program blocks (4–8 week cycles)

public enum BlockPhase: String, Codable, Sendable { case build, lighter, test }

public struct ProgramBlock: Codable, Hashable, Sendable {
    public var startedAt: Int64
    public var weeks: Int
    public init(startedAt: Int64, weeks: Int) {
        precondition((4...8).contains(weeks))
        self.startedAt = startedAt
        self.weeks = weeks
    }
}

public struct BlockStatus: Hashable, Sendable {
    public let week: Int
    public let weeks: Int
    public let phase: BlockPhase
    public init(week: Int, weeks: Int, phase: BlockPhase) { self.week = week; self.weeks = weeks; self.phase = phase }
}

public enum Programs {
    /// nil once the block is over. Build weeks, then one lighter week, then a test week.
    public static func status(_ block: ProgramBlock, _ now: Int64) -> BlockStatus? {
        if now < block.startedAt { return BlockStatus(week: 1, weeks: block.weeks, phase: .build) }
        let week = Int((now - block.startedAt) / weekMs) + 1
        if week > block.weeks { return nil }
        let phase: BlockPhase = week == block.weeks ? .test : (week == block.weeks - 1 ? .lighter : .build)
        return BlockStatus(week: week, weeks: block.weeks, phase: phase)
    }

    public static func note(_ s: BlockStatus) -> String {
        switch s.phase {
        case .build: return tr("Program week {0} of {1}: building. Lighter week in week {2}, test week in week {3}.", s.week, s.weeks, s.weeks - 1, s.weeks)
        case .lighter: return tr("Program week {0} of {1}: lighter week. Loads −10% and one set fewer so you recover and come back stronger.", s.week, s.weeks)
        case .test: return tr("Program week {0} of {1}: test week. Main lifts start with a heavy top set of 3, stopping with 1 rep left. Only go heavy if it feels right; skip it if anything hurts.", s.week, s.weeks)
        }
    }

    /// Heavy single set for test week: about 3 reps with 1 left, from your best recent estimated max.
    public static func topSetKg(_ ex: ExerciseInfo, _ sessions: [ExerciseSession]) -> Double? {
        let recent = stableSorted(sessions) { $0.timestamp > $1.timestamp }.prefix(3)
        guard let best = recent.map(ProgressionEngine.bestE1rm).max(), best > 0 else { return nil }
        let step = ProgressionEngine.stepOf(ex)
        // High-rep sets make big guesses: never more than about 20% above what you really lifted lately.
        let lifted = recent.flatMap(\.sets).map(\.weightKg).max() ?? 0
        return max(step, (min(best / (1 + 4 / 30.0), max(lifted * 1.2, lifted + step)) / step).rounded(.down) * step)
    }
}

// MARK: - Goal mode

/// targetKg is an estimated one-rep max.
public struct StrengthGoal: Codable, Hashable, Sendable {
    public var exerciseId: Int64
    public var targetKg: Double
    public var deadline: Int64
    public var createdAt: Int64
    public init(exerciseId: Int64, targetKg: Double, deadline: Int64, createdAt: Int64) {
        self.exerciseId = exerciseId
        self.targetKg = targetKg
        self.deadline = deadline
        self.createdAt = createdAt
    }
}

public enum GoalState: Sendable { case achieved, onTrack, behind, needData, missed }

public struct GoalStatus: Sendable {
    public let state: GoalState
    public let currentKg: Double?
    public let projectedKg: Double?
    public let neededPerWeekKg: Double?
    public let ratePerWeekKg: Double?
    public let weeksLeft: Double
    public let message: String
}

public enum Goals {
    public static func status(_ goal: StrengthGoal, name: String, points: [E1rmPoint], now: Int64) -> GoalStatus {
        let weeksLeft = max(0, Double(goal.deadline - now) / Double(weekMs))
        let current = stableSorted(points) { $0.timestamp < $1.timestamp }.suffix(3).map(\.value).max()
        let target = Units.w(goal.targetKg)
        if let c = current, c >= goal.targetKg {
            return GoalStatus(state: .achieved, currentKg: c, projectedKg: c, neededPerWeekKg: 0, ratePerWeekKg: nil, weeksLeft: weeksLeft,
                              message: tr("Goal reached: your estimated max on {0} is {1}, at or above {2}. Set a new one!", name, Units.w(c), target))
        }
        if now >= goal.deadline {
            return GoalStatus(state: .missed, currentKg: current, projectedKg: current, neededPerWeekKg: nil, ratePerWeekKg: nil, weeksLeft: 0,
                              message: tr("The deadline for {0} on {1} has passed", target, name) + (current.map { tr(" (you're at {0})", Units.w($0)) } ?? "") +
                                tr(". Progress still counts: set a new date and keep going."))
        }
        guard let c = current, let f = StatsCalculator.forecast(points, now: now) else {
            return GoalStatus(state: .needData, currentKg: current, projectedKg: nil, neededPerWeekKg: nil, ratePerWeekKg: nil, weeksLeft: weeksLeft,
                              message: tr("Log {0} a few more times over at least a week and I'll tell you if {1} is on track.", name, target))
        }
        let needed = (goal.targetKg - c) / max(weeksLeft, 0.1)
        let rate = f.kgPerWeek
        let projected = c + rate * weeksLeft
        if projected >= goal.targetKg {
            return GoalStatus(state: .onTrack, currentKg: c, projectedKg: projected, neededPerWeekKg: needed, ratePerWeekKg: rate, weeksLeft: weeksLeft,
                              message: tr("On track: at your pace ({0}/week) you'd reach about {1} by the deadline. You need {2}/week.", signed(rate), Units.w(projected), signed(needed)))
        }
        return GoalStatus(state: .behind, currentKg: c, projectedKg: projected, neededPerWeekKg: needed, ratePerWeekKg: rate, weeksLeft: weeksLeft,
                          message: tr("Behind: you need {0}/week but you're gaining {1}/week (about {2} by the deadline). ", signed(needed), signed(rate), Units.w(projected)) +
                            tr("Consistent sessions and a program block help; or give yourself more time."))
    }

    static func signed(_ kg: Double) -> String {
        let r = Double(roundToInt(Units.toDisplay(kg) * 10)) / 10
        let s = r == r.rounded(.towardZero) ? String(Int64(r)) : String(r)
        return (r > 0 ? "+" : "") + s + " " + Units.label
    }
}

// MARK: - Coming back after a break

public enum Comeback {
    /// Load multiplier after a break from this lift: 2–4 weeks off → 90%, 4+ weeks → 80%.
    public static func factor(_ daysOff: Int64) -> Double {
        daysOff >= 28 ? 0.8 : (daysOff >= 14 ? 0.9 : 1.0)
    }

    public static func daysSince(_ sessions: [ExerciseSession], _ now: Int64) -> Int64? {
        sessions.map(\.timestamp).max().map { (now - $0) / dayMs }
    }

    /// A break from training is this many days with no workout at all.
    public static let breakDays = 10

    /// Comeback mode: where you are in the return after a break from training.
    public struct Status: Equatable, Sendable {
        public let breakDays: Int
        public let sessionsDone: Int
        public let sessionsTotal: Int
        public let factor: Double
        public let lastBefore: Int64
    }

    /// Longer breaks start lighter and take more sessions to get back to full weights.
    public static func plan(_ breakDays: Int) -> (Double, Int) {
        if breakDays > 90 { return (0.65, 6) }
        if breakDays > 42 { return (0.75, 4) }
        if breakDays > 20 { return (0.85, 3) }
        return (0.9, 2)
    }

    /// Same rules as Android: needs at least 3 workouts before the break.
    public static func status(_ workoutTimes: [Int64], now: Int64) -> Status? {
        let t = Array(Set(workoutTimes)).sorted()
        guard t.count >= 3 else { return nil }
        let gaps = t.indices.map { i in (i + 1 < t.count ? t[i + 1] : now) - t[i] }
        guard let i = gaps.indices.last(where: { gaps[$0] >= Int64(breakDays) * dayMs }), i + 1 >= 3 else { return nil }
        let done = t.count - (i + 1)
        let days = Int(gaps[i] / dayMs)
        let (start, total) = plan(days)
        guard done < total else { return nil }
        return Status(breakDays: days, sessionsDone: done, sessionsTotal: total,
                      factor: start + (1 - start) * Double(done) / Double(total), lastBefore: t[i])
    }

    /// Heaviest working weight in the last session of this lift before the break.
    public static func referenceKg(_ sessions: [ExerciseSession], lastBefore: Int64) -> Double? {
        guard let s = sessions.filter({ $0.timestamp <= lastBefore }).max(by: { $0.timestamp < $1.timestamp }),
              let w = s.sets.map(\.weightKg).max(), w > 0 else { return nil }
        return w
    }
}
