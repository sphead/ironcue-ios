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
    @State private var tip = TipCache.current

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
                    ProgramPausedCard()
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
                        if let t = tip { TipRow(tip: t) }
                        if askReminders && model.active == nil {
                            ReminderInviteCard(daysPerWeek: model.profile?.daysPerWeek) { askReminders = false }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Brand.page)
            .toolbar(.hidden, for: .navigationBar)
            .task {
                // This week's tip: from the Following feed, checked at most once a day.
                if model.account != nil && TipCache.dueForCheck, case .ok(let list) = await SocialAPI.feed(discover: false) { TipCache.save(list) }
                tip = TipCache.current
            }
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
            BellButton()
            AccountButton()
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
    @State private var recent: Int64?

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
            .navigationDestination(item: $recent) { id in WorkoutDetailView(workoutId: id) }
            .sheet(isPresented: $programs) { ProgramsTab(onStarted: { programs = false }, startOnRoutines: false, showsDone: true, single: true) }
            .sheet(isPresented: $routines) { ProgramsTab(onStarted: { routines = false; goToWorkout() }, startOnRoutines: true, showsDone: true, single: true) }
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
                Image(systemName: "play.fill").font(.title2).foregroundStyle(Color.white)
                Spacer(minLength: 12)
                Text(title).font(Typo.jakarta(22, .heavy, relativeTo: .title2)).foregroundStyle(Color.white).lineLimit(2)
                if !rest || running { Text(sub).font(Typo.small).foregroundStyle(Color.white.opacity(0.85)).lineLimit(1) }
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
                // Tile icons, option C: large, in your accent colour, no chip.
                Image(systemName: icon).font(.system(size: 30, weight: .semibold)).foregroundStyle(Brand.blue)
                    .frame(height: 40, alignment: .leading)
                Spacer(minLength: 10)
                Text(title).font(Typo.bodyBold).foregroundStyle(enabled ? Brand.ink : Brand.muted).lineLimit(1)
                Text(sub).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
        }
        .buttonStyle(SquishStyle()).disabled(!enabled)
        .accessibilityElement(children: .combine)
    }

    private func recentRow(_ h: HistoryItem) -> some View {
        let date = Date(timeIntervalSince1970: Double(h.workout.startedAt) / 1000)
        return Button { recent = h.workout.id } label: {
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

// MARK: - You

private enum YouPage: Hashable { case settings, training, notifications, privacy, invite, plates, profile, section(AccountSection) }

/// You = your own profile, like a social profile: the bell and a gear for Settings sit in the top bar.
struct YouView: View {
    @Environment(AppModel.self) private var model
    @State private var path: [YouPage] = []
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                HStack {
                    Text(model.socialProfile.map { "@\($0.username)" } ?? tr("You")).font(Typo.jakarta(28, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink).lineLimit(1)
                    Spacer()
                    BellButton()
                    Button { path.append(.settings) } label: {
                        Image(systemName: "gearshape").font(.title3).foregroundStyle(Brand.ink).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(tr("Settings"))
                }
                .padding(.horizontal, 16).padding(.top, 10)
                if let username = model.socialProfile?.username {
                    UserPageView(username: username, embedded: true, onEdit: { path.append(.profile) })
                } else {
                    VStack(spacing: 12) {
                        let name = model.profile?.displayName ?? tr("You")
                        Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()).font(Typo.jakarta(28, .heavy, relativeTo: .title))
                            .foregroundStyle(.white).frame(width: 72, height: 72).background(Brand.blue, in: Circle())
                        Text(name).font(Typo.headline).foregroundStyle(Brand.ink)
                        if model.account != nil {
                            Text(tr("Set up a profile to post your workouts and follow friends.")).foregroundStyle(Brand.muted).multilineTextAlignment(.center)
                            Button(tr("Set up my profile")) { path.append(.profile) }.buttonStyle(.borderedProminent)
                        } else {
                            Text(tr("Sign in to get a profile.")).foregroundStyle(Brand.muted)
                        }
                    }
                    .padding(20)
                    Spacer()
                }
            }
            .background(Brand.page)
            .toolbar(.hidden, for: .navigationBar)
            // Load your profile here too, so You never stays empty until Community has been opened.
            .task { if model.account != nil { await model.loadSocial() } }
            .navigationDestination(for: YouPage.self) { p in
                switch p {
                case .settings: settingsPage
                case .training: if let prof = model.profile { ProfileForm(isOnboarding: false, initial: prof) }
                case .notifications: Form { CommunityPushRows(); NotificationSettingsRows() }.navigationTitle(tr("Notifications"))
                case .privacy: PrivacyView(editProfile: { path.append(.profile) })
                case .invite: InviteView()
                case .plates: PlateCalculatorView()
                case .profile: ProfileEditor(asPage: true)
                case .section(let s): AccountView(section: s)
                }
            }
        }
    }

    private var settingsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    tile("target", tr("Training"), model.profile.map { [$0.goal.label, tr("{0} days", $0.daysPerWeek)].joined(separator: " · ") } ?? tr("Goal, days, equipment")) { path.append(.training) }
                    tile("paintpalette", tr("Look and units"), [(AppTheme(rawValue: theme) ?? .system).label, Units.label].joined(separator: " · ")) { path.append(.section(.look)) }
                    tile("star", tr("Pro and backup"), model.pro ? tr("Pro is on") : tr("Free · see what Pro adds")) { path.append(.section(.pro)) }
                    tile("lock", tr("Privacy"), model.socialProfile.map { $0.isPublic ? tr("Public profile") : tr("Private profile") } ?? tr("Nothing shared")) { path.append(.privacy) }
                    tile("bell", tr("Notifications"), tr("Reminders and recap")) { path.append(.notifications) }
                    tile("circle.grid.2x1", tr("Plates"), tr("Your bar and plates")) { path.append(.plates) }
                }
                HStack {
                    link(tr("Invite friends")) { path.append(.invite) }
                    Spacer()
                    link(tr("Your data")) { path.append(.section(.data)) }
                    Spacer()
                    link(tr("Help")) { path.append(.section(.help)) }
                    Spacer()
                    link(tr("Account")) { path.append(.section(.account)) }
                }
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(Brand.page)
        .navigationTitle(tr("Settings"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tile(_ icon: String, _ title: String, _ sub: String, enabled: Bool = true, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                // Tile icons, option C: large, in your accent colour, no chip.
                Image(systemName: icon).font(.system(size: 30, weight: .semibold)).foregroundStyle(Brand.blue)
                    .frame(height: 40, alignment: .leading)
                Spacer(minLength: 10)
                Text(title).font(Typo.bodyBold).foregroundStyle(enabled ? Brand.ink : Brand.muted).lineLimit(1)
                Text(sub).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
        }
        .buttonStyle(SquishStyle()).disabled(!enabled)
        .accessibilityElement(children: .combine)
    }

    private func recentRow(_ h: HistoryItem) -> some View {
        let date = Date(timeIntervalSince1970: Double(h.workout.startedAt) / 1000)
        return Button { recent = h.workout.id } label: {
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

// MARK: - You

private enum YouPage: Hashable { case training, notifications, privacy, invite, plates, profile, section(AccountSection) }

struct YouView: View {
    @Environment(AppModel.self) private var model
    @State private var showMine: String?
    @State private var path: [YouPage] = []
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(tr("You")).font(Typo.jakarta(28, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink)
                        Spacer()
                        BellButton()
                    }
                    .padding(.top, 14)
                    meCard
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        tile("target", tr("Training"), model.profile.map { [$0.goal.label, tr("{0} days", $0.daysPerWeek)].joined(separator: " · ") } ?? tr("Goal, days, equipment")) { path.append(.training) }
                        tile("paintpalette", tr("Look and units"), [(AppTheme(rawValue: theme) ?? .system).label, Units.label].joined(separator: " · ")) { path.append(.section(.look)) }
                        tile("star", tr("Pro and backup"), model.pro ? tr("Pro is on") : tr("Free · see what Pro adds")) { path.append(.section(.pro)) }
                        tile("lock", tr("Privacy"), model.socialProfile.map { $0.isPublic ? tr("Public profile") : tr("Private profile") } ?? tr("Nothing shared")) { path.append(.privacy) }
                        tile("bell", tr("Notifications"), tr("Reminders and recap")) { path.append(.notifications) }
                        tile("circle.grid.2x1", tr("Plates"), tr("Your bar and plates")) { path.append(.plates) }
                    }
                    HStack {
                        link(tr("Invite friends")) { path.append(.invite) }
                        Spacer()
                        link(tr("Your data")) { path.append(.section(.data)) }
                        Spacer()
                        link(tr("Help")) { path.append(.section(.help)) }
                        Spacer()
                        link(tr("Account")) { path.append(.section(.account)) }
                    }
                    .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Brand.page)
            .toolbar(.hidden, for: .navigationBar)
            // Load your profile here too, so You never stays empty until Community has been opened.
            .task { if model.account != nil { await model.loadSocial() } }
            .navigationDestination(for: YouPage.self) { p in
                switch p {
                case .training: if let prof = model.profile { ProfileForm(isOnboarding: false, initial: prof) }
                case .notifications: Form { CommunityPushRows(); NotificationSettingsRows() }.navigationTitle(tr("Notifications"))
                case .privacy: PrivacyView(editProfile: { path.append(.profile) })
                case .invite: InviteView()
                case .plates: PlateCalculatorView()
                case .profile: ProfileEditor(asPage: true)
                case .section(let s): AccountView(section: s)
                }
            }
        }
    }

    private func tile(_ icon: String, _ title: String, _ sub: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: icon).font(.system(size: 30, weight: .semibold)).foregroundStyle(Brand.blue).frame(height: 36, alignment: .leading)
                Spacer(minLength: 8)
                Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.85)
                Text(sub).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
        }
        .buttonStyle(SquishStyle())
        .accessibilityElement(children: .combine)
    }

    private func link(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action).font(Typo.label).foregroundStyle(Brand.muted).frame(minHeight: 44)
    }
}

// MARK: - Privacy and safety

struct PrivacyView: View {
    @Environment(AppModel.self) private var model
    @Environment(FriendsModel.self) private var friends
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
                    Section(tr("WHO CAN COMMENT ON YOUR POSTS")) {
                        Picker(tr("Who can comment"), selection: Binding(get: { s.commentsMode }, set: { var p = s; p.commentsMode = $0; save(p) })) {
                            Text(tr("Everyone")).tag("everyone"); Text(tr("Followers")).tag("followers")
                            Text(tr("Close friends")).tag("close"); Text(tr("Off")).tag("off")
                        }
                        .pickerStyle(.segmented)
                        Text(tr("Applies to all your posts, old and new.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                // Who sees you training (your crew and people you both follow), alerts and close friends.
                Section {
                    Button { friends.showFriends = true } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("Show when I'm training")).foregroundStyle(Brand.ink)
                            Text(friends.settings.visibility == "nobody" ? tr("Nobody · only people you invite") : friends.settings.visibility == "close" ? tr("Close friends") : tr("My crew + people I follow back"))
                                .font(Typo.small).foregroundStyle(Brand.muted)
                        }
                    }
                }
                // People you said "No, and don't ask me again" to. They can still follow you and see your posts.
                Section {
                    if friends.notAsking.isEmpty {
                        Text(tr("Nobody. When you say \"No, and don't ask me again\" to a request, they show up here.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                    ForEach(friends.notAsking) { n in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(n.name)
                                Text(tr("Since {0}", Date(timeIntervalSince1970: Double(n.since) / 1000).formatted(.dateTime.month(.abbreviated).day())))
                                    .font(Typo.small).foregroundStyle(Brand.muted)
                            }
                            Spacer()
                            Button(tr("Turn back on")) { friends.askAgain(n.userId) }.buttonStyle(.bordered)
                        }
                    }
                } header: { Text(tr("NOT ASKING ME TO TRAIN")) } footer: {
                    Text(tr("They can still follow you and see your posts. To stop everything, block them instead."))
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
        await friends.refresh()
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

// MARK: - Tip of the week (one row on Home)

/// The official weekly tip, remembered from the Following feed so Home can show it without its own feed.
/// Only the tip's number and time are kept; the text is in the app.
enum TipCache {
    private static let idKey = "tipOfWeekId", atKey = "tipOfWeekAt", checkedKey = "tipOfWeekChecked"
    static let week: Int64 = 7 * 86_400_000

    static func save(_ posts: [SocialAPI.Post]) {
        let d = UserDefaults.standard
        d.set(Date().timeIntervalSince1970, forKey: checkedKey)
        guard let t = posts.first(where: { $0.kind == "tip" && $0.official }), let id = t.tip,
              id >= 1, id <= OfficialTips.count else { return }
        d.set(id, forKey: idKey); d.set(Double(t.createdAt), forKey: atKey)
    }

    /// This week's tip number, or nil when there's none from the last 7 days.
    static var current: Int? {
        let d = UserDefaults.standard
        guard d.object(forKey: idKey) != nil else { return nil }
        let at = Int64(d.double(forKey: atKey)), id = d.integer(forKey: idKey)
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        return now - at <= week && id >= 1 && id <= OfficialTips.count ? id : nil
    }

    /// At most once a day from Home (signed in only).
    static var dueForCheck: Bool { Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: checkedKey) > 86_400 }
}

/// "💡 Tip of the week" as one row. Tap to read the whole tip (with the short safety note).
struct TipRow: View {
    let tip: Int
    @State private var open = false

    var body: some View {
        Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 10) {
                    Text("💡").accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("TIP OF THE WEEK")).font(Typo.caps).foregroundStyle(Brand.blue)
                        Text(OfficialTips.text(tip) ?? "").font(Typo.small).foregroundStyle(Brand.ink).lineLimit(open ? nil : 1).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
                }
                if open { Text(OfficialTips.disclaimer).font(Typo.caps).foregroundStyle(Brand.muted).multilineTextAlignment(.leading) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.line))
        }
        .buttonStyle(.plain)
        .accessibilityHint(open ? tr("Shows less") : tr("Shows the whole tip"))
    }
}


/// Pro ended while a Pro program was on (approved Dec 13): progress is kept; continue with Pro or pick a free program.
struct ProgramPausedCard: View {
    @Environment(AppModel.self) private var model
    @State private var showPro = false
    @State private var programs = false
    var body: some View {
        if let v = model.programView, v.locked {
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("Program paused")).font(Typo.caps).foregroundStyle(Brand.blue)
                Text(tr("Your program is paused because Pro ended.")).font(Typo.headline).foregroundStyle(Brand.ink)
                Text(tr("{0}: your progress and history are kept.", v.program.name)).font(Typo.small).foregroundStyle(Brand.muted)
                HStack(spacing: 8) {
                    Button(v.progress.weeks != nil ? tr("Get Pro to continue from week {0}", v.progress.week) : tr("Get Pro to continue")) { showPro = true }
                        .buttonStyle(.borderedProminent).tint(Brand.blue)
                    Button(tr("Pick a free program")) { programs = true }.buttonStyle(.bordered).tint(Brand.blue)
                }
                .font(Typo.label)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
            .sheet(isPresented: $showPro) { NavigationStack { ProView() } }
            .sheet(isPresented: $programs) { ProgramsTab(onStarted: { programs = false }, startOnRoutines: false, showsDone: true, single: true) }
        }
    }
}

private struct MineRef: Identifiable { let id: String }
