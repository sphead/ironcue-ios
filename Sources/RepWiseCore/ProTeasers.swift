import Foundation

/// Personal "unlock" lines for free users, built from their own training data.
/// They name what's waiting (which lift, which milestone, how many workouts) but not the answer itself.
/// Same rules as Android ProTeasers.kt.
public enum ProTeasers {
    /// "Your Back Squat forecast is ready: unlock to see when you'll hit 100 kg."
    public static func forecast(_ stats: StatsState) -> String? {
        guard let ex = stats.tracked.first(where: { e in
            guard let f = stats.forecasts[e.id] else { return false }
            return f.milestone != nil && f.etaMillis != nil && !f.flat
        }), let m = stats.forecasts[ex.id]?.milestone else { return nil }
        return tr("Your {0} forecast is ready: unlock to see when you'll hit {1}.", ex.name, Units.w(m))
    }

    /// "Your November recap is ready: 9 workouts so far. Unlock to see your records and biggest gains."
    public static func recap(_ recap: MonthlyRecap?, month: String) -> String? {
        guard let r = recap, r.workouts > 0 else { return nil }
        return tr("Your {0} recap is ready: {1} workouts so far. Unlock to see your records and biggest gains.", month, r.workouts)
    }
}
