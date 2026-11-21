import Foundation

/// On-device personal learning: per lift, hit rate on prescribed reps, RIR surplus and
/// "too heavy / too light" taps (30 days) tune two knobs used by the progression engine.
public enum PersonalModel {
    static let dayMs: Int64 = 24 * 3_600_000
    static let window = 6

    public static func compute(history: [Int64: [ExerciseSession]], feedback: [Feedback], now: Int64) -> [Int64: PersonalStats] {
        let recent = Dictionary(grouping: feedback.filter { now - $0.at <= 30 * dayMs }, by: { $0.exerciseId })
        let ids = Set(history.keys).union(recent.keys)
        var out: [Int64: PersonalStats] = [:]
        for id in ids { out[id] = statsFor(exerciseId: id, sessions: history[id] ?? [], feedback: recent[id] ?? []) }
        return out
    }

    public static func statsFor(exerciseId: Int64, sessions: [ExerciseSession], feedback: [Feedback]) -> PersonalStats {
        let coached = Array(
            sessions.filter { s in s.sets.contains { $0.targetReps != nil } }
                .sorted { $0.timestamp > $1.timestamp }
                .prefix(window)
        )
        let n = coached.count
        let hitRate: Double? = n == 0 ? nil : Double(coached.filter { s in
            s.sets.filter { $0.targetReps != nil }.allSatisfy { $0.reps >= ($0.targetReps ?? 0) }
        }.count) / Double(n)
        let surplusValues: [Double] = coached.flatMap { s in
            s.sets.compactMap { set -> Double? in
                guard let rir = set.rir, let target = set.targetRir else { return nil }
                return Double(rir - target)
            }
        }
        let surplus: Double? = surplusValues.isEmpty ? nil : surplusValues.reduce(0, +) / Double(surplusValues.count)
        let tooHeavy = feedback.filter { $0.kind == .tooHeavy }.count
        let tooLight = feedback.filter { $0.kind == .tooLight }.count

        let fast = (n >= 3 && (hitRate ?? 0) >= 0.85 && (surplus ?? 0) >= 1.0) || tooLight >= 2
        let cautious = (n >= 3 && (hitRate ?? 1) < 0.6) || tooHeavy >= 2
        let confirm = cautious ? 2 : 1
        let steps = (fast && !cautious) ? 2 : 1

        var summary = ""
        if n == 0 && tooHeavy == 0 && tooLight == 0 {
            summary = tr("Still learning how you respond to this lift.")
        } else {
            if let hitRate {
                summary += tr("You hit your targets {0}% of the time here (last {1} coached sessions)", Int((hitRate * 100).rounded()), n)
                if let surplus { summary += tr(", with {0} reps in reserve vs target", Fmt.signedOneDecimal(surplus)) }
                summary += ". "
            }
            if tooHeavy > 0 || tooLight > 0 {
                summary += tr("Feedback (30 days): {0}× too heavy, {1}× too light. ", tooHeavy, tooLight)
            }
            if steps == 2 {
                summary += tr("You progress fast on this lift, so weight jumps are doubled.")
            } else if confirm == 2 {
                summary += tr("Jumps have been tough, so the coach confirms the top of the range twice before adding weight.")
            } else {
                summary += tr("Progressing at the standard rate.")
            }
            summary = summary.trimmingCharacters(in: .whitespaces)
        }
        return PersonalStats(
            exerciseId: exerciseId, sessions: n, hitRate: hitRate, rirSurplus: surplus, tooHeavy: tooHeavy,
            tooLight: tooLight, incrementSteps: steps, confirmSessions: confirm, summary: summary
        )
    }
}
