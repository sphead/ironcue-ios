import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif
import AppIntents

/// The workout on the lock screen and Dynamic Island (a Live Activity). Compiled into the app and the widget.
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// "Bench Press"
        var exercise: String
        /// "Set 2 of 4 · 60 kg × 8"
        var detail: String
        /// Resting until then, or nil.
        var restEndsAt: Date?
        /// There's a set to tick off.
        var canLog: Bool
        /// Sets done and sets planned, for the heat bar.
        var done: Int?
        var total: Int?
    }
    var title: String
}

enum WorkoutActivityAction: String {
    case done, add30, skip
    static let notification = Notification.Name("ironcue.workoutActivityAction")
}

/// The lock-screen buttons. The system runs them in the app, which logs the set or changes the rest.
struct WorkoutActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Workout"
    static var isDiscoverable = false

    @Parameter(title: "Action") var action: String

    init() {}
    init(_ a: WorkoutActivityAction) { action = a.rawValue }

    func perform() async throws -> some IntentResult {
        let a = action
        await MainActor.run { NotificationCenter.default.post(name: WorkoutActivityAction.notification, object: a) }
        return .result()
    }
}
