import SwiftUI
import RepWiseCore

/// A short message with an Undo button at the bottom of the workout screen.
struct UndoBar: Identifiable {
    let message: String
    let undo: () -> Void
    var showUndo = true
    /// A set was just logged: shows a green check and goes away a bit sooner.
    var logged = false
    let id = UUID()
}

/// "20 × 12", "12 reps", "45 s" or "BW × 10" for a logged set.
func setText(_ s: WorkoutSet, _ ex: ExerciseInfo?) -> String {
    if ex?.timed == true { return tr("{0} s", s.reps) }
    if ex?.repsOnly == true || (s.weightKg <= 0 && ex?.equipType != .bodyweight) { return tr("{0} reps", s.reps) }
    if s.weightKg <= 0 { return "BW × \(s.reps)" }
    return "\(Units.num(s.weightKg)) × \(s.reps)"
}

/// "Too heavy today": lowers the rest of today's sets for this exercise; the coach learns from it. Undo puts them back.
@MainActor func tooHeavyBar(_ model: AppModel, order: Int, name: String) -> UndoBar {
    guard let r = model.tooHeavyToday(order: order) else {
        return UndoBar(message: tr("Already at the lightest step for {0}.", name), undo: {}, showUndo: false)
    }
    return UndoBar(message: tr("{0}: {1} for the rest of today. I'll remember this.", name, Units.w(r.weightKg)),
                   undo: { model.undoTooHeavy(r) })
}
