import SwiftUI
import Observation
import UserNotifications
import RepWiseCore

/// Today-only choices from the Coach screen. Cleared when a workout is finished. Never saved.
struct SessionChoices: Equatable {
    var feelingOff = false
    var avoid: Set<Joint> = []
    var swaps: [Int64: Int64] = [:]
    var loadAdjust: [Int64: Int] = [:]

    var options: SessionOptions {
        SessionOptions(feelingOff: feelingOff, avoid: avoid, swaps: swaps, loadAdjust: loadAdjust)
    }
}

private let restNotificationId = "repwise.rest"

struct SwapChoice: Identifiable {
    let exercise: ExerciseInfo
    let preview: String
    var id: Int64 { exercise.id }
}

/// The app's single source of truth for the UI (iOS counterpart of MainViewModel).
/// Every change goes through the store, then `refresh()` republishes derived state.
@MainActor
@Observable
final class AppModel {
    private let store: RepWiseStore

    private(set) var stage: AppStage = .loading
    private(set) var profile: Profile?
    private(set) var account: Account?
    private(set) var legal = LegalState()
    private(set) var plan: WorkoutPlan?
    private(set) var active: Workout?
    private(set) var history: [HistoryItem] = []
    private(set) var stats = StatsState()
    var choices = SessionChoices() { didSet { if choices != oldValue { replan() } } }

    private(set) var restEndsAt: Date?
    private(set) var restTotal: TimeInterval = 90

    var exercises: [ExerciseInfo] { store.exercises }
    var useLbs: Bool { profile?.useLbs == true }

    init(store: RepWiseStore = RepWiseStore(fileURL: RepWiseStore.defaultURL())) {
        self.store = store
        refresh()
    }

    func exercise(_ id: Int64) -> ExerciseInfo? { store.exercise(id) }

    private func refresh() {
        let d = store.data
        profile = d.profile
        account = d.account
        legal = d.legal
        Units.lbs = d.profile?.useLbs == true
        stage = store.stage()
        active = store.activeWorkout
        history = store.historyItems()
        stats = store.stats()
        replan()
    }

    private func replan() {
        plan = store.generatePlan(choices.options)
    }

    // MARK: onboarding & account

    func signedIn(_ a: Account) { store.signedIn(a); refresh() }
    func skipSignIn() { store.skipSignIn(); refresh() }
    func signOut() { store.signOut(); refresh() }
    func acceptTerms() { store.acceptTerms(); refresh() }
    func completeHealthCheck(clearanceAdvised: Bool) { store.completeHealthCheck(clearanceAdvised: clearanceAdvised); refresh() }
    func retakeHealthCheck() { store.resetHealthCheck(); refresh() }

    func deleteAllData() {
        cancelRestNotification()
        restEndsAt = nil
        choices = SessionChoices()
        store.deleteAllData()
        refresh()
    }

    // MARK: profile & session options

    func saveProfile(_ p: Profile) { store.saveProfile(p); refresh() }
    func toggleUnits() { store.toggleUnits(); refresh() }
    func setSessionMinutes(_ m: Int?) { store.setSessionMinutes(m); refresh() }

    func giveFeedback(_ exerciseId: Int64, _ kind: FeedbackKind) {
        store.addFeedback(exerciseId, kind)
        let delta = kind == .tooHeavy ? -1 : 1
        choices.loadAdjust[exerciseId] = min(4, max(-4, (choices.loadAdjust[exerciseId] ?? 0) + delta))
    }

    // MARK: swaps

    private func preview(_ from: ExerciseInfo, _ to: ExerciseInfo, _ weight: Double?) -> String {
        let converted = SessionPlanner.convertLoad(from, to, weight)
        let load: String
        if converted == nil { load = "you pick the weight" }
        else if converted == 0 { load = "bodyweight" }
        else if to.equipType == .dumbbell { load = "≈ \(Units.w(converted!)) per dumbbell" }
        else { load = "≈ \(Units.w(converted!))" }
        return "\(to.equipType.label) · \(to.pattern == from.pattern ? "same movement" : "same muscle") · \(load)"
    }

    func swapOptions(forPlanned item: PlannedExercise) -> [SwapChoice] {
        let inPlan = Set(plan?.items.map(\.exercise.id) ?? [])
        return SessionPlanner.swapOptions(item.exercise, exercises, profile?.equipment ?? .fullGym, choices.avoid, inPlan)
            .map { SwapChoice(exercise: $0, preview: preview(item.exercise, $0, item.sets.first?.weightKg)) }
    }

    func swapPlanned(_ currentId: Int64, to newId: Int64) {
        var c = choices
        let original = c.swaps.first { $0.value == currentId }?.key ?? currentId
        if newId == original { c.swaps[original] = nil } else { c.swaps[original] = newId }
        c.loadAdjust[currentId] = nil
        choices = c
    }

    func swapOptions(inWorkout exerciseId: Int64, refWeight: Double?) -> [SwapChoice] {
        guard let from = exercise(exerciseId) else { return [] }
        let inWorkout = Set(active?.sets.map(\.exerciseId) ?? [])
        return SessionPlanner.swapOptions(from, exercises, profile?.equipment ?? .fullGym, choices.avoid, inWorkout)
            .map { SwapChoice(exercise: $0, preview: preview(from, $0, refWeight)) }
    }

    func swapInWorkout(order: Int, to newId: Int64) { store.swapInWorkout(order: order, newExerciseId: newId); refresh() }

    // MARK: workout logging

    func startPlannedWorkout() {
        guard let p = plan, active == nil, !p.items.isEmpty else { return }
        store.startFromPlan(p)
        refresh()
    }

    func startEmptyWorkout() { store.startEmpty(); refresh() }
    func addExercise(_ id: Int64) { store.addExercise(id); refresh() }
    func addSet(order: Int) { store.addSet(order: order); refresh() }
    func removeLastSet(order: Int) { store.removeLastSet(order: order); refresh() }
    func removeExercise(order: Int) { store.removeExercise(order: order); refresh() }
    func updateSet(_ s: WorkoutSet) { store.updateSet(s); refresh() }

    /// Logs a set (completes it) and starts the rest timer.
    func logSet(_ s: WorkoutSet) {
        var t = s
        t.completed = true
        store.updateSet(t)
        let compound = exercise(s.exerciseId)?.isCompound == true
        let rest: TimeInterval = s.supersetGroup != nil ? 60 : (compound ? 150 : 90)
        restTotal = rest
        restEndsAt = Date().addingTimeInterval(rest)
        scheduleRestNotification()
        refresh()
    }

    func undoSet(_ s: WorkoutSet) {
        var t = s
        t.completed = false
        updateSet(t)
    }

    func extendRest(_ seconds: TimeInterval) {
        let base = max(restEndsAt ?? Date(), Date())
        restEndsAt = base.addingTimeInterval(seconds)
        restTotal += seconds
        scheduleRestNotification()
    }

    func skipRest() {
        restEndsAt = nil
        cancelRestNotification()
    }

    func finishWorkout() {
        store.finishWorkout()
        restEndsAt = nil
        cancelRestNotification()
        choices = SessionChoices()
        refresh()
    }

    func discardWorkout() {
        store.discardActiveWorkout()
        restEndsAt = nil
        cancelRestNotification()
        refresh()
    }

    func deleteWorkout(_ id: Int64) { store.deleteWorkout(id); refresh() }

    // MARK: rest-timer notification (so the phone can stay in your pocket)

    private func scheduleRestNotification() {
        guard let end = restEndsAt else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest is over"
            content.body = "Time for your next set."
            content.sound = .default
            let interval = max(1, end.timeIntervalSinceNow)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            center.removePendingNotificationRequests(withIdentifiers: [restNotificationId])
            center.add(UNNotificationRequest(identifier: restNotificationId, content: content, trigger: trigger))
        }
    }

    private func cancelRestNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [restNotificationId])
    }
}
