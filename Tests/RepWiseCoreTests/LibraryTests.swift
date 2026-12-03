import XCTest
@testable import RepWiseCore

/// The ~200-exercise library: data integrity and how the coach treats the extra exercises. Mirrors LibraryTest.kt.
final class LibraryTests: XCTestCase {
    private let day: Int64 = 24 * 3_600_000
    private let library = ExerciseCatalog.library()

    func testLibraryIsComplete() {
        XCTAssertEqual(library.count, 203)
        XCTAssertEqual(Set(library.map { $0.name.lowercased() }).count, 203)
        XCTAssertEqual(library.first?.name, "Barbell Bench Press")
        XCTAssertEqual(library[48].name, "Dead Bug")
        XCTAssertEqual(library[48].id, 49)
        XCTAssertTrue(library.prefix(49).allSatisfy { !$0.extra && !ExerciseCatalog.isExtra($0.name) })
        XCTAssertTrue(library.dropFirst(49).allSatisfy { $0.extra })
        for e in library {
            XCTAssertNotNil(ExerciseCatalog.byName[e.name], e.name)
            XCTAssertNotNil(ExerciseHowTo.byName[e.name], e.name)
        }
    }

    func testTimedExercisesCarryNoWeight() {
        XCTAssertEqual(Set(library.filter(\.timed).map(\.name)), ["Plank", "Side Plank", "Dumbbell Farmer's Walk"])
        XCTAssertTrue(library.filter(\.timed).allSatisfy { $0.loadFactor == nil })
    }

    func testGearAndEquipmentAgree() {
        let kb = library.first { $0.name == "Kettlebell Swing" }!
        XCTAssertEqual(kb.gear, .kettlebell)
        XCTAssertEqual(kb.equipType, .dumbbell)
        XCTAssertEqual(library.first { $0.name == "Smith Machine Squat" }!.gear, .smith)
        XCTAssertFalse(Equipment.dumbbells.allowsGear(.kettlebell))
        XCTAssertFalse(Equipment.bodyweight.allowsGear(.band))
        XCTAssertEqual(library.first { $0.name == "Standing Calf Raise" }!.muscle, .calves)
    }

    func testCoachNeverPicksExtraExercisesOnItsOwn() {
        let profile = CoachProfile(goal: .hypertrophy, experience: .intermediate, daysPerWeek: 3, equipment: .fullGym)
        var history: [Int64: [ExerciseSession]] = [:]
        for e in library where !e.extra { history[e.id] = [ExerciseSession(exerciseId: e.id, timestamp: day, sets: [SetLog(20, 10, 2)])] }
        for h in [[:], history] {
            for d in DayType.allCases {
                let plan = ProgressionEngine.generate(profile: profile, exercises: library, history: h, options: SessionOptions(forcedDay: d), now: 10 * day)
                XCTAssertTrue(plan.items.allSatisfy { !$0.exercise.extra }, "\(d): \(plan.items.map(\.exercise.name))")
            }
        }
    }

    func testExtraExerciseYouLoggedCanComeBack() {
        let profile = CoachProfile(goal: .hypertrophy, experience: .intermediate, daysPerWeek: 3, equipment: .fullGym)
        let hack = library.first { $0.name == "Hack Squat" }!
        let history = [hack.id: (1...5).map { ExerciseSession(exerciseId: hack.id, timestamp: Int64($0) * day, sets: [SetLog(100, 8, 2)]) }]
        let plan = ProgressionEngine.generate(profile: profile, exercises: library, history: history, options: SessionOptions(forcedDay: .legs), now: 10 * day)
        XCTAssertTrue(plan.items.contains { $0.exercise.id == hack.id })
    }

    func testTimedPrescriptionCountsSeconds() {
        let plank = library.first { $0.name == "Plank" }!
        let sch = ProgressionEngine.Scheme(6, 10, 3, 2)
        XCTAssertTrue(ProgressionEngine.prescribe(plank, sch, []).sets.allSatisfy { $0.weightKg == 0 && $0.reps == ProgressionEngine.timedStart })
        let s = [ExerciseSession(exerciseId: plank.id, timestamp: day, sets: [SetLog(0, 40, nil), SetLog(0, 35, nil)])]
        XCTAssertTrue(ProgressionEngine.prescribe(plank, sch, s).sets.allSatisfy { $0.reps == 40 })
        let long = [ExerciseSession(exerciseId: plank.id, timestamp: day, sets: [SetLog(0, 120, nil)])]
        XCTAssertTrue(ProgressionEngine.prescribe(plank, sch, long).sets.allSatisfy { $0.reps == ProgressionEngine.timedCap })
        let short = [ExerciseSession(exerciseId: plank.id, timestamp: day, sets: [SetLog(0, 5, nil)])]
        XCTAssertTrue(ProgressionEngine.prescribe(plank, sch, short).sets.allSatisfy { $0.reps == ProgressionEngine.timedStart })
    }

    func testSwapOptionsRespectGear() {
        let hack = library.first { $0.name == "Hack Squat" }!
        let home = SessionPlanner.swapOptions(hack, library, .dumbbells, [], [])
        XCTAssertFalse(home.isEmpty)
        XCTAssertTrue(home.allSatisfy { Equipment.dumbbells.allowsGear($0.gear) })
    }

    func testPickerSearchAndFilters() {
        XCTAssertEqual(ExerciseSearch.fold("Développé-couché"), "developpe couche")
        func names(_ q: String, _ m: Muscle? = nil, _ g: Gear? = nil, _ gym: Equipment? = nil) -> [String] {
            ExerciseSearch.filter(library, query: q, muscle: m, gear: g, myGym: gym).map(\.name)
        }
        XCTAssertTrue(names("squat SMITH").contains("Smith Machine Squat"))
        XCTAssertEqual(names("", .calves).count, library.filter { $0.muscle == .calves }.count)
        let home = ExerciseSearch.filter(library, query: "", muscle: nil, gear: nil, myGym: .dumbbells)
        XCTAssertFalse(home.isEmpty)
        XCTAssertTrue(home.allSatisfy { [.dumbbell, .bodyweight].contains($0.gear) })
        XCTAssertTrue(names("zzzz").isEmpty)
    }

    func testCustomExerciseWithBuiltInNameHidesBuiltIn() {
        let store = RepWiseStore(fileURL: nil)
        // A custom exercise saved before the update with what is now a built-in name.
        store.data.customExercises.append(ExerciseInfo(id: 100_001, name: "Hack Squat", muscle: .quads, equipType: .machine, isCompound: true, incrementKg: 2.5))
        XCTAssertEqual(store.exercises.filter { $0.name == "Hack Squat" }.map(\.id), [100_001])
        // And you can't create a new one with a built-in name.
        XCTAssertNotNil(store.addCustomExercise(name: "Pec Deck", muscle: .chest, equip: .machine, compound: false))
    }

    /// Every built-in name translates to a unique phrase, so the app can map it back to English.
    func testExerciseNamesRoundTrip() {
        for lang in ["fr", "es"] {
            I18n.setLanguage(lang)
            for e in library { XCTAssertEqual(I18n.english(tr(e.name)), e.name, "\(lang): \(e.name)") }
        }
        I18n.setLanguage("en")
    }
}
