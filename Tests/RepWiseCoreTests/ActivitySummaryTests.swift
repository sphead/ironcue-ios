import XCTest
@testable import RepWiseCore

final class ActivitySummaryTests: XCTestCase {
    func testWeek() {
        let now: Int64 = 1_800_000_000_000, d: Int64 = 86_400_000
        func i(_ k: String, _ days: Int64, _ n: Int = 0) -> ActivitySummary.Item { .init(kind: k, at: now - days * d, count: n) }
        let w = ActivitySummary.of([i("likes", 1, 4), i("likes", 2), i("likes", 8, 9), i("comment", 3), i("follow", 6), i("record", 1), i("badge", 0)], now: now)
        XCTAssertEqual(w, .init(cheers: 5, comments: 1, followers: 1))
        XCTAssertFalse(ActivitySummary.of([], now: now).any)
    }
}
