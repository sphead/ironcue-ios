import XCTest
@testable import RepWiseCore

final class BodyMapsTests: EngineTestCase {
    let H: Int64 = 3_600_000
    func set(_ ex: Int64, _ at: Int64) -> LoggedSet { LoggedSet(exerciseId: ex, workoutId: 1, weightKg: 50, reps: 8, rir: nil, startedAt: at) }
    let muscleOf: [Int64: Muscle] = [1: .chest, 2: .back, 3: .quads, 4: .hamstrings, 5: .biceps, 6: .triceps, 7: .shoulders, 8: .glutes, 9: .calves, 10: .core]

    func testWhatAnExerciseWorks() {
        let bench = ExerciseInfo(id: 1, name: "Bench", muscle: .chest, equipType: .barbell, isCompound: true, incrementKg: 2.5)
        var b = bench; b.pattern = .horizontalPush
        let w = BodyMaps.works(b)
        XCTAssertEqual(w.main, ["chest"]); XCTAssertEqual(w.helps, ["shoulders", "armsback"])
        var row = bench; row.muscle = .back; row.pattern = .horizontalPull
        let r = BodyMaps.works(row)
        XCTAssertEqual(r.main, ["back", "upperback"]); XCTAssertEqual(r.helps, ["arms", "shoulders"], "upper back is already a main group")
    }

    func testExercisesForAGroupPutYourFavouritesFirst() {
        let all = [ExerciseInfo(id: 1, name: "B Row", muscle: .back, equipType: .barbell, isCompound: true, incrementKg: 2.5),
                   ExerciseInfo(id: 2, name: "A Face Pull", muscle: .back, equipType: .cable, isCompound: false, incrementKg: 2.5),
                   ExerciseInfo(id: 3, name: "C Pulldown", muscle: .back, equipType: .cable, isCompound: true, incrementKg: 2.5),
                   ExerciseInfo(id: 4, name: "Bench", muscle: .chest, equipType: .barbell, isCompound: true, incrementKg: 2.5)]
        XCTAssertEqual(BodyMaps.exercises(for: "upperback", in: all, timesDone: [2: 5]).map(\.id), [2, 1, 3])
        XCTAssertEqual(BodyMaps.exercises(for: "upperback", in: all, timesDone: [:], limit: 2).map(\.id), [1, 3])
        XCTAssertTrue(BodyMaps.exercises(for: "nothing", in: all, timesDone: [:]).isEmpty)
    }

    func testRecoveryStates() {
        let now: Int64 = 100 * day
        // 9 chest sets 10 h ago: needs 24 + 4×6 = 48 h → resting. 3 quad sets 20 h ago: needs 24 h → almost.
        // Back 30 h ago with 3 sets → ready. Nothing else → ready.
        let sets = (0..<9).map { _ in set(1, now - 10 * H) } + (0..<3).map { _ in set(3, now - 20 * H) } + (0..<3).map { _ in set(2, now - 30 * H) }
        let r = BodyMaps.recovery(sets, muscleOf: muscleOf, now: now)
        XCTAssertEqual(r["chest"], .resting); XCTAssertEqual(r["legs"], .almost); XCTAssertEqual(r["back"], .ready); XCTAssertEqual(r["calves"], .ready)
        XCTAssertEqual(BodyMaps.hoursToReady("chest", sets, muscleOf: muscleOf, now: now), 38)
        XCTAssertEqual(BodyMaps.hoursToReady("back", sets, muscleOf: muscleOf, now: now), 0)
        XCTAssertEqual(BodyMaps.bestToday(r), ["back", "shoulders", "glutes", "legsback"])
        // Sets in the future are ignored; never more than 72 h of rest.
        let big = (0..<40).map { _ in set(1, now - 70 * H) }
        XCTAssertEqual(BodyMaps.recovery(big, muscleOf: muscleOf, now: now)["chest"], .almost)
        XCTAssertEqual(BodyMaps.recovery([set(1, now + H)], muscleOf: muscleOf, now: now)["chest"], .ready)
    }

    func testHeatAndFullBodyWeeks() {
        let per = BodyMaps.setsPerGroup([set(2, 10), set(2, 20), set(1, 30), set(1, 999)], muscleOf: muscleOf, from: 0, to: 100)
        XCTAssertEqual(per, ["back": 2, "upperback": 2, "chest": 1])
        XCTAssertEqual(BodyMaps.heat(per, target: 4), ["back": 0.5, "upperback": 0.5, "chest": 0.25])
        let utc = TimeZone(identifier: "UTC")!
        let monday = WeekGoal.weekStart(30 * day, timeZone: utc)
        let full = (1...10).map { Int64($0) }.map { set($0, monday + day) }
        XCTAssertEqual(BodyMaps.groupsHit(BodyMaps.setsPerGroup(full, muscleOf: muscleOf, from: 0, to: .max)).count, 11)
        XCTAssertEqual(BodyMaps.fullBodyWeeks(full, muscleOf: muscleOf, now: monday + 20 * day, timeZone: utc), 1)
        // Missing calves → not a full-body week.
        XCTAssertEqual(BodyMaps.fullBodyWeeks(full.filter { $0.exerciseId != 9 }, muscleOf: muscleOf, now: monday + 20 * day, timeZone: utc), 0)
        // Split across two weeks doesn't count.
        let split = full.enumerated().map { i, s in var t = s; if i < 5 { t.startedAt += 7 * day }; return t }
        XCTAssertEqual(BodyMaps.fullBodyWeeks(split, muscleOf: muscleOf, now: monday + 20 * day, timeZone: utc), 0)
        XCTAssertEqual(BodyMaps.fullBodyWeeks([], muscleOf: muscleOf, now: 0), 0)
    }

    func testBalance() {
        XCTAssertNil(BodyMaps.balance([:]).headline)
        let b = BodyMaps.balance([.chest: 14, .back: 4, .quads: 10, .hamstrings: 6, .triceps: 4])
        XCTAssertEqual(b.headline, "Back is behind"); XCTAssertEqual(b.fix, .back)
        XCTAssertEqual(b.behind, ["back", "upperback"])
        XCTAssertEqual(b.push + b.pull + b.legs, 1, accuracy: 1e-9)
        XCTAssertEqual(BodyMaps.balance([.quads: 10, .hamstrings: 2]).fix, .hamstrings)
        XCTAssertEqual(BodyMaps.balance([.chest: 6, .back: 6, .biceps: 2]).fix, .quads, "no legs at all")
        let even = BodyMaps.balance([.chest: 8, .back: 8, .quads: 8, .hamstrings: 6])
        XCTAssertNil(even.headline); XCTAssertTrue(even.behind.isEmpty)
    }

    func close(_ a: BodyMaps.RGB, _ b: BodyMaps.RGB, line: UInt = #line) {
        XCTAssertEqual(a.r, b.r, accuracy: 1e-9, line: line); XCTAssertEqual(a.g, b.g, accuracy: 1e-9, line: line); XCTAssertEqual(a.b, b.b, accuracy: 1e-9, line: line)
    }

    func testPalette() {
        let accent = BodyMaps.RGB(1, 0, 0)
        let p = BodyMaps.palette(heat: ["chest": 1], fixed: ["back": BodyMaps.ready], accent: accent, highlight: "core")
        let chest = BodyMaps.slots.firstIndex(of: "chest")!, back = BodyMaps.slots.firstIndex(of: "back")!, core = BodyMaps.slots.firstIndex(of: "core")!
        XCTAssertEqual(p.count, 4); XCTAssertEqual(p[0].count, 16); XCTAssertEqual(p[2][BodyMaps.slots.firstIndex(of: "legs")!], BodyMaps.graphite)
        close(p[0][chest], accent.times(0.92))
        XCTAssertEqual(p[0][1], BodyMaps.clay)
        close(p[0][back], BodyMaps.muscleRest.mix(BodyMaps.ready, 0.85))
        XCTAssertEqual(p[0][core], BodyMaps.muscleRest.mix(.white, 0.45))
        // Not yet revealed → resting colour.
        XCTAssertEqual(BodyMaps.palette(heat: ["chest": 1], accent: accent, shown: [])[0][chest], BodyMaps.muscleRest)
        XCTAssertEqual(BodyMaps.shade(accent, 0), BodyMaps.RGB.white.mix(accent, 0.35))
    }

    func testUpNextQueue() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("un-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let s = RepWiseStore(fileURL: url, clock: { 20 * 86_400_000 })
        s.skipSignIn(); s.acceptTerms(); s.completeHealthCheck(clearanceAdvised: false)
        s.saveProfile(Profile(goal: .strength, experience: .intermediate, daysPerWeek: 4, equipment: .fullGym, bodyweightKg: 80, useLbs: false, age: 30))
        let ids = s.exercises.prefix(8).map(\.id)
        XCTAssertTrue(s.queueNext(ids[0])); XCTAssertFalse(s.queueNext(ids[0]), "no doubles")
        XCTAssertFalse(s.queueNext(-5), "unknown exercise")
        for id in ids[1...6] { s.queueNext(id) }
        XCTAssertEqual(s.upNext.count, 6, "at most 6")
        // Survives a reload.
        let again = RepWiseStore(fileURL: url, clock: { 20 * 86_400_000 })
        XCTAssertEqual(again.upNext, s.upNext)
        again.startEmpty()
        XCTAssertEqual(Set(again.activeWorkout!.sets.map(\.exerciseId)), Set(ids.prefix(6)))
        XCTAssertTrue(again.upNext.isEmpty)
        // During a workout, + adds straight in.
        XCTAssertTrue(again.queueNext(ids[7])); XCTAssertTrue(again.upNext.isEmpty)
        XCTAssertTrue(again.activeWorkout!.sets.contains { $0.exerciseId == ids[7] })
    }

    func testFocusCard() {
        let h: Int64 = 3_600_000, now: Int64 = 100 * 86_400_000
        XCTAssertEqual(BodyMaps.focus("chest", [], muscleOf: muscleOf, now: now).recovered, 100)
        let f = BodyMaps.focus("chest", [set(1, now - 12 * h), LoggedSet(exerciseId: 1, workoutId: 1, weightKg: 80, reps: 5, rir: nil, startedAt: now - 12 * h)], muscleOf: muscleOf, now: now)
        XCTAssertEqual(f.recovered, 50); XCTAssertEqual(f.daysAgo, 0); XCTAssertEqual(f.top?.kg, 80); XCTAssertEqual(f.top?.reps, 5)
        XCTAssertEqual(BodyMaps.focus("chest", [set(1, now - 30 * h)], muscleOf: muscleOf, now: now).recovered, 100)
    }
}
