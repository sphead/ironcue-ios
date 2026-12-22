import XCTest
@testable import RepWiseCore

final class CurrentExerciseTests: XCTestCase {
    func testStaysOnYourChoiceThenMovesForward() {
        XCTAssertEqual(CurrentExercise.pick(open: [0, 1, 2, 2], on: nil), 0)
        XCTAssertEqual(CurrentExercise.pick(open: [0, 1, 2, 3], on: 2), 2)
        XCTAssertEqual(CurrentExercise.pick(open: [0, 1, 3], on: 2), 3)
        XCTAssertEqual(CurrentExercise.pick(open: [1, 0], on: 3), 0)
        XCTAssertNil(CurrentExercise.pick(open: [], on: 1))
    }
}
