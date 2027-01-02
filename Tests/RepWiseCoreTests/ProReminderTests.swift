import XCTest
@testable import RepWiseCore

final class ProReminderTests: XCTestCase {
    private let d = ProReminder.day
    private let now: Int64 = 1_800_000_000_000
    private func plan(_ days: Int64, free: Bool = false, yearly: Bool = true, renew: Bool = true) -> ProReminder.Plan {
        .init(endsAt: now + days * d, autoRenew: renew, yearly: yearly, free: free)
    }

    func testFreeDays() {
        XCTAssertFalse(ProReminder.due(plan(6, free: true), now: now))
        XCTAssertTrue(ProReminder.due(plan(5, free: true), now: now))
        XCTAssertFalse(ProReminder.due(plan(0, free: true), now: now))
        XCTAssertEqual(ProReminder.notifyAt(plan(7, free: true), now: now), now + 4 * d)
        XCTAssertNil(ProReminder.notifyAt(plan(2, free: true), now: now))
    }

    func testGift() {
        func gift(_ days: Int64) -> ProReminder.Plan { .init(endsAt: now + days * d, autoRenew: false, yearly: false, free: true, gift: true) }
        XCTAssertFalse(ProReminder.due(gift(8), now: now))
        XCTAssertTrue(ProReminder.due(gift(7), now: now))
        XCTAssertTrue(ProReminder.due(gift(1), now: now))
        XCTAssertFalse(ProReminder.due(gift(0), now: now))
        XCTAssertEqual(ProReminder.notifyAt(gift(90), now: now), now + 83 * d)
        XCTAssertNil(ProReminder.notifyAt(gift(7), now: now))
    }

    func testYearlyRenewal() {
        XCTAssertFalse(ProReminder.due(plan(91), now: now))
        XCTAssertTrue(ProReminder.due(plan(90), now: now))
        XCTAssertTrue(ProReminder.due(plan(60), now: now))
        XCTAssertFalse(ProReminder.due(plan(59), now: now))
        XCTAssertEqual(ProReminder.notifyAt(plan(365), now: now), now + 290 * d)
    }

    func testSilentWhenCancelledOrMonthly() {
        XCTAssertFalse(ProReminder.due(plan(3, free: true, renew: false), now: now))
        XCTAssertFalse(ProReminder.due(plan(3, yearly: false), now: now))
        XCTAssertNil(ProReminder.notifyAt(plan(20, yearly: false), now: now))
        XCTAssertFalse(ProReminder.due(nil, now: now))
    }

    func testCoachAnswersEveryPresetQuestion() {
        for q in CoachQA.starters {
            XCTAssertFalse(CoachQA.answer(q, exercises: [], history: [:], profile: nil, now: now).text.isEmpty, q)
        }
        XCTAssertTrue(CoachQA.answer(CoachQA.pain, exercises: [], history: [:], profile: nil, now: now).text.contains("health professional"))
    }
}
