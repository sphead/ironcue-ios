import Foundation

/// When the workout screen shows an exercise's how-to pictures on the card itself (start and end position, the key
/// tip): beginners until they've done the exercise 3 times, everyone else only the first time ever.
/// After that the small picture next to the name is enough (tap it for the full how-to). Same rule as Android.
public enum HowToCard {
    public static let beginnerTimes = 3

    /// For each exercise, in how many earlier workouts it was logged (the workout in progress doesn't count, so the
    /// pictures don't vanish halfway through the first time).
    public static func counts(_ sets: [LoggedSet], excludingWorkout: Int64?) -> [Int64: Int] {
        var seen: [Int64: Set<Int64>] = [:]
        for s in sets where s.workoutId != excludingWorkout {
            seen[s.exerciseId, default: []].insert(s.workoutId)
        }
        return seen.mapValues(\.count)
    }

    public static func show(experience: Experience?, timesDone: Int) -> Bool {
        experience == .beginner ? timesDone < beginnerTimes : timesDone == 0
    }
}
