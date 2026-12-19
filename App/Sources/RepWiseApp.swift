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

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(partner)
                .environment(friends)
        }
    }
}

/// App lifecycle: Splash → 1 Sign in → 2 Health & safety → 3 Health check → 4 Your details → Main.
struct RootView: View {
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

    var body: some View {
        ZStack {
            switch model.stage {
            case .loading: Brand.page.ignoresSafeArea()
            case .signIn: SignInView()
            case .safety: ConsentView().setupStep(1, tr("Terms and safety"))
            // New user: the three questions (the health check is the last one). Retaking it later: the old screen.
            case .healthCheck:
                if model.profile == nil { QuickSetupView() } else { HealthCheckView().setupStep(2, tr("Health check")) }
            case .details:
                // Returning on a new or reinstalled phone: restore setup answers from the backup instead of asking again.
                if model.lookingForBackup && !gaveUpOnBackup {
                    VStack(spacing: 16) {
                        ProgressView()
                        Text(tr("Looking for your backup…")).font(Typo.body).foregroundStyle(Brand.muted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Brand.page)
                    .task {
                        try? await Task.sleep(for: .seconds(12))
                        gaveUpOnBackup = true
                    }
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
            if !splashDone {
                SplashView()
            }
        }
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
        // A notification (push, banner or Activity row) opens one post or profile.
        .onReceive(NotificationCenter.default.publisher(for: Push.openTarget)) { n in
            showActivity = false
            model.openTarget = n.object as? AppModel.OpenTarget
        }
        .onReceive(NotificationCenter.default.publisher(for: Push.socialArrived)) { _ in Task { await model.pollActivity() } }
        .sheet(item: Binding(get: { model.openTarget }, set: { model.openTarget = $0 })) { t in OpenedTargetSheet(target: t) }
        .onChange(of: partner.events.count) { _, _ in model.liveEventsChanged() }
        .onChange(of: partner.liveConnected) { _, _ in model.liveEventsChanged() }
        // Founding member: shown once, after the workout's own celebration is closed.
        .sheet(isPresented: Binding(get: { model.founderCelebration != nil && model.celebration == nil },
                                    set: { if !$0 { model.founderCelebration = nil } })) {
            if let n = model.founderCelebration { FounderCelebrationView(number: n) }
        }
        // The rating prompt waits until the celebration is closed.
        .onChange(of: model.askReview && model.celebration == nil && model.founderCelebration == nil) { _, ready in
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
            if phase == .background {
                partner.stopPolling()
                model.backup.syncSoon()   // back up what was done in this visit
                model.refreshNotifications()
                WidgetBridge.save(plan: model.plan, goal: model.weekGoal, inProgress: model.active != nil)
            }
        }
        .onChange(of: theme) { _, t in (AppTheme(rawValue: t) ?? .system).apply() }
        .onChange(of: language) { _, l in
            AppLanguage.apply(l)
            model.languageChanged()
            textVersion += 1
        }
        .task {
            try? await Task.sleep(for: .seconds(SplashView.duration))
            splashDone = true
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

/// Splash (approved Dec 13): Midnight background; the logo turns in and "Ir" / "ncue" glide in around it
/// (the logo is the O); then the letters drift away, the logo moves to the centre and the app opens out of
/// the logo's hex. 2.5 s in all. With Reduce Motion it's a short fade.
struct SplashView: View {
    static let duration = 2.45
    static let midnight = Color(red: 0x0B/255, green: 0x12/255, blue: 0x20/255)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var logoIn = false
    @State private var lettersIn = false
    @State private var lettersOut = false
    @State private var centred = false
    @State private var open = false
    @State private var logoGone = false
    @State private var fade = false

    private static let font = UIFont.systemFont(ofSize: 34, weight: .heavy)
    private static let logoSize: CGFloat = 32
    /// How far the logo sits left of the word's centre ("Ir" is shorter than "ncue"): the word is centred on screen,
    /// then the logo slides right by this much to the centre, where the hole opens.
    private static var logoShift: CGFloat {
        let ir = ("Ir" as NSString).size(withAttributes: [.font: font]).width
        let ncue = ("ncue" as NSString).size(withAttributes: [.font: font]).width
        return (ncue - ir) / 2
    }

    var body: some View {
        GeometryReader { geo in
            let maxR = hypot(geo.size.width, geo.size.height)
            ZStack {
                Self.midnight
                HStack(spacing: 1) {
                    Text(verbatim: "Ir").font(Font(Self.font))
                        .opacity(lettersIn && !lettersOut ? 1 : 0)
                        .offset(x: lettersOut ? -14 : (lettersIn ? 0 : -28))
                    LogoMark(size: Self.logoSize, inverted: true)
                        .padding(.top, 3)
                        .scaleEffect(centred ? 1.15 : (logoIn ? 1 : 0.6))
                        .rotationEffect(.degrees(logoIn ? 0 : -45))
                        .opacity(logoIn && !logoGone ? 1 : 0)
                        .offset(x: centred ? Self.logoShift : 0)
                    Text(verbatim: "ncue").font(Font(Self.font))
                        .opacity(lettersIn && !lettersOut ? 1 : 0)
                        .offset(x: lettersOut ? 14 : (lettersIn ? 0 : 28))
                }
                .foregroundStyle(.white)
            }
            // The app shows through a hex hole that grows out of the logo once it's in the centre (none before that).
            .mask(HexHole(radius: open ? maxR : 0).fill(style: FillStyle(eoFill: true)))
            .opacity(fade ? 0 : 1)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task {
            if reduceMotion {
                logoIn = true; lettersIn = true
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(.easeOut(duration: 0.4)) { fade = true }
                return
            }
            let out = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.54)
            let io = { (d: Double) in Animation.timingCurve(0.65, 0, 0.35, 1, duration: d) }
            withAnimation(out) { logoIn = true }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(out) { lettersIn = true }
            try? await Task.sleep(for: .milliseconds(830))
            withAnimation(io(0.42)) { lettersOut = true }
            withAnimation(io(0.54)) { centred = true }
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(io(0.87)) { open = true }
            try? await Task.sleep(for: .milliseconds(40))
            withAnimation(.easeOut(duration: 0.32)) { logoGone = true }
        }
    }
}

/// The whole screen minus a pointy-top hexagon in the middle (even-odd fill), for the splash's reveal.
struct HexHole: Shape {
    var radius: CGFloat
    var animatableData: CGFloat { get { radius } set { radius = newValue } }
    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        guard radius > 0.5 else { return p }
        let c = CGPoint(x: rect.midX, y: rect.midY)
        p.move(to: CGPoint(x: c.x, y: c.y - radius))
        for i in 1..<6 {
            let a = CGFloat(i) * .pi / 3
            p.addLine(to: CGPoint(x: c.x + radius * sin(a), y: c.y - radius * cos(a)))
        }
        p.closeSubpath()
        return p
    }
}

/// The Ironcue mark: a hex plate with two rising chevrons (the "go up" cue). Same geometry as the
/// app icon and splash (shared/brand/brand.py in the Android repo, 108-unit grid).
/// `inverted` draws the bare white hex for use on brand blue; otherwise it's the blue icon tile.
struct LogoMark: View {
    var size: CGFloat = 44
    var inverted = false

    private static let sky = Color(red: 0x3B/255, green: 0x82/255, blue: 0xF6/255)
    private static let deep = Color(red: 0x1D/255, green: 0x4E/255, blue: 0xD8/255)
    private static let blue = Color(red: 0x25/255, green: 0x63/255, blue: 0xEB/255)
    private static let pale = Color(red: 0x9D/255, green: 0xBB/255, blue: 0xFA/255)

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
    /// The live workout is full screen, not a tab. Minimize hides it; the bar above the tabs brings it back.
    @State private var showWorkout = false
    @State private var showPrograms = false

    var body: some View {
        TabView(selection: $tab) {
            HomeView(goToWorkout: { showWorkout = true }, openYou: { tab = .you }, openCommunity: { tab = .together })
                .safeAreaInset(edge: .bottom) { resumeBar }
                .tabItem { Label(tr("Home"), systemImage: "house") }
                .tag(MainTab.home)
            TrainView(goToWorkout: { showWorkout = true })
                .safeAreaInset(edge: .bottom) { resumeBar }
                .tabItem { Label(tr("Train"), systemImage: "figure.strengthtraining.traditional") }
                .tag(MainTab.train)
            ProgressHub(showHistory: $showHistory)
                .safeAreaInset(edge: .bottom) { resumeBar }
                .tabItem { Label(tr("Progress"), systemImage: "chart.line.uptrend.xyaxis") }
                .tag(MainTab.progress)
            CommunityTab(goToWorkout: { showWorkout = true }, openPro: { showPro = true }, openPrograms: { showPrograms = true })
                .safeAreaInset(edge: .bottom) { resumeBar }
                .tabItem { Label(tr("Community"), systemImage: "person.2.fill") }
                .tag(MainTab.together)
            YouView()
                .safeAreaInset(edge: .bottom) { resumeBar }
                .tabItem { Label { Text(tr("You")) } icon: { Image(uiImage: InitialTabIcon.image(InitialTabIcon.letter(model))) } }
                .tag(MainTab.you)
        }
        // Tab switch: a light tick (the system tab bar can't animate its icons).
        .sensoryFeedback(.selection, trigger: tab)
        // Your profile is loaded at start, so You, Home and the coach show your name straight away.
        .task { if model.account != nil && model.socialProfile == nil { await model.loadSocial() } }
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
        }
        .sheet(isPresented: $showPrograms) { ProgramsTab(onStarted: { showPrograms = false }, showsDone: true) }
        // New terms for someone who accepted before: ask here, not by restarting setup.
        // Hidden only while they're in settings to export or delete their data instead.
        .sheet(isPresented: Binding(get: { !model.legal.termsAccepted && !termsPaused && !showWorkout }, set: { _ in })) {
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
            FriendsView(goToWorkout: { friends.showFriends = false; showWorkout = true },
                        findPeople: { tab = .together; model.requestCommunitySearch() })
        }
        .sheet(isPresented: Binding(get: { friends.showRequests && model.celebration == nil }, set: { friends.showRequests = $0 })) {
            RequestsView()
        }
        .sheet(isPresented: $showActivity) { ActivityInboxView(openChallenges: { showActivity = false; tab = .together }) }
        .modifier(ActivityBannerHost())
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

    @ViewBuilder private var resumeBar: some View {
        if model.active != nil && !showWorkout {
            Button { showWorkout = true } label: {
                HStack {
                    Text(tr("Workout in progress")).font(Typo.bodyBold)
                    Spacer()
                    Text(tr("Resume")).font(Typo.headline)
                }
                .foregroundStyle(.white).padding(.horizontal, 16).frame(minHeight: 48)
                .background(Brand.blue)
            }
            .buttonStyle(.plain)
        }
    }
}

