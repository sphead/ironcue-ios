import XCTest
@testable import RepWiseCore

final class IronRulesTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    private let now: Int64 = 1_797_940_800_000 // Tue Dec 22 2026 12:00 UTC

    func testForgeOnlyLooksFinishedWhenItIs() {
        XCTAssertEqual(Forge.stage(0), 0); XCTAssertEqual(Forge.stage(.nan), 0); XCTAssertEqual(Forge.stage(-1), 0)
        XCTAssertEqual(Forge.stage(0.01), 1); XCTAssertEqual(Forge.stage(0.5), 6); XCTAssertEqual(Forge.stage(0.999), 11); XCTAssertEqual(Forge.stage(1), 12)
        XCTAssertEqual(Forge.part(completed: 24, daysPerWeek: 4, weeks: 12), 0.5)
        XCTAssertEqual(Forge.part(completed: 99, daysPerWeek: 4, weeks: 12), 1)
        XCTAssertEqual(Forge.part(completed: 24, daysPerWeek: 2, weeks: nil), 1)
        XCTAssertEqual(Forge.part(completed: 25, daysPerWeek: 2, weeks: nil), 1.0 / 24, accuracy: 1e-9)
        XCTAssertEqual(Forge.part(completed: 0, daysPerWeek: 0, weeks: 0), 0)
    }
    func testEveryProgramHasAPiece() {
        XCTAssertEqual(IronPiece.of(program: nil), .kettlebell)
        XCTAssertEqual(IronPiece.of(program: "upper_lower_12"), .kettlebell)
        XCTAssertEqual(IronPiece.of(program: "push_pull_legs"), .dumbbell)
        XCTAssertEqual(IronPiece.of(program: "something_new"), IronPiece.of(program: "something_new"))
    }
    func testPlate() {
        XCTAssertEqual(IronPlate.grooves([(.chest, 3), (.quads, 4), (.glutes, 4), (.core, 0)]), [3, 0, 0, 0, 0, 0, 6, 0])
        XCTAssertEqual(IronPlate.grooves(keys: [("back", 99), ("nope", 3), ("calves", -1)]), [0, 6, 0, 0, 0, 0, 0, 0])
    }
    func testRings() {
        let day: Int64 = 86_400_000
        XCTAssertEqual(WeekRings.of([], now: now, timeZone: utc), [])
        XCTAssertEqual(WeekRings.of([now], now: now, timeZone: utc), [1])
        // Sunday was last week; two weeks before that is a gap.
        XCTAssertEqual(WeekRings.of([now, now - 2 * day, now - 3 * day, now - 21 * day], now: now, timeZone: utc), [1, 0, 2, 1])
        XCTAssertEqual(WeekRings.of([now - 900 * day, now + day], now: now, timeZone: utc).count, 52)
    }
    func testRealThings() {
        XCTAssertNil(RealThing.of(5)); XCTAssertNil(RealThing.of(.infinity))
        XCTAssertEqual(RealThing.of(4717)?.thing, .elephant); XCTAssertEqual(RealThing.of(4717)?.count, 1)
        XCTAssertEqual(RealThing.of(2700)?.thing, .car); XCTAssertEqual(RealThing.of(2700)?.count, 2)
    }
    func testCracksAndRace() {
        XCTAssertEqual(GoalCracks.count(50, 100), 0); XCTAssertEqual(GoalCracks.count(100, 100), 16); XCTAssertEqual(GoalCracks.count(1, 0), 0)
        XCTAssertLessThan(GoalCracks.count(85, 100), GoalCracks.count(95, 100))
        XCTAssertEqual(LiftRace.at(100, from: 80, goal: 100), 1); XCTAssertEqual(LiftRace.at(60, from: 80, goal: 100), 0)
        let day: Int64 = 86_400_000
        let p = LiftRace.pair([(now - 40 * day, 50), (now - 60 * day, 45), (now - day, 55)], now: now)
        XCTAssertEqual(p?.then, 50); XCTAssertEqual(p?.now, 55)
        XCTAssertNil(LiftRace.pair([(now, 50)], now: now))
    }

    func testTheGoalPicksThePieceOnlyWithoutAProgram() {
        XCTAssertEquals(IronPiece.of(program: nil, goal: .strength), .plate)
        XCTAssertEquals(IronPiece.of(program: nil, goal: .hypertrophy), .dumbbell)
        XCTAssertEquals(IronPiece.of(program: nil, goal: .endurance), .kettlebell)
        XCTAssertEquals(IronPiece.of(program: nil, goal: nil), .kettlebell)
        XCTAssertEquals(IronPiece.of(program: "first_steps", goal: .hypertrophy), IronPiece.of(program: "first_steps"))
    }

    func testTurningShapesAndTodaysNumber() {
        XCTAssertEquals((0...11).map(Forge.turning), [0, 2, 2, 4, 4, 6, 6, 8, 8, 10, 10, 10])
        XCTAssertEquals(TodayLift.round(9768), 9800); XCTAssertEquals(TodayLift.round(456), 460); XCTAssertNil(TodayLift.kg(nil))
    }
}
