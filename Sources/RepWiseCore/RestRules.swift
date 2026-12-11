import Foundation

/// How long to rest after a set, and when not to rest at all (supersets, drop sets). Same rules as Android RestRules.kt.
public enum RestRules {
    public static let heavy = 180, compound = 120, isolation = 75, core = 50, minSeconds = 15, maxSeconds = 600

    /// The big barbell lifts (English names).
    public static let heavyLifts: Set<String> = [
        "Back Squat", "Front Squat", "Pause Squat", "Barbell Box Squat", "Barbell Deadlift", "Sumo Deadlift", "Hex Bar Deadlift",
        "Rack Pull", "Barbell Bench Press", "Paused Bench Press", "Incline Barbell Bench Press", "Overhead Press", "Push Press",
        "Romanian Deadlift", "Barbell Row", "Pendlay Row", "Barbell Hip Thrust", "Weighted Pull-Up", "Weighted Dips",
    ]

    /// Rest for one exercise. `override` = your own time for it; `repsOnly` = an unloaded bodyweight move.
    public static func seconds(name: String, compound isCompound: Bool, pattern: Pattern?, repsOnly: Bool,
                               targetReps: Int?, override: Int? = nil) -> Int {
        if let o = override { return min(max(o, minSeconds), maxSeconds) }
        var s: Int
        if heavyLifts.contains(name) { s = heavy }
        else if pattern == .coreFlexion || pattern == .coreStability || repsOnly { s = core }
        else if isCompound { s = compound }
        else { s = isolation }
        let r = targetReps ?? 0
        if (1...5).contains(r) { s += 30 }
        if r >= 15 { s -= 15 }
        return min(max(s, 45), 240)
    }

    public struct Slot: Equatable, Sendable {
        public var order: Int, index: Int, group: Int?, drop: Bool, completed: Bool
        public init(order: Int, index: Int, group: Int?, drop: Bool, completed: Bool) {
            self.order = order; self.index = index; self.group = group; self.drop = drop; self.completed = completed
        }
    }

    /// Rest after logging `done` (already complete in `sets`): 0 = go straight on, else `base`.
    public static func restAfter(_ done: Slot, _ sets: [Slot], base: Int) -> Int {
        let block = sets.filter { $0.order == done.order }.sorted { $0.index < $1.index }
        if let next = block.first(where: { $0.index > done.index }), next.drop, !next.completed { return 0 }
        guard let g = done.group else { return base }
        let round = block.filter { !$0.drop && $0.index < done.index }.count - (done.drop ? 1 : 0)
        let partners = Array(Set(sets.filter { $0.group == g && $0.order != done.order }.map(\.order)))
        if partners.isEmpty { return base }
        let waiting = partners.contains { o in
            let normal = sets.filter { $0.order == o && !$0.drop }.sorted { $0.index < $1.index }
            return o > done.order && round >= 0 && round < normal.count && !normal[round].completed
        }
        return waiting ? 0 : base
    }

    /// Drop sets go on isolation, cable and machine moves, never on the heavy barbell lifts.
    public static func dropAllowed(name: String, compound isCompound: Bool, machineOrCable: Bool) -> Bool {
        !heavyLifts.contains(name) && (!isCompound || machineOrCable)
    }

    /// About 20 % lighter, rounded down to `increment` (never below one increment).
    public static func dropWeight(_ weightKg: Double, increment: Double = 2.5) -> Double {
        if weightKg <= 0 { return 0 }
        let inc = increment > 0 ? increment : 2.5
        let w = max((weightKg * 0.8 / inc).rounded(.down) * inc, inc)
        return w >= weightKg ? max(weightKg - inc, 0) : w
    }

    /// "A1", "A2", "B1"… for supersets, by workout order.
    public static func labels(_ blocks: [(order: Int, group: Int?)]) -> [Int: String] {
        let sorted = blocks.sorted { $0.order < $1.order }
        var letters: [Int] = []
        for b in sorted { if let g = b.group, !letters.contains(g), blocks.filter({ $0.group == g }).count >= 2 { letters.append(g) } }
        var out: [Int: String] = [:], seen: [Int: Int] = [:]
        for b in sorted {
            guard let g = b.group, let li = letters.firstIndex(of: g) else { continue }
            let n = (seen[g] ?? 0) + 1; seen[g] = n
            out[b.order] = "\(Character(UnicodeScalar(65 + li)!))\(n)"
        }
        return out
    }
}
