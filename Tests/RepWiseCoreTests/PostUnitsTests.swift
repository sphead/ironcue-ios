import XCTest
@testable import RepWiseCore

final class PostUnitsTests: XCTestCase {
    override func tearDown() { Units.lbs = false }

    func testNewPostsUseThePostersUnitForEveryone() {
        Units.lbs = false   // the viewer uses kg
        XCTAssertEqual(PostUnits.best("115 lb × 10", postUnit: "lb"), "115 lb × 10")
        XCTAssertEqual(PostUnits.whole(4717, postUnit: "lb"), "10,399 lb")
        Units.lbs = true    // the viewer uses lb
        XCTAssertEqual(PostUnits.best("52.5 kg × 10", postUnit: "kg"), "52.5 kg × 10")
        XCTAssertEqual(PostUnits.whole(1000, postUnit: "kg"), "1,000 kg")
    }

    func testOlderPostsFollowTheViewer() {
        Units.lbs = true
        XCTAssertEqual(PostUnits.best("52.2 kg × 10", postUnit: nil), "115.1 lb × 10")
        XCTAssertEqual(PostUnits.best("12 reps", postUnit: nil), "12 reps")
        XCTAssertEqual(PostUnits.best("45 s", postUnit: nil), "45 s")
        XCTAssertEqual(PostUnits.whole(1000, postUnit: nil), "2,205 lb")
        Units.lbs = false
        XCTAssertEqual(PostUnits.best("52.2 kg × 10", postUnit: nil), "52.2 kg × 10")
        // A strange unit from the server is ignored (viewer's unit).
        XCTAssertEqual(PostUnits.whole(1000, postUnit: "stone"), "1,000 kg")
    }

    func testBestTextAndRestoreReadsBothUnits() {
        XCTAssertEqual(PostUnits.bestText(kg: 52.163, reps: 10, lbs: true), "115 lb × 10")
        XCTAssertEqual(PostUnits.bestText(kg: 60, reps: 8, lbs: false), "60 kg × 8")
        let b = PostRestore.parseBest("115 lb × 10")!
        XCTAssertEqual(b.kg, 115 * Units.kgPerLb, accuracy: 0.001); XCTAssertEqual(b.reps, 10)
        XCTAssertNil(PostRestore.parseBest("5000 lb × 10"))
        XCTAssertNil(PostRestore.parseBest("nan lb × 10"))
    }
}
