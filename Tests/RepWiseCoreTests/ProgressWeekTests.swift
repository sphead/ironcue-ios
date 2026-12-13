import XCTest
@testable import RepWiseCore

final class ProgressWeekTests: XCTestCase {
    let utc = TimeZone(identifier: "UTC")!
    // Wednesday 2026-12-09 12:00 UTC
    let now: Int64 = 1_765_281_600_000 + 365 * 86_400_000

    func testComparesWithTheSameDaysOfLastWeek() {
        let monday = WeekGoal.weekStart(now, timeZone: utc)
        let day: Int64 = 86_400_000
        let items: [(startedAt: Int64, volumeKg: Double)] = [
            (monday + day, 1100),            // this week
            (monday - 7 * day + day, 1000),  // last week, same point
            (monday - 7 * day + 5 * day, 9000), // last week, later than "now - 7 days": ignored
            (monday - 30 * day, 5000),
        ]
        let w = ProgressWeek.compute(items, now: now, timeZone: utc)
        XCTAssertEqual(w.workouts, 1)
        XCTAssertEqual(w.liftedKg, 1100, accuracy: 0.001)
        XCTAssertEqual(w.changePct, 10)
    }

    func testNoComparisonWithoutLastWeek() {
        let monday = WeekGoal.weekStart(now, timeZone: utc)
        XCTAssertNil(ProgressWeek.compute([(monday + 1000, 500)], now: now, timeZone: utc).changePct)
        XCTAssertEqual(ProgressWeek.compute([], now: now, timeZone: utc).workouts, 0)
    }

    func testLevelsAndAreas() {
        let l = MuscleWeek.levels([(.chest, 6), (.quads, 2), (.back, 0)], target: 12)
        XCTAssertEqual(l[.chest], .done)
        XCTAssertEqual(l[.quads], .some)
        XCTAssertEqual(l[.back], MuscleWeek.Level.none)
        let a = MuscleWeek.areaLevels(l)
        XCTAssertEqual(a["front_chest"], .done)
        XCTAssertEqual(a["front_legs"], .some)
        XCTAssertNil(a["back_back"])
    }

    func testLine() {
        XCTAssertNil(MuscleWeek.line(MuscleWeek.levels([(.chest, 0)], target: 12)))
        let s = MuscleWeek.line(MuscleWeek.levels([(.chest, 8), (.shoulders, 7), (.quads, 9)], target: 12))!
        XCTAssertEqual(s, "Chest, shoulders and legs done. Back hasn't had any sets yet.")
        XCTAssertEqual(MuscleWeek.line(MuscleWeek.levels([(.biceps, 1)], target: 12)), "A start on a few muscles. Chest hasn't had any sets yet.")
    }
}

final class BodyLevelsTests: XCTestCase {
    func testEveryMuscleHasAGroupAndTheStrongestWins() {
        for m in Muscle.allCases { XCTAssertFalse(MuscleWeek.bodyGroups(m).isEmpty, "\(m)") }
        let g = MuscleWeek.bodyLevels([.chest: .done, .back: .some, .biceps: .none, .calves: .done])
        XCTAssertEqual(g["chest"], .done); XCTAssertEqual(g["back"], .some); XCTAssertEqual(g["upperback"], .some)
        XCTAssertNil(g["arms"]); XCTAssertEqual(g["calves"], .done)
        let names: Set<String> = ["chest", "core", "shoulders", "upperback", "back", "arms", "armsback", "legs", "legsback", "glutes", "calves"]
        XCTAssertTrue(Set(Muscle.allCases.flatMap(MuscleWeek.bodyGroups)).isSubset(of: names))
    }
}

final class BodyHeatTests: XCTestCase {
    func testHeatLastWeekAndBehind() {
        let h = MuscleWeek.bodyHeat([(.chest, 6), (.back, 12), (.biceps, 0), (.quads, 30)], target: 12)
        XCTAssertEqual(h["chest"], 0.5); XCTAssertEqual(h["back"], 1); XCTAssertEqual(h["upperback"], 1)
        XCTAssertNil(h["arms"]); XCTAssertEqual(h["legs"], 1, "capped at 1")
        XCTAssertEqual(MuscleWeek.behind(h, workoutsThisWeek: 2), [])
        XCTAssertEqual(MuscleWeek.behind(["chest": 0.5], workoutsThisWeek: 1), ["back", "legs"])
        XCTAssertEqual(MuscleWeek.behind([:], workoutsThisWeek: 0), [], "no nudges before the first workout")
        let sets = [LoggedSet(exerciseId: 1, workoutId: 1, weightKg: 50, reps: 8, rir: 2, startedAt: 100),
                    LoggedSet(exerciseId: 1, workoutId: 1, weightKg: 50, reps: 8, rir: 2, startedAt: 150),
                    LoggedSet(exerciseId: 2, workoutId: 2, weightKg: 50, reps: 8, rir: 2, startedAt: 500)]
        let w = Dictionary(uniqueKeysWithValues: MuscleWeek.setsPerMuscle(sets, muscleOf: [1: .chest, 2: .back], from: 0, to: 200).map { ($0.0, $0.1) })
        XCTAssertEqual(w[.chest], 2); XCTAssertEqual(w[.back], 0)
    }
}
