import XCTest
@testable import RepWiseCore

final class SummaryTests: XCTestCase {
    private func s(_ w: Int64, _ ex: Int64, _ kg: Double, _ reps: Int) -> LoggedSet {
        LoggedSet(exerciseId: ex, workoutId: w, weightKg: kg, reps: reps, rir: nil, startedAt: w * 86_400_000)
    }
    private let infos: [Int64: ExerciseInfo] = [
        1: ExerciseInfo(id: 1, name: "Bench", muscle: .chest, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .horizontalPush),
        2: ExerciseInfo(id: 2, name: "Pushdown", muscle: .triceps, equipType: .cable, isCompound: false, incrementKg: 2.5, pattern: .horizontalPush),
        3: ExerciseInfo(id: 3, name: "Squat", muscle: .quads, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .squat),
    ]

    func testLevels() {
        XCTAssertEqual(Xp.level(0).level, 1)
        XCTAssertEqual(Xp.level(199).level, 1)
        XCTAssertEqual(Xp.level(200).level, 2)
        XCTAssertEqual(Xp.level(600).level, 3)
        XCTAssertEqual(Xp.level(300).into, 100)
        XCTAssertEqual(Xp.level(300).needed, 400)
        XCTAssertEqual(Xp.forWorkout(sets: 10, records: 1), 125)
        XCTAssertEqual(Xp.forWorkout(sets: 100), 200)
    }

    func testComparesWithLastSimilarWorkout() {
        let history = [s(1, 1, 60, 10), s(1, 2, 20, 10), s(2, 3, 100, 5)]
        let today = [s(3, 1, 60, 10), s(3, 1, 60, 10), s(3, 2, 30, 10)]
        let f = WorkoutSummary.compute(workout: today, history: history, infos: infos, records: 1)
        XCTAssertEqual(f.previousVolumeKg, 800)
        XCTAssertEqual(f.changePct, 88)
        XCTAssertEqual(f.topMuscles.first, .chest)
        XCTAssertEqual(f.xpGained, 90)
        XCTAssertEqual(f.levelBefore.total, Xp.fromHistory(history))
        let g = WorkoutSummary.compute(workout: [s(3, 3, 100, 5)], history: [s(1, 1, 60, 10)], infos: infos, records: 0)
        XCTAssertNil(g.changePct)
    }
}
