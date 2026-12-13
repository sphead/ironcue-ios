import SwiftUI
import RepWiseCore

// The simplified app: Home (one main action), Train (three ways to start), You (settings in groups)
// and Privacy and safety in one place. Same screens as Android HomeUi.kt; deeper pages reuse what exists.


struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(FriendsModel.self) private var friends
    let goToWorkout: () -> Void
    let openYou: () -> Void
    let openCommunity: () -> Void
    @State private var showPlan = false
    @State private var askReminders = !Notifier.settings.asked

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if model.legal.clearanceAdvised {
                        Text(tr("Reminder: your health check suggested talking to a doctor before training hard. Until you have, keep the effort light and stop if you feel unwell."))
                            .font(Typo.small).foregroundStyle(Brand.warnInk).padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Brand.warnBg, in: RoundedRectangle(cornerRadius: 14))
                    }
                    todayCard
                    if brandNew {
                        // A brand-new user sees only their first workout; the rest fills in as they train.
                        Text(tr("Log your sets. After each workout the coach picks your next weights. Progress and Community fill in as you train."))
                            .font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity).padding(.horizontal, 12)
                    } else {
                        weekCard
                        // Friends or crew training right now: only when someone is.
                        if !friends.trainingNow.isEmpty { TrainingNowStrip(onAdd: openCommunity, goToWorkout: goToWorkout) }
                        FirstWeekCard()
                        CrewHomeRow(onOpen: openCommunity)
                        if askReminders && model.active == nil {
                            ReminderInviteCard(daysPerWeek: model.profile?.daysPerWeek) { askReminders = false }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Brand.page)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showPlan) {
                CoachView(goToWorkout: { showPlan = false; goToWorkout() }, openPrograms: {}, embedded: true)
            }
        }
    }

    /// No workout logged yet and none running.
    private var brandNew: Bool { model.history.isEmpty && model.active == nil }

    /// This week: a tick for each day you trained, and how many of your goal are done.
    private var weekCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("This week")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                Spacer()
                if let g = model.weekGoal {
                    Text(g.target == 1 ? tr("{0} of 1 workout", g.workouts) : tr("{0} of {1} workouts", g.workouts, g.target))
                        .font(Typo.small).foregroundStyle(g.done ? Brand.up : Brand.muted)
                }
            }
            WeekStripRow(days: WeekStrip.compute(trainedAt: model.history.map(\.workout.startedAt), now: Date()), goal: nil)
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }

    /// "4 × 7 · 110 lb" for a planned exercise.
    private func setsLine(_ item: PlannedExercise) -> String {
        guard let s = item.sets.first else { return "" }
        let w = (s.weightKg ?? 0) > 0 ? " · " + Units.w(s.weightKg ?? 0) : ""
        return item.exercise.timed ? tr("{0} × {1} s", item.sets.count, s.reps) + w : "\(item.sets.count) × \(s.reps)" + w
    }

    private var first: String? {
        (model.profile?.displayName ?? "").split(separator: " ").first.map(String.init).flatMap { $0.isEmpty ? nil : $0 }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                let hour = Calendar.current.component(.hour, from: Date())
                let hello = hour < 12 ? tr("Good morning") : (hour < 18 ? tr("Good afternoon") : tr("Good evening"))
                Text(first.map { tr("Hi {0}", $0) } ?? hello).font(Typo.jakarta(28, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink)
                let f = DateFormatter()
                let _ = { f.locale = Locale(identifier: I18n.lang); f.dateFormat = "EEEE" }()
                Text([f.string(from: Date()).capitalized, model.weekGoal.map { tr("{0} of {1} this week", $0.workouts, $0.target) }].compactMap { $0 }.joined(separator: " · "))
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            Spacer()
            Button(action: openYou) {
                Text(String((first ?? "?").prefix(1)).uppercased()).font(Typo.headline).foregroundStyle(.white)
                    .frame(width: 40, height: 40).background(Brand.blue, in: Circle())
            }
            .accessibilityLabel(tr("You"))
        }
        .padding(.top, 14).padding(.leading, 4)
    }

    /// Today's workout, with the plan right in the card: the first 3 exercises, then "Full plan".
    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            let pv = model.programView
            let label: String = {
                if model.active != nil { return tr("IN PROGRESS") }
                if brandNew { return tr("YOUR FIRST WORKOUT") }
                if let pv, !pv.locked, let weeks = pv.progress.weeks { return tr("TODAY · {0} · WEEK {1} OF {2}", pv.program.name.uppercased(), pv.progress.week, weeks) }
                return tr("TODAY")
            }()
            Text(label).font(Typo.caps).foregroundStyle(Brand.blue)
            if let p = model.plan {
                Text(p.items.isEmpty ? tr("Rest day") : p.title).font(Typo.jakarta(26, .heavy, relativeTo: .title)).foregroundStyle(Brand.ink)
                if !p.items.isEmpty {
                    Text([p.items.count == 1 ? tr("1 exercise") : tr("{0} exercises", p.items.count), tr("about {0} min", p.estimatedMinutes)].joined(separator: " · "))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                    VStack(spacing: 0) {
                        ForEach(Array(p.items.prefix(3).enumerated()), id: \.offset) { i, item in
                            HStack(spacing: 10) {
                                ExerciseThumb(name: item.exercise.name, size: 38)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.exercise.name).font(Typo.label).foregroundStyle(Brand.ink).lineLimit(1)
                                    Text(setsLine(item)).font(Typo.small).foregroundStyle(Brand.muted)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 7)
                            .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Brand.line).frame(height: 1) } }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.top, 8)
                    Button { showPlan = true } label: {
                        HStack {
                            Text(p.items.count > 3 ? (p.items.count == 4 ? tr("+ 1 more exercise") : tr("+ {0} more exercises", p.items.count - 3)) : tr("Change or swap"))
                                .font(Typo.small).foregroundStyle(Brand.ink)
                            Spacer()
                            Text(tr("Full plan ›")).font(Typo.label).foregroundStyle(Brand.blue)
                        }
                        .padding(.horizontal, 12).frame(minHeight: 44)
                        .background(Brand.page, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                    .accessibilityLabel(tr("See the full plan, change or swap"))
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(tr("Updating today's plan…")).font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
            let canStart = model.active != nil || !(model.plan?.items.isEmpty ?? true)
            PrimaryButton(title: model.active != nil ? tr("Resume workout") : tr("Start workout"), enabled: canStart) {
                if model.active == nil { model.startPlannedWorkout() }
                goToWorkout()
            }
            .padding(.top, 12)
            if brandNew {
                Button(tr("Or log your own")) { model.startEmptyWorkout(); goToWorkout() }
                    .font(Typo.label).foregroundStyle(Brand.ink).frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.line))
    }

}

// MARK: - Train

struct TrainView: View {
    @Environment(AppModel.self) private var model
    let goToWorkout: () -> Void
    @State private var programs = false
    @State private var routines = false
    @State private var browse = false
    @State private var picked: ExerciseInfo?
    @State private var page: ExerciseInfo?
    @State private var recent: HistoryItem?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("Train")).font(Typo.jakarta(28, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink).padding(.top, 14)
                    todayTile
                    let pv = model.programView
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        tile("list.bullet.rectangle", tr("My routines"),
                             model.routines.isEmpty ? tr("Make your own") : model.routines.count == 1 ? tr("1 saved") : tr("{0} saved", model.routines.count)) { routines = true }
                        tile("book", tr("Programs"), pv.map { $0.locked ? tr("Part of Pro") : $0.program.name } ?? tr("{0} to choose from", ProgramCatalog.all.count)) { programs = true }
                        tile("plus", tr("Empty workout"), tr("Add as you go"), enabled: model.active == nil) { model.startEmptyWorkout(); goToWorkout() }
                        tile("magnifyingglass", tr("Exercises"), tr("Pictures and how-to")) { browse = true }
                    }
                    if !model.history.isEmpty {
                        Text(tr("RECENT")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 6)
                        ForEach(model.history.prefix(2)) { h in recentRow(h) }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Brand.page)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $recent) { h in WorkoutDetailView(workoutId: h.workout.id) }
            .sheet(isPresented: $programs) { ProgramsTab(onStarted: { programs = false }, startOnRoutines: false, showsDone: true) }
            .sheet(isPresented: $routines) { ProgramsTab(onStarted: { routines = false; goToWorkout() }, startOnRoutines: true, showsDone: true) }
            // Exercises: browse the library; picking one opens its page (pictures, how-to, your progress).
            .sheet(isPresented: $browse, onDismiss: { if let p = picked { picked = nil; page = p } }) {
                ExercisePicker(exercises: model.exercises, onPick: { picked = $0 }, equipment: model.profile?.equipment, title: tr("Exercises"))
            }
            .sheet(item: $page) { ExercisePage(exercise: $0) }
        }
    }

    /// The big tile: today's workout in the accent colour. Tap to start (or go back to the one running).
    private var todayTile: some View {
        let p = model.plan
        let pv = model.programView
        let running = model.active != nil
        let rest = !(running) && (p?.items.isEmpty ?? true)
        let title = running ? tr("Resume workout") : rest ? (p == nil ? tr("Updating today's plan…") : tr("Rest day")) : tr("Today: {0}", p?.title ?? "")
        let sub: String = running ? tr("Your workout is still going") : [
            pv.flatMap { $0.locked ? nil : $0.program.name } ?? tr("Picked by the coach"),
            p.map { $0.items.count == 1 ? tr("1 exercise") : tr("{0} exercises", $0.items.count) },
            p.map { tr("{0} min", $0.estimatedMinutes) },
        ].compactMap { $0 }.joined(separator: " · ")
        return Button {
            if !running { model.startPlannedWorkout() }
            goToWorkout()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "play.fill").font(.title2).foregroundStyle(Brand.onBlue)
                Spacer(minLength: 12)
                Text(title).font(Typo.jakarta(22, .heavy, relativeTo: .title2)).foregroundStyle(Brand.onBlue).lineLimit(2)
                if !rest || running { Text(sub).font(Typo.small).foregroundStyle(Brand.onBlue.opacity(0.85)).lineLimit(1) }
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 130, alignment: .leading)
            .background(Brand.blue, in: RoundedRectangle(cornerRadius: 22))
            .opacity(rest ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(rest)
        .accessibilityLabel(title + ". " + sub)
        .accessibilityHint(running ? "" : tr("Starts the workout"))
    }

    private func tile(_ icon: String, _ title: String, _ sub: String, enabled: Bool = true, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: icon).font(.title3.weight(.semibold)).foregroundStyle(Brand.blue)
                    .frame(width: 40, height: 40).background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 12))
                Spacer(minLength: 10)
                Text(title).font(Typo.bodyBold).foregroundStyle(enabled ? Brand.ink : Brand.muted).lineLimit(1)
                Text(sub).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
        }
        .buttonStyle(.plain).disabled(!enabled)
        .accessibilityElement(children: .combine)
    }

    private func recentRow(_ h: HistoryItem) -> some View {
        let date = Date(timeIntervalSince1970: Double(h.workout.startedAt) / 1000)
        return Button { recent = h } label: {
            HStack(spacing: 12) {
                ExerciseThumb(name: h.exercises.first ?? h.workout.title, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(h.workout.title).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                    Text(date.formatted(Date.FormatStyle(locale: Locale(identifier: I18n.lang)).weekday(.abbreviated)) + " · " + tr("{0} min", h.durationMin))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
            }
            .padding(12)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// A row with an icon, title, line and chevron (Train and You).
func settingsRow(_ icon: String, _ title: String, _ sub: String, enabled: Bool = true, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Brand.blueInk)
                .frame(width: 36, height: 36).background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.bodyBold).foregroundStyle(enabled ? Brand.ink : Brand.muted)
                Text(sub).font(Typo.small).foregroundStyle(Brand.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(Brand.muted)
        }
        .padding(.horizontal, 14).frame(minHeight: 60)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
    }
    .buttonStyle(.plain).disabled(!enabled)
}


// MARK: - You

private enum YouPage: Hashable { case training, notifications, privacy, invite, plates, profile, section(AccountSection) }

struct YouView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var path: [YouPage] = []
    @State private var editProfile = false

    private struct Row: Identifiable { let id: String; let icon: String; let title: String; let sub: String; let keys: String; let action: () -> Void }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(tr("You")).font(Typo.jakarta(28, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink).padding(.top, 14)
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Brand.muted)
                        TextField(tr("Search settings"), text: Binding(get: { query }, set: { query = String($0.prefix(40)) }))
                    }
                    .padding(12).background(Brand.card, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.line))
                    meCard
                    let shown = rows.filter { r in
                        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
                        return q.isEmpty || "\(r.title) \(r.sub) \(r.keys)".lowercased().contains(q)
                    }
                    if shown.isEmpty { Text(tr("Nothing matches.")).foregroundStyle(Brand.muted) }
                    ForEach(shown) { r in settingsRow(r.icon, r.title, r.sub, r.action) }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Brand.page)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: YouPage.self) { p in
                switch p {
                case .training: if let prof = model.profile { ProfileForm(isOnboarding: false, initial: prof) }
                case .notifications: Form { NotificationSettingsRows() }.navigationTitle(tr("Notifications"))
                case .privacy: PrivacyView(editProfile: { path.append(.profile) })
                case .invite: InviteView()
                case .plates: PlateCalculatorView()
                case .profile: ProfileEditor(asPage: true)
                case .section(let s): AccountView(section: s)
                }
            }
            .sheet(isPresented: $editProfile) { ProfileEditor() }
        }
    }

    private var rows: [Row] {
        let s = model.socialProfile
        let privacy = s.map { s in
            [s.isPublic ? tr("Public") : tr("Private"), s.onBoards ? tr("on boards") : tr("not on boards"), s.discoverable ? tr("findable") : tr("not findable")].joined(separator: " · ")
        } ?? tr("No public profile")
        return [
            Row(id: "profile", icon: "person", title: tr("Profile"), sub: tr("Name, username, gym"), keys: "name username gym photo profile") {
                if model.account != nil { path.append(.profile) } else { path.append(.training) }
            },
            Row(id: "training", icon: "slider.horizontal.3", title: tr("Training"), sub: tr("Goal, days, experience, equipment"), keys: "goal days experience equipment training rest") { path.append(.training) },
            Row(id: "plates", icon: "circle.grid.2x1", title: tr("Plate calculator"), sub: tr("Your bar and plates"), keys: "plates plate calculator bar barbell") { path.append(.plates) },
            Row(id: "notif", icon: "bell", title: tr("Notifications"), sub: tr("Reminders, Sunday recap, friends"), keys: "notifications reminders recap push") { path.append(.notifications) },
            Row(id: "privacy", icon: "lock", title: tr("Privacy and safety"), sub: privacy, keys: "privacy safety public boards block mute duel comment") { path.append(.privacy) },
            Row(id: "pro", icon: "star", title: tr("Pro and backup"), sub: model.pro ? tr("Pro is on") : tr("Free · see what Pro adds"), keys: "pro subscription backup restore purchases") { path.append(.section(.pro)) },
            Row(id: "look", icon: "paintbrush", title: tr("Look and units"), sub: tr("Light or dark, colour, app icon, kg or lb"), keys: "theme dark light colour color icon units kg lb language") { path.append(.section(.look)) },
            Row(id: "invite", icon: "person.badge.plus", title: tr("Invite friends"), sub: tr("Get Pro days for each friend"), keys: "invite friends referral") { path.append(.invite) },
            Row(id: "data", icon: "square.and.arrow.down", title: tr("Your data"), sub: tr("Export, import, Health app, health check"), keys: "export import csv health apple data health check share usage") { path.append(.section(.data)) },
            Row(id: "help", icon: "info.circle", title: tr("Help and legal"), sub: tr("Help, contact, terms, privacy"), keys: "help support faq contact email legal terms privacy safety licence version") { path.append(.section(.help)) },
            Row(id: "account", icon: "gearshape", title: tr("Account"), sub: model.account?.email.map(maskEmail) ?? tr("Not signed in"), keys: "account email sign in sign out delete account") { path.append(.section(.account)) },
        ]
    }

    private var meCard: some View {
        let name = model.socialProfile?.displayName ?? model.profile?.displayName ?? tr("You")
        return HStack(spacing: 12) {
            Avatar(name: name, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(Typo.headline).foregroundStyle(Brand.ink)
                Text([model.socialProfile.map { "@\($0.username)" }, tr("Level {0}", model.xpLevel.level)].compactMap { $0 }.joined(separator: " · "))
                    .font(Typo.small).foregroundStyle(Brand.muted)
            }
            Spacer()
            if model.pro {
                Text(tr("PRO")).font(Typo.caps).foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 3).background(Brand.blue, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(14)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
    }
}

// MARK: - Privacy and safety

struct PrivacyView: View {
    @Environment(AppModel.self) private var model
    let editProfile: () -> Void
    @State private var busy = false
    @State private var error: String?
    @State private var muted: [String] = []

    var body: some View {
        Form {
            if model.account == nil || model.socialProfile == nil {
                Section {
                    Text(model.account == nil ? tr("Sign in to use Community. Until then nothing about you is shared.")
                         : tr("You don't have a public profile, so nothing about you is shared.")).foregroundStyle(Brand.muted)
                    if model.account != nil { Button(tr("Set up a profile"), action: editProfile) }
                }
            } else if let s = model.socialProfile {
                Section {
                    Text(tr("Right now: {0}", [s.isPublic ? tr("public profile") : tr("private profile"), s.onBoards ? tr("on boards") : tr("not on boards"),
                                                s.discoverable ? tr("findable") : tr("not findable")].joined(separator: " · ")))
                        .font(Typo.small).foregroundStyle(Brand.blueInk)
                }
                Section(tr("PROFILE")) {
                    toggle(tr("Public profile"), tr("Off hides your posts, likes and follows."), s.isPublic, enabled: true) { var p = s; p.isPublic = $0; save(p) }
                    toggle(tr("Show up in search and suggestions"), tr("People can find you by name, program or gym."), s.discoverable, enabled: s.isPublic) { var p = s; p.discoverable = $0; save(p) }
                    toggle(tr("Show me on boards"), tr("Your rank appears on leaderboards."), s.onBoards, enabled: s.isPublic) { var p = s; p.onBoards = $0; save(p) }
                    toggle(tr("Let people copy my workouts"), tr("Shows Copy workout on your posts."), s.allowCopy, enabled: s.isPublic) { var p = s; p.allowCopy = $0; save(p) }
                    if let error { Text(error).foregroundStyle(Brand.down) }
                }
                if s.isPublic {
                    DuelSettingSection()
                    Section {
                        Text(tr("You choose who can comment each time you post. You can change it later from the post's menu.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                Section(tr("BLOCKED AND MUTED")) {
                    if model.blockedUsers.isEmpty && muted.isEmpty { Text(tr("Nobody blocked or muted.")).foregroundStyle(Brand.muted) }
                    ForEach(model.blockedUsers, id: \.self) { u in
                        HStack {
                            Text("@\(u) · " + tr("blocked"))
                            Spacer()
                            Button(tr("Unblock")) { Task { _ = await SocialAPI.block(u, false); await reload() } }
                        }
                    }
                    ForEach(muted, id: \.self) { u in
                        HStack {
                            Text("@\(u) · " + tr("muted"))
                            Spacer()
                            Button(tr("Unmute")) { Task { _ = await SocialAPI.mute(u, false); await reload() } }
                        }
                    }
                }
            }
        }
        .navigationTitle(tr("Privacy and safety"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await reload() }
    }

    private func reload() async {
        await model.loadSocial()
        if case .ok(let m) = await SocialAPI.mutedList() { muted = m }
    }

    private func save(_ p: SocialAPI.Profile) {
        guard !busy else { return }
        busy = true; error = nil
        Task {
            switch await SocialAPI.setProfile(p) {
            case .ok(let saved): model.socialProfile = saved; await model.syncCommunity(force: true)
            case .failed: error = tr("Couldn't save. Try again.")
            }
            busy = false
        }
    }

    private func toggle(_ title: String, _ sub: String, _ on: Bool, enabled: Bool, _ set: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: Binding(get: { on }, set: set)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(sub).font(Typo.small).foregroundStyle(Brand.muted)
            }
        }
        .disabled(!enabled || busy)
    }
}


/// "s•••••@gmail.com": enough to recognise, not enough to read over a shoulder.
func maskEmail(_ email: String) -> String {
    guard let at = email.firstIndex(of: "@"), at != email.startIndex else { return "•••" }
    return String(email.first!) + "•••••" + String(email[at...])
}
