import XCTest
@testable import RepWiseCore

final class CsvImportTests: EngineTestCase {
    let utc = TimeZone(identifier: "UTC")!

    let appA = """
    "title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"
    "Push Day","26 Nov 2026, 18:05","26 Nov 2026, 19:10","","Bench Press (Barbell)",,"",0,"warmup",40,10,,,
    "Push Day","26 Nov 2026, 18:05","26 Nov 2026, 19:10","","Bench Press (Barbell)",,"",1,"normal",80,8,,,8
    "Push Day","26 Nov 2026, 18:05","26 Nov 2026, 19:10","","Bench Press (Barbell)",,"",2,"normal",80,7,,,9
    "Push Day","26 Nov 2026, 18:05","26 Nov 2026, 19:10","","Lateral Raise (Dumbbell)",,"",0,"normal",10,15,,,
    "Push Day","26 Nov 2026, 18:05","26 Nov 2026, 19:10","","Landmine Press, Kneeling",,"",0,"normal",25,10,,,
    "Run","27 Nov 2026, 07:00","27 Nov 2026, 07:30","","Running",,"",0,"normal",,,5,1800,
    "Legs","28 Nov 2026, 18:00","28 Nov 2026, 19:00","","Squat (Barbell)",,"",0,"normal",100,5,,,
    """

    let appB = """
    Date;Workout Name;Duration;Exercise Name;Set Order;Weight;Reps;Distance;Seconds;Notes;Workout Notes;RPE
    2026-11-20 17:30:00;Evening;1h 5m;Deadlift (Barbell);W;135;5;0;0;;;
    2026-11-20 17:30:00;Evening;1h 5m;Deadlift (Barbell);1;315;5;0;0;;;
    2026-11-20 17:30:00;Evening;1h 5m;Lat Pulldown (Cable);1;120;10;0;0;;;
    2026-11-20 17:30:00;Evening;1h 5m;Bicep Curl (Dumbbell);1;30;12;0;0;;;
    """

    func testReadsOneRowPerSetWithKg() throws {
        let p = try CsvImport.parse(appA, timeZone: utc)
        XCTAssertEqual(p.source, .appA)
        XCTAssertEqual(p.lbs, false)
        XCTAssertEqual(p.workouts.count, 2)
        let push = p.workouts[0]
        XCTAssertEqual(push.title, "Push Day")
        XCTAssertEqual(push.sets.count, 4)
        XCTAssertEqual(push.finishedAt! - push.startedAt, 65 * 60_000)
        XCTAssertEqual(push.sets[0].rir, 2)
        XCTAssertEqual(push.sets[3].exercise, "Landmine Press, Kneeling")
        XCTAssertEqual(p.exercises.first, "Bench Press (Barbell)")
    }

    func testSemicolonFileWithoutUnits() throws {
        let p = try CsvImport.parse(appB, timeZone: utc)
        XCTAssertEqual(p.source, .appB)
        XCTAssertNil(p.lbs)
        XCTAssertEqual(p.workouts[0].sets.count, 3)
        XCTAssertEqual(p.workouts[0].finishedAt! - p.workouts[0].startedAt, 65 * 60_000)
        var mapping: [String: String?] = [:]
        for e in p.exercises { mapping[e] = CsvImport.match(e) }
        let b = CsvImport.toBackup(p, mapping: mapping, lbs: true, now: 0)
        // Deadlift is now in the built-in library, so no custom exercise is created for it.
        XCTAssertEqual(b.workouts[0].sets.first { $0.exercise == "Barbell Deadlift" }?.weightKg ?? 0, 142.88, accuracy: 0.01)
        XCTAssertTrue(b.exercises.isEmpty)
        XCTAssertTrue(b.workouts[0].sets.contains { $0.exercise == "Lat Pulldown" })
        XCTAssertTrue(b.workouts[0].sets.contains { $0.exercise == "Dumbbell Curl" })
    }

    func testMatchesCommonNames() {
        let cases = [
            "Bench Press (Barbell)": "Barbell Bench Press", "Bench Press (Dumbbell)": "Dumbbell Bench Press",
            "Incline Bench Press (Dumbbell)": "Incline Dumbbell Press", "Squat (Barbell)": "Back Squat",
            "Leg Press (Machine)": "Leg Press", "Lat Pulldown (Cable)": "Lat Pulldown",
            "Seated Cable Row - V Grip (Cable)": "Seated Cable Row", "Bent Over Row (Barbell)": "Barbell Row",
            "Overhead Press (Barbell)": "Overhead Press", "Shoulder Press (Dumbbell)": "Seated Dumbbell Shoulder Press",
            "Lateral Raise (Cable)": "Cable Lateral Raise", "Bicep Curl (Barbell)": "Barbell Curl",
            "Hammer Curl (Dumbbell)": "Hammer Curl", "Triceps Rope Pushdown": "Cable Pushdown",
            "Romanian Deadlift (Dumbbell)": "Dumbbell Romanian Deadlift", "Romanian Deadlift (Barbell)": "Romanian Deadlift",
            "Hip Thrust (Barbell)": "Barbell Hip Thrust", "Lying Leg Curl (Machine)": "Lying Leg Curl",
            "Seated Leg Curl (Machine)": "Seated Leg Curl", "Leg Extension (Machine)": "Leg Extension",
            "Pull Up": "Pull-Up", "Chin Up": "Chin-Up", "Push Up": "Push-Up", "Triceps Dip": "Dips",
            "Chest Fly (Dumbbell)": "Dumbbell Fly", "Cable Fly Crossovers": "Cable Fly", "Face Pull": "Face Pull",
            "Bulgarian Split Squat": "Bulgarian Split Squat", "Dumbbell Row": "One-Arm Dumbbell Row",
            "Hanging Knee Raise": "Hanging Knee Raise", "Hanging Leg Raise": "Hanging Leg Raise",
            "Deadlift (Barbell)": "Barbell Deadlift", "Front Squat (Barbell)": "Front Squat",
            "Seated Calf Raise (Machine)": "Seated Calf Raise", "Plank": "Plank",
            "Glute Kickback (Cable)": "Cable Kickback",
        ]
        let wrong = cases.filter { CsvImport.match($0.key) != $0.value }.map { "\($0.key) -> \(CsvImport.match($0.key) ?? "nil")" }
        XCTAssertEqual(wrong, [])
        XCTAssertEqual(CsvImport.guessMuscle("Nordic Hamstring Curl"), .hamstrings)
    }

    func testImportIntoStoreTwiceAddsOnce() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("csv-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let s = RepWiseStore(fileURL: url, clock: { 100 * day })
        let p = try CsvImport.parse(appA, timeZone: utc)
        var mapping: [String: String?] = [:]
        for e in p.exercises { mapping[e] = CsvImport.match(e) }
        XCTAssertEqual(s.importCsv(p, mapping: mapping, lbs: false), 2)
        XCTAssertEqual(s.importCsv(p, mapping: mapping, lbs: false), 0)
        XCTAssertEqual(s.finishedWorkouts.count, 2)
        XCTAssertTrue(s.data.customExercises.contains { $0.name == "Landmine Press, Kneeling" })
        XCTAssertFalse(s.history.isEmpty)
    }

    func testRejectsOtherFiles() {
        for bad in ["", "name,email\nA,b@c.d", "exercise,reps\n"] {
            XCTAssertThrowsError(try CsvImport.parse(bad, timeZone: utc))
        }
    }

    func testBackupCarriesProgramAndTrial() {
        func b(_ profile: BProfile?, _ program: BProgram?, _ trial: BTrial? = nil) -> Backup {
            Backup(createdAt: 0, platform: "x", profile: profile, exercises: [], workouts: [], body: [], feedback: [], routines: [], deleted: [],
                   program: program, trial: trial)
        }
        let prof = BProfile(goal: "STRENGTH", experience: "BEGINNER", daysPerWeek: 3, equipment: "FULL_GYM", bodyweightKg: nil,
                            sessionMinutes: nil, useLbs: false, sex: nil, age: nil, displayName: nil, createdAt: nil)
        let remote = b(prof, BProgram(id: "push_pull_legs", daysPerWeek: 3, startedAt: 100, completed: 5, together: false), BTrial(programId: "upper_lower_12", startedAt: 50))
        let fresh = BackupMerge.plan(local: b(nil, nil), remote: remote)
        XCTAssertEqual(fresh.program?.id, "push_pull_legs")
        XCTAssertEqual(fresh.trial?.programId, "upper_lower_12")
        XCTAssertEqual(BackupMerge.plan(local: b(prof, BProgram(id: "push_pull_legs", daysPerWeek: 3, startedAt: 100, completed: 2, together: false)), remote: remote).program?.completed, 5)
        XCTAssertNil(BackupMerge.plan(local: b(prof, BProgram(id: "glute_focus", daysPerWeek: 3, startedAt: 200, completed: 0, together: false)), remote: remote).program)
        XCTAssertNil(BackupMerge.plan(local: b(prof, nil), remote: remote).program)
        // Round trip through JSON
        let back = try! BackupCodec.decodeJSON(BackupCodec.encodeJSON(remote, appVersion: ""))
        XCTAssertEqual(back.program, remote.program)
        XCTAssertEqual(back.trial, remote.trial)
    }

    func testTrialBonusAndJoin() {
        let ul = ProgramCatalog.byId("upper_lower_12")!, fs = ProgramCatalog.byId("first_steps")!, ppl = ProgramCatalog.byId("push_pull_legs")!
        let t = ProgramTrial(programId: ul.id, startedAt: 0)
        XCTAssertFalse(ProgramCatalog.canStartTrial(ul, pro: false, trial: nil))   // the store trial replaces it
        XCTAssertFalse(ProgramCatalog.canStartTrial(ul, pro: false, trial: t))
        XCTAssertTrue(ProgramCatalog.canFollow(ul, pro: false, trial: t, now: 20 * day))
        var t4 = t; t4.workouts = 4
        XCTAssertEqual(ProgramCatalog.trialWorkoutsLeft(t4), 1)
        var t5 = t; t5.workouts = 5
        XCTAssertFalse(ProgramCatalog.canFollow(ul, pro: false, trial: t5, now: day))
        XCTAssertFalse(ProgramCatalog.canFollow(ul, pro: false, trial: t, now: 61 * day))
        XCTAssertTrue(ProgramCatalog.canFollow(ul, pro: false, trial: nil, now: 0, crewUnlocked: true))

        var a = ProgramCatalog.start(fs, daysPerWeek: 3, now: 0)
        XCTAssertEqual(ProgramCatalog.dayPlan(fs, a, experience: .advanced).bonusCount, 0)
        a.together = true
        XCTAssertEqual(ProgramCatalog.dayPlan(fs, a, experience: .beginner).bonusCount, 0)
        XCTAssertEqual(ProgramCatalog.dayPlan(fs, a, experience: .intermediate).bonusCount, 2)
        var b = ProgramCatalog.start(ppl, daysPerWeek: 3, now: 0); b.together = true
        XCTAssertEqual(ProgramCatalog.dayPlan(ppl, b, experience: .intermediate).bonusCount, 0)
        XCTAssertEqual(ProgramCatalog.dayPlan(ppl, b, experience: .advanced).bonusCount, 2)

        let j = ProgramCatalog.joinPlan(partnerName: "Priya", exercises: [("Goblet Squat", 3), ("barbell bench press", nil), ("Goblet Squat", 2)])
        XCTAssertTrue(j.joined)
        XCTAssertEqual(j.slots.count, 2)
        XCTAssertEqual(j.day.title, "Priya's workout")
    }
}
