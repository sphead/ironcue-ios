import XCTest
@testable import RepWiseCore

/// Same checks as Android WeekSummaryTest.
final class WeekSummaryTests: XCTestCase {
    let day: Int64 = 86_400_000
    let utc = TimeZone(identifier: "UTC")!
    // Thursday 2026-11-26 12:00 UTC
    let now: Int64 = 1_795_694_400_000
    let muscles: [Int64: Muscle] = [1: .chest, 2: .back, 3: .quads, 4: .biceps, 5: .core]

    func sets(_ ex: Int64, _ n: Int, _ workout: Int64, _ at: Int64) -> [LoggedSet] {
        (0..<n).map { _ in LoggedSet(exerciseId: ex, workoutId: workout, weightKg: 50, reps: 8, rir: 2, startedAt: at) }
    }

    func testBalanceGroupsAndFlagsLaggingLegs() {
        let s = sets(1, 10, 1, now - day) + sets(2, 10, 1, now - day) + sets(4, 6, 2, now - 2 * day) + sets(3, 1, 2, now - 2 * day)
            + sets(3, 20, 9, now - 20 * day)
        let b = MuscleBalance.compute(s, muscleOf: muscles, days: 7, now: now)
        XCTAssertEqual(b.total, 27)
        XCTAssertEqual(b.slices.first?.group, .chest)
        XCTAssertEqual(b.slices.reduce(0) { $0 + $1.share }, 1, accuracy: 1e-9)
        XCTAssertEqual(b.lagging, .legs)
        XCTAssertTrue(b.headline!.contains("4%"))
        XCTAssertEqual(MuscleBalance.compute(s, muscleOf: muscles, days: 30, now: now).slices.first?.group, .legs)
    }

    func testSmallSamplesDontNag() {
        XCTAssertNil(MuscleBalance.compute(sets(1, 5, 1, now - day), muscleOf: muscles, days: 7, now: now).lagging)
        XCTAssertNil(MuscleBalance.compute([], muscleOf: muscles, days: 7, now: now).headline)
    }

    func testWeekGoalCountsWorkoutsSinceMonday() {
        let monday: Int64 = now - 3 * day - 12 * 3_600_000
        let s = sets(1, 4, 1, monday + 3_600_000) + sets(2, 3, 2, now - 3_600_000) + sets(1, 9, 3, monday - 3_600_000)
        let g = WeekGoal.compute(s, daysPerWeek: 4, now: now, timeZone: utc)
        XCTAssertEqual(g.workouts, 2); XCTAssertEqual(g.target, 4); XCTAssertEqual(g.sets, 7)
        XCTAssertEqual(g.progress, 0.5, accuracy: 1e-9)
        XCTAssertTrue(WeekGoal.compute(s, daysPerWeek: 2, now: now, timeZone: utc).done)
        XCTAssertEqual(WeekGoal.weekStart(now, timeZone: utc), monday)
    }
}

final class ProgramWeightTests: XCTestCase {
    func testProgramWeightsFollowTheirReps() {
        XCTAssertEqual(Routine.weightForReps(100, coachReps: 8, programReps: 8, stepKg: 2.5), 100)
        XCTAssertEqual(Routine.weightForReps(100, coachReps: 10, programReps: 5, stepKg: 2.5), 115)
        XCTAssertEqual(Routine.weightForReps(100, coachReps: 5, programReps: 12, stepKg: 2.5), 82.5)
        XCTAssertNil(Routine.weightForReps(nil, coachReps: 8, programReps: 5, stepKg: 2.5))
    }

    func testFreeAccountsKeepThreePrograms() {
        XCTAssertTrue(Routine.canCreate(count: 2, pro: false))
        XCTAssertFalse(Routine.canCreate(count: 3, pro: false))
        XCTAssertTrue(Routine.canCreate(count: 10, pro: true))
    }

    func testCsvDefusesSpreadsheetFormulas() {
        XCTAssertEqual(CsvExport.esc("=HYPERLINK(1)"), "'=HYPERLINK(1)")
        XCTAssertEqual(CsvExport.esc("+1,2"), "\"'+1,2\"")
        XCTAssertEqual(CsvExport.esc("a\r\nb"), "\"a\r\nb\"")
        XCTAssertEqual(CsvExport.esc("Bench press"), "Bench press")
    }
}
