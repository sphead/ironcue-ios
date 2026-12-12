import Foundation

/// Spider (radar) charts: six muscle groups, each value 0...1. Same rules as Android Radar.kt.
public enum Radar {
    /// A radar only says something when the workout hit 3 or more of the 6 groups. Same as Android.
    public static func worthShowing(_ setsPerGroup: [Int]) -> Bool { setsPerGroup.filter { $0 > 0 }.count >= 3 }

    public static let axes: [MuscleGroup] = [.chest, .back, .shoulders, .arms, .legs, .core]

    private static let baseTarget: [MuscleGroup: Int] = [.chest: 10, .back: 12, .shoulders: 8, .arms: 8, .legs: 14, .core: 6]

    /// Target sets per group for `daysPerWeek` (fewer days → a bit fewer sets).
    public static func target(daysPerWeek: Int) -> [MuscleGroup: Int] {
        let f = min(max(Double(min(max(daysPerWeek, 1), 7)) / 4.0, 0.5), 1.25)
        return baseTarget.mapValues { max(Int((Double($0) * f).rounded()), 2) }
    }

    /// Completed sets per group in [from, to).
    public static func counts(_ sets: [LoggedSet], muscleOf: [Int64: Muscle], from: Int64, to: Int64) -> [MuscleGroup: Int] {
        var out = Dictionary(uniqueKeysWithValues: axes.map { ($0, 0) })
        for s in sets where s.startedAt >= from && s.startedAt < to {
            if let m = muscleOf[s.exerciseId] { out[MuscleGroup.of(m), default: 0] += 1 }
        }
        return out
    }

    /// Values on a shared scale: each axis against the largest of the series on that axis.
    public static func scaled(_ series: [[MuscleGroup: Int]]) -> [[Double]] {
        let top = Dictionary(uniqueKeysWithValues: axes.map { g in (g, max(series.map { $0[g] ?? 0 }.max() ?? 0, 1)) })
        return series.map { s in axes.map { g in min(max(Double(s[g] ?? 0) / Double(top[g]!), 0), 1) } }
    }

    /// Where a program puts its work (from its body map).
    public static func program(_ programId: String) -> [Double] {
        let l = BodyMap.levels(programId)
        func lv(_ a: BodyArea...) -> Double { Double(a.map { l[$0] ?? 0 }.max() ?? 0) / 2 }
        return [lv(.chest), lv(.back, .upperBack), lv(.shoulders), lv(.arms, .armsBack), lv(.legs, .legsBack, .glutes, .calves), lv(.core)]
            .map { min(max($0, 0.08), 1) }
    }

    /// What one exercise works: its main muscle fully, helpers by movement.
    public static func exercise(muscle: Muscle, pattern: Pattern?) -> [Double] {
        var v = Dictionary(uniqueKeysWithValues: axes.map { ($0, 0.08) })
        func add(_ g: MuscleGroup, _ x: Double) { v[g] = max(v[g] ?? 0, x) }
        switch pattern {
        case .horizontalPush: add(.shoulders, 0.5); add(.arms, 0.5)
        case .verticalPush: add(.arms, 0.5); add(.chest, 0.25); add(.core, 0.25)
        case .fly: add(.shoulders, 0.3)
        case .horizontalPull, .verticalPull: add(.arms, 0.5); add(.shoulders, 0.4)
        case .squat, .lunge: add(.core, 0.35)
        case .hinge: add(.back, 0.5); add(.core, 0.4)
        case .rearDelt: add(.back, 0.5)
        case .shrug: add(.shoulders, 0.4)
        default: break
        }
        add(MuscleGroup.of(muscle), 1)
        return axes.map { v[$0]! }
    }

    /// Start of this calendar week (Monday 00:00, local time), in ms.
    public static func monday(of now: Int64, calendar: Calendar = .current) -> Int64 {
        var cal = calendar; cal.firstWeekday = 2
        let d = Date(timeIntervalSince1970: Double(now) / 1000)
        let start = cal.dateInterval(of: .weekOfYear, for: d)?.start ?? cal.startOfDay(for: d)
        return Int64(start.timeIntervalSince1970 * 1000)
    }

    /// One plain line comparing two weeks, for the Sunday recap.
    public static func compareLine(_ now: [MuscleGroup: Int], _ before: [MuscleGroup: Int]) -> String {
        let up = axes.max { ((now[$0] ?? 0) - (before[$0] ?? 0)) < ((now[$1] ?? 0) - (before[$1] ?? 0)) }
        let diff = up.map { (now[$0] ?? 0) - (before[$0] ?? 0) } ?? 0
        if let up, diff > 0 { return tr("Most growth: {0}, {1} more sets than last week.", up.label, diff) }
        return tr("Same shape as last week.")
    }
}
