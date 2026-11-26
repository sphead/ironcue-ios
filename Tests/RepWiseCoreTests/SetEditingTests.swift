import XCTest
@testable import RepWiseCore

/// Checklist editing: moving a set to the right exercise, deleting with undo.
final class SetEditingTests: XCTestCase {
    private func storeWithTwoExercises() -> (RepWiseStore, Int64, Int64) {
        let store = RepWiseStore(fileURL: nil, clock: { 1_795_000_000_000 })
        store.saveProfile(Profile())
        let w = store.startEmpty()
        let a = store.exercises[0].id, b = store.exercises[1].id
        store.addExercise(a)
        store.addExercise(b)
        return (store, w, b)
    }

    func testMoveKeepsWhatYouLogged() {
        let (store, w, b) = storeWithTwoExercises()
        var s = store.activeWorkout!.sets.first { $0.order == 0 }!
        s.weightKg = 52.5; s.reps = 9; s.rir = 1; s.completed = true
        store.updateSet(s)
        store.moveSet(workoutId: w, setId: s.id, toOrder: 1)
        let moved = store.activeWorkout!.sets.first { $0.id == s.id }!
        XCTAssertEqual(moved.exerciseId, b)
        XCTAssertEqual(moved.order, 1)
        XCTAssertEqual(moved.weightKg, 52.5)
        XCTAssertEqual(moved.reps, 9)
        XCTAssertTrue(moved.completed)
        let target = store.activeWorkout!.sets.filter { $0.order == 1 }
        XCTAssertEqual(moved.index, target.map(\.index).max())     // last set of that exercise
    }

    func testMoveToANewExerciseAddsItAtTheEnd() {
        let (store, w, _) = storeWithTwoExercises()
        let s = store.activeWorkout!.sets.first!
        let c = store.exercises[2].id
        store.moveSetToNewExercise(workoutId: w, setId: s.id, exerciseId: c)
        let moved = store.activeWorkout!.sets.first { $0.id == s.id }!
        XCTAssertEqual(moved.exerciseId, c)
        XCTAssertEqual(moved.order, 2)
    }

    func testDeleteAndUndo() {
        let (store, w, _) = storeWithTwoExercises()
        let s = store.activeWorkout!.sets.first!
        let count = store.activeWorkout!.sets.count
        store.deleteActiveSet(s.id)
        XCTAssertEqual(store.activeWorkout!.sets.count, count - 1)
        store.restoreSet(workoutId: w, s)
        XCTAssertEqual(store.activeWorkout!.sets.count, count)
        store.restoreSet(workoutId: w, s)                            // no duplicates
        XCTAssertEqual(store.activeWorkout!.sets.count, count)
    }
}
