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
                    Text(tr("Save to Apple Health")).font(Typo.body).foregroundStyle(Brand.ink)
                    Text(tr("Workouts and bodyweight, so other health apps can see them")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            if let message { Text(message).font(Typo.small).foregroundStyle(Brand.muted) }
        } else {
            Text(tr("Apple Health isn't available on this device.")).font(Typo.small).foregroundStyle(Brand.muted)
        }
    }
}
