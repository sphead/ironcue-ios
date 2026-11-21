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
                    ContentUnavailableView("Your history", systemImage: "clock.arrow.circlepath",
                                           description: Text("Finished workouts will show up here."))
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
                                Text("\(item.durationMin) min · \(item.setCount) sets · \(Units.whole(item.volumeKg)) volume")
                                    .font(Typo.small).foregroundStyle(Brand.muted)
                                ForEach(item.lines, id: \.self) { Text($0).font(Typo.small) }
                            }
                            .padding(.vertical, 6)
                            }
                            .swipeActions {
                                Button("Delete workout", role: .destructive) { toDelete = item }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Your history")
            .alert("Delete workout?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
                Button("Cancel", role: .cancel) { toDelete = nil }
                Button("Delete", role: .destructive) {
                    if let id = toDelete?.id { model.deleteWorkout(id) }
                    toDelete = nil
                }
            } message: {
                Text("This also removes it from your stats and the coach's history.")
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
                        tile("Workouts", "\(s.totalWorkouts)")
                        tile("This week", "\(s.workoutsThisWeek)")
                        tile("Week volume", Units.whole(s.volumeThisWeekKg))
                    }
                    if let st = model.streak { StreakCard(s: st) }
                    if model.pro {
                        ProgramCard()
                        GoalsCard()
                        if let r = model.recap { RecapCard(r: r) }
                    } else {
                        LockedCard(title: "Programs and goals", blurb: "4–8 week blocks and \"Bench 100 kg by June\" tracking.") { showPro = true }
                    }
                    if let r = s.review { review(r) }
                    trend(s)
                    muscles(s)
                }
                .padding(16)
            }
            .background(Brand.page)
            .navigationTitle("Your progress")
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
            Text("Your week in review").font(Typo.headline)
            Text("\(r.sessions)/\(r.targetSessions) sessions · \(Units.whole(r.volumeKg)) volume" +
                 (r.prevVolumeKg > 0 ? " (\(pctChange(r.volumeKg, r.prevVolumeKg)) vs last week)" : ""))
                .font(Typo.body)
            if !r.liftChanges.isEmpty {
                Text("Strength changes (estimated max)").font(Typo.label).padding(.top, 4)
                ForEach(r.liftChanges, id: \.exerciseId) { c in
                    let up = c.now >= c.before
                    Text("\(up ? "▲" : "▼") \(c.name): \(Units.num(c.before)) → \(Units.w(c.now)) (\(pctChange(c.now, c.before)))")
                        .font(Typo.small).foregroundStyle(up ? Brand.up : Brand.down)
                }
            }
            if let t = r.bestSessionTitle, let at = r.bestSessionAt {
                Text("Best session: \(t) on \(dateText(at))").font(Typo.small).foregroundStyle(Brand.muted)
            }
            if !r.undertrained.isEmpty {
                Text("Under target: \(r.undertrained.map(\.label).joined(separator: ", "))").font(Typo.small).foregroundStyle(Brand.muted)
            }
            Text("Focus for next week").font(Typo.label).padding(.top, 4)
            ForEach(r.focus, id: \.self) { Text("• \($0)").font(Typo.small) }
        }
    }

    @ViewBuilder
    private func trend(_ s: StatsState) -> some View {
        Card {
            Text("Strength trend (estimated max)").font(Typo.headline)
            if s.tracked.isEmpty {
                Text("Log a weighted exercise to see your strength trend.").font(Typo.small).foregroundStyle(Brand.muted)
            } else {
                let id = selected.flatMap { sel in s.tracked.first { $0.id == sel }?.id } ?? s.tracked[0].id
                Picker("Exercise", selection: Binding(get: { id }, set: { selected = $0 })) {
                    ForEach(s.tracked) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu)
                let pts = s.e1rmSeries[id] ?? []
                if pts.count < 2 {
                    Text("Log one more session of this exercise to see a trend.").font(Typo.small).foregroundStyle(Brand.muted)
                } else {
                    Chart(pts, id: \.timestamp) { p in
                        LineMark(x: .value("Date", Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000)),
                                 y: .value("Estimated max", Units.toDisplay(p.value)))
                            .foregroundStyle(Brand.blue)
                        PointMark(x: .value("Date", Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000)),
                                  y: .value("Estimated max", Units.toDisplay(p.value)))
                            .foregroundStyle(Brand.blue)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartYAxisLabel(Units.label)
                    .frame(height: 180)
                    let latest = pts.last!.value
                    let best = pts.map(\.value).max()!
                    Text("Latest \(Units.w(latest)) · Best \(Units.w(best))").font(Typo.small).foregroundStyle(Brand.muted)
                }
                if let f = s.forecasts[id] {
                    if model.pro {
                        Text(forecastText(f)).font(Typo.small).foregroundStyle(Brand.ink)
                    } else {
                        Button("See when you'll hit your next milestone (Pro)") { showPro = true }.font(Typo.label)
                    }
                }
            }
        }
    }

    private func forecastText(_ f: Forecast) -> String {
        if f.flat { return "Trend is flat. If it stays this way the coach will deload; you can also swap to a variation for a few weeks." }
        let rate = "\(Fmt.signedOneDecimal(Units.toDisplay(f.kgPerWeek))) \(Units.label)"
        if let m = f.milestone, let eta = f.etaMillis {
            return "At this pace (\(rate)/week): \(Units.w(m)) estimated max around \(dateText(eta, .dateTime.month(.abbreviated).day().year()))."
        }
        if let m = f.milestone { return "At this pace (\(rate)/week), \(Units.w(m)) is more than a year away." }
        return "Trend: \(rate)/week."
    }

    private func muscles(_ s: StatsState) -> some View {
        Card {
            Text("Sets per muscle, last 7 days").font(Typo.headline)
            Text("Target ≈ \(s.weeklyTarget) hard sets per muscle per week for your goal.").font(Typo.small).foregroundStyle(Brand.muted)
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
                .accessibilityLabel("\(m.label): \(count) of \(s.weeklyTarget) sets")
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

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    LogoMark(size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.profile?.displayName ?? model.account?.name ?? "Lifter").font(Typo.headline)
                        Text(accountLine).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Training") {
                HStack {
                    Text("Weight units")
                    Spacer()
                    UnitSwitch(useLbs: model.useLbs) { model.toggleUnits() }
                }
                if let p = model.profile {
                    NavigationLink {
                        ProfileForm(isOnboarding: false, initial: p)
                    } label: {
                        row("Training settings", "Goal, experience, days, equipment, about you")
                    }
                }
                NavigationLink { ProView() } label: { row("RepWise Pro", "Programs, goals, ask the coach, forecasts") }
            }

            Section("Your data") {
                if let url = csvURL {
                    ShareLink(item: url) { row("Export my workouts (CSV)", "Every set you've logged, for Sheets, Excel or Numbers") }
                } else {
                    Button { csvURL = model.exportCsvFile() } label: { row("Prepare CSV export", "Every set you've logged, for Sheets, Excel or Numbers") }
                }
            }

            Section("Sign-in") {
                if model.account != nil {
                    Button { confirmSignOut = true } label: { row("Sign out", "Your workouts stay on this iPhone") }
                } else {
                    Button { model.signOut() } label: { row("Sign in with Apple", "Link your workouts to your Apple Account") }
                }
            }

            Section("Safety and legal") {
                Button { showSafety = true } label: { row("When to stop", "Warning signs during exercise") }
                Button { model.retakeHealthCheck() } label: { row("Retake health check", "Update your answers if your health has changed") }
                Button { doc = .terms } label: { row("Terms of Use", nil) }
                Button { doc = .privacy } label: { row("Privacy Policy", nil) }
            }

            Section("Danger zone") {
                Button(role: .destructive) { confirmDelete = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Delete account and all data").font(Typo.label)
                        Text("Permanently erases everything RepWise stores and signs you out").font(Typo.small)
                    }
                }
            }

            Section {
                Text("RepWise \(version) · Not medical advice").font(Typo.small).foregroundStyle(Brand.muted)
                    .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
        }
        .navigationTitle("Account")
        .sheet(item: $doc) { LegalDocSheet(doc: $0) }
        .sheet(isPresented: $showSafety) { SafetySheet() }
        .alert("Sign out?", isPresented: $confirmSignOut) {
            Button("Cancel", role: .cancel) {}
            Button("Sign out") { model.signOut() }
        } message: {
            Text("Your workouts stay on this iPhone. You'll go back to the sign-in screen.")
        }
        .alert("Delete your account and all data?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete everything", role: .destructive) { model.deleteAllData() }
        } message: {
            Text("This permanently deletes your profile, workouts and feedback from this iPhone, removes your consents and signs you out. It can't be undone.")
        }
    }

    private var accountLine: String {
        var s = model.account != nil ? "Signed in with Apple" : "Not signed in · data on this iPhone only"
        if let c = model.profile?.createdAt {
            s += " · Member since \(dateText(c, .dateTime.month(.abbreviated).year()))"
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
