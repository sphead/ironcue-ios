import XCTest
@testable import RepWiseCore

final class WinsTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    private let day: Int64 = 86_400_000
    /// Monday 2026-01-05, 10:00 UTC.
    private let mon: Int64 = 1_767_607_200_000
    private func set(_ workout: Int64, _ at: Int64, _ kg: Double = 100, _ reps: Int = 1) -> LoggedSet {
        LoggedSet(exerciseId: 1, workoutId: workout, weightKg: kg, reps: reps, rir: nil, startedAt: at)
    }

    override func setUp() { Units.lbs = false }

    func testWeekShowsOnlyOnTheWorkoutThatReachesTheGoal() {
        let h = [set(1, mon), set(1, mon), set(2, mon + 2 * day)]
        XCTAssertNil(Wins.week(history: [set(1, mon)], logged: [set(2, mon + 2 * day)], daysPerWeek: 3, timeZone: utc))
        let w = Wins.week(history: h, logged: [set(3, mon + 4 * day)], daysPerWeek: 3, timeZone: utc)
        XCTAssertEqual(w?.lines, ["WEEK", "DONE"])
        XCTAssertEqual(w?.top, "Mon  Wed  Fri")
        XCTAssertEqual(w?.sub, "3 of 3 workouts")
        XCTAssertNil(Wins.week(history: h + [set(3, mon + 4 * day)], logged: [set(4, mon + 5 * day)], daysPerWeek: 3, timeZone: utc), "an extra workout doesn't show it again")
    }

    func testWeekCountsWeeksInARowAndIgnoresLastWeek() {
        let h = [set(1, mon - 7 * day), set(2, mon - 5 * day), set(3, mon)]
        XCTAssertEqual(Wins.week(history: h, logged: [set(4, mon + day)], daysPerWeek: 2, timeZone: utc)?.lines.first, "WEEK 2")
        XCTAssertNil(Wins.week(history: Array(h.prefix(2)), logged: [set(4, mon)], daysPerWeek: 2, timeZone: utc))
        // Two workouts on one day: the day is named once.
        XCTAssertEqual(Wins.week(history: [set(3, mon)], logged: [set(4, mon + 3_600_000)], daysPerWeek: 2, timeZone: utc)?.top, "Mon")
    }

    func testStrengthGoalShowsOnceWithProgress() {
        let g = StrengthGoal(exerciseId: 1, targetKg: 120, deadline: mon + 90 * day, createdAt: mon)
        let before = [E1rmPoint(mon - day, 100), E1rmPoint(mon + 40 * day, 112)]
        let now = mon + 77 * day
        XCTAssertNil(Wins.strength(g, name: "Back Squat", before: before, today: E1rmPoint(now, 119), now: now))
        XCTAssertNil(Wins.strength(g, name: "Back Squat", before: before, today: nil, now: now))
        let w = Wins.strength(g, name: "Back Squat", before: before, today: E1rmPoint(now, 122), now: now)
        XCTAssertEqual(w?.lines, ["BACK SQUAT", "122"])
        XCTAssertEqual(w?.sub, "kg estimated max")
        XCTAssertEqual(w?.hiddenLines, ["BACK SQUAT", "+22%"])
        XCTAssertEqual(w?.hiddenSub, "Stronger in 11 weeks")
        XCTAssertNil(Wins.strength(g, name: "Back Squat", before: before + [E1rmPoint(now - day, 121)], today: E1rmPoint(now, 125), now: now), "already reached")
    }

    func testHiddenWinNeverShowsTheWeight() {
        let g = StrengthGoal(exerciseId: 1, targetKg: 50, deadline: mon + day, createdAt: mon)
        let w = Wins.strength(g, name: "Curl", before: [], today: E1rmPoint(mon, 57), now: mon)
        XCTAssertEqual(w?.hiddenLines, ["CURL", "REACHED"])
        XCTAssertFalse((w!.hiddenLines + [w!.hiddenSub]).joined().contains("57"))
    }

    func testLongNamesSplitInTheMiddle() {
        XCTAssertEqual(Wins.split("Back Squat"), ["BACK SQUAT"])
        XCTAssertEqual(Wins.split("Incline Dumbbell Bench Press"), ["INCLINE DUMBBELL", "BENCH PRESS"])
        XCTAssertEqual(Wins.split("Supercalifragilistic"), ["SUPERCALIFRAGILISTIC"])
    }

    func testRecordsHideWeights() {
        let r = Wins.records([set(1, mon, 100), set(2, mon + day, 110)], names: [1: "Deadlift"])
        XCTAssertEqual(r, [WinRecord(name: "Deadlift", shown: "110 kg", hidden: "+10%")])
        XCTAssertEqual(Wins.records([set(1, mon, 100, 5)], names: [1: "Deadlift"]).first?.hidden, "5 reps")
    }

    func testMinutesPerExerciseAddUpToTheWorkout() {
        func item(_ id: Int64, _ sets: Int, _ group: Int? = nil) -> PlannedExercise {
            let ex = ExerciseInfo(id: id, name: "E\(id)", muscle: .chest, equipType: .barbell, isCompound: id < 3, incrementKg: 2.5)
            return PlannedExercise(ex, Array(repeating: PlannedSet(20, 10, 2), count: sets), "", supersetGroup: group)
        }
        let items = [item(1, 5), item(2, 3), item(3, 3, 1), item(4, 2, 1)]
        let each = SessionPlanner.minutesEach(items)
        XCTAssertEqual(each.count, 4)
        XCTAssertEqual(each.reduce(0, +) + SessionPlanner.estimateMinutes([]), SessionPlanner.estimateMinutes(items), accuracy: 0.001)
    }
}
