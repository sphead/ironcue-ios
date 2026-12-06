import XCTest
@testable import RepWiseCore

final class ExerciseTrendsTests: XCTestCase {
    func s(_ ex: Int64, _ w: Int64, _ kg: Double, _ reps: Int, _ t: Int64) -> LoggedSet {
        LoggedSet(exerciseId: ex, workoutId: w, weightKg: kg, reps: reps, rir: 2, startedAt: t)
    }

    func testTopsAndBestLastSet() {
        let t = ExerciseTrends.compute([s(1, 10, 30, 10, 1000), s(1, 10, 32.5, 8, 1001), s(1, 11, 32.5, 10, 2000), s(1, 11, 32.5, 9, 2001),
                                        s(2, 11, 0, 12, 2000), s(2, 11, 0, 15, 2001)])
        XCTAssertEqual(t[1]?.tops, [32.5, 32.5])
        XCTAssertEqual(t[1]?.last.reps, 10)
        XCTAssertEqual(t[1]?.workouts, 2)
        XCTAssertEqual(t[2]?.tops, [15])
    }

    func testRecentOnlyAndOften() {
        let sets = (1...9).map { s(1, Int64($0), Double($0), 8, Int64($0) * 1000) } + [s(2, 1, 10, 8, 1000)]
        let t = ExerciseTrends.compute(sets, keep: 6)
        XCTAssertEqual(t[1]?.tops, [4, 5, 6, 7, 8, 9])
        XCTAssertEqual(ExerciseTrends.often(t), [1])
    }

    func testTabs() {
        XCTAssertTrue(MuscleTab.arms.matches(.biceps))
        XCTAssertTrue(MuscleTab.legs.matches(.glutes))
        XCTAssertFalse(MuscleTab.chest.matches(.back))
        XCTAssertEqual(MuscleTab.of(.triceps), .arms)
    }

    func testProgressAndRecords() {
        func day(_ w: Int64, _ t: Int64, _ sets: [(Double, Int)]) -> ExerciseDay {
            ExerciseDay(workoutId: w, at: t, sets: sets.map { LoggedSet(exerciseId: 1, workoutId: w, weightKg: $0.0, reps: $0.1, rir: 2, startedAt: t) })
        }
        let days = [day(1, 1, [(30, 10)]), day(2, 2, [(32.5, 8)]), day(3, 3, [(30, 8)]), day(4, 4, [(32.5, 10)])]
        XCTAssertEqual(ExerciseProgress.series(days, .heaviest).map(\.value), [30, 32.5, 30, 32.5])
        XCTAssertEqual(ExerciseProgress.series(days, .volume).map(\.value), [300, 260, 240, 325])
        XCTAssertEqual(ExerciseProgress.recordWorkouts(days), [2, 4])
        let bw = [day(1, 1, [(0, 10)]), day(2, 2, [(0, 12)]), day(3, 3, [(0, 12)])]
        XCTAssertEqual(ExerciseProgress.recordWorkouts(bw), [2])
    }
}
