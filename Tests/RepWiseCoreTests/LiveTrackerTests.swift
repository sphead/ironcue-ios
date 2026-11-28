import XCTest
@testable import RepWiseCore

final class LiveTrackerTests: XCTestCase {
    private let plan: [(String, Int)] = [("Bench press", 3), ("Barbell row", 3)]
    private func set(_ at: Int64, _ ex: String, _ n: Int, _ kg: Double = 80, _ reps: Int = 5) -> LiveMark {
        LiveMark(type: "set", userId: "p", name: "Priya", at: at, exercise: ex, set: n, weightKg: kg, reps: reps)
    }

    func testASetAfterARestEndsTheRest() {
        let ev = [set(1_000, "Bench press", 1), LiveMark(type: "rest", userId: "p", name: "Priya", at: 2_000, seconds: 120), set(30_000, "Bench press", 2)]
        let p = LiveTracker.progress(ev, userId: "p", fallbackName: "Partner", plan: plan, now: 40_000)
        XCTAssertNil(p.restLeft)
        XCTAssertEqual(p.current, "Bench press")
        XCTAssertEqual(p.currentDone, 2)
        XCTAssertEqual(p.currentOf, 3)
    }

    func testRestingCountsDown() {
        let ev = [set(1_000, "Bench press", 1), LiveMark(type: "rest", userId: "p", name: "Priya", at: 2_000, seconds: 90)]
        let p = LiveTracker.progress(ev, userId: "p", fallbackName: "Partner", plan: plan, now: 32_000)
        XCTAssertEqual(p.restLeft, 60)
        XCTAssertEqual(p.last, LiveSetDone(set: 1, weightKg: 80, reps: 5))
    }

    func testListsEveryExerciseWithWhatsDoneAndUndoes() {
        let ev = [
            set(1, "Bench press", 1), set(2, "Bench press", 2), set(3, "Bench press", 3),
            set(4, "Barbell row", 1, 60, 8), set(5, "Dips", 1, 0, 12),
            LiveMark(type: "unset", userId: "p", name: "Priya", at: 6, exercise: "Dips", set: 1), set(7, "Barbell row", 2, 60, 8),
            LiveMark(type: "set", userId: "me", name: "Me", at: 8, exercise: "Bench press", set: 1, weightKg: 100, reps: 5),
        ]
        let p = LiveTracker.progress(ev, userId: "p", fallbackName: "Partner", plan: plan, now: 10)
        XCTAssertEqual(p.exercises.map(\.name), ["Bench press", "Barbell row", "Dips"])
        XCTAssertTrue(p.exercises[0].complete)
        XCTAssertEqual(p.exercises[1].done.map(\.set), [1, 2])
        XCTAssertEqual(p.exercises[2].done.count, 0)
        XCTAssertEqual(p.setsDone, 5)
        XCTAssertEqual(p.current, "Barbell row")
    }

    func testBeforeAnySetTheyreOnTheFirstPlannedExercise() {
        let p = LiveTracker.progress([], userId: "p", fallbackName: "Partner", plan: plan, now: 0)
        XCTAssertEqual(p.current, "Bench press")
        XCTAssertEqual(p.name, "Partner")
    }
}
