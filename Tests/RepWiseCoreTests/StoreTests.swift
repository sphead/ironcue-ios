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
