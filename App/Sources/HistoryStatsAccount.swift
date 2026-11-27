import SwiftUI
import Charts
import RepWiseCore

// MARK: - History

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var toDelete: HistoryItem?

    var body: some View {
        NavigationStack {
            Group {
                if model.history.isEmpty {
                    ContentUnavailableView(tr("Your history"), systemImage: "clock.arrow.circlepath",
                                           description: Text(tr("Finished workouts will show up here.")))
                } else {
                    List {
                        ForEach(model.history) { item in
                            NavigationLink { WorkoutDetailView(workoutId: item.id) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(item.workout.title).font(Typo.headline)
                                    Spacer()
                                    Text(dateText(item.workout.startedAt)).font(Typo.small).foregroundStyle(Brand.muted)
                                }
                                Text(tr("{0} min · {1} sets · {2} volume", item.durationMin, item.setCount, Units.whole(item.volumeKg)))
                                    .font(Typo.small).foregroundStyle(Brand.muted)
                                ForEach(item.lines, id: \.self) { Text($0).font(Typo.small) }
                            }
                            .padding(.vertical, 6)
                            }
                            .swipeActions {
                                Button(tr("Delete workout"), role: .destructive) { toDelete = item }
                            }
                        }
                    }
                }
            }
            .navigationTitle(tr("Your history"))
            .alert(tr("Delete workout?"), isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
                Button(tr("Cancel"), role: .cancel) { toDelete = nil }
                Button(tr("Delete"), role: .destructive) {
                    if let id = toDelete?.id { model.deleteWorkout(id) }
                    toDelete = nil
                }
            } message: {
                Text(tr("This also removes it from your stats and the coach's history."))
            }
        }
    }
}

// MARK: - Progress

struct StatsView: View {
    @Environment(AppModel.self) private var model
    @State private var selected: Int64?
    @State private var showPro = false

    var body: some View {
        let s = model.stats
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        tile(tr("Workouts"), "\(s.totalWorkouts)")
                        tile(tr("This week"), "\(s.workoutsThisWeek)")
                        tile(tr("Week volume"), Units.whole(s.volumeThisWeekKg))
                    }
                    if let st = model.streak { StreakCard(s: st) }
                    TrophiesCard()
                    BodyCard()
                    if model.pro {
                        ProgramCard()
                        GoalsCard()
                        if let r = model.recap { RecapCard(r: r) }
                    } else {
                        // What Pro would show, using their own numbers where we have them.
                        if let t = ProTeasers.forecast(s) {
                            LockedCard(title: tr("Plateau forecast"), blurb: t) { showPro = true }
                        }
                        LockedCard(title: tr("Training blocks and goals"), blurb: tr("4–8 week blocks and \"Bench 100 kg by June\" tracking.")) { showPro = true }
                        LockedCard(title: tr("Monthly recap"),
                                   blurb: ProTeasers.recap(model.recap, month: monthName()) ?? tr("Your month in numbers: volume, records, biggest gains.")) { showPro = true }
                    }
                    if let r = s.review { review(r) }
                    MuscleBalanceCard { showPro = true }
                    trend(s)
                    if model.pro {
                        AdvancedChartsCard(stats: s)
                    } else if !s.tracked.isEmpty {
                        LockedCard(title: tr("Advanced charts"),
                                   blurb: tr("Heaviest weight, most reps and volume for each lift, rep maxes, weekly sets per muscle and your training calendar.")) { showPro = true }
                    }
                    muscles(s)
                }
                .padding(16)
            }
            .background(Brand.page)
            .navigationTitle(tr("Your progress"))
            .navigationDestination(isPresented: $showPro) { ProView() }
        }
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased()).font(Typo.caps).foregroundStyle(Brand.muted)
            Text(value).font(Typo.number(28)).foregroundStyle(Brand.ink).minimumScaleFactor(0.6).lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.line))
    }

    private func pctChange(_ now: Double, _ before: Double) -> String {
        before > 0 ? "\(Fmt.signedOneDecimal((now - before) / before * 100))%" : "new"
    }

    private func review(_ r: WeeklyReview) -> some View {
        Card {
            Text(tr("Your week in review")).font(Typo.headline)
            Text(tr("{0}/{1} sessions · {2} volume", r.sessions, r.targetSessions, Units.whole(r.volumeKg)) +
                 (r.prevVolumeKg > 0 ? tr(" ({0} vs last week)", pctChange(r.volumeKg, r.prevVolumeKg)) : ""))
                .font(Typo.body)
            if !r.liftChanges.isEmpty {
                Text(tr("Strength changes (estimated max)")).font(Typo.label).padding(.top, 4)
                ForEach(r.liftChanges, id: \.exerciseId) { c in
                    let up = c.now >= c.before
                    Text("\(up ? "▲" : "▼") \(c.name): \(Units.num(c.before)) → \(Units.w(c.now)) (\(pctChange(c.now, c.before)))")
                        .font(Typo.small).foregroundStyle(up ? Brand.up : Brand.down)
                }
            }
            if let t = r.bestSessionTitle, let at = r.bestSessionAt {
                Text(tr("Best session: {0} on {1}", t, dateText(at))).font(Typo.small).foregroundStyle(Brand.muted)
            }
            if !r.undertrained.isEmpty {
                Text(tr("Under target: {0}", r.undertrained.map(\.label).joined(separator: ", "))).font(Typo.small).foregroundStyle(Brand.muted)
            }
            Text(tr("Focus for next week")).font(Typo.label).padding(.top, 4)
            ForEach(r.focus, id: \.self) { Text("• \($0)").font(Typo.small) }
        }
    }

    @ViewBuilder
    private func trend(_ s: StatsState) -> some View {
        Card {
            Text(tr("Strength trend (estimated max)")).font(Typo.headline)
            if s.tracked.isEmpty {
                Text(tr("Log a weighted exercise to see your strength trend.")).font(Typo.small).foregroundStyle(Brand.muted)
            } else {
                let id = selected.flatMap { sel in s.tracked.first { $0.id == sel }?.id } ?? s.tracked[0].id
                Picker(tr("Exercise"), selection: Binding(get: { id }, set: { selected = $0 })) {
                    ForEach(s.tracked) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu)
                let pts = s.e1rmSeries[id] ?? []
                if pts.count < 2 {
                    Text(tr("Log one more session of this exercise to see a trend.")).font(Typo.small).foregroundStyle(Brand.muted)
                } else {
                    Chart(pts, id: \.timestamp) { p in
                        LineMark(x: .value(tr("Date"), Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000)),
                                 y: .value(tr("Estimated max"), Units.toDisplay(p.value)))
                            .foregroundStyle(Brand.blue)
                        PointMark(x: .value(tr("Date"), Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000)),
                                  y: .value(tr("Estimated max"), Units.toDisplay(p.value)))
                            .foregroundStyle(Brand.blue)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartYAxisLabel(Units.label)
                    .frame(height: 180)
                    let latest = pts.last!.value
                    let best = pts.map(\.value).max()!
                    Text(tr("Latest {0} · Best {1}", Units.w(latest), Units.w(best))).font(Typo.small).foregroundStyle(Brand.muted)
                }
                if let f = s.forecasts[id] {
                    if model.pro {
                        Text(forecastText(f)).font(Typo.small).foregroundStyle(Brand.ink)
                    } else {
                        Button(tr("See when you'll hit your next milestone (Pro)")) { showPro = true }.font(Typo.label)
                    }
                }
            }
        }
    }

    private func forecastText(_ f: Forecast) -> String {
        if f.flat { return tr("Trend is flat. If it stays this way the coach will deload; you can also swap to a variation for a few weeks.") }
        let rate = "\(Fmt.signedOneDecimal(Units.toDisplay(f.kgPerWeek))) \(Units.label)"
        if let m = f.milestone, let eta = f.etaMillis {
            return tr("At this pace ({0}/week): {1} estimated max around {2}.", rate, Units.w(m), dateText(eta, .dateTime.month(.abbreviated).day().year()))
        }
        if let m = f.milestone { return tr("At this pace ({0}/week), {1} is more than a year away.", rate, Units.w(m)) }
        return tr("Trend: {0}/week.", rate)
    }

    private func muscles(_ s: StatsState) -> some View {
        Card {
            Text(tr("Sets per muscle, last 7 days")).font(Typo.headline)
            Text(tr("Target ≈ {0} hard sets per muscle per week for your goal.", s.weeklyTarget)).font(Typo.small).foregroundStyle(Brand.muted)
            ForEach(Array(s.weeklySets.enumerated()), id: \.offset) { _, pair in
                let m = pair.0
                let count = pair.1
                HStack(spacing: 10) {
                    Text(m.label).font(Typo.small).frame(width: 84, alignment: .leading)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Brand.divider)
                            Capsule().fill(count >= s.weeklyTarget ? Brand.up : Brand.blue)
                                .frame(width: g.size.width * min(1, Double(count) / Double(max(s.weeklyTarget, 1))))
                        }
                    }
                    .frame(height: 10)
                    Text("\(count)").font(Typo.label).frame(width: 28, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("{0}: {1} of {2} sets", m.label, count, s.weeklyTarget))
            }
        }
    }
}

// MARK: - Advanced charts (Pro)

struct AdvancedChartsCard: View {
    @Environment(AppModel.self) private var model
    let stats: StatsState
    @State private var exerciseId: Int64?
    @State private var metric: ChartMetric = .heaviest
    @State private var range: ChartRange = .quarter
    @State private var muscle: Muscle = .chest

    private var now: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    var body: some View {
        let id = exerciseId.flatMap { e in stats.tracked.first { $0.id == e }?.id } ?? stats.tracked.first?.id
        VStack(alignment: .leading, spacing: 14) {
            if let id {
                liftChart(id)
                repMaxes(id)
            }
            weeklyMuscle
            calendar
        }
    }

    private func display(_ v: Double) -> Double { metric.isWeight ? Units.toDisplay(v) : v }
    private func text(_ v: Double, _ m: ChartMetric) -> String {
        switch m {
        case .mostReps: return tr("{0} reps", Int(v))
        case .volume: return Units.whole(v)
        default: return Units.w(v)
        }
    }

    private func liftChart(_ id: Int64) -> some View {
        let pts = AdvancedCharts.series(model.completedSets, exerciseId: id, metric: metric, range: range, now: now)
        return Card {
            HStack {
                Text(tr("Advanced charts")).font(Typo.headline)
                ProBadge()
            }
            Picker(tr("Exercise"), selection: Binding(get: { id }, set: { exerciseId = $0 })) {
                ForEach(stats.tracked) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.menu)
            Picker(tr("Chart"), selection: $metric) {
                ForEach(ChartMetric.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker(tr("Range"), selection: $range) {
                ForEach(ChartRange.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            if pts.count < 2 {
                Text(tr("Not enough sessions in this range yet. Try a longer range.")).font(Typo.small).foregroundStyle(Brand.muted)
            } else {
                Chart(pts, id: \.timestamp) { p in
                    let d = Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000)
                    if metric == .volume {
                        BarMark(x: .value(tr("Date"), d, unit: .day), y: .value(metric.label, display(p.value)))
                            .foregroundStyle(Brand.blue)
                    } else {
                        LineMark(x: .value(tr("Date"), d), y: .value(metric.label, display(p.value))).foregroundStyle(Brand.blue)
                        PointMark(x: .value(tr("Date"), d), y: .value(metric.label, display(p.value))).foregroundStyle(Brand.blue)
                    }
                }
                .chartYScale(domain: .automatic(includesZero: metric == .volume))
                .chartYAxisLabel(metric.isWeight ? Units.label : tr("reps"))
                .frame(height: 190)
                let first = pts.first!.value, last = pts.last!.value
                let pct = first > 0 ? Int(((last - first) / first * 100).rounded()) : 0
                Text(tr("In this range: {0} → {1} ({2}{3}%)", text(first, metric), text(last, metric), pct >= 0 ? "+" : "", pct))
                    .font(Typo.small).foregroundStyle(pct >= 0 ? Brand.up : Brand.down)
            }
        }
    }

    @ViewBuilder private func repMaxes(_ id: Int64) -> some View {
        let rm = AdvancedCharts.repMaxes(model.completedSets, exerciseId: id, now: now)
        if !rm.isEmpty {
            Card {
                Text(tr("Your rep maxes")).font(Typo.headline)
                Text(tr("Estimated from your best set in the last 90 days.")).font(Typo.small).foregroundStyle(Brand.muted)
                HStack(spacing: 0) {
                    ForEach(rm, id: \.reps) { r in
                        VStack(spacing: 2) {
                            Text(tr("{0} RM", r.reps)).font(Typo.caps).foregroundStyle(Brand.muted)
                            Text(Units.num(r.kg)).font(Typo.number(24)).foregroundStyle(Brand.ink)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                Text(Units.label).font(Typo.small).foregroundStyle(Brand.muted).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var weeklyMuscle: some View {
        let pts = AdvancedCharts.weeklySets(model.completedSets, exercises: model.exercises, muscle: muscle, now: now)
        return Card {
            Text(tr("Weekly sets per muscle")).font(Typo.headline)
            Picker(tr("Muscle"), selection: $muscle) {
                ForEach(Muscle.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu)
            Chart {
                ForEach(pts, id: \.timestamp) { p in
                    BarMark(x: .value(tr("Week"), Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000), unit: .weekOfYear),
                            y: .value(tr("Sets"), p.value))
                        .foregroundStyle(p.value >= Double(stats.weeklyTarget) ? Brand.up : Brand.blue)
                }
                RuleMark(y: .value(tr("Target"), Double(stats.weeklyTarget)))
                    .foregroundStyle(Brand.muted)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
            }
            .frame(height: 160)
            Text(tr("Last 12 weeks. Dashed line: your target of about {0} sets a week.", stats.weeklyTarget))
                .font(Typo.small).foregroundStyle(Brand.muted)
        }
    }

    private var calendar: some View {
        let cal = AdvancedCharts.calendar(model.completedSets, now: now)
        let weeks = cal.days.count / 7
        let total = cal.days.filter { $0 > 0 }.count
        return Card {
            Text(tr("Training calendar")).font(Typo.headline)
            Text(tr("{0} training days in the last {1} weeks", total, weeks)).font(Typo.small).foregroundStyle(Brand.muted)
            HStack(alignment: .top, spacing: 3) {
                ForEach(0..<weeks, id: \.self) { w in
                    VStack(spacing: 3) {
                        ForEach(0..<7, id: \.self) { d in
                            let v = cal.days[w * 7 + d]
                            RoundedRectangle(cornerRadius: 3)
                                .fill(v < 0 ? Color.clear : (v == 0 ? Brand.divider : Brand.blue.opacity(v > 1 ? 1 : 0.75)))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("{0} training days in the last {1} weeks", total, weeks))
            Text(tr("Columns are weeks, Monday at the top.")).font(Typo.small).foregroundStyle(Brand.muted)
        }
    }
}

// MARK: - Account

struct AccountView: View {
    @Environment(AppModel.self) private var model
    @State private var csvURL: URL?
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var deleteError: String?
    @State private var doc: LegalDoc?
    @State private var showSafety = false
    @State private var showHealthCheck = false
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue
    @State private var sampleMessage: String?
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system.rawValue

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    LogoMark(size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.profile?.displayName ?? model.account?.name ?? tr("Lifter")).font(Typo.headline)
                        Text(accountLine).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                .padding(.vertical, 4)
            }

            Section(tr("Training")) {
                HStack {
                    Text(tr("Weight units"))
                    Spacer()
                    UnitSwitch(useLbs: model.useLbs) { model.toggleUnits() }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("Appearance"))
                    Picker(tr("Appearance"), selection: $theme) {
                        ForEach(AppTheme.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    Text(tr("The live workout screen is always dark.")).font(Typo.small).foregroundStyle(Brand.muted)
                }
                .padding(.vertical, 4)
                Picker(tr("Language"), selection: $language) {
                    ForEach(AppLanguage.allCases) { Text($0.label).tag($0.rawValue) }
                }
                .pickerStyle(.menu)
                if let p = model.profile {
                    NavigationLink {
                        ProfileForm(isOnboarding: false, initial: p)
                    } label: {
                        row(tr("Training settings"), tr("Goal, experience, days, equipment, about you"))
                    }
                }
                NavigationLink { PlateCalculatorView() } label: { row(tr("Plate calculator"), tr("Your bar and plates")) }
                NavigationLink { PartnerView() } label: { row(tr("Training partner"), tr("Link up, share a weekly goal, train together live")) }
                NavigationLink { ProView() } label: { row(tr("Ironcue Pro"), tr("Training blocks, goals, ask the coach, forecasts")) }
            }

            Section(tr("Notifications")) { NotificationSettingsRows() }

            Section(tr("Apple Health")) { AppleHealthRows() }

            Section(tr("Your data")) {
                if let url = csvURL {
                    ShareLink(item: url) { row(tr("Export my workouts (CSV)"), tr("Every set you've logged, for Sheets, Excel or Numbers")) }
                } else {
                    Button { csvURL = model.exportCsvFile() } label: { row(tr("Prepare CSV export"), tr("Every set you've logged, for Sheets, Excel or Numbers")) }
                }
            }

            Section(tr("Sign-in")) {
                if model.account != nil {
                    Button { confirmSignOut = true } label: { row(tr("Sign out"), tr("Your workouts stay on this iPhone")) }
                } else {
                    Button { model.signOut() } label: { row(tr("Sign in with Apple"), tr("Link your workouts to your Apple Account")) }
                }
            }

            Section(tr("Help")) {
                Link(destination: URL(string: "https://ironcue.app/support/")!) { row(tr("Help and FAQ"), "ironcue.app/support") }
                Link(destination: URL(string: "mailto:\(LegalText.contact)?subject=Ironcue")!) { row(tr("Email support"), LegalText.contact) }
            }

            Section(tr("Safety and legal")) {
                Button { showSafety = true } label: { row(tr("When to stop"), tr("Warning signs during exercise")) }
                Button { showHealthCheck = true } label: { row(tr("Retake health check"), tr("Update your answers if your health has changed")) }
                Button { doc = .terms } label: { row(tr("Terms of Use"), nil) }
                Button { doc = .privacy } label: { row(tr("Privacy Policy"), nil) }
            }

            if BuildInfo.isTestBuild {
                Section {
                    Button {
                        let n = model.addSampleWorkouts()
                        sampleMessage = tr("Added {0} sample workouts over the last 8 weeks. See Progress and History.", n)
                    } label: {
                        row(model.hasSampleWorkouts ? tr("Replace sample workouts") : tr("Add sample workouts"),
                            tr("8 weeks of past sessions to try the charts, records and forecasts"))
                    }
                    if model.hasSampleWorkouts {
                        Button(role: .destructive) { model.removeSampleWorkouts(); sampleMessage = tr("Sample workouts removed.") } label: {
                            row(tr("Remove sample workouts"), tr("Your own workouts are kept"))
                        }
                    }
                    if let sampleMessage { Text(sampleMessage).font(Typo.small).foregroundStyle(Brand.up) }
                    Toggle(tr("Pro (testing)"), isOn: Binding(get: { model.testPro }, set: { model.setPro($0) })).font(Typo.body)
                } header: {
                    Text(tr("Testing"))
                } footer: {
                    Text(tr("Only in test builds; hidden in the store version. Logging your own workouts works as usual."))
                }
            }

            Section(tr("Danger zone")) {
                Button(role: .destructive) { confirmDelete = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Delete account and all data")).font(Typo.label)
                        Text(tr("Permanently erases everything Ironcue stores and signs you out")).font(Typo.small)
                    }
                }
            }

            Section {
                Text(tr("Ironcue {0} · Not medical advice", version)).font(Typo.small).foregroundStyle(Brand.muted)
                    .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
        }
        .navigationTitle(tr("Account"))
        .sheet(item: $doc) { LegalDocSheet(doc: $0) }
        .sheet(isPresented: $showSafety) { SafetySheet() }
        .sheet(isPresented: $showHealthCheck) {
            NavigationStack {
                HealthCheckView(onSaved: { showHealthCheck = false })
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { showHealthCheck = false } } }
            }
        }
        .alert(tr("Sign out?"), isPresented: $confirmSignOut) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Sign out")) { model.signOut() }
        } message: {
            Text(tr("Your workouts stay on this iPhone. You'll go back to the sign-in screen."))
        }
        .alert(deleteError ?? "", isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
            Button(tr("OK"), role: .cancel) {}
        }
        .alert(tr("Delete your account and all data?"), isPresented: $confirmDelete) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Delete everything"), role: .destructive) {
                Task { deleteError = await model.deleteAccountAndData() }
            }
        } message: {
            Text(tr("This permanently deletes your profile, workouts and feedback from this iPhone, removes your consents and signs you out. It can't be undone."))
        }
    }

    private var accountLine: String {
        var s = model.account != nil ? tr("Signed in with Apple") : tr("Not signed in · data on this iPhone only")
        if let c = model.profile?.createdAt {
            s += tr(" · Member since {0}", dateText(c, .dateTime.month(.abbreviated).year()))
        }
        return s
    }

    private func row(_ title: String, _ subtitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Typo.label).foregroundStyle(Brand.ink)
            if let subtitle { Text(subtitle).font(Typo.small).foregroundStyle(Brand.muted) }
        }
    }
}
