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

final class AdvancedChartsTests: XCTestCase {
    func testMetricsRangesRepMaxesAndCalendar() {
        let now: Int64 = 1_795_000_000_000
        let store = RepWiseStore(fileURL: nil, clock: { now })
        store.saveProfile(Profile())
        store.addSampleWorkouts()
        let sets = store.completedSets
        let squat = store.exercises.first { I18n.english($0.name) == "Back Squat" }!.id
        let all = AdvancedCharts.series(sets, exerciseId: squat, metric: .heaviest, range: .all, now: now)
        XCTAssertEqual(all.count, 8)                                      // session A once a week for 8 weeks
        XCTAssertEqual(all.first?.value, 60)
        XCTAssertLessThan(AdvancedCharts.series(sets, exerciseId: squat, metric: .heaviest, range: .month, now: now).count, all.count)
        let vol = AdvancedCharts.series(sets, exerciseId: squat, metric: .volume, range: .all, now: now)
        XCTAssertEqual(vol.first?.value, 60 * 23)                         // 8 + 8 + 7 reps at 60 kg
        XCTAssertEqual(AdvancedCharts.series(sets, exerciseId: squat, metric: .mostReps, range: .all, now: now).first?.value, 8)
        let rm = AdvancedCharts.repMaxes(sets, exerciseId: squat, now: now)
        XCTAssertEqual(rm.map(\.reps), [1, 3, 5, 8, 10])
        XCTAssertTrue(zip(rm, rm.dropFirst()).allSatisfy { $0.kg > $1.kg })
        let weekly = AdvancedCharts.weeklySets(sets, exercises: store.exercises, muscle: .quads, now: now)
        XCTAssertEqual(weekly.count, 12)
        XCTAssertGreaterThan(weekly.map(\.value).reduce(0, +), 0)
        let cal = AdvancedCharts.calendar(sets, now: now)
        XCTAssertEqual(cal.days.count, 16 * 7)
        XCTAssertEqual(cal.days.filter { $0 > 0 }.count, 24)
    }
}
