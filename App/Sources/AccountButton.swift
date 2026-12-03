import SwiftUI
import RepWiseCore

/// Opens Account and settings from any main screen (one sheet, owned by the tab view).
private struct OpenAccountKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
extension EnvironmentValues {
    var openAccount: () -> Void {
        get { self[OpenAccountKey.self] }
        set { self[OpenAccountKey.self] = newValue }
    }
}

/// The same account button at the top of every main screen.
struct AccountButton: View {
    @Environment(\.openAccount) private var openAccount
    var tint: Color = Brand.ink
    var body: some View {
        Button(action: openAccount) {
            Image(systemName: "person.crop.circle").font(.title2).foregroundStyle(tint).frame(width: 44, height: 44)
        }
        .accessibilityLabel(tr("Account and settings"))
    }
}

/// Account as a sheet, with Done.
struct AccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            AccountView()
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
    }
}
