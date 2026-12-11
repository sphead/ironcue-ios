import XCTest
@testable import RepWiseCore

final class ProgramCatalogTests: EngineTestCase {
    private func equip(_ n: String) -> EquipType {
        if n.hasPrefix("Barbell") || ["Back Squat", "Overhead Press", "Romanian Deadlift", "Close-Grip Bench Press"].contains(n) { return .barbell }
        if n.contains("Dumbbell") || n.hasPrefix("Goblet") || n.hasPrefix("Hammer") || n.hasPrefix("Bulgarian") || n.hasPrefix("Incline") { return .dumbbell }
        if n.hasPrefix("Cable") || n.contains("Pulldown") || n == "Face Pull" || n == "Seated Cable Row" { return .cable }
        if n.contains("Machine") || n.contains("Leg ") || n.hasPrefix("Lying") || n.hasPrefix("Seated Leg") { return .machine }
        return .bodyweight
    }

    private lazy var exercises: [ExerciseInfo] = ExerciseCatalog.byName.keys.sorted().enumerated().map { i, n in
        let c = ExerciseCatalog.byName[n]!
        let e = equip(n)
        return ExerciseInfo(id: Int64(i + 1), name: n, muscle: Muscle.allCases.first { defaultPattern($0) == c.pattern } ?? .core,
                            equipType: e, isCompound: true, incrementKg: 2.5, pattern: c.pattern,
                            loadFactor: e == .bodyweight ? nil : 1.0, stress: c.stress)
    }

    private let ppl = ProgramCatalog.byId("push_pull_legs")!
    private let ul = ProgramCatalog.byId("upper_lower_12")!

    func testEverySlotNamesARealExercise() {
        for p in ProgramCatalog.all {
            for n in p.days.flatMap({ $0.slots }).flatMap({ $0.names }) {
                XCTAssertNotNil(ExerciseCatalog.byName[n], "\(p.id): \(n)")
            }
            for i in p.rotations.values.flatMap({ $0 }) { XCTAssertTrue(p.days.indices.contains(i)) }
        }
    }

    func testTwentyProgramsFiveFree() {
        XCTAssertEqual(ProgramCatalog.all.count, 20)
        XCTAssertEqual(Set(ProgramCatalog.all.map(\.id)).count, 20)
        XCTAssertEqual(Set(ProgramCatalog.all.filter(\.free).map(\.id)), ["first_steps", "busy_week", "push_pull_legs", "no_equipment", "machine_start"])
        XCTAssertEqual(Set(ProgramCatalog.all.map(\.art)), Set(ProgramArt.allCases))
        XCTAssertFalse(ProgramCatalog.canUse(ul, pro: false))
        XCTAssertTrue(ProgramCatalog.canUse(ppl, pro: false))
    }

    func testProgressCountsWorkouts() {
        var a = ProgramCatalog.start(ppl, daysPerWeek: 3, now: 0)
        XCTAssertEqual(ProgramCatalog.progress(ppl, a).day.englishTitle, "Push")
        a = ProgramCatalog.advance(a)
        XCTAssertEqual(ProgramCatalog.progress(ppl, a).day.englishTitle, "Pull")
        a.completed = 3
        let pr = ProgramCatalog.progress(ppl, a)
        XCTAssertEqual(pr.week, 2); XCTAssertEqual(pr.dayInWeek, 1)
        var six = ProgramCatalog.start(ppl, daysPerWeek: 6, now: 0); six.completed = 5
        XCTAssertEqual(ProgramCatalog.progress(ppl, six).week, 1)
        XCTAssertEqual(ProgramCatalog.progress(ppl, six).day.englishTitle, "Legs")
        XCTAssertEqual(ProgramCatalog.start(ppl, daysPerWeek: 5, now: 0).daysPerWeek, 3)
    }

    func testFinishedAndPhases() {
        var a = ProgramCatalog.start(ul, daysPerWeek: 4, now: 0)
        a.completed = 48
        XCTAssertTrue(ProgramCatalog.progress(ul, a).finished)
        a.completed = 12
        XCTAssertTrue(ProgramCatalog.dayPlan(ul, a, experience: .intermediate).deload)
        a.completed = 16
        let w5 = ProgramCatalog.dayPlan(ul, a, experience: .intermediate)
        XCTAssertEqual(w5.slots[0].repMin, 4); XCTAssertEqual(w5.slots[0].repMax, 8)
        let first = ProgramCatalog.dayPlan(ppl, ProgramCatalog.start(ppl, daysPerWeek: 3, now: 0), experience: .beginner)
        XCTAssertEqual(first.slots[0].sets, 3)
    }

    func testQuizPicks() {
        func best(_ g: QuizGoal, _ d: Int, _ e: Equipment = .fullGym, _ x: Experience = .intermediate) -> ProgramPick {
            ProgramCatalog.recommend(QuizAnswers(goal: g, daysPerWeek: d, equipment: e, experience: x)).best
        }
        XCTAssertEqual(best(.comeback, 3).program.id, "comeback")
        XCTAssertEqual(best(.muscle, 2).program.id, "busy_week")
        XCTAssertEqual(best(.glutes, 4).daysPerWeek, 4)
        XCTAssertEqual(best(.muscle, 3, .dumbbells).program.id, "dumbbells_only")
        XCTAssertEqual(best(.muscle, 3, .fullGym, .beginner).program.id, "first_steps")
        XCTAssertEqual(best(.muscle, 4).program.id, "upper_lower_12")
        XCTAssertEqual(best(.muscle, 6).daysPerWeek, 6)
        XCTAssertEqual(best(.strength, 3).program.id, "strength_foundations")
        let home = ProgramCatalog.recommend(QuizAnswers(goal: .muscle, daysPerWeek: 3, equipment: .dumbbells, experience: .intermediate))
        XCTAssertEqual(home.alternatives.count, 2)
        XCTAssertTrue(home.alternatives.allSatisfy { $0.program.needs != .fullGym })
    }

    func testCoachBuildsProgramDay() {
        let profile = CoachProfile(goal: .hypertrophy, experience: .intermediate, daysPerWeek: 3, equipment: .fullGym)
        var a = ProgramCatalog.start(ppl, daysPerWeek: 3, now: 0); a.completed = 1
        let pull = ProgramCatalog.dayPlan(ppl, a, experience: .intermediate)
        let row = exercises.first { $0.name == "Barbell Row" }!
        let now: Int64 = 100 * day
        let history = [row.id: [ExerciseSession(exerciseId: row.id, timestamp: now - 3 * day, sets: Array(repeating: SetLog(60, 10, 2), count: 4))]]
        let plan = ProgressionEngine.generate(profile: profile, exercises: exercises, history: history, options: SessionOptions(programDay: pull), now: now)
        XCTAssertEqual(plan.title, "Pull")
        XCTAssertEqual(plan.items.map(\.exercise.name), ["Barbell Row", "Lat Pulldown", "Face Pull", "Barbell Curl", "Hammer Curl"])
        XCTAssertEqual(plan.items[0].sets.count, 4)
        XCTAssertGreaterThanOrEqual(plan.items[0].sets[0].weightKg ?? 0, 60)
        XCTAssertTrue(plan.notes[0].contains("week 1 of 12"))
    }

    func testDumbbellFallbackAndDeload() {
        let home = CoachProfile(goal: .hypertrophy, experience: .intermediate, daysPerWeek: 3, equipment: .dumbbells)
        let push = ProgramCatalog.dayPlan(ppl, ProgramCatalog.start(ppl, daysPerWeek: 3, now: 0), experience: .intermediate)
        let plan = ProgressionEngine.generate(profile: home, exercises: exercises, history: [:], options: SessionOptions(programDay: push))
        XCTAssertEqual(plan.items.first?.exercise.name, "Dumbbell Bench Press")

        let gym = CoachProfile(goal: .hypertrophy, experience: .intermediate, daysPerWeek: 3, equipment: .fullGym)
        let b = exercises.first { $0.name == "Barbell Bench Press" }!
        let now: Int64 = 100 * day
        let history = [b.id: [ExerciseSession(exerciseId: b.id, timestamp: now - 2 * day, sets: Array(repeating: SetLog(80, 8, 2), count: 4))]]
        var a = ProgramCatalog.start(ppl, daysPerWeek: 3, now: 0)
        a.completed = 3
        let normal = ProgressionEngine.generate(profile: gym, exercises: exercises, history: history,
                                                options: SessionOptions(programDay: ProgramCatalog.dayPlan(ppl, a, experience: .intermediate)), now: now)
        a.completed = 15
        let light = ProgressionEngine.generate(profile: gym, exercises: exercises, history: history,
                                               options: SessionOptions(programDay: ProgramCatalog.dayPlan(ppl, a, experience: .intermediate)), now: now)
        XCTAssertLessThan(light.items[0].sets.count, normal.items[0].sets.count)
        XCTAssertLessThan(light.items[0].sets[0].weightKg!, normal.items[0].sets[0].weightKg!)
    }

    func testNewProgramsAreValid() {
        let ids = ["no_equipment", "machine_start", "power_base", "full_body_plus", "five_day_split",
                   "upper_body_builder", "back_posture", "runner_strength", "easy_joints", "athletic_base"]
        for id in ids {
            let p = ProgramCatalog.byId(id)!
            XCTAssertTrue(!p.days.isEmpty && p.days.allSatisfy { (4...6).contains($0.slots.count) }, id)
            for s in p.days.flatMap(\.slots) {
                XCTAssertTrue((2...5).contains(s.sets), id); XCTAssertTrue(s.repMin >= 2 && s.repMax >= s.repMin, id)
                for n in s.names { XCTAssertFalse(ExerciseCatalog.isTimed(n), "\(id) \(n)") }
            }
            XCTAssertTrue(BodyMap.goals.contains { $0.programIds.contains(id) }, id)
            XCTAssertFalse(p.line.isEmpty)
        }
        for s in ProgramCatalog.byId("easy_joints")!.days.flatMap(\.slots) { XCTAssertGreaterThanOrEqual(s.rir, 3) }
        let bw = QuizAnswers(goal: .general, daysPerWeek: 3, equipment: .bodyweight, experience: .beginner)
        XCTAssertEqual(ProgramCatalog.recommend(bw).best.program.id, "no_equipment")
    }
}
