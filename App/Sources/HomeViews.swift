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
    @State private var resting = false
    @State private var askReminders = !Notifier.settings.asked
    @State private var tip = TipCache.current

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    // The workout is the headline, and your iron stands beside it: shaped a little by every workout.
                    today
                    if model.legal.clearanceAdvised {
                        Text(tr("Reminder: your health check suggested talking to a doctor before training hard. Until you have, keep the effort light and stop if you feel unwell."))
                            .font(Typo.small).foregroundStyle(Brand.warnInk).padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Brand.warnBg, in: RoundedRectangle(cornerRadius: 12))
                    }
                    ProRenewalCard()
                    ProgramPausedCard()
                    if !brandNew {
                        WeekStripRow(days: WeekStrip.compute(trainedAt: model.history.map(\.workout.startedAt), now: Date()), goal: nil).padding(.vertical, 6)
                            .accessibilityElement(children: .contain).accessibilityLabel(model.weekGoal.map { $0.target == 1 ? tr("{0} of 1 workout", $0.workouts) : tr("{0} of {1} workouts", $0.workouts, $0.target) } ?? "")
                        // While a workout is open, only it matters: the rest comes back when you're done.
                        if model.active == nil {
                            // Friends or crew training right now: only when someone is.
                            if !friends.trainingNow.isEmpty { TrainingNowStrip(onAdd: openCommunity, goToWorkout: goToWorkout) }
                            CrewHomeRow(onOpen: openCommunity)
                            StepsLine()
                            FirstWeekCard()
                            if let t = tip { TipRow(tip: t) }
                            if askReminders { ReminderInviteCard(daysPerWeek: model.profile?.daysPerWeek) { askReminders = false } }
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
            .navigationDestination(isPresented: $showPlan) {
                CoachView(goToWorkout: { showPlan = false; goToWorkout() }, openPrograms: {}, embedded: true)
            }
        }
    }

    /// No workout logged yet and none running.
    private var brandNew: Bool { model.history.isEmpty && model.active == nil }

    /// How big the headline can be so its longest word stays clear of the iron.
    private static func headSize(_ t: String) -> CGFloat {
        switch t.split(separator: " ").map(\.count).max() ?? 0 { case 0...6: 66; case 7...8: 56; case 9...10: 46; case 11...13: 37; default: 30 }
    }

    /// The words beside the iron: the workout, or the set you're at.
    private var words: (head: String, lines: [String]) {
        if let w = model.active {
            let done = w.sets.filter(\.completed).count, all = w.sets.count
            let head = all == 0 ? w.title : done >= all ? tr("All sets done") : resting ? tr("Set {0} next", done + 1) : tr("Set {0} of {1}", done + 1, all)
            return (head, [resting ? tr("You're resting") : tr("{0} is still open", w.title)])
        }
        guard let p = model.plan else { return (tr("Today"), [tr("Updating today's plan…")]) }
        if p.items.isEmpty { return (tr("Rest day"), [tr("Every workout shapes it")]) }
        let min = tr("{0} min", p.estimatedMinutes)
        if brandNew { return (tr("Your first workout"), [p.title + ", " + min, tr("The iron starts rough")]) }
        var lines = [(p.items.count == 1 ? tr("1 exercise") : tr("{0} exercises", p.items.count)) + ", " + min]
        if let kg = TodayLift.kg(p) { lines.append(tr("About {0} today", TodayLift.round(Units.toDisplay(kg)).formatted(.number.locale(Locale(identifier: I18n.lang))) + " " + Units.label)) }
        if let v = model.programView, !v.locked, let weeks = v.progress.weeks { lines.append(tr("Week {0} of {1}", v.progress.week, weeks)) }
        return (p.title, lines)
    }

    /// Today: the workout in big letters, your iron huge beside it, and one button.
    private var today: some View {
        let (piece, stage) = model.forge, (head, lines) = words, ready = !(model.plan?.items.isEmpty ?? true)
        return VStack(spacing: 0) {
            ZStack(alignment: .leading) {
                // Half of it stands outside the screen on purpose: it's big, and the words keep their place.
                Color.clear.frame(height: 286).overlay(alignment: .trailing) {
                    IronShow(act: .yours(piece, stage: stage), iron: 330, spin: true, from: shapeBefore).frame(width: 384, height: 330).id(piece).offset(x: 196)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(head).font(Typo.page(Self.headSize(head))).lineSpacing(-6).foregroundStyle(Brand.ink).lineLimit(4).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                    VStack(alignment: .leading, spacing: 1) { ForEach(lines, id: \.self) { Text($0).font(Typo.body).foregroundStyle(Brand.muted) } }
                }
                .containerRelativeFrame(.horizontal, alignment: .leading) { w, _ in w * 0.48 }
                .accessibilityElement(children: .combine)
            }
            if model.active == nil {
                BigButton(tr("Start workout"), enabled: ready) { model.startPlannedWorkout(); goToWorkout() }.fluidSource("start")
                if ready {
                    HStack {
                        QuietWord(tr("Full plan")) { showPlan = true }
                        if brandNew { QuietWord(tr("Log my own")) { model.startEmptyWorkout(); goToWorkout() } } else { QuietWord(tr("Change or swap")) { showPlan = true } }
                    }
                }
            }
        }
        .modifier(RestWatch(endsAt: model.restEndsAt, resting: $resting) {})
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
            let hour = Calendar.current.component(.hour, from: Date())
            let hello = hour < 12 ? tr("Good morning") : (hour < 18 ? tr("Good afternoon") : tr("Good evening"))
            Text(first.map { tr("Hi {0}", $0) } ?? hello).font(Typo.jakarta(16)).foregroundStyle(Brand.muted)
            Spacer()
            BellButton()
            AccountButton()
        }
        .padding(.top, 8)
    }
}

/// A word to tap under the main button.
struct QuietWord: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View {
        Button(action: action) { Text(title).font(Typo.jakarta(15, .semibold)).foregroundStyle(Brand.ink).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle()) }.buttonStyle(.plain)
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
                    PageTitle(tr("Train")).padding(.top, 14)
                    todayCard
                    links
                    if !model.history.isEmpty {
                        Caption(tr("Recent"))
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
            if running { return tr("Still open") }
            if let v = model.programView, !v.locked, let w = v.progress.weeks { return tr("{0}, week {1} of {2}", v.program.name, v.progress.week, w) }
            return tr("Picked by the coach")
        }()
        return RedCard {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(label).font(Typo.body).foregroundStyle(Brand.muted).frame(maxWidth: .infinity, alignment: .leading)
                    if !running, model.programWeek.contains(where: { $0.state == .later }) {
                        Button(tr("Change day")) { days = true }.font(Typo.label).foregroundStyle(Brand.link).buttonStyle(.plain).frame(minHeight: 44)
                    }
                }
                Text(rest ? (p == nil ? tr("Updating today's plan…") : tr("Rest day")) : model.active?.title ?? p?.title ?? "")
                    .font(Typo.page(40)).foregroundStyle(Brand.ink)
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
                Color.clear.aspectRatio(1, contentMode: .fit).overlay { Text("+\(items.count - 3)").font(Typo.number(26)).foregroundStyle(Brand.link) }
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
    }

    private func link(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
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
            .modifier(GroupLook(pad: 8)).contentShape(Rectangle())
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
                Text(title).font(Typo.page(34)).foregroundStyle(Brand.ink).padding(.bottom, 4)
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
            .frame(minHeight: 54).overlay(alignment: .bottom) { Rectangle().fill(Brand.divider).frame(height: 1) }.contentShape(Rectangle())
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

    var body: some View { looks.boxed() }
    @ViewBuilder private var looks: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                HStack {
                    Text(model.socialProfile.map { "@\($0.username)" } ?? tr("You")).font(Typo.page(38)).foregroundStyle(Brand.ink).lineLimit(1)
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
            .modifier(GroupLook(pad: 14))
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
            .modifier(GroupLook(pad: 16))
            .sheet(isPresented: $showPro) { NavigationStack { ProView() } }
            .sheet(isPresented: $programs) { ProgramsTab(onStarted: { programs = false }, startOnRoutines: false, showsDone: true, single: true) }
        }
    }
}

private struct MineRef: Identifiable { let id: String }
