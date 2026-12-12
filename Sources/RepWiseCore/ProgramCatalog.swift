import Foundation

/// Ironcue programs: our own ready-made plans. A program sets the structure (which days, which
/// exercises, sets and rep ranges, how it changes week by week); the coach still suggests every weight
/// from your history and adapts each day. Same rules as Android ProgramCatalog.kt.
///
/// Progress counts finished program workouts, not calendar weeks, so a missed week never skips a day.
public enum ProgramLevel: String, Sendable {
    case beginner, intermediate, all, returning

    public var label: String {
        switch self {
        case .beginner: return tr("Beginner")
        case .intermediate: return tr("Intermediate")
        case .all: return tr("All levels")
        case .returning: return tr("Returning after a break")
        }
    }
}

/// Which illustration the program card shows (drawn in the app; no photos).
public enum ProgramArt: String, CaseIterable, Sendable {
    case firstSteps, strength, pushPullLegs, upperLower, glutes, lean, dumbbells, busy, arms, comeback
}

/// One exercise slot. `names` in order of preference; if none fit your equipment, any exercise with the same movement is used.
public struct ProgramSlot: Equatable, Sendable {
    public var names: [String]
    public var sets: Int
    public var repMin: Int
    public var repMax: Int
    public var rir: Int
    public var primary: Bool
    /** Part of the stronger partner's bonus block. (repMin = 0 means: use your own rep range for your goal.) */
    public var bonus: Bool = false
}

public struct ProgramDay: Equatable, Sendable {
    public let englishTitle: String
    public let dayType: DayType
    public let slots: [ProgramSlot]
    public var title: String { tr(englishTitle) }
    init(_ title: String, _ dayType: DayType, _ slots: [ProgramSlot]) {
        self.englishTitle = title; self.dayType = dayType; self.slots = slots
    }
}

/// A stretch of weeks with a different rep range (negative = heavier, fewer reps) or extra sets.
public struct ProgramPhase: Equatable, Sendable {
    public let fromWeek: Int
    let nameEn: String
    public let repShift: Int
    public let setsDelta: Int
    public var name: String { tr(nameEn) }
    init(_ fromWeek: Int, _ name: String, repShift: Int = 0, setsDelta: Int = 0) {
        self.fromWeek = fromWeek; self.nameEn = name; self.repShift = repShift; self.setsDelta = setsDelta
    }
}

public struct TrainingProgram: Equatable, Sendable, Identifiable {
    public let id: String
    let nameEn: String, blurbEn: String, goalEn: String
    public let level: ProgramLevel
    /// Training days per week you can choose (most programs have one).
    public let dayOptions: [Int]
    /// nil = ongoing.
    public let weeks: Int?
    public let free: Bool
    /// Minimum equipment: .dumbbells means it also works with dumbbells only.
    public let needs: Equipment
    public let days: [ProgramDay]
    public let art: ProgramArt
    public let deloadWeeks: Set<Int>
    public let phases: [ProgramPhase]
    /// Day order per week for a given number of days (index into `days`); default = all days in order.
    public let rotations: [Int: [Int]]

    init(_ id: String, _ name: String, _ blurb: String, _ goal: String, _ level: ProgramLevel, _ dayOptions: [Int], _ weeks: Int?,
         free: Bool, _ needs: Equipment, _ days: [ProgramDay], _ art: ProgramArt,
         deloadWeeks: Set<Int> = [], phases: [ProgramPhase] = [], rotations: [Int: [Int]] = [:]) {
        self.id = id; nameEn = name; blurbEn = blurb; goalEn = goal; self.level = level; self.dayOptions = dayOptions
        self.weeks = weeks; self.free = free; self.needs = needs; self.days = days; self.art = art
        self.deloadWeeks = deloadWeeks; self.phases = phases; self.rotations = rotations
    }

    public var name: String { tr(nameEn) }
    public var blurb: String { tr(blurbEn) }
    public var goal: String { tr(goalEn) }

    public func rotation(_ daysPerWeek: Int) -> [Int] { rotations[daysPerWeek] ?? Array(days.indices) }

    /// "3 days · 12 weeks", "3 or 6 days · 12 weeks", "2 days · ongoing".
    public var schedule: String {
        let d = dayOptions.count == 1 ? tr("{0} days", dayOptions[0])
            : tr("{0} or {1} days", dayOptions.dropLast().map(String.init).joined(separator: ", "), dayOptions.last!)
        let w = weeks.map { tr("{0} weeks", $0) } ?? tr("ongoing")
        return "\(d) · \(w)"
    }

    /// "3 days · full body · 12 weeks": the plain line under the name.
    public var line: String {
        let d = dayOptions.count == 1 ? tr("{0} days", dayOptions[0])
            : tr("{0} or {1} days", dayOptions.dropLast().map(String.init).joined(separator: ", "), dayOptions.last!)
        let w = weeks.map { tr("{0} weeks", $0) } ?? tr("ongoing")
        return [d, Self.focus(id), w].joined(separator: " · ")
    }

    /// What each program works, in a few words (the middle of `line`).
    static func focus(_ id: String) -> String {
        switch id {
        case "push_pull_legs": return tr("push, pull, legs")
        case "upper_lower_12": return tr("upper and lower body")
        case "glute_focus": return tr("glutes and legs")
        case "dumbbells_only": return tr("dumbbells only")
        case "arms_shoulders": return tr("upper body focus")
        case "no_equipment": return tr("no equipment")
        case "machine_start": return tr("machines")
        case "power_base": return tr("main lifts")
        case "five_day_split": return tr("one muscle group a day")
        case "upper_body_builder": return tr("upper body focus")
        case "back_posture": return tr("back and core")
        case "runner_strength": return tr("legs and core")
        default: return tr("full body")
        }
    }
}

/// The program you're following. `together` = following your crew's program (same exercises, each at
/// your own level; stronger partners get a bonus block).
public struct ActiveProgram: Codable, Equatable, Sendable {
    public var id: String
    public var daysPerWeek: Int
    public var startedAt: Int64
    public var completed: Int
    public var together: Bool
    /// "Do a different day": this week's day order (positions 0..<daysPerWeek), for week index `swapWeek` only.
    public var swapWeek: Int = -1
    public var swapOrder: [Int] = []
    public init(id: String, daysPerWeek: Int, startedAt: Int64, completed: Int = 0, together: Bool = false) {
        self.id = id; self.daysPerWeek = daysPerWeek; self.startedAt = startedAt; self.completed = completed; self.together = together
    }
    enum CodingKeys: String, CodingKey { case id, daysPerWeek, startedAt, completed, together, swapWeek, swapOrder }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        daysPerWeek = try c.decode(Int.self, forKey: .daysPerWeek)
        startedAt = try c.decode(Int64.self, forKey: .startedAt)
        completed = try c.decodeIfPresent(Int.self, forKey: .completed) ?? 0
        together = try c.decodeIfPresent(Bool.self, forKey: .together) ?? false
        swapWeek = try c.decodeIfPresent(Int.self, forKey: .swapWeek) ?? -1
        swapOrder = Array((try c.decodeIfPresent([Int].self, forKey: .swapOrder) ?? []).prefix(14))
    }
}

/// One program day of this week, for "Do a different day". `position` is 0-based within the week.
public struct WeekDayEntry: Equatable, Sendable {
    public enum State: Sendable { case done, today, later }
    public let position: Int
    public let day: ProgramDay
    public let state: State
}

/// The coach's reason to swap: today's `group` already had `sets` hard sets in the last 48 hours.
public struct SwapSuggestion<G: Hashable>: Equatable {
    public let position: Int
    public let group: G
    public let sets: Int
}

/// A free try of one Pro program (one per person): its first `ProgramCatalog.trialWorkouts` workouts.
public struct ProgramTrial: Codable, Equatable, Sendable {
    public var programId: String
    public var startedAt: Int64
    public var workouts: Int
    public init(programId: String, startedAt: Int64, workouts: Int = 0) {
        self.programId = programId; self.startedAt = startedAt; self.workouts = workouts
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        programId = try c.decode(String.self, forKey: .programId)
        startedAt = try c.decode(Int64.self, forKey: .startedAt)
        workouts = try c.decodeIfPresent(Int.self, forKey: .workouts) ?? 0
    }
}

public struct ProgramProgress: Sendable {
    public let week: Int
    public let weeks: Int?
    /// 1-based workout number within this week.
    public let dayInWeek: Int
    public let daysPerWeek: Int
    public let day: ProgramDay
    public let phase: ProgramPhase?
    public let deload: Bool
    public let finished: Bool
    /// 0...1 through the whole program (0 for ongoing).
    public let fraction: Double
}

/// What the coach needs to build today's program workout.
public struct ProgramDayPlan: Sendable {
    public let programId: String
    public let programName: String
    public let day: ProgramDay
    public let slots: [ProgramSlot]
    public let deload: Bool
    public let week: Int
    public let weeks: Int?
    public let phaseName: String?
    /// Extra exercises at the end for the stronger partner when following together.
    public var bonusCount: Int = 0
    /// "Join their workout": an extra session that doesn't move your program on.
    public var joined: Bool = false
}

/// Quick-start quiz answers.
public enum QuizGoal: String, CaseIterable, Sendable {
    case muscle, strength, glutes, lean, comeback, general

    public var label: String {
        switch self {
        case .muscle: return tr("Build muscle")
        case .strength: return tr("Get stronger")
        case .glutes: return tr("Glutes and legs")
        case .lean: return tr("Lose fat, keep muscle")
        case .comeback: return tr("Get back into it")
        case .general: return tr("Stay fit and healthy")
        }
    }
}

public struct QuizAnswers: Sendable {
    public var goal: QuizGoal, daysPerWeek: Int, equipment: Equipment, experience: Experience
    public init(goal: QuizGoal, daysPerWeek: Int, equipment: Equipment, experience: Experience) {
        self.goal = goal; self.daysPerWeek = daysPerWeek; self.equipment = equipment; self.experience = experience
    }
}

public struct ProgramPick: Sendable, Identifiable {
    public var id: String { program.id }
    public let program: TrainingProgram
    public let daysPerWeek: Int
    public init(_ program: TrainingProgram, _ daysPerWeek: Int) { self.program = program; self.daysPerWeek = daysPerWeek }
}

public struct ProgramRecommendation: Sendable {
    public let best: ProgramPick
    public let alternatives: [ProgramPick]
}

private func s(_ sets: Int, _ min: Int, _ max: Int, _ names: String..., rir: Int = 2) -> ProgramSlot {
    ProgramSlot(names: names, sets: sets, repMin: min, repMax: max, rir: rir, primary: false)
}

private func p(_ sets: Int, _ min: Int, _ max: Int, _ names: String..., rir: Int = 2) -> ProgramSlot {
    ProgramSlot(names: names, sets: sets, repMin: min, repMax: max, rir: rir, primary: true)
}

public enum ProgramCatalog {
    public static let all: [TrainingProgram] = [
        TrainingProgram(
            "first_steps", "First Steps",
            "Learn the main lifts with two simple full-body workouts you alternate. Light, steady progress from day one.",
            "Learn the lifts and build a base", .beginner, [3], 8, free: true, .dumbbells,
            [
                ProgramDay("Full body A", .fullBody, [
                    p(3, 8, 12, "Goblet Squat", "Leg Press"),
                    p(3, 8, 12, "Dumbbell Bench Press", "Machine Chest Press"),
                    s(3, 10, 12, "Lat Pulldown", "One-Arm Dumbbell Row"),
                    s(2, 10, 12, "Dumbbell Romanian Deadlift"),
                    s(2, 8, 12, "Dead Bug"),
                ]),
                ProgramDay("Full body B", .fullBody, [
                    p(3, 8, 12, "Leg Press", "Goblet Squat"),
                    p(3, 8, 12, "Seated Cable Row", "One-Arm Dumbbell Row"),
                    s(3, 8, 12, "Seated Dumbbell Shoulder Press"),
                    s(2, 10, 15, "Dumbbell Hip Thrust", "Glute Bridge"),
                    s(2, 10, 15, "Dumbbell Curl"),
                    s(2, 10, 15, "Cable Pushdown", "Overhead Dumbbell Extension"),
                ]),
            ],
            .firstSteps
        ),
        TrainingProgram(
            "strength_foundations", "Strong Start",
            "Get stronger on the big barbell lifts with sets of 5, then heavier sets of 3 in the second half.",
            "Get stronger on the big lifts", .beginner, [3], 12, free: false, .fullGym,
            [
                ProgramDay("Workout A", .fullBody, [
                    p(5, 5, 5, "Back Squat"),
                    p(5, 5, 5, "Barbell Bench Press"),
                    s(5, 5, 5, "Barbell Row"),
                    s(3, 12, 15, "Face Pull"),
                ]),
                ProgramDay("Workout B", .fullBody, [
                    p(5, 5, 5, "Back Squat"),
                    p(5, 5, 5, "Overhead Press"),
                    s(3, 5, 8, "Romanian Deadlift"),
                    s(3, 6, 10, "Pull-Up", "Lat Pulldown"),
                ]),
            ],
            .strength,
            deloadWeeks: [6],
            phases: [ProgramPhase(1, "Sets of 5"), ProgramPhase(7, "Heavy sets of 3", repShift: -2)]
        ),
        TrainingProgram(
            "push_pull_legs", "Muscle Builder",
            "Classic muscle-building split: pushing muscles, pulling muscles, then legs. Run it 3 days a week, or twice through for 6.",
            "Build muscle", .intermediate, [3, 6], 12, free: true, .fullGym,
            [
                ProgramDay("Push", .push, [
                    p(4, 6, 10, "Barbell Bench Press", "Dumbbell Bench Press"),
                    s(3, 8, 12, "Seated Dumbbell Shoulder Press"),
                    s(3, 8, 12, "Incline Dumbbell Press"),
                    s(3, 12, 15, "Cable Lateral Raise", "Dumbbell Lateral Raise", rir: 1),
                    s(3, 10, 15, "Cable Pushdown", rir: 1),
                ]),
                ProgramDay("Pull", .pull, [
                    p(4, 6, 10, "Barbell Row", "Seated Cable Row"),
                    s(3, 8, 12, "Lat Pulldown", "Pull-Up"),
                    s(3, 12, 15, "Face Pull", rir: 1),
                    s(3, 8, 12, "Barbell Curl", "Dumbbell Curl"),
                    s(2, 10, 15, "Hammer Curl", rir: 1),
                ]),
                ProgramDay("Legs", .legs, [
                    p(4, 6, 10, "Back Squat", "Leg Press"),
                    s(3, 8, 10, "Romanian Deadlift"),
                    s(3, 10, 12, "Bulgarian Split Squat", "Leg Press"),
                    s(3, 10, 15, "Lying Leg Curl", "Seated Leg Curl", rir: 1),
                    s(3, 10, 15, "Hanging Leg Raise", "Cable Crunch"),
                ]),
            ],
            .pushPullLegs,
            deloadWeeks: [6, 12]
        ),
        TrainingProgram(
            "upper_lower_12", "Upper & Lower",
            "Four days a week in three phases: build volume, then strength, then a heavy peak. A lighter week ends each phase.",
            "Size and strength", .intermediate, [4], 12, free: false, .fullGym,
            [
                ProgramDay("Upper A", .upper, [
                    p(4, 6, 10, "Barbell Bench Press"),
                    p(4, 6, 10, "Barbell Row"),
                    s(3, 8, 12, "Seated Dumbbell Shoulder Press"),
                    s(3, 8, 12, "Lat Pulldown"),
                    s(2, 10, 12, "Barbell Curl", "Dumbbell Curl", rir: 1),
                    s(2, 10, 12, "Cable Pushdown", rir: 1),
                ]),
                ProgramDay("Lower A", .lower, [
                    p(4, 6, 10, "Back Squat"),
                    s(3, 8, 10, "Romanian Deadlift"),
                    s(3, 10, 15, "Leg Extension", rir: 1),
                    s(3, 10, 15, "Lying Leg Curl", rir: 1),
                    s(3, 10, 15, "Cable Crunch", "Hanging Leg Raise"),
                ]),
                ProgramDay("Upper B", .upper, [
                    p(4, 6, 10, "Overhead Press"),
                    p(4, 6, 10, "Pull-Up", "Lat Pulldown"),
                    s(3, 8, 12, "Incline Dumbbell Press"),
                    s(3, 8, 12, "Seated Cable Row"),
                    s(3, 12, 15, "Dumbbell Lateral Raise", rir: 1),
                    s(2, 10, 12, "Hammer Curl", rir: 1),
                ]),
                ProgramDay("Lower B", .lower, [
                    p(4, 8, 12, "Leg Press"),
                    s(3, 8, 12, "Barbell Hip Thrust"),
                    s(3, 8, 12, "Bulgarian Split Squat"),
                    s(3, 10, 15, "Seated Leg Curl", rir: 1),
                    s(3, 10, 15, "Hanging Leg Raise", "Cable Crunch"),
                ]),
            ],
            .upperLower,
            deloadWeeks: [4, 8, 12],
            phases: [
                ProgramPhase(1, "Phase 1: build"),
                ProgramPhase(5, "Phase 2: strength", repShift: -2),
                ProgramPhase(9, "Phase 3: peak", repShift: -3),
            ]
        ),
        TrainingProgram(
            "glute_focus", "Glutes & Legs",
            "Glutes and legs twice a week (three times on 4 days), plus one upper-body day to stay balanced.",
            "Glutes and legs", .all, [3, 4], 10, free: false, .dumbbells,
            [
                ProgramDay("Glutes A", .lower, [
                    p(4, 8, 12, "Barbell Hip Thrust", "Dumbbell Hip Thrust"),
                    s(3, 8, 10, "Romanian Deadlift", "Dumbbell Romanian Deadlift"),
                    s(3, 10, 12, "Bulgarian Split Squat"),
                    s(3, 12, 15, "Cable Kickback", "Glute Bridge", rir: 1),
                    s(2, 8, 12, "Dead Bug"),
                ]),
                ProgramDay("Upper body", .upper, [
                    p(3, 8, 12, "Lat Pulldown", "One-Arm Dumbbell Row"),
                    s(3, 8, 12, "Dumbbell Bench Press"),
                    s(3, 8, 12, "Seated Cable Row", "One-Arm Dumbbell Row"),
                    s(3, 8, 12, "Seated Dumbbell Shoulder Press"),
                    s(2, 12, 15, "Face Pull", "Dumbbell Lateral Raise", rir: 1),
                ]),
                ProgramDay("Glutes B", .lower, [
                    p(4, 8, 12, "Back Squat", "Goblet Squat"),
                    s(3, 10, 15, "Barbell Hip Thrust", "Dumbbell Hip Thrust"),
                    s(3, 10, 12, "Reverse Lunge"),
                    s(3, 10, 15, "Lying Leg Curl", "Sliding Leg Curl", rir: 1),
                    s(2, 15, 20, "Cable Kickback", "Glute Bridge", rir: 1),
                ]),
                ProgramDay("Glutes C", .lower, [
                    p(3, 15, 20, "Glute Bridge", "Dumbbell Hip Thrust"),
                    s(3, 12, 15, "Leg Press", "Goblet Squat"),
                    s(3, 10, 12, "Dumbbell Romanian Deadlift"),
                    s(3, 15, 15, "Cable Kickback", rir: 1),
                ]),
            ],
            .glutes,
            deloadWeeks: [5, 10],
            rotations: [3: [0, 1, 2], 4: [0, 1, 2, 3]]
        ),
        TrainingProgram(
            "lean_strong", "Lean & Strong",
            "Keeps your muscle and strength while you lose fat. Full-body strength work plus a short finisher. Fat loss itself mostly comes from what you eat.",
            "Keep muscle while losing fat", .all, [3, 4], 8, free: false, .dumbbells,
            [
                ProgramDay("Full body A", .fullBody, [
                    p(3, 6, 10, "Back Squat", "Goblet Squat"),
                    s(3, 8, 10, "Dumbbell Bench Press"),
                    s(3, 8, 12, "One-Arm Dumbbell Row"),
                    s(3, 10, 12, "Dumbbell Romanian Deadlift"),
                    s(2, 10, 20, "Push-Up", rir: 3),
                    s(2, 12, 15, "Reverse Lunge", rir: 3),
                ]),
                ProgramDay("Full body B", .fullBody, [
                    p(3, 8, 12, "Leg Press", "Goblet Squat"),
                    s(3, 8, 10, "Seated Dumbbell Shoulder Press"),
                    s(3, 8, 12, "Lat Pulldown", "Inverted Row"),
                    s(3, 10, 12, "Dumbbell Hip Thrust"),
                    s(2, 15, 25, "Bodyweight Squat", rir: 3),
                    s(2, 8, 12, "Dead Bug"),
                ]),
            ],
            .lean
        ),
        TrainingProgram(
            "dumbbells_only", "Home Dumbbells",
            "Three full-body workouts for a home or hotel gym. All you need is a pair of dumbbells and a bench or floor.",
            "Train at home", .all, [3], 8, free: false, .dumbbells,
            [
                ProgramDay("Day 1", .fullBody, [
                    p(3, 8, 12, "Goblet Squat"),
                    p(3, 8, 12, "Dumbbell Bench Press"),
                    s(3, 8, 12, "One-Arm Dumbbell Row"),
                    s(3, 10, 12, "Dumbbell Romanian Deadlift"),
                    s(2, 12, 15, "Dumbbell Lateral Raise", rir: 1),
                ]),
                ProgramDay("Day 2", .fullBody, [
                    p(3, 8, 12, "Bulgarian Split Squat"),
                    p(3, 8, 12, "Seated Dumbbell Shoulder Press"),
                    s(3, 8, 12, "Incline Dumbbell Press"),
                    s(3, 10, 15, "Dumbbell Hip Thrust"),
                    s(2, 10, 12, "Hammer Curl", rir: 1),
                    s(2, 10, 12, "Overhead Dumbbell Extension", rir: 1),
                ]),
                ProgramDay("Day 3", .fullBody, [
                    p(3, 10, 12, "Reverse Lunge"),
                    s(3, 8, 20, "Push-Up"),
                    p(3, 8, 12, "One-Arm Dumbbell Row"),
                    s(3, 10, 12, "Dumbbell Romanian Deadlift"),
                    s(2, 10, 12, "Dumbbell Curl", rir: 1),
                    s(2, 8, 12, "Dead Bug"),
                ]),
            ],
            .dumbbells
        ),
        TrainingProgram(
            "busy_week", "Busy Week",
            "Two full-body sessions of about 45 minutes. The least you can do and still make real progress.",
            "Progress on little time", .all, [2], nil, free: true, .dumbbells,
            [
                ProgramDay("Session A", .fullBody, [
                    p(3, 6, 10, "Back Squat", "Goblet Squat"),
                    p(3, 6, 10, "Barbell Bench Press", "Dumbbell Bench Press"),
                    s(3, 8, 12, "Lat Pulldown", "One-Arm Dumbbell Row"),
                    s(2, 12, 15, "Dumbbell Lateral Raise", rir: 1),
                ]),
                ProgramDay("Session B", .fullBody, [
                    p(3, 6, 10, "Romanian Deadlift", "Dumbbell Romanian Deadlift"),
                    p(3, 6, 10, "Overhead Press", "Seated Dumbbell Shoulder Press"),
                    s(3, 8, 12, "Seated Cable Row", "One-Arm Dumbbell Row"),
                    s(2, 10, 12, "Leg Press", "Bulgarian Split Squat"),
                ]),
            ],
            .busy
        ),
        TrainingProgram(
            "arms_shoulders", "Arms & Shoulders",
            "A six-week focus block: extra arm and shoulder work four days a week, with enough legs and back to keep the rest.",
            "Bigger arms and shoulders", .intermediate, [4], 6, free: false, .fullGym,
            [
                ProgramDay("Arms A", .upper, [
                    p(4, 6, 10, "Close-Grip Bench Press"),
                    p(4, 8, 12, "Barbell Curl"),
                    s(3, 10, 12, "Overhead Dumbbell Extension", rir: 1),
                    s(3, 10, 12, "Hammer Curl", rir: 1),
                    s(3, 12, 15, "Cable Pushdown", rir: 1),
                ]),
                ProgramDay("Shoulders and legs", .fullBody, [
                    p(4, 6, 10, "Overhead Press"),
                    p(3, 6, 10, "Back Squat", "Leg Press"),
                    s(4, 12, 15, "Dumbbell Lateral Raise", rir: 1),
                    s(3, 12, 15, "Face Pull", rir: 1),
                    s(3, 10, 12, "Lying Leg Curl"),
                ]),
                ProgramDay("Arms B", .upper, [
                    p(3, 6, 10, "Chin-Up", "Lat Pulldown"),
                    p(3, 8, 12, "Dips", "Close-Grip Bench Press"),
                    s(3, 10, 15, "Cable Curl", "Dumbbell Curl", rir: 1),
                    s(3, 10, 15, "Overhead Dumbbell Extension", rir: 1),
                    s(2, 12, 15, "Hammer Curl", rir: 1),
                ]),
                ProgramDay("Shoulders and back", .upper, [
                    p(4, 8, 12, "Seated Dumbbell Shoulder Press"),
                    p(3, 8, 12, "Lat Pulldown"),
                    s(4, 12, 15, "Cable Lateral Raise", "Dumbbell Lateral Raise", rir: 1),
                    s(3, 8, 12, "Seated Cable Row"),
                    s(3, 15, 20, "Face Pull", rir: 1),
                ]),
            ],
            .arms
        ),
        TrainingProgram(
            "comeback", "Comeback",
            "Four easy weeks back after a long break: fewer sets and lighter weights, rising each week so your joints catch up with your muscles.",
            "Return after a break", .returning, [3], 4, free: false, .dumbbells,
            [
                ProgramDay("Full body A", .fullBody, [
                    p(2, 10, 12, "Goblet Squat", "Leg Press", rir: 3),
                    p(2, 10, 12, "Machine Chest Press", "Dumbbell Bench Press", rir: 3),
                    s(2, 10, 12, "Lat Pulldown", "One-Arm Dumbbell Row", rir: 3),
                    s(2, 12, 15, "Glute Bridge", rir: 3),
                    s(2, 8, 12, "Dead Bug", rir: 3),
                ]),
                ProgramDay("Full body B", .fullBody, [
                    p(2, 10, 12, "Leg Press", "Goblet Squat", rir: 3),
                    p(2, 10, 12, "Seated Cable Row", "One-Arm Dumbbell Row", rir: 3),
                    s(2, 10, 12, "Seated Dumbbell Shoulder Press", rir: 3),
                    s(2, 10, 12, "Dumbbell Romanian Deadlift", rir: 3),
                    s(2, 12, 15, "Face Pull", "Dumbbell Lateral Raise", rir: 3),
                ]),
            ],
            .comeback,
            phases: [ProgramPhase(1, "Easing in"), ProgramPhase(3, "Building back", setsDelta: 1)]
        ),
        TrainingProgram(
            "no_equipment", "No Equipment",
            "Three full-body workouts with only your body weight. Add reps first, then harder versions as you get stronger.",
            "Train anywhere, no equipment", .all, [3], 8, free: true, .bodyweight,
            [
                ProgramDay("Full body A", .fullBody, [
                    p(3, 8, 15, "Bodyweight Squat", "Split Squat"),
                    p(3, 6, 12, "Push-Up", "Knee Push Ups", "Incline Push-Up"),
                    s(3, 6, 12, "Inverted Row", "Pull-Up"),
                    s(3, 10, 15, "Glute Bridge", "Single Leg Glute Bridge"),
                    s(3, 8, 12, "Dead Bug"),
                ]),
                ProgramDay("Full body B", .fullBody, [
                    p(3, 8, 12, "Reverse Lunge", "Split Squat"),
                    p(3, 6, 10, "Pike Push-Up", "Push-Up"),
                    s(3, 6, 12, "Chin-Up", "Inverted Row"),
                    s(3, 10, 15, "Single Leg Glute Bridge", "Glute Bridge"),
                    s(3, 10, 15, "Superman", "Bird-Dog"),
                ]),
                ProgramDay("Full body C", .fullBody, [
                    p(3, 10, 15, "Step Ups", "Walking Lunge"),
                    p(3, 6, 12, "Diamond Push-Up", "Push-Up"),
                    s(3, 6, 12, "Inverted Row", "Pull-Up"),
                    s(3, 12, 20, "Single Leg Calf Raise"),
                    s(3, 10, 15, "Lying Leg Raise", "Reverse Crunches"),
                ]),
            ],
            .dumbbells,
            phases: [ProgramPhase(1, "Build the habit"), ProgramPhase(5, "More sets", setsDelta: 1)]
        ),
        TrainingProgram(
            "machine_start", "Machine Start",
            "Your first weeks in the gym on machines only: easy to set up, simple to learn, and you can focus on the effort.",
            "Start in the gym with machines", .beginner, [3], 8, free: true, .fullGym,
            [
                ProgramDay("Machines A", .fullBody, [
                    p(3, 10, 12, "Leg Press"),
                    p(3, 10, 12, "Machine Chest Press"),
                    s(3, 10, 12, "Lat Pulldown"),
                    s(2, 12, 15, "Seated Leg Curl", "Lying Leg Curl"),
                    s(2, 12, 15, "Machine Shoulder Press"),
                ]),
                ProgramDay("Machines B", .fullBody, [
                    p(3, 10, 12, "Hack Squat", "Leg Press"),
                    p(3, 10, 12, "Chest-Supported Machine Row", "Seated Cable Row"),
                    s(3, 10, 12, "Pec Deck", "Machine Chest Fly"),
                    s(2, 12, 15, "Leg Extension"),
                    s(2, 12, 15, "Machine Seated Crunch", "Cable Crunch"),
                ]),
            ],
            .firstSteps
        ),
        TrainingProgram(
            "power_base", "Power Base",
            "Four days built around the squat, bench press, deadlift and overhead press. Volume first, then heavier sets.",
            "Bigger numbers on the main lifts", .intermediate, [4], 12, free: false, .fullGym,
            [
                ProgramDay("Squat day", .lower, [
                    p(5, 3, 5, "Back Squat"),
                    s(3, 6, 8, "Pause Squat", "Front Squat"),
                    s(3, 8, 10, "Romanian Deadlift"),
                    s(3, 10, 15, "Hanging Leg Raise", "Cable Crunch"),
                ]),
                ProgramDay("Bench day", .upper, [
                    p(5, 3, 5, "Barbell Bench Press"),
                    s(3, 6, 8, "Close-Grip Bench Press"),
                    s(4, 6, 10, "Barbell Row"),
                    s(3, 12, 15, "Face Pull", rir: 1),
                ]),
                ProgramDay("Deadlift day", .lower, [
                    p(5, 2, 4, "Barbell Deadlift"),
                    s(3, 6, 8, "Front Squat", "Back Squat"),
                    s(3, 8, 12, "Lying Leg Curl", "Seated Leg Curl"),
                    s(3, 10, 15, "Back Extension"),
                ]),
                ProgramDay("Press day", .upper, [
                    p(5, 3, 5, "Overhead Press"),
                    s(3, 6, 10, "Incline Barbell Bench Press", "Incline Dumbbell Press"),
                    s(4, 5, 8, "Pull-Up", "Lat Pulldown"),
                    s(3, 10, 12, "Barbell Curl", rir: 1),
                ]),
            ],
            .strength,
            deloadWeeks: [4, 8],
            phases: [ProgramPhase(1, "Volume", repShift: 2), ProgramPhase(5, "Strength"), ProgramPhase(9, "Heavy", repShift: -1)]
        ),
        TrainingProgram(
            "full_body_plus", "Full Body Plus",
            "Three full-body days, each with a different main lift. Every muscle trained three times a week.",
            "Build muscle and strength together", .intermediate, [3], 10, free: false, .fullGym,
            [
                ProgramDay("Day 1", .fullBody, [
                    p(4, 5, 8, "Back Squat"),
                    p(3, 6, 10, "Barbell Bench Press"),
                    s(3, 8, 12, "Seated Cable Row"),
                    s(3, 10, 12, "Lying Leg Curl"),
                    s(2, 12, 15, "Dumbbell Lateral Raise", rir: 1),
                ]),
                ProgramDay("Day 2", .fullBody, [
                    p(4, 5, 8, "Romanian Deadlift"),
                    p(3, 6, 10, "Overhead Press"),
                    s(3, 6, 10, "Pull-Up", "Lat Pulldown"),
                    s(3, 10, 12, "Leg Press"),
                    s(2, 10, 15, "Cable Pushdown", rir: 1),
                ]),
                ProgramDay("Day 3", .fullBody, [
                    p(3, 8, 10, "Leg Press", "Front Squat"),
                    p(3, 8, 12, "Incline Dumbbell Press"),
                    s(3, 8, 12, "One-Arm Dumbbell Row"),
                    s(3, 10, 15, "Dumbbell Hip Thrust", "Barbell Hip Thrust"),
                    s(2, 10, 15, "Dumbbell Curl", rir: 1),
                ]),
            ],
            .upperLower,
            deloadWeeks: [5, 10]
        ),
        TrainingProgram(
            "five_day_split", "Five-Day Split",
            "One focus a day: chest, back, legs, shoulders, arms. Lots of sets for each muscle, for people who like to train often.",
            "Build muscle with a body-part split", .intermediate, [5], 12, free: false, .fullGym,
            [
                ProgramDay("Chest", .push, [
                    p(4, 6, 10, "Barbell Bench Press"),
                    s(3, 8, 12, "Incline Dumbbell Press"),
                    s(3, 10, 12, "Chest Dips", "Dips"),
                    s(3, 12, 15, "Cable Fly", "Pec Deck", rir: 1),
                ]),
                ProgramDay("Back", .pull, [
                    p(4, 6, 10, "Barbell Row", "T-Bar Row"),
                    s(3, 8, 12, "Lat Pulldown", "Pull-Up"),
                    s(3, 10, 12, "Seated Cable Row"),
                    s(3, 12, 15, "Straight-Arm Pulldown", rir: 1),
                ]),
                ProgramDay("Legs", .legs, [
                    p(4, 6, 10, "Back Squat", "Hack Squat"),
                    s(3, 8, 10, "Romanian Deadlift"),
                    s(3, 10, 12, "Leg Press"),
                    s(3, 10, 15, "Lying Leg Curl", rir: 1),
                    s(3, 12, 15, "Standing Calf Raise", rir: 1),
                ]),
                ProgramDay("Shoulders", .push, [
                    p(4, 6, 10, "Overhead Press", "Seated Dumbbell Shoulder Press"),
                    s(4, 12, 15, "Dumbbell Lateral Raise", rir: 1),
                    s(3, 12, 15, "Rear Delt Fly", "Face Pull", rir: 1),
                    s(3, 10, 12, "Dumbbell Shrug"),
                ]),
                ProgramDay("Arms", .upper, [
                    p(3, 6, 10, "Close-Grip Bench Press"),
                    p(3, 8, 12, "Barbell Curl"),
                    s(3, 10, 12, "Overhead Dumbbell Extension", rir: 1),
                    s(3, 10, 12, "Hammer Curl", rir: 1),
                    s(3, 12, 15, "Cable Pushdown", rir: 1),
                ]),
            ],
            .pushPullLegs,
            deloadWeeks: [6, 12]
        ),
        TrainingProgram(
            "upper_body_builder", "Upper Body Builder",
            "Three upper-body days and one leg day: extra chest, back, shoulders and arms without skipping legs.",
            "A bigger upper body", .all, [4], 8, free: false, .fullGym,
            [
                ProgramDay("Chest and back", .upper, [
                    p(4, 6, 10, "Barbell Bench Press", "Dumbbell Bench Press"),
                    p(4, 6, 10, "Barbell Row", "Seated Cable Row"),
                    s(3, 10, 12, "Incline Dumbbell Press"),
                    s(3, 10, 12, "Lat Pulldown"),
                ]),
                ProgramDay("Legs", .lower, [
                    p(3, 6, 10, "Back Squat", "Leg Press"),
                    s(3, 8, 10, "Romanian Deadlift"),
                    s(3, 10, 15, "Leg Extension"),
                    s(3, 10, 15, "Lying Leg Curl"),
                ]),
                ProgramDay("Shoulders and arms", .upper, [
                    p(4, 6, 10, "Overhead Press", "Seated Dumbbell Shoulder Press"),
                    s(3, 12, 15, "Cable Lateral Raise", "Dumbbell Lateral Raise", rir: 1),
                    s(3, 8, 12, "EZ-Bar Curl", "Barbell Curl"),
                    s(3, 10, 12, "Skull Crusher", "Overhead Dumbbell Extension"),
                ]),
                ProgramDay("Back and chest", .upper, [
                    p(4, 6, 10, "Pull-Up", "Lat Pulldown"),
                    s(3, 8, 12, "Incline Barbell Bench Press", "Incline Dumbbell Press"),
                    s(3, 10, 12, "Chest-Supported Dumbbell Row"),
                    s(3, 12, 15, "Face Pull", rir: 1),
                ]),
            ],
            .arms,
            deloadWeeks: [8]
        ),
        TrainingProgram(
            "back_posture", "Back & Posture",
            "More rows, reverse flys and core work, so your back gets as much attention as your chest.",
            "A stronger upper back and core", .all, [3], 8, free: false, .dumbbells,
            [
                ProgramDay("Back A", .upper, [
                    p(3, 8, 12, "Chest-Supported Dumbbell Row", "One-Arm Dumbbell Row"),
                    s(3, 8, 12, "Lat Pulldown", "Pull-Up"),
                    s(3, 12, 15, "Rear Delt Fly", "Face Pull", rir: 1),
                    s(3, 10, 12, "Dumbbell Bench Press"),
                    s(3, 8, 12, "Dead Bug"),
                ]),
                ProgramDay("Lower and core", .lower, [
                    p(3, 8, 12, "Goblet Squat", "Leg Press"),
                    p(3, 8, 12, "Dumbbell Romanian Deadlift"),
                    s(3, 10, 15, "Back Extension", "Superman"),
                    s(3, 8, 12, "Bird-Dog"),
                    s(3, 8, 12, "Cable Pallof Press", "Dead Bug"),
                ]),
                ProgramDay("Back B", .upper, [
                    p(3, 8, 12, "Seated Cable Row", "One-Arm Dumbbell Row"),
                    s(3, 10, 12, "Seated Dumbbell Shoulder Press"),
                    s(3, 12, 15, "Band Pull Apart", "Face Pull", rir: 1),
                    s(3, 10, 12, "Dumbbell Shrug"),
                    s(3, 8, 12, "Ab Wheel Rollout", "Dead Bug"),
                ]),
            ],
            .lean
        ),
        TrainingProgram(
            "runner_strength", "Strength for Runners",
            "Two short sessions a week to fit around your runs: single-leg work, hips, calves and core.",
            "Strength that fits around running", .all, [2], nil, free: false, .dumbbells,
            [
                ProgramDay("Session A", .lower, [
                    p(3, 6, 10, "Bulgarian Split Squat", "Split Squat"),
                    p(3, 8, 10, "Single Leg Romanian Deadlift", "Dumbbell Romanian Deadlift"),
                    s(3, 12, 15, "Single Leg Calf Raise"),
                    s(3, 10, 15, "Side-Lying Hip Abduction", "Banded Lateral Walk"),
                    s(3, 8, 12, "Dead Bug"),
                ]),
                ProgramDay("Session B", .fullBody, [
                    p(3, 8, 10, "Step Ups", "Reverse Lunge"),
                    p(3, 8, 12, "Single Leg Glute Bridge", "Dumbbell Hip Thrust"),
                    s(3, 8, 12, "One-Arm Dumbbell Row"),
                    s(3, 8, 12, "Push-Up"),
                    s(3, 8, 12, "Cable Pallof Press", "Dead Bug"),
                ]),
            ],
            .busy
        ),
        TrainingProgram(
            "easy_joints", "Easy on Joints",
            "Machines, cables and dumbbells with steady, controlled reps and moderate weights. Every exercise can be swapped for one that feels better.",
            "Train with less strain", .all, [3], 8, free: false, .dumbbells,
            [
                ProgramDay("Full body A", .fullBody, [
                    p(3, 10, 15, "Leg Press", "Goblet Squat", rir: 3),
                    p(3, 10, 15, "Machine Chest Press", "Dumbbell Floor Press", rir: 3),
                    s(3, 10, 15, "Seated Cable Row", "Chest-Supported Dumbbell Row", rir: 3),
                    s(2, 12, 15, "Glute Bridge", rir: 3),
                    s(2, 8, 12, "Dead Bug", rir: 3),
                ]),
                ProgramDay("Full body B", .fullBody, [
                    p(3, 10, 15, "Seated Leg Curl", "Sliding Leg Curl", rir: 3),
                    p(3, 10, 15, "Lat Pulldown", "One-Arm Dumbbell Row", rir: 3),
                    s(3, 10, 15, "Machine Shoulder Press", "Seated Dumbbell Shoulder Press", rir: 3),
                    s(2, 12, 15, "Leg Extension", "Step Ups", rir: 3),
                    s(2, 12, 15, "Cable Curl", "Dumbbell Curl", rir: 3),
                ]),
                ProgramDay("Full body C", .fullBody, [
                    p(3, 10, 15, "Dumbbell Hip Thrust", "Glute Bridge", rir: 3),
                    p(3, 10, 15, "Cable Chest Press", "Dumbbell Bench Press", rir: 3),
                    s(3, 10, 15, "Lat Pulldown", "One-Arm Dumbbell Row", rir: 3),
                    s(2, 12, 15, "Cable Lateral Raise", "Dumbbell Lateral Raise", rir: 3),
                    s(2, 8, 12, "Bird-Dog", rir: 3),
                ]),
            ],
            .comeback
        ),
        TrainingProgram(
            "athletic_base", "Athletic Base",
            "Strength plus power: fast swings and presses first while you're fresh, then heavy lifts.",
            "Strong, quick and fit", .intermediate, [3], 10, free: false, .fullGym,
            [
                ProgramDay("Power and legs", .lower, [
                    p(4, 3, 5, "Kettlebell Swing"),
                    p(4, 4, 6, "Front Squat", "Back Squat"),
                    s(3, 8, 10, "Single Leg Romanian Deadlift"),
                    s(3, 6, 10, "Nordic Hamstring Curl", "Lying Leg Curl"),
                    s(3, 10, 15, "Back Extension"),
                ]),
                ProgramDay("Push and pull", .upper, [
                    p(4, 3, 5, "Push Press", "Overhead Press"),
                    p(4, 5, 8, "Pull-Up", "Lat Pulldown"),
                    s(3, 6, 10, "Barbell Bench Press"),
                    s(3, 8, 12, "Pendlay Row", "Barbell Row"),
                    s(3, 8, 12, "Cable Pallof Press"),
                ]),
                ProgramDay("Full body", .fullBody, [
                    p(4, 3, 5, "Hex Bar Deadlift", "Barbell Deadlift"),
                    s(3, 8, 10, "Walking Lunge"),
                    s(3, 8, 12, "Landmine Press", "Seated Dumbbell Shoulder Press"),
                    s(3, 8, 12, "One-Arm Dumbbell Row"),
                    s(3, 8, 12, "Russian Twist", "Hanging Knee Raise"),
                ]),
            ],
            .glutes,
            deloadWeeks: [5, 10]
        ),
    ]

    private static let byIdMap = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    public static func byId(_ id: String?) -> TrainingProgram? { id.flatMap { byIdMap[$0] } }

    /// Free users can follow the free programs; Pro unlocks all.
    public static func canUse(_ program: TrainingProgram, pro: Bool) -> Bool { pro || program.free }

    /// The trial counts workouts, not days: people who train twice a week get the same trial as daily lifters…
    public static let trialWorkouts = 5
    /// …but it doesn't last forever.
    public static let trialMaxDays = 60
    private static let dayMs: Int64 = 24 * 3_600_000

    /// Whether you can follow `program` right now: Pro, a free program, your free trial of it (first 5 workouts),
    /// or following it together with a crew whose owner has Pro.
    public static func canFollow(_ program: TrainingProgram, pro: Bool, trial: ProgramTrial?, now: Int64, crewUnlocked: Bool = false) -> Bool {
        canUse(program, pro: pro) || crewUnlocked || trialActive(trial, program.id, now: now)
    }

    public static func trialActive(_ trial: ProgramTrial?, _ programId: String, now: Int64) -> Bool {
        guard let trial, trial.programId == programId else { return false }
        return trial.workouts < trialWorkouts && now - trial.startedAt < Int64(trialMaxDays) * dayMs
    }

    /// Free workouts left in the trial (0 when over).
    public static func trialWorkoutsLeft(_ trial: ProgramTrial?) -> Int {
        guard let trial else { return 0 }
        return max(0, trialWorkouts - trial.workouts)
    }

    /// The trial can be used once, on any Pro program.
    /// No new in-app program trials: the store's 1-week free trial of Pro replaces them. A trial already started
    /// on an older version keeps running until its 5 workouts (or 60 days) are used up.
    public static func canStartTrial(_ program: TrainingProgram, pro: Bool, trial: ProgramTrial?) -> Bool { false }

    /// Free users preview a Pro program: the first day in full, the other days by name only.
    public static func previewFullDays(_ program: TrainingProgram, pro: Bool) -> Int { canUse(program, pro: pro) ? Int.max : 1 }

    private static func rank(_ e: Experience) -> Int { switch e { case .beginner: return 0; case .intermediate: return 1; case .advanced: return 2 } }
    private static func rank(_ l: ProgramLevel) -> Int { switch l { case .beginner, .returning: return 0; case .all, .intermediate: return 1 } }

    /// Two extra exercises per day type (when not already in the day).
    private static let bonusSlots: [DayType: [ProgramSlot]] = [
        .upper: [s(3, 8, 12, "Incline Dumbbell Press", "Dumbbell Bench Press"), s(3, 12, 15, "Face Pull", "Dumbbell Lateral Raise", rir: 1)],
        .lower: [s(3, 8, 12, "Bulgarian Split Squat", "Reverse Lunge"), s(3, 10, 15, "Lying Leg Curl", "Seated Leg Curl", "Sliding Leg Curl", rir: 1)],
        .push: [s(3, 8, 12, "Dips", "Close-Grip Bench Press"), s(3, 10, 12, "Overhead Dumbbell Extension", "Cable Pushdown", rir: 1)],
        .pull: [s(3, 6, 10, "Chin-Up", "Lat Pulldown"), s(2, 8, 12, "Barbell Curl", "Dumbbell Curl", rir: 1)],
        .legs: [s(3, 10, 12, "Leg Press", "Goblet Squat"), s(3, 10, 15, "Seated Leg Curl", "Lying Leg Curl", rir: 1)],
        .fullBody: [s(3, 8, 12, "Incline Dumbbell Press", "Dumbbell Bench Press"), s(3, 8, 12, "Bulgarian Split Squat", "Reverse Lunge")],
    ]

    /// "Join their workout": your partner's exercises today, with your own weights and rep range.
    /// Logged as an extra session; your own program waits.
    public static func joinPlan(partnerName: String, exercises: [(String, Int?)]) -> ProgramDayPlan {
        var seen = Set<String>()
        let unique = exercises.filter { seen.insert($0.0.lowercased()).inserted }.prefix(10)
        let slots = unique.enumerated().map { i, e in
            ProgramSlot(names: [e.0], sets: min(6, max(1, e.1 ?? 3)), repMin: 0, repMax: 0, rir: 2, primary: i < 2)
        }
        let day = ProgramDay(tr("{0}'s workout", partnerName), .fullBody, slots)
        var p = ProgramDayPlan(programId: "join", programName: tr("Joined {0}", partnerName), day: day, slots: slots, deload: false,
                               week: 1, weeks: nil, phaseName: nil)
        p.joined = true
        return p
    }

    public static func start(_ program: TrainingProgram, daysPerWeek: Int, now: Int64) -> ActiveProgram {
        ActiveProgram(id: program.id, daysPerWeek: program.dayOptions.contains(daysPerWeek) ? daysPerWeek : program.dayOptions[0], startedAt: now)
    }

    /// This week's day order: the swap if it's for this week and valid, else 0, 1, 2… Same as Android.
    private static func weekOrder(_ active: ActiveProgram, _ perWeek: Int, _ weekIndex: Int) -> [Int] {
        let o = active.swapOrder
        let valid = active.swapWeek == weekIndex && o.count == perWeek && o.sorted() == Array(0..<perWeek)
        return valid ? o : Array(0..<perWeek)
    }

    private static func dayAt(_ program: TrainingProgram, _ active: ActiveProgram, done: Int, position: Int) -> ProgramDay {
        let perWeek = max(1, active.daysPerWeek)
        var rotation = program.rotation(perWeek)
        if rotation.isEmpty { rotation = Array(program.days.indices) }
        let weekStart = done - done % perWeek
        let k = weekOrder(active, perWeek, done / perWeek)[min(max(position, 0), perWeek - 1)]
        return program.days[rotation[(weekStart + k) % rotation.count]]
    }

    /// Every day of the current week: done, today, or later. Empty when the program is finished.
    public static func weekDays(_ program: TrainingProgram, _ active: ActiveProgram) -> [WeekDayEntry] {
        let perWeek = max(1, active.daysPerWeek)
        let done = max(0, active.completed)
        if let w = program.weeks, done / perWeek + 1 > w { return [] }
        let today = done % perWeek
        return (0..<perWeek).map { p in
            WeekDayEntry(position: p, day: dayAt(program, active, done: done, position: p), state: p < today ? .done : (p == today ? .today : .later))
        }
    }

    /// Do the day at `position` (later this week) today; today's day takes its place. Swapping back undoes it.
    public static func swapToday(_ program: TrainingProgram, _ active: ActiveProgram, position: Int) -> ActiveProgram? {
        let perWeek = max(1, active.daysPerWeek)
        let done = max(0, active.completed)
        if let w = program.weeks, done / perWeek + 1 > w { return nil }
        let today = done % perWeek
        guard position > today, position < perWeek else { return nil }
        var order = weekOrder(active, perWeek, done / perWeek)
        order.swapAt(today, position)
        var a = active
        a.swapWeek = done / perWeek
        a.swapOrder = order
        return a
    }

    /// Suggest another day when today's main muscles had many hard sets in the last 48 hours. Same as Android.
    public static func suggestSwap<G: Hashable>(today: Set<G>, later: [(Int, Set<G>)], recent: [G: Int], tooMany: Int = 10) -> SwapSuggestion<G>? {
        guard let top = today.map({ ($0, recent[$0] ?? 0) }).max(by: { $0.1 < $1.1 }), top.1 >= tooMany else { return nil }
        let fresh = later.filter { !$0.1.isEmpty && !$0.1.contains { (recent[$0] ?? 0) >= tooMany / 2 } }
        guard let best = fresh.min(by: { a, b in a.1.reduce(0) { $0 + (recent[$1] ?? 0) } < b.1.reduce(0) { $0 + (recent[$1] ?? 0) } }) else { return nil }
        return SwapSuggestion(position: best.0, group: top.0, sets: top.1)
    }

    public static func progress(_ program: TrainingProgram, _ active: ActiveProgram) -> ProgramProgress {
        let perWeek = max(1, active.daysPerWeek)
        let done = max(0, active.completed)
        let week = done / perWeek + 1
        let finished = program.weeks.map { week > $0 } ?? false
        let shownWeek = finished ? program.weeks! : week
        let day = dayAt(program, active, done: done, position: done % perWeek)
        let phase = program.phases.last { $0.fromWeek <= shownWeek }
        let fraction = program.weeks.map { min(1, max(0, Double(done) / Double($0 * perWeek))) } ?? 0
        return ProgramProgress(week: shownWeek, weeks: program.weeks, dayInWeek: done % perWeek + 1, daysPerWeek: perWeek, day: day,
                               phase: phase, deload: program.deloadWeeks.contains(shownWeek) && !finished, finished: finished, fraction: fraction)
    }

    /// Today's program workout with the week's changes applied. Beginners get one set fewer on programs
    /// written for more experienced lifters (never below 2).
    public static func dayPlan(_ program: TrainingProgram, _ active: ActiveProgram, experience: Experience) -> ProgramDayPlan {
        let pr = progress(program, active)
        let easier = experience == .beginner && program.level == .intermediate
        let slots = pr.day.slots.map { s -> ProgramSlot in
            var t = s
            let shift = pr.phase?.repShift ?? 0
            t.repMin = max(3, s.repMin + shift)
            t.repMax = max(t.repMin, s.repMax + shift)
            t.sets = s.sets + (pr.phase?.setsDelta ?? 0)
            if easier { t.sets = max(2, t.sets - 1) }
            return t
        }
        // Following together: a stronger partner gets a short bonus block so they aren't undertrained.
        var bonus: [ProgramSlot] = []
        if active.together && rank(experience) > rank(program.level) {
            let inDay = Set(pr.day.slots.flatMap(\.names))
            bonus = (bonusSlots[pr.day.dayType] ?? []).filter { !inDay.contains($0.names[0]) }.map { var b = $0; b.bonus = true; return b }
        }
        var plan = ProgramDayPlan(programId: program.id, programName: program.name, day: pr.day, slots: slots + bonus, deload: pr.deload,
                                  week: pr.week, weeks: pr.weeks, phaseName: pr.phase?.name)
        plan.bonusCount = bonus.count
        return plan
    }

    /// One finished program workout.
    public static func advance(_ active: ActiveProgram) -> ActiveProgram {
        var a = active; a.completed += 1; return a
    }

    /// Quick-start quiz: the best fit plus two alternatives.
    public static func recommend(_ a: QuizAnswers) -> ProgramRecommendation {
        let home = a.equipment != .fullGym
        let beginner = a.experience == .beginner
        let best: String
        if a.goal == .comeback { best = "comeback" }
        else if a.daysPerWeek <= 2 { best = "busy_week" }
        else if a.goal == .glutes { best = "glute_focus" }
        else if a.goal == .lean { best = "lean_strong" }
        else if a.equipment == .bodyweight { best = "no_equipment" }
        else if home { best = "dumbbells_only" }
        else if a.goal == .strength { best = a.daysPerWeek >= 4 && !beginner ? "upper_lower_12" : "strength_foundations" }
        else if beginner { best = "first_steps" }
        else if a.daysPerWeek == 4 { best = "upper_lower_12" }
        else { best = "push_pull_legs" }
        let pool = all.filter { $0.id != best && (!home || $0.needs != .fullGym) }
            .enumerated().sorted { (score($0.element, a), $0.offset) < (score($1.element, a), $1.offset) }.map(\.element)
        let b = byId(best)!
        return ProgramRecommendation(best: ProgramPick(b, closestDays(b, a.daysPerWeek)),
                                     alternatives: pool.prefix(2).map { ProgramPick($0, closestDays($0, a.daysPerWeek)) })
    }

    private static func closestDays(_ p: TrainingProgram, _ wanted: Int) -> Int {
        p.dayOptions.min { abs($0 - wanted) < abs($1 - wanted) }!
    }

    /// Lower = better fit (days, level, goal).
    private static func score(_ p: TrainingProgram, _ a: QuizAnswers) -> Int {
        var s = p.dayOptions.map { abs($0 - a.daysPerWeek) }.min()! * 2
        if a.experience == .beginner && p.level == .intermediate { s += 3 }
        if a.experience != .beginner && p.level == .beginner { s += 1 }
        if p.level == .returning && a.goal != .comeback { s += 6 }
        let ids: Set<String>
        switch a.goal {
        case .muscle: ids = ["push_pull_legs", "upper_lower_12", "arms_shoulders", "first_steps"]
        case .strength: ids = ["strength_foundations", "upper_lower_12"]
        case .glutes: ids = ["glute_focus", "lean_strong"]
        case .lean: ids = ["lean_strong", "busy_week", "dumbbells_only"]
        case .comeback: ids = ["first_steps", "busy_week"]
        case .general: ids = ["first_steps", "busy_week", "dumbbells_only", "lean_strong"]
        }
        if !ids.contains(p.id) { s += 4 }
        return s
    }
}
