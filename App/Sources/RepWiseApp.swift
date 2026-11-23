import SwiftUI
import RepWiseCore

@main
struct RepWiseApp: App {
    @State private var model: AppModel

    init() {
        // The language setting (default: follow the phone) before anything builds text.
        AppLanguage.apply(UserDefaults.standard.string(forKey: AppLanguage.key))
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Brand.blue)
        }
    }
}

/// App lifecycle: Splash → 1 Sign in → 2 Health & safety → 3 Health check → 4 Your details → Main.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var splashDone = false
    @AppStorage(AppTheme.key) private var theme = AppTheme.system.rawValue
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system.rawValue
    /// Bumped after a language change so every screen is rebuilt with the new text.
    @State private var textVersion = 0

    var body: some View {
        ZStack {
            switch model.stage {
            case .loading: Brand.page.ignoresSafeArea()
            case .signIn: SignInView()
            case .safety: ConsentView()
            case .healthCheck: HealthCheckView()
            case .details: DetailsView()
            case .main: MainTabs()
            }
            if !splashDone {
                SplashView().transition(.opacity)
            }
        }
        .id(textVersion)
        .environment(\.locale, language == AppLanguage.system.rawValue ? .autoupdatingCurrent : Locale(identifier: language))
        .animation(.easeOut(duration: 0.25), value: model.stage)
        .sheet(isPresented: Binding(get: { model.celebration != nil }, set: { if !$0 { model.celebration = nil } })) {
            if let c = model.celebration { CelebrationSheet(celebration: c) }
        }
        .onAppear { (AppTheme(rawValue: theme) ?? .system).apply() }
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
struct SplashView: View {
    var body: some View {
        ZStack {
            Brand.blue.ignoresSafeArea()
            VStack(spacing: 14) {
                LogoMark(size: 96, inverted: true)
                Text(tr("Ironcue")).font(Typo.jakarta(30, .heavy)).foregroundStyle(.white)
            }
        }
        .accessibilityHidden(true)
    }
}

struct LogoMark: View {
    var size: CGFloat = 44
    var inverted = false
    var body: some View {
        Image(systemName: "dumbbell.fill")
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(inverted ? Brand.blue : .white)
            .frame(width: size, height: size)
            .background(inverted ? Color.white : Brand.blue, in: RoundedRectangle(cornerRadius: size * 0.28))
    }
}

enum MainTab: Hashable { case coach, workout, history, progress }

struct MainTabs: View {
    @Environment(AppModel.self) private var model
    @State private var tab: MainTab = .coach

    var body: some View {
        TabView(selection: $tab) {
            CoachView(goToWorkout: { tab = .workout })
                .tabItem { Label(tr("Coach"), systemImage: "bubble.left.and.text.bubble.right") }
                .tag(MainTab.coach)
            WorkoutView(goToCoach: { tab = .coach })
                .tabItem { Label(tr("Workout"), systemImage: "dumbbell") }
                .tag(MainTab.workout)
            HistoryView()
                .tabItem { Label(tr("History"), systemImage: "clock.arrow.circlepath") }
                .tag(MainTab.history)
            StatsView()
                .tabItem { Label(tr("Progress"), systemImage: "chart.line.uptrend.xyaxis") }
                .tag(MainTab.progress)
        }
    }
}
