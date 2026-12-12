import XCTest
@testable import RepWiseCore

final class PostRestoreTests: XCTestCase {
    func testParseBest() {
        XCTAssertEqual(PostRestore.parseBest("49.9 kg × 10"), PostRestore.Best(kg: 49.9, reps: 10))
        XCTAssertEqual(PostRestore.parseBest("12 reps"), PostRestore.Best(kg: 0, reps: 12))
        XCTAssertEqual(PostRestore.parseBest("45 s"), PostRestore.Best(kg: 0, reps: 45))
        XCTAssertNil(PostRestore.parseBest(""))
        XCTAssertNil(PostRestore.parseBest("lots"))
        XCTAssertNil(PostRestore.parseBest("-5 kg × 10"))
        XCTAssertNil(PostRestore.parseBest("5000 kg × 10"))
    }

    func testRestoresOnlyMissingWorkoutsAndNeverDoubles() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("postrestore-\(UUID().uuidString).json")
        let store = RepWiseStore(fileURL: url, clock: { 1_797_000_000_000 })
        let day: Int64 = 86_400_000
        let a = PostRestore.PostWorkout(startedAt: 1_796_000_000_000, minutes: 48, title: "Push", exercises: [
            .init(name: "Barbell Bench Press", sets: 3, reps: 8, best: "49.9 kg × 10"),
            .init(name: "Plank", sets: 2, reps: nil, best: "45 s"),
            .init(name: "Mystery Move", sets: 2, reps: 10, best: "20 kg × 10"),
            .init(name: "Broken", sets: 2, reps: 10, best: "??"),
        ])
        let b = PostRestore.PostWorkout(startedAt: 1_796_000_000_000 + day, minutes: 36, title: "Pull", exercises: [
            .init(name: "Lat Pulldown", sets: 2, reps: 12, best: "45.4 kg × 11"),
        ])
        XCTAssertEqual(store.postsMissingFromHistory([a, b, a]).count, 2)
        XCTAssertEqual(store.restoreFromPosts([a, b]), 2)
        let w = store.data.workouts.first { $0.startedAt == a.startedAt }!
        XCTAssertEqual(w.title, "Push")
        XCTAssertEqual(w.finishedAt, a.startedAt + 48 * 60_000)
        // Bench: best set first, then the usual 8 reps at the same weight; Plank 2 timed sets; Mystery Move kept as your own exercise.
        XCTAssertEqual(w.sets.count, 3 + 2 + 2)
        let bench = w.sets.filter { $0.index < 3 && $0.order == 0 }
        XCTAssertEqual(bench.map(\.reps), [10, 8, 8])
        XCTAssertEqual(bench.map(\.weightKg), [49.9, 49.9, 49.9])
        XCTAssertTrue(w.sets.allSatisfy(\.completed))
        XCTAssertTrue(store.data.customExercises.contains { $0.name == "Mystery Move" })
        XCTAssertFalse(store.data.customExercises.contains { $0.name == "Barbell Bench Press" })
        // Again: nothing new.
        XCTAssertEqual(store.postsMissingFromHistory([a, b]).count, 0)
        XCTAssertEqual(store.restoreFromPosts([a, b]), 0)
        XCTAssertEqual(store.data.workouts.count, 2)
    }
}
