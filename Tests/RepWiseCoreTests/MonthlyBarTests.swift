import XCTest
@testable import RepWiseCore

final class MonthlyBarTests: XCTestCase {
    func testHeaviestPerMonth() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        func at(_ m: Int, _ d: Int) -> Int64 { Int64(cal.date(from: DateComponents(year: 2026, month: m, day: d))!.timeIntervalSince1970 * 1000) }
        let r = MonthlyBar.of([(at(8, 1), 30), (at(9, 2), 40), (at(9, 9), 45), (at(11, 3), 50), (at(12, 1), 0), (at(12, 2), 60)], calendar: cal)
        XCTAssertEqual(r.map(\.kg), [45, 50, 60])
        XCTAssertEqual(r.map(\.month), [9, 11, 12])
        XCTAssertEqual(MonthlyBar.gain(r)!, 15, accuracy: 1e-9)
        XCTAssertNil(MonthlyBar.gain(Array(r.prefix(1))))
        XCTAssertNil(MonthlyBar.gain(r.reversed()))
    }
}
