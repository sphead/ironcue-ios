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
    @State private var routines = false
    @State private var balance = false
    @State private var showPro = false
    @State private var askReminders = !Notifier.settings.asked
    @State private var tip = TipCache.current

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    // This week as a barbell: a plate for each workout. Edge to edge, like the design.
                    if let g = model.weekGoal { BarbellHero(done: g.workouts, target: g.target).padding(.horizontal, -16) }
                    if model.legal.clearanceAdvised {
                        Text(tr("Reminder: your health check suggested talking to a doctor before training hard. Until you have, keep the effort light and stop if you feel unwell."))
                            .font(Typo.small).foregroundStyle(Brand.warnInk).padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Brand.warnBg, in: RoundedRectangle(cornerRadius: 14))
                    }
                    ProRenewalCard()
                    ProgramPausedCard()
                    todayCard
                    if !brandNew {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                if model.active == nil { QuickChip(icon: "plus", label: tr("Empty workout")) { model.startEmptyWorkout(); goToWorkout() } }
                                QuickChip(icon: "list.bullet", label: tr("My routines")) { routines = true }
                                QuickChip(icon: "figure.arms.open", label: tr("Muscle balance")) { balance = true }
                            }
                            .padding(.horizontal, 16).padding(.vertical, 1)
                        }
                        .padding(.horizontal, -16)
                    }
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
            .tabPage()
            .toolbar(.hidden, for: .navigationBar)
            .task {
                // This week's tip: from the Following feed, checked at most once a day.
                if model.account != nil && TipCache.dueForCheck, case .ok(let list) = await SocialAPI.feed(discover: false) { TipCache.save(list) }
                tip = TipCache.current
            }
            .sheet(isPresented: $routines) { ProgramsTab(onStarted: { routines = false; goToWorkout() }, startOnRoutines: true, showsDone: true, single: true) }
            .navigationDestination(isPresented: $balance) {
                ScrollView { MuscleBalanceCard { showPro = true }.padding(16) }
                    .sheet(isPresented: $showPro) { NavigationStack { ProView() } }
                    .background(Brand.page).navigationTitle(tr("Muscle balance")).navigationBarTitleDisplayMode(.inline)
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
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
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
            Text(label).font(Typo.caps).foregroundStyle(Brand.link)
            if let p = model.plan {
                Text(p.items.isEmpty ? tr("Rest day") : p.title).font(Typo.jakarta(30, .heavy, relativeTo: .title)).foregroundStyle(Brand.ink)
                if !p.items.isEmpty {
                    Text([p.items.count == 1 ? tr("1 exercise") : tr("{0} exercises", p.items.count), tr("about {0} min", p.estimatedMinutes)].joined(separator: " · "))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                    HStack(spacing: 8) {
                        ForEach(Array(p.items.prefix(3).enumerated()), id: \.offset) { _, item in
                            ExerciseThumb(name: item.exercise.name, size: 50).frame(width: 56, height: 56)
                                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                .accessibilityElement().accessibilityLabel(item.exercise.name + ", " + setsLine(item))
                        }
                        if p.items.count > 3 {
                            Text(verbatim: "+\(p.items.count - 3)").font(Typo.bodyBold).foregroundStyle(Brand.blueInk)
                                .frame(width: 56, height: 56).background(Brand.blueSoft, in: RoundedRectangle(cornerRadius: 16))
                        }
                    }
                    .padding(.top, 10)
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
            .padding(.top, 14)
            if !(model.plan?.items.isEmpty ?? true) {
                HStack {
                    Button(tr("See the full plan")) { showPlan = true }.tint(Brand.link)
                    Spacer()
                    Button(tr("Change or swap")) { showPlan = true }.tint(Brand.muted)
                }
                .font(Typo.label).frame(minHeight: 44)
            }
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
                    dayPills
                    todayCard
                    HStack(spacing: 8) {
                        tile("list.bullet", tr("Routines")) { routines = true }
                        tile("book", tr("Programs")) { programs = true }
                        tile("plus", tr("Empty"), enabled: model.active == nil, label: tr("Empty workout")) { model.startEmptyWorkout(); goToWorkout() }
                        tile("magnifyingglass", tr("Exercises")) { browse = true }
                    }
                    beatCard
                    if !model.history.isEmpty {
                        Text(tr("RECENT")).font(Typo.caps).foregroundStyle(Brand.muted).padding(.top, 6)
                        ForEach(model.history.prefix(2)) { h in recentRow(h) }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .tabPage()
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

    /// This week's days: today is lit; a later one can be done today instead (they swap places).
    @ViewBuilder private var dayPills: some View {
        let week = model.programWeek
        if week.count > 1, model.active == nil {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(week, id: \.position) { d in
                        Button { if d.state == .later { model.swapProgramDay(d.position) } } label: {
                            VStack(spacing: 2) {
                                Text(d.state == .done ? tr("Done") + " ✓" : d.state == .today ? tr("Today") : tr("Later")).font(Typo.small.weight(.semibold))
                                    .foregroundStyle(d.state == .done ? Brand.up : d.state == .today ? Brand.link : Brand.muted)
                                Text(d.day.title).font(Typo.bodyBold).foregroundStyle(d.state == .done ? Brand.muted : Brand.ink)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(d.state == .today ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
                            .overlay(RoundedRectangle(cornerRadius: 20).stroke(d.state == .today ? Brand.blueBorder : Brand.line))
                        }
                        .buttonStyle(.plain).disabled(d.state == .done)
                        .accessibilityAddTraits(d.state == .today ? .isSelected : [])
                    }
                }
            }
        }
    }

    /// Today's workout: the muscles it trains, how long you have, and Start.
    private var todayCard: some View {
        let p = model.plan
        let running = model.active != nil
        let rest = !running && (p?.items.isEmpty ?? true)
        var heat: [String: Double] = [:]
        for i in p?.items ?? [] { for g in MuscleWeek.bodyGroups(i.exercise.muscle) { heat[g] = 1 } }
        let label: String = {
            if running { return tr("IN PROGRESS") }
            if let v = model.programView, !v.locked, let w = v.progress.weeks { return tr("{0} · WEEK {1} OF {2}", v.program.name.uppercased(), v.progress.week, w) }
            return tr("PICKED BY THE COACH")
        }()
        return RedCard(hot: true) {
            if !heat.isEmpty {
                Body3DView(slots: [BodySlot(female: model.bodyFemale), BodySlot(female: model.bodyFemale, back: true)], heat: heat,
                           accent: UIColor(Brand.blue), label: tr("Muscles in today's workout"))
                    .frame(maxWidth: .infinity).frame(height: 210)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(Typo.small.weight(.heavy)).foregroundStyle(Brand.link)
                Text(rest ? (p == nil ? tr("Updating today's plan…") : tr("Rest day")) : model.active?.title ?? p?.title ?? "")
                    .font(Typo.jakarta(28, .heavy, relativeTo: .title)).foregroundStyle(Brand.ink)
                if !rest, !running, let p {
                    Text((p.items.count == 1 ? tr("1 exercise") : tr("{0} exercises", p.items.count)) + " · " + tr("about {0} min", p.estimatedMinutes))
                        .font(Typo.body).foregroundStyle(Brand.muted)
                }
            }
            if !running && !rest {
                HStack(spacing: 12) {
                    Text(tr("Minutes")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    Segments(options: [(30, "30"), (45, "45"), (60, "60"), (0, tr("Full"))], selected: model.profile?.sessionMinutes ?? 0) { model.setSessionMinutes($0 > 0 ? $0 : nil) }
                }
            }
            if !rest {
                PrimaryButton(title: running ? tr("Resume workout") : tr("Start workout")) {
                    if !running { model.startPlannedWorkout() }
                    goToWorkout()
                }
            }
        }
    }

    @ViewBuilder private var beatCard: some View {
        let rows: [(String, (Double, Int), (Double, Int))] = model.active != nil ? [] : Array((model.plan?.items ?? []).compactMap { i -> (String, (Double, Int), (Double, Int))? in
            guard let last = model.lastSet(of: i.exercise.id), last.0 > 0, let goal = i.sets.first, let kg = goal.weightKg, kg > 0 else { return nil }
            return (i.exercise.name, last, (kg, goal.reps))
        }.prefix(3))
        if !rows.isEmpty {
            RedCard {
                Text(tr("Try to beat last time")).font(Typo.title).foregroundStyle(Brand.ink)
                ForEach(Array(rows.enumerated()), id: \.offset) { _, x in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(x.0).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            Text(tr("Last time {0}", "\(Units.w(x.1.0)) × \(x.1.1)")).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        Spacer()
                        Text("\(Units.num(x.2.0)) × \(x.2.1)").font(Typo.number(28)).foregroundStyle(Brand.ink)
                    }
                }
                Text(tr("Suggestions only. You decide what to lift.")).font(Typo.small).foregroundStyle(Brand.muted)
            }
        }
    }

    private func tile(_ icon: String, _ title: String, enabled: Bool = true, label: String? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(Brand.link).frame(height: 26)
                Text(title).font(Typo.small.weight(.semibold)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 2).frame(maxWidth: .infinity, minHeight: 84)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
            .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(SquishStyle()).disabled(!enabled).accessibilityLabel(label ?? title)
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
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - You

private enum YouPage: Hashable { case settings, training, notifications, privacy, invite, plates, profile, section(AccountSection), badges }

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
                    UserPageView(username: username, embedded: true, onEdit: { path.append(.profile) }, onBadges: { path.append(.badges) })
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
                        BadgeShelf { path.append(.badges) }
                    }
                    .padding(20)
                    Spacer()
                }
            }
            .tabPage()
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
                case .badges: TrophiesView()
                case .section(let s): AccountView(section: s)
                }
            }
        }
    }

    private var settingsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let p = model.socialProfile {
                    Button { path.append(.profile) } label: {
                        RedCard {
                            HStack(spacing: 14) {
                                Avatar(name: p.displayName, size: 56, username: p.username)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.displayName).font(Typo.title).foregroundStyle(Brand.ink).lineLimit(1)
                                    Text("@\(p.username) · " + (p.isPublic ? tr("Public") : tr("Private"))).font(Typo.small).foregroundStyle(Brand.muted)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                RowGroup(title: tr("TRAINING"), rows: [
                    CardRow(icon: "target", title: tr("Training"), sub: model.profile.map { [$0.goal.label, tr("{0} days", $0.daysPerWeek)].joined(separator: " · ") } ?? tr("Goal, days, equipment")) { path.append(.training) },
                    CardRow(icon: "circle.grid.2x1", title: tr("Plates"), sub: tr("Your bar and plates")) { path.append(.plates) },
                ])
                RowGroup(title: tr("APP"), rows: [
                    CardRow(icon: "paintpalette", title: tr("Look and units"), sub: [(AppTheme(rawValue: theme) ?? .system).label, Units.label].joined(separator: " · ")) { path.append(.section(.look)) },
                    CardRow(icon: "bell", title: tr("Notifications"), sub: tr("Reminders and recap")) { path.append(.notifications) },
                    CardRow(icon: "lock", title: tr("Privacy"), sub: model.socialProfile.map { $0.isPublic ? tr("Public profile") : tr("Private profile") } ?? tr("Nothing shared")) { path.append(.privacy) },
                    CardRow(icon: "externaldrive", title: tr("Your data"), sub: nil) { path.append(.section(.data)) },
                ])
                RowGroup(title: tr("MORE"), rows: [
                    CardRow(icon: "star", title: tr("Pro and backup"), sub: model.pro ? tr("Pro is on") : tr("Free · see what Pro adds")) { path.append(.section(.pro)) },
                    CardRow(icon: "gift", title: tr("Invite friends"), sub: nil) { path.append(.invite) },
                    CardRow(icon: "questionmark.circle", title: tr("Help"), sub: nil) { path.append(.section(.help)) },
                    CardRow(icon: "person", title: tr("Account"), sub: nil) { path.append(.section(.account)) },
                ])
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
        }
        .background(Brand.page)
        .navigationTitle(tr("Settings"))
        .navigationBarTitleDisplayMode(.inline)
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
                        Text(tr("TIP OF THE WEEK")).font(Typo.caps).foregroundStyle(Brand.link)
                        Text(OfficialTips.text(tip) ?? "").font(Typo.small).foregroundStyle(Brand.ink).lineLimit(open ? nil : 1).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
                }
                if open { Text(OfficialTips.disclaimer).font(Typo.caps).foregroundStyle(Brand.muted).multilineTextAlignment(.leading) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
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
                Text(tr("Program paused")).font(Typo.caps).foregroundStyle(Brand.link)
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
