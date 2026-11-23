import XCTest
@testable import RepWiseCore

final class SampleDataTests: XCTestCase {
    func testAddsAndRemovesSampleWorkoutsOnly() {
        let now: Int64 = 1_795_000_000_000
        let store = RepWiseStore(fileURL: nil, clock: { now })
        store.saveProfile(Profile())
        let n = store.addSampleWorkouts(weeks: 8)
        XCTAssertEqual(n, 24)                                   // 3 sessions × 8 weeks
        XCTAssertTrue(store.hasSampleWorkouts)
        XCTAssertTrue(store.finishedWorkouts.allSatisfy { $0.startedAt < now })
        XCTAssertEqual(store.completedSets.count, 24 * 4 * 3)
        // a real workout survives removal
        store.startEmpty()
        store.addExercise(store.exercises[0].id)
        store.removeSampleWorkouts()
        XCTAssertFalse(store.hasSampleWorkouts)
        XCTAssertNotNil(store.activeWorkout)
    }

    func testProgressionAndDeload() {
        let squat = SampleData.sessions[0][0]
        XCTAssertEqual(SampleData.weight(squat, week: 0), 60)
        XCTAssertGreaterThan(SampleData.weight(squat, week: 7), SampleData.weight(squat, week: 0))
        XCTAssertLessThan(SampleData.weight(squat, week: 3), SampleData.weight(squat, week: 2))   // lighter week
    }
}

final class ProTeaserTests: XCTestCase {
    func testSampleHistoryProducesForecastTeaser() {
        let now: Int64 = 1_795_000_000_000
        let store = RepWiseStore(fileURL: nil, clock: { now })
        store.saveProfile(Profile())
        XCTAssertNil(ProTeasers.forecast(store.stats()))
        store.addSampleWorkouts()
        let t = ProTeasers.forecast(store.stats())
        XCTAssertNotNil(t)
        XCTAssertTrue(t!.contains("forecast is ready"))
    }
}

final class RoutineTests: XCTestCase {
    func testSaveValidateAndStart() {
        let store = RepWiseStore(fileURL: nil, clock: { 1_795_000_000_000 })
        store.saveProfile(Profile())
        let squat = store.exercises.first { I18n.english($0.name) == "Back Squat" }!.id
        XCTAssertNotNil(store.saveRoutine(Routine(name: "  ", items: [RoutineItem(exerciseId: squat)])))
        XCTAssertNotNil(store.saveRoutine(Routine(name: "Legs", items: [])))
        XCTAssertNil(store.saveRoutine(Routine(name: "Legs", items: [RoutineItem(exerciseId: squat, sets: 99, reps: 5)])))
        let r = store.routines[0]
        XCTAssertEqual(r.items[0].sets, 10)                 // clamped
        let id = store.startRoutine(r)
        XCTAssertNotNil(id)
        let w = store.activeWorkout!
        XCTAssertEqual(w.title, "Legs")
        XCTAssertEqual(w.sets.count, 10)
        XCTAssertTrue(w.sets.allSatisfy { $0.targetReps == 5 && $0.exerciseId == squat })
        store.deleteRoutine(r.id)
        XCTAssertTrue(store.routines.isEmpty)
    }
}
