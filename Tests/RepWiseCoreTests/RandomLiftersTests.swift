import XCTest
@testable import RepWiseCore

/// Thousands of made-up lifters, some with impossible logs: rules that must hold for every plan. Same as Android's RandomLiftersTest.
final class RandomLiftersTests: EngineTestCase {
    struct Dice: RandomNumberGenerator {
        var s: UInt64
        mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s }
        mutating func to(_ n: Int) -> Int { Int.random(in: 0..<n, using: &self) }
        mutating func of<T>(_ l: [T]) -> T { l[to(l.count)] }
    }
    let day: Int64 = 86_400_000, now: Int64 = 1_800_000_000_000
    lazy var library: [ExerciseInfo] = ExerciseCatalogMore.all.enumerated().map { i, m in
        ExerciseInfo(id: Int64(i + 1), name: m.name, muscle: m.muscle, equipType: m.equipType, isCompound: m.compound, incrementKg: m.incrementKg,
                     pattern: m.entry.pattern, loadFactor: m.entry.loadFactor, stress: m.entry.stress, gear: m.gear,
                     timed: i % 17 == 0, extra: i % 3 == 0, repsOnly: i % 23 == 0)
    }

    func history(_ r: inout Dice, wild: Bool, gap: Int64 = 0) -> [Int64: [ExerciseSession]] {
        var t = now - Int64(r.to(r.to(2) == 0 ? 3 : 120)) * day - gap * day
        var out: [Int64: [ExerciseSession]] = [:]
        for _ in 0..<r.to(14) {
            for _ in 0...r.to(6) {
                let id = library[r.to(library.count)].id
                let base = wild && r.to(5) == 0 ? r.of([0.0, 0.5, 999, 1000]) : 5 + Double(r.to(60)) * 2.5
                let sets = (0..<(wild ? r.to(5) : 1 + r.to(4))).map { _ in
                    SetLog(base * r.of([1.0, 1.0, 0.9, 0.5]), wild && r.to(6) == 0 ? r.of([0, 1, 100, 300]) : 1 + r.to(20), r.to(3) == 0 ? nil : r.to(6))
                }
                out[id, default: []].append(ExerciseSession(exerciseId: id, timestamp: t, sets: sets))
            }
            t -= Int64(1 + r.to(r.to(6) == 0 ? 60 : 5)) * day
        }
        return out
    }

    func testEveryPlanIsSafe() {
        var r = Dice(s: 2512)
        for n in 0..<3_000 {
            Units.lbs = n % 2 == 1
            let profile = CoachProfile(goal: r.of(Goal.allCases), experience: r.of(Experience.allCases), daysPerWeek: 1 + r.to(7), equipment: r.of(Equipment.allCases))
            let h = history(&r, wild: n % 3 == 0)
            var swaps: [Int64: Int64] = [:]
            if r.to(3) == 0 { for _ in 0..<3 { swaps[r.of(library).id] = r.of(library).id } }
            let avoid: Set<Joint> = r.to(3) == 0 ? [r.of(Joint.allCases)] : []
            let block: BlockStatus? = r.to(2) == 0 ? nil : BlockStatus(week: 1 + r.to(6), weeks: 6, phase: r.of([.build, .lighter, .test]))
            let o = SessionOptions(minutes: r.to(2) == 0 ? nil : r.of([10, 20, 45, 90]), feelingOff: r.to(4) == 0, avoid: avoid, swaps: swaps, block: block)
            let plan = ProgressionEngine.generate(profile: profile, exercises: library, history: h, options: o, now: now)
            XCTAssertEqual(plan.items.count, Set(plan.items.map(\.exercise.id)).count, "lifter \(n): the same exercise twice")
            for p in plan.items {
                let ex = p.exercise, step = ProgressionEngine.stepOf(ex)
                let at = "lifter \(n) \(ex.name) \(p.sets) \(h[ex.id] ?? []) \(p.reason)"
                XCTAssertTrue(profile.equipment.allows(ex.equipType) && profile.equipment.allowsGear(ex.gear), at)
                XCTAssertTrue(ex.stress.isDisjoint(with: avoid), at)
                XCTAssertTrue((1...8).contains(p.sets.count), at)
                let past = (h[ex.id] ?? []).filter { !$0.sets.isEmpty }.sorted { $0.timestamp > $1.timestamp }
                let top = past.first?.sets.map(\.weightKg).max() ?? 0
                for s in p.sets {
                    XCTAssertTrue(s.reps >= 1 && s.reps <= (ex.timed ? 90 : max(25, (past.first?.sets.map(\.reps).max() ?? 0) + 1)), at)
                    guard let w = s.weightKg else { continue }
                    XCTAssertTrue(w.isFinite && w >= 0, at)
                    if top > 0, !ex.timed {
                        let best = past.prefix(3).flatMap(\.sets).map(\.weightKg).max() ?? 0
                        let limit = block?.phase == .test && s.reps == 3 ? max(best * 1.2, best + step) : top + ProgressionEngine.maxJump(top, step)
                        XCTAssertLessThanOrEqual(w, limit + step / 2 + 1e-6, at)
                    }
                }
            }
        }
    }

    func testNextSetSuggestionStaysNearWhatWasLifted() {
        var r = Dice(s: 5)
        for _ in 0..<20_000 {
            let step = r.of([1.0, 2.0, 2.5, 5 * 0.45359237]), lifted = Double(r.to(120)) * step, finding = r.to(2) == 0
            guard let w = InSession.nextWeight(loggedKg: lifted, loggedReps: r.to(40) - 1, loggedRir: r.to(2) == 0 ? nil : r.to(12), targetReps: r.to(25), targetRir: r.to(5),
                                               plannedKg: Double(r.to(120)) * step, step: step, finding: finding) else { continue }
            XCTAssertTrue(w.isFinite && w >= 0 && w <= lifted * (finding ? 1.3 : 1.1) + 0.01, "\(lifted) -> \(w)")
        }
    }

    func testJunkFilesNeverCrashTheImport() {
        var r = Dice(s: 31)
        let good = "title,start_time,end_time,exercise_title,set_index,weight_kg,reps,rpe\nPush,\"1 Dec 2026, 10:00\",\"1 Dec 2026, 11:00\",Bench Press (Barbell),0,80,8,8\n"
        let bits = [",", "\"", "\n", "\r", "\u{0}", "=1+1", "-1", "1e999", "NaN", "Infinity", "99999999999999999999", "\u{202E}", "😀", "2026-13-45 99:99", "'; DROP TABLE", "\t", ";", ""]
        for _ in 0..<3_000 {
            var b = Array(r.to(4) == 0 ? "" : good)
            for _ in 0..<r.to(30) {
                let at = b.isEmpty ? 0 : r.to(b.count)
                if b.isEmpty || r.to(2) == 0 { b.insert(contentsOf: r.of(bits), at: at) } else { b.remove(at: at) }
            }
            if r.to(2) == 0 {
                // A well-formed file with one or two impossible values in it.
                var cells = ["Push", "\"1 Dec 2026, 10:00\"", "\"1 Dec 2026, 11:00\"", "Bench Press (Barbell)", "0", "80", "8", "8", "1h 5m"]
                for _ in 0...r.to(2) { cells[r.to(cells.count)] = r.of(["1e999", "-1e999", "NaN", "-5", "1e18", "9223372036854775807", "99999999999999999999h", "9223372036854775807m", "2147483648", "0x10", "", "٣", "1/1/0001 00:00"]) }
                b = Array("title,start_time,end_time,exercise_title,set_index,weight_kg,reps,rpe,duration\n" + cells.joined(separator: ",") + "\n")
            }
            guard let p = try? CsvImport.parse(String(b)) else { continue }
            for w in p.workouts { for s in w.sets { XCTAssertTrue(s.weight.isFinite && s.weight >= 0 && s.reps >= 0, String(b)) } }
        }
    }
}
