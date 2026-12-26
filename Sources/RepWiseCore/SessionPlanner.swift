import Foundation

/// Time budgeting (time-boxed sessions) and exercise swaps (gym-crowd swaps, areas to avoid).
/// Port of SessionPlanner.kt; behaviour must match.
public enum SessionPlanner {
    static let workSec = 40.0
    static let warmupMin = 5.0
    static let supersetRestSec = 75.0
    static let growSlackMin = 7
    static let shrinkToleranceMin = 1.0
    static let maxSets = 5
    static let maxExtraSets = 2

    public static func restSeconds(_ ex: ExerciseInfo) -> Double { ex.isCompound ? 150 : 90 }

    /// Groups items by superset (first-occurrence order, like Kotlin's groupBy).
    private static func groups(_ items: [PlannedExercise]) -> [[PlannedExercise]] {
        var keys: [Int] = []
        var map: [Int: [PlannedExercise]] = [:]
        for (i, p) in items.enumerated() {
            let k = p.supersetGroup ?? -(i + 1)
            if map[k] == nil { keys.append(k) }
            map[k, default: []].append(p)
        }
        return keys.map { map[$0]! }
    }

    public static func estimateMinutes(_ items: [PlannedExercise]) -> Double {
        var sec = 0.0
        for group in groups(items) {
            if group.count == 1 {
                let p = group[0]
                sec += Double(p.sets.count) * (workSec + restSeconds(p.exercise))
            } else {
                let most = group.map { $0.sets.count }.max()!
                sec += Double(most) * (Double(group.count) * workSec + supersetRestSec)
            }
        }
        return warmupMin + sec / 60.0
    }

    /// Minutes for each exercise, in order, without the warm-up: together with one warm-up they make `estimateMinutes`.
    public static func minutesEach(_ items: [PlannedExercise]) -> [Double] {
        items.map { p in
            let group = p.supersetGroup == nil ? [p] : items.filter { $0.supersetGroup == p.supersetGroup }
            return (estimateMinutes(group) - warmupMin) / Double(group.count)
        }
    }

    /// Fits a plan to `budgetMin` minutes, in both directions (see SessionPlanner.kt for the order).
    public static func fitToTime(_ items: [PlannedExercise], _ budgetMin: Int) -> ([PlannedExercise], [String]) {
        if items.isEmpty { return (items, []) }
        let est = estimateMinutes(items)
        if est > Double(budgetMin) + shrinkToleranceMin { return shrink(items, budgetMin) }
        if est < Double(budgetMin - growSlackMin) { return grow(items, budgetMin) }
        return (items, [])
    }

    private static func shrink(_ items: [PlannedExercise], _ budgetMin: Int) -> ([PlannedExercise], [String]) {
        var list = items
        var notes: [String] = []
        func fits() -> Bool { estimateMinutes(list) <= Double(budgetMin) + shrinkToleranceMin }

        // 1. supersets
        var queue = list.filter { !$0.primary && $0.supersetGroup == nil }
        var group = list.compactMap(\.supersetGroup).max() ?? 0
        var paired: [Int64: Int] = [:]
        while queue.count >= 2 {
            let a = queue.removeFirst()
            guard let bIndex = queue.firstIndex(where: { $0.exercise.muscle != a.exercise.muscle }) else { continue }
            let b = queue.remove(at: bIndex)
            group += 1
            paired[a.exercise.id] = group
            paired[b.exercise.id] = group
        }
        if !paired.isEmpty {
            list = regroup(list.map { p in
                guard let g = paired[p.exercise.id] else { return p }
                var q = p; q.supersetGroup = g; return q
            })
        }

        // 2. trim accessory sets
        if !fits() {
            var trimmed = false
            list = list.map { p in
                if !p.primary && p.sets.count > 2 { trimmed = true; var q = p; q.sets = Array(p.sets.prefix(2)); return q }
                return p
            }
            if trimmed { notes.append(tr("accessories trimmed to 2 sets")) }
        }

        // 3. drop accessories from the end
        while !fits() && list.count > 2 {
            guard let idx = list.lastIndex(where: { !$0.primary }) else { break }
            let victim = list.remove(at: idx)
            notes.append("dropped \(victim.exercise.name)")
        }
        list = cleanupGroups(list)

        // 4. one set less on main lifts
        if !fits() {
            var trimmed = false
            list = list.map { p in
                if p.primary && p.sets.count > 2 { trimmed = true; var q = p; q.sets.removeLast(); return q }
                return p
            }
            if trimmed { notes.append(tr("main lifts trimmed by 1 set")) }
        }

        // 5. drop main lifts from the end, keeping at least 2 exercises
        while !fits() && list.count > 2 {
            let victim = list.removeLast()
            notes.append("dropped \(victim.exercise.name)")
        }
        list = cleanupGroups(list)

        // 6. everything down to 2 sets
        if !fits() {
            list = list.map { p in
                if p.sets.count > 2 { var q = p; q.sets = Array(p.sets.prefix(2)); return q }
                return p
            }
            notes.append(tr("every exercise at 2 sets"))
        }
        if !fits() { notes.append(tr("the shortest safe version still takes about {0} min", roundToInt(estimateMinutes(list)))) }

        let supersetNotes = groups(list.filter { $0.supersetGroup != nil })
            .map { g in "superset " + g.map(\.exercise.name).joined(separator: " + ") }
        return (list, supersetNotes + notes)
    }

    private static func grow(_ items: [PlannedExercise], _ budgetMin: Int) -> ([PlannedExercise], [String]) {
        var list = items
        var original: [Int64: Int] = [:]
        for p in items { original[p.exercise.id] = p.sets.count }
        var added = 0
        // Main lifts first, then the rest; one set per exercise per round (stable order).
        let order = stableSorted(Array(list.indices)) { (list[$0].primary ? 0 : 1) < (list[$1].primary ? 0 : 1) }
        var progress = true
        while progress {
            progress = false
            for i in order {
                let p = list[i]
                let base = original[p.exercise.id] ?? p.sets.count
                if p.sets.isEmpty || p.sets.count >= maxSets || p.sets.count >= base + maxExtraSets { continue }
                var candidate = list
                candidate[i].sets.append(p.sets.last!)
                if estimateMinutes(candidate) <= Double(budgetMin) {
                    list = candidate
                    added += 1
                    progress = true
                }
            }
        }
        if added == 0 { return (items, []) }
        return (list, [tr("+{0} sets to use your time (main lifts first)", added)])
    }

    /// Puts superset partners next to each other, keeping overall order.
    private static func regroup(_ items: [PlannedExercise]) -> [PlannedExercise] {
        var out: [PlannedExercise] = []
        var emitted = Set<Int>()
        for p in items {
            if let g = p.supersetGroup {
                if !emitted.contains(g) {
                    emitted.insert(g)
                    out += items.filter { $0.supersetGroup == g }
                }
            } else {
                out.append(p)
            }
        }
        return out
    }

    /// A superset whose partner was dropped becomes a normal exercise again.
    private static func cleanupGroups(_ items: [PlannedExercise]) -> [PlannedExercise] {
        var counts: [Int: Int] = [:]
        for g in items.compactMap(\.supersetGroup) { counts[g, default: 0] += 1 }
        return items.map { p in
            if let g = p.supersetGroup, (counts[g] ?? 0) < 2 { var q = p; q.supersetGroup = nil; return q }
            return p
        }
    }

    // MARK: - swaps

    /// True if the exercise loads any body area the user chose to avoid today.
    public static func loadsAvoided(_ ex: ExerciseInfo, _ avoid: Set<Joint>) -> Bool {
        !ex.stress.isDisjoint(with: avoid)
    }

    /// Same movement pattern first (best like-for-like), then other exercises for the same muscle.
    public static func swapOptions(
        _ ex: ExerciseInfo, _ all: [ExerciseInfo], _ equipment: Equipment, _ avoid: Set<Joint>, _ exclude: Set<Int64>
    ) -> [ExerciseInfo] {
        let ok = all.filter {
            $0.id != ex.id && !exclude.contains($0.id) && equipment.allows($0.equipType) && equipment.allowsGear($0.gear) && !loadsAvoided($0, avoid)
        }
        let same = ok.filter { $0.pattern == ex.pattern }
        let sameMuscle = ok.filter { $0.muscle == ex.muscle && $0.pattern != ex.pattern }
        return same + sameMuscle
    }

    /// Converts a working weight between two exercises of the same pattern, rounded down ~5% to be safe.
    /// nil when no sensible conversion exists, so the user picks the weight.
    /// "Machine busy": the `n` best alternatives from `options` (already filtered by swapOptions). Same movement and
    /// muscle first; then lifts you've done before (so your own numbers carry over), then a different piece of
    /// equipment, then the original library over the extra exercises. Mirrors SessionPlanner.kt.
    public static func bestSwaps(_ ex: ExerciseInfo, _ options: [ExerciseInfo], timesDone: [Int64: Int], n: Int = 3) -> [ExerciseInfo] {
        func score(_ o: ExerciseInfo) -> Int {
            (o.pattern == ex.pattern ? 8 : 0) + (o.muscle == ex.muscle ? 4 : 0) + ((timesDone[o.id] ?? 0) > 0 ? 2 : 0)
                + (o.gear != ex.gear ? 1 : 0) + (o.extra ? 0 : 1)
        }
        let pool = options.filter {
            ($0.muscle == ex.muscle || $0.pattern == ex.pattern) && ((timesDone[$0.id] ?? 0) > 0 || !ExerciseCatalog.hard.contains(I18n.english($0.name)))
        }
        let ranked = pool.enumerated().sorted { a, b in
            let sa = score(a.element) * 1000 + min(999, timesDone[a.element.id] ?? 0)
            let sb = score(b.element) * 1000 + min(999, timesDone[b.element.id] ?? 0)
            return sa != sb ? sa > sb : a.offset < b.offset   // stable: library order on ties
        }
        return ranked.prefix(n).map(\.element)
    }

    public static func convertLoad(_ from: ExerciseInfo, _ to: ExerciseInfo, _ weightKg: Double?) -> Double? {
        if to.equipType == .bodyweight && to.loadFactor == nil { return 0 }
        guard let f = from.loadFactor, let t = to.loadFactor else { return nil }
        guard let w = weightKg, w > 0, from.pattern == to.pattern else { return nil }
        let raw = w / f * t * 0.95
        let step = ProgressionEngine.stepOf(to)
        return max(step, (raw / step).rounded(.down) * step)
    }
}
