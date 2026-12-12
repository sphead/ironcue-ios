import XCTest
@testable import RepWiseCore

final class LiftStoryTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func at(_ y: Int, _ m: Int, _ d: Int) -> Int64 { Int64(cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!.timeIntervalSince1970 * 1000) }
    private func s(_ w: Int64, _ kg: Double, _ reps: Int, _ t: Int64, ex: Int64 = 1) -> LoggedSet { LoggedSet(exerciseId: ex, workoutId: w, weightKg: kg, reps: reps, rir: nil, startedAt: t) }

    func testStory() {
        let sets = [s(1, 80, 5, at(2026, 10, 3)), s(1, 80, 5, at(2026, 10, 3)), s(2, 90, 5, at(2026, 12, 1)), s(2, 60, 12, at(2026, 12, 1)),
                    s(3, 100, 1, at(2026, 11, 5)), s(4, 200, 5, at(2026, 12, 2), ex: 2), s(5, 0, 0, at(2026, 12, 3))]
        let st = LiftStories.of(sets, exerciseId: 1, now: at(2026, 12, 10), months: 3, calendar: cal)!
        XCTAssertEqual(st.bestWeightKg, 90); XCTAssertEqual(st.bestReps, 5)
        XCTAssertEqual(st.mostReps, 12); XCTAssertEqual(st.mostRepsWeightKg, 60)
        XCTAssertEqual(st.bestWorkoutKg, 1170)
        XCTAssertEqual(st.monthly.count, 3)
        XCTAssertTrue(st.monthly[0] > 0 && st.monthly[1] > 0 && st.monthly[2] > st.monthly[0])
    }
    func testNoSets() {
        XCTAssertNil(LiftStories.of([], exerciseId: 1, now: at(2026, 12, 10), calendar: cal))
    }
    func testBodyweightOnly() {
        let st = LiftStories.of([s(1, 0, 15, at(2026, 12, 1))], exerciseId: 1, now: at(2026, 12, 10), calendar: cal)!
        XCTAssertNil(st.bestWeightKg); XCTAssertEqual(st.mostReps, 15)
    }
    func testRadarRule() {
        XCTAssertFalse(Radar.worthShowing([0, 0, 0, 0, 13, 2]))
        XCTAssertTrue(Radar.worthShowing([4, 0, 3, 2, 0, 0]))
    }
}
