import XCTest
@testable import RepWiseCore

final class PartnerTrainingTests: XCTestCase {
    let day: Int64 = 86_400_000
    let t0: Int64 = 1_790_000_000_000
    func s(_ id: Int64, _ at: Int64, _ kg: Double, _ reps: Int = 5) -> ExerciseSession {
        ExerciseSession(exerciseId: id, timestamp: at, sets: [SetLog(kg, reps, 2)])
    }

    func testComebackRamp() {
        let before = (0..<6).map { t0 + Int64($0) * 3 * day }
        let last = before.last!
        XCTAssertNil(Comeback.status(before, now: last + day))
        var st = Comeback.status(before, now: last + 30 * day)!
        XCTAssertEqual(st.breakDays, 30); XCTAssertEqual(st.sessionsDone, 0); XCTAssertEqual(st.sessionsTotal, 3)
        XCTAssertEqual(st.factor, 0.85, accuracy: 1e-9)
        st = Comeback.status(before + [last + 30 * day], now: last + 32 * day)!
        XCTAssertEqual(st.factor, 0.9, accuracy: 1e-9)
        XCTAssertNil(Comeback.status(before + [last + 30 * day, last + 32 * day, last + 34 * day], now: last + 36 * day))
        XCTAssertNil(Comeback.status([t0, t0 + day, t0 + 20 * day], now: t0 + 22 * day))
        XCTAssertEqual(Comeback.referenceKg([s(1, t0, 90), s(1, t0 + day, 100), s(1, t0 + 50 * day, 70)], lastBefore: t0 + 2 * day), 100)
    }

    func testFairFight() {
        let start = t0 + 100 * day
        let h: [Int64: [ExerciseSession]] = [
            1: [s(1, start - 30 * day, 100), s(1, start + 5 * day, 110)],
            2: [s(2, start - 10 * day, 40), s(2, start + 6 * day, 40)],
            3: [s(3, start + 7 * day, 20)],
            4: [s(4, start - 200 * day, 50), s(4, start + 8 * day, 60)],
        ]
        let sc = FairFight.score(h, periodStart: start, periodEnd: start + 30 * day)
        XCTAssertEqual(sc.pct!, 5.0, accuracy: 1e-9); XCTAssertEqual(sc.lifts, 2); XCTAssertEqual(sc.sessions, 4)
        XCTAssertEqual(FairFight.verdict(mine: FairScore(pct: 4.8, lifts: 5, sessions: 12), theirs: FairScore(pct: 6.2, lifts: 4, sessions: 10)), .partner)
        XCTAssertEqual(FairFight.verdict(mine: FairScore(pct: 3.0, lifts: 5, sessions: 12), theirs: FairScore(pct: 2.9, lifts: 4, sessions: 10)), .me)
        XCTAssertEqual(FairFight.verdict(mine: FairScore(pct: nil, lifts: 0, sessions: 1), theirs: FairScore(pct: 3, lifts: 4, sessions: 10)), .notYet)
    }

    func testSyncedScheduleMatchesAndroid() {
        let tz = TimeZone(identifier: "America/Toronto")!
        var c = DateComponents(); c.year = 2026; c.month = 11; c.day = 23; c.hour = 9
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let monday = cal.date(from: c)!
        let mwf: Set<Int> = [1, 3, 5]
        func on(_ offset: Int) -> SyncedDay { SyncedSchedule.dayFor(.pushPullLegs, days: mwf, anchor: monday, date: cal.date(byAdding: .day, value: offset, to: monday)!, timeZone: tz) }
        XCTAssertEqual(on(0).day, .push); XCTAssertEqual(on(1).day, .pull); XCTAssertEqual(on(2).day, .pull)
        XCTAssertEqual(on(4).day, .legs); XCTAssertEqual(on(7).day, .push)
        XCTAssertTrue(on(0).trainingDay); XCTAssertFalse(on(1).trainingDay)
        let up = SyncedSchedule.upcoming(.upperLower, days: mwf, anchor: monday, from: cal.date(byAdding: .day, value: 1, to: monday)!, count: 3, timeZone: tz)
        XCTAssertEqual(up.map(\.day), [.lower, .upper, .lower])
        XCTAssertEqual(SyncSplit.suggested(3, 5), .fullBody)
        XCTAssertEqual(SyncSplit(rawValue: "UPPER_LOWER"), .upperLower)
        XCTAssertEqual(SyncedSchedule.mondayOf(cal.date(byAdding: .day, value: 6, to: monday)!, timeZone: tz), cal.startOfDay(for: monday))
    }
}
