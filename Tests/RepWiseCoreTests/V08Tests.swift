import XCTest
@testable import RepWiseCore

/// Same cases as the Android V08Test.
final class V08Tests: EngineTestCase {
    let bench = ExerciseInfo(id: 1, name: "Barbell Bench Press", muscle: .chest, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .horizontalPush)
    let db = ExerciseInfo(id: 2, name: "Dumbbell Bench Press", muscle: .chest, equipType: .dumbbell, isCompound: true, incrementKg: 2.0, pattern: .horizontalPush)
    let curl = ExerciseInfo(id: 3, name: "Dumbbell Curl", muscle: .biceps, equipType: .dumbbell, isCompound: false, incrementKg: 1.0, pattern: .curl)
    let squat = ExerciseInfo(id: 4, name: "Back Squat", muscle: .quads, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .squat)
    let pushUp = ExerciseInfo(id: 5, name: "Push-Up", muscle: .chest, equipType: .bodyweight, isCompound: true, incrementKg: 2.5)
    let profile = CoachProfile(goal: .hypertrophy, experience: .intermediate, daysPerWeek: 3, equipment: .fullGym)

    func sess(_ id: Int64, _ t: Int64, _ w: Double, _ reps: Int...) -> ExerciseSession {
        ExerciseSession(exerciseId: id, timestamp: t, sets: reps.map { SetLog(w, $0, 2) })
    }

    func testWarmupsRampBelowWorkingWeight() {
        let w = Warmups.forExercise(bench, 100)
        XCTAssertEqual([20, 50, 70, 85], w.map(\.weightKg))
        XCTAssertEqual([10, 8, 5, 3], w.map(\.reps))
    }

    func testNoWarmupsForLightBarOrIsolation() {
        XCTAssertTrue(Warmups.forExercise(bench, 22.5).isEmpty)
        XCTAssertTrue(Warmups.forExercise(curl, 15).isEmpty)
        XCTAssertTrue(Warmups.forExercise(pushUp, 0).isEmpty)
        XCTAssertEqual([14, 22], Warmups.forExercise(db, 30).map(\.weightKg))
    }

    func testPlatesKg() {
        let p = Plates.load(102.5, lbs: false)
        XCTAssertEqual([25, 15, 1.25], p.perSide)
        XCTAssertTrue(p.exact)
    }

    func testPlatesLbAndRemainder() {
        XCTAssertEqual([45, 45], Plates.load(225 * Units.kgPerLb, lbs: true).perSide)
        let odd = Plates.load(101, lbs: false)
        XCTAssertFalse(odd.exact)
        XCTAssertEqual(1.0, odd.remainder, accuracy: 0.001)
    }

    func testBlockPhases() {
        let b = ProgramBlock(startedAt: 0, weeks: 6)
        XCTAssertEqual(.build, Programs.status(b, 3 * day)!.phase)
        XCTAssertEqual(.lighter, Programs.status(b, 5 * 7 * day - day)!.phase)
        XCTAssertEqual(.test, Programs.status(b, 5 * 7 * day + day)!.phase)
        XCTAssertNil(Programs.status(b, 6 * 7 * day + 1))
    }

    func testLighterWeekAndTestWeekChangePlan() {
        let h: [Int64: [ExerciseSession]] = [1: [sess(1, 9 * day, 80, 8, 8, 8)], 4: [sess(4, 9 * day, 100, 8, 8, 8)]]
        let now = 10 * day
        let normal = ProgressionEngine.generate(profile: profile, exercises: [bench, squat], history: h, now: now)
        let light = ProgressionEngine.generate(profile: profile, exercises: [bench, squat], history: h,
                                               options: SessionOptions(block: BlockStatus(week: 5, weeks: 6, phase: .lighter)), now: now)
        let nb = normal.items.first { $0.exercise.id == 1 }!
        let lb = light.items.first { $0.exercise.id == 1 }!
        XCTAssertEqual(nb.sets.count - 1, lb.sets.count)
        XCTAssertLessThan(lb.sets[0].weightKg!, nb.sets[0].weightKg!)
        let test = ProgressionEngine.generate(profile: profile, exercises: [bench, squat], history: h,
                                              options: SessionOptions(block: BlockStatus(week: 6, weeks: 6, phase: .test)), now: now)
        let tb = test.items.first { $0.exercise.id == 1 }!
        XCTAssertEqual(3, tb.sets[0].reps)
        XCTAssertEqual(1, tb.sets[0].rir)
        XCTAssertGreaterThan(tb.sets[0].weightKg!, nb.sets[0].weightKg!)
        XCTAssertTrue(test.notes.contains { $0.contains("test week") })
    }

    func testGoals() {
        let pts = (0...5).map { E1rmPoint(Int64($0) * 7 * day, 90 + Double($0) * 2) }
        XCTAssertEqual(.onTrack, Goals.status(StrengthGoal(exerciseId: 1, targetKg: 110, deadline: 35 * day + 10 * 7 * day, createdAt: 0), name: "Bench", points: pts, now: 35 * day).state)
        XCTAssertEqual(.behind, Goals.status(StrengthGoal(exerciseId: 1, targetKg: 140, deadline: 35 * day + 4 * 7 * day, createdAt: 0), name: "Bench", points: pts, now: 35 * day).state)
        XCTAssertEqual(.achieved, Goals.status(StrengthGoal(exerciseId: 1, targetKg: 95, deadline: 100 * day, createdAt: 0), name: "Bench", points: pts, now: 35 * day).state)
        XCTAssertEqual(.needData, Goals.status(StrengthGoal(exerciseId: 1, targetKg: 95, deadline: 100 * day, createdAt: 0), name: "Bench", points: [], now: 35 * day).state)
    }

    func testComebackLowersWeightsAfterBreak() {
        let h: [Int64: [ExerciseSession]] = [1: [sess(1, 0, 80, 8, 8, 8)]]
        let soon = ProgressionEngine.generate(profile: profile, exercises: [bench], history: h, now: 3 * day)
        let month = ProgressionEngine.generate(profile: profile, exercises: [bench], history: h, now: 35 * day)
        XCTAssertEqual(80, soon.items[0].sets[0].weightKg!, accuracy: 0.001)
        XCTAssertEqual(65, month.items[0].sets[0].weightKg!, accuracy: 0.001)
        XCTAssertTrue(month.notes.contains { $0.hasPrefix("Welcome back") })
        let after = ProgressionEngine.prescribe(bench, ProgressionEngine.scheme(.hypertrophy, .intermediate, compound: true),
                                                [sess(1, 0, 80, 8, 8, 8), sess(1, 35 * day, 65, 10, 10, 10)])
        XCTAssertEqual(70, after.sets[0].weightKg!, accuracy: 0.001) // at most ~10% more: 65 → 70
    }

    func testWeeklyStreakForgivesCurrentWeek() {
        let utc: (Int64) -> Int64 = { _ in 0 }
        let mon = 4 * day
        var times: [Int64] = []
        for w in 0..<3 {
            let start: Int64 = mon + Int64(w) * 7 * day
            times += [start, start + day, start + 2 * day]
        }
        let inWeek4 = mon + 3 * 7 * day + 3_600_000
        let s = Streaks.compute(times, target: 3, now: inWeek4, offsetMs: utc)
        XCTAssertEqual(3, s.weeks)
        XCTAssertFalse(s.thisWeekDone)
        XCTAssertEqual(4, Streaks.compute(times + [inWeek4, inWeek4 + 1, inWeek4 + 2], target: 3, now: inWeek4 + 3, offsetMs: utc).weeks)
        let broken = Streaks.compute(times, target: 3, now: mon + 5 * 7 * day, offsetMs: utc)
        XCTAssertEqual(0, broken.weeks)
        XCTAssertEqual(3, broken.best)
    }

    func testDetectsRecordsButNotFirstTime() {
        let before = [LoggedSet(exerciseId: 1, workoutId: 1, weightKg: 80, reps: 8, rir: 2, startedAt: 0),
                      LoggedSet(exerciseId: 5, workoutId: 1, weightKg: 0, reps: 15, rir: 2, startedAt: 0)]
        let now = [LoggedSet(exerciseId: 1, workoutId: 2, weightKg: 85, reps: 8, rir: 2, startedAt: day),
                   LoggedSet(exerciseId: 5, workoutId: 2, weightKg: 0, reps: 18, rir: 1, startedAt: day),
                   LoggedSet(exerciseId: 4, workoutId: 2, weightKg: 100, reps: 5, rir: 2, startedAt: day)]
        let prs = Records.detect(now, before: before, names: [1: "Bench", 5: "Push-Up", 4: "Squat"])
        XCTAssertTrue(prs.contains { $0.exerciseId == 1 && $0.kind == .estimatedMax })
        XCTAssertTrue(prs.contains { $0.exerciseId == 1 && $0.kind == .heaviest })
        XCTAssertTrue(prs.contains { $0.exerciseId == 5 && $0.kind == .mostReps })
        XCTAssertFalse(prs.contains { $0.exerciseId == 4 })
    }

    func testMonthlyRecapCounts() {
        let rows = [
            LoggedSet(exerciseId: 1, workoutId: 1, weightKg: 80, reps: 8, rir: 2, startedAt: day),
            LoggedSet(exerciseId: 1, workoutId: 2, weightKg: 85, reps: 8, rir: 2, startedAt: 31 * day),
            LoggedSet(exerciseId: 1, workoutId: 2, weightKg: 85, reps: 8, rir: 2, startedAt: 31 * day),
            LoggedSet(exerciseId: 4, workoutId: 3, weightKg: 100, reps: 5, rir: 2, startedAt: 40 * day),
        ]
        let r = Recaps.month(rows, exercises: [bench, squat], start: 30 * day, end: 60 * day, prevStart: 0)
        XCTAssertEqual(2, r.workouts)
        XCTAssertEqual(3, r.sets)
        XCTAssertEqual(85 * 16 + 500, r.volumeKg, accuracy: 0.01)
        XCTAssertEqual(1, r.records)
        XCTAssertEqual("Barbell Bench Press", r.bestLift?.name)
        XCTAssertEqual(.chest, r.topMuscle)
        XCTAssertNotNil(r.volumeChangePct)
    }

    func testCsvEscapesAndConverts() {
        let csv = CsvExport.build([CsvExport.Row(dateIso: "2026-11-20", workout: "Upper, heavy", exercise: "Barbell Bench Press",
                                                 setNumber: 1, weightKg: 100, reps: 5, rir: nil, startedAt: "2026-11-20T18:05")])
        XCTAssertEqual("2026-11-20,\"Upper, heavy\",Barbell Bench Press,1,100,220.46,5,,2026-11-20T18:05", csv.split(separator: "\n")[1])
        // Ironcue's own export imports back in.
        let p = try! CsvImport.parse(csv, timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertEqual(p.workouts.count, 1)
        XCTAssertEqual(p.workouts[0].startedAt, 1_795_197_900_000)
        XCTAssertEqual(p.workouts[0].sets[0].weight, 100)
    }

    func testCoachAnswersFromLogs() {
        let h: [Int64: [ExerciseSession]] = [1: (1...4).map { sess(1, Int64($0) * day * 3, 80, 8, 8, 8) }]
        let ex = [bench, squat, db]
        XCTAssertTrue(CoachQA.answer("my shoulder hurts on bench", exercises: ex, history: h, profile: profile, now: 20 * day).text.contains("health professional"))
        XCTAssertTrue(CoachQA.answer("Why did my bench drop?", exercises: ex, history: h, profile: profile, now: 20 * day).text.contains("Barbell Bench Press"))
        XCTAssertTrue(CoachQA.answer("Can I train legs two days in a row?", exercises: ex, history: h, profile: profile, now: 20 * day).text.contains("72"))
        XCTAssertFalse(CoachQA.answer("hello", exercises: ex, history: h, profile: profile, now: 20 * day).suggestions.isEmpty)
        XCTAssertEqual(bench, CoachQA.findExercise("how's my bench", ex, h))
    }

    func testHowToCoversWholeCatalog() {
        for name in ExerciseCatalog.byName.keys { XCTAssertNotNil(ExerciseHowTo.forName(name), name) }
    }
}
