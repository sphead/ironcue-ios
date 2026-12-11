import XCTest
@testable import RepWiseCore

final class RadarTests: XCTestCase {
    private func set(_ ex: Int64, _ at: Int64) -> LoggedSet { LoggedSet(exerciseId: ex, workoutId: 1, weightKg: 50, reps: 8, rir: 2, startedAt: at) }

    func testCountsScaleTargets() {
        let m: [Int64: Muscle] = [1: .chest, 2: .quads, 3: .biceps]
        let sets = Array(repeating: set(1, 10), count: 6) + Array(repeating: set(2, 20), count: 4) + [set(3, 30), set(3, 500)]
        let c = Radar.counts(sets, muscleOf: m, from: 0, to: 100)
        XCTAssertEqual(c[.chest], 6); XCTAssertEqual(c[.legs], 4); XCTAssertEqual(c[.arms], 1)
        let s = Radar.scaled([c, Radar.target(daysPerWeek: 4)])
        XCTAssertEqual(s[0][0], 0.6, accuracy: 0.001); XCTAssertEqual(s[1][4], 1, accuracy: 0.001)
        XCTAssertEqual(Radar.target(daysPerWeek: 4)[.legs], 14)
        XCTAssertLessThan(Radar.target(daysPerWeek: 2)[.legs]!, 14)
    }

    func testProgramExerciseCompare() {
        let p = Radar.program("arms_shoulders")
        XCTAssertEqual(p[2], 1, accuracy: 0.001); XCTAssertLessThan(p[4], 0.5)
        let e = Radar.exercise(muscle: .chest, pattern: .horizontalPush)
        XCTAssertEqual(e[0], 1); XCTAssertEqual(e[2], 0.5)
        for prog in ProgramCatalog.all { XCTAssertEqual(Radar.program(prog.id).count, 6) }
        XCTAssertEqual(Radar.compareLine([.legs: 4], [.legs: 4]), "Same shape as last week.")
        XCTAssertTrue(Radar.compareLine([.legs: 10], [.legs: 6]).contains("4"))
    }
}
