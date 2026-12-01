import Foundation
import ActivityKit
import RepWiseCore

/// Keeps the lock-screen Live Activity in step with the workout in progress.
@MainActor
enum LiveWorkout {
    private static var activity: Activity<WorkoutActivityAttributes>?
    private static var last: WorkoutActivityAttributes.ContentState?

    /// nil ends it.
    static func update(title: String?, state: WorkoutActivityAttributes.ContentState?) {
        guard let title, let state else { end(); return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        if activity == nil {
            activity = Activity<WorkoutActivityAttributes>.activities.first
        }
        if let a = activity {
            guard state != last else { return }
            last = state
            Task { await a.update(ActivityContent(state: state, staleDate: nil)) }
        } else {
            last = state
            activity = try? Activity.request(attributes: WorkoutActivityAttributes(title: title),
                                             content: ActivityContent(state: state, staleDate: nil))
        }
    }

    static func end() {
        last = nil
        let all = Activity<WorkoutActivityAttributes>.activities
        activity = nil
        for a in all { Task { await a.end(nil, dismissalPolicy: .immediate) } }
    }
}
