import SwiftUI
import RepWiseCore

// Settings and the pages behind it, as approved on Dec 21. Same as Android's SettingsPages.kt.

enum AccountSection: String, Hashable { case look, health, data, help, account
    var title: String {
        switch self {
        case .look: return tr("Look and units"); case .health: return tr("Health"); case .data: return tr("Your data")
        case .help: return tr("Help and legal"); case .account: return tr("Account")
        }
    }
}

enum YouPage: Hashable { case settings, training, notifications, privacy, invite, plates, profile, pro, section(AccountSection), badges }

/// Every page behind You and Settings.
struct YouPageView: View {
    @Environment(AppModel.self) private var model
    let page: YouPage
    @Binding var path: [YouPage]
    var body: some View {
        switch page {
        case .settings: SettingsHome { path.append($0) }
        case .training: if let p = model.profile { TrainingSettingsPage(p) }
        case .notifications: Form { CommunityPushRows(); NotificationSettingsRows() }.redForm(tr("Notifications"))
        case .privacy: PrivacyView(editProfile: { path.append(.profile) })
        case .invite: InviteView()
        case .plates: PlateCalculatorView()
        case .profile: ProfileEditor(asPage: true)
        case .pro: ProView()
        case .badges: BadgesView()
        case .section(let s): AccountView(section: s)
        }
    }
}

extension View {
    /// The system's form in the approved colours: glow behind, our cards.
    func redForm(_ title: String) -> some View {
        scrollContentBackground(.hidden).background(TabPageBackground()).tint(Brand.blue)
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}

/// Settings as a sheet, with Done.
struct AccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var path: [YouPage] = []
    var body: some View {
        NavigationStack(path: $path) {
            SettingsHome { path.append($0) }
                .navigationDestination(for: YouPage.self) { p in YouPageView(page: p, path: $path) }
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
        .tint(Brand.link)
    }
}

func backupTime(_ t: Date) -> String {
    let mins = Int(Date().timeIntervalSince(t) / 60)
    if mins < 1 { return tr("just now") }
    if mins < 60 { return tr("{0} min ago", mins) }
    if mins < 24 * 60 { return tr("{0} h ago", mins / 60) }
    return shortDay(Int64(t.timeIntervalSince1970 * 1000))
}

/// The four things people change most: pounds or kilos, reminders, days a week, and whether your profile is public.
private struct QuickPanel: View {
    @Environment(AppModel.self) private var model
    let openAccount: () -> Void, editProfile: () -> Void
    @State private var notify = Notifier.settings
    @State private var asking = false
    @State private var saving = false
    @State private var failed = false

    var body: some View {
        let s = model.socialProfile
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            tile("scalemass", tr("Weight")) { Segments(options: [(true, "lb"), (false, "kg")], selected: model.useLbs) { if $0 != model.useLbs { model.toggleUnits() } } }
            tile("bell", tr("Reminders")) {
                HStack { Small(notify.reminders ? time : tr("No reminders")); Spacer(minLength: 4); Toggle(tr("Reminders"), isOn: Binding(get: { notify.reminders }, set: remind)).labelsHidden().tint(Brand.blue) }.frame(minHeight: 44)
            }
            tile("calendar", tr("Days a week")) {
                HStack {
                    step("minus", tr("Fewer days"), days > 2) { setDays(days - 1) }
                    Text("\(days)").font(Typo.number(32)).foregroundStyle(Brand.ink).frame(maxWidth: .infinity)
                    step("plus", tr("More days"), days < 6) { setDays(days + 1) }
                }
            }
            tile("lock", tr("Profile")) {
                HStack {
                    Small(s == nil ? tr("Not set up") : s?.isPublic == true ? tr("Public") : tr("Private")); Spacer(minLength: 4)
                    Toggle(tr("Public profile"), isOn: Binding(get: { s?.isPublic == true }, set: { _ in if model.account == nil { openAccount() } else if s == nil { editProfile() } else { asking = true } })).labelsHidden().tint(Brand.blue).disabled(saving)
                }
                .frame(minHeight: 44)
            }
        }
        if failed { Small(tr("Couldn't save. Try again."), Brand.down) }
        Color.clear.frame(height: 0)
            .alert(s?.isPublic == true ? tr("Make your profile private?") : tr("Make your profile public?"), isPresented: $asking) {
                Button(s?.isPublic == true ? tr("Make it private") : tr("Make it public")) { flip() }
                Button(tr("Cancel"), role: .cancel) {}
            } message: {
                Text(s?.isPublic == true ? tr("Your posts, likes and follows are hidden until you turn it back on.")
                     : tr("Anyone on Ironcue can see your name, your posts and your training rings. Your body and health data are never shown."))
            }
    }

    private var days: Int { model.profile?.daysPerWeek ?? 3 }
    private func setDays(_ n: Int) { guard var p = model.profile, (2...6).contains(n) else { return }; p.daysPerWeek = n; model.saveProfile(p) }
    private var time: String {
        let d = Calendar.current.date(bySettingHour: min(max(notify.hour, 0), 23), minute: min(max(notify.minute, 0), 59), second: 0, of: Date()) ?? Date()
        return d.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: I18n.lang)))
    }
    private func remind(_ on: Bool) {
        Task {
            let granted = on ? await Notifier.requestPermission() : false
            var n = Notifier.settings
            n.reminders = on && granted; n.asked = true
            if n.reminders, n.days.isEmpty { n.days = Notifier.defaultDays(model.profile?.daysPerWeek) }
            Notifier.settings = n; notify = n
            model.refreshNotifications()
        }
    }
    private func flip() {
        guard var p = model.socialProfile, !saving else { return }
        p.isPublic.toggle(); saving = true; failed = false
        Task {
            if case .ok(let saved) = await SocialAPI.setProfile(p) { model.socialProfile = saved; await model.syncCommunity(force: true) } else { failed = true }
            saving = false
        }
    }
    private func tile<C: View>(_ icon: String, _ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) { IconTile(icon: icon); Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink); Spacer(minLength: 0); c() }
            .padding(14).frame(maxWidth: .infinity, minHeight: 158, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
    private func step(_ icon: String, _ label: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Image(systemName: icon).font(.body.weight(.bold)).foregroundStyle(Brand.ink).frame(width: 44, height: 44).background(Brand.quiet, in: RoundedRectangle(cornerRadius: 12)) }
            .buttonStyle(.plain).disabled(!on).opacity(on ? 1 : 0.4).accessibilityLabel(label)
    }
}

struct SettingsHome: View {
    @Environment(AppModel.self) private var model
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue
    let open: (YouPage) -> Void

    var body: some View {
        let s = model.socialProfile
        RedPage(tr("Settings")) {
            Button { open(s == nil ? .section(.account) : .profile) } label: { me(s) }.buttonStyle(.plain)
            QuickPanel(openAccount: { open(.section(.account)) }, editProfile: { open(.profile) })
            Caption(tr("TRAINING"))
            Rows([
                Line("slider.horizontal.3", tr("Training"), model.profile.map { [tr("{0} days", $0.daysPerWeek), $0.goal.label.lowercased()].joined(separator: " · ") } ?? tr("Goal, experience, days, equipment, about you")) { open(.training) }.any(),
                Line("circle.circle", tr("Plates"), tr("{0} bar", trimNum(Plates.setup.bar(Units.lbs)) + " " + Units.label)) { open(.plates) }.any(),
                Line("heart", tr("Health"), HealthSync.enabled ? tr("Connected") : tr("Not connected")) { open(.section(.health)) }.any(),
            ])
            Caption(tr("APP"))
            Rows([
                Line("iphone", tr("Look and units"), [(AppTheme(rawValue: theme) ?? .system).label, Units.label, (AppLanguage(rawValue: I18n.lang) ?? .en).label].joined(separator: " · ")) { open(.section(.look)) }.any(),
                Line("bell", tr("Notifications"), tr("Reminders and recap")) { open(.notifications) }.any(),
                Line("lock", tr("Privacy"), s.map { [$0.isPublic ? tr("Public profile") : tr("Private profile"), $0.onBoards ? tr("on boards") : tr("not on boards")].joined(separator: " · ") } ?? tr("Nothing shared")) { open(.privacy) }.any(),
                Line("icloud", tr("Your data"), dataLine) { open(.section(.data)) }.any(),
            ])
            Caption(tr("MORE"))
            Rows([
                Line("sparkles", tr("Pro"), model.pro ? tr("Pro is on") : tr("Free · see what Pro adds")) { open(.pro) }.any(),
                Line("gift", tr("Invite friends")) { open(.invite) }.any(),
                Line("questionmark.circle", tr("Help and legal")) { open(.section(.help)) }.any(),
                Line("person", tr("Account")) { open(.section(.account)) }.any(),
            ])
        }
    }

    private var dataLine: String { model.account != nil && model.backup.enabled ? model.backup.lastSyncAt.map { tr("Backed up {0}", backupTime($0)) } ?? tr("Backup, export and import") : tr("Backup, export and import") }

    private func me(_ s: SocialAPI.Profile?) -> some View {
        let name = s?.displayName ?? model.profile?.displayName ?? model.account?.name ?? tr("You")
        let line = [tr("Level {0}", model.xpLevel.level), s.map { $0.isPublic ? tr("public profile") : tr("private profile") }, model.pro ? tr("Pro") : nil].compactMap { $0 }.joined(separator: " · ")
        return RedCard {
            HStack(spacing: 14) {
                Avatar(name: name, size: 56, username: s?.username)
                VStack(alignment: .leading, spacing: 2) { Text(name).font(Typo.title).foregroundStyle(Brand.ink).lineLimit(1); Small(line) }
                Spacer(minLength: 0)
                Arrow()
            }
        }
    }
}

/// One page of settings: look, health, your data, help or account.
struct AccountView: View {
    let section: AccountSection
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var importing = false
    @State private var joining = false
    @State private var signingOut = false
    @State private var deleting = false
    @State private var deleteError: String?
    @State private var doc: LegalDoc?
    @State private var safety = false
    @State private var healthCheck = false
    @State private var sampleMessage: String?
    @State private var showPro = false

    var body: some View {
        RedPage(section.title) {
            switch section {
            case .look: LookSection()
            case .health: health
            case .data: data
            case .help: help
            case .account: account
            }
        }
        .csvImport(isPresented: $importing)
        .sheet(isPresented: $joining) { JoinExercisesView() }
        .navigationDestination(isPresented: $showPro) { ProView() }
        .sheet(item: $doc) { LegalDocSheet(doc: $0) }
        .sheet(isPresented: $safety) { SafetySheet() }
        .sheet(isPresented: $healthCheck) {
            NavigationStack { HealthCheckView(onSaved: { healthCheck = false }).toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { healthCheck = false } } } }
        }
        .sheet(isPresented: $deleting) { DeleteAccountPage { deleteError = $0 } }
        .alert(tr("Sign out?"), isPresented: $signingOut) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Sign out")) { model.signOut() }
        } message: { Text(tr("Your workouts stay on this iPhone. You'll go back to the sign-in screen.")) }
        .alert(deleteError ?? "", isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) { Button(tr("OK"), role: .cancel) {} }
    }

    @ViewBuilder private var health: some View {
        RingIcon(icon: "heart")
        Rows([AppleHealthRows().any(), HealthSync.available ? CardioRows().any() : nil, HealthSync.available ? StepsRow().any() : nil])
        Rows([Line("cross.case", tr("Retake health check"), tr("Update your answers if your health has changed")) { healthCheck = true }.any()])
        Small(tr("Ironcue only saves and reads what you turn on here."), center: true)
    }

    @ViewBuilder private var data: some View {
        backupCard
        Rows([
            model.account != nil ? SwitchLine("icloud", tr("Back up automatically"), on: model.backup.enabled) { model.backup.setEnabled($0) }.any() : nil,
            ExportLine().any(),
            Line("plus", tr("Import workouts (CSV)"), tr("From another app's export, or an Ironcue export")) { importing = true }.any(),
            joinLine,
        ])
        Rows([SwitchLine("chart.bar", tr("Share usage and crash reports"), tr("Anonymous. Turning it off deletes what was sent."), on: Telemetry.shared.choice == .yes) { Telemetry.shared.setChoice($0) }.any()])
        danger
    }

    /// Only when there's something to join or to undo.
    private var joinLine: AnyView? {
        let offers = model.joinOffers.count, joined = model.joined.count
        guard offers + joined > 0 else { return nil }
        return Line("dumbbell", tr("Your own exercises"), offers > 0 ? tr("Join them and keep one history") : tr("{0} joined · Undo", joined)) { joining = true }.any()
    }

    private var backupCard: some View {
        let b = model.backup, signedIn = model.account != nil
        let ok = signedIn && b.enabled && b.problem == nil && b.lastSyncAt != nil
        let title = !signedIn ? tr("Not backed up") : !b.enabled ? tr("Backup is off") : b.running ? tr("Backing up…") : b.problem != nil ? tr("Backup didn't finish") : b.lastSyncAt.map { tr("Backed up {0}", backupTime($0)) } ?? tr("Ready to back up")
        let line = !signedIn ? tr("Keep your workouts safe if you lose or change your phone") : !b.enabled ? tr("Off. Your workouts are only on this phone.")
            : !b.running && b.problem != nil ? b.problem ?? "" : b.restoredWorkouts > 0 ? tr("Restored {0} workouts from your backup.", b.restoredWorkouts) : tr("Your workouts are safe if you change phone.")
        return RedCard {
            RingIcon(icon: ok ? "icloud" : "icloud.slash", color: ok ? Brand.up : Brand.muted, size: 112)
            Text(title).font(Typo.title).foregroundStyle(Brand.ink).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            Small(line, center: true)
            if !signedIn { BigButton(tr("Sign in to back up")) { model.signOut() } } else if b.enabled { BigButton(tr("Back up now"), enabled: !b.running, quiet: true) { b.syncSoon() } }
        }
    }

    @ViewBuilder private var danger: some View {
        Caption(tr("Danger zone"), Brand.down)
        Rows([Line("trash", tr("Delete account and all data"), tr("Permanently erases everything")) { deleting = true }.any()])
    }

    @ViewBuilder private var help: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        Rows([
            Line("questionmark.circle", tr("Help and FAQ"), "ironcue.app/support") { if let u = URL(string: "https://ironcue.app/support/") { openURL(u) } }.any(),
            Line("envelope", tr("Email support"), LegalText.contact) { if let u = URL(string: "mailto:\(LegalText.contact)?subject=Ironcue%20\(version)") { openURL(u) } }.any(),
            Line("exclamationmark.triangle", tr("When to stop"), tr("Warning signs during exercise")) { safety = true }.any(),
            Line("doc.text", tr("Terms of Use")) { doc = .terms }.any(),
            Line("lock", tr("Privacy Policy")) { doc = .privacy }.any(),
        ])
        Small(tr("Ironcue {0} · Not medical advice", version), center: true)
    }

    @ViewBuilder private var account: some View {
        let name = model.profile?.displayName ?? model.account?.name ?? tr("Lifter")
        RedCard {
            HStack(spacing: 14) {
                Avatar(name: name, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(Typo.title).foregroundStyle(Brand.ink)
                    Small(model.account != nil ? tr("Signed in with Apple") : tr("Not signed in · data on this iPhone only"))
                    if model.account != nil, let p = model.serverSignInProblem { Small(p, Brand.down) }
                }
            }
        }
        Rows([
            Line("sparkles", tr("Your plan"), model.pro ? tr("Pro is on") : tr("Free")) { showPro = true }.any(),
            Line("heart", tr("Retake health check"), tr("Update your answers if your health has changed")) { healthCheck = true }.any(),
        ])
        if model.account != nil { BigButton(tr("Sign out"), quiet: true) { signingOut = true }; SignOutOthers() } else { BigButton(tr("Sign in with Apple")) { model.signOut() } }
        if BuildInfo.isTestBuild { testing }
        danger
    }

    @ViewBuilder private var testing: some View {
        Caption(tr("Testing"))
        Rows([
            Line("chart.bar", model.hasSampleWorkouts ? tr("Replace sample workouts") : tr("Add sample workouts"), sampleMessage ?? tr("8 weeks of past sessions to try the charts, records and forecasts")) {
                sampleMessage = tr("Added {0} sample workouts over the last 8 weeks. See Progress and History.", model.addSampleWorkouts())
            }.any(),
            model.hasSampleWorkouts ? Line("xmark", tr("Remove sample workouts"), tr("Your own workouts are kept")) { model.removeSampleWorkouts(); sampleMessage = tr("Sample workouts removed.") }.any() : nil,
            SwitchLine("sparkles", tr("Pro (testing)"), tr("Only in test builds; hidden in the store version. Logging your own workouts works as usual."), on: model.testPro) { model.setPro($0) }.any(),
        ])
    }
}

/// The CSV is written when this row appears on screen, so one tap opens the share sheet.
private struct ExportLine: View {
    @Environment(AppModel.self) private var model
    @State private var url: URL?
    var body: some View {
        let row = Line("square.and.arrow.up", tr("Export my workouts (CSV)"), tr("Every set you've logged, for Sheets, Excel or Numbers"), action: nil) { Arrow() }
        if let url { ShareLink(item: url) { row }.buttonStyle(.plain) } else { row.task { url = model.exportCsvFile() } }
    }
}

struct DeleteAccountPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let failed: (String?) -> Void
    @State private var url: URL?
    @State private var busy = false
    var body: some View {
        FullPage(tr("Delete account")) {
            RingIcon(icon: "trash")
            Text(tr("Delete everything?")).font(Typo.jakarta(26, .heavy, relativeTo: .title)).foregroundStyle(Brand.ink).frame(maxWidth: .infinity)
            Rows([line("dumbbell", tr("All workouts and records")), model.account != nil ? line("person.2", tr("Your profile, posts and crew place")) : nil, model.account != nil ? line("icloud", tr("Your backup, name and email")) : nil])
            Small(tr("This can't be undone. A Pro subscription is cancelled in your phone's store, not here."), center: true)
        } bottom: {
            if let url { ShareLink(item: url) { Text(tr("Export my workouts first")).font(Typo.jakarta(16, .heavy)).foregroundStyle(Brand.ink).frame(maxWidth: .infinity, minHeight: 54).background(Brand.quiet, in: RoundedRectangle(cornerRadius: 17)) } }
            BigButton(tr("Delete everything"), enabled: !busy) {
                busy = true
                Task { let e = await model.deleteAccountAndData(); busy = false; dismiss(); if let e { try? await Task.sleep(for: .seconds(0.6)); failed(e) } }
            }
            LineButton(tr("Keep my account")) { dismiss() }
        }
        .task { url = model.exportCsvFile() }
        .interactiveDismissDisabled(busy)
    }
    private func line(_ i: String, _ t: String) -> AnyView { Line(i, t, nil, action: nil) { EmptyView() }.any() }
}

/// Look: a live example on top, then theme, units, workout screen, language, colour and icon.
private struct LookSection: View {
    @Environment(AppModel.self) private var model
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue
    @AppStorage(WorkoutLook.key) private var workoutDark = false
    @AppStorage(HowToCardPref.key) private var howToCards = true
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system.rawValue

    var body: some View {
        RedCard(hot: true) {
            HStack {
                VStack(alignment: .leading, spacing: 2) { Text(tr("Leg Press")).font(Typo.title).foregroundStyle(Brand.ink); Small("5 × 6"); Small(tr("Preview")) }
                Spacer()
                Text(model.useLbs ? "75 lb" : "35 kg").font(Typo.number(46)).foregroundStyle(Brand.ink)
            }
        }
        Caption(tr("Appearance"))
        Segments(options: AppTheme.allCases.map { ($0.rawValue, $0.label) }, selected: theme) { theme = $0; AppTheme(rawValue: $0)?.apply() }
        Caption(tr("Weight units"))
        Segments(options: [(true, "lb"), (false, "kg")], selected: model.useLbs) { if $0 != model.useLbs { model.toggleUnits() } }
        Rows([
            SwitchLine("iphone", tr("Workout screen always dark"), tr("Easier under bright gym lights"), on: workoutDark) { workoutDark = $0 }.any(),
            SwitchLine("book", tr("How-to pictures"), tr("For new exercises"), on: howToCards) { howToCards = $0 }.any(),
        ])
        Caption(tr("Language"))
        Chips(options: AppLanguage.allCases.map { ($0.rawValue, $0.label) }, selected: { $0 == language }) { language = $0 }
    }
}

// MARK: - Training settings

struct TrainingSettingsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var p: Profile
    @State private var age: String
    @State private var weight: String
    @State private var error: String?
    init(_ initial: Profile) { _p = State(initialValue: initial); _age = State(initialValue: initial.age.map(String.init) ?? ""); _weight = State(initialValue: initial.bodyweightKg.map { Units.num($0) } ?? "") }

    var body: some View {
        RedPage(tr("Training settings")) {
            // Your week with these answers.
            TicketCard(title: ticket.name, sub: tr("Your week with these answers"), week: ticket.week, piece: IronPiece.of(program: ticket.program?.id), on: true)
            if let error { NoteBox("exclamationmark.triangle", error) }
            Caption(tr("Main goal"))
            Segments(options: [(Goal.strength, tr("Stronger")), (.hypertrophy, tr("Muscle")), (.endurance, tr("Fit"))], selected: p.goal) { p.goal = $0 }
            Caption(tr("Days a week"))
            Segments(options: (2...6).map { ($0, "\($0)") }, selected: p.daysPerWeek) { p.daysPerWeek = $0 }
            Caption(tr("Where you train"))
            place(.fullGym, "dumbbell", tr("Gym"), tr("Full equipment"))
            place(.dumbbells, "house", tr("At home"), tr("Dumbbells"))
            place(.bodyweight, "figure.strengthtraining.functional", tr("No gear"), tr("Bodyweight"))
            Caption(tr("Experience"))
            Segments(options: [(Experience.beginner, tr("New")), (.intermediate, tr("Some")), (.advanced, tr("Experienced"))], selected: p.experience) { p.experience = $0 }
            Small(p.experience.blurb)
            Caption(tr("Your name"))
            TextField(tr("Your name"), text: Binding(get: { p.displayName ?? "" }, set: { p.displayName = String($0.prefix(40)) })).textContentType(.givenName).box()
            Caption(tr("About you (optional)"))
            Small(tr("Lets the coach suggest your first weights instead of asking you to guess. Stays on this iPhone."))
            Segments(options: [("M", tr("Male")), ("F", tr("Female")), ("", tr("Skip"))], selected: p.sex ?? "") { p.sex = $0.isEmpty ? nil : $0 }
            HStack(spacing: 10) {
                TextField(tr("Age"), text: $age).keyboardType(.numberPad).box()
                TextField(tr("Bodyweight ({0})", Units.label), text: $weight).keyboardType(.decimalPad).box()
            }
        }
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Save")) { save() }.fontWeight(.bold) } }
    }

    /// The program you follow with these days, or the split the coach would use.
    private var ticket: (name: String, week: [String?], program: TrainingProgram?) {
        if let q = model.programView?.program, q.dayOptions.contains(p.daysPerWeek) { return (q.name, ProgramTicket.week(q, days: p.daysPerWeek), q) }
        let n = p.daysPerWeek
        func letter(_ s: String) -> String { String(tr(s).replacingOccurrences(of: "Tren ", with: "").prefix(1)).uppercased() }
        let (name, letters): (String, [String]) = n <= 3 ? (tr("Full-body sessions"), Array(repeating: letter("Full body"), count: 3)) : n == 4 ? (tr("Upper / lower split"), ["Upper", "Lower", "Upper", "Lower"].map(letter)) : (tr("Push / pull / legs split"), ["Push", "Pull", "Legs", "Push", "Pull", "Legs"].map(letter))
        return (name, ProgramTicket.spread(letters, days: n), nil)
    }

    private func place(_ e: Equipment, _ icon: String, _ title: String, _ sub: String) -> some View { Rows(hot: p.equipment == e, [Line(icon, title, sub, action: { p.equipment = e }) { Tick(on: p.equipment == e) }.any()]) }

    private func save() {
        let name = (p.displayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines), a = age.trimmingCharacters(in: .whitespaces), w = weight.trimmingCharacters(in: .whitespaces)
        var out = p
        guard !name.isEmpty else { error = tr("Please enter your name."); return }
        out.displayName = name
        if a.isEmpty { out.age = nil } else if let n = Int(a), (LegalText.minAge...99).contains(n) { out.age = n } else { error = tr("Ironcue is for adults 18 and over. Enter an age from 18 to 99, or leave it blank."); return }
        if w.isEmpty { out.bodyweightKg = nil } else if let v = Double(w.replacingOccurrences(of: ",", with: ".")), v.isFinite, (1...1500).contains(v) { out.bodyweightKg = Units.fromDisplay(v) } else { error = tr("Check your bodyweight, or leave it blank."); return }
        model.saveProfile(out); dismiss()
    }
}

// MARK: - Health

/// Off by default; turning it on shows Apple's permission sheet.
struct AppleHealthRows: View {
    @State private var on = HealthSync.enabled && HealthSync.canSaveWorkouts
    @State private var message: String?
    var body: some View {
        SwitchLine("dumbbell", tr("Save my workouts"), message ?? (HealthSync.available ? tr("Strength workouts and bodyweight, to Apple Health") : tr("Apple Health isn't available on this device.")), on: on, enabled: HealthSync.available) { want in
            if !want { HealthSync.enabled = false; on = false; message = nil; return }
            Task {
                _ = await HealthSync.requestAccess()
                let ok = HealthSync.canSaveWorkouts
                HealthSync.enabled = ok; on = ok
                message = ok ? tr("Connected. New workouts and bodyweight entries will be saved to Apple Health.") : tr("Apple Health access wasn't allowed. You can change it in the Health app under Sharing → Apps → Ironcue.")
            }
        }
    }
}

/// "Count runs and rides", and this week's from Apple Health (time and distance only).
/// "Show my steps": off by default.
struct StepsRow: View {
    @State private var on = HealthSync.stepsEnabled
    var body: some View {
        SwitchLine("figure.walk", tr("Show my steps"), tr("On Home, only for you. They stay on this phone and don't count toward your crew goal."), on: on) { want in
            if !want { HealthSync.stepsEnabled = false; on = false; return }
            Task { let ok = await HealthSync.requestStepsAccess(); HealthSync.stepsEnabled = ok; on = ok }
        }
    }
}

struct CardioRows: View {
    @Environment(PartnerModel.self) private var pm
    @State private var on = HealthSync.cardioEnabled
    @State private var week: [HealthSync.Cardio]?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SwitchLine("figure.run", tr("Count runs and rides"), tr("They count toward your crew goal. Time and distance only."), on: on) { want in
                if !want { HealthSync.cardioEnabled = false; on = false; return }
                Task { let ok = await HealthSync.requestCardioAccess(); HealthSync.cardioEnabled = ok; on = ok }
            }
            if on, let week {
                Rectangle().fill(Brand.line).frame(height: 1)
                Caption(tr("THIS WEEK FROM HEALTH")).padding(.top, 8)
                if week.isEmpty { Small(tr("No runs or rides yet this week.")).padding(.vertical, 10) }
                ForEach(week, id: \.startMs) { c in line(c) }
            }
        }
        .task(id: on) {
            guard on else { week = nil; return }
            await syncCardio(pm)
            var cal = Calendar(identifier: .iso8601); cal.timeZone = .current
            week = await HealthSync.readCardio(since: cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date().addingTimeInterval(-7 * 86_400)).sorted { $0.startMs < $1.startMs }
        }
    }
    private func line(_ c: HealthSync.Cardio) -> some View {
        let day = dateText(c.startMs, .dateTime.weekday(.abbreviated)), ride = c.sport == "ride"
        return Line(ride ? "bicycle" : "figure.run", ride ? tr("Ride") : tr("Run"), [day, c.distanceKm.map { Units.distance($0) }].compactMap { $0 }.joined(separator: " · "), action: nil) { Text(tr("{0} min", Int((c.endMs - c.startMs) / 60_000))).font(Typo.bodyBold).foregroundStyle(Brand.ink) }
    }
}

// MARK: - Body

struct BodyView: View {
    @Environment(AppModel.self) private var model
    @State private var metric: BodyMetric = .weight
    @State private var adding = false
    @State private var removing: BodyEntry?

    var body: some View {
        let s = BodyLog.series(model.bodyLog, metric)
        RedPage(tr("Body")) {
            ChipRow(options: BodyMetric.allCases.map { ($0, $0.label) }, selected: metric) { metric = $0 }
            RedCard {
                if let last = s.last { trend(s, last) } else { Text(tr("Nothing logged yet")).font(Typo.title).foregroundStyle(Brand.ink); Small(tr("Log your bodyweight and measurements to see the trend.")) }
            }
            BigButton(tr("Log {0}", metric.label.lowercased())) { adding = true }
            if !s.isEmpty {
                Caption(tr("HISTORY"))
                Rows(s.reversed().prefix(60).map { e in
                    Line(nil, BodyLog.format(metric, e.value), shortDay(e.takenAt), action: nil) { Button { removing = e } label: { Image(systemName: "xmark").foregroundStyle(Brand.muted).frame(width: 44, height: 44) }.accessibilityLabel(tr("Delete")) }.any()
                })
            }
            Small(tr("Stays on your phone. Only you see it. Logging a bodyweight also keeps your starting weights current."))
        }
        .sheet(isPresented: $adding) { AddBodySheet(metric: metric, last: s.last.map { metric.toDisplay($0.value) }) }
        .alert(tr("Delete this entry?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Delete"), role: .destructive) { if let e = removing { model.deleteBody(e.id) } }
        }
    }

    @ViewBuilder private func trend(_ s: [BodyEntry], _ last: BodyEntry) -> some View {
        HStack(spacing: 10) {
            Text(trimNum(metric.toDisplay(last.value))).font(Typo.number(68)).foregroundStyle(Brand.ink)
            VStack(alignment: .leading, spacing: 2) { Text(metric.unit()).font(Typo.bodyBold).foregroundStyle(Brand.ink); Small(shortDay(last.takenAt)) }
        }
        if let c = BodyLog.change(model.bodyLog, metric, days: 30, now: model.nowMs) { Small(tr("{0} in 30 days", (c > 0 ? "+" : c < 0 ? "−" : "±") + BodyLog.format(metric, abs(c)))) }
        if s.count >= 2 {
            let shown = Array(s.suffix(30))
            TrendChart(values: shown.map { metric.toDisplay($0.value) }).frame(height: 150)
            HStack { Small(shortDay(shown[0].takenAt)); Spacer(); Small(shortDay(last.takenAt)) }
        } else { Small(tr("Log one more to see the trend.")) }
    }
}

private struct AddBodySheet: View {
    let metric: BodyMetric
    let last: Double?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var value: Double?
    @State private var date = Date()
    @State private var error: String?
    @State private var typing = false
    @State private var text = ""
    var body: some View {
        let v = value ?? last
        BottomSheet(tr("Log {0}", metric.label.lowercased())) {
            BigStepper(value: v.map { trimNum($0) } ?? "–", unit: metric.unit(), less: { if let v { value = max(0, v - 0.1) } }, more: { if let v { value = v + 0.1 } }, tap: { text = v.map { trimNum($0) } ?? ""; typing = true })
            if let error { Small(error, Brand.down) }
            DatePicker(tr("Date"), selection: $date, in: ...Date(), displayedComponents: .date).font(Typo.bodyBold).foregroundStyle(Brand.ink)
            BigButton(tr("Save"), enabled: v != nil) { error = model.addBody(metric, shown: v, takenAt: date); if error == nil { dismiss() } }
        }
        .onAppear { if last == nil { typing = true } }
        .alert("\(metric.label) (\(metric.unit()))", isPresented: $typing) {
            TextField("", text: $text).keyboardType(.decimalPad)
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Done")) { if let n = Double(text.replacingOccurrences(of: ",", with: ".")), n.isFinite, (0...2000).contains(n) { value = n } }
        }
    }
}

// MARK: - Import

struct ImportReviewView: View {
    @Environment(\.dismiss) private var dismiss
    let parsed: CsvImport.Parsed
    let onImport: ([String: String?], Bool) -> Void
    @State private var match: [String: String?]
    @State private var lbs: Bool
    @State private var picking: Name?
    @State private var query = ""
    struct Name: Identifiable { let id: String }

    init(parsed: CsvImport.Parsed, defaultLbs: Bool, onImport: @escaping ([String: String?], Bool) -> Void) {
        self.parsed = parsed; self.onImport = onImport
        var m: [String: String?] = [:]
        for e in parsed.exercises { m[e] = .some(CsvImport.match(e)) }
        _match = State(initialValue: m); _lbs = State(initialValue: defaultLbs)
    }

    private func ours(_ n: String) -> String? { match[n] ?? nil }

    var body: some View {
        let open = parsed.exercises.filter { ours($0) == nil }.count
        FullPage(tr("Import your workouts")) {
            RedCard {
                Caption(tr("Found"), Brand.link)
                HStack(spacing: 20) { number(parsed.workouts.count, tr("workouts")); number(parsed.setCount, tr("sets")) }
                if let a = parsed.workouts.first, let b = parsed.workouts.last { Small(tr("From {0} to {1}", shortDay(a.startedAt), shortDay(b.startedAt))) }
                if parsed.skippedRows > 0 { Small(tr("{0} rows skipped (warm-ups, cardio or empty sets).", parsed.skippedRows)) }
            }
            if parsed.lbs == nil { Caption(tr("WEIGHTS IN THIS FILE ARE IN")); Segments(options: [(true, "lb"), (false, "kg")], selected: lbs) { lbs = $0 } }
            Caption(tr("EXERCISES"))
            Small(open == 0 ? tr("All exercises matched. Tap one to change it.") : tr("{0} not recognised: they'll be added as your own exercises, or tap to pick one of ours.", open))
            Rows(parsed.exercises.map { n in Line(ours(n) == nil ? "plus" : "dumbbell", n, ours(n).map { "→ " + tr($0) } ?? tr("Add as my own exercise")) { query = ""; picking = Name(id: n) }.any() })
            Small(tr("Workouts already in Ironcue aren't added twice."))
        } bottom: {
            BigButton(tr("Import {0} workouts", parsed.workouts.count)) { onImport(match, lbs) }
            LineButton(tr("Cancel")) { dismiss() }
        }
        .sheet(item: $picking) { n in pick(n.id) }
    }

    private func number(_ n: Int, _ l: String) -> some View { HStack(alignment: .lastTextBaseline, spacing: 8) { Text(n.formatted(.number.locale(Locale(identifier: I18n.lang)))).font(Typo.number(54)).foregroundStyle(Brand.ink); Small(l) } }

    private func pick(_ n: String) -> some View {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let all = ExerciseCatalog.byName.keys.sorted { tr($0) < tr($1) }.filter { q.isEmpty || tr($0).lowercased().contains(q) || $0.lowercased().contains(q) }.prefix(60)
        return FullPage(n) {
            TextField(tr("Bench, squat, row…"), text: $query).autocorrectionDisabled().box()
            Rows([Line("plus", tr("Add as my own exercise"), nil, action: { match[n] = .some(nil); picking = nil }) { Tick(on: ours(n) == nil) }.any()]
                 + all.map { o in Line("dumbbell", tr(o), nil, action: { match[n] = .some(o); picking = nil }) { Tick(on: ours(n) == o) }.any() })
        }
    }
}

// MARK: - Privacy

struct PrivacyView: View {
    @Environment(AppModel.self) private var model
    @Environment(FriendsModel.self) private var friends
    let editProfile: () -> Void
    @State private var busy = false
    @State private var error: String?
    @State private var muted: [String] = []
    @State private var people = false
    @State private var asking = false

    var body: some View {
        RedPage(tr("Privacy and safety")) {
            if model.account != nil, let s = model.socialProfile { settings(s) } else {
                EmptyBox(tr("Nothing shared"), model.account == nil ? tr("Sign in to use Community. Until then nothing about you is shared.") : tr("You don't have a public profile, so nothing about you is shared."))
                if model.account != nil { BigButton(tr("Set up a profile"), action: editProfile) }
            }
        }
        .task { await reload() }
        .alert(model.socialProfile?.isPublic == true ? tr("Make your profile private?") : tr("Make your profile public?"), isPresented: $asking) {
            Button(model.socialProfile?.isPublic == true ? tr("Make it private") : tr("Make it public")) { if var p = model.socialProfile { p.isPublic.toggle(); save(p) } }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(model.socialProfile?.isPublic == true ? tr("Your posts, likes and follows are hidden until you turn it back on.")
                 : tr("Anyone on Ironcue can see your name, your posts and your training rings. Your body and health data are never shown."))
        }
        .sheet(isPresented: $people) { blocked }
    }

    @ViewBuilder private func settings(_ s: SocialAPI.Profile) -> some View {
        RedCard(hot: true) {
            Small(tr("Right now"))
            Text([s.isPublic ? tr("Public profile") : tr("Private profile"), s.onBoards ? tr("on boards") : tr("not on boards"), s.discoverable ? tr("findable") : tr("not findable")].joined(separator: " · ")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
        }
        if let error { Small(error, Brand.down) }
        Rows([
            SwitchLine("person", tr("Public profile"), tr("Off hides your posts, likes and follows."), on: s.isPublic, enabled: !busy) { _ in asking = true }.any(),
            SwitchLine("magnifyingglass", tr("Show up in search"), tr("People can find you by name, program or gym."), on: s.discoverable, enabled: !busy && s.isPublic) { var p = s; p.discoverable = $0; save(p) }.any(),
            SwitchLine("trophy", tr("Show me on boards"), tr("Your rank appears on leaderboards."), on: s.onBoards, enabled: !busy && s.isPublic) { var p = s; p.onBoards = $0; save(p) }.any(),
            SwitchLine("calendar", tr("Show my program"), tr("Lets people see and start the program you follow."), on: s.showProgram, enabled: !busy && s.isPublic) { var p = s; p.showProgram = $0; save(p) }.any(),
            SwitchLine("doc.on.doc", tr("Let people copy my workouts"), tr("Shows Copy workout on your posts."), on: s.allowCopy, enabled: !busy && s.isPublic) { var p = s; p.allowCopy = $0; save(p) }.any(),
        ])
        if s.isPublic {
            Caption(tr("Who can comment"))
            Segments(options: [("everyone", tr("Everyone")), ("followers", tr("Followers")), ("close", tr("Close")), ("off", tr("Off"))], selected: s.commentsMode) { if !busy { var p = s; p.commentsMode = $0; save(p) } }
            Small(tr("Applies to all your posts, old and new."))
            DuelSettingSection()
        }
        let count = model.blockedUsers.count + muted.count + friends.notAsking.count
        Rows([
            Line("person.2", tr("Show when I'm training"), friends.settings.visibility == "nobody" ? tr("Nobody · only people you invite") : friends.settings.visibility == "close" ? tr("Close friends") : tr("My crew and people I follow back")) { friends.showFriends = true }.any(),
            Line("hand.raised", tr("Blocked and muted"), count == 0 ? tr("Nobody blocked or muted.") : tr("{0} people", count)) { people = true }.any(),
        ])
    }

    private var blocked: some View {
        FullPage(tr("Blocked and muted")) {
            if model.blockedUsers.isEmpty, muted.isEmpty { Small(tr("Nobody blocked or muted.")) } else {
                Rows(model.blockedUsers.map { u in person(u, tr("blocked"), tr("Unblock")) { Task { _ = await SocialAPI.block(u, false); await reload() } } } + muted.map { u in person(u, tr("muted"), tr("Unmute")) { Task { _ = await SocialAPI.mute(u, false); await reload() } } })
            }
            // People you said "No, and don't ask me again" to. They can still follow you and see your posts.
            Caption(tr("NOT ASKING ME TO TRAIN"))
            if friends.notAsking.isEmpty { Small(tr("Nobody. When you say \"No, and don't ask me again\" to a request, they show up here.")) } else {
                Rows(friends.notAsking.map { n in person(n.name, tr("Since {0}", shortDay(n.since)), tr("Turn back on")) { friends.askAgain(n.userId) } })
                Small(tr("They can still follow you and see your posts. To stop everything, block them instead."))
            }
        }
    }

    private func person(_ name: String, _ sub: String, _ action: String, _ go: @escaping () -> Void) -> AnyView {
        HStack(spacing: 12) {
            Avatar(name: name, size: 40)
            VStack(alignment: .leading, spacing: 2) { Text(name).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1); Small(sub) }
            Spacer(minLength: 0)
            SmallButton(action, quiet: true, action: go)
        }
        .frame(minHeight: 64).any()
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
}

/// Who can duel and compare with you.
struct DuelSettingSection: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let now = model.duels?.setting ?? "followers"
        VStack(alignment: .leading, spacing: 12) {
            Caption(tr("Who can duel and compare with me"))
            Rows([("everyone", tr("Everyone")), ("followers", tr("People who follow me")), ("mutual", tr("Only friends (we follow each other)")), ("off", tr("No one"))].map { k, l in
                Line(nil, l, nil, action: { Task { await model.setDuelMode(k) } }) { Tick(on: now == k) }.any()
            })
        }
        .task { await model.loadDuels() }
    }
}

/// "Sign out on other phones": asks first, then says how many were signed out.
private struct SignOutOthers: View {
    @Environment(AppModel.self) private var model
    @State private var ask = false
    @State private var busy = false
    @State private var said: String?
    var body: some View {
        VStack(spacing: 8) {
            BigButton(tr("Sign out on other phones"), enabled: !busy, quiet: true) { ask = true }
            if let said { Small(said, center: true) }
        }
        .alert(tr("Sign out on other phones?"), isPresented: $ask) {
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Sign out")) {
                busy = true
                Task {
                    let n = await model.signOutOthers()
                    busy = false
                    said = n == nil ? tr("Couldn't do that. Check your connection and try again.") : n == 0 ? tr("No other phone was signed in.") : n == 1 ? tr("1 other phone was signed out.") : tr("{0} other phones were signed out.", n ?? 0)
                }
            }
        } message: { Text(tr("Use this if you lost a phone or signed in on someone else's. This phone stays signed in.")) }
    }
}
