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
                    if model.pro {
                        ProgramCard()
                        GoalsCard()
                        if let r = model.recap { RecapCard(r: r) }
                    } else {
                        // What Pro would show, using their own numbers where we have them.
                        if let t = ProTeasers.forecast(s) {
                            LockedCard(title: tr("Plateau forecast"), blurb: t) { showPro = true }
                        }
                        LockedCard(title: tr("Programs and goals"), blurb: tr("4–8 week blocks and \"Bench 100 kg by June\" tracking.")) { showPro = true }
                        LockedCard(title: tr("Monthly recap"),
                                   blurb: ProTeasers.recap(model.recap, month: monthName()) ?? tr("Your month in numbers: volume, records, biggest gains.")) { showPro = true }
                    }
                    if let r = s.review { review(r) }
                    trend(s)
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

// MARK: - Account

struct AccountView: View {
    @Environment(AppModel.self) private var model
    @State private var csvURL: URL?
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var doc: LegalDoc?
    @State private var showSafety = false
    @State private var showHealthCheck = false
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue
    @State private var sampleMessage: String?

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
                if let p = model.profile {
                    NavigationLink {
                        ProfileForm(isOnboarding: false, initial: p)
                    } label: {
                        row(tr("Training settings"), tr("Goal, experience, days, equipment, about you"))
                    }
                }
                NavigationLink { ProView() } label: { row(tr("RepWise Pro"), tr("Programs, goals, ask the coach, forecasts")) }
            }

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
                        Text(tr("Permanently erases everything RepWise stores and signs you out")).font(Typo.small)
                    }
                }
            }

            Section {
                Text(tr("RepWise {0} · Not medical advice", version)).font(Typo.small).foregroundStyle(Brand.muted)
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
        .alert(tr("Delete your account and all data?"), isPresented: $confirmDelete) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Delete everything"), role: .destructive) { model.deleteAllData() }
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
