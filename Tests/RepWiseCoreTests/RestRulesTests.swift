import XCTest
@testable import RepWiseCore

final class RestRulesTests: XCTestCase {
    private func sl(_ o: Int, _ i: Int, _ g: Int? = nil, drop: Bool = false, done: Bool = false) -> RestRules.Slot {
        RestRules.Slot(order: o, index: i, group: g, drop: drop, completed: done)
    }

    func testRestByExercise() {
        XCTAssertEqual(RestRules.seconds(name: "Back Squat", compound: true, pattern: .squat, repsOnly: false, targetReps: 8), 180)
        XCTAssertEqual(RestRules.seconds(name: "Back Squat", compound: true, pattern: .squat, repsOnly: false, targetReps: 3), 210)
        XCTAssertEqual(RestRules.seconds(name: "Leg Press", compound: true, pattern: .squat, repsOnly: false, targetReps: 10), 120)
        XCTAssertEqual(RestRules.seconds(name: "Dumbbell Curl", compound: false, pattern: .curl, repsOnly: false, targetReps: 10), 75)
        XCTAssertEqual(RestRules.seconds(name: "Dumbbell Curl", compound: false, pattern: .curl, repsOnly: false, targetReps: 15), 60)
        XCTAssertEqual(RestRules.seconds(name: "Dead Bug", compound: false, pattern: .coreStability, repsOnly: true, targetReps: 10), 50)
        XCTAssertEqual(RestRules.seconds(name: "Back Squat", compound: true, pattern: .squat, repsOnly: false, targetReps: 5, override: 95), 95)
        XCTAssertEqual(RestRules.seconds(name: "Back Squat", compound: true, pattern: .squat, repsOnly: false, targetReps: 5, override: 9999), 600)
    }

    func testSupersetAndDrops() {
        var s = [sl(0, 0, 1, done: true), sl(0, 1, 1), sl(1, 0, 1), sl(1, 1, 1)]
        XCTAssertEqual(RestRules.restAfter(s[0], s, base: 60), 0)
        s[2].completed = true
        XCTAssertEqual(RestRules.restAfter(s[2], s, base: 60), 60)
        let lone = [sl(0, 0, 3, done: true), sl(0, 1, 3)]
        XCTAssertEqual(RestRules.restAfter(lone[0], lone, base: 60), 60)
        var d = [sl(0, 0, done: true), sl(0, 1, drop: true), sl(0, 2)]
        XCTAssertEqual(RestRules.restAfter(d[0], d, base: 75), 0)
        d[1].completed = true
        XCTAssertEqual(RestRules.restAfter(d[1], d, base: 75), 75)
    }

    func testDropWeightAndLabels() {
        XCTAssertEqual(RestRules.dropWeight(50), 40, accuracy: 0.001)
        XCTAssertEqual(RestRules.dropWeight(22.5), 17.5, accuracy: 0.001)
        XCTAssertEqual(RestRules.dropWeight(0), 0)
        XCTAssertFalse(RestRules.dropAllowed(name: "Back Squat", compound: true, machineOrCable: false))
        XCTAssertTrue(RestRules.dropAllowed(name: "Leg Press", compound: true, machineOrCable: true))
        let l = RestRules.labels([(0, nil), (1, 5), (2, 5), (3, 11), (4, 9), (5, 9)])
        XCTAssertEqual(l, [1: "A1", 2: "A2", 4: "B1", 5: "B2"])
    }
}
