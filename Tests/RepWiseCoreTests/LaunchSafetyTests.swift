import XCTest
@testable import RepWiseCore

/// Weight-jump cap, careful first weights and the big-lift safety line.
final class LaunchSafetyTests: EngineTestCase {
    let deadlift = ExerciseInfo(id: 7, name: "Barbell Deadlift", muscle: .hamstrings, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .hinge, loadFactor: 1.0)
    let curl = ExerciseInfo(id: 8, name: "Dumbbell Curl", muscle: .biceps, equipType: .dumbbell, isCompound: false, incrementKg: 2.0, pattern: .curl, loadFactor: 0.2)

    func three(_ t: Int64, _ w: Double, _ reps: Int, rir: Int? = 2) -> ExerciseSession {
        ExerciseSession(exerciseId: 1, timestamp: t, sets: Array(repeating: SetLog(w, reps, rir), count: 3))
    }

    func testMaxJumpIsAbout10PercentButAtLeastOneStep() {
        XCTAssertEqual(10, ProgressionEngine.maxJump(100, 2.5))
        XCTAssertEqual(5, ProgressionEngine.maxJump(57.5, 2.5))
        XCTAssertEqual(2, ProgressionEngine.maxJump(10, 2))
    }

    func testEasyDoubleJumpIsCapped() {
        let p = ProgressionEngine.prescribe(curl, scheme, [three(1, 10, 10, rir: 5)])
        XCTAssertEqual(12, p.sets[0].weightKg)
        XCTAssertTrue(p.reason.contains("10%"))
    }

    func testNormalJumpUnchanged() {
        let p = ProgressionEngine.prescribe(squat, scheme, [three(1, 100, 10)])
        XCTAssertEqual(102.5, p.sets[0].weightKg)
        XCTAssertFalse(p.reason.contains("10%"))
    }

    func testDeloadReturnIsCapped() {
        XCTAssertEqual(87.5, ProgressionEngine.prescribe(squat, scheme, [three(2, 80, 8), three(1, 100, 8)]).sets[0].weightKg)
        XCTAssertEqual(100, ProgressionEngine.prescribe(squat, scheme, [three(2, 92.5, 8), three(1, 100, 8)]).sets[0].weightKg)
    }

    func testFirstTimeWithoutEstimate() {
        let bar = ProgressionEngine.prescribe(squat, scheme, [])
        XCTAssertEqual(20, bar.sets[0].weightKg)
        XCTAssertTrue(bar.reason.contains("empty bar"))
        let other = ProgressionEngine.prescribe(curl, scheme, [])
        XCTAssertNil(other.sets[0].weightKg)
        XCTAssertTrue(other.reason.contains("start light"))
    }

    func testSafetyLineOnBigBarbellLiftsOnly() {
        XCTAssertTrue(ProgressionEngine.prescribe(squat, scheme, [three(1, 60, 8)]).reason.contains("safety bars or a spotter"))
        XCTAssertTrue(ProgressionEngine.prescribe(deadlift, scheme, [three(1, 60, 8)]).reason.contains("form breaks"))
        XCTAssertNil(ProgressionEngine.safetyLine(curl))
    }
}

final class ReviewRulesTests: XCTestCase {
    func testAtMostTwice60DaysApart() {
        XCTAssertTrue(ReviewRules.shouldAsk(asks: 0, lastAt: 0, now: 1000))
        XCTAssertFalse(ReviewRules.shouldAsk(asks: 1, lastAt: 0, now: 59 * day))
        XCTAssertTrue(ReviewRules.shouldAsk(asks: 1, lastAt: 0, now: 60 * day))
        XCTAssertFalse(ReviewRules.shouldAsk(asks: 2, lastAt: 0, now: 999 * day))
    }
}
