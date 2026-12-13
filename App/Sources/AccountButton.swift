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

/// Your initial in a ring, as the You tab's icon (tab bar option A). A template image, so the tab bar tints it.
@MainActor
enum InitialTabIcon {
    static func image(_ letter: String) -> UIImage {
        let size = CGSize(width: 26, height: 26)
        let img = UIGraphicsImageRenderer(size: size).image { _ in
            let ring = UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: 24, height: 24))
            ring.lineWidth = 2
            UIColor.black.setStroke(); ring.stroke()
            let font = UIFont.systemFont(ofSize: 13, weight: .heavy)
            let t = letter as NSString
            let sz = t.size(withAttributes: [.font: font])
            t.draw(at: CGPoint(x: (size.width - sz.width) / 2, y: (size.height - sz.height) / 2), withAttributes: [.font: font, .foregroundColor: UIColor.black])
        }
        return img.withRenderingMode(.alwaysTemplate)
    }
    static func letter(_ model: AppModel) -> String {
        let name = model.socialProfile?.displayName ?? model.profile?.displayName ?? ""
        return name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?"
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
