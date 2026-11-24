import Foundation
import WidgetKit
import RepWiseCore

/// What the home-screen widget shows. Shared with the widget through the app group; texts are already translated.
struct WidgetSnapshot: Codable {
    var label: String
    var title: String
    var muscles: String
    var workouts: Int
    var target: Int
    var weekText: String
}

enum WidgetBridge {
    static let group = "group.com.ironcue.app"
    static let key = "today"

    static func save(plan: WorkoutPlan?, goal: WeekGoal?, inProgress: Bool) {
        guard let d = UserDefaults(suiteName: group) else { return }
        var s = (d.data(forKey: key)).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
            ?? WidgetSnapshot(label: tr("TODAY"), title: tr("Open Ironcue to plan today"), muscles: "", workouts: 0, target: 0, weekText: tr("this week"))
        if inProgress {
            s.label = tr("IN PROGRESS"); s.title = tr("Continue workout")
        } else if let plan {
            s.label = tr("TODAY · ABOUT {0} MIN", plan.estimatedMinutes)
            s.title = plan.items.isEmpty ? tr("Rest day") : tr("{0} day", plan.day.label)
            s.muscles = plan.day.muscles.prefix(3).map(\.label).joined(separator: " · ")
        }
        if let goal { s.workouts = goal.workouts; s.target = goal.target }
        s.weekText = tr("this week")
        d.set(try? JSONEncoder().encode(s), forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func clear() {
        UserDefaults(suiteName: group)?.removeObject(forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
