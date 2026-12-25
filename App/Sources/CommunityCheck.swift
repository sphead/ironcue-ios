import Foundation
import BackgroundTasks
import UserNotifications
import RepWiseCore

/// Which community notifications you want (Account → Notifications). Stored on the phone only.
struct CommunityNotify: Codable, Equatable {
    var follows = true
    var likes = true
    var challenges = true
    var posts = false
    var any: Bool { follows || likes || challenges || posts }
}

/// The phone checks the activity inbox a few times a day (no push service, no third parties) and shows
/// one notification for anything new. Nothing between 21:00 and 08:00: it waits for the next check.
enum CommunityCheck {
    static let taskId = "com.ironcue.app.community"
    static let openKey = "open"
    static let openCommunity = Notification.Name("ironcue.openCommunity")
    private static let key = "community_notify"
    private static let lastKey = "community_last"
    private static let nudgeKey = "community_nudge"

    static var settings: CommunityNotify {
        get {
            guard let d = UserDefaults.standard.data(forKey: key), let s = try? JSONDecoder().decode(CommunityNotify.self, from: d) else { return CommunityNotify() }
            return s
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }

    /// Call once at launch, before the app finishes launching.
    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { task.setTaskCompleted(success: false); return }
            schedule()
            let work = Task { await run(); task.setTaskCompleted(success: true) }
            task.expirationHandler = { work.cancel() }
        }
    }

    /// Asks iOS to wake the app in about 4 hours (iOS decides the exact time).
    static func schedule() {
        let r = BGAppRefreshTaskRequest(identifier: taskId)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 4 * 3600)
        try? BGTaskScheduler.shared.submit(r)
    }

    static func line(_ i: SocialAPI.ActivityItem) -> String {
        switch i.kind {
        case "follow": return tr("{0} started following you.", i.displayName ?? "@\(i.username ?? "")")
        case "likes":
            let who = i.names.first ?? tr("Someone")
            let what = (i.title ?? "").isEmpty ? tr("workout") : i.title!
            return i.count <= 1 ? tr("{0} liked your {1}.", who, what) : tr("{0} and {1} others liked your {2}.", who, i.count - 1, what)
        case "badge": return tr("You finished a monthly challenge and earned its badge.")
        case "record": return tr("{0} set a record: {1}. Send kudos?", i.displayName ?? "@\(i.username ?? "")", i.title ?? "")
        case "comment":
            let what = (i.title ?? "").isEmpty ? tr("workout") : i.title!
            return tr("{0} commented on your {1}.", i.displayName ?? "@\(i.username ?? "")", what)
        default:
            let what = (i.title ?? "").isEmpty ? tr("a workout") : i.title!
            return tr("{0} posted {1}.", i.displayName ?? "@\(i.username ?? "")", what)
        }
    }

    private static func show(_ id: String, _ title: String, _ lines: [String]) {
        guard !lines.isEmpty else { return }
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = lines.prefix(4).joined(separator: "\n")
        c.sound = .default
        c.threadIdentifier = "community"
        c.userInfo = [openKey: "community"]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    /// One check. Returns quietly on any problem; the next check tries again.
    static func run(now: Date = Date()) async {
        let s = settings
        guard s.any, SessionKeychain.token != nil else { return }
        guard await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized else { return }
        let hour = Calendar.current.component(.hour, from: now)
        guard hour >= 8 && hour < 21 else { return }
        let ms = Int64(now.timeIntervalSince1970 * 1000)
        let d = UserDefaults.standard
        let last = Int64(d.double(forKey: lastKey))
        if last == 0 { d.set(Double(ms), forKey: lastKey); return } // first run: don't announce old news

        if case .ok(let items) = await SocialAPI.activity(since: last) {
            let fresh = items.filter { $0.at > last }
            let wanted = fresh.filter {
                switch $0.kind {
                // Sent straight away by the server (Notifications, Community), not twice.
                case "follow", "likes": return false
                case "badge": return s.challenges
                default: return s.posts
                }
            }
            if !wanted.isEmpty {
                show("community-\(ms)", wanted.count == 1 ? tr("Ironcue community") : tr("{0} new in Community", wanted.count), wanted.map(line))
            }
            if let newest = fresh.map(\.at).max() { d.set(Double(max(last, newest)), forKey: lastKey) }
        }

        // Challenge nudge, at most every 3 days: "3 workouts to go, 9 days left".
        if s.challenges, ms - Int64(d.double(forKey: nudgeKey)) > 3 * 86_400_000,
           case .ok(let c) = await SocialAPI.challenges(),
           let w = c.list.first(where: { $0.kind == "workouts" && $0.joined && $0.progress < $0.target }) {
            let daysLeft = Int((w.endsAt - ms) / 86_400_000)
            if (1...10).contains(daysLeft) {
                show("community-challenge", tr("This month's challenge"), [tr("{0} workouts to go, {1} days left.", w.target - w.progress, daysLeft)])
                d.set(Double(ms), forKey: nudgeKey)
            }
        }
    }
}

/// Taps on a notification open the right screen. Uses the completion-handler callbacks (not the async ones,
/// which finish off the main thread and make iOS end the app), and keeps the tap until the screens are ready,
/// because a tap that launches the app arrives before SwiftUI has built anything.
final class NotificationTaps: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationTaps()

    enum Target: Equatable { case community, session(String), post(String, Bool), user(String) }
    /// The latest tap not yet handled by the screens (main thread only).
    @MainActor static var pending: Target?
    @MainActor private static var ready = false

    /// Called by the main screen once it is on screen: replays a tap that came in before.
    @MainActor static func screensReady() {
        ready = true
        if let t = pending { pending = nil; deliver(t) }
    }

    @MainActor private static func deliver(_ t: Target) {
        guard ready else { pending = t; return }
        switch t {
        case .community: NotificationCenter.default.post(name: CommunityCheck.openCommunity, object: nil)
        case .session(let id): NotificationCenter.default.post(name: Push.openFriendSession, object: id)
        case .post(let id, let comments): NotificationCenter.default.post(name: Push.openTarget, object: AppModel.OpenTarget(postId: id, username: nil, comments: comments))
        case .user(let u): NotificationCenter.default.post(name: Push.openTarget, object: AppModel.OpenTarget(postId: nil, username: u))
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        var target: Target?
        if info[CommunityCheck.openKey] as? String == "community" { target = .community }
        // A friend training now / a request to join / an answer: open that session.
        if info["kind"] is String, let session = info["session"] as? String, IroncueAPI.validId(session) {
            target = .session(session)
        }
        // Community news: open that post (comments open for a comment or reply), or the new follower's profile.
        if let kind = info["kind"] as? String {
            if let post = info["postId"] as? String, IroncueAPI.validId(post) { target = .post(post, kind == "comment" || kind == "reply") }
            else if kind == "follow", let u = info["username"] as? String, u.range(of: "^[A-Za-z0-9_.-]{3,40}$", options: .regularExpression) != nil { target = .user(u) }
        }
        DispatchQueue.main.async {
            if let target { MainActor.assumeIsolated { Self.deliver(target) } }
            completionHandler()
        }
    }

    /// While the app is open, only friends' messages show as banners (a request to join can't wait).
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Community news shows as our own banner while the app is open (and refreshes the bell); friends' messages stay system banners.
        let info = notification.request.content.userInfo
        let social = ["comment", "reply", "reaction", "follow", "announce", "crew_cheer"].contains(info["kind"] as? String ?? "")
        if social { DispatchQueue.main.async { NotificationCenter.default.post(name: Push.socialArrived, object: nil) } }
        let options: UNNotificationPresentationOptions = (info["kind"] is String && !social) ? [.banner, .sound] : []
        DispatchQueue.main.async { completionHandler(options) }
    }
}
