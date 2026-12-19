import UIKit
import UserNotifications
import RepWiseCore

/// Push notifications for training with friends (Apple Push Notification service). Messages carry no workout data:
/// a kind, a friend's name and a session id; iOS shows the text in the app's language (Localizable.strings).
enum Push {
    private static let key = "apnsToken"

    /// Signed in: ask iOS for this phone's push token (no permission prompt; alerts still need notification permission).
    @MainActor static func register() {
        guard SessionKeychain.token != nil else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// Asks for notification permission (for alerts), then registers.
    @MainActor static func askAndRegister() async -> Bool {
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        register()
        return ok
    }

    static func gotToken(_ data: Data) {
        let token = data.map { String(format: "%02x", $0) }.joined()
        guard let t = SessionKeychain.token else { return }
        Task {
            if case .ok = await IroncueAPI.savePushToken(t, token: token, tz: TimeZone.current.identifier) {
                UserDefaults.standard.set(token, forKey: key)
            }
        }
    }

    /// Signing out: this phone stops getting notifications for the account.
    static func unregister(sessionToken: String?) async {
        guard let token = UserDefaults.standard.string(forKey: key) else { return }
        if let sessionToken { _ = await IroncueAPI.deletePushToken(sessionToken, token: token) }
        UserDefaults.standard.removeObject(forKey: key)
    }

    static let openFriendSession = Notification.Name("ironcue.openFriendSession")
    static let openTarget = Notification.Name("ironcue.openTarget")
    static let socialArrived = Notification.Name("ironcue.socialArrived")
}

/// Receives the push token from iOS.
final class PushAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Push.gotToken(deviceToken)
    }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {}
}
