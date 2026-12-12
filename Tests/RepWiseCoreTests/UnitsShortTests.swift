import XCTest
@testable import RepWiseCore

final class UnitsShortTests: XCTestCase {
    func testShortTotals() {
        let was = Units.lbs
        defer { Units.lbs = was }
        Units.lbs = false
        XCTAssertEqual(Units.short(0), "0")
        XCTAssertEqual(Units.short(840.4), "840")
        XCTAssertEqual(Units.short(8_449), "8.4k")
        XCTAssertEqual(Units.short(8_000), "8k")
        XCTAssertEqual(Units.short(12_900), "12k")
        XCTAssertEqual(Units.short(1_250_000), "1.2M")
        Units.lbs = true
        XCTAssertEqual(Units.short(1000), "2.2k")
    }
}
