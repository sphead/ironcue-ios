import XCTest
@testable import RepWiseCore

final class CrewRecapTests: XCTestCase {
    private let z = TimeZone(identifier: "America/Toronto")!
    private func at(_ d: Int, _ h: Int) -> Int64 {
        var c = Calendar(identifier: .gregorian); c.timeZone = z
        return Int64(c.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h))!.timeIntervalSince1970 * 1000)
    }
    private var monday: Date { Date(timeIntervalSince1970: Double(at(14, 0)) / 1000) }
    private let two = [CrewRecap.Member(id: "a", target: 2), CrewRecap.Member(id: "b", target: nil)]

    func testShownFromSundayEveningToTuesday() {
        XCTAssertNil(CrewRecap.week(now: at(20, 17), zone: z))
        XCTAssertEqual(CrewRecap.week(now: at(20, 18), zone: z), monday)
        XCTAssertEqual(CrewRecap.week(now: at(21, 0), zone: z), monday)
        XCTAssertEqual(CrewRecap.week(now: at(22, 23), zone: z), monday)
        XCTAssertNil(CrewRecap.week(now: at(23, 0), zone: z))
    }

    func testFullBarWhenEveryoneHitTheirGoal() throws {
        let s = [CrewRecap.Session(userId: "a", startedAt: at(14, 9)), .init(userId: "a", startedAt: at(16, 9), record: "Squat"), .init(userId: "b", startedAt: at(15, 9)),
                 .init(userId: "b", startedAt: at(20, 20)), .init(userId: "b", startedAt: at(21, 0))]
        let r = try XCTUnwrap(CrewRecap.make(sessions: s, members: two, weeklyGoal: 4, monday: monday, since: 0, zone: z))
        XCTAssertTrue(r.full); XCTAssertTrue(r.reached); XCTAssertEqual(r.total, 4); XCTAssertEqual(r.streakWeeks, 1)
        XCTAssertEqual(r.rows[0].record, "Squat"); XCTAssertNil(r.rows[1].record)
        let less = try XCTUnwrap(CrewRecap.make(sessions: Array(s.dropFirst()), members: two, weeklyGoal: 4, monday: monday, since: 0, zone: z))
        XCTAssertFalse(less.full); XCTAssertFalse(less.reached); XCTAssertFalse(less.rows[0].hit); XCTAssertTrue(less.rows[1].hit)
    }

    func testNothingToLookBackOn() {
        XCTAssertNil(CrewRecap.make(sessions: [], members: two, weeklyGoal: 4, monday: monday, since: 0, zone: z))
        let s = [CrewRecap.Session(userId: "a", startedAt: at(14, 9))]
        XCTAssertNil(CrewRecap.make(sessions: s, members: Array(two.prefix(1)), weeklyGoal: 4, monday: monday, since: 0, zone: z))
        XCTAssertNil(CrewRecap.make(sessions: s, members: two, weeklyGoal: 4, monday: monday, since: at(21, 9), zone: z))
    }
}
