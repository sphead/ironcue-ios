import XCTest
@testable import RepWiseCore

final class HowToCardTests: XCTestCase {
    private func s(_ ex: Int64, _ w: Int64) -> LoggedSet { LoggedSet(exerciseId: ex, workoutId: w, weightKg: 20, reps: 8, rir: nil, startedAt: w) }

    func testCountsWorkoutsNotSetsAndSkipsTheCurrentOne() {
        let sets = [s(1, 10), s(1, 10), s(1, 11), s(2, 11), s(1, 99)]
        let c = HowToCard.counts(sets, excludingWorkout: 99)
        XCTAssertEqual(c[1], 2)
        XCTAssertEqual(c[2], 1)
        XCTAssertNil(c[3])
    }

    func testBeginnersSeeItThreeTimesOthersOnlyTheFirst() {
        XCTAssertTrue(HowToCard.show(experience: .beginner, timesDone: 0))
        XCTAssertTrue(HowToCard.show(experience: .beginner, timesDone: 2))
        XCTAssertFalse(HowToCard.show(experience: .beginner, timesDone: 3))
        XCTAssertTrue(HowToCard.show(experience: .intermediate, timesDone: 0))
        XCTAssertFalse(HowToCard.show(experience: .intermediate, timesDone: 1))
        XCTAssertFalse(HowToCard.show(experience: .advanced, timesDone: 1))
        XCTAssertTrue(HowToCard.show(experience: nil, timesDone: 0))
    }
}
