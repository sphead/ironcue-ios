import XCTest
@testable import RepWiseCore

final class BackupTests: EngineTestCase {
    var now: Int64 = 20 * day
    var urls: [URL] = []

    override func tearDown() { urls.forEach { try? FileManager.default.removeItem(at: $0) }; super.tearDown() }

    func makeStore() -> RepWiseStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bk-\(UUID().uuidString).json")
        urls.append(url)
        return RepWiseStore(fileURL: url, clock: { [unowned self] in self.now })
    }

    func onboarded() -> RepWiseStore {
        let s = makeStore()
        s.skipSignIn(); s.acceptTerms(); s.completeHealthCheck(clearanceAdvised: false)
        s.saveProfile(Profile(goal: .strength, experience: .intermediate, daysPerWeek: 4, equipment: .fullGym, bodyweightKg: 80, useLbs: true, age: 30))
        return s
    }

    func logWorkout(_ s: RepWiseStore, kg: Double) {
        let plan = s.generatePlan(SessionOptions())!
        s.startFromPlan(plan)
        var set = s.activeWorkout!.sets[0]
        set.weightKg = kg; set.reps = 8; set.completed = true
        s.updateSet(set)
        s.finishWorkout()
        now += day
    }

    /// A backup made by the Android app (same format).
    let androidJSON = """
    {"format":"ironcue-backup","formatVersion":1,"createdAt":1793620800000,"platform":"android","appVersion":"0.9",
     "profile":{"goal":"HYPERTROPHY","experience":"BEGINNER","daysPerWeek":3,"equipment":"DUMBBELLS","bodyweightKg":null,
                "sessionMinutes":45,"useLbs":false,"sex":"F","age":28,"displayName":"Priya","createdAt":1793000000000},
     "exercises":[{"name":"Barbell Bench Press","muscle":"CHEST","equip":"BARBELL","compound":true,"incrementKg":2.5,"custom":false},
                  {"name":"Sled Push","muscle":"QUADS","equip":"MACHINE","compound":true,"incrementKg":5,"custom":true}],
     "workouts":[{"startedAt":1793620000000,"finishedAt":1793623600000,"title":"Push day",
                  "sets":[{"exercise":"Barbell Bench Press","order":0,"index":0,"weightKg":40.0,"reps":10,"rir":2,"completed":true,
                           "targetWeightKg":40.0,"targetReps":10,"targetRir":2,"superset":null},
                          {"exercise":"Sled Push","order":1,"index":0,"weightKg":60,"reps":12,"rir":null,"completed":true}],
                  "notes":[{"exercise":"Barbell Bench Press","text":"Nice"}]}],
     "body":[{"metric":"WEIGHT","value":61.5,"takenAt":1793620000000}],
     "feedback":[{"exercise":"Barbell Bench Press","kind":"TOO_LIGHT","createdAt":1793620100000}],
     "routines":[{"id":1793000000001,"name":"My push","items":[{"exercise":"Barbell Bench Press","sets":3,"reps":8}]}],
     "deleted":["w:1700000000000"]}
    """

    func testReadsAnAndroidBackupIntoAFreshPhone() throws {
        let b = try BackupCodec.decodeJSON(Data(androidJSON.utf8))
        XCTAssertEqual(b.platform, "android")
        XCTAssertEqual(b.workouts.first?.sets.count, 2)
        XCTAssertNil(b.profile?.bodyweightKg)

        let s = makeStore()
        XCTAssertEqual(s.mergeBackup(b), 1)
        XCTAssertEqual(s.data.profile?.goal, .hypertrophy)
        XCTAssertEqual(s.data.profile?.displayName, "Priya")
        XCTAssertEqual(s.data.customExercises.map(\.name), ["Sled Push"])
        let w = s.finishedWorkouts[0]
        XCTAssertEqual(w.title, "Push day")
        XCTAssertEqual(w.sets.count, 2)
        XCTAssertEqual(s.canonicalName(w.sets.first { $0.order == 0 }!.exerciseId), "Barbell Bench Press")
        XCTAssertEqual(w.notes.values.first, "Nice")
        XCTAssertEqual(s.data.body.first?.value, 61.5)
        XCTAssertEqual(s.data.feedback.first?.kind, .tooLight)
        XCTAssertEqual(s.routines.first?.name, "My push")
        XCTAssertTrue(s.data.deleted.contains("w:1700000000000"))
        // Applying it again adds nothing.
        XCTAssertEqual(s.mergeBackup(b), 0)
        XCTAssertEqual(s.finishedWorkouts.count, 1)
    }

    func testRoundTripAndRestoreOnNewPhone() throws {
        let a = onboarded()
        logWorkout(a, kg: 100)
        logWorkout(a, kg: 102.5)
        a.addBody(.weight, value: 81, takenAt: now)
        _ = a.saveRoutine(Routine(name: "Heavy", items: [RoutineItem(exerciseId: a.exercises[0].id, sets: 5, reps: 5)]))
        let json = BackupCodec.encodeJSON(a.backupSnapshot(forUpload: true), appVersion: "1.0")
        let back = try BackupCodec.decodeJSON(json)
        XCTAssertEqual(back.workouts.count, 2)
        XCTAssertGreaterThanOrEqual(back.routines[0].id, 20 * day, "routine ids are times (ms), unique across phones")

        let b = makeStore()   // reinstall
        b.mergeBackup(back)
        XCTAssertEqual(b.finishedWorkouts.count, 2)
        XCTAssertEqual(b.data.profile?.useLbs, true)
        XCTAssertEqual(b.data.profile?.bodyweightKg, 81)
        XCTAssertEqual(b.routines.first?.items.first?.sets, 5)
        // The coach on the new phone knows the history.
        XCTAssertFalse(b.history.isEmpty)
    }

    func testDeletionsTravelAndDontComeBack() throws {
        let a = onboarded()
        logWorkout(a, kg: 50)
        logWorkout(a, kg: 52.5)
        let first = try BackupCodec.decodeJSON(BackupCodec.encodeJSON(a.backupSnapshot(forUpload: true), appVersion: ""))
        let b = makeStore()
        b.mergeBackup(first)
        XCTAssertEqual(b.finishedWorkouts.count, 2)

        // Deleted on phone A...
        let gone = a.finishedWorkouts.last!
        a.deleteWorkout(gone.id)
        XCTAssertTrue(a.data.deleted.contains(BackupMerge.workoutKey(gone.startedAt)))
        let second = try BackupCodec.decodeJSON(BackupCodec.encodeJSON(a.backupSnapshot(forUpload: true), appVersion: ""))
        // ...is removed on phone B
        b.mergeBackup(second)
        XCTAssertEqual(b.finishedWorkouts.count, 1)
        // ...and B's old copy doesn't bring it back to A.
        a.mergeBackup(first)
        XCTAssertEqual(a.finishedWorkouts.count, 1)
    }

    func testLocalProfileIsNeverOverwritten() throws {
        let b = try BackupCodec.decodeJSON(Data(androidJSON.utf8))
        let s = onboarded()
        s.mergeBackup(b)
        XCTAssertEqual(s.data.profile?.goal, .strength)
    }

    func testRejectsOtherFilesAndNewerVersions() {
        XCTAssertThrowsError(try BackupCodec.decodeJSON(Data("{\"format\":\"x\"}".utf8))) { XCTAssertEqual($0 as? BackupError, .notABackup) }
        XCTAssertThrowsError(try BackupCodec.decodeJSON(Data("{\"format\":\"ironcue-backup\",\"formatVersion\":2}".utf8))) {
            XCTAssertEqual($0 as? BackupError, .newerVersion)
        }
    }

    func testSampleAndLiveWorkoutsAreNotBackedUp() {
        let s = onboarded()
        s.startEmpty()
        XCTAssertTrue(s.backupSnapshot(forUpload: true).workouts.isEmpty)
    }

    func testTombstonesAreTrimmedToNewest() {
        let t = Set((0..<5010).map { "w:\($0)" })
        let kept = BackupMerge.trimTombstones(t)
        XCTAssertEqual(kept.count, Backup.maxTombstones)
        XCTAssertTrue(kept.contains("w:5009"))
        XCTAssertFalse(kept.contains("w:0"))
    }
}
