import SwiftUI
import RepWiseCore

// The simplified app: Home (one main action), Train (three ways to start), You (settings in groups)
// and Privacy and safety in one place. Same screens as Android HomeUi.kt; deeper pages reuse what exists.

private let todayGradient = LinearGradient(colors: [Color(hex: 0x2563EB), Color(hex: 0x1E3A8A)], startPoint: .topLeading, endPoint: .bottomTrailing)

struct HomeView: View {
    @Environment(AppModel.self) private var model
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
                    WeekStripRow(days: WeekStrip.compute(trainedAt: model.history.map(\.workout.startedAt), now: Date()), goal: nil)
                        .padding(14)
                        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
                    Text(tr("FOR YOU")).font(Typo.caps).foregroundStyle(Brand.muted)
                    TrainingNowStrip(onAdd: openCommunity, goToWorkout: goToWorkout)
                    FirstWeekCard()
                    if let g = model.weekGoal, !g.done, g.workouts > 0 {
                        let left = g.target - g.workouts
                        nudge(left == 1 ? tr("1 workout to finish the week") : tr("{0} workouts to finish the week", left),
                              model.streak.flatMap { $0.weeks > 0 ? tr("Keeps your {0}-week streak", $0.weeks) : nil } ?? tr("Hit your weekly goal"))
                    }
                    if askReminders && model.active == nil {
                        ReminderInviteCard(daysPerWeek: model.profile?.daysPerWeek) { askReminders = false }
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

    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            let pv = model.programView
            let label: String = {
                if model.active != nil { return tr("IN PROGRESS") }
                if let pv, !pv.locked, let weeks = pv.progress.weeks { return tr("{0} · WEEK {1} OF {2}", pv.program.name.uppercased(), pv.progress.week, weeks) }
                return tr("TODAY")
            }()
            Text(label).font(Typo.caps).foregroundStyle(Color(hex: 0xC3D4FF))
            if let p = model.plan {
                Text(p.items.isEmpty ? tr("Rest day") : p.title).font(Typo.jakarta(26, .heavy, relativeTo: .title)).foregroundStyle(.white)
                if let lead = p.items.first {
                    let next: String? = lead.sets.first.flatMap { s in s.weightKg.flatMap { $0 > 0 ? tr("{0} {1} × {2} next", lead.exercise.name, Units.w($0), s.reps) : nil } }
                    Text([p.items.count == 1 ? tr("1 exercise") : tr("{0} exercises", p.items.count), tr("about {0} min", p.estimatedMinutes), next].compactMap { $0 }.joined(separator: " · "))
                        .font(Typo.body).foregroundStyle(Color(hex: 0xDCE6FF))
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().tint(.white).controlSize(.small)
                    Text(tr("Updating today's plan…")).font(Typo.small).foregroundStyle(Color(hex: 0xDCE6FF))
                }
            }
            let canStart = model.active != nil || !(model.plan?.items.isEmpty ?? true)
            Button {
                if model.active == nil { model.startPlannedWorkout() }
                goToWorkout()
            } label: {
                Text(model.active != nil ? tr("Resume workout") : tr("Start workout"))
                    .font(Typo.headline).foregroundStyle(Color(hex: 0x1E3A8A))
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(.white.opacity(canStart ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain).disabled(!canStart).padding(.top, 12)
            Button { showPlan = true } label: {
                Text(tr("See the plan · change or swap")).font(Typo.label).foregroundStyle(Color(hex: 0xDCE6FF)).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(todayGradient, in: RoundedRectangle(cornerRadius: 22))
    }

    private func nudge(_ title: String, _ sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "star.fill").foregroundStyle(Color(hex: 0xF5B83D))
                .frame(width: 36, height: 36).background(Color(hex: 0x2A2312), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                Text(sub).font(Typo.small).foregroundStyle(Brand.muted)
            }
            Spacer()
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Train

struct TrainView: View {
    @Environment(AppModel.self) private var model
    let goToWorkout: () -> Void
    @State private var programs = false
    @State private var routines = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("Train")).font(Typo.jakarta(28, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink).padding(.top, 14)
                    if model.active != nil {
                        PrimaryButton(title: tr("Resume workout"), action: goToWorkout)
                    }
                    todayRow
                    row("plus", tr("Start empty"), tr("Add exercises as you go"), enabled: model.active == nil) {
                        model.startEmptyWorkout(); goToWorkout()
                    }
                    row("list.bullet", tr("Pick a routine"), model.routines.isEmpty ? tr("Make your own list of exercises") : tr("{0} saved routines", model.routines.count)) { routines = true }
                    if !model.routines.isEmpty {
                        HStack {
                            Text(tr("MY ROUTINES")).font(Typo.caps).foregroundStyle(Brand.muted)
                            Spacer()
                            Button(tr("See all")) { routines = true }.font(Typo.label)
                        }
                        ForEach(model.routines.prefix(3)) { r in routineRow(r) }
                    }
                    HStack {
                        Text(tr("PROGRAMS")).font(Typo.caps).foregroundStyle(Brand.muted)
                        Spacer()
                        Button(tr("Browse")) { programs = true }.font(Typo.label)
                    }
                    let pv = model.programView
                    row("slider.horizontal.3", pv?.program.name ?? tr("No program yet"), {
                        guard let pv else { return tr("Pick one, or let the coach choose each day") }
                        if pv.locked { return tr("Part of Pro") }
                        if let w = pv.progress.weeks { return tr("Active · week {0} of {1}", pv.progress.week, w) }
                        return tr("Active")
                    }()) { programs = true }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Brand.page)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $programs) { ProgramsTab(onStarted: { programs = false }, startOnRoutines: false, showsDone: true) }
            .sheet(isPresented: $routines) { ProgramsTab(onStarted: { routines = false; goToWorkout() }, startOnRoutines: true, showsDone: true) }
        }
    }

    private var todayRow: some View {
        let pv = model.programView
        let p = model.plan
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(pv.flatMap { $0.locked ? nil : tr("FROM YOUR PROGRAM · {0}", $0.program.name.uppercased()) } ?? tr("PICKED BY THE COACH"))
                    .font(Typo.caps).foregroundStyle(Brand.blueInk)
                Text(tr("Start today's workout")).font(Typo.headline).foregroundStyle(Brand.ink)
                Text([p?.title, pv.flatMap { v in v.locked ? nil : v.progress.weeks.map { tr("week {0} of {1}", v.progress.week, $0) } }].compactMap { $0 }.joined(separator: " · "))
                    .font(Typo.small).foregroundStyle(Brand.blueInk)
            }
            Spacer()
            Button(tr("Start")) { model.startPlannedWorkout(); goToWorkout() }
                .buttonStyle(.borderedProminent)
                .disabled(model.active != nil || (p?.items.isEmpty ?? true))
        }
        .padding(16)
        .background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.blueBorder))
    }

    private func routineRow(_ r: Routine) -> some View {
        let names = Dictionary(model.exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let list = r.items.compactMap { names[$0.exerciseId] }
        return HStack(spacing: 12) {
            Text(String(r.name.prefix(1)).uppercased()).font(Typo.headline).foregroundStyle(Brand.blueInk)
                .frame(width: 36, height: 36).background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(r.name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
                Text(list.prefix(3).joined(separator: " · ") + (r.items.count > 3 ? " · " + tr("{0} more", r.items.count - 3) : ""))
                    .font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
            }
            Spacer()
            Button(tr("Start")) { model.startRoutine(r); goToWorkout() }.disabled(model.active != nil)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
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

private extension TrainView {
    func row(_ icon: String, _ title: String, _ sub: String, enabled: Bool = true, _ action: @escaping () -> Void) -> some View {
        settingsRow(icon, title, sub, enabled: enabled, action)
    }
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
