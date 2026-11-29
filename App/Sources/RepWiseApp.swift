import SwiftUI
import RepWiseCore

@main
struct RepWiseApp: App {
    @State private var model: AppModel
    @State private var partner: PartnerModel

    init() {
        // The language setting (default: follow the phone) before anything builds text.
        AppLanguage.apply(UserDefaults.standard.string(forKey: AppLanguage.key))
        Plates.setup = PlatePrefs.load()
        let m = AppModel()
        let p = PartnerModel()
        m.partner = p
        p.onSyncChanged = { [weak m] sync, name in m?.setPartnerSync(sync, name: name) }
        _model = State(initialValue: m)
        _partner = State(initialValue: p)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(partner)
                .tint(Brand.blue)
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

    var body: some View {
        ZStack {
            switch model.stage {
            case .loading: Brand.page.ignoresSafeArea()
            case .signIn: SignInView()
            case .safety: ConsentView()
            case .healthCheck: HealthCheckView()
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
                } else if !importOffered {
                    ImportOfferView { importOffered = true }
                } else {
                    DetailsView()
                }
            case .main: MainTabs()
            }
            if !splashDone {
                SplashView().transition(.opacity)
            }
        }
        .id(textVersion)
        // Crew invite links: ironcue://join/CODE (from the ironcue.app/join page).
        .onOpenURL { url in
            guard url.scheme == "ironcue", url.host == "join" else { return }
            partner.setPendingCode(url.lastPathComponent)
        }
        .environment(\.locale, language == AppLanguage.system.rawValue ? .autoupdatingCurrent : Locale(identifier: language))
        .animation(.easeOut(duration: 0.25), value: model.stage)
        .sheet(isPresented: Binding(get: { model.celebration != nil }, set: { if !$0 { model.celebration = nil } })) {
            if let c = model.celebration { CelebrationSheet(celebration: c) }
        }
        .onAppear { (AppTheme(rawValue: theme) ?? .system).apply() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await partner.refresh() }
                model.refreshServerPro()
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
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(.easeOut(duration: 0.3)) { splashDone = true }
        }
    }
}

/// Same look as the system launch screen (blue page + logo), then fades into the app.
/// Matches the system launch screen pixel-for-pixel (LaunchBackground + LaunchLogo, centred on the full
/// screen), then lifts and fades the logo so the hand-off into the app feels like one motion.
struct SplashView: View {
    @State private var lift = false
    var body: some View {
        ZStack {
            Color("LaunchBackground")
            Image("LaunchLogo")
                .scaleEffect(lift ? 1.12 : 1)
                .offset(y: lift ? -28 : 0)
                .opacity(lift ? 0 : 1)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .milliseconds(380))
            withAnimation(.easeOut(duration: 0.32)) { lift = true }
        }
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

enum MainTab: Hashable { case coach, workout, together, history, progress }

struct MainTabs: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var partner
    @State private var tab: MainTab = .coach
    @State private var showPro = false

    var body: some View {
        TabView(selection: $tab) {
            CoachView(goToWorkout: { tab = .workout })
                .tabItem { Label(tr("Coach"), systemImage: "bubble.left.and.text.bubble.right") }
                .tag(MainTab.coach)
            WorkoutView(goToCoach: { tab = .coach })
                .tabItem { Label(tr("Workout"), systemImage: "dumbbell") }
                .tag(MainTab.workout)
            TogetherView(goToWorkout: { tab = .workout }, openPro: { showPro = true })
                .tabItem { Label(tr("Together"), systemImage: "person.2.fill") }
                .tag(MainTab.together)
            HistoryView()
                .tabItem { Label(tr("History"), systemImage: "clock.arrow.circlepath") }
                .tag(MainTab.history)
            StatsView()
                .tabItem { Label(tr("Progress"), systemImage: "chart.line.uptrend.xyaxis") }
                .tag(MainTab.progress)
        }
        .overlay { LiveReactionsOverlay() }
        // An invite link was opened: go to Together, where the join prompt waits.
        .onChange(of: partner.pendingCode) { _, code in if code != nil { tab = .together } }
        .onAppear { if partner.pendingCode != nil { tab = .together } }
        .sheet(isPresented: $showPro) { NavigationStack { ProView() } }
    }
}
