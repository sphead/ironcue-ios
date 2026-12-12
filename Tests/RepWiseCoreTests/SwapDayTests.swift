import XCTest
@testable import RepWiseCore

final class SwapDayTests: XCTestCase {
    private var program: TrainingProgram { ProgramCatalog.all.first { p in p.dayOptions.contains { Set(p.rotation($0)).count >= 3 } }! }
    private var perWeek: Int { program.dayOptions.first { Set(program.rotation($0)).count >= 3 }! }
    private func active(_ done: Int) -> ActiveProgram { var a = ProgramCatalog.start(program, daysPerWeek: perWeek, now: 0); a.completed = done; return a }
    private func title(_ a: ActiveProgram) -> String { ProgramCatalog.progress(program, a).day.englishTitle }

    func testSwapDoesLaterDayTodayAndMovesTodayLater() {
        let a = active(0)
        let days = ProgramCatalog.weekDays(program, a)
        XCTAssertEqual(days[0].state, .today)
        let target = days.first { $0.position > 0 && $0.day.englishTitle != days[0].day.englishTitle }!
        let s = ProgramCatalog.swapToday(program, a, position: target.position)!
        XCTAssertEqual(title(s), target.day.englishTitle)
        let after = ProgramCatalog.weekDays(program, s)
        XCTAssertEqual(after[target.position].day.englishTitle, days[0].day.englishTitle)
        XCTAssertEqual(after.map(\.day.englishTitle).sorted(), days.map(\.day.englishTitle).sorted())
    }
    func testSwapBackUndoes() {
        let a = active(0)
        let back = ProgramCatalog.swapToday(program, ProgramCatalog.swapToday(program, a, position: 1)!, position: 1)!
        XCTAssertEqual(ProgramCatalog.weekDays(program, back).map(\.day.englishTitle), ProgramCatalog.weekDays(program, a).map(\.day.englishTitle))
    }
    func testOnlyLaterDaysThisWeek() {
        let a = active(1)
        XCTAssertNil(ProgramCatalog.swapToday(program, a, position: 0))
        XCTAssertNil(ProgramCatalog.swapToday(program, a, position: 1))
        XCTAssertNil(ProgramCatalog.swapToday(program, a, position: perWeek))
        XCTAssertNil(ProgramCatalog.swapToday(program, a, position: -3))
        XCTAssertEqual(ProgramCatalog.weekDays(program, a)[0].state, .done)
    }
    func testSwapOnlyForItsWeek() {
        var s = ProgramCatalog.swapToday(program, active(0), position: 1)!
        s.completed = perWeek
        XCTAssertEqual(title(s), title(active(perWeek)))
    }
    func testBrokenSavedOrderIgnored() {
        var a = active(0); a.swapWeek = 0; a.swapOrder = [0, 0, 5]
        XCTAssertEqual(title(a), title(active(0)))
    }
    func testSuggestsFresherDay() {
        let recent = ["chest": 14, "back": 2, "legs": 0]
        let s = ProgramCatalog.suggestSwap(today: ["chest", "shoulders"], later: [(1, ["back"]), (2, ["legs"])], recent: recent)
        XCTAssertEqual(s?.position, 2); XCTAssertEqual(s?.group, "chest"); XCTAssertEqual(s?.sets, 14)
        XCTAssertNil(ProgramCatalog.suggestSwap(today: ["chest"], later: [(1, ["back"])], recent: ["chest": 6]))
        XCTAssertNil(ProgramCatalog.suggestSwap(today: ["chest"], later: [(1, ["chest"])], recent: recent))
    }
}
