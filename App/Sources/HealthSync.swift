import Foundation
import HealthKit
import RepWiseCore

/// Optional Apple Health sync (off until the user turns it on in Account): Ironcue writes finished strength workouts and
/// bodyweight entries. Separately, and only if you turn on "Count runs and rides" for your crew, it reads running and
/// cycling workouts (time and distance) to count them toward the crew goal.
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

    // MARK: runs and rides for the crew goal

    static var cardioEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "healthCardio") }
        set { UserDefaults.standard.set(newValue, forKey: "healthCardio") }
    }

    /// Asks to read workouts (iOS never says whether reading was allowed; an empty result is all we see).
    static func requestCardioAccess() async -> Bool {
        guard available else { return false }
        do {
            // Distance too: a run's or ride's kilometres are read from these, not from the workout alone.
            try await store.requestAuthorization(toShare: [], read: [HKObjectType.workoutType(),
                                                                     HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling)])
            return true
        } catch {
            return false
        }
    }

    struct Cardio { let sport: String; let startMs: Int64; let endMs: Int64; let distanceKm: Double? }

    /// Runs and rides from other apps since `since`, each at least 10 minutes.
    static func readCardio(since: Date) async -> [Cardio] {
        guard cardioEnabled, available else { return [] }
        let types: [HKWorkoutActivityType: String] = [.running: "run", .cycling: "ride"]
        let predicate = HKQuery.predicateForSamples(withStart: since, end: nil)
        let workouts: [HKWorkout] = await withCheckedContinuation { c in
            let q = HKSampleQuery(sampleType: .workoutType(), predicate: predicate, limit: 100,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]) { _, samples, _ in
                c.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            store.execute(q)
        }
        let mine = Bundle.main.bundleIdentifier
        return workouts.compactMap { w in
            guard let sport = types[w.workoutActivityType], w.sourceRevision.source.bundleIdentifier != mine,
                  w.duration >= 600 else { return nil }
            let distance = w.statistics(for: HKQuantityType(w.workoutActivityType == .cycling ? .distanceCycling : .distanceWalkingRunning))?
                .sumQuantity()?.doubleValue(for: .meterUnit(with: .kilo))
            return Cardio(sport: sport, startMs: Int64(w.startDate.timeIntervalSince1970 * 1000), endMs: Int64(w.endDate.timeIntervalSince1970 * 1000),
                          distanceKm: distance.flatMap { $0 > 0 ? $0 : nil })
        }
    }

    // MARK: steps: shown on Home, only on this phone, never sent anywhere

    static var stepsEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "healthSteps") }
        set { UserDefaults.standard.set(newValue, forKey: "healthSteps") }
    }

    static func requestStepsAccess() async -> Bool {
        guard available else { return false }
        do { try await store.requestAuthorization(toShare: [], read: [HKQuantityType(.stepCount)]); return true } catch { return false }
    }

    /// Steps for each of the last 7 days, today last. Nil when off. (iOS never says whether reading was allowed: then it's all zeros.)
    static func readSteps() async -> [Int]? {
        guard stepsEnabled, available else { return nil }
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        guard let from = cal.date(byAdding: .day, value: -6, to: today) else { return nil }
        let type = HKQuantityType(.stepCount)
        return await withCheckedContinuation { c in
            // Health adds up iPhone and watch itself, without counting the same steps twice.
            let q = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: nil),
                                                options: .cumulativeSum, anchorDate: today, intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, r, _ in
                let days = (0..<7).map { i -> Int in
                    guard let d = cal.date(byAdding: .day, value: i, to: from), let n = r?.statistics(for: d)?.sumQuantity()?.doubleValue(for: .count()), n.isFinite else { return 0 }
                    return Int(min(200_000, max(0, n)))
                }
                c.resume(returning: days)
            }
            store.execute(q)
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
