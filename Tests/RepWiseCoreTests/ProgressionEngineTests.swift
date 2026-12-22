import XCTest
@testable import RepWiseCore

let day: Int64 = 24 * 3_600_000

let bench = ExerciseInfo(id: 1, name: "Barbell Bench Press", muscle: .chest, equipType: .barbell, isCompound: true, incrementKg: 2.5,
                         pattern: .horizontalPush, loadFactor: 1.0, stress: [.shoulder, .elbow, .wrist])
let dbBench = ExerciseInfo(id: 5, name: "Dumbbell Bench Press", muscle: .chest, equipType: .dumbbell, isCompound: true, incrementKg: 2.0,
                           pattern: .horizontalPush, loadFactor: 0.40, stress: [.shoulder, .elbow])
let pushUp = ExerciseInfo(id: 2, name: "Push-Up", muscle: .chest, equipType: .bodyweight, isCompound: true, incrementKg: 2.5)
let squat = ExerciseInfo(id: 3, name: "Back Squat", muscle: .quads, equipType: .barbell, isCompound: true, incrementKg: 2.5,
                         pattern: .squat, stress: [.knee, .hip, .lowerBack])
let legExt = ExerciseInfo(id: 4, name: "Leg Extension", muscle: .quads, equipType: .machine, isCompound: false, incrementKg: 2.5,
                          pattern: .kneeExtension, stress: [.knee])
let scheme = ProgressionEngine.Scheme(6, 10, 3, 2)

func session(_ t: Int64, _ w: Double, _ reps: Int..., rir: Int? = 2, target: Int? = nil) -> ExerciseSession {
    ExerciseSession(exerciseId: 1, timestamp: t,
                    sets: reps.map { SetLog(w, $0, rir, targetReps: target, targetRir: target != nil ? 2 : nil) })
}

/// Tests share the global unit setting; force kg unless a test says otherwise.
class EngineTestCase: XCTestCase {
    override func setUp() { Units.lbs = false }
    override func tearDown() { Units.lbs = false }
}

final class ProgressionEngineTests: EngineTestCase {

    // MARK: progression

    func testNewBarbellExerciseStartsWithTheEmptyBar() {
        let p = ProgressionEngine.prescribe(bench, scheme, [])
        XCTAssertEqual(3, p.sets.count)
        XCTAssertEqual(20, p.sets[0].weightKg)
    }

    func testInRangeAddsOneRep() {
        let p = ProgressionEngine.prescribe(bench, scheme, [session(day, 60, 8, 8, 7)])
        XCTAssertEqual(60, p.sets[0].weightKg)
        XCTAssertEqual(8, p.sets[0].reps)
    }

    func testTopOfRangeAddsWeightAndResetsReps() {
        let p = ProgressionEngine.prescribe(bench, scheme, [session(day, 60, 10, 10, 10)])
        XCTAssertEqual(62.5, p.sets[0].weightKg)
        XCTAssertEqual(6, p.sets[0].reps)
    }

    func testPoundReasonNamesTheWeightOnTheCard() {
        Units.lbs = true
        // Weights logged in kg don't land on 5 lb steps: the words must still match the planned weight.
        for top in [51.0, 52.0, 53.3] {
            let p = ProgressionEngine.prescribe(bench, scheme, [session(2 * day, top, 8, 8, 8), session(day, 57.5, 8, 8, 8)])
            XCTAssertTrue(p.reason.contains(Units.w(p.sets[0].weightKg!)), p.reason)
        }
    }

    func testMissedTwiceDropsWeight() {
        let h = [session(2 * day, 60, 5, 5, 4), session(day, 60, 5, 4, 4)]
        XCTAssertLessThan(ProgressionEngine.prescribe(bench, scheme, h).sets[0].weightKg!, 60)
    }

    func testStallTriggersDeloadOnce() {
        let h = (1...4).map { session(Int64($0) * day, 60, 8, 8, 8) }
        XCTAssertEqual(55, ProgressionEngine.prescribe(bench, scheme, h).sets[0].weightKg)
        let next = ProgressionEngine.prescribe(bench, scheme, h + [session(5 * day, 55, 7, 7, 7)])
        XCTAssertEqual(60, next.sets[0].weightKg)
    }

    func testBodyweightProgressesReps() {
        let s = ExerciseSession(exerciseId: 2, timestamp: day, sets: [SetLog(0, 12, 2), SetLog(0, 11, 2)])
        XCTAssertEqual(12, ProgressionEngine.prescribe(pushUp, scheme, [s]).sets[0].reps)
    }

    func testRepsOnlyIgnoresOldWeight() {
        let deadBug = ExerciseInfo(id: 3, name: "Dead Bug", muscle: .core, equipType: .bodyweight, isCompound: false, incrementKg: 2.5, repsOnly: true)
        let s = ExerciseSession(exerciseId: 3, timestamp: day, sets: [SetLog(9.07, 8, 2), SetLog(9.07, 8, 2)])
        let p = ProgressionEngine.prescribe(deadBug, scheme, [s])
        XCTAssertEqual(0, p.sets[0].weightKg)
        XCTAssertEqual(9, p.sets[0].reps)
        XCTAssertEqual(.repsOnly, deadBug.kind)
    }

    func testLoadKinds() {
        let lib = Dictionary(ExerciseCatalog.library().map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        XCTAssertEqual(lib["Dead Bug"]?.kind, .repsOnly)
        XCTAssertEqual(lib["Crunches"]?.kind, .repsOnly)
        XCTAssertEqual(lib["Pull-Up"]?.kind, .bodyweightPlus)
        XCTAssertEqual(lib["Plank"]?.kind, .timed)
        XCTAssertEqual(lib["Assisted Pull Ups"]?.kind, .weighted)
        XCTAssertEqual(lib["Dumbbell Curl"]?.kind, .weighted)
    }

    // MARK: personal learning

    func testFastResponderGetsDoubleIncrement() {
        let h = (1...3).map { session(Int64($0) * day, 60, 10, 10, 10, rir: 3, target: 8) }
        let stats = PersonalModel.statsFor(exerciseId: 1, sessions: h, feedback: [])
        XCTAssertEqual(2, stats.incrementSteps)
        XCTAssertEqual(65, ProgressionEngine.prescribe(bench, scheme, Array(h.suffix(1)), stats).sets[0].weightKg)
    }

    func testTooHeavyFeedbackMakesCoachConfirmBeforeJump() {
        let fb = [Feedback(exerciseId: 1, kind: .tooHeavy, at: day), Feedback(exerciseId: 1, kind: .tooHeavy, at: 2 * day)]
        let stats = PersonalModel.statsFor(exerciseId: 1, sessions: [], feedback: fb)
        XCTAssertEqual(2, stats.confirmSessions)
        XCTAssertEqual(60, ProgressionEngine.prescribe(bench, scheme, [session(day, 60, 10, 10, 10)], stats).sets[0].weightKg)
    }

    // MARK: avoid an area today

    func testAvoidKneeLeavesOutKneeExercisesAndPointsToProfessional() {
        let plan = ProgressionEngine.generate(
            profile: CoachProfile(goal: .hypertrophy, experience: .intermediate, daysPerWeek: 3, equipment: .fullGym),
            exercises: [bench, squat, legExt], history: [:],
            options: SessionOptions(avoid: [.knee]), now: 10 * day)
        XCTAssertFalse(plan.items.contains { $0.exercise.stress.contains(.knee) })
        XCTAssertTrue(plan.items.contains { $0.exercise.id == bench.id })
        XCTAssertTrue(plan.notes.contains { $0.contains("Avoiding your knee today") && $0.contains("health professional") })
    }

    func testAvoidNeverChangesLoads() {
        let h: [Int64: [ExerciseSession]] = [1: [ExerciseSession(exerciseId: 1, timestamp: day,
                                                                  sets: [SetLog(60, 8, 2), SetLog(60, 8, 2), SetLog(60, 8, 2)])]]
        let profile = CoachProfile(goal: .hypertrophy, experience: .intermediate, daysPerWeek: 3, equipment: .fullGym)
        let normal = ProgressionEngine.generate(profile: profile, exercises: [bench, squat], history: h, now: 10 * day)
        let avoiding = ProgressionEngine.generate(profile: profile, exercises: [bench, squat], history: h,
                                                  options: SessionOptions(avoid: [.knee]), now: 10 * day)
        XCTAssertEqual(normal.items.first { $0.exercise.id == bench.id }!.sets,
                       avoiding.items.first { $0.exercise.id == bench.id }!.sets)
    }

    func testSwapOptionsExcludeAvoidedAreas() {
        let opts = SessionPlanner.swapOptions(bench, [bench, dbBench, pushUp, squat], .fullGym, [.shoulder], [])
        XCTAssertFalse(opts.contains { $0.stress.contains(.shoulder) })
    }

    // MARK: swaps & time

    func testConvertLoadBarbellToDumbbell() {
        XCTAssertEqual(38, SessionPlanner.convertLoad(bench, dbBench, 100))
        XCTAssertEqual(0, SessionPlanner.convertLoad(bench, pushUp, 100))
        XCTAssertNil(SessionPlanner.convertLoad(bench, squat, 100))
    }

    func testSwapOptionsPrefersSamePattern() {
        let opts = SessionPlanner.swapOptions(bench, [bench, dbBench, pushUp, squat], .fullGym, [], [])
        XCTAssertEqual(dbBench.id, opts.first?.id)
        XCTAssertFalse(opts.contains { $0.id == squat.id })
    }

    func testTimeBudgetShrinksPlan() {
        let items = (1...6).map { i -> PlannedExercise in
            let ex = ExerciseInfo(id: Int64(i), name: "Ex\(i)", muscle: Muscle.allCases[i], equipType: .cable,
                                  isCompound: i <= 2, incrementKg: 2.5)
            return PlannedExercise(ex, Array(repeating: PlannedSet(20, 10, 2), count: 4), "", primary: i <= 2)
        }
        let before = SessionPlanner.estimateMinutes(items)
        let (fitted, notes) = SessionPlanner.fitToTime(items, 30)
        XCTAssertGreaterThan(before, 30)
        XCTAssertTrue(SessionPlanner.estimateMinutes(fitted) <= 30 || fitted.count <= 2)
        XCTAssertEqual(2, fitted.filter(\.primary).count)
        XCTAssertFalse(notes.isEmpty)
    }

    // MARK: day choice & forecast

    func testPlanPicksLeastRecentlyTrainedDay() {
        let now = 10 * day
        let h: [Int64: [ExerciseSession]] = [1: [ExerciseSession(exerciseId: 1, timestamp: now - day, sets: [SetLog(60, 8, 2)])]]
        let plan = ProgressionEngine.generate(
            profile: CoachProfile(goal: .hypertrophy, experience: .intermediate, daysPerWeek: 4, equipment: .fullGym),
            exercises: [bench, squat], history: h, now: now)
        XCTAssertEqual(.lower, plan.day)
    }

    func testForecastRisingTrendGivesEta() {
        let pts = (0...5).map { E1rmPoint(Int64($0) * 7 * day, 90 + Double($0) * 1.5) }
        let f = StatsCalculator.forecast(pts, now: 35 * day)!
        XCTAssertFalse(f.flat)
        XCTAssertEqual(100, f.milestone)
        XCTAssertEqual(1.5, f.kgPerWeek, accuracy: 0.01)
        XCTAssertNotNil(f.etaMillis)
    }

    func testForecastFlatTrend() {
        let pts = (0...4).map { E1rmPoint(Int64($0) * 7 * day, 100) }
        XCTAssertTrue(StatsCalculator.forecast(pts, now: 28 * day)!.flat)
    }
}
