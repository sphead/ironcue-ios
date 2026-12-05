import SwiftUI
import RepWiseCore

/// Account → Apple Health: off by default; turning it on shows Apple's permission sheet.
struct AppleHealthRows: View {
    @State private var on = HealthSync.enabled && HealthSync.canSaveWorkouts
    @State private var message: String?
    @Environment(\.openURL) private var openURL

    var body: some View {
        if HealthSync.available {
            Toggle(isOn: Binding(get: { on }, set: { want in
                if !want { HealthSync.enabled = false; on = false; message = nil; return }
                Task {
                    _ = await HealthSync.requestAccess()
                    let ok = HealthSync.canSaveWorkouts
                    HealthSync.enabled = ok
                    on = ok
                    message = ok ? tr("Connected. New workouts and bodyweight entries will be saved to Apple Health.")
                                 : tr("Apple Health access wasn't allowed. You can change it in the Health app under Sharing → Apps → Ironcue.")
                }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Save my workouts")).font(Typo.body).foregroundStyle(Brand.ink)
                    Text(tr("Strength workouts and bodyweight, to Apple Health")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            if let message { Text(message).font(Typo.small).foregroundStyle(Brand.muted) }
        } else {
            Text(tr("Apple Health isn't available on this device.")).font(Typo.small).foregroundStyle(Brand.muted)
        }
    }
}

/// Account → Health: "Count runs and rides" and this week's runs and rides from Apple Health (time and distance only;
/// they count toward the crew goal).
struct CardioRows: View {
    @Environment(PartnerModel.self) private var pm
    @State private var on = HealthSync.cardioEnabled
    @State private var week: [HealthSync.Cardio]?

    var body: some View {
        if HealthSync.available {
            Toggle(isOn: Binding(get: { on }, set: { want in
                if !want { HealthSync.cardioEnabled = false; on = false; return }
                Task {
                    let ok = await HealthSync.requestCardioAccess()
                    HealthSync.cardioEnabled = ok
                    on = ok
                }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Count runs and rides")).font(Typo.body).foregroundStyle(Brand.ink)
                    Text(tr("They count toward your crew goal. Time and distance only.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            .task(id: on) {
                guard on else { week = nil; return }
                await syncCardio(pm)
                var cal = Calendar(identifier: .iso8601)
                cal.timeZone = .current
                let monday = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date().addingTimeInterval(-7 * 86_400)
                week = await HealthSync.readCardio(since: monday).sorted { $0.startMs < $1.startMs }
            }
            if on, let week {
                Text(tr("THIS WEEK FROM HEALTH")).font(Typo.caps).foregroundStyle(Brand.muted)
                if week.isEmpty { Text(tr("No runs or rides yet this week.")).font(Typo.small).foregroundStyle(Brand.muted) }
                ForEach(week, id: \.startMs) { c in
                    let date = Date(timeIntervalSince1970: TimeInterval(c.startMs) / 1000)
                    let day = date.formatted(Date.FormatStyle(locale: Locale(identifier: I18n.lang)).weekday(.abbreviated))
                    HStack {
                        Text(c.sport == "ride" ? tr("Ride") : tr("Run")).font(Typo.body)
                        Spacer()
                        Text([day, tr("{0} min", Int((c.endMs - c.startMs) / 60_000)), c.distanceKm.map { Units.distance($0) }].compactMap { $0 }.joined(separator: " · "))
                            .font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
            }
        }
    }
}
