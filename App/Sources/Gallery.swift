#if TEST_TOOLS && targetEnvironment(simulator)
import SwiftUI
import RepWiseCore

// Pictures of every page for checking the look (GitHub's simulator only; never in the App Store build). The app is
// started once per page with "-gallery <name>", sample workouts and a pretend server on the same computer.

enum Gallery {
    static let name: String? = UserDefaults.standard.string(forKey: "gallery")
    static var on: Bool { name != nil }
    /// Tells the picture script that the page is up, and how long the screen was busy drawing it.
    static func shown(_ since: Date) {
        DispatchQueue.main.async { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            let f = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("gallery.txt")
            try? "\(name ?? "") drawn in \(Int(Date().timeIntervalSince(since) * 1000)) ms".write(to: f, atomically: true, encoding: .utf8)
        } }
    }
}

struct GalleryRoot: View {
    @Environment(AppModel.self) private var model
    @Environment(PartnerModel.self) private var partner
    @Environment(FriendsModel.self) private var friends
    @State private var ready = false
    @State private var post: SocialAPI.Post?
    @State private var crewCode = ""

    var body: some View {
        Group { if ready { page(Gallery.name ?? "").environment(\.locale, Locale(identifier: "en")) } else { Brand.page.ignoresSafeArea() } }
            .tint(Brand.blue).modifier(EndIfAsked())
            .task {
                model.signedIn(Account(userId: UserDefaults.standard.string(forKey: "galleryUser") ?? "", name: "Sam", email: nil))
                model.acceptTerms(); model.completeHealthCheck(clearanceAdvised: false)
                if model.profile == nil { model.saveQuickProfile(QuickAnswers(goal: .hypertrophy, daysPerWeek: 4, equipment: .fullGym, experience: .intermediate)) }
                if model.history.isEmpty, !(Gallery.name ?? "").hasPrefix("new-") { model.addSampleWorkouts() }
                model.setPro(true)
                await partner.refresh(); await friends.refresh(); await model.loadSocial(); await model.loadChallenges(); await model.loadDuels(); await model.loadOwnChallenges(); await model.loadActivity(); _ = await model.loadInvite()
                if case .ok(let l) = await SocialAPI.feed(discover: false) { post = l.first { $0.kind == "workout" } ?? l.first }
                if ["workout", "one-set"].contains(Gallery.name ?? "") && model.active == nil { model.startPlannedWorkout() }
                let n = Gallery.name ?? ""
                if n == "bubble-gone" { if model.active == nil { model.startPlannedWorkout() }; model.discardWorkout() }
                if ["one-set", "rest", "rest-plain", "celebrate", "done-plain", "bubble", "bubble-rest", "open-close"].contains(n) {
                    if model.active == nil { model.startPlannedWorkout() }
                    let sets = (model.active?.sets ?? []).sorted { ($0.order, $0.index) < ($1.order, $1.index) }
                    for (i, s) in sets.prefix(n == "celebrate" || n == "done-plain" ? sets.count : sets.count / 2).enumerated() where !s.completed {
                        var t = s; t.weightKg = (s.targetWeightKg ?? 20) + (i == 0 ? 2.5 : 0); t.reps = s.targetReps ?? 8; model.logSet(t)
                    }
                    if ["one-set", "bubble", "open-close"].contains(n) { model.skipRest() }
                    if ["rest", "rest-plain", "bubble-rest"].contains(n), var t = model.active?.sets.sorted(by: { ($0.order, $0.index) < ($1.order, $1.index) }).first(where: { !$0.completed }) {
                        t.weightKg = t.targetWeightKg ?? 20; t.reps = t.targetReps ?? 8; model.logSet(t); if n == "rest" { model.askFor = t.id }
                    }
                    if n == "celebrate" || n == "done-plain" { model.finishWorkout() }
                }
                StepsLine.sample = [2100, 6600, 2500, 2050, 2650, 1900, 936]
                ready = true; Gallery.shown(Date())
            }
    }

    /// A made-up crew of 5 after the owner's Pro ended.
    private func sample(_ active: Int, notice: Bool, mine: Bool = true, out: Bool = false) -> IroncueAPI.Crew {
        let me = partner.myId ?? "me", names = ["Maya", "Alex", "Jo", "Kim"], now = nowMillis()
        let others = names.enumerated().map { i, n in IroncueAPI.Member(id: "p\(i)", name: n, since: now, paused: !notice && i >= active - 1, keep: notice && i < 2) }
        let you = IroncueAPI.Member(id: me, name: "Sam", since: now, paused: out)
        return IroncueAPI.Crew(id: "c", ownerId: mine ? me : "p0", createdAt: now, weeklyGoal: 9, sync: nil, members: [you] + others, maxMembers: 3, shrinkAt: notice ? now + 7 * 86_400_000 : nil, shrunk: !notice)
    }

    private func nav<V: View>(_ v: V) -> AnyView { AnyView(NavigationStack { v }) }

    private func page(_ n: String) -> AnyView {
        let ex = model.exercises.first { I18n.english($0.name) == "Barbell Bench Press" } ?? model.exercises[0]
        let badge = EarnedBadge(def: Achievements.all[4], earnedAt: nowMillis())
        switch n {
        case "home": return AnyView(MainTabs())
        case "train": return AnyView(TrainView(goToWorkout: {}).tabPage())
        case "progress": return AnyView(ProgressHub(showHistory: .constant(false)))
        case "history": return AnyView(ProgressHub(showHistory: .constant(true)))
        case "community": return AnyView(CommunityTab())
        case "you": return AnyView(YouView())
        case "today": return nav(CoachView(goToWorkout: {}, openPrograms: {}))
        case "workout": return AnyView(WorkoutView(goToCoach: {}))
        case "finish": return AnyView(FinishSheet(done: 9, total: 16, left: [("Overhead Press", 3), ("Dumbbell Curl", 4)], finish: {}, discard: {}))
        case "coach-card": return nav(ProgramsView())
        case "programs": return AnyView(ProgramsTab(onStarted: {}))
        case "quiz": return nav(QuizPage(experience: .intermediate, days: 4, equipment: .fullGym, onPick: { _ in }))
        case "routine": return AnyView(RoutineEditor(initial: Routine(name: "Push", items: [RoutineItem(exerciseId: ex.id, sets: 4, reps: 8)])))
        case "steps": return AnyView(StepsPage(days: [2100, 6600, 2500, 2050, 2650, 1900, 936]) {})
        case "own": return AnyView(JoinExercisesView())
        case "picker": return AnyView(ExercisePicker(exercises: model.exercises, onPick: { _ in }))
        case "exercise": return AnyView(ExercisePage(exercise: ex))
        case "howto": return AnyView(HowToSheet(name: ex.name))
        case "own": return AnyView(CustomExerciseSheet(onSave: { _, _, _, _ in nil }))
        case "plates": return nav(PlateCalculatorView())
        case "ask": return AnyView(AskCoachSheet())
        case "strength": return nav(StrengthPage())
        case "records": return nav(RecordsView(open: { _ in }))
        case "badges": return nav(BadgesView())
        case "badge": return AnyView(BadgeSheet(b: badge))
        case "win-week", "win-week-half", "win-week-done", "win-goal", "win-goal-half", "win-goal-done", "win-badge", "win-badge-half", "win-badge-done", "win-share":
            let win: Win = n.contains("week") ? Win(kind: .week, lines: [tr("WEEK {0}", 8), tr("DONE")], top: "Mon  Wed  Fri  Sat", sub: tr("{0} of {1} workouts", 4, 4))
                : n.contains("badge") ? Wins.badge(badge) : Win(kind: .strength, lines: Wins.split(ex.name) + ["225"], top: tr("Goal reached"), sub: tr("{0} estimated max", "lb"))
            let half: CGFloat = n.contains("week") ? 1.3 : n.contains("goal") ? 1.1 : 0.7
            return AnyView(WinView(wins: [win], startAt: n.contains("half") ? half : n.contains("done") || n.contains("share") ? 9 : nil, share: n.contains("share")) {})
        case "win-picture": return Slab.picture(SlabContent(win: Win(kind: .week, lines: ["WEEK 8", "DONE"], top: "Mon  Wed  Fri  Sat", sub: "4 of 4 workouts"), page: .win, hide: false, badges: [], records: [])).map { AnyView(Image(uiImage: $0).resizable().scaledToFit()) } ?? AnyView(Text("none"))
        case "level": return AnyView(LevelUpView(level: Xp.level(5000)))
        case "founder": return AnyView(FounderCelebrationView(number: 12))
        case "goals": return nav(GoalsPage())
        case "goal-new": return AnyView(AddGoalSheet())
        case "muscles": return nav(MusclesExplorerView())
        case "recovery": return nav(RecoveryView(openMuscle: { _ in }))
        case "month": return nav(MonthHeatView())
        case "balance": return nav(BalancePage(open: { _ in }))
        case "review": return nav(ReviewPage())
        case "share-week": return nav(ShareWeekView())
        case "detail": return nav(WorkoutDetailView(workoutId: model.history.first?.workout.id ?? 0))
        case "settings": return nav(SettingsHome(open: { _ in }))
        case "training": return nav(YouPageView(page: .training, path: .constant([])))
        case "look", "health", "data", "help", "account": return nav(AccountView(section: AccountSection(rawValue: n) ?? .look))
        case "delete": return nav(DeleteAccountPage(failed: { _ in }))
        case "body": return nav(BodyView())
        case "privacy": return nav(PrivacyView(editProfile: {}))
        case "notifications": return nav(YouPageView(page: .notifications, path: .constant([])))
        case "pro", "gift-pro": return nav(ProView().task { model.refreshServerPro() })
        case "gift-end": return AnyView(MainTabs().task { model.refreshServerPro() })
        case "invite", "gift-ready", "gift-on": return nav(InviteView())
        case "edit-profile": return nav(ProfileEditor(asPage: true))
        case "crew": return AnyView(TogetherView())
        case "crew-pick": return nav(RedPage("Crew") { CrewSizeCard(crew: sample(3, notice: true), openPro: {}) })
        case "crew-smaller": return nav(RedPage("Crew") { CrewSizeCard(crew: sample(3, notice: true, mine: false), openPro: {}) })
        case "crew-paused": return nav(RedPage("Crew") { CrewSizeCard(crew: sample(3, notice: false, mine: false, out: true), openPro: {}) })
        case "delete-workout": return AnyView(DeleteWorkoutSheet(logged: 5) {})
        case "bubble", "bubble-rest", "bubble-gone", "open-close": return AnyView(MainTabs())
        case "crew-manage": return partner.crew.map { nav(CrewManageView(crew: $0)) } ?? AnyView(Text("no crew"))
        case "welcome": return partner.crew.map { AnyView(CrewWelcomeView(crew: $0, myId: partner.myId, share: .constant(true), onStart: {})) } ?? AnyView(Text("no crew"))
        case "recap": return partner.crew.map { c in
            AnyView(CrewRecapView(r: CrewWeekRecap(monday: Date(), total: 12, goal: 12, streakWeeks: 3, rows: crewOrder(c, partner.myId).enumerated().map { i, m in RecapRow(id: m.id, done: 4, hit: true, record: i == 1 ? "Barbell Bench Press" : nil) })))
        } ?? AnyView(Text("no crew"))
        case "compete": return nav(CompetePage(openUser: { _ in }))
        case "challenges": return nav(ChallengesSection())
        case "boards": return nav(BoardsSection(openUser: { _ in }, openSettings: {}))
        case "friends": return AnyView(FriendsView())
        case "requests": return AnyView(RequestsView())
        case "together": return AnyView(TrainTogetherSheet(onStarted: {}))
        case "duel": return AnyView(StartDuelSheet(username: "maya_r", displayName: "Maya"))
        case "compare": return AnyView(CompareSheet(username: "maya_r"))
        case "make": return AnyView(ChallengeMakerSheet())
        case "search": return AnyView(SearchSheet(openUser: { _ in }, openPrograms: {}))
        case "saved": return AnyView(SavedPostsView())
        case "shared": return AnyView(SharedRoutineSheet(code: "9F6UNQ8H"))
        case "report": return AnyView(ReportSheet(onReport: { _ in }))
        case "person": return AnyView(ProfileCover(username: "maya_r"))
        case "bell": return AnyView(ActivityInboxView())
        case "post": return post.map { AnyView(PostDetailView(post: $0)) } ?? AnyView(Text("no post"))
        case "comments": return post.map { AnyView(CommentsSheet(post: $0)) } ?? AnyView(Text("no post"))
        case "copy": return post.map { AnyView(CopyWorkoutSheet(post: $0, goToWorkout: {})) } ?? AnyView(Text("no post"))
        case "join": return friends.trainingNow.compactMap { $0.live?.session }.first.map { AnyView(JoinFriendSheet(session: $0, onJoined: {})) } ?? AnyView(Text("nobody"))
        case "offline": return nav(RedPage("Offline") { OfflineCard {}; Skeleton() })
        case "new-home": return AnyView(MainTabs())
        case "new-you": return AnyView(YouView())
        case "new-history": return AnyView(ProgressHub(showHistory: .constant(true)))
        case "new-community": return AnyView(CommunityTab())
        case "flights": return AnyView(ZStack {
            Focus.bg.ignoresSafeArea()
            RestFlood(endsAt: Date().addingTimeInterval(45), total: 90, since: .distantPast).ignoresSafeArea()
            VStack(spacing: 40) { GoKey {}; SkipRestKey {}; Spacer() }.padding(30)
            ForEach([0.1, 0.3, 0.46, 0.66, 0.9], id: \.self) { u in FlightView(flight: .drop, since: Date(), key: CGRect(x: 30, y: 230, width: 330, height: 54), box: nil, floor: 760, at: 0.98 * u) }
            ForEach([0.1, 0.25, 0.4, 0.56], id: \.self) { t in FlightView(flight: .plate(1), since: Date(), key: CGRect(x: 30, y: 560, width: 330, height: 54), box: CGRect(x: 40, y: 380, width: 100, height: 62), floor: 760, at: t) }
        })
        case "one-set", "rest", "rest-plain": return AnyView(WorkoutView(goToCoach: {}))
        case "done-plain": return model.celebration.map { var c = $0; c.records = []; c.badges = []; return AnyView(CelebrationSheet(celebration: c)) } ?? AnyView(Text("none"))
        case "celebrate": return model.celebration.map { AnyView(CelebrationSheet(celebration: $0)) } ?? AnyView(Text("none"))
        case "signin": SavedLogin.forget(); return AnyView(SignInView())
        case "signin-back": SavedLogin(name: "Sam Carter", provider: "google").save(picture: nil); return AnyView(SignInView())
        case "signin-back-apple": SavedLogin(name: "Sam Carter", provider: "apple").save(picture: nil); return AnyView(SignInView())
        case "restore": return AnyView(RestoreView(coming: (86, 142)))
        case "restore-offline": return AnyView(RestoreOfflineView(again: {}, without: {}))
        case "consent": return AnyView(ConsentView())
        case "ask-goal": return AnyView(OnboardingDetailsView(initial: Profile(displayName: "Alex"), page: 1))
        case "ask-days": return AnyView(OnboardingDetailsView(initial: Profile(displayName: "Alex"), page: 3))
        case "yours": return AnyView(ThisIsYours(piece: .dumbbell) {})
        case "composer": return model.history.first.flatMap { model.postSummary(for: $0.workout.id) }.map { AnyView(PostComposer(summary: $0)) } ?? AnyView(Text("none"))
        case "splash-1": return AnyView(SplashView(at: 0.28) {})
        case "splash-2": return AnyView(SplashView(at: 0.9) {})
        case "splash-3": return AnyView(SplashView(at: 1.6) {})
        case "splash-4": return AnyView(SplashView(at: 1.86) {})
        case "kit1": return AnyView(ScrollView { VStack(spacing: 12) {
            BreakNumber(old: "110", new: "115", size: 120, at: 0.5); BreakNumber(old: "110", new: "115", size: 120, at: 1.05); BreakNumber(old: "110", new: "115", size: 120, at: 2.4)
            RedCard { CrackedNumber(text: "135", cracks: 12, size: 120) }; RedCard { LevelPour(level: 14, part: 0.6, size: 120) }
        }.padding(18) }.background(TabPageBackground()))
        case "kit2": return AnyView(ScrollView { VStack(spacing: 12) {
            RedCard { TiltBar(left: 3, right: 5) }; RedCard { DuelLane(part: 0.62); JarView(filled: 7, total: 12) }
            RedCard { ClimbChart(kg: [47.5, 50, 50, 50, 52.5, 47.5, 47.5, 55, 57.5, 57.5, 57.5, 52.5], next: 60) }
            HStack { CrewPlateView(parts: [1, 0.4, 1]); HalvesView(joined: true) }.frame(height: 170)
        }.padding(18) }.background(TabPageBackground()))
        default: return AnyView(Text("?" + n))
        }
    }
}

/// "-galleryEnd YES": the bottom of the page instead of the top.
private struct EndIfAsked: ViewModifier {
    func body(content: Content) -> some View {
        if UserDefaults.standard.bool(forKey: "galleryEnd") { content.defaultScrollAnchor(.bottom) } else { content }
    }
}
#endif
