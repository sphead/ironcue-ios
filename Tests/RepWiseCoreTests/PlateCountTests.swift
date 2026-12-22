import XCTest
@testable import RepWiseCore

final class PlateCountTests: XCTestCase {
    func testPlates() {
        XCTAssertEqual((0...4).map { PlateCount.on(done: $0, target: 4) }, [0, 1, 2, 3, 4])
        XCTAssertEqual((0...3).map { PlateCount.on(done: $0, target: 3) }, [0, 2, 3, 4])
        XCTAssertEqual((0...7).map { PlateCount.on(done: $0, target: 6) }, [0, 1, 2, 2, 3, 3, 4, 4])
        XCTAssertEqual(PlateCount.on(done: 1, target: 1), 4); XCTAssertEqual(PlateCount.on(done: 2, target: 0), 4)
    }
}
