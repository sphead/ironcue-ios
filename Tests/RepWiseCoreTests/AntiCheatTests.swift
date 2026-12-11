import XCTest
@testable import RepWiseCore

final class AntiCheatTests: XCTestCase {
    override func setUp() { super.setUp(); Units.lbs = false }

    func testLiveCompetition() {
        XCTAssertTrue(AntiCheat.loggedLive(minutes: 45, sets: 18))
        XCTAssertFalse(AntiCheat.loggedLive(minutes: 1, sets: 20))
        XCTAssertTrue(AntiCheat.countsForCompetition(minutes: 45, sets: 18))
        XCTAssertFalse(AntiCheat.countsForCompetition(minutes: 8, sets: 6))
        XCTAssertFalse(AntiCheat.countsForCompetition(minutes: 12, sets: 40))
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        let noon: Int64 = 1_764_590_400_000 // 2025-12-01 12:00 UTC
        let ws = [AntiCheat.W(id: 1, startedAt: noon, minutes: 40, sets: 15), AntiCheat.W(id: 2, startedAt: noon + 3_600_000, minutes: 40, sets: 15),
                  AntiCheat.W(id: 3, startedAt: noon + 7_200_000, minutes: 40, sets: 15), AntiCheat.W(id: 4, startedAt: noon + 86_400_000, minutes: 5, sets: 3)]
        XCTAssertEqual(AntiCheat.competitionWorkouts(ws, calendar: utc).map(\.id), [1, 2])
    }

    func testRecordsTyposClockBadges() {
        XCTAssertTrue(AntiCheat.plausibleRecord(weightKg: 100, reps: 5, previousBestKg: 90))
        XCTAssertFalse(AntiCheat.plausibleRecord(weightKg: 140, reps: 5, previousBestKg: 90))
        let lb = 0.45359237
        if case .blocked(_, let s) = TypoCheck.check(weightKg: 1500 * lb, reps: 8, lastKg: 150 * lb, bestKg: 150 * lb, lbs: true) {
            XCTAssertEqual(s!, 150 * lb, accuracy: 0.01)
        } else { XCTFail() }
        if case .suspicious(let s) = TypoCheck.check(weightKg: 15, reps: 5, lastKg: 150, bestKg: 150, lbs: false) { XCTAssertEqual(s, 150, accuracy: 0.01) } else { XCTFail() }
        XCTAssertEqual(TypoCheck.check(weightKg: 72.5, reps: 6, lastKg: 70, bestKg: 75, lbs: false), .ok)
        XCTAssertEqual(WorkoutClock.startFor(firstSetAt: 1_000_000 + 360_000, createdAt: 1_000_000), 1_000_000 + 300_000)
        let d = Achievements.all.first { $0.kind == .streak }!
        XCTAssertEqual(PostBadges.fromKey(PostBadges.key(d)), d)
        XCTAssertFalse(PostBadges.key(d).contains("-"))
    }
}
