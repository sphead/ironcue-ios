import Foundation

public enum BaseLift: String, CaseIterable, Sendable { case squat, bench, deadlift }

/// Predicted one-rep maxes (kg) for the three base lifts, already scaled from "competition lifter" to "gym-goer".
public struct StartingEstimates: Sendable, Equatable {
    public var e1rmKg: [BaseLift: Double]
    public init(_ e1rmKg: [BaseLift: Double]) { self.e1rmKg = e1rmKg }
}

/// The on-device starting-weight model (OpenPowerlifting, quantile q = 0.30) as plain math.
public enum StartingWeightModel {
    /// Raw competition-lifter maxes [squat, bench, deadlift] in kg.
    public static func predict(isMale: Bool, age: Int, bodyweightKg: Double, experience: Experience) -> [Double] {
        let m = StartingWeightModelWeights.self
        let x: [Double] = [
            isMale ? 1 : 0,
            min(max(Double(age), 16), 75),
            min(max(bodyweightKg, 40), 180),
            Double(StartingWeights.experienceIndex(experience)),
        ]
        var h = (0..<4).map { (x[$0] - m.mean[$0]) / m.std[$0] }
        h = dense(h, m.w1, m.b1).map { max($0, 0) }
        h = dense(h, m.w2, m.b2).map { max($0, 0) }
        return dense(h, m.w3, m.b3).map { exp($0) }
    }

    /// Gym-goer estimates for a profile, or nil when sex, age or bodyweight is missing.
    public static func estimate(sex: String?, age: Int?, bodyweightKg: Double?, experience: Experience) -> StartingEstimates? {
        guard let sex, sex == "M" || sex == "F", let age, let bodyweightKg else { return nil }
        let raw = predict(isMale: sex == "M", age: age, bodyweightKg: bodyweightKg, experience: experience)
        let scale = StartingWeights.populationScale(experience)
        return StartingEstimates([.squat: raw[0] * scale, .bench: raw[1] * scale, .deadlift: raw[2] * scale])
    }

    /// h · W + b with W stored as [in][out].
    private static func dense(_ h: [Double], _ w: [[Double]], _ b: [Double]) -> [Double] {
        var out = b
        for j in 0..<b.count {
            var s: Double = 0
            for i in 0..<h.count { s += h[i] * w[i][j] }
            out[j] += s
        }
        return out
    }
}

/// Turns base-lift estimates into a conservative first working weight for any exercise.
/// base max → pattern ratio → equipment load factor → working weight for target reps (inverse Epley)
/// → 25% safety margin, rounded DOWN (careful first weights). Only used for the first session of an exercise.
public enum StartingWeights {
    public static func populationScale(_ exp: Experience) -> Double {
        switch exp {
        case .beginner: return 0.55
        case .intermediate: return 0.75
        case .advanced: return 0.90
        }
    }

    public static func experienceIndex(_ exp: Experience) -> Int {
        switch exp {
        case .beginner: return 0
        case .intermediate: return 1
        case .advanced: return 2
        }
    }

    static let safety = 0.75

    static let patternRatio: [Pattern: (BaseLift, Double)] = [
        .horizontalPush: (.bench, 1.00),
        .verticalPush: (.bench, 0.65),
        .triceps: (.bench, 0.85),
        .fly: (.bench, 0.25),
        .lateralRaise: (.bench, 0.12),
        .rearDelt: (.bench, 0.30),
        .curl: (.bench, 0.45),
        .horizontalPull: (.bench, 0.90),
        .verticalPull: (.bench, 0.90),
        .squat: (.squat, 1.00),
        .lunge: (.squat, 0.25),
        .kneeExtension: (.squat, 0.50),
        .hipThrust: (.squat, 1.10),
        .gluteIso: (.squat, 0.15),
        .hinge: (.deadlift, 0.75),
        .kneeFlexion: (.deadlift, 0.30),
        .coreFlexion: (.deadlift, 0.30),
        .calfRaise: (.squat, 0.60),
        .shrug: (.deadlift, 0.55),
        .adduction: (.squat, 0.30),
        .frontRaise: (.bench, 0.12),
    ]

    /// First working weight in kg for `reps` with `rir` in reserve, or nil if no estimate applies.
    public static func forExercise(_ ex: ExerciseInfo, _ est: StartingEstimates?, reps: Int, rir: Int) -> Double? {
        guard let est, ex.equipType != .bodyweight,
              let (lift, ratio) = patternRatio[ex.pattern],
              let base = est.e1rmKg[lift],
              let factor = ex.loadFactor else { return nil }
        let exerciseMax = base * ratio * factor
        let working = exerciseMax / (1.0 + Double(reps + rir) / 30.0) * safety
        let step = ProgressionEngine.stepOf(ex)
        let rounded = (working / step).rounded(.down) * step
        // A barbell can't go below the empty bar (20 kg / 45 lb).
        if ex.equipType == .barbell { return max(rounded, Units.lbs ? 45 * Units.kgPerLb : 20.0) }
        return rounded >= step ? rounded : nil
    }
}
