import XCTest
@testable import RepWiseCore

final class ExerciseDetailTests: XCTestCase {
    private let day: Int64 = 86_400_000
    private func s(_ w: Int64, _ kg: Double, _ reps: Int, ex: Int64 = 1) -> LoggedSet {
        LoggedSet(exerciseId: ex, workoutId: w, weightKg: kg, reps: reps, rir: nil, startedAt: w * day)
    }

    func testSessionsRecordsAndTrend() {
        let st = ExerciseDetail.compute([s(1, 60, 10), s(1, 60, 8), s(2, 70, 5), s(2, 65, 8), s(3, 80, 3), s(3, 50, 12), s(3, 100, 5, ex: 2)], exerciseId: 1)
        XCTAssertEqual(st.sessions.count, 3)
        XCTAssertEqual(st.sessions.first?.workoutId, 3)
        XCTAssertEqual(st.totalSets, 6)
        XCTAssertEqual(st.heaviest?.weightKg, 80)
        XCTAssertEqual(st.mostReps?.reps, 12)
        XCTAssertEqual(st.maxSeries.map(\.timestamp), [day, 2 * day, 3 * day])
        XCTAssertEqual(st.bestMaxKg, 88, accuracy: 0.01)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: st.repRecords.map { ($0.reps, $0.weightKg) }), [3: 80, 5: 70, 8: 65, 10: 60, 12: 50])
    }

    func testBodyweightOnly() {
        let st = ExerciseDetail.compute([s(1, 0, 12), s(2, 0, 15)], exerciseId: 1)
        XCTAssertTrue(st.bodyweightOnly)
        XCTAssertTrue(st.maxSeries.isEmpty)
        XCTAssertEqual(st.mostReps?.reps, 15)
    }

    func testInSessionAdjustments() {
        func next(_ kg: Double, _ reps: Int, _ rir: Int?, finding: Bool = false) -> Double? {
            InSession.nextWeight(loggedKg: kg, loggedReps: reps, loggedRir: rir, targetReps: 8, targetRir: 2, plannedKg: kg, step: 2.5, finding: finding)
        }
        XCTAssertNil(next(60, 8, 2))
        XCTAssertNil(next(60, 8, nil))
        let down = next(60, 5, 0)!
        XCTAssertTrue(down < 60 && down >= 45)
        XCTAssertEqual(next(60, 0, 0), 45)
        let up = next(60, 8, 5)!
        XCTAssertTrue(up > 60 && up <= 66)
        XCTAssertEqual(next(40, 8, 5, finding: true), 47.5)
        XCTAssertNil(next(60, 9, 2))
    }
}
