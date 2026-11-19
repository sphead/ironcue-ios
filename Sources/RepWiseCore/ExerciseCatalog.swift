// Exercise library and coaching metadata. Generated from the Android sources
// (ExerciseCatalog.kt, SeedExercises.kt) so both platforms use identical data.

import Foundation

/// Coaching metadata for each exercise.
/// loadFactor: typical working load relative to the pattern's reference lift (barbell = 1.0); dumbbells are PER DUMBBELL;
/// nil = bodyweight (no load conversion). stress: joints that take meaningful load.
public struct CatalogEntry: Sendable {
    public var pattern: Pattern
    public var loadFactor: Double?
    public var stress: Set<Joint>
}

public func defaultPattern(_ m: Muscle) -> Pattern {
    switch m {
    case .chest: return .horizontalPush
    case .back: return .horizontalPull
    case .quads: return .squat
    case .hamstrings: return .hinge
    case .glutes: return .hipThrust
    case .shoulders: return .verticalPush
    case .biceps: return .curl
    case .triceps: return .triceps
    case .core: return .coreStability
    }
}

public enum ExerciseCatalog {
    public static let byName: [String: CatalogEntry] = [
        "Barbell Bench Press": CatalogEntry(pattern: .horizontalPush, loadFactor: 1.0, stress: [.shoulder, .elbow, .wrist]),
        "Incline Dumbbell Press": CatalogEntry(pattern: .horizontalPush, loadFactor: 0.35, stress: [.shoulder, .elbow]),
        "Dumbbell Bench Press": CatalogEntry(pattern: .horizontalPush, loadFactor: 0.40, stress: [.shoulder, .elbow]),
        "Machine Chest Press": CatalogEntry(pattern: .horizontalPush, loadFactor: 0.90, stress: [.shoulder, .elbow]),
        "Push-Up": CatalogEntry(pattern: .horizontalPush, loadFactor: nil, stress: [.shoulder, .elbow, .wrist]),
        "Cable Fly": CatalogEntry(pattern: .fly, loadFactor: 1.0, stress: [.shoulder]),
        "Dumbbell Fly": CatalogEntry(pattern: .fly, loadFactor: 1.0, stress: [.shoulder]),
        "Barbell Row": CatalogEntry(pattern: .horizontalPull, loadFactor: 1.0, stress: [.lowerBack, .elbow]),
        "Seated Cable Row": CatalogEntry(pattern: .horizontalPull, loadFactor: 1.0, stress: [.elbow]),
        "One-Arm Dumbbell Row": CatalogEntry(pattern: .horizontalPull, loadFactor: 0.45, stress: [.elbow]),
        "Inverted Row": CatalogEntry(pattern: .horizontalPull, loadFactor: nil, stress: [.elbow]),
        "Lat Pulldown": CatalogEntry(pattern: .verticalPull, loadFactor: 1.0, stress: [.shoulder, .elbow]),
        "Pull-Up": CatalogEntry(pattern: .verticalPull, loadFactor: nil, stress: [.shoulder, .elbow]),
        "Chin-Up": CatalogEntry(pattern: .verticalPull, loadFactor: nil, stress: [.shoulder, .elbow]),
        "Back Squat": CatalogEntry(pattern: .squat, loadFactor: 1.0, stress: [.knee, .hip, .lowerBack]),
        "Leg Press": CatalogEntry(pattern: .squat, loadFactor: 2.0, stress: [.knee, .hip]),
        "Goblet Squat": CatalogEntry(pattern: .squat, loadFactor: 0.35, stress: [.knee, .hip]),
        "Bodyweight Squat": CatalogEntry(pattern: .squat, loadFactor: nil, stress: [.knee]),
        "Bulgarian Split Squat": CatalogEntry(pattern: .lunge, loadFactor: 1.0, stress: [.knee, .hip]),
        "Reverse Lunge": CatalogEntry(pattern: .lunge, loadFactor: nil, stress: [.knee, .hip]),
        "Leg Extension": CatalogEntry(pattern: .kneeExtension, loadFactor: 1.0, stress: [.knee]),
        "Romanian Deadlift": CatalogEntry(pattern: .hinge, loadFactor: 1.0, stress: [.lowerBack, .hip]),
        "Dumbbell Romanian Deadlift": CatalogEntry(pattern: .hinge, loadFactor: 0.40, stress: [.lowerBack, .hip]),
        "Lying Leg Curl": CatalogEntry(pattern: .kneeFlexion, loadFactor: 1.0, stress: [.knee]),
        "Seated Leg Curl": CatalogEntry(pattern: .kneeFlexion, loadFactor: 1.1, stress: [.knee]),
        "Sliding Leg Curl": CatalogEntry(pattern: .kneeFlexion, loadFactor: nil, stress: [.knee]),
        "Barbell Hip Thrust": CatalogEntry(pattern: .hipThrust, loadFactor: 1.0, stress: [.hip]),
        "Dumbbell Hip Thrust": CatalogEntry(pattern: .hipThrust, loadFactor: 0.40, stress: [.hip]),
        "Glute Bridge": CatalogEntry(pattern: .hipThrust, loadFactor: nil, stress: []),
        "Cable Kickback": CatalogEntry(pattern: .gluteIso, loadFactor: 1.0, stress: [.hip]),
        "Overhead Press": CatalogEntry(pattern: .verticalPush, loadFactor: 1.0, stress: [.shoulder, .elbow, .lowerBack]),
        "Seated Dumbbell Shoulder Press": CatalogEntry(pattern: .verticalPush, loadFactor: 0.40, stress: [.shoulder, .elbow]),
        "Pike Push-Up": CatalogEntry(pattern: .verticalPush, loadFactor: nil, stress: [.shoulder, .wrist]),
        "Dumbbell Lateral Raise": CatalogEntry(pattern: .lateralRaise, loadFactor: 1.0, stress: [.shoulder]),
        "Cable Lateral Raise": CatalogEntry(pattern: .lateralRaise, loadFactor: 0.7, stress: [.shoulder]),
        "Face Pull": CatalogEntry(pattern: .rearDelt, loadFactor: 1.0, stress: []),
        "Barbell Curl": CatalogEntry(pattern: .curl, loadFactor: 1.0, stress: [.elbow, .wrist]),
        "Dumbbell Curl": CatalogEntry(pattern: .curl, loadFactor: 0.45, stress: [.elbow]),
        "Hammer Curl": CatalogEntry(pattern: .curl, loadFactor: 0.50, stress: [.elbow]),
        "Cable Curl": CatalogEntry(pattern: .curl, loadFactor: 0.90, stress: [.elbow]),
        "Close-Grip Bench Press": CatalogEntry(pattern: .triceps, loadFactor: 1.0, stress: [.shoulder, .elbow, .wrist]),
        "Cable Pushdown": CatalogEntry(pattern: .triceps, loadFactor: 0.45, stress: [.elbow]),
        "Overhead Dumbbell Extension": CatalogEntry(pattern: .triceps, loadFactor: 0.30, stress: [.elbow, .shoulder]),
        "Dips": CatalogEntry(pattern: .triceps, loadFactor: nil, stress: [.shoulder, .elbow]),
        "Diamond Push-Up": CatalogEntry(pattern: .triceps, loadFactor: nil, stress: [.elbow, .wrist]),
        "Cable Crunch": CatalogEntry(pattern: .coreFlexion, loadFactor: 1.0, stress: []),
        "Hanging Leg Raise": CatalogEntry(pattern: .coreFlexion, loadFactor: nil, stress: [.shoulder]),
        "Ab Wheel Rollout": CatalogEntry(pattern: .coreStability, loadFactor: nil, stress: [.lowerBack, .shoulder]),
        "Dead Bug": CatalogEntry(pattern: .coreStability, loadFactor: nil, stress: []),
    ]

    public static func lookup(_ name: String, _ muscle: Muscle) -> CatalogEntry {
        byName[name] ?? CatalogEntry(pattern: defaultPattern(muscle), loadFactor: 1.0, stress: [])
    }

    /// The built-in exercise list (name, muscle, equipment, compound), in the same order as Android.
    public static let seed: [(String, Muscle, EquipType, Bool)] = [
        ("Barbell Bench Press", .chest, .barbell, true),
        ("Incline Dumbbell Press", .chest, .dumbbell, true),
        ("Dumbbell Bench Press", .chest, .dumbbell, true),
        ("Machine Chest Press", .chest, .machine, true),
        ("Cable Fly", .chest, .cable, false),
        ("Dumbbell Fly", .chest, .dumbbell, false),
        ("Push-Up", .chest, .bodyweight, true),
        ("Barbell Row", .back, .barbell, true),
        ("Lat Pulldown", .back, .cable, true),
        ("Seated Cable Row", .back, .cable, true),
        ("One-Arm Dumbbell Row", .back, .dumbbell, true),
        ("Pull-Up", .back, .bodyweight, true),
        ("Chin-Up", .back, .bodyweight, true),
        ("Inverted Row", .back, .bodyweight, true),
        ("Back Squat", .quads, .barbell, true),
        ("Leg Press", .quads, .machine, true),
        ("Goblet Squat", .quads, .dumbbell, true),
        ("Bulgarian Split Squat", .quads, .dumbbell, true),
        ("Leg Extension", .quads, .machine, false),
        ("Bodyweight Squat", .quads, .bodyweight, true),
        ("Reverse Lunge", .quads, .bodyweight, true),
        ("Romanian Deadlift", .hamstrings, .barbell, true),
        ("Dumbbell Romanian Deadlift", .hamstrings, .dumbbell, true),
        ("Lying Leg Curl", .hamstrings, .machine, false),
        ("Seated Leg Curl", .hamstrings, .machine, false),
        ("Sliding Leg Curl", .hamstrings, .bodyweight, false),
        ("Barbell Hip Thrust", .glutes, .barbell, true),
        ("Dumbbell Hip Thrust", .glutes, .dumbbell, true),
        ("Glute Bridge", .glutes, .bodyweight, true),
        ("Cable Kickback", .glutes, .cable, false),
        ("Overhead Press", .shoulders, .barbell, true),
        ("Seated Dumbbell Shoulder Press", .shoulders, .dumbbell, true),
        ("Dumbbell Lateral Raise", .shoulders, .dumbbell, false),
        ("Cable Lateral Raise", .shoulders, .cable, false),
        ("Face Pull", .shoulders, .cable, false),
        ("Pike Push-Up", .shoulders, .bodyweight, true),
        ("Barbell Curl", .biceps, .barbell, false),
        ("Dumbbell Curl", .biceps, .dumbbell, false),
        ("Hammer Curl", .biceps, .dumbbell, false),
        ("Cable Curl", .biceps, .cable, false),
        ("Close-Grip Bench Press", .triceps, .barbell, true),
        ("Cable Pushdown", .triceps, .cable, false),
        ("Overhead Dumbbell Extension", .triceps, .dumbbell, false),
        ("Dips", .triceps, .bodyweight, true),
        ("Diamond Push-Up", .triceps, .bodyweight, false),
        ("Cable Crunch", .core, .cable, false),
        ("Hanging Leg Raise", .core, .bodyweight, false),
        ("Ab Wheel Rollout", .core, .bodyweight, false),
        ("Dead Bug", .core, .bodyweight, false),
    ]

    public static func increment(for type: EquipType) -> Double {
        switch type {
        case .barbell: return 2.5
        case .dumbbell: return 2.0
        case .machine, .cable: return 2.5
        case .bodyweight: return 2.5 // only used once the user adds external load
        }
    }

    /// The full library as engine-ready exercises, ids 1...n in seed order.
    public static func library() -> [ExerciseInfo] {
        seed.enumerated().map { i, s in
            let meta = lookup(s.0, s.1)
            return ExerciseInfo(
                id: Int64(i + 1), name: s.0, muscle: s.1, equipType: s.2, isCompound: s.3,
                incrementKg: increment(for: s.2), pattern: meta.pattern, loadFactor: .some(meta.loadFactor), stress: meta.stress
            )
        }
    }
}
