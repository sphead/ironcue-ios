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
    @Environment(AppModel.self) private var model
    var tint: Color = Brand.ink
    var body: some View {
        // Your initial, same as on Home. Opens the You tab.
        let name = model.socialProfile?.displayName ?? model.profile?.displayName ?? ""
        let letter = name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?"
        Button(action: openAccount) {
            Text(letter).font(Typo.headline).foregroundStyle(.white)
                .frame(width: 36, height: 36).background(Brand.blue, in: Circle())
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("You"))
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
