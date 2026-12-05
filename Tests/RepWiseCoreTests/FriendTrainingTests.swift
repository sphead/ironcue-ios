import XCTest
@testable import RepWiseCore

final class FriendTrainingTests: XCTestCase {
    let plan = ["Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown"]
    func m(_ type: String, _ ex: String?, user: String = "h", index: Int? = nil) -> FriendTraining.Mark {
        FriendTraining.Mark(type: type, userId: user, exercise: ex, index: index)
    }

    func testHostIndex() {
        XCTAssertEqual(0, FriendTraining.hostIndex(plan: plan, marks: [], hostId: "h"))
        XCTAssertEqual(1, FriendTraining.hostIndex(plan: plan, marks: [m("set", "Bench Press"), m("set", "barbell row")], hostId: "h"))
        XCTAssertEqual(2, FriendTraining.hostIndex(plan: plan, marks: [m("set", "Barbell Row"), m("exercise", "Overhead Press", index: 2)], hostId: "h"))
        XCTAssertEqual(3, FriendTraining.hostIndex(plan: plan, marks: [m("exercise", "Swapped Thing", index: 3)], hostId: "h"))
        XCTAssertEqual(1, FriendTraining.hostIndex(plan: plan, marks: [m("set", "Barbell Row"), m("set", "Lat Pulldown", user: "g")], hostId: "h"))
    }

    func testJoinOrder() {
        let (o, missed) = FriendTraining.joinOrder(plan, hostIndex: 2, fromStart: false)
        XCTAssertEqual(o, ["Overhead Press", "Lat Pulldown", "Bench Press", "Barbell Row"])
        XCTAssertEqual(missed, 2)
        XCTAssertEqual(FriendTraining.joinOrder(plan, hostIndex: 2, fromStart: true).0, plan)
        XCTAssertEqual(FriendTraining.joinOrder(plan, hostIndex: 9, fromStart: false).1, 0)
    }

    func testRecoveryAndPrompts() {
        XCTAssertEqual(FriendTraining.recoveryOverlap(today: [.chest, .triceps, .core], recent: [.triceps, .chest, .core, .quads]), [.chest, .triceps])
        XCTAssertNil(FriendTraining.prompt(m("exercise", "Barbell Row"), hostId: "h", hostName: "Priya", mine: "Barbell Row"))
        XCTAssertTrue(FriendTraining.prompt(m("exercise", "Barbell Row"), hostId: "h", hostName: "Priya", mine: "Bench Press")!.contains("Priya"))
        XCTAssertTrue(FriendTraining.prompt(m("skip", "Dips"), hostId: "h", hostName: "Priya", mine: nil)!.contains("Dips"))
        XCTAssertNil(FriendTraining.prompt(m("set", "Dips"), hostId: "h", hostName: "Priya", mine: nil))
    }
}
