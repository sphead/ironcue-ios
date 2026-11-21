import XCTest
@testable import RepWiseCore

final class I18nTests: EngineTestCase {
    override func tearDown() { I18n.setLanguage("en"); super.tearDown() }

    let profile = CoachProfile(goal: .hypertrophy, experience: .beginner, daysPerWeek: 3, equipment: .fullGym)
    let library = [
        ExerciseInfo(id: 1, name: "Barbell Bench Press", muscle: .chest, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .horizontalPush),
        ExerciseInfo(id: 2, name: "Back Squat", muscle: .quads, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .squat),
        ExerciseInfo(id: 3, name: "Barbell Row", muscle: .back, equipType: .barbell, isCompound: true, incrementKg: 2.5, pattern: .horizontalPull),
    ]

    func testLanguageFallsBackToEnglish() {
        I18n.setLanguage("de-DE"); XCTAssertEqual("en", I18n.lang)
        I18n.setLanguage("fr-CA"); XCTAssertEqual("fr", I18n.lang)
        I18n.setLanguage("es-MX"); XCTAssertEqual("es", I18n.lang)
    }

    func testFrenchPlanNotesAndLabels() {
        I18n.setLanguage("fr")
        let plan = ProgressionEngine.generate(profile: profile, exercises: library, history: [:], now: 0)
        XCTAssertTrue(plan.notes[0].hasPrefix("Première séance"), plan.notes[0])
        XCTAssertEqual("Corps complet", plan.day.label)
        XCTAssertEqual("Pectoraux", Muscle.chest.label)
        XCTAssertEqual("Prendre du muscle", Goal.hypertrophy.label)
    }

    func testDecimalCommaAndGrouping() {
        I18n.setLanguage("fr")
        XCTAssertEqual("62,5 kg", Units.w(62.5))
        XCTAssertEqual("12\u{202F}340 kg", Units.whole(12340))
        I18n.setLanguage("es")
        XCTAssertEqual("12.340 kg", Units.whole(12340))
        XCTAssertEqual("Hoy evito: rodilla", tr("Avoiding my {0} today", "rodilla"))
    }

    func testExerciseNamesAndHowTosTranslate() {
        I18n.setLanguage("fr")
        let fr = tr("Barbell Bench Press")
        XCTAssertEqual("Développé couché à la barre", fr)
        XCTAssertEqual("Barbell Bench Press", I18n.english(fr))
        XCTAssertTrue(ExerciseHowTo.forName(fr)!.setup.contains("barre"))
    }

    func testCoachAnswersInFrench() {
        I18n.setLanguage("fr")
        XCTAssertTrue(CoachQA.answer("my shoulder hurts", exercises: library, history: [:], profile: profile, now: 0).text.contains("professionnel de la santé"))
        XCTAssertTrue(CoachQA.starters[0].hasPrefix("Pourquoi"))
        XCTAssertTrue(LegalText.terms.hasPrefix("Conditions d'utilisation"))
        XCTAssertTrue(LegalText.privacy.contains("Apple"))
        XCTAssertFalse(LegalText.privacy.contains("Google"))
    }

    func testStoreShowsTranslatedNames() {
        I18n.setLanguage("es")
        let s = RepWiseStore(fileURL: nil)
        XCTAssertTrue(s.exercises.contains { $0.name == "Press de banca con barra" })
    }
}
