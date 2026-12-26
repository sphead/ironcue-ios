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
                    // The Forge: your iron, shaped a little by every workout of the program.
                    forge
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
            StepsLine()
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

    @ViewBuilder private var forge: some View {
        let v = model.programView, (piece, stage) = model.forge
        VStack(spacing: 2) {
            IronShow(act: .yours(piece, stage: stage), iron: 250, spin: true, from: shapeBefore).frame(maxWidth: .infinity).frame(height: 236)
                .id(piece)
            if model.active == nil, stage < Forge.stages, let kg = TodayLift.kg(model.plan) {
                VStack(spacing: 0) {
                    Text(tr("Today you lift about")).font(Typo.small).foregroundStyle(Brand.muted)
                    Text(TodayLift.round(Units.toDisplay(kg)).formatted(.number.locale(Locale(identifier: I18n.lang))) + " " + Units.label).font(Typo.jakarta(34, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.hotInk)
                    if let t = RealThing.text(kg) { Text(t).font(Typo.small).foregroundStyle(Brand.muted) }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            } else { Text(stage == 0 ? tr("Raw iron. Your first workout starts to shape it.")
                 : stage >= Forge.stages ? tr("Finished. It's on your shelf.")
                 : v?.progress.weeks.map { tr("Week {0} of {1} · every workout shapes it", v?.progress.week ?? 1, $0) } ?? tr("Every workout shapes it"))
                .font(Typo.small).foregroundStyle(Brand.muted).frame(maxWidth: .infinity) }
        }
        .onAppear { noteShape(piece, stage) }
        .onChange(of: stage) { _, n in noteShape(piece, n) }
    }

    /// When a workout changed the shape, the old one gives way to the new one, once.
    private var shapeBefore: Int? {
        let (piece, stage) = model.forge, seen = UserDefaults.standard.string(forKey: "forgeSeen") ?? ""
        guard seen.hasPrefix(piece.rawValue), let n = Int(seen.dropFirst(piece.rawValue.count)) else { return nil }
        let old = Forge.turning(n)
        return old < Forge.turning(stage) ? old : nil
    }
    private func noteShape(_ piece: IronPiece, _ stage: Int) {
        DispatchQueue.main.async { UserDefaults.standard.set(piece.rawValue + String(stage), forKey: "forgeSeen") }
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
                            ExerciseThumb(name: item.exercise.name, size: 56)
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
            .fluidSource("start")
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
    @State private var fromTrain = false
    @State private var days = false
    @State private var time = false
    @Environment(\.fluidSpace) private var space

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("Train")).font(Typo.jakarta(28, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink).padding(.top, 14)
                    todayCard
                    links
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
            .sheet(isPresented: $days) { daySheet }
            .sheet(isPresented: $time) { timeSheet }
            .sheet(isPresented: $programs) { ProgramsTab(onStarted: { programs = false }, startOnRoutines: false, showsDone: true, single: true) }
            .sheet(isPresented: $routines) { ProgramsTab(onStarted: { routines = false; goToWorkout() }, startOnRoutines: true, showsDone: true, single: true) }
            // Exercises: browse the library; picking one opens its page (pictures, how-to, your progress).
            .sheet(isPresented: $browse, onDismiss: { if let p = picked { picked = nil; page = p } }) {
                ExercisePicker(exercises: model.exercises, onPick: { picked = $0 }, equipment: model.profile?.equipment, title: tr("Exercises"))
            }
            .sheet(item: $page, onDismiss: { fromTrain = false }) { ExercisePage(exercise: $0).fluidPage(fromTrain ? "train-" + $0.name : nil, space) }
        }
    }

    /// Today's workout on one card: which program, its exercises as pictures, how long you have, and Start.
    private var todayCard: some View {
        let p = model.plan
        let running = model.active != nil
        let rest = !running && (p?.items.isEmpty ?? true)
        let label: String = {
            if running { return tr("IN PROGRESS") }
            if let v = model.programView, !v.locked, let w = v.progress.weeks { return tr("{0} · WEEK {1} OF {2}", v.program.name.uppercased(), v.progress.week, w) }
            return tr("PICKED BY THE COACH")
        }()
        return RedCard(hot: true) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(label).font(Typo.small.weight(.heavy)).foregroundStyle(Brand.link).frame(maxWidth: .infinity, alignment: .leading)
                    if !running, model.programWeek.contains(where: { $0.state == .later }) {
                        Button(tr("Change day")) { days = true }.font(Typo.label).foregroundStyle(Brand.link).buttonStyle(.plain).frame(minHeight: 44)
                    }
                }
                Text(rest ? (p == nil ? tr("Updating today's plan…") : tr("Rest day")) : model.active?.title ?? p?.title ?? "")
                    .font(Typo.jakarta(28, .heavy, relativeTo: .title)).foregroundStyle(Brand.ink)
            }
            if !rest, !running, let p {
                pictures(p.items)
                HStack(spacing: 10) {
                    Text(p.items.count == 1 ? tr("1 exercise") : tr("{0} exercises", p.items.count)).font(Typo.body).foregroundStyle(Brand.muted).frame(maxWidth: .infinity, alignment: .leading)
                    Button { time = true } label: {
                        HStack(spacing: 6) {
                            Text(tr("{0} min", p.estimatedMinutes)).font(Typo.bodyBold)
                            Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(Brand.muted)
                        }
                        .foregroundStyle(Brand.ink).padding(.horizontal, 16).frame(minHeight: 44)
                        .background(Brand.card, in: Capsule()).overlay(Capsule().stroke(Brand.line)).contentShape(Capsule())
                    }
                    .buttonStyle(SquishStyle())
                    .accessibilityLabel(tr("about {0} min", p.estimatedMinutes)).accessibilityHint(tr("How long do you have?"))
                }
            }
            if !rest {
                PrimaryButton(title: running ? tr("Resume workout") : tr("Start workout")) {
                    if !running { model.startPlannedWorkout() }
                    goToWorkout()
                }
                .fluidSource("start")
            }
        }
    }

    /// Up to four pictures; with more exercises, three and "+2". A picture opens how to do it.
    private func pictures(_ items: [PlannedExercise]) -> some View {
        let shown = Array(items.prefix(items.count > 4 ? 3 : 4))
        return HStack(spacing: 8) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, it in
                Button { fromTrain = true; page = it.exercise } label: {
                    GeometryReader { g in ExerciseThumb(name: it.exercise.name, size: g.size.width) }.aspectRatio(1, contentMode: .fit).contentShape(Rectangle())
                }
                .buttonStyle(SquishStyle()).fluidSource("train-" + it.exercise.name)
                .accessibilityLabel(it.exercise.name).accessibilityHint(tr("How to do it"))
            }
            if items.count > 4 {
                Text("+\(items.count - 3)").font(Typo.number(26)).foregroundStyle(Brand.link)
                    .frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                    .background(Brand.card, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.line))
            }
            // Fewer than four: the pictures keep their size.
            ForEach(0..<max(0, 4 - items.count), id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit) }
        }
    }

    /// Everything else you can start or look up, one line each.
    private var links: some View {
        VStack(spacing: 0) {
            link("list.bullet", tr("My routines")) { routines = true }
            Divider().overlay(Brand.line)
            link("book", tr("Programs")) { programs = true }
            Divider().overlay(Brand.line)
            link("magnifyingglass", tr("All exercises")) { browse = true }
            if model.active == nil {
                Divider().overlay(Brand.line)
                link("plus", tr("Start an empty workout")) { model.startEmptyWorkout(); goToWorkout() }
            }
        }
        .padding(.horizontal, 16)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }

    private func link(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(Brand.link).frame(width: 26)
                Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Brand.muted)
            }
            .frame(minHeight: 56).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// This week's days: a later one can be done today instead (they swap places).
    private var daySheet: some View {
        PickSheet(title: tr("Which day?")) {
            ForEach(model.programWeek, id: \.position) { d in
                PickRow(title: d.day.title, note: d.state == .done ? tr("Done") : d.state == .today ? tr("Today") : tr("Later"), on: d.state == .today, enabled: d.state != .done) {
                    if d.state == .later { model.swapProgramDay(d.position) }
                    days = false
                }
            }
        }
    }

    private var timeSheet: some View {
        let now = model.profile?.sessionMinutes ?? 0
        return PickSheet(title: tr("How long do you have?")) {
            ForEach([30, 45, 60, 0], id: \.self) { m in
                PickRow(title: m == 0 ? tr("The full workout") : tr("{0} min", m), note: nil, on: m == now) { model.setSessionMinutes(m > 0 ? m : nil); time = false }
            }
        }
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

/// A short list to pick one thing from, just tall enough for its rows.
struct PickSheet<Rows: View>: View {
    let title: String
    @ViewBuilder let rows: () -> Rows
    @State private var height: CGFloat = 320
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(Typo.title).foregroundStyle(Brand.ink).padding(.bottom, 4)
                rows()
            }
            .padding(.horizontal, 18).padding(.top, 26).padding(.bottom, 16)
            .background(GeometryReader { g in Color.clear.onAppear { height = g.size.height }.onChange(of: g.size.height) { _, h in height = h } })
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Brand.page)
        .presentationDetents([.height(height), .large]).presentationDragIndicator(.visible)
    }
}

struct PickRow: View {
    let title: String, note: String?, on: Bool
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).font(Typo.bodyBold).foregroundStyle(enabled ? Brand.ink : Brand.muted).frame(maxWidth: .infinity, alignment: .leading)
                if let note { Text(note).font(Typo.small).foregroundStyle(Brand.muted) }
                if on { Image(systemName: "checkmark").font(.subheadline.weight(.bold)).foregroundStyle(Brand.link) }
            }
            .padding(.horizontal, 16).frame(minHeight: 54)
            .background(on ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(on ? Brand.blueBorder : Brand.line)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - You


/// You = your own profile, like a social profile: the bell and a gear for Settings sit in the top bar.
struct YouView: View {
    @Environment(AppModel.self) private var model
    var goToWorkout: () -> Void = {}
    @State private var path: [YouPage] = []
    @State private var saved = false

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                HStack {
                    Text(model.socialProfile.map { "@\($0.username)" } ?? tr("You")).font(Typo.jakarta(28, .heavy, relativeTo: .largeTitle)).foregroundStyle(Brand.ink).lineLimit(1)
                    Spacer()
                    if model.socialProfile != nil {
                        Button { saved = true } label: { Image(systemName: "bookmark").font(.title3).foregroundStyle(Brand.ink).frame(width: 44, height: 44) }.accessibilityLabel(tr("Saved"))
                    }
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
            .navigationDestination(for: YouPage.self) { p in YouPageView(page: p, path: $path) }
            .sheet(isPresented: $saved) { SavedPostsView(goToWorkout: { saved = false; goToWorkout() }) }
        }
    }
}

// MARK: - Privacy and safety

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
