import XCTest
@testable import RepWiseCore

final class RedesignTests: XCTestCase {
    private var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Toronto")!; return c }()
    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 10) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))! }
    private func ms(_ date: Date) -> Int64 { Int64(date.timeIntervalSince1970 * 1000) }

    func testWeekStripMarksTrainedDaysAndToday() {
        let strip = WeekStrip.compute(trainedAt: [ms(at(2026, 11, 30)), ms(at(2026, 12, 2)), ms(at(2026, 11, 26))], now: at(2026, 12, 3, 9), calendar: cal, locale: Locale(identifier: "en"))
        XCTAssertEqual(strip.count, 7)
        XCTAssertEqual(strip[0].date, cal.startOfDay(for: at(2026, 11, 30)))
        XCTAssertEqual(strip.map(\.state), [.done, .past, .done, .today, .future, .future, .future])
        XCTAssertEqual(strip[0].letter, "M")
        XCTAssertEqual(WeekStrip.compute(trainedAt: [ms(at(2026, 12, 3, 7))], now: at(2026, 12, 3, 9), calendar: cal)[3].state, .todayDone)
        let sunday = WeekStrip.compute(trainedAt: [], now: at(2026, 12, 6, 20), calendar: cal)
        XCTAssertEqual(sunday[0].date, cal.startOfDay(for: at(2026, 11, 30)))
        XCTAssertEqual(sunday[6].state, .today)
    }

    func testRecordHistoryMatchesDetectWorkoutByWorkout() {
        var rng = SystemRandomNumberGenerator()
        var rows: [LoggedSet] = []
        var t = ms(at(2026, 1, 1))
        for w in Int64(1)...40 {
            t += 2 * 86_400_000
            for ex in Int64(1)...5 {
                if Int.random(in: 0..<3, using: &rng) == 0 { continue }
                for _ in 0..<Int.random(in: 1...3, using: &rng) {
                    let weight = (ex == 4 || ex == 5) ? 0.0 : Double(Int.random(in: 40..<70, using: &rng))
                    rows.append(LoggedSet(exerciseId: ex, workoutId: w, weightKg: weight, reps: Int.random(in: 3..<13, using: &rng), rir: Int.random(in: 0..<4, using: &rng), startedAt: t))
                }
            }
        }
        let names = Dictionary(uniqueKeysWithValues: (Int64(1)...5).map { ($0, "E\($0)") })
        var expected: [String] = []
        for wid in Set(rows.map(\.workoutId)).sorted() {
            let sets = rows.filter { $0.workoutId == wid }
            for r in Records.detect(sets, before: rows.filter { $0.workoutId < wid }, names: names, timed: [5]) {
                expected.append("\(wid)|\(r.exerciseId)|\(r.kind)|\(String(format: "%.3f", r.value))|\(String(format: "%.3f", r.previous))")
            }
        }
        let got = RecordHistory.compute(rows, names: names, timed: [5])
        XCTAssertEqual(expected.sorted(), got.map { "\($0.workoutId)|\($0.record.exerciseId)|\($0.record.kind)|\(String(format: "%.3f", $0.record.value))|\(String(format: "%.3f", $0.record.previous))" }.sorted())
        XCTAssertTrue(zip(got, got.dropFirst()).allSatisfy { $0.at >= $1.at })
    }

    func testBodyMapCoversEveryProgramAndGoal() {
        for p in ProgramCatalog.all {
            XCTAssertEqual(BodyMap.levels(p.id).count, BodyArea.allCases.count)
            XCTAssertTrue(BodyMap.levels(p.id).values.contains { $0 > 0 }, p.id)
        }
        let inGoals = Set(BodyMap.goals.flatMap(\.programIds))
        for p in ProgramCatalog.all { XCTAssertTrue(inGoals.contains(p.id), p.id) }
        for id in inGoals { XCTAssertNotNil(ProgramCatalog.byId(id), id) }
        XCTAssertTrue(BodyMap.backFirst(BodyMap.levels("glute_focus")))
        XCTAssertFalse(BodyMap.backFirst(BodyMap.levels("arms_shoulders")))
        XCTAssertNil(BodyMap.mainText(BodyMap.levels("first_steps")))
        XCTAssertEqual(BodyMap.mainText(BodyMap.levels("glute_focus")), "Glutes, Back of legs")
    }

    func testSvgParserHandlesGluedLetters() {
        let cmds = SVGPathParser.parse("M50 4 C57 4 61 9 61 16 L53 33 Z M1,2 3-4")
        XCTAssertEqual(cmds, [
            .init(op: "M", args: [50, 4]),
            .init(op: "C", args: [57, 4, 61, 9, 61, 16]),
            .init(op: "L", args: [53, 33]),
            .init(op: "Z", args: []),
            .init(op: "M", args: [1, 2]),
            .init(op: "L", args: [3, -4]),
        ])
    }

    func testBodyOutlinesParseFully() {
        // Same strings as the app's BodyShapes: every outline must give a closed shape with many curves.
        let male = "M50 4 C57 4 61 9 61 16 C61 23 57 28 53 29 L53 33 Z"
        let c = SVGPathParser.parse(male)
        XCTAssertEqual(c.first?.op, "M")
        XCTAssertEqual(c.last?.op, "Z")
        XCTAssertEqual(c.filter { $0.op == "C" }.count, 2)
    }

    func testRealOutlinesParseEveryCommand() {
        let outlines = [("M50 4 C57 4 61 9 61 16 C61 23 57 28 53 29 L53 33 C60 34 69 35 73 39 C77 43 78 50 79 58 L82 84 C83 92 84 100 84 106 C84 110 81 111 80 107 L76 88 C75 82 73 70 72 62 L71 74 C70 84 70 92 71 100 C73 112 72 126 70 140 L68 170 C67 184 67 196 68 206 C68 211 62 212 61 207 L58 172 C57 162 54 140 51 120 L50 118 L49 120 C46 140 43 162 42 172 L39 207 C38 212 32 211 32 206 C33 196 33 184 32 170 L30 140 C28 126 27 112 29 100 C30 92 30 84 29 74 L28 62 C27 70 25 82 24 88 L20 107 C19 111 16 110 16 106 C16 100 17 92 18 84 L21 58 C22 50 23 43 27 39 C31 35 40 34 47 33 L47 29 C43 28 39 23 39 16 C39 9 43 4 50 4 Z", 40), ("M50 5 C56.5 5 60.5 9.5 60.5 16 C60.5 22.5 56.5 27.5 52.5 28.5 L52.5 33 C58 34 65 35 68 39 C72 43 73 50 74 58 L77 84 C78 92 79 100 79 106 C79 110 76 111 75 107 L71 88 C70 82 68 70 67 62 C66.5 69 65 75 64.5 80 C66.5 89 72 97 72 108 C72 122 70 132 69 140 L67 170 C66 184 66 196 67 206 C67 211 61 212 60 207 L57 172 C56 162 54 140 51 122 L50 120 L49 122 C46 140 44 162 43 172 L40 207 C39 212 33 211 33 206 C34 196 34 184 33 170 L31 140 C30 132 28 122 28 108 C28 97 33.5 89 35.5 80 C35 75 33.5 69 33 62 C32 70 30 82 29 88 L25 107 C24 111 21 110 21 106 C21 100 22 92 23 84 L26 58 C27 50 28 43 32 39 C35 35 42 34 47.5 33 L47.5 28.5 C43.5 27.5 39.5 22.5 39.5 16 C39.5 9.5 43.5 5 50 5 Z", 40), ("M38.5 17 C37 7 43 2.5 50 2.5 C57.5 2.5 63 7 61.5 17 C61 13 58 9 50 9 C43 9 39.5 12.5 38.5 17 Z M59 10 C66 13 67 24 63.5 33 C62.5 27 61 21 59.5 17 Z", 10)]
        for (d, letters) in outlines {
            let cmds = SVGPathParser.parse(d)
            XCTAssertEqual(cmds.count, letters, d.prefix(12) + "")
            XCTAssertTrue(cmds.allSatisfy { $0.args.count == ($0.op == "C" ? 6 : $0.op == "Z" ? 0 : 2) })
        }
    }

    func testEveryProgramHasBodyPictures() {
        var used = Set<String>()
        for p in ProgramCatalog.all {
            let v = BodyPictures.of(p.id)
            XCTAssertTrue(BodyPictures.all.contains(v.front), p.id)
            XCTAssertTrue(BodyPictures.all.contains(v.back), p.id)
            XCTAssertFalse(v.front.hasSuffix("_back") || v.front == "body_allback", p.id)
            XCTAssertTrue(v.back.hasSuffix("_back") || v.back == "body_allback", p.id)
            used.insert(v.front); used.insert(v.back)
        }
        XCTAssertEqual(Set(BodyPictures.all), used)
        XCTAssertEqual(BodyPictures.all.count, Set(BodyPictures.all).count)
        XCTAssertEqual(BodyPictures.of("glute_focus").side(back: true), "body_glute_back")
        XCTAssertEqual(BodyPictures.of("upper_lower_12").front, "body_ppl_front")
    }

    func testEveryProgramShowsOnceOnTheProgramsScreen() {
        let now: Int64 = 1_797_000_000_000 // Dec 2026
        let shown = ProgramShelf.sections(.all, now: now).flatMap { $0.programs.map(\.id) }
        XCTAssertEqual(shown.count, Set(shown).count)
        XCTAssertEqual(Set(shown), Set(ProgramCatalog.all.map(\.id)))
        XCTAssertEqual(ProgramShelf.total, ProgramCatalog.all.count)
        XCTAssertTrue(ProgramShelf.sections(.free, now: now).allSatisfy { $0.programs.allSatisfy(\.free) })
        XCTAssertTrue(ProgramShelf.sections(.home, now: now).flatMap(\.programs).allSatisfy { $0.needs != .fullGym })
        XCTAssertEqual(ProgramShelf.sections(.new, now: now).reduce(0) { $0 + $1.programs.count }, 10)
        XCTAssertTrue(ProgramShelf.sections(.new, now: 1_803_900_000_000).isEmpty)
        XCTAssertTrue(ProgramShelf.newIds.allSatisfy { ProgramCatalog.byId($0) != nil })
        XCTAssertEqual(BodyPictures.of("runner_strength").back, "body_runner_back")
        XCTAssertEqual(BodyPictures.of("five_day_split").front, "body_ppl_front")
        for p in ProgramCatalog.all {
            XCTAssertTrue(BodyPictures.all.contains(BodyPictures.of(p.id).front))
            XCTAssertTrue(BodyPictures.all.contains(BodyPictures.of(p.id).back))
        }
    }
}
