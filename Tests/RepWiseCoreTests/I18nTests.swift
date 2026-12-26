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

    /// The number box in the workout has room for about 5 letters.
    func testShortRepsFitTheNumberBox() {
        for l in I18n.supported { I18n.setLanguage(l); XCTAssertLessThanOrEqual(I18n.shortReps.count, 5) }
        I18n.setLanguage("fr"); XCTAssertEqual("rép.", I18n.shortReps)
        I18n.setLanguage("en")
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
        XCTAssertEqual("Nivel 7", tr("Level {0}", 7))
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
        XCTAssertFalse(LegalText.privacy.contains("Android") || LegalText.privacy.contains("Google Play"))
    }

    func testStoreShowsTranslatedNames() {
        I18n.setLanguage("es")
        let s = RepWiseStore(fileURL: nil)
        XCTAssertTrue(s.exercises.contains { $0.name == "Press de banca con barra" })
    }

    func testEveryStarterGetsARealAnswerInEachLanguage() {
        for lang in ["en", "fr", "es"] {
            I18n.setLanguage(lang)
            let fallback = tr("I can answer questions about your training from your own logs. Try one of these:")
            for q in CoachQA.starters + [tr("What happens after a break?")] {
                XCTAssertNotEqual(fallback, CoachQA.answer(q, exercises: library, history: [:], profile: profile, now: 0).text, "\(lang): \(q)")
            }
        }
    }

    func testPainIsCaughtInEveryLanguage() {
        for (lang, q) in [("fr", "j'ai mal à l'épaule"), ("es", "me duele la rodilla"), ("fr", "douleur au genou"), ("es", "tengo dolor")] {
            I18n.setLanguage(lang)
            XCTAssertTrue(CoachQA.answer(q, exercises: library, history: [:], profile: profile, now: 0).text.hasPrefix(tr("I can't assess pain or injuries. Stop the exercise that causes it. If pain is sharp, sudden, spreading, ")), q)
        }
    }

    func testFrenchQuestionFindsTheLift() {
        I18n.setLanguage("fr")
        let ex = library.map { e -> ExerciseInfo in var t = e; t.name = tr(e.name); return t }
        XCTAssertEqual(1, CoachQA.findExercise("pourquoi mon développé couché a baissé?", ex, [:])?.id)
    }
}
