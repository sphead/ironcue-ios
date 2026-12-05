import Foundation

/// "First week: 3 workouts": a personal goal for new people, counted on the phone from their own workouts. No prize
/// and nothing shared, just a clear first goal. It starts on the day of the first workout (or setup) and lasts 7 days.
public enum FirstWeek {
    public static let target = 3
    public static let dayMs: Int64 = 86_400_000
    public static let lengthMs: Int64 = 7 * dayMs
    /// How long the "done" card stays after finishing.
    public static let showDoneMs: Int64 = 3 * dayMs

    public enum Phase: Equatable { case active, done }

    public struct State: Equatable {
        public let start: Int64
        public let done: Int
        public let target: Int
        public let daysLeft: Int
        public let phase: Phase
        public let finishedAt: Int64?
    }

    /// When the challenge starts for someone, or nil when they aren't new: anyone with a workout more than 7 days
    /// before `now` (like an update from an older version) never gets it.
    public static func startFor(workoutStarts: [Int64], now: Int64, setupAt: Int64?) -> Int64? {
        let first = workoutStarts.min()
        if let first, first < now - lengthMs { return nil }
        return [first, setupAt].compactMap { $0 }.min() ?? now
    }

    /// Where it stands: workouts started inside the 7 days count (one per workout). Nil once it's no longer worth
    /// showing: a few days after finishing, or when the week ended without 3 (no shame, it just goes away).
    public static func state(start: Int64, workoutStarts: [Int64], now: Int64) -> State? {
        let end = start + lengthMs
        let inside = workoutStarts.filter { $0 >= start && $0 < end }.sorted()
        let finishedAt: Int64? = inside.count >= target ? inside[target - 1] : nil
        let done = min(inside.count, target)
        if let finishedAt {
            return now - finishedAt <= showDoneMs ? State(start: start, done: done, target: target, daysLeft: 0, phase: .done, finishedAt: finishedAt) : nil
        }
        if now >= end { return nil }
        let left = Int(((end - now) + dayMs - 1) / dayMs)
        return State(start: start, done: done, target: target, daysLeft: min(max(left, 1), 7), phase: .active, finishedAt: nil)
    }
}
