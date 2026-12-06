// Ironcue coach engine: shared models.
// Swift port of the Android app's Kotlin engine (com.repwise.app.engine / model).
// Keep behaviour identical: the same unit tests run on both platforms.

import Foundation

public enum Goal: String, CaseIterable, Codable, Sendable {
    case strength = "STRENGTH", hypertrophy = "HYPERTROPHY", endurance = "ENDURANCE"

    public var label: String {
        switch self {
        case .strength: return tr("Strength")
        case .hypertrophy: return tr("Build muscle")
        case .endurance: return tr("Endurance")
        }
    }

    public var blurb: String {
        switch self {
        case .strength: return tr("Heavier weights, 3–6 reps on big lifts")
        case .hypertrophy: return tr("Moderate weights, 6–15 reps")
        case .endurance: return tr("Lighter weights, 12–20 reps")
        }
    }
}

public enum Experience: String, CaseIterable, Codable, Sendable {
    case beginner = "BEGINNER", intermediate = "INTERMEDIATE", advanced = "ADVANCED"

    public var label: String {
        switch self {
        case .beginner: return tr("Beginner")
        case .intermediate: return tr("Intermediate")
        case .advanced: return tr("Advanced")
        }
    }

    public var blurb: String {
        switch self {
        case .beginner: return tr("Less than 1 year of consistent lifting")
        case .intermediate: return tr("1–3 years")
        case .advanced: return tr("3+ years")
        }
    }
}

public enum Equipment: String, CaseIterable, Codable, Sendable {
    case fullGym = "FULL_GYM", dumbbells = "DUMBBELLS", bodyweight = "BODYWEIGHT"

    public var label: String {
        switch self {
        case .fullGym: return tr("Full gym")
        case .dumbbells: return tr("Dumbbells only")
        case .bodyweight: return tr("Bodyweight only")
        }
    }

    public var blurb: String {
        switch self {
        case .fullGym: return tr("Barbells, dumbbells, machines, cables")
        case .dumbbells: return tr("Home setup with adjustable dumbbells")
        case .bodyweight: return tr("No equipment (a pull-up bar helps)")
        }
    }

    public func allows(_ type: EquipType) -> Bool {
        switch self {
        case .fullGym: return true
        case .dumbbells: return type == .dumbbell || type == .bodyweight
        case .bodyweight: return type == .bodyweight
        }
    }

    /// Whether this setup has the kind of equipment (strict: a dumbbell home setup has no kettlebells or bands).
    public func allowsGear(_ g: Gear) -> Bool {
        switch self {
        case .fullGym: return true
        case .dumbbells: return g == .dumbbell || g == .bodyweight
        case .bodyweight: return g == .bodyweight
        }
    }
}

/// Finer equipment kind, for the exercise filters and "My gym" (EquipType drives the coach's loading rules).
public enum Gear: String, CaseIterable, Codable, Sendable {
    case barbell = "BARBELL", ezBar = "EZ_BAR", dumbbell = "DUMBBELL", kettlebell = "KETTLEBELL", machine = "MACHINE"
    case smith = "SMITH", cable = "CABLE", bodyweight = "BODYWEIGHT", band = "BAND"

    public var label: String {
        switch self {
        case .barbell: return tr("Barbell")
        case .ezBar: return tr("EZ bar")
        case .dumbbell: return tr("Dumbbell")
        case .kettlebell: return tr("Kettlebell")
        case .machine: return tr("Machine")
        case .smith: return tr("Smith machine")
        case .cable: return tr("Cable")
        case .bodyweight: return tr("Bodyweight")
        case .band: return tr("Band")
        }
    }

    public static func of(_ type: EquipType) -> Gear {
        switch type {
        case .barbell: return .barbell
        case .dumbbell: return .dumbbell
        case .machine: return .machine
        case .cable: return .cable
        case .bodyweight: return .bodyweight
        }
    }
}

public enum EquipType: String, CaseIterable, Codable, Sendable {
    case barbell = "BARBELL", dumbbell = "DUMBBELL", machine = "MACHINE", cable = "CABLE", bodyweight = "BODYWEIGHT"

    public var label: String { tr(String(rawValue.prefix(1)) + rawValue.dropFirst().lowercased()) }
}

public enum Muscle: String, CaseIterable, Codable, Sendable {
    case chest = "CHEST", back = "BACK", quads = "QUADS", hamstrings = "HAMSTRINGS", glutes = "GLUTES"
    case shoulders = "SHOULDERS", biceps = "BICEPS", triceps = "TRICEPS", core = "CORE", calves = "CALVES"

    public var label: String {
        switch self {
        case .chest: return tr("Chest")
        case .back: return tr("Back")
        case .quads: return tr("Quads")
        case .hamstrings: return tr("Hamstrings")
        case .glutes: return tr("Glutes")
        case .shoulders: return tr("Shoulders")
        case .biceps: return tr("Biceps")
        case .triceps: return tr("Triceps")
        case .core: return tr("Core")
        case .calves: return tr("Calves")
        }
    }

    public var large: Bool {
        switch self {
        case .chest, .back, .quads, .hamstrings, .glutes: return true
        default: return false
        }
    }
}

public enum Joint: String, CaseIterable, Codable, Sendable {
    case shoulder = "SHOULDER", elbow = "ELBOW", wrist = "WRIST", lowerBack = "LOWER_BACK", hip = "HIP", knee = "KNEE"

    public var label: String {
        switch self {
        case .shoulder: return tr("Shoulder")
        case .elbow: return tr("Elbow")
        case .wrist: return tr("Wrist")
        case .lowerBack: return tr("Lower back")
        case .hip: return tr("Hip")
        case .knee: return tr("Knee")
        }
    }
}

/// Movement pattern: exercises with the same pattern are valid swaps for each other.
public enum Pattern: String, CaseIterable, Codable, Sendable {
    case horizontalPush = "HORIZONTAL_PUSH", verticalPush = "VERTICAL_PUSH", fly = "FLY"
    case horizontalPull = "HORIZONTAL_PULL", verticalPull = "VERTICAL_PULL"
    case squat = "SQUAT", lunge = "LUNGE", hinge = "HINGE", hipThrust = "HIP_THRUST", gluteIso = "GLUTE_ISO"
    case kneeExtension = "KNEE_EXTENSION", kneeFlexion = "KNEE_FLEXION"
    case lateralRaise = "LATERAL_RAISE", rearDelt = "REAR_DELT", curl = "CURL", triceps = "TRICEPS"
    case coreFlexion = "CORE_FLEXION", coreStability = "CORE_STABILITY"
    case calfRaise = "CALF_RAISE", shrug = "SHRUG", adduction = "ADDUCTION", frontRaise = "FRONT_RAISE"

    public var label: String {
        switch self {
        case .horizontalPush: return tr("Horizontal press")
        case .verticalPush: return tr("Overhead press")
        case .fly: return tr("Chest fly")
        case .horizontalPull: return tr("Row")
        case .verticalPull: return tr("Vertical pull")
        case .squat: return tr("Squat")
        case .lunge: return tr("Lunge")
        case .hinge: return tr("Hinge")
        case .hipThrust: return tr("Hip thrust")
        case .gluteIso: return tr("Glute isolation")
        case .kneeExtension: return tr("Knee extension")
        case .kneeFlexion: return tr("Leg curl")
        case .lateralRaise: return tr("Lateral raise")
        case .rearDelt: return tr("Rear delt")
        case .curl: return tr("Curl")
        case .triceps: return tr("Triceps")
        case .coreFlexion: return tr("Core flexion")
        case .coreStability: return tr("Core stability")
        case .calfRaise: return tr("Calf raise")
        case .shrug: return tr("Shrug")
        case .adduction: return tr("Hip adduction")
        case .frontRaise: return tr("Front raise")
        }
    }
}

public enum FeedbackKind: String, Codable, Sendable { case tooHeavy = "TOO_HEAVY", tooLight = "TOO_LIGHT" }

public struct ExerciseInfo: Hashable, Codable, Sendable, Identifiable {
    public var id: Int64
    public var name: String
    public var muscle: Muscle
    public var equipType: EquipType
    public var isCompound: Bool
    public var incrementKg: Double
    public var pattern: Pattern
    /// Typical load relative to the pattern's barbell reference; nil = bodyweight.
    public var loadFactor: Double?
    /// Joints that take meaningful load (used by "Avoid an area today").
    public var stress: Set<Joint>
    /// Finer equipment kind (filters, "My gym", swaps). Not stored: rebuilt from the library on load.
    public var gear: Gear
    /// Logged in seconds with no weight; the reps field holds the seconds. Not stored.
    public var timed: Bool = false
    /// One of the extra exercises: the coach doesn't pick it on its own (see ExerciseCatalog.isExtra). Not stored.
    public var extra: Bool = false
    /// Reps only, no weight (Dead Bug, crunches, band work). Not stored.
    public var repsOnly: Bool = false

    /// How a set is logged.
    public var kind: LoadKind {
        if timed { return .timed }
        if repsOnly { return .repsOnly }
        if equipType == .bodyweight && gear != .machine { return .bodyweightPlus }
        return .weighted
    }

    // Custom exercises are saved with these keys only (gear/timed/extra are derived), so old files still load.
    enum CodingKeys: String, CodingKey { case id, name, muscle, equipType, isCompound, incrementKg, pattern, loadFactor, stress }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        muscle = try c.decode(Muscle.self, forKey: .muscle)
        equipType = try c.decode(EquipType.self, forKey: .equipType)
        isCompound = try c.decode(Bool.self, forKey: .isCompound)
        incrementKg = try c.decode(Double.self, forKey: .incrementKg)
        pattern = try c.decode(Pattern.self, forKey: .pattern)
        loadFactor = try c.decodeIfPresent(Double.self, forKey: .loadFactor)
        stress = try c.decode(Set<Joint>.self, forKey: .stress)
        gear = Gear.of(equipType)
    }

    public init(
        id: Int64, name: String, muscle: Muscle, equipType: EquipType, isCompound: Bool, incrementKg: Double,
        pattern: Pattern? = nil, loadFactor: Double?? = nil, stress: Set<Joint> = [],
        gear: Gear? = nil, timed: Bool = false, extra: Bool = false, repsOnly: Bool = false
    ) {
        self.gear = gear ?? Gear.of(equipType)
        self.timed = timed
        self.extra = extra
        self.repsOnly = repsOnly
        self.id = id
        self.name = name
        self.muscle = muscle
        self.equipType = equipType
        self.isCompound = isCompound
        self.incrementKg = incrementKg
        self.pattern = pattern ?? defaultPattern(muscle)
        self.loadFactor = loadFactor ?? (equipType == .bodyweight ? nil : 1.0)
        self.stress = stress
    }
}

/// How a set is logged: weight × reps, bodyweight (+ optional weight) × reps, reps only, or seconds.
public enum LoadKind: Sendable { case weighted, bodyweightPlus, repsOnly, timed }

/// One logged set, plus what the coach had prescribed for it (if anything).
public struct SetLog: Hashable, Codable, Sendable {
    public var weightKg: Double
    public var reps: Int
    public var rir: Int?
    public var targetReps: Int?
    public var targetRir: Int?

    public init(_ weightKg: Double, _ reps: Int, _ rir: Int?, targetReps: Int? = nil, targetRir: Int? = nil) {
        self.weightKg = weightKg
        self.reps = reps
        self.rir = rir
        self.targetReps = targetReps
        self.targetRir = targetRir
    }
}

/// All completed sets of one exercise within one workout. Timestamps are epoch milliseconds.
public struct ExerciseSession: Hashable, Codable, Sendable {
    public var exerciseId: Int64
    public var timestamp: Int64
    public var sets: [SetLog]

    public init(exerciseId: Int64, timestamp: Int64, sets: [SetLog]) {
        self.exerciseId = exerciseId
        self.timestamp = timestamp
        self.sets = sets
    }
}

public struct Feedback: Hashable, Codable, Sendable {
    public var exerciseId: Int64
    public var kind: FeedbackKind
    public var at: Int64

    public init(exerciseId: Int64, kind: FeedbackKind, at: Int64) {
        self.exerciseId = exerciseId
        self.kind = kind
        self.at = at
    }
}

public struct CoachProfile: Hashable, Codable, Sendable {
    public var goal: Goal
    public var experience: Experience
    public var daysPerWeek: Int
    public var equipment: Equipment

    public init(goal: Goal, experience: Experience, daysPerWeek: Int, equipment: Equipment) {
        self.goal = goal
        self.experience = experience
        self.daysPerWeek = daysPerWeek
        self.equipment = equipment
    }
}

/// What the coach has learned about how this user responds to one lift.
public struct PersonalStats: Hashable, Sendable {
    public var exerciseId: Int64
    public var sessions: Int
    public var hitRate: Double?
    public var rirSurplus: Double?
    public var tooHeavy: Int
    public var tooLight: Int
    /// Weight increments added when progressing (1 = normal, 2 = fast responder).
    public var incrementSteps: Int
    /// Sessions at the top of the range required before adding weight (1 = normal, 2 = cautious).
    public var confirmSessions: Int
    public var summary: String
}

/// Per-session choices the user makes on the Coach screen.
public struct SessionOptions: Sendable {
    public var minutes: Int?
    public var feelingOff: Bool
    /// Body areas to avoid THIS session only ("Avoid an area today"). Never stored.
    public var avoid: Set<Joint>
    /// exerciseId → replacement exerciseId
    public var swaps: [Int64: Int64]
    /// exerciseId → load change in increments (negative = lighter)
    public var loadAdjust: [Int64: Int]
    /// Model-predicted starting strength (nil = ask the user to pick first weights).
    public var starting: StartingEstimates?
    /// Current program-block week, if the user is running a program.
    public var block: BlockStatus?
    /// Synced program with a partner: today's day type comes from the shared schedule.
    public var forcedDay: DayType?
    /// Partner's name, for the coach note.
    public var syncedWith: String?
    /// Today's workout from the Ironcue program you follow (overrides the coach's own day and exercise choice).
    public var programDay: ProgramDayPlan?

    public init(
        minutes: Int? = nil, feelingOff: Bool = false, avoid: Set<Joint> = [], swaps: [Int64: Int64] = [:],
        loadAdjust: [Int64: Int] = [:], starting: StartingEstimates? = nil, block: BlockStatus? = nil,
        forcedDay: DayType? = nil, syncedWith: String? = nil, programDay: ProgramDayPlan? = nil
    ) {
        self.programDay = programDay
        self.block = block
        self.forcedDay = forcedDay
        self.syncedWith = syncedWith
        self.minutes = minutes
        self.feelingOff = feelingOff
        self.avoid = avoid
        self.swaps = swaps
        self.loadAdjust = loadAdjust
        self.starting = starting
    }
}

/// weightKg == nil means "no data yet, user picks a starting weight".
public struct PlannedSet: Hashable, Codable, Sendable {
    public var weightKg: Double?
    public var reps: Int
    public var rir: Int

    public init(_ weightKg: Double?, _ reps: Int, _ rir: Int) {
        self.weightKg = weightKg
        self.reps = reps
        self.rir = rir
    }
}

public struct PlannedExercise: Hashable, Sendable, Identifiable {
    public var id: Int64 { exercise.id }
    public var exercise: ExerciseInfo
    public var sets: [PlannedSet]
    public var reason: String
    /// Extra lines shown when the user taps "Why?".
    public var details: [String] = []
    /// Exercises sharing a group number are done back-to-back as a superset.
    public var supersetGroup: Int? = nil
    /// Main lift of the session (kept when trimming for time).
    public var primary: Bool = false
    /// Planned working weight minus last session's top weight (nil = no comparison).
    public var deltaKg: Double? = nil

    public init(
        _ exercise: ExerciseInfo, _ sets: [PlannedSet], _ reason: String, details: [String] = [],
        supersetGroup: Int? = nil, primary: Bool = false, deltaKg: Double? = nil
    ) {
        self.exercise = exercise
        self.sets = sets
        self.reason = reason
        self.details = details
        self.supersetGroup = supersetGroup
        self.primary = primary
        self.deltaKg = deltaKg
    }
}

public enum DayType: String, CaseIterable, Sendable {
    case fullBody, upper, lower, push, pull, legs

    public var label: String {
        switch self {
        case .fullBody: return tr("Full body")
        case .upper: return tr("Upper")
        case .lower: return tr("Lower")
        case .push: return tr("Push")
        case .pull: return tr("Pull")
        case .legs: return tr("Legs")
        }
    }

    public var muscles: [Muscle] {
        switch self {
        case .fullBody: return [.quads, .chest, .back, .hamstrings, .shoulders, .core]
        case .upper: return [.chest, .back, .shoulders, .biceps, .triceps]
        case .lower: return [.quads, .hamstrings, .glutes, .core]
        case .push: return [.chest, .shoulders, .triceps]
        case .pull: return [.back, .biceps, .core]
        case .legs: return [.quads, .hamstrings, .glutes, .core]
        }
    }

    public var doubled: Set<Muscle> {
        switch self {
        case .fullBody: return []
        case .upper: return [.chest, .back]
        case .lower: return [.quads]
        case .push: return [.chest, .shoulders]
        case .pull: return [.back]
        case .legs: return [.quads, .hamstrings]
        }
    }
}

public struct WorkoutPlan: Sendable {
    public var day: DayType
    public var readinessPct: Int
    public var items: [PlannedExercise]
    public var notes: [String]
    public var estimatedMinutes: Int
    /// Set when today's workout comes from an Ironcue program.
    public var program: ProgramDayPlan? = nil

    /// "Push day", or the program day's own name ("Upper A").
    public var title: String { program?.day.title ?? tr("{0} day", day.label) }
}
