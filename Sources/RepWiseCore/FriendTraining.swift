import Foundation

/// Training live with a friend: where they are in their workout, joining halfway, prompts when they move on, and the
/// checks before you join (same rules as Android).
public enum FriendTraining {
    /// A live event, reduced to what matters here.
    public struct Mark: Hashable, Sendable {
        public let type: String, userId: String, exercise: String?, index: Int?
        public init(type: String, userId: String, exercise: String?, index: Int? = nil) {
            self.type = type; self.userId = userId; self.exercise = exercise; self.index = index
        }
    }

    /// Index in the host's plan of the exercise they're on now (0 when unknown).
    public static func hostIndex(plan: [String], marks: [Mark], hostId: String) -> Int {
        for m in marks.reversed() {
            guard m.userId == hostId, let ex = m.exercise else { continue }
            let byName = plan.firstIndex { $0.caseInsensitiveCompare(ex) == .orderedSame }
            switch m.type {
            case "exercise":
                if let byName { return byName }
                if let i = m.index, plan.indices.contains(i) { return i }
            case "set":
                if let byName { return byName }
            default: break
            }
        }
        return 0
    }

    /// The order you do their workout in, and how many missed exercises were moved to the end.
    public static func joinOrder<T>(_ plan: [T], hostIndex: Int, fromStart: Bool) -> ([T], Int) {
        if fromStart || hostIndex <= 0 || hostIndex >= plan.count { return (plan, 0) }
        return (Array(plan[hostIndex...]) + Array(plan[..<hostIndex]), hostIndex)
    }

    /// Muscles worked in the last day that their workout trains again (core and calves recover fast).
    public static func recoveryOverlap(today: Set<Muscle>, recent: Set<Muscle>) -> [Muscle] {
        Muscle.allCases.filter { today.contains($0) && recent.contains($0) && $0 != .core && $0 != .calves }
    }

    public static let recentMs: Int64 = 30 * 3_600_000

    /// Something to tell you when the friend whose workout you're doing moves on or skips (nil = nothing to say).
    public static func prompt(_ m: Mark, hostId: String, hostName: String, mine: String?) -> String? {
        guard m.userId == hostId, let ex = m.exercise else { return nil }
        switch m.type {
        case "exercise":
            if let mine, mine.caseInsensitiveCompare(ex) == .orderedSame { return nil }
            return tr("{0} moved on to {1}.", hostName, tr(ex))
        case "skip": return tr("{0} skipped {1}. Skip it too, or keep going.", hostName, tr(ex))
        default: return nil
        }
    }
}
