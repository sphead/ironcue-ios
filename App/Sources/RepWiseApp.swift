import SwiftUI
import StoreKit
import UserNotifications
import RepWiseCore

@main
struct RepWiseApp: App {
    @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var pushDelegate
    @State private var model: AppModel
    @State private var partner: PartnerModel
    @State private var friends: FriendsModel

    init() {
        // The language setting (default: follow the phone) before anything builds text.
        AppLanguage.apply(UserDefaults.standard.string(forKey: AppLanguage.key))
        Plates.setup = PlatePrefs.load()
        // Small titles in the bar use the same letters as the big ones.
        if let f = UIFont(name: "BarlowCondensed-ExtraBold", size: 25) { UINavigationBar.appearance().titleTextAttributes = [.font: f] }
        _ = Telemetry.shared
        UNUserNotificationCenter.current().delegate = NotificationTaps.shared
        CommunityCheck.register()
        CommunityCheck.schedule()
        let m = AppModel()
        let p = PartnerModel()
        m.partner = p
        let f = FriendsModel(partner: p)
        m.friends = f
        p.onSyncChanged = { [weak m] sync, name in m?.setPartnerSync(sync, name: name) }
        _model = State(initialValue: m)
        _partner = State(initialValue: p)
        _friends = State(initialValue: f)
    }

    @ViewBuilder private var root: some View {
        #if TEST_TOOLS && targetEnvironment(simulator)
        if Gallery.on { GalleryRoot() } else { RootView() }
        #else
        RootView()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            root
                .environment(model)
                .environment(partner)
                .environment(friends)
        }
    }
}

/// App lifecycle: Splash → 1 Sign in → 2 Health & safety → 3 Health check → 4 Your details → Main.
struct RootView: View {
    @State private var pendingWins: [Win] = []
    @State private var pendingLevel: Xp.Level?
    @State private var wins: WinBatch?
    @State private var levelUp = false
    @State private var recap: RecapRef?
    @AppStorage("crew_recap_week") private var recapSeen = ""
    @Environment(AppModel.self) private var model
    @State private var splashDone = false
    @State private var gaveUpOnBackup = false
    @State private var importOffered = false
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system.rawValue
    /// Bumped after a language change so every screen is rebuilt with the new text.
    @State private var textVersion = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(PartnerModel.self) private var partner
    @Environment(FriendsModel.self) private var friends
    @Environment(\.requestReview) private var requestReview

    private func offerRecap() {
        guard splashDone, recap == nil, model.active == nil, model.celebration == nil, wins == nil, !levelUp, let r = partner.weekRecap() else { return }
        let ref = RecapRef(recap: r)
        if ref.id != recapSeen { recap = ref }
    }

    var body: some View {
        ZStack {
            // Signed in for the first time on this phone: ask before anything is backed up (never during a workout).
            if model.askBackup {
                BackupChoiceView { model.backup.setEnabled($0) }
            } else {
            switch model.stage {
            case .loading: Brand.page.ignoresSafeArea()
            case .signIn: SignInView()
            case .safety: ConsentView()
            // New user: the three questions (the health check is the last one). Retaking it later: the old screen.
            case .healthCheck:
                if model.profile == nil { QuickSetupView() } else { HealthCheckView().setupStep(2, tr("Health check")) }
            case .details:
                // Returning on a new or reinstalled phone: restore setup answers from the backup instead of asking again.
                if model.lookingForBackup && !gaveUpOnBackup {
                    RestoreView(coming: model.backup.coming)
                        // Gives up after a while without news; while workouts are coming in, it keeps waiting for them.
                        .task(id: model.backup.coming == nil) {
                            guard model.backup.coming == nil else { return }
                            try? await Task.sleep(for: .seconds(20))
                            if !Task.isCancelled { gaveUpOnBackup = true }
                        }
                } else if !gaveUpOnBackup, model.backup.noConnection, model.backup.enabled, model.quickAnswers == nil {
                    RestoreOfflineView(again: { model.backup.lookAgain() }, without: { gaveUpOnBackup = true })
                } else if let q = model.quickAnswers {
                    // Answered the three questions: save with sensible defaults (all editable in You → Training).
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(Brand.page)
                        .task { model.saveQuickProfile(q) }
                } else if !importOffered {
                    ImportOfferView { importOffered = true }.setupStep(3, tr("Your history"))
                } else {
                    DetailsView().setupStep(4, tr("About you"))
                }
            case .main: MainTabs()
            }
            }
            if !splashDone {
                SplashView { splashDone = true }
            }
        }
        .environment(\.splashUp, !splashDone)
        .id(textVersion)
        // Crew invite links: ironcue://join/CODE (from the ironcue.app/join page).
        .onOpenURL { url in
            if url.scheme == "ironcue", url.host == "routine" {
                let code = url.lastPathComponent.uppercased()
                if code.range(of: "^[A-HJ-NP-Z2-9]{8}$", options: .regularExpression) != nil { model.pendingShareCode = code }
                return
            }
            guard url.scheme == "ironcue", url.host == "join" else { return }
            partner.setPendingCode(url.lastPathComponent)
        }
        .sheet(isPresented: Binding(get: { model.pendingShareCode != nil && model.celebration == nil },
                                    set: { if !$0 { model.pendingShareCode = nil } })) {
            if let code = model.pendingShareCode { SharedRoutineSheet(code: code) }
        }
        .environment(\.locale, language == AppLanguage.system.rawValue ? .autoupdatingCurrent : Locale(identifier: language))
        .animation(.easeOut(duration: 0.25), value: model.stage)
        .sheet(isPresented: Binding(get: { model.celebration != nil }, set: { if !$0 { model.celebration = nil } })) {
            if let c = model.celebration { CelebrationSheet(celebration: c) }
        }
        // Training now with friends.
        .onReceive(NotificationCenter.default.publisher(for: Push.openFriendSession)) { n in
            friends.openSession = n.object as? String
            friends.showFriends = true
            Task { await friends.refresh() }
        }
        .onChange(of: partner.events.count) { _, _ in model.liveEventsChanged() }
        .onChange(of: partner.liveConnected) { _, _ in model.liveEventsChanged() }
        // What you earned first (your week, a strength goal, your best new badge), then the new level, once the summary is closed.
        .onChange(of: model.celebration == nil) { _, closed in
            if !closed, let c = model.celebration { pendingWins = c.wins; pendingLevel = c.facts.flatMap { $0.leveledUp ? $0.levelAfter : nil } }
            else if closed { DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { if !pendingWins.isEmpty { wins = WinBatch(wins: pendingWins); pendingWins = [] } else if pendingLevel != nil { levelUp = true } } }
        }
        .fullScreenCover(item: $wins, onDismiss: { if pendingLevel != nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { levelUp = true } } }) { b in WinView(wins: b.wins) { wins = nil } }
        .sheet(isPresented: $levelUp, onDismiss: { pendingLevel = nil }) { if let l = pendingLevel { LevelUpView(level: l) } }
        // The crew's week, once, from Sunday evening to Tuesday, when nothing else is on the screen.
        .onChange(of: partner.feed.count) { _, _ in offerRecap() }
        .onChange(of: scenePhase) { _, p in if p == .active { offerRecap() } }
        .sheet(item: $recap, onDismiss: {}) { r in CrewRecapView(r: r.recap).onDisappear { recapSeen = r.id } }
        // Founding member: shown once, after the workout's own celebration is closed.
        .sheet(isPresented: Binding(get: { model.founderCelebration != nil && model.celebration == nil && wins == nil && pendingWins.isEmpty },
                                    set: { if !$0 { model.founderCelebration = nil } })) {
            if let n = model.founderCelebration { FounderCelebrationView(number: n) }
        }
        // The rating prompt waits until the summary and your wins are closed.
        .onChange(of: model.askReview && model.celebration == nil && model.founderCelebration == nil && wins == nil && pendingWins.isEmpty) { _, ready in
            if ready { model.askReview = false; requestReview() }
        }
        .tint(Brand.blue)
        .onAppear { (AppTheme(rawValue: theme) ?? .system).apply() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await partner.refreshIfStale() }
                Telemetry.shared.appOpened()
                model.refreshServerPro()
                if SessionKeychain.token != nil { Task { await model.loadInvite() } }
                if SessionKeychain.token != nil { Push.register(); Task { await friends.refresh() } }
                model.backup.syncSoon()   // bring in changes from other phones
                partner.startPolling()
            }
            if phase != .active { model.flush() }
            if phase == .background {
                partner.stopPolling()
                model.backup.syncSoon()   // back up what was done in this visit
                model.refreshNotifications()
                WidgetBridge.save(plan: model.plan, goal: model.weekGoal, inProgress: model.active != nil,
                                  piece: IronArt.forge(model.forge.piece, model.forge.stage), grooves: model.lastGrooves)
            }
        }
        .onChange(of: theme) { _, t in (AppTheme(rawValue: t) ?? .system).apply() }
        .onChange(of: language) { _, l in
            AppLanguage.apply(l)
            model.languageChanged()
            textVersion += 1
        }
    }
}

/// "Step 2 of 4 · Health check" with four bars above each setup screen.
private struct SetupStep: ViewModifier {
    let step: Int
    let title: String
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("Step {0} of {1} · {2}", step, 4, title)).font(Typo.caps).foregroundStyle(Brand.muted)
                HStack(spacing: 4) {
                    ForEach(1...4, id: \.self) { i in
                        Capsule().fill(i <= step ? Brand.blue : Brand.line).frame(height: 4)
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 8)
            .background(Brand.page)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("Step {0} of {1} · {2}", step, 4, title))
        }
    }
}

extension View {
    func setupStep(_ step: Int, _ title: String) -> some View { modifier(SetupStep(step: step, title: title)) }
}

/// The Ironcue mark: a hex plate with two rising chevrons (the "go up" cue). Same geometry as the
/// app icon and splash (shared/brand/brand.py in the Android repo, 108-unit grid).
/// `inverted` draws the bare white hex for use on brand blue; otherwise it's the blue icon tile.
struct LogoMark: View {
    var size: CGFloat = 44
    var inverted = false

    private static let sky = Color(red: 0xE5/255, green: 0x40/255, blue: 0x5A/255)
    private static let deep = Color(red: 0x9A/255, green: 0x1A/255, blue: 0x30/255)
    private static let blue = Color(red: 0xB0/255, green: 0x1E/255, blue: 0x38/255)
    private static let pale = Color(red: 0xF3/255, green: 0xA5/255, blue: 0xB2/255)

    var body: some View {
        Canvas { ctx, sz in
            let k = sz.width / 108
            let s: CGFloat = inverted ? 1.0 : 0.8
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (54 + (x - 54) * s) * k, y: (54 + (y - 54) * s) * k) }
            var hex = Path()
            for i in 0..<6 {
                let a = CGFloat(i) * .pi / 3
                let p = pt(54 + 29 * sin(a), 54 - 29 * cos(a))
                if i == 0 { hex.move(to: p) } else { hex.addLine(to: p) }
            }
            hex.closeSubpath()
            func chevron(_ y: CGFloat) -> Path {
                var c = Path(); c.move(to: pt(42, y + 12)); c.addLine(to: pt(54, y)); c.addLine(to: pt(66, y + 12)); return c
            }
            ctx.fill(hex, with: .color(.white))
            ctx.stroke(hex, with: .color(.white), style: StrokeStyle(lineWidth: 6 * s * k, lineJoin: .round))
            let line = StrokeStyle(lineWidth: 7 * s * k, lineCap: .round, lineJoin: .round)
            ctx.stroke(chevron(40), with: .color(Self.pale), style: line)
            ctx.stroke(chevron(54), with: .color(inverted ? Self.blue : Self.deep), style: line)
        }
        .frame(width: size, height: size)
        .background {
            if !inverted {
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .fill(LinearGradient(colors: [Self.sky, Self.deep], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .accessibilityHidden(true)
    }
}

enum MainTab: Hashable { case home, train, progress, together, you }

struct MainTabs: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var partner
    @Environment(FriendsModel.self) private var friends
    @State private var tab: MainTab = .home
    @State private var showPro = false
    @State private var showHistory = false
    @State private var showActivity = false
    @State private var showAccount = false
    /// The new-terms prompt steps aside while someone exports or deletes their data.
    @State private var termsPaused = false
    /// The live workout is full screen, not a tab. Minimize hides it; the bubble on Home brings it back.
    @State private var showWorkout = false
    /// What the workout grows out of, and what it goes back into.
    @State private var workoutFrom: (id: String, tab: MainTab) = ("start", .home)
    @State private var showPrograms = false
    /// The opening animation is over and Home is on the screen.
    @State private var atHome = false
    @Environment(\.splashUp) private var splashUp
    @Namespace private var homeSpace
    @Namespace private var trainSpace
    @Namespace private var progressSpace
    @Namespace private var togetherSpace
    @Namespace private var youSpace

    var body: some View {
        TabView(selection: $tab) {
            HomeView(goToWorkout: { openWorkout("start") }, openYou: { tab = .you }, openCommunity: { tab = .together })
                .safeAreaInset(edge: .bottom, spacing: 0) { WorkoutBubbles(on: tab == .home && !showWorkout) { openWorkout("bubble") } }
                .environment(\.fluidSpace, homeSpace)
                .tabItem { Label(tr("Home"), systemImage: "house") }
                .tag(MainTab.home)
            TrainView(goToWorkout: { openWorkout("start") })
                .environment(\.fluidSpace, trainSpace)
                .tabItem { Label(tr("Train"), systemImage: "figure.strengthtraining.traditional") }
                .tag(MainTab.train)
            ProgressHub(showHistory: $showHistory, goToWorkout: { openWorkout("start") })
                .environment(\.fluidSpace, progressSpace)
                .tabItem { Label(tr("Progress"), systemImage: "chart.line.uptrend.xyaxis") }
                .tag(MainTab.progress)
            CommunityTab(goToWorkout: { openWorkout("start") }, openPro: { showPro = true }, openPrograms: { showPrograms = true })
                .environment(\.fluidSpace, togetherSpace)
                .tabItem { Label(tr("Community"), systemImage: "person.2.fill") }
                .tag(MainTab.together)
            YouView(goToWorkout: { openWorkout("start") })
                .environment(\.fluidSpace, youSpace)
                .tabItem { Label { Text(tr("You")) } icon: { Image(uiImage: InitialTabIcon.image(InitialTabIcon.letter(model))) } }
                .tag(MainTab.you)
        }
        // Tab switch: a light tick (the system tab bar can't animate its icons).
        .sensoryFeedback(trigger: tab) { _, _ in showWorkout ? nil : .selection }
        // The tab bar shrinks while you scroll down and comes back when you scroll up.
        .steadyTabBar()
        // Your profile is loaded at start, so You, Home and the coach show your name straight away.
        .task(id: model.account != nil) { await model.warmProfile() }
        // Load both bodies once at start, so muscle colours show at once when a body screen opens.
        .task { _ = BodyScene.Model.load(female: false); _ = BodyScene.Model.load(female: true) }
        // Discarding (or finishing) ends the workout: close the full-screen workout so the tabs come back,
        // instead of leaving an empty "No workout yet today" page with no way out but the account button.
        .onChange(of: model.active == nil) { _, ended in
            if ended && showWorkout { showWorkout = false }
        }
        .fullScreenCover(isPresented: $showWorkout) {
            WorkoutView(goToCoach: { showWorkout = false; tab = .home },
                        onFinished: { showWorkout = false; showHistory = true; tab = .progress },
                        onMinimize: { showWorkout = false })
                .environment(\.openAccount, { showWorkout = false; tab = .you })
                .overlay { LiveReactionsOverlay() }   // the one below is behind this page
                .fluidPage(workoutFrom.id, space(workoutFrom.tab))
                .task {
                    // Once it's open: Home waits behind it, so minimizing goes into the bubble there.
                    try? await Task.sleep(for: .seconds(0.8))
                    if showWorkout, model.active != nil { tab = .home; workoutFrom = ("bubble", .home) }
                }
        }
        .sheet(isPresented: $showPrograms) { ProgramsTab(onStarted: { showPrograms = false }, showsDone: true) }
        // Not on top of the opening animation: a moment after Home is there.
        .task(id: splashUp) { if !splashUp { try? await Task.sleep(for: .seconds(0.7)); if !Task.isCancelled { atHome = true } } }
        // New terms for someone who accepted before: ask here, not by restarting setup.
        // Hidden only while they're in settings to export or delete their data instead.
        .sheet(isPresented: Binding(get: { !model.legal.termsAccepted && atHome && !termsPaused && !showWorkout }, set: { _ in })) {
            TermsUpdateSheet(manageData: {
                termsPaused = true
                // Let this sheet close before Account opens (one sheet at a time).
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showAccount = true }
            })
        }
        .overlay { LiveReactionsOverlay() }
        // An invite link was opened: go to Community → Crew, where the join prompt waits.
        .onChange(of: partner.pendingCode) { _, code in if code != nil { tab = .together } }
        .onReceive(NotificationCenter.default.publisher(for: CommunityCheck.openCommunity)) { _ in
            tab = .together
            model.requestCommunity()
        }
        .onAppear {
            if partner.pendingCode != nil { tab = .together }
            NotificationTaps.screensReady()
        }
        // Fewer server calls: check for crew sessions every 30 s only while Together is on screen.
        .onChange(of: tab) { _, t in partner.setFocused(t == .together) }
        .sheet(isPresented: $showPro) { NavigationStack { ProView() } }
        .sheet(isPresented: $showAccount, onDismiss: { termsPaused = false }) { AccountSheet() }
        .sheet(isPresented: Binding(get: { friends.showFriends && model.celebration == nil }, set: { friends.showFriends = $0 })) {
            FriendsView(goToWorkout: { friends.showFriends = false; openWorkout("start") },
                        findPeople: { tab = .together; model.requestCommunitySearch() })
        }
        .sheet(isPresented: Binding(get: { friends.showRequests && model.celebration == nil }, set: { friends.showRequests = $0 })) {
            RequestsView()
        }
        .sheet(isPresented: $showActivity) { ActivityInboxView(openChallenges: { showActivity = false; tab = .together }).fluidPage("bell", space(tab)) }
        .modifier(ActivityBannerHost())
        #if TEST_TOOLS && targetEnvironment(simulator)
        // Picture tour only: opens the workout and minimizes it again.
        .task { if Gallery.name == "open-close" { try? await Task.sleep(for: .seconds(1)); openWorkout("start"); try? await Task.sleep(for: .seconds(3)); showWorkout = false } }
        #endif
        // A notification (push, banner or Activity row) opens one post or profile.
        .modifier(OpenTargetHost(close: { showActivity = false }))
        .environment(\.openActivity, { showActivity = true })
        .environment(\.openAccount, { tab = .you })
        // Live banners: check for new activity every 30 seconds (push does the real-time part) while the app is open.
        .task(id: model.socialProfile?.username) {
            while !Task.isCancelled {
                await model.pollActivity()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    /// The place on each tab that the workout and the notifications grow out of.
    private func space(_ t: MainTab) -> Namespace.ID {
        switch t { case .home: homeSpace; case .train: trainSpace; case .progress: progressSpace; case .together: togetherSpace; case .you: youSpace }
    }

    private func openWorkout(_ from: String) { workoutFrom = (from, tab); showWorkout = true }
}

