import SwiftUI
import Charts
import RepWiseCore

// MARK: - History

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
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(stats.tracked) { e in Chip(e.name, e.id == id) { exerciseId = e.id } } } }
            Chips(options: ChartMetric.allCases.map { ($0, $0.label) }, selected: { $0 == metric }) { metric = $0 }
            Segments(options: ChartRange.allCases.map { ($0, $0.label) }, selected: range) { range = $0 }
            if pts.count < 2 {
                Text(tr("Not enough sessions in this range yet. Try a longer range.")).font(Typo.small).foregroundStyle(Brand.muted)
            } else {
                Chart(pts, id: \.timestamp) { p in
                    let d = Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000)
                    if metric == .volume {
                        BarMark(x: .value(tr("Date"), d, unit: .day), y: .value(metric.label, display(p.value)))
                            .foregroundStyle(Brand.link)
                    } else {
                        LineMark(x: .value(tr("Date"), d), y: .value(metric.label, display(p.value))).foregroundStyle(Brand.link).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        PointMark(x: .value(tr("Date"), d), y: .value(metric.label, display(p.value))).foregroundStyle(Brand.link)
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
                let top = max(rm.map(\.kg).max() ?? 1, 1)
                ForEach(rm, id: \.reps) { r in
                    HStack(spacing: 8) {
                        Text(r.reps == 1 ? tr("1 rep") : tr("{0} reps", r.reps)).font(Typo.bodyBold).foregroundStyle(Brand.ink).frame(width: 70, alignment: .leading)
                        Meter(part: r.kg / top)
                        Text(Units.w(r.kg)).font(Typo.number(24)).foregroundStyle(Brand.ink).frame(width: 84, alignment: .trailing)
                    }
                    .frame(minHeight: 36).accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var weeklyMuscle: some View {
        let pts = AdvancedCharts.weeklySets(model.completedSets, exercises: model.exercises, muscle: muscle, now: now)
        return Card {
            Text(tr("Weekly sets per muscle")).font(Typo.headline)
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(Muscle.allCases, id: \.self) { m in Chip(m.label, m == muscle) { muscle = m } } } }
            Chart {
                ForEach(pts, id: \.timestamp) { p in
                    BarMark(x: .value(tr("Week"), Date(timeIntervalSince1970: TimeInterval(p.timestamp) / 1000), unit: .weekOfYear),
                            y: .value(tr("Sets"), p.value))
                        .foregroundStyle(p.timestamp == pts.last?.timestamp ? Brand.blue : p.value >= Double(stats.weeklyTarget) ? Brand.up.opacity(0.55) : Brand.blue.opacity(0.35))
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

/// Which part of settings a page shows (each row on You opens one); `.all` is the old single page.
enum AccountSection: String, Hashable { case all, look, pro, data, help, account
    var title: String {
        switch self {
        case .all: return tr("Settings"); case .look: return tr("Look and units"); case .pro: return tr("Pro and backup")
        case .data: return tr("Your data"); case .help: return tr("Help and legal"); case .account: return tr("Account")
        }
    }
}

struct AccountView: View {
    var section: AccountSection = .all
    @Environment(AppModel.self) private var model
    @State private var csvURL: URL?
    @State private var importing = false
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var deleteError: String?
    @State private var doc: LegalDoc?
    @State private var showSafety = false
    @State private var showHealthCheck = false
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue
    @State private var appIcon = AppIconChoice.current
    @AppStorage(WorkoutLook.key) private var workoutDark = false
    @AppStorage(HowToCardPref.key) private var howToCards = true
    @State private var sampleMessage: String?
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system.rawValue

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        let all = section == .all
        List {
            if all || section == .account { Section {
                HStack(spacing: 14) {
                    LogoMark(size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.profile?.displayName ?? model.account?.name ?? tr("Lifter")).font(Typo.headline)
                        Text(accountLine).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                .padding(.vertical, 4)
            } }

            if section == .pro {
                Section(tr("Your plan")) {
                    NavigationLink { ProView() } label: { row(model.pro ? tr("Ironcue Pro is on") : tr("Ironcue Pro"), tr("Plans, what's included, manage or restore")) }
                }
                Section(tr("Backup")) { BackupRows() }
            }

            if all { Section(tr("Training")) {
                if let p = model.profile {
                    NavigationLink {
                        ProfileForm(isOnboarding: false, initial: p)
                    } label: {
                        row(tr("Training settings"), tr("Goal, experience, days, equipment, about you"))
                    }
                }
                NavigationLink { PlateCalculatorView() } label: { row(tr("Plate calculator"), tr("Your bar and plates")) }
                NavigationLink { ProView() } label: { row(tr("Ironcue Pro"), tr("Programs, training blocks, goals, ask the coach, forecasts")) }
                if model.account != nil {
                    NavigationLink { InviteView() } label: {
                        let spots = model.invite?.founder.flatMap { $0.number == nil && $0.left > 0 ? $0.left : nil }
                        row(tr("Invite friends"), spots.map { tr("Founding members: {0} of {1} spots left", $0, 100) } ?? tr("Earn Pro when friends train with Ironcue; they get 2 weeks"))
                    }
                }
            } }

            if all || section == .look { Section(all ? tr("App") : tr("Look and units")) {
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
                    // Workout screen: follow the appearance above, or always dark (easier under bright gym lights).
                    Text(tr("Workout screen")).font(Typo.label).padding(.top, 6)
                    Picker(tr("Workout screen"), selection: $workoutDark) {
                        Text(tr("Match phone")).tag(false)
                        Text(tr("Always dark")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    Text(tr("Dark can be easier to read under bright gym lights.")).font(Typo.small).foregroundStyle(Brand.muted)
                    Toggle(tr("How-to pictures for new exercises"), isOn: $howToCards).padding(.top, 4)
                    // Colour
                    Text(tr("Colour")).font(Typo.label).padding(.top, 6)
                    HStack(spacing: 10) {
                        ForEach(AccentPreset.allCases) { c in
                            let on = AccentStore.shared.current == c
                            Button { AccentStore.shared.current = c } label: {
                                Circle().fill(Color(hex: c.values.main))
                                    .frame(width: 40, height: 40)
                                    .overlay { if on { Image(systemName: "checkmark").font(.headline).foregroundStyle(.white) } }
                                    .overlay(Circle().stroke(on ? Brand.ink : .clear, lineWidth: 3).padding(-3))
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(c.label)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    // App icon
                    Text(tr("App icon")).font(Typo.label).padding(.top, 6)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(AppIconChoice.allCases) { ic in
                                let on = appIcon == ic
                                Button {
                                    guard UIApplication.shared.supportsAlternateIcons, !on else { return }
                                    UIApplication.shared.setAlternateIconName(ic.iconName) { error in
                                        if error == nil { Task { @MainActor in appIcon = ic } }
                                    }
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(ic.preview).resizable().frame(width: 56, height: 56)
                                            .clipShape(RoundedRectangle(cornerRadius: 13))
                                            .overlay(RoundedRectangle(cornerRadius: 13).stroke(on ? Brand.blue : .clear, lineWidth: 3))
                                        Text(ic.label).font(Typo.caps).foregroundStyle(on ? Brand.blue : Brand.muted)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(ic.label)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                Picker(tr("Language"), selection: $language) {
                    ForEach(AppLanguage.allCases) { Text($0.label).tag($0.rawValue) }
                }
                .pickerStyle(.menu)
                if all { NotificationSettingsRows() }
            } }

            if all || section == .data { Section(tr("Health and sharing")) {
                AppleHealthRows()
                CardioRows()
                Toggle(isOn: Binding(get: { Telemetry.shared.choice == .yes }, set: { Telemetry.shared.setChoice($0) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Share usage and crash reports")).font(Typo.body)
                        Text(tr("Anonymous. Turning it off deletes what was sent.")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
            } }

            if all { Section(tr("Backup")) { BackupRows() } }

            if all || section == .data { Section(tr("Export and import")) {
                if let url = csvURL {
                    ShareLink(item: url) { row(tr("Export my workouts (CSV)"), tr("Every set you've logged, for Sheets, Excel or Numbers")) }
                } else {
                    Button { csvURL = model.exportCsvFile() } label: { row(tr("Prepare CSV export"), tr("Every set you've logged, for Sheets, Excel or Numbers")) }
                }
                Button { importing = true } label: { row(tr("Import workouts (CSV)"), tr("From another app's export, or an Ironcue export")) }
            } }
            if section == .data {
                Section(tr("Health check")) {
                    Button { showHealthCheck = true } label: { row(tr("Retake health check"), tr("Update your answers if your health has changed")) }
                }
            }

            if all || section == .account { Section(tr("Session")) {
                if model.account != nil {
                    Button { confirmSignOut = true } label: { row(tr("Sign out"), tr("Your workouts stay on this iPhone")) }
                } else {
                    Button { model.signOut() } label: { row(tr("Sign in with Apple"), tr("Link your workouts to your Apple Account")) }
                }
            } }

            if all || section == .help { Section(tr("Help, safety and legal")) {
                Link(destination: URL(string: "https://ironcue.app/support/")!) { row(tr("Help and FAQ"), "ironcue.app/support") }
                Link(destination: URL(string: "mailto:\(LegalText.contact)?subject=Ironcue")!) { row(tr("Email support"), LegalText.contact) }
                Button { showSafety = true } label: { row(tr("When to stop"), tr("Warning signs during exercise")) }
                Button { showHealthCheck = true } label: { row(tr("Retake health check"), tr("Update your answers if your health has changed")) }
                Button { doc = .terms } label: { row(tr("Terms of Use"), nil) }
                Button { doc = .privacy } label: { row(tr("Privacy Policy"), nil) }
            } }

            if BuildInfo.isTestBuild && (all || section == .account) {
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

            if all || section == .account { Section(tr("Danger zone")) {
                Button(role: .destructive) { confirmDelete = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Delete account and all data")).font(Typo.label)
                        Text(tr("Permanently erases everything Ironcue stores and signs you out")).font(Typo.small)
                    }
                }
            } }

            if all || section == .help { Section {
                Text(tr("Ironcue {0} · Not medical advice", version)).font(Typo.small).foregroundStyle(Brand.muted)
                    .frame(maxWidth: .infinity)
                // Required by the RepDB Free Tier License: a visible link in the app's credits.
                Link(tr("Exercise data by RepDB (repdb.co)"), destination: URL(string: "https://repdb.co")!)
                    .font(Typo.small).tint(Brand.link)
                    .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear) }
        }
        .navigationTitle(section.title)
        .csvImport(isPresented: $importing)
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
        if model.account != nil, let problem = model.serverSignInProblem { s += "\n" + problem }
        return s
    }

    private func row(_ title: String, _ subtitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Typo.label).foregroundStyle(Brand.ink)
            if let subtitle { Text(subtitle).font(Typo.small).foregroundStyle(Brand.muted) }
        }
    }
}


/// Account → Backup: automatic backup to your Ironcue account (same as Android).
struct BackupRows: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let b = model.backup
        if model.account == nil {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Sign in to back up")).font(Typo.label).foregroundStyle(Brand.ink)
                Text(tr("Keep your workouts safe if you lose or change your phone")).font(Typo.small).foregroundStyle(Brand.muted)
            }
        } else {
            Toggle(isOn: Binding(get: { b.enabled }, set: { b.setEnabled($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Back up automatically")).font(Typo.label).foregroundStyle(Brand.ink)
                    Text(status(b)).font(Typo.small)
                        .foregroundStyle(b.enabled && b.problem != nil && !b.running ? Brand.down : Brand.muted)
                }
            }
            if b.enabled {
                Button { b.syncSoon() } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Back up now")).font(Typo.label).foregroundStyle(Brand.ink)
                        Text(tr("Also brings in workouts from your other phones")).font(Typo.small).foregroundStyle(Brand.muted)
                    }
                }
                .disabled(b.running)
            }
            if b.restoredWorkouts > 0 {
                Text(tr("Restored {0} workouts from your backup.", b.restoredWorkouts)).font(Typo.small).foregroundStyle(Brand.up)
            }
        }
    }

    private func status(_ b: BackupManager) -> String {
        if !b.enabled { return tr("Off. Your workouts are only on this phone.") }
        if b.running { return tr("Backing up…") }
        if let p = b.problem { return p }
        if let t = b.lastSyncAt {
            let mins = Int(Date().timeIntervalSince(t) / 60)
            let when: String
            if mins < 1 { when = tr("just now") }
            else if mins < 60 { when = tr("{0} min ago", mins) }
            else if mins < 24 * 60 { when = tr("{0} h ago", mins / 60) }
            else { when = t.formatted(.dateTime.day().month(.abbreviated)) }
            return tr("Backed up {0}", when)
        }
        return tr("Your workouts will be backed up to your account.")
    }
}


/// A choice chip that's at least 44 pt tall.
struct PillChip: View {
    let label: String, selected: Bool
    let action: () -> Void
    var body: some View { Chip(label, selected, action: action) }
}

/// TEMPORARY (testing only): remove before the production release, with PostRestore and its strings.
/// "Restore from my posts": brings back workouts you posted that are no longer in your history
/// (for example after reinstalling before they were backed up). Shows what it found and asks first.
struct PostRestoreRow: View {
    @Environment(AppModel.self) private var model
    @State private var loading = false
    @State private var found: [PostRestore.PostWorkout] = []
    @State private var confirm = false
    @State private var message: String?

    var body: some View {
        Button {
            Task { await look() }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Restore workouts from my posts")).font(Typo.body).foregroundStyle(Brand.ink)
                    Text(tr("Adds workouts you posted that aren't in your history")).font(Typo.small).foregroundStyle(Brand.muted)
                }
                Spacer()
                if loading { ProgressView() }
            }
            .frame(minHeight: 44)
        }
        .disabled(loading)
        .alert(tr("Add {0} workouts to your history?", found.count), isPresented: $confirm) {
            Button(tr("Add {0} workouts", found.count)) {
                let n = model.restoreFromPosts(found)
                found = []
                message = tr("Added {0} workouts to your history.", n)
            }
            Button(tr("Cancel"), role: .cancel) { found = [] }
        } message: {
            Text(found.map { Date(timeIntervalSince1970: Double($0.startedAt) / 1000).formatted(date: .abbreviated, time: .omitted) + " · " + $0.title }
                .joined(separator: "\n") + "\n\n" +
                 tr("Each comes back with the right exercises and number of sets. Every set uses that exercise's best set from the post, so totals may be a little higher than what you lifted."))
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button(tr("OK"), role: .cancel) { message = nil }
        }
    }

    private func look() async {
        loading = true
        defer { loading = false }
        switch await model.postsMissingFromHistory() {
        case .failed(let m, _): message = m
        case .ok(let list):
            if list.isEmpty { message = tr("All your posted workouts are already in your history.") }
            else { found = list; confirm = true }
        }
    }
}
