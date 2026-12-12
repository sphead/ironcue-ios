import Foundation

// MARK: - Body map: which parts of the body a program works (for the program pictures)

/// Areas drawn on the body picture. Front: shoulders, chest, arms, core, legs, calves. Back: upper back, back, arms, glutes, legs.
public enum BodyArea: String, CaseIterable, Sendable {
    case shoulders, chest, arms, core, legs, calves, upperBack, back, armsBack, glutes, legsBack

    public var isBack: Bool { [.upperBack, .back, .armsBack, .glutes, .legsBack].contains(self) }

    public var label: String {
        switch self {
        case .shoulders: return tr("Shoulders")
        case .chest: return tr("Chest")
        case .arms, .armsBack: return tr("Arms")
        case .core: return tr("Core")
        case .legs: return tr("Legs")
        case .calves: return tr("Calves")
        case .upperBack: return tr("Upper back")
        case .back: return tr("Back")
        case .glutes: return tr("Glutes")
        case .legsBack: return tr("Back of legs")
        }
    }
}

/// A goal people pick on the Programs screen, and the programs that fit it (first = the suggestion).
public struct ProgramGoal: Hashable, Identifiable, Sendable {
    public let id: String
    let titleEn: String
    public let programIds: [String]
    public var title: String { tr(titleEn) }
}

public enum BodyMap {
    private static func all(_ level: Int) -> [BodyArea: Int] { Dictionary(uniqueKeysWithValues: BodyArea.allCases.map { ($0, level) }) }
    private static func with(_ base: [BodyArea: Int], _ changes: [BodyArea: Int]) -> [BodyArea: Int] { base.merging(changes) { _, n in n } }

    private static let table: [String: [BodyArea: Int]] = {
        let full = with(all(2), [.core: 1, .calves: 1])
        return [
            "first_steps": all(1),
            "strength_foundations": with(all(1), [.legs: 2, .back: 2, .chest: 2, .calves: 0]),
            "push_pull_legs": full,
            "upper_lower_12": full,
            "glute_focus": with(all(0), [.glutes: 2, .legsBack: 2, .legs: 1, .calves: 1, .core: 1]),
            "lean_strong": with(all(1), [.core: 2]),
            "dumbbells_only": all(1),
            "busy_week": with(all(1), [.core: 0]),
            "arms_shoulders": with(all(0), [.shoulders: 2, .arms: 2, .armsBack: 2, .chest: 1, .upperBack: 1]),
            "comeback": all(1),
            "no_equipment": all(1),
            "machine_start": all(1),
            "power_base": with(all(1), [.legs: 2, .back: 2, .chest: 2, .shoulders: 2, .calves: 0]),
            "full_body_plus": full,
            "five_day_split": full,
            "upper_body_builder": with(all(1), [.shoulders: 2, .arms: 2, .armsBack: 2, .chest: 2, .upperBack: 2, .back: 2]),
            "back_posture": with(all(0), [.upperBack: 2, .back: 2, .core: 2, .shoulders: 1]),
            "runner_strength": with(all(0), [.legs: 2, .glutes: 2, .legsBack: 2, .calves: 2, .core: 2]),
            "easy_joints": all(1),
            "athletic_base": full,
        ]
    }()

    /// 0 = little, 1 = also worked, 2 = main focus. A program we don't know shows the whole body, lightly.
    public static func levels(_ programId: String) -> [BodyArea: Int] { table[programId] ?? all(1) }

    public static let goals: [ProgramGoal] = [
        ProgramGoal(id: "glutes", titleEn: "Stronger glutes and legs", programIds: ["glute_focus"]),
        ProgramGoal(id: "strong", titleEn: "Feel strong all over", programIds: ["strength_foundations", "upper_lower_12", "power_base", "athletic_base", "back_posture"]),
        ProgramGoal(id: "muscle", titleEn: "Build muscle", programIds: ["push_pull_legs", "upper_lower_12", "full_body_plus", "five_day_split"]),
        ProgramGoal(id: "arms", titleEn: "Toned arms and shoulders", programIds: ["arms_shoulders", "upper_body_builder"]),
        ProgramGoal(id: "lean", titleEn: "Lose fat, keep muscle", programIds: ["lean_strong"]),
        ProgramGoal(id: "home", titleEn: "Train at home", programIds: ["dumbbells_only", "no_equipment"]),
        ProgramGoal(id: "start", titleEn: "Start, or come back", programIds: ["first_steps", "comeback", "machine_start", "easy_joints"]),
        ProgramGoal(id: "busy", titleEn: "Only 2 days a week", programIds: ["busy_week", "runner_strength"]),
    ]

    /// Show the back first when the back side holds more of the work (glutes, back of the legs).
    public static func backFirst(_ levels: [BodyArea: Int]) -> Bool {
        let back = levels.filter { $0.key.isBack && $0.key != .armsBack }.values.reduce(0, +)
        let front = levels.filter { !$0.key.isBack && $0.key != .shoulders && $0.key != .calves }.values.reduce(0, +)
        return back > front
    }

    /// "Glutes, Back of legs" (main focus), or nil when nothing stands out (whole body).
    public static func mainText(_ levels: [BodyArea: Int]) -> String? {
        let main = BodyArea.allCases.filter { levels[$0] == 2 }
        if main.isEmpty || main.count >= 8 { return nil }
        var seen = Set<String>(), out: [String] = []
        for a in main where seen.insert(a.label).inserted { out.append(a.label) }
        return out.joined(separator: ", ")
    }
}

// MARK: - Week strip: Monday to Sunday, which days you trained

public enum StripState: Sendable { case done, today, todayDone, past, future }

public struct StripDay: Hashable, Sendable {
    public let letter: String
    public let date: Date
    public let state: StripState
}

public enum WeekStrip {
    /// `trainedAt`: start times (ms) of finished workouts (any period; only this week counts).
    public static func compute(trainedAt: [Int64], now: Date, calendar: Calendar = .current, locale: Locale = Locale(identifier: I18n.lang)) -> [StripDay] {
        var cal = calendar
        cal.firstWeekday = 2   // the week starts on Monday
        let today = cal.startOfDay(for: now)
        let weekday = cal.component(.weekday, from: today)   // 1 = Sunday
        let back = (weekday + 5) % 7                          // days since Monday
        guard let monday = cal.date(byAdding: .day, value: -back, to: today) else { return [] }
        let days = Set(trainedAt.map { cal.startOfDay(for: Date(timeIntervalSince1970: Double($0) / 1000)) })
        let f = DateFormatter()
        f.locale = locale
        f.calendar = cal
        f.timeZone = cal.timeZone
        f.dateFormat = "EEEEE"
        return (0..<7).compactMap { i -> StripDay? in
            guard let d = cal.date(byAdding: .day, value: i, to: monday) else { return nil }
            let trained = days.contains(d)
            let state: StripState
            if d == today { state = trained ? .todayDone : .today }
            else if trained { state = .done }
            else { state = d < today ? .past : .future }
            return StripDay(letter: f.string(from: d).uppercased(with: locale), date: d, state: state)
        }
    }
}

// MARK: - All your records, newest first (same rules as Records.detect, in one pass)

public struct DatedRecord: Hashable, Sendable {
    public let record: PersonalRecord
    public let at: Int64
    public let workoutId: Int64
}

public enum RecordHistory {
    private struct Best { var e1rm = 0.0, heaviest = 0.0, bodyReps = -1, maxReps = 0, seen = false }

    public static func compute(_ rows: [LoggedSet], names: [Int64: String], timed: Set<Int64> = []) -> [DatedRecord] {
        var out: [DatedRecord] = []
        var best: [Int64: Best] = [:]
        let workouts = Dictionary(grouping: rows, by: \.workoutId).values
            .map { w in (at: w.map(\.startedAt).min() ?? 0, id: w[0].workoutId, sets: w) }
            .sorted { ($0.at, $0.id) < ($1.at, $1.id) }
        for w in workouts {
            var order: [Int64] = []
            for s in w.sets where !order.contains(s.exerciseId) { order.append(s.exerciseId) }
            for id in order {
                let sets = w.sets.filter { $0.exerciseId == id }
                var b = best[id] ?? Best()
                let name = names[id] ?? tr("Exercise")
                let e = sets.map { ProgressionEngine.e1rm($0.weightKg, $0.reps, $0.rir) }.max() ?? 0
                let h = sets.map(\.weightKg).max() ?? 0
                let r = sets.map(\.reps).max() ?? 0
                let bodyR = sets.filter { $0.weightKg == 0 }.map(\.reps).max()
                if b.seen {
                    if timed.contains(id) {
                        if r > b.maxReps { out.append(DatedRecord(record: PersonalRecord(exerciseId: id, name: name, kind: .longestHold, value: Double(r), previous: Double(b.maxReps)), at: w.at, workoutId: w.id)) }
                    } else if sets.contains(where: { $0.weightKg > 0 }) {
                        if b.e1rm > 0 && e > b.e1rm + 0.05 { out.append(DatedRecord(record: PersonalRecord(exerciseId: id, name: name, kind: .estimatedMax, value: e, previous: b.e1rm), at: w.at, workoutId: w.id)) }
                        if b.heaviest > 0 && h > b.heaviest + 0.01 { out.append(DatedRecord(record: PersonalRecord(exerciseId: id, name: name, kind: .heaviest, value: h, previous: b.heaviest), at: w.at, workoutId: w.id)) }
                    } else if b.bodyReps >= 0 && r > b.bodyReps {
                        out.append(DatedRecord(record: PersonalRecord(exerciseId: id, name: name, kind: .mostReps, value: Double(r), previous: Double(b.bodyReps)), at: w.at, workoutId: w.id))
                    }
                }
                b.seen = true
                b.e1rm = max(b.e1rm, e)
                b.heaviest = max(b.heaviest, h)
                b.maxReps = max(b.maxReps, r)
                if let bodyR { b.bodyReps = max(b.bodyReps, bodyR) }
                best[id] = b
            }
        }
        return out.sorted { $0.at > $1.at }
    }
}

/// Splits an SVG path string into commands with their numbers. Handles letters glued to numbers ("M50"),
/// commas, minus signs and repeated coordinates after one letter. Only M, L, C and Z are used by the app.
public enum SVGPathParser {
    public struct Command: Equatable {
        public let op: Character
        public let args: [Double]
    }

    public static func parse(_ d: String) -> [Command] {
        var tokens: [String] = []
        var cur = ""
        func flush() { if !cur.isEmpty { tokens.append(cur); cur = "" } }
        for ch in d {
            if ch.isLetter && ch != "e" && ch != "E" {
                flush(); tokens.append(String(ch))
            } else if ch == " " || ch == "," || ch == "\n" || ch == "\t" {
                flush()
            } else if ch == "-" && !cur.isEmpty && cur.last != "e" && cur.last != "E" {
                flush(); cur.append(ch)
            } else {
                cur.append(ch)
            }
        }
        flush()

        var out: [Command] = []
        var op: Character? = nil
        var nums: [Double] = []
        func arity(_ c: Character) -> Int {
            switch c { case "M", "L": return 2; case "C": return 6; default: return 0 }
        }
        func emit() {
            guard let o = op else { return }
            let n = arity(o)
            if n == 0 { out.append(Command(op: o, args: [])); nums = []; return }
            var i = 0
            var cmd = o
            while i + n <= nums.count {
                out.append(Command(op: cmd, args: Array(nums[i..<i + n])))
                i += n
                if cmd == "M" { cmd = "L" }   // extra pairs after M are lines
            }
            nums = []
        }
        for t in tokens {
            if let c = t.first, t.count == 1, c.isLetter {
                emit()
                // Lowercase (relative) commands are not used by the app's outlines, so they are skipped; z == Z.
                let up: Character = c == "z" ? "Z" : c
                guard "MLCZ".contains(up) else { op = nil; continue }
                op = up
                if up == "Z" { emit(); op = nil }
            } else if let v = Double(t) {
                nums.append(v)
            }
        }
        emit()
        return out
    }
}

/// The body pictures (man and woman together) that show what a program works, front and back.
/// Names match the image sets in the app. Programs that work everything lightly share one pair.
public enum BodyPictures {
    public struct Views: Equatable {
        public let front: String
        public let back: String
        public func side(back isBack: Bool) -> String { isBack ? back : front }
    }

    public static let all: [String] = [
        "body_glute_front", "body_glute_back", "body_strength_front", "body_strength_back",
        "body_ppl_front", "body_ppl_back", "body_arms_front", "body_arms_back",
        "body_lean_front", "body_busy_front", "body_allfront", "body_allback",
        "body_power_front", "body_power_back", "body_upper_front", "body_upper_back",
        "body_posture_front", "body_posture_back", "body_runner_front", "body_runner_back",
    ]

    public static func of(_ programId: String) -> Views {
        switch programId {
        case "glute_focus": return Views(front: "body_glute_front", back: "body_glute_back")
        case "strength_foundations": return Views(front: "body_strength_front", back: "body_strength_back")
        case "push_pull_legs", "upper_lower_12", "full_body_plus", "five_day_split", "athletic_base": return Views(front: "body_ppl_front", back: "body_ppl_back")
        case "power_base": return Views(front: "body_power_front", back: "body_power_back")
        case "upper_body_builder": return Views(front: "body_upper_front", back: "body_upper_back")
        case "back_posture": return Views(front: "body_posture_front", back: "body_posture_back")
        case "runner_strength": return Views(front: "body_runner_front", back: "body_runner_back")
        case "arms_shoulders": return Views(front: "body_arms_front", back: "body_arms_back")
        case "lean_strong": return Views(front: "body_lean_front", back: "body_allback")
        case "busy_week": return Views(front: "body_busy_front", back: "body_allback")
        default: return Views(front: "body_allfront", back: "body_allback")
        }
    }
}

// MARK: - Programs screen: every program, grouped by goal

/// Quick filters above the program list.
public enum ProgramFilter: String, CaseIterable, Sendable { case all, free, gym, home, short, new }

public enum ProgramShelf {
    /// The programs added in December 2026; they carry a "New" label until `newUntil`.
    public static let newIds: Set<String> = [
        "no_equipment", "machine_start", "power_base", "full_body_plus", "five_day_split",
        "upper_body_builder", "back_posture", "easy_joints", "athletic_base", "runner_strength",
    ]
    public static let newUntil: Int64 = 1_803_859_200_000 // 2027-03-01 UTC

    public static func isNew(_ id: String, now: Int64) -> Bool { newIds.contains(id) && now < newUntil }

    public static func matches(_ p: TrainingProgram, _ f: ProgramFilter, now: Int64) -> Bool {
        switch f {
        case .all: return true
        case .free: return p.free
        case .gym: return p.needs == .fullGym
        case .home: return p.needs != .fullGym
        case .short: return p.dayOptions.contains { $0 <= 3 }
        case .new: return isNew(p.id, now: now)
        }
    }

    public struct Section: Identifiable, Sendable {
        public let goal: ProgramGoal
        public let programs: [TrainingProgram]
        public var id: String { goal.id }
    }

    /// A program that fits two goals shows once, under the first.
    public static func sections(_ filter: ProgramFilter, now: Int64) -> [Section] {
        var seen = Set<String>()
        return BodyMap.goals.compactMap { g in
            let list = g.programIds.filter { seen.insert($0).inserted }.compactMap { ProgramCatalog.byId($0) }.filter { matches($0, filter, now: now) }
            return list.isEmpty ? nil : Section(goal: g, programs: list)
        }
    }

    public static var total: Int { Set(BodyMap.goals.flatMap(\.programIds)).count }

    /// "3 days" or "3 or 6 days".
    public static func daysText(_ p: TrainingProgram) -> String {
        p.dayOptions.count == 1 ? tr("{0} days", p.dayOptions[0])
            : tr("{0} or {1} days", p.dayOptions.dropLast().map(String.init).joined(separator: ", "), p.dayOptions.last ?? 0)
    }

    public static func gearText(_ p: TrainingProgram) -> String {
        switch p.needs {
        case .fullGym: return tr("Gym")
        case .dumbbells: return tr("Dumbbells")
        case .bodyweight: return tr("No gear")
        }
    }
}
