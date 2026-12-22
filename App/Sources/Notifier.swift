import Foundation
import UserNotifications
import RepWiseCore

/// What the user chose in Account → Notifications. Stored on the phone only.
struct NotifySettings: Codable, Equatable {
    var reminders = false
    /// ISO day numbers, Monday = 1.
    var days: Set<Int> = [1, 3, 5]
    var hour = 18
    var minute = 0
    var weeklyRecap = false
    var comeback = false
    var restDone = true
    /// Monday morning: this week's plan (and whether a rest week kept your streak).
    var weekPlan = false
    /// The "Want a nudge?" card on the Coach was answered or dismissed.
    var asked = false

    init() {}

    // Settings saved by older versions lack newer keys: keep what's there, default the rest.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reminders = try c.decodeIfPresent(Bool.self, forKey: .reminders) ?? false
        days = try c.decodeIfPresent(Set<Int>.self, forKey: .days) ?? [1, 3, 5]
        hour = try c.decodeIfPresent(Int.self, forKey: .hour) ?? 18
        minute = try c.decodeIfPresent(Int.self, forKey: .minute) ?? 0
        weeklyRecap = try c.decodeIfPresent(Bool.self, forKey: .weeklyRecap) ?? false
        comeback = try c.decodeIfPresent(Bool.self, forKey: .comeback) ?? false
        restDone = try c.decodeIfPresent(Bool.self, forKey: .restDone) ?? true
        weekPlan = try c.decodeIfPresent(Bool.self, forKey: .weekPlan) ?? false
        asked = try c.decodeIfPresent(Bool.self, forKey: .asked) ?? false
    }
}

/// Local notifications: training-day reminders, a Sunday-evening recap, a check-in after a few days off,
/// and the rest-timer alert. Same behaviour as Android's Notifier; nothing goes through a server.
enum Notifier {
    static let comebackDays = 4
    private static let key = "notifySettings"
    private static let ids = (1...7).map { "remind-\($0)" } + ["recap", "comeback", "plan"]

    static var settings: NotifySettings {
        get {
            guard let d = UserDefaults.standard.data(forKey: key), let s = try? JSONDecoder().decode(NotifySettings.self, from: d) else { return NotifySettings() }
            return s
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }

    /// Default reminder days for the number of training days the user picked.
    static func defaultDays(_ daysPerWeek: Int?) -> Set<Int> {
        switch daysPerWeek {
        case 1: return [3]
        case 2: return [1, 4]
        case 4: return [1, 2, 4, 5]
        case 5: return [1, 2, 3, 4, 5]
        case 6: return [1, 2, 3, 4, 5, 6]
        case 7: return Set(1...7)
        default: return [1, 3, 5]
        }
    }

    /// Account → Delete account and all data: forget settings, unschedule everything, clear shown notifications.
    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        c.removeAllDeliveredNotifications()
    }

    /// Asks iOS for permission (only shows the system prompt the first time).
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func permitted() async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        return s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
    }

    /// Re-plan every scheduled notification from the latest data. Call when the app goes to the background
    /// and after settings change. iOS can't run code when a notification fires, so texts are written now.
    static func refresh(sets: [LoggedSet], daysPerWeek: Int?) {
        let s = settings
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let goal = WeekGoal.compute(sets, daysPerWeek: daysPerWeek ?? 3, now: now)
        let cal = Calendar.current

        if s.reminders {
            for d in s.days {
                var c = DateComponents()
                c.weekday = d % 7 + 1          // ISO Monday=1 → Gregorian Sunday=1
                c.hour = s.hour; c.minute = s.minute
                add("remind-\(d)", tr("Your workout is ready"),
                    tr("Today's plan is set for how you've been lifting. Open Ironcue to start."),
                    UNCalendarNotificationTrigger(dateMatching: c, repeats: true))
            }
        }

        if s.weeklyRecap {
            // This week's Sunday 19:00 only, with this week's numbers (re-written every time the app closes).
            let sunday = Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 19, minute: 0, weekday: 1), matchingPolicy: .nextTime) ?? Date()
            let body = goal.workouts == 0
                ? tr("No workouts logged this week. A short session on Monday gets you going again.")
                : tr("{0} of {1} workouts and {2} sets this week. Open Progress to see the shape of your week and share it.", goal.workouts, goal.target, goal.sets)
            add("recap", tr("Your week in Ironcue"), body,
                UNCalendarNotificationTrigger(dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: sunday), repeats: false))
        }

        if s.weekPlan,
           let monday = Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 8, minute: 0, weekday: 2), matchingPolicy: .nextTime) {
            // Next Monday 08:00, written with the streak as it will stand then (re-written every time the app closes).
            let at = Int64(monday.timeIntervalSince1970 * 1000)
            let streak = Streaks.compute(Array(Set(sets.map(\.startedAt))), target: daysPerWeek ?? 3, now: at)
            let rest = streak.restWeekLastWeek
                ? tr("Last week was your rest week for this month, so your {0}-week streak is safe. ", streak.weeks) : ""
            add("plan", tr("Your week"), rest + tr("{0} workouts this week. Open Ironcue to see your focus.", goal.target),
                UNCalendarNotificationTrigger(dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: monday), repeats: false))
        }

        if s.comeback, let last = sets.map(\.startedAt).max() {
            let lastDay = cal.startOfDay(for: Date(timeIntervalSince1970: Double(last) / 1000))
            if let day = cal.date(byAdding: .day, value: comebackDays, to: lastDay),
               let at = cal.date(bySettingHour: s.hour, minute: s.minute, second: 0, of: day), at > Date() {
                add("comeback", tr("Ready when you are"),
                    tr("It's been {0} days. Your plan is ready, and even a short session keeps your progress going.", comebackDays),
                    UNCalendarNotificationTrigger(dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: at), repeats: false))
            }
        }
    }

    /// The "Pro renews on…" reminder. Always on: it's about money. nil cancels it.
    static func scheduleProRenewal(at: Int64?, text: (title: String, body: String)?) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["pro"])
        guard let at, let text else { return }
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Date(timeIntervalSince1970: Double(at) / 1000))
        add("pro", text.title, text.body, UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
    }

    private static func add(_ id: String, _ title: String, _ body: String, _ trigger: UNNotificationTrigger) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
    }
}
