import XCTest
@testable import RepWiseCore

final class StoreTests: EngineTestCase {
    var now: Int64 = 10 * day
    var url: URL!

    override func setUp() {
        super.setUp()
        url = FileManager.default.temporaryDirectory.appendingPathComponent("rw-\(UUID().uuidString).json")
    }
    override func tearDown() { try? FileManager.default.removeItem(at: url); super.tearDown() }

    func makeStore() -> RepWiseStore { RepWiseStore(fileURL: url, clock: { [unowned self] in self.now }) }

    func onboard(_ s: RepWiseStore) {
        s.skipSignIn()
        s.acceptTerms()
        s.completeHealthCheck(clearanceAdvised: false)
        s.saveProfile(Profile(goal: .hypertrophy, experience: .beginner, daysPerWeek: 3, equipment: .fullGym))
    }

    func testLifecycleStepsAndPersistence() {
        let s = makeStore()
        XCTAssertEqual(.signIn, s.stage())
        s.signedIn(Account(userId: "abc", name: "Sam", email: nil))
        XCTAssertEqual(.safety, s.stage())
        s.acceptTerms()
        XCTAssertEqual(.healthCheck, s.stage())
        s.completeHealthCheck(clearanceAdvised: true)
        XCTAssertEqual(.details, s.stage())
        s.saveProfile(Profile())
        XCTAssertEqual(.main, s.stage())

        let reloaded = makeStore()
        XCTAssertEqual(.main, reloaded.stage())
        XCTAssertEqual("Sam", reloaded.data.account?.name)
        XCTAssertTrue(reloaded.data.legal.clearanceAdvised)

        reloaded.signOut()
        XCTAssertEqual(.signIn, reloaded.stage())
        XCTAssertNotNil(reloaded.data.profile) // data kept on sign-out
    }

    func testDeleteAllClearsEverything() {
        let s = makeStore()
        onboard(s)
        s.startEmpty()
        s.deleteAllData()
        XCTAssertEqual(.signIn, s.stage())
        XCTAssertTrue(s.data.workouts.isEmpty)
        XCTAssertEqual(.signIn, makeStore().stage())
    }

    func testPlanStartLogFinishThenCoachProgresses() {
        let s = makeStore()
        onboard(s)
        let plan = s.generatePlan(SessionOptions())!
        XCTAssertFalse(plan.items.isEmpty)
        s.startFromPlan(plan)
        var w = s.activeWorkout!
        XCTAssertEqual(plan.items.count, w.blocks.count)

        // Log every set of the first exercise at 50 kg × 12 reps (top of the range), skip the rest.
        let firstEx = w.blocks[0].sets[0].exerciseId
        for set in w.blocks[0].sets {
            var t = set
            t.weightKg = 50; t.reps = 12; t.rir = 2; t.completed = true
            s.updateSet(t)
        }
        s.finishWorkout()
        XCTAssertNil(s.activeWorkout)
        w = s.finishedWorkouts[0]
        XCTAssertTrue(w.sets.allSatisfy(\.completed))
        XCTAssertEqual(1, s.historyItems().count)

        // Two days later the coach knows this lift.
        now += 2 * day
        XCTAssertEqual(1, s.history[firstEx]?.count)
        let next = s.generatePlan(SessionOptions())!
        if let item = next.items.first(where: { $0.exercise.id == firstEx }) {
            XCTAssertNotNil(item.sets[0].weightKg)
            XCTAssertGreaterThanOrEqual(item.sets[0].weightKg!, 50)
        }
        XCTAssertEqual(1, s.stats().totalWorkouts)
    }

    func testDeletedWorkoutComesBackWithEverySetFor24Hours() {
        let s = makeStore()
        onboard(s)
        XCTAssertTrue(s.startProgram(ProgramCatalog.byId("push_pull_legs")!, daysPerWeek: 3, pro: false))
        var o = SessionOptions(); o.programDay = s.programDayToday(pro: false)
        s.startFromPlan(s.generatePlan(o)!)
        var set = s.activeWorkout!.sets[0]
        set.weightKg = 42.5; set.reps = 7; set.completed = true
        s.updateSet(set)
        let before = s.activeWorkout!
        s.discardActiveWorkout()
        XCTAssertNil(s.activeWorkout)
        // It survives closing the app; the clock goes on from where it was.
        now += 3_600_000
        let again = makeStore()
        XCTAssertNotNil(again.deletedWorkout())
        XCTAssertTrue(again.restoreDeleted())
        XCTAssertEqual(before.sets, again.activeWorkout?.sets)
        XCTAssertEqual(before.startedAt + 3_600_000, again.activeWorkout?.startedAt)
        XCTAssertNil(again.deletedWorkout())
        // It still counts for the program.
        again.finishWorkout()
        XCTAssertEqual(1, again.data.program?.completed)
        XCTAssertFalse(again.restoreDeleted())
    }

    func testDeletedWorkoutIsGoneAfter24HoursAndNeverReplacesAnOpenOne() {
        let s = makeStore()
        onboard(s)
        let ex = s.exercises[0].id
        s.startEmpty(); s.addExercise(ex)
        s.discardActiveWorkout()
        s.startEmpty()
        XCTAssertFalse(s.restoreDeleted())
        XCTAssertTrue(s.activeWorkout!.sets.isEmpty)
        s.discardActiveWorkout()   // empty: nothing to keep, the older one stays
        XCTAssertNotNil(s.deletedWorkout())
        now += 86_400_000
        XCTAssertNil(s.deletedWorkout())
        XCTAssertNil(s.data.trash)
        // Signing out erases it too.
        s.startEmpty(); s.addExercise(ex); s.discardActiveWorkout(); s.signOut()
        XCTAssertNil(s.deletedWorkout())
    }

    func testProgramAdvancesOnlyWhenItsWorkoutIsFinished() {
        let s = makeStore()
        onboard(s)
        let ul = ProgramCatalog.byId("upper_lower_12")!
        XCTAssertFalse(s.startProgram(ul, daysPerWeek: 4, pro: false))
        let ppl = ProgramCatalog.byId("push_pull_legs")!
        XCTAssertTrue(s.startProgram(ppl, daysPerWeek: 3, pro: false))
        var o = SessionOptions(); o.programDay = s.programDayToday(pro: false)
        let plan = s.generatePlan(o)!
        XCTAssertEqual("Push", plan.title)
        s.startFromPlan(plan)
        XCTAssertEqual("Push", s.activeWorkout?.title)
        // Discarded: no progress
        s.discardActiveWorkout()
        XCTAssertEqual(0, s.data.program?.completed)
        s.startFromPlan(plan)
        var set = s.activeWorkout!.sets[0]
        set.weightKg = 40; set.reps = 8; set.completed = true
        s.updateSet(set)
        s.finishWorkout()
        XCTAssertEqual(1, s.data.program?.completed)
        XCTAssertEqual("Pull", s.programDayToday(pro: false)?.day.englishTitle)
        // A free workout doesn't count
        now += day
        s.startEmpty(); s.addExercise(s.exercises[0].id)
        var e = s.activeWorkout!.sets[0]; e.weightKg = 20; e.reps = 10; e.completed = true; s.updateSet(e)
        s.finishWorkout()
        XCTAssertEqual(1, makeStore().data.program?.completed)
        s.stopProgram()
        XCTAssertNil(s.programDayToday(pro: true))
    }

    func testChangingSessionMinutesChangesPlan() {
        let s = makeStore()
        onboard(s)
        s.setSessionMinutes(30)
        let short = s.generatePlan(SessionOptions())!
        s.setSessionMinutes(75)
        let long = s.generatePlan(SessionOptions())!
        let sets = { (p: WorkoutPlan) in p.items.reduce(0) { $0 + $1.sets.count } }
        XCTAssertLessThan(sets(short), sets(long))
    }

    func testSwapInWorkoutKeepsCompletedSets() {
        let s = makeStore()
        onboard(s)
        s.startFromPlan(s.generatePlan(SessionOptions())!)
        let block = s.activeWorkout!.blocks[0]
        var first = block.sets[0]
        first.weightKg = 40; first.reps = 10; first.completed = true
        s.updateSet(first)
        let oldEx = s.exercise(first.exerciseId)!
        let alt = SessionPlanner.swapOptions(oldEx, s.exercises, .fullGym, [], [oldEx.id]).first!
        s.swapInWorkout(order: block.order, newExerciseId: alt.id)
        let w = s.activeWorkout!
        XCTAssertTrue(w.sets.contains { $0.id == first.id && $0.completed })
        XCTAssertEqual(block.sets.count - 1, w.sets.filter { $0.exerciseId == alt.id }.count)
        XCTAssertNotNil(w.notes[alt.id])
    }

    func testAddAndRemoveSets() {
        let s = makeStore()
        onboard(s)
        s.startEmpty()
        s.addExercise(s.exercises[0].id)
        let n = s.activeWorkout!.sets.count
        s.addSet(order: 0)
        XCTAssertEqual(n + 1, s.activeWorkout!.sets.count)
        s.removeLastSet(order: 0)
        XCTAssertEqual(n, s.activeWorkout!.sets.count)
        s.removeExercise(order: 0)
        XCTAssertTrue(s.activeWorkout!.sets.isEmpty)
        s.finishWorkout() // nothing completed → discarded
        XCTAssertTrue(s.data.workouts.isEmpty)
    }

    func testStartingEstimatesNeedSexAgeBodyweight() {
        let s = makeStore()
        onboard(s)
        XCTAssertNil(s.startingEstimates)
        var p = s.data.profile!
        p.sex = "M"; p.age = 25; p.bodyweightKg = 80
        s.saveProfile(p)
        XCTAssertNotNil(s.startingEstimates)
        let plan = s.generatePlan(SessionOptions())!
        XCTAssertTrue(plan.items.contains { ($0.sets.first?.weightKg ?? 0) > 0 })
    }
}

final class StoreV2Tests: EngineTestCase {
    var now: Int64 = 10 * day
    var url: URL!

    override func setUp() {
        super.setUp()
        url = FileManager.default.temporaryDirectory.appendingPathComponent("rw2-\(UUID().uuidString).json")
    }
    override func tearDown() { try? FileManager.default.removeItem(at: url); super.tearDown() }

    func makeStore() -> RepWiseStore { RepWiseStore(fileURL: url, clock: { [unowned self] in self.now }) }

    func onboarded() -> RepWiseStore {
        let s = makeStore()
        s.skipSignIn(); s.acceptTerms(); s.completeHealthCheck(clearanceAdvised: false)
        s.saveProfile(Profile(goal: .hypertrophy, experience: .beginner, daysPerWeek: 3, equipment: .fullGym))
        return s
    }

    func logFirstBlock(_ s: RepWiseStore, weight: Double, reps: Int) {
        s.startFromPlan(s.generatePlan(SessionOptions())!)
        for set in s.activeWorkout!.blocks[0].sets {
            var t = set; t.weightKg = weight; t.reps = reps; t.rir = 2; t.completed = true
            s.updateSet(t)
        }
    }

    func testOldSaveFileStillLoads() throws {
        // A v0.1 file has none of the new keys.
        let old = #"{"workouts":[],"feedback":[],"signInSkipped":true,"legal":{"healthDone":true,"clearanceAdvised":false},"nextId":5}"#
        try old.data(using: .utf8)!.write(to: url)
        let s = makeStore()
        XCTAssertTrue(s.data.signInSkipped)
        XCTAssertEqual(5, s.data.nextId)
        XCTAssertFalse(s.data.pro)
        XCTAssertTrue(s.data.goals.isEmpty)
    }

    func testFinishReturnsRecordsOnSecondSession() {
        let s = onboarded()
        logFirstBlock(s, weight: 40, reps: 10)
        let first = s.finishWorkout()
        XCTAssertNotNil(first)
        XCTAssertTrue(first!.records.isEmpty) // first time is not a record
        now += 3 * day
        logFirstBlock(s, weight: 50, reps: 10)
        let second = s.finishWorkout()!
        XCTAssertFalse(second.records.isEmpty)
        XCTAssertFalse(second.share.lines.isEmpty)
    }

    func testCustomExerciseIsAddedAndPersisted() {
        let s = onboarded()
        XCTAssertNotNil(s.addCustomExercise(name: "ab", muscle: .chest, equip: .cable, compound: false))
        XCTAssertNil(s.addCustomExercise(name: "Sled Push", muscle: .shoulders, equip: .barbell, compound: true))
        XCTAssertNotNil(s.addCustomExercise(name: "sled push", muscle: .shoulders, equip: .barbell, compound: true))
        XCTAssertTrue(makeStore().exercises.contains { $0.name == "Sled Push" })
    }

    func testEditAndDeletePastSets() {
        let s = onboarded()
        logFirstBlock(s, weight: 40, reps: 10)
        s.finishWorkout()
        let w = s.finishedWorkouts[0]
        var set = w.sets[0]
        set.reps = 12
        s.editSet(workoutId: w.id, set)
        XCTAssertEqual(12, s.workout(w.id)!.sets.first { $0.id == set.id }!.reps)
        s.deleteSet(workoutId: w.id, setId: set.id)
        XCTAssertEqual(w.sets.count - 1, s.workout(w.id)!.sets.count)
        s.renameWorkout(w.id, "  Heavy day ")
        XCTAssertEqual("Heavy day", s.workout(w.id)!.title)
    }

    func testProgramBlockOnlyAppliesWithPro() {
        let s = onboarded()
        logFirstBlock(s, weight: 40, reps: 10)
        s.finishWorkout()
        now += 2 * day
        s.startBlock(weeks: 4)
        now += 2 * 7 * day + day // week 3 of 4 → lighter
        XCTAssertEqual(.lighter, s.blockStatus?.phase)
        XCTAssertFalse(s.generatePlan(SessionOptions())!.notes.contains { $0.contains("lighter week") })
        s.setPro(true)
        XCTAssertTrue(s.generatePlan(SessionOptions())!.notes.contains { $0.contains("lighter week") })
    }

    func testGoalsStreakRecapCsvAndCoach() {
        let s = onboarded()
        logFirstBlock(s, weight: 40, reps: 10)
        s.finishWorkout()
        let exId = s.finishedWorkouts[0].sets[0].exerciseId
        s.addGoal(exerciseId: exId, targetKg: 100, deadline: now + 60 * day)
        XCTAssertEqual(1, s.goalViews().count)
        XCTAssertEqual(.needData, s.goalViews()[0].status.state)
        XCTAssertEqual(1, s.streak()?.thisWeek)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        XCTAssertEqual(1, s.monthlyRecap(calendar: utc)?.workouts)
        let csv = s.csv(calendar: utc)
        XCTAssertTrue(csv.hasPrefix(CsvExport.header))
        XCTAssertEqual(1 + s.finishedWorkouts[0].sets.count, csv.split(separator: "\n").count)
        XCTAssertTrue(csv.contains("1970-01-1"))
        XCTAssertFalse(s.ask("hi").suggestions.isEmpty)
        s.deleteAllData()
        XCTAssertTrue(s.data.goals.isEmpty)
    }

    func testSupersetAndDropInWorkout() {
        let s = onboarded()
        _ = s.startEmpty()
        let ids = s.exercises.prefix(3).map { $0.id }
        for id in ids { s.addExercise(id) }
        XCTAssertTrue(s.supersetWithNext(order: 0))
        var w = s.activeWorkout!
        XCTAssertEqual(Set(w.sets.filter { $0.order <= 1 }.compactMap(\.supersetGroup)).count, 1)
        XCTAssertTrue(w.sets.filter { $0.order == 2 }.allSatisfy { $0.supersetGroup == nil })
        s.leaveSuperset(order: 1)
        w = s.activeWorkout!
        XCTAssertTrue(w.sets.allSatisfy { $0.supersetGroup == nil })
        let first = w.sets.filter { $0.order == 2 }.sorted { $0.index < $1.index }[0]
        let before = w.sets.filter { $0.order == 2 }.count
        var f = first; f.weightKg = 50; s.updateSet(f)
        s.addDrop(after: f, increment: 2.5)
        s.addDrop(after: f, increment: 2.5)
        let block = s.activeWorkout!.sets.filter { $0.order == 2 }.sorted { $0.index < $1.index }
        XCTAssertEqual(block.count, before + 2)
        XCTAssertEqual(block.map(\.index), Array(0..<block.count))
        XCTAssertEqual(block[1].drop, true); XCTAssertEqual(block[1].weightKg, 40, accuracy: 0.01)
        XCTAssertEqual(block[2].drop, true); XCTAssertEqual(block[2].weightKg, 30, accuracy: 0.01)
        XCTAssertFalse(s.supersetWithNext(order: 2))
    }
}

/// A logged set is saved behind the screen, but never lost and never overwritten by an older copy.
final class SaveBehindTests: XCTestCase {
    func testSavedOnceInOrderAndReadBack() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("save-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let s = RepWiseStore(fileURL: url)
        s.skipSignIn()
        _ = s.startEmpty()
        s.addExercise(s.exercises[0].id)
        for i in 1...60 {
            s.saveBehind {
                for var t in s.activeWorkout!.sets { t.weightKg = Double(i); t.completed = true; s.updateSet(t) }
            }
        }
        s.flush()
        XCTAssertTrue(RepWiseStore(fileURL: url).activeWorkout!.sets.allSatisfy { $0.weightKg == 60 && $0.completed })
        // A normal save right after one behind the screen is the one that stays.
        var t = s.activeWorkout!.sets[0]
        s.saveBehind { t.weightKg = 70; s.updateSet(t) }
        t.weightKg = 80; s.updateSet(t)
        XCTAssertEqual(RepWiseStore(fileURL: url).activeWorkout!.sets[0].weightKg, 80)
        // Deleting everything can't be undone by a save that was still on its way.
        s.saveBehind { t.weightKg = 90; s.updateSet(t) }
        s.deleteAllData()
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}
