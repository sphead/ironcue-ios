import Foundation
import HealthKit
import RepWiseCore

/// Optional Apple Health sync (off until the user turns it on in Account). Ironcue only WRITES:
/// finished strength workouts and bodyweight entries. It never reads your health data.
enum HealthSync {
    private static let key = "healthSync"
    private static let store = HKHealthStore()

    static var available: Bool { HKHealthStore.isHealthDataAvailable() }

    static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    private static var shareTypes: Set<HKSampleType> { [HKObjectType.workoutType(), HKQuantityType(.bodyMass)] }

    /// Shows Apple's permission sheet. Returns true if the request went through (iOS never says what was allowed).
    static func requestAccess() async -> Bool {
        guard available else { return false }
        do {
            try await store.requestAuthorization(toShare: shareTypes, read: [])
            return true
        } catch {
            return false
        }
    }

    /// Whether the user allowed saving workouts (iOS does tell apps about write access).
    static var canSaveWorkouts: Bool { available && store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized }

    static func saveWorkout(start: Date, end: Date) {
        guard enabled, canSaveWorkouts, end > start else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        builder.beginCollection(withStart: start) { ok, _ in
            guard ok else { return }
            builder.endCollection(withEnd: end) { ok, _ in
                guard ok else { return }
                builder.finishWorkout { _, _ in }
            }
        }
    }

    static func saveBody(_ e: BodyEntry) {
        guard enabled, available, e.metric == .weight,
              store.authorizationStatus(for: HKQuantityType(.bodyMass)) == .sharingAuthorized else { return }
        let date = Date(timeIntervalSince1970: Double(e.takenAt) / 1000)
        let sample = HKQuantitySample(type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: e.value),
                                      start: date, end: date)
        store.save(sample) { _, _ in }
    }
}
