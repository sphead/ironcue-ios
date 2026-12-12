import XCTest
@testable import RepWiseCore

final class StartingAndUnitsTests: EngineTestCase {
    let bench = ExerciseInfo(id: 1, name: "Barbell Bench Press", muscle: .chest, equipType: .barbell, isCompound: true,
                             incrementKg: 2.5, pattern: .horizontalPush, loadFactor: 1.0, stress: [.shoulder])
    let dbPress = ExerciseInfo(id: 2, name: "Seated Dumbbell Shoulder Press", muscle: .shoulders, equipType: .dumbbell,
                               isCompound: true, incrementKg: 2.0, pattern: .verticalPush, loadFactor: 0.40)
    let pushUp = ExerciseInfo(id: 3, name: "Push-Up", muscle: .chest, equipType: .bodyweight, isCompound: true, incrementKg: 2.5)
    let est = StartingEstimates([.squat: 100, .bench: 80, .deadlift: 120])

    func testBenchIsConservative() {
        XCTAssertEqual(42.5, StartingWeights.forExercise(bench, est, reps: 10, rir: 2))
    }

    func testDumbbellPerHand() {
        XCTAssertEqual(10, StartingWeights.forExercise(dbPress, est, reps: 10, rir: 2))
    }

    func testNilWithoutEstimatesOrForBodyweight() {
        XCTAssertNil(StartingWeights.forExercise(bench, nil, reps: 10, rir: 2))
        XCTAssertNil(StartingWeights.forExercise(pushUp, est, reps: 10, rir: 2))
    }

    func testPrescribeUsesEstimateForFirstSession() {
        let p = ProgressionEngine.prescribe(bench, scheme, [], nil, est)
        XCTAssertEqual(42.5, p.sets[0].weightKg)
        XCTAssertTrue(p.reason.contains("First time"))
    }

    func testPopulationScaleBeginnerLowest() {
        XCTAssertLessThan(StartingWeights.populationScale(.beginner), StartingWeights.populationScale(.advanced))
    }

    func testLbsPrescriptionsLandOnFivePoundSteps() {
        Units.lbs = true
        let s = ExerciseSession(exerciseId: 1, timestamp: 1, sets: [SetLog(60, 10, 2), SetLog(60, 10, 2), SetLog(60, 10, 2)])
        let p = ProgressionEngine.prescribe(bench, scheme, [s])
        let lb = p.sets[0].weightKg! * Units.lbPerKg
        XCTAssertEqual(0, ((lb * 1000).rounded() / 1000).truncatingRemainder(dividingBy: 5), accuracy: 1e-6)
        XCTAssertEqual("135 lb", Units.w(p.sets[0].weightKg!))
    }

    func testUnitsFormatting() {
        XCTAssertEqual("62.5 kg", Units.w(62.5))
        Units.lbs = true
        XCTAssertEqual("135 lb", Units.w(135 * Units.kgPerLb))
        XCTAssertEqual(100, Units.fromDisplay(220.462), accuracy: 0.01)
    }

    func testForecastLbsMilestoneIsRoundPounds() {
        Units.lbs = true
        let pts = (0...5).map { E1rmPoint(Int64($0) * 7 * day, 90 + Double($0) * 1.5) }
        let f = StatsCalculator.forecast(pts, now: 35 * day)!
        XCTAssertEqual(225, f.milestone! * Units.lbPerKg, accuracy: 0.01)
    }

    /// Same reference numbers as the Python training script's self-check.
    func testModelMatchesPythonReference() {
        let raw = StartingWeightModel.predict(isMale: true, age: 25, bodyweightKg: 80, experience: .beginner)
        XCTAssertEqual(107, raw[1], accuracy: 1.0)
    }
}

final class TimeBudgetTests: EngineTestCase {
    let library = [
        ExerciseInfo(id: 1, name: "Back Squat", muscle: .quads, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .squat),
        ExerciseInfo(id: 2, name: "Barbell Bench Press", muscle: .chest, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .horizontalPush),
        ExerciseInfo(id: 3, name: "Barbell Row", muscle: .back, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .horizontalPull),
        ExerciseInfo(id: 4, name: "Romanian Deadlift", muscle: .hamstrings, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .hinge),
        ExerciseInfo(id: 5, name: "Overhead Press", muscle: .shoulders, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .verticalPush),
        ExerciseInfo(id: 6, name: "Cable Crunch", muscle: .core, equipType: .cable, isCompound: false, incrementKg: 2.5, pattern: .coreFlexion),
    ]
    let profile = CoachProfile(goal: .hypertrophy, experience: .beginner, daysPerWeek: 3, equipment: .fullGym)

    func plan(_ minutes: Int?) -> WorkoutPlan {
        ProgressionEngine.generate(profile: profile, exercises: library, history: [:], options: SessionOptions(minutes: minutes), now: 0)
    }
    func totalSets(_ p: WorkoutPlan) -> Int { p.items.reduce(0) { $0 + $1.sets.count } }

    func testFullBodyHasMainLiftsAndAccessories() {
        let p = plan(nil)
        XCTAssertEqual(.fullBody, p.day)
        XCTAssertTrue(p.items.contains { $0.primary })
        XCTAssertTrue(p.items.contains { !$0.primary })
    }

    func testShorterTimeGivesShorterWorkout() {
        let any = plan(nil), short = plan(30)
        XCTAssertLessThan(short.estimatedMinutes, any.estimatedMinutes)
        XCTAssertLessThanOrEqual(short.estimatedMinutes, 31)
        XCTAssertTrue(short.notes.contains { $0.hasPrefix("Your 30 min") })
    }

    func testLongerTimeGivesMoreSets() {
        let any = plan(nil), long = plan(75)
        XCTAssertGreaterThan(totalSets(long), totalSets(any))
        XCTAssertLessThanOrEqual(long.estimatedMinutes, 75)
    }

    func testEachTimeOptionIsMonotonic() {
        let sets = [30, 45, 60, 75].map { totalSets(plan($0)) }
        XCTAssertTrue(zip(sets, sets.dropFirst()).allSatisfy { $0 <= $1 }, "\(sets)")
        XCTAssertLessThan(sets.first!, sets.last!)
    }
}

final class AppFlowTests: XCTestCase {
    func stage(loading: Bool = false, signedIn: Bool = false, skipped: Bool = false,
               terms: Bool = false, health: Bool = false, profile: Bool = false, before: Bool = false) -> AppStage {
        stageOf(loading: loading, signedIn: signedIn, skippedSignIn: skipped, termsAccepted: terms, healthDone: health, hasProfile: profile, acceptedBefore: before)
    }
    func testNewTermsAfterAcceptingBeforeGoesToMainWithPrompt() {
        XCTAssertEqual(.main, stage(signedIn: true, terms: false, health: true, profile: true, before: true))
    }
    func testNeverAcceptedSeesSafety() { XCTAssertEqual(.safety, stage(signedIn: true, before: false)) }
    func testFreshInstallStartsAtSignIn() { XCTAssertEqual(.signIn, stage()) }
    func testWhileLoadingShowsLoading() { XCTAssertEqual(.loading, stage(loading: true, signedIn: true)) }
    func testAfterSignInShowsSafety() { XCTAssertEqual(.safety, stage(signedIn: true)) }
    func testAfterSkipShowsSafety() { XCTAssertEqual(.safety, stage(skipped: true)) }
    func testAfterTermsShowsHealthCheck() { XCTAssertEqual(.healthCheck, stage(signedIn: true, terms: true)) }
    func testAfterHealthCheckShowsDetails() { XCTAssertEqual(.details, stage(signedIn: true, terms: true, health: true)) }
    func testCompleteShowsMain() { XCTAssertEqual(.main, stage(signedIn: true, terms: true, health: true, profile: true)) }
    func testSignOutReturnsToSignIn() { XCTAssertEqual(.signIn, stage(terms: true, health: true, profile: true)) }
    func testNewTermsVersionAsksAgain() { XCTAssertEqual(.safety, stage(signedIn: true, health: true, profile: true)) }
    func testRetakeHealthCheckThenMain() {
        XCTAssertEqual(.healthCheck, stage(signedIn: true, terms: true, profile: true))
        XCTAssertEqual(.main, stage(signedIn: true, terms: true, health: true, profile: true))
    }
    func testDeleteAllBackToSignIn() { XCTAssertEqual(.signIn, stage()) }
}
