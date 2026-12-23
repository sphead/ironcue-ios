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
    /// The piece you're forging (a small picture), minutes per exercise, and the last workout's plate.
    var piece: Data?
    var minutes: [Int]?
    var grooves: [Int]?
}

enum WidgetBridge {
    static let group = "group.com.ironcue.app"
    static let key = "today"

    static func save(plan: WorkoutPlan?, goal: WeekGoal?, inProgress: Bool, piece: String? = nil, grooves: [Int]? = nil) {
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
        s.minutes = plan.map { $0.items.prefix(12).map { max(1, Int(SessionPlanner.estimateMinutes([$0]).rounded())) } }
        s.piece = piece.flatMap { Bundle.main.url(forResource: "iron_" + $0, withExtension: "webp") }.flatMap { try? Data(contentsOf: $0) }
        s.grooves = grooves
        d.set(try? JSONEncoder().encode(s), forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func clear() {
        UserDefaults(suiteName: group)?.removeObject(forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
