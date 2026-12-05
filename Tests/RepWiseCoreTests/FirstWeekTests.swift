import XCTest
@testable import RepWiseCore

final class FirstWeekTests: XCTestCase {
    let day = FirstWeek.dayMs
    let t0: Int64 = 1_800_000_000_000

    func testNewPeopleStartOnFirstWorkoutOrNow() {
        XCTAssertEqual(t0, FirstWeek.startFor(workoutStarts: [], now: t0, setupAt: nil))
        XCTAssertEqual(t0 - day, FirstWeek.startFor(workoutStarts: [], now: t0, setupAt: t0 - day))
        XCTAssertEqual(t0 - 2 * day, FirstWeek.startFor(workoutStarts: [t0 - day, t0 - 2 * day], now: t0, setupAt: nil))
    }

    func testOlderWorkoutsMeanNotNew() {
        XCTAssertNil(FirstWeek.startFor(workoutStarts: [t0 - 8 * day], now: t0, setupAt: nil))
    }

    func testCountsInsideTheWeek() {
        let s = FirstWeek.state(start: t0, workoutStarts: [t0 + 1000, t0 + day, t0 + 8 * day], now: t0 + 2 * day)!
        XCTAssertEqual(2, s.done)
        XCTAssertEqual(.active, s.phase)
        XCTAssertEqual(5, s.daysLeft)
        XCTAssertEqual(7, FirstWeek.state(start: t0, workoutStarts: [], now: t0)!.daysLeft)
        XCTAssertEqual(1, FirstWeek.state(start: t0, workoutStarts: [], now: t0 + 7 * day - 1)!.daysLeft)
    }

    func testDoneThenGoesAway() {
        let starts = [t0, t0 + day, t0 + 2 * day, t0 + 3 * day]
        let s = FirstWeek.state(start: t0, workoutStarts: starts, now: t0 + 2 * day + 10)!
        XCTAssertEqual(.done, s.phase)
        XCTAssertEqual(3, s.done)
        XCTAssertEqual(t0 + 2 * day, s.finishedAt)
        XCTAssertNil(FirstWeek.state(start: t0, workoutStarts: starts, now: t0 + 6 * day))
    }

    func testWeekOverWithoutThreeHides() {
        XCTAssertNil(FirstWeek.state(start: t0, workoutStarts: [t0, t0 + day], now: t0 + 7 * day))
        XCTAssertNotNil(FirstWeek.state(start: t0, workoutStarts: [t0, t0 + day], now: t0 + 7 * day - 1))
    }
}
