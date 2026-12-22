import XCTest
@testable import RepWiseCore

/// Same checks as Android AchievementsTest.
final class AchievementsTests: XCTestCase {
    let day: Int64 = 86_400_000
    let utc: (Int64) -> Int64 = { _ in 0 }
    // Monday 2026-11-02 12:00 UTC
    let start: Int64 = 1_793_620_800_000
    lazy var infos: [Int64: ExerciseInfo] = [
        1: ExerciseInfo(id: 1, name: "Bench press", muscle: .chest, equipType: .barbell, isCompound: true, incrementKg: 2.5),
        2: ExerciseInfo(id: 2, name: "Curl", muscle: .biceps, equipType: .dumbbell, isCompound: false, incrementKg: 1),
    ]

    func workout(_ id: Int64, _ at: Int64, _ benchKg: Double, reps: Int = 5) -> [LoggedSet] {
        (0..<3).map { _ in LoggedSet(exerciseId: 1, workoutId: id, weightKg: benchKg, reps: reps, rir: 2, startedAt: at) }
            + (0..<3).map { _ in LoggedSet(exerciseId: 2, workoutId: id, weightKg: 12, reps: 10, rir: 2, startedAt: at) }
    }

    func testFirstWorkoutAndRecords() {
        let s = workout(1, start, 60) + workout(2, start + day, 62.5)
        let t = Achievements.compute(s, infos: infos, weeklyGoal: 3, lbs: false, offsetMs: utc)
        let ids = Set(t.earned.map(\.def.id))
        XCTAssertTrue(ids.contains("workouts-1") && ids.contains("records-1") && ids.contains("plate_club-1"))
        XCTAssertEqual(t.earned.first { $0.def.id == "workouts-1" }?.earnedAt, start)
        XCTAssertEqual(t.earned.first { $0.def.id == "records-1" }?.earnedAt, start + day)
        let next = t.next.first { $0.def.kind == .workouts }!
        XCTAssertEqual(next.target, 10)
        XCTAssertEqual(next.fraction, 0.2, accuracy: 1e-9)
    }

    func testComebackLegDaysChinUpAndYear() {
        let more = infos.merging([3: ExerciseInfo(id: 3, name: "Squat", muscle: .quads, equipType: .barbell, isCompound: true, incrementKg: 2.5),
                                  4: ExerciseInfo(id: 4, name: "Chin-Up", muscle: .back, equipType: .bodyweight, isCompound: true, incrementKg: 1)]) { a, _ in a }
        func one(_ id: Int64, _ ex: Int64, _ at: Int64, reps: Int = 5) -> [LoggedSet] { [LoggedSet(exerciseId: ex, workoutId: id, weightKg: 60, reps: reps, rir: 2, startedAt: at)] }
        func ids(_ s: [LoggedSet]) -> Set<String> { Set(Achievements.compute(s, infos: more, weeklyGoal: 3, lbs: false, offsetMs: utc).earned.map(\.def.id)) }
        XCTAssertFalse(ids(one(1, 1, start) + one(2, 1, start + 13 * day)).contains("comeback-14"))
        XCTAssertTrue(ids(one(1, 1, start) + one(2, 1, start + 14 * day)).contains("comeback-14"))
        XCTAssertFalse(ids((0..<9).flatMap { one($0 + 1, 3, start + $0 * day) }).contains("leg_days-10"))
        XCTAssertTrue(ids((0..<10).flatMap { one($0 + 1, 3, start + $0 * day) }).contains("leg_days-10"))
        XCTAssertFalse(ids(one(1, 4, start, reps: 0)).contains("chin_up-1"))
        XCTAssertTrue(ids(one(1, 4, start)).contains("chin_up-1"))
        XCTAssertFalse(ids(one(1, 1, start) + one(2, 1, start + 364 * day)).contains("year-365"))
        XCTAssertTrue(ids(one(1, 1, start) + one(2, 1, start + 365 * day)).contains("year-365"))
    }

    func testStreakNeedsTheWeeklyGoalEveryWeek() {
        let s = (0..<4).flatMap { w -> [LoggedSet] in
            workout(10 + Int64(w) * 2, start + Int64(w) * 7 * day, 60) + workout(11 + Int64(w) * 2, start + Int64(w) * 7 * day + 2 * day, 60)
        }
        let ids = Set(Achievements.compute(s, infos: infos, weeklyGoal: 2, lbs: false, offsetMs: utc).earned.map(\.def.id))
        XCTAssertTrue(ids.contains("streak-2") && ids.contains("streak-4"))
        XCTAssertFalse(ids.contains("streak-8"))
        XCTAssertTrue(Achievements.compute(s, infos: infos, weeklyGoal: 3, lbs: false, offsetMs: utc).earned.allSatisfy { $0.def.kind != .streak })
    }

    func testNewlyEarnedIsTheDifference() {
        let a = Achievements.compute(workout(1, start, 60), infos: infos, weeklyGoal: 3, lbs: false, offsetMs: utc)
        let b = Achievements.compute(workout(1, start, 60) + workout(2, start + day, 100), infos: infos, weeklyGoal: 3, lbs: false, offsetMs: utc)
        let new = Set(Achievements.newlyEarned(before: a, after: b).map(\.def.id))
        XCTAssertTrue(new.contains("records-1") && new.contains("plate_club-2"))
        XCTAssertFalse(new.contains("workouts-1"))
    }

    func testBadgesFromFacts() {
        var f = BadgeFacts()
        for i in 0..<4 { f = f.plus(.goodSport, now: start, id: "duel-\(i)") }
        f = f.plus(.goodSport, now: start + 1, id: "duel-0")   // the same duel counts once
        XCTAssertEqual(f.count(.goodSport), 4)
        let before = Achievements.compute(workout(1, start, 60), infos: infos, weeklyGoal: 3, lbs: false, facts: f, offsetMs: utc)
        XCTAssertFalse(before.earned.contains { $0.def.kind == .goodSport })
        XCTAssertEqual(before.next.first { $0.def.kind == .goodSport }?.current, 4)
        f = f.plus(.goodSport, now: start + day, id: "duel-9").atLeast(.crewGoal, 4, now: start).atLeast(.crewGoal, 1, now: start + day)
        let after = Achievements.compute(workout(1, start, 60), infos: infos, weeklyGoal: 3, lbs: false, facts: f, offsetMs: utc)
        XCTAssertEqual(after.earned.first { $0.def.kind == .goodSport }?.earnedAt, start + day)
        XCTAssertEqual(f.count(.crewGoal), 4)
        XCTAssertEqual(BadgeFacts.decode(f.encode()), f)
        XCTAssertEqual(BadgeFacts.decode("streak=9@1;good_sport=-1@0;x|<b>:1"), BadgeFacts())
        XCTAssertEqual(BadgeFacts.decode(nil), BadgeFacts())
    }

    func testBalancedNeedsEveryGroupFor30Days() {
        var all: [Int64: ExerciseInfo] = [:]
        for (i, m) in [Muscle.chest, .back, .shoulders, .biceps, .quads, .core].enumerated() {
            all[Int64(10 + i)] = ExerciseInfo(id: Int64(10 + i), name: "E\(i)", muscle: m, equipType: .machine, isCompound: true, incrementKg: 2.5)
        }
        func sets(_ ids: [Int64], _ workouts: Int64 = 12) -> [LoggedSet] {
            var out: [LoggedSet] = []
            for w in 0..<workouts { for e in ids { for _ in 0..<6 { out.append(LoggedSet(exerciseId: e, workoutId: w + 1, weightKg: 20, reps: 8, rir: 2, startedAt: start + w * 2 * day)) } } }
            return out
        }
        func has(_ s: [LoggedSet]) -> Bool { Achievements.compute(s, infos: all, weeklyGoal: 3, lbs: false, offsetMs: utc).earned.contains { $0.def.kind == .balanced } }
        XCTAssertTrue(has(sets(Array(all.keys))))
        XCTAssertFalse(has(sets(all.keys.filter { $0 != 14 })))   // never legs
        XCTAssertFalse(has(sets(Array(all.keys), 7)))             // only 7 workouts
    }

    func testPoundPlateClubUses45s() {
        XCTAssertEqual(Achievements.plateClubKg(1, lbs: true) * Units.lbPerKg, 135, accuracy: 1e-6)
        XCTAssertEqual(Achievements.plateClubKg(2, lbs: true) * Units.lbPerKg, 225, accuracy: 1e-6)
    }

    func testBestLiftsPickTheBestEstimatedMax() {
        let s = [LoggedSet(exerciseId: 1, workoutId: 1, weightKg: 100, reps: 1, rir: 0, startedAt: start),
                 LoggedSet(exerciseId: 1, workoutId: 2, weightKg: 90, reps: 8, rir: 0, startedAt: start + day),
                 LoggedSet(exerciseId: 3, workoutId: 2, weightKg: 0, reps: 15, rir: 0, startedAt: start + day)]
        let best = BestLifts.compute(s, names: [1: "Bench press", 3: "Push-up"])
        XCTAssertEqual(best.first?.name, "Bench press")
        XCTAssertEqual(best.first?.weightKg, 90)
        XCTAssertTrue(best.last!.bodyweightOnly && best.last!.reps == 15)
    }

    func testPlatesUseYourBarAndPlates() {
        let home = PlateSetup(barKg: 15, plateKg: [10, 5, 2.5])
        let load = Plates.load(50, lbs: false, bar: home.bar(false), available: home.plates(false))
        XCTAssertEqual(load.perSide, [10, 5, 2.5])
        XCTAssertTrue(load.exact)
        XCTAssertFalse(Plates.load(52, lbs: false, bar: 20, available: [20, 10, 5]).exact)
    }
}

final class BodyLogTests: XCTestCase {
    let day: Int64 = 86_400_000

    func testFormatsInTheUsersUnits() {
        XCTAssertEqual(BodyLog.format(.weight, 80, lbs: false), "80 kg")
        XCTAssertEqual(BodyLog.format(.weight, 80, lbs: true), "176.4 lb")
        XCTAssertEqual(BodyLog.format(.waist, 81.28, lbs: true), "32 in")
        XCTAssertEqual(BodyLog.format(.bodyFat, 18.5, lbs: true), "18.5%")
        XCTAssertEqual(BodyMetric.waist.fromDisplay(32, lbs: true), 81.28, accuracy: 1e-9)
    }

    func testChangeOverThirtyDays() {
        let now: Int64 = 100 * day
        let e = [BodyEntry(id: 1, metric: .weight, value: 82, takenAt: now - 31 * day),
                 BodyEntry(id: 2, metric: .weight, value: 81, takenAt: now - 10 * day),
                 BodyEntry(id: 3, metric: .weight, value: 80, takenAt: now),
                 BodyEntry(id: 4, metric: .waist, value: 90, takenAt: now)]
        XCTAssertEqual(BodyLog.change(e, .weight, days: 30, now: now)!, -2, accuracy: 1e-9)
        XCTAssertNil(BodyLog.change(e, .waist, days: 30, now: now))
        XCTAssertEqual(BodyLog.latest(e, .weight)?.value, 80)
    }
}
