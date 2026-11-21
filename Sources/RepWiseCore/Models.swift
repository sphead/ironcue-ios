// RepWise coach engine: shared models.
// Swift port of the Android app's Kotlin engine (com.repwise.app.engine / model).
// Keep behaviour identical: the same unit tests run on both platforms.

import Foundation

public enum Goal: String, CaseIterable, Codable, Sendable {
    case strength = "STRENGTH", hypertrophy = "HYPERTROPHY", endurance = "ENDURANCE"

    public var label: String {
        switch self {
        case .strength: return "Strength"
        case .hypertrophy: return "Build muscle"
        case .endurance: return "Endurance"
        }
    }

    public var blurb: String {
        switch self {
        case .strength: return "Heavier weights, 3–6 reps on big lifts"
        case .hypertrophy: return "Moderate weights, 6–15 reps"
        case .endurance: return "Lighter weights, 12–20 reps"
        }
    }
}

public enum Experience: String, CaseIterable, Codable, Sendable {
    case beginner = "BEGINNER", intermediate = "INTERMEDIATE", advanced = "ADVANCED"

    public var label: String {
        switch self {
        case .beginner: return "Beginner"
        case .intermediate: return "Intermediate"
        case .advanced: return "Advanced"
        }
    }

    public var blurb: String {
        switch self {
        case .beginner: return "Less than 1 year of consistent lifting"
        case .intermediate: return "1–3 years"
        case .advanced: return "3+ years"
        }
    }
}

public enum Equipment: String, CaseIterable, Codable, Sendable {
    case fullGym = "FULL_GYM", dumbbells = "DUMBBELLS", bodyweight = "BODYWEIGHT"

    public var label: String {
        switch self {
        case .fullGym: return "Full gym"
        case .dumbbells: return "Dumbbells only"
        case .bodyweight: return "Bodyweight only"
        }
    }

    public var blurb: String {
        switch self {
        case .fullGym: return "Barbells, dumbbells, machines, cables"
        case .dumbbells: return "Home setup with adjustable dumbbells"
        case .bodyweight: return "No equipment (a pull-up bar helps)"
        }
    }

    public func allows(_ type: EquipType) -> Bool {
        switch self {
        case .fullGym: return true
        case .dumbbells: return type == .dumbbell || type == .bodyweight
        case .bodyweight: return type == .bodyweight
        }
    }
}

public enum EquipType: String, CaseIterable, Codable, Sendable {
    case barbell = "BARBELL", dumbbell = "DUMBBELL", machine = "MACHINE", cable = "CABLE", bodyweight = "BODYWEIGHT"

    public var label: String { String(rawValue.prefix(1)) + rawValue.dropFirst().lowercased() }
}

public enum Muscle: String, CaseIterable, Codable, Sendable {
    case chest = "CHEST", back = "BACK", quads = "QUADS", hamstrings = "HAMSTRINGS", glutes = "GLUTES"
    case shoulders = "SHOULDERS", biceps = "BICEPS", triceps = "TRICEPS", core = "CORE"

    public var label: String {
        switch self {
        case .chest: return "Chest"
        case .back: return "Back"
        case .quads: return "Quads"
        case .hamstrings: return "Hamstrings"
        case .glutes: return "Glutes"
        case .shoulders: return "Shoulders"
        case .biceps: return "Biceps"
        case .triceps: return "Triceps"
        case .core: return "Core"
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
        case .shoulder: return "Shoulder"
        case .elbow: return "Elbow"
        case .wrist: return "Wrist"
        case .lowerBack: return "Lower back"
        case .hip: return "Hip"
        case .knee: return "Knee"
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

    public var label: String {
        switch self {
        case .horizontalPush: return "Horizontal press"
        case .verticalPush: return "Overhead press"
        case .fly: return "Chest fly"
        case .horizontalPull: return "Row"
        case .verticalPull: return "Vertical pull"
        case .squat: return "Squat"
        case .lunge: return "Lunge"
        case .hinge: return "Hinge"
        case .hipThrust: return "Hip thrust"
        case .gluteIso: return "Glute isolation"
        case .kneeExtension: return "Knee extension"
        case .kneeFlexion: return "Leg curl"
        case .lateralRaise: return "Lateral raise"
        case .rearDelt: return "Rear delt"
        case .curl: return "Curl"
        case .triceps: return "Triceps"
        case .coreFlexion: return "Core flexion"
        case .coreStability: return "Core stability"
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

    public init(
        id: Int64, name: String, muscle: Muscle, equipType: EquipType, isCompound: Bool, incrementKg: Double,
        pattern: Pattern? = nil, loadFactor: Double?? = nil, stress: Set<Joint> = []
    ) {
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

    public init(
        minutes: Int? = nil, feelingOff: Bool = false, avoid: Set<Joint> = [], swaps: [Int64: Int64] = [:],
        loadAdjust: [Int64: Int] = [:], starting: StartingEstimates? = nil, block: BlockStatus? = nil
    ) {
        self.block = block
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
        case .fullBody: return "Full body"
        case .upper: return "Upper"
        case .lower: return "Lower"
        case .push: return "Push"
        case .pull: return "Pull"
        case .legs: return "Legs"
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
}
