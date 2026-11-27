import XCTest
@testable import RepWiseCore

final class CoupleGoalsTests: XCTestCase {
    let tz = TimeZone(identifier: "America/Toronto")!
    func at(_ m: Int, _ d: Int, _ h: Int = 18) -> Int64 {
        var c = DateComponents(); c.year = 2026; c.month = m; c.day = d; c.hour = h
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        return Int64(cal.date(from: c)!.timeIntervalSince1970 * 1000)
    }
    var now: Int64 { at(11, 26, 20) }   // Thursday

    func testThisWeekAndSameDays() {
        let s = [PairSession(userId: "me", startedAt: at(11, 23)), PairSession(userId: "her", startedAt: at(11, 23)),
                 PairSession(userId: "me", startedAt: at(11, 25)), PairSession(userId: "her", startedAt: at(11, 22)),
                 PairSession(userId: "x", startedAt: at(11, 24))]
        let p = CoupleGoals.compute(s, me: "me", partner: "her", weeklyGoal: 6, now: now, timeZone: tz)
        XCTAssertEqual(p.mine, 2); XCTAssertEqual(p.theirs, 1); XCTAssertEqual(p.sameDays, 1); XCTAssertFalse(p.weekDone)
    }

    func testStreak() {
        var s: [PairSession] = []
        for d in [9, 10, 11, 12, 16, 17, 18, 19] { s.append(PairSession(userId: d % 2 == 0 ? "me" : "her", startedAt: at(11, d))) }
        for d in [2, 3] { s.append(PairSession(userId: "me", startedAt: at(11, d))) }
        XCTAssertEqual(CoupleGoals.compute(s, me: "me", partner: "her", weeklyGoal: 4, now: now, timeZone: tz).streakWeeks, 2)
        for d in [23, 24, 25, 26] { s.append(PairSession(userId: "her", startedAt: at(11, d, 7))) }
        XCTAssertEqual(CoupleGoals.compute(s, me: "me", partner: "her", weeklyGoal: 4, now: now, timeZone: tz).streakWeeks, 3)
        let linked = CoupleGoals.compute(Array(s.prefix(8)), me: "me", partner: "her", weeklyGoal: 4, now: now, timeZone: tz, linkedAt: at(11, 16))
        XCTAssertEqual(linked.streakWeeks, 1)
    }

    func testMonthlyChallenge() {
        let s = [PairSession(userId: "me", startedAt: at(10, 31)), PairSession(userId: "me", startedAt: at(11, 1)), PairSession(userId: "her", startedAt: at(11, 20))]
        let p = CoupleGoals.compute(s, me: "me", partner: "her", weeklyGoal: 6, now: now, timeZone: tz)
        XCTAssertEqual(p.monthTogether, 2)
        XCTAssertEqual(p.monthTarget, 26)
    }
}
