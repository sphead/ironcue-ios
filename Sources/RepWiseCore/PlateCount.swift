import Foundation

/// How many of the barbell's four plates are on for this week's workouts. The fourth goes on only when the goal is met.
public enum PlateCount {
    public static func on(done: Int, target: Int) -> Int {
        if done <= 0 { return 0 }
        if done >= target { return 4 }
        return min(max((done * 4 + target - 1) / target, 1), 3)
    }
}
