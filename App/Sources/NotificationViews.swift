import SwiftUI
import RepWiseCore
import UserNotifications

/// One-time Coach card: "Want a nudge on training days?"
struct ReminderInviteCard: View {
    @Environment(AppModel.self) private var model
    let daysPerWeek: Int?
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Want a nudge on training days?")).font(Typo.headline).foregroundStyle(Brand.blueInk)
            Text(tr("I'll remind you at 6 pm on your training days, send a short recap on Sunday, and check in if you skip a few days. Change it any time in Account."))
                .font(Typo.small).foregroundStyle(Brand.blueInk)
            HStack(spacing: 8) {
                Button(tr("Turn on")) {
                    Task {
                        let granted = await Notifier.requestPermission()
                        var s = Notifier.settings
                        s.reminders = granted; s.weeklyRecap = granted; s.comeback = granted
                        s.days = Notifier.defaultDays(daysPerWeek); s.asked = true
                        Notifier.settings = s
                        model.refreshNotifications()
                        onDone()
                    }
                }
                .buttonStyle(.borderedProminent)
                Button(tr("Not now")) {
                    var s = Notifier.settings
                    s.asked = true
                    Notifier.settings = s
                    onDone()
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.blueBorder))
    }
}

/// Account → Notifications rows (inside a List section).
/// Phone notifications for community news: one switch per kind (saved on the server, which does the sending).
struct CommunityPushRows: View {
    @State private var prefs: [String: Bool]?
    @State private var busy = false

    private func row(_ icon: String, _ title: String, _ sub: String, _ key: String) -> some View {
        Toggle(isOn: Binding(get: { prefs?[key] ?? false }, set: { on in
            let before = prefs
            prefs?[key] = on; busy = true
            Task {
                if case .ok(let p) = await SocialAPI.setPushPref(key, on) { prefs = p } else { prefs = before }
                busy = false
            }
        })) {
            HStack(spacing: 14) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 2) { Text(title).font(Typo.bodyBold); Text(sub).font(Typo.small).foregroundStyle(Brand.muted) }
            }
        }
        .disabled(busy)
    }

    var body: some View {
        Group {
            if prefs != nil {
                Section(tr("COMMUNITY")) {
                    row("bubble.left", tr("Comments and replies"), tr("When someone comments on your workout or after you."), "comments")
                    row("hand.thumbsup", tr("Reactions"), tr("When someone reacts to your workout."), "reactions")
                    row("person.badge.plus", tr("New followers"), tr("When someone starts following you."), "follows")
                    row("person.2", tr("Training together"), tr("Invites and requests to train together."), "invites")
                    row("megaphone", tr("Ironcue announcements"), tr("News from Ironcue."), "announce")
                    row("moon", tr("Quiet hours"), tr("Hold community news from 22:00 to 07:00."), "quiet")
                }
            }
        }
        .task { if case .ok(let p) = await SocialAPI.pushPrefs() { prefs = p } }
    }
}

struct NotificationSettingsRows: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var s = Notifier.settings
    @State private var c = CommunityCheck.settings
    @State private var permitted = true

    var body: some View {
        Group {
            if !permitted && (s.reminders || s.weeklyRecap || s.comeback || s.restDone || s.weekPlan) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Notifications are turned off for Ironcue on this phone.")).font(Typo.small).foregroundStyle(Brand.down)
                    Button(tr("Open phone settings")) {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }
            }
            toggle("bell", tr("Training-day reminders"), tr("A nudge on the days you train"), \.reminders)
            if s.reminders {
                HStack(spacing: 6) {
                    ForEach(1...7, id: \.self) { d in
                        let on = s.days.contains(d)
                        Button {
                            if on { s.days.remove(d) } else { s.days.insert(d) }
                            save()
                        } label: {
                            Text(dayLetter(d))
                                .font(Typo.label)
                                .foregroundStyle(on ? .white : Brand.blueInk)
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .background(on ? Brand.blue : Brand.blueSoft, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(dayName(d))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                DatePicker(tr("Time"), selection: timeBinding, displayedComponents: .hourAndMinute)
            }
            toggle("chart.bar", tr("Weekly recap"), tr("Sunday evening: workouts, sets and how your week went"), \.weeklyRecap)
            toggle("calendar", tr("Monday plan"), tr("Monday morning: your workouts for the week, and your streak"), \.weekPlan)
            toggle("arrow.uturn.backward", tr("Check in after a break"), tr("If you haven't trained for {0} days", Notifier.comebackDays), \.comeback)
            toggle("timer", tr("Rest timer alert"), tr("When your rest ends and Ironcue is in the background"), \.restDone)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Community")).font(Typo.bodyBold)
                Text(tr("Ironcue checks a few times a day, so these can arrive a few hours late. Never between 9 pm and 8 am."))
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            communityToggle("person.badge.plus", tr("New followers"), tr("When someone follows you"), \.follows)
            communityToggle("heart", tr("Likes"), tr("Grouped: \"Maya and 4 others liked your Push day\""), \.likes)
            communityToggle("trophy", tr("Challenges"), tr("Badges you earn and a nudge near the end of the month"), \.challenges)
            communityToggle("square.stack", tr("Posts from people you follow"), tr("Off by default: it can get busy"), \.posts)
        }
        .task {
            let denied = await isDenied()
            permitted = !denied
        }
    }

    private func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    private func toggle(_ icon: String, _ title: String, _ subtitle: String, _ key: WritableKeyPath<NotifySettings, Bool>) -> some View {
        Toggle(isOn: Binding(
            get: { s[keyPath: key] },
            set: { on in
                s[keyPath: key] = on
                s.asked = true
                save()
                if on {
                    Task {
                        permitted = await Notifier.requestPermission()
                        model.refreshNotifications()
                    }
                }
            }
        )) {
            HStack(spacing: 14) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Text(subtitle).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
        }
    }

    private func communityToggle(_ icon: String, _ title: String, _ subtitle: String, _ key: WritableKeyPath<CommunityNotify, Bool>) -> some View {
        Toggle(isOn: Binding(
            get: { c[keyPath: key] },
            set: { on in
                c[keyPath: key] = on
                CommunityCheck.settings = c
                if on { Task { permitted = await Notifier.requestPermission(); CommunityCheck.schedule() } }
            }
        )) {
            HStack(spacing: 14) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Text(subtitle).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
        }
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: s.hour, minute: s.minute, second: 0, of: Date()) ?? Date() },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                s.hour = c.hour ?? 18; s.minute = c.minute ?? 0
                save()
            }
        )
    }

    private func save() {
        Notifier.settings = s
        model.refreshNotifications()
    }

    /// ISO day number (Monday = 1) → the phone's short weekday symbol.
    private func dayLetter(_ d: Int) -> String {
        let f = DateFormatter()
        f.locale = Locale.current
        return f.veryShortWeekdaySymbols[d % 7]
    }

    private func dayName(_ d: Int) -> String {
        let f = DateFormatter()
        f.locale = Locale.current
        return f.weekdaySymbols[d % 7]
    }
}
