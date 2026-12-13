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

    func testCrewCountsEveryMemberTowardsOneGoal() {
        let now = at(11, 27)          // Friday
        let s = [
            PairSession(userId: "a", startedAt: at(11, 23)), PairSession(userId: "b", startedAt: at(11, 23)), PairSession(userId: "c", startedAt: at(11, 24)),
            PairSession(userId: "a", startedAt: at(11, 26)), PairSession(userId: "x", startedAt: at(11, 26)),
            PairSession(userId: "b", startedAt: at(11, 17)), PairSession(userId: "c", startedAt: at(11, 18)),
        ]
        let p = CrewGoals.compute(s, members: ["a", "b", "c"], weeklyGoal: 4, now: now, timeZone: tz)
        XCTAssertEqual(p.perMember, ["a": 2, "b": 1, "c": 1])
        XCTAssertEqual(p.total, 4)
        XCTAssertTrue(p.weekDone)
        XCTAssertEqual(p.streakWeeks, 1)
        XCTAssertEqual(p.sharedDays, 1)
        XCTAssertEqual(p.monthTotal, 6)
        XCTAssertEqual(p.monthTarget, 18)
        // Who trained each day, Monday first (x isn't in the crew); today is Friday.
        XCTAssertEqual(p.days, [["a", "b"], ["c"], [], ["a"], [], [], []])
        XCTAssertEqual(p.todayIndex, 4)
    }

    func testLeaderboardRanksByImprovementThenSessions() {
        let r = FairFight.ranking([
            ("a", FairScore(pct: 3.0, lifts: 4, sessions: 8)), ("b", nil), ("c", FairScore(pct: 5.0, lifts: 3, sessions: 6)),
            ("d", FairScore(pct: 3.1, lifts: 5, sessions: 12)), ("e", FairScore(pct: nil, lifts: 0, sessions: 2)),
        ])
        XCTAssertEqual(r.map(\.0), ["c", "d", "a", "b", "e"])
    }
}
