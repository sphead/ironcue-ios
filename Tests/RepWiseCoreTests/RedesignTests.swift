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
}
