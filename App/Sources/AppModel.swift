import SwiftUI
import Observation
import UserNotifications
import RepWiseCore

/// Today-only choices from the Coach screen. Cleared when a workout is finished. Never saved.
struct SessionChoices: Equatable {
    var feelingOff = false
    var swaps: [Int64: Int64] = [:]
    var loadAdjust: [Int64: Int] = [:]

    var options: SessionOptions {
        SessionOptions(feelingOff: feelingOff, swaps: swaps, loadAdjust: loadAdjust)
    }
}

private let restNotificationId = "ironcue.rest"

struct ProgramView {
    let program: TrainingProgram
    let active: ActiveProgram
    let progress: ProgramProgress
    /// A Pro program while Pro is off: kept, but the coach picks your days until you're Pro again.
    let locked: Bool
    /// In the free 7-day trial: days left.
    var trialWorkoutsLeft: Int? = nil
}

/// Last plan's headline, shown instantly on the next launch while the coach re-plans.
struct PlanPreview: Codable, Equatable {
    let title: String
    let minutes: Int
    let exercises: [String]

    static func load() -> PlanPreview? {
        UserDefaults.standard.data(forKey: "planPreview").flatMap { try? JSONDecoder().decode(PlanPreview.self, from: $0) }
    }
    func save() { if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: "planPreview") } }
}

struct ChatLine: Identifiable, Equatable {
    let id = UUID()
    let fromUser: Bool
    let text: String
}

struct SwapChoice: Identifiable {
    let exercise: ExerciseInfo
    let preview: String
    var best = false
    var id: Int64 { exercise.id }
}

/// The app's single source of truth for the UI (iOS counterpart of MainViewModel).
/// Every change goes through the store, then `refresh()` republishes derived state.
@MainActor
@Observable
final class AppModel {
    private let store: RepWiseStore

    private(set) var stage: AppStage = .loading
    private(set) var profile: Profile?
    private(set) var account: Account?
    private(set) var legal = LegalState()
    private(set) var plan: WorkoutPlan?
    /// Shown on the Today screen until the first plan of this launch is ready.
    let planPreview: PlanPreview? = PlanPreview.load()
    private(set) var active: Workout?
    /// The workout deleted in the last 24 hours, while no other one is open.
    private(set) var deleted: DeletedWorkout?
    private(set) var history: [HistoryItem] = []
    private(set) var stats = StatsState()
    var choices = SessionChoices() { didSet { if choices != oldValue { replan() } } }

    /// Pro test switch (test builds only).
    private(set) var testPro = false
    let purchases = Purchases()
    /// Pro is on with an active App Store subscription, or the test switch in a test build.
    var pro: Bool { purchases.entitled || serverPro || (BuildInfo.isTestBuild && testPro) }

    /// Pro on your Ironcue account (for example bought on Android), checked by the server. Cached for offline use.
    private(set) var serverPro: Bool = UserDefaults.standard.double(forKey: "serverProUntil") > Date().timeIntervalSince1970
    /// The Pro on the account is a gift from Ironcue (started on Android): it ends by itself.
    private(set) var serverGift: Bool = UserDefaults.standard.bool(forKey: "serverProGift")
    /// Pro's next renewal, or the end of a gift, for the reminder card and notification.
    var proRenewal: ProReminder.Plan? {
        if purchases.entitled || purchases.renewal != nil { return purchases.renewal }
        guard serverPro, serverGift else { return nil }
        return .init(endsAt: Int64(UserDefaults.standard.double(forKey: "serverProUntil") * 1000), autoRenew: false, yearly: false, free: true, gift: true)
    }

    // MARK: invite a friend

    private(set) var invite: SocialAPI.InviteInfo?
    /// Set to the founding-member number right after this account qualifies (shows the celebration once).
    var founderCelebration: Int?
    /// Joined with a code and not yet qualified: workouts get timed by the server.
    private var invitePending: Bool {
        get { UserDefaults.standard.bool(forKey: "invitePending") }
        set { UserDefaults.standard.set(newValue, forKey: "invitePending") }
    }
    /// "<workout id>:<server token>" for the workout being timed.
    private var inviteWorkout: String? {
        get { UserDefaults.standard.string(forKey: "inviteWorkout") }
        set { UserDefaults.standard.set(newValue, forKey: "inviteWorkout") }
    }
    @ObservationIgnored private var inviteSeenActive: Int64?

    /// Loads your code and progress; also tells the app whether to have workouts timed for an invite.
    @discardableResult
    func loadInvite() async -> SocialAPI.Outcome<SocialAPI.InviteInfo> {
        let r = await SocialAPI.invite()
        if case .ok(let i) = r { await MainActor.run { applyInvite(i) } }
        return r
    }
    func claimInvite(_ code: String) async -> SocialAPI.Outcome<SocialAPI.InviteInfo> {
        let r = await SocialAPI.claimInvite(code)
        if case .ok(let i) = r { await MainActor.run { applyInvite(i) } }
        return r
    }
    private func resetInvite() {
        invite = nil
        invitePending = false
        inviteWorkout = nil
        UserDefaults.standard.removeObject(forKey: "pickToFollowShown")
    }
    private func applyInvite(_ i: SocialAPI.InviteInfo) {
        invite = i
        // The server says whether workouts still need timing: an invite in progress, or a founding-member spot.
        invitePending = i.timeWorkouts
        // An invite started while a workout was already open: time that one too.
        if invitePending, let id = active?.id { inviteWorkoutStarted(id) }
    }
    /// Called whenever the active workout may have changed.
    private func inviteWatch() {
        let id = active?.id
        guard id != inviteSeenActive else { return }
        inviteSeenActive = id
        if let id { inviteWorkoutStarted(id) }
    }
    /// A workout started while an invite is pending: the server notes the time (the phone's clock isn't trusted).
    private func inviteWorkoutStarted(_ workoutId: Int64) {
        guard invitePending, SessionKeychain.token != nil else { return }
        if inviteWorkout?.split(separator: ":").first.map(String.init) == String(workoutId) { return }
        Task {
            switch await SocialAPI.inviteStart() {
            case .ok(let token?): await MainActor.run { self.inviteWorkout = "\(workoutId):\(token)" }
            case .ok(nil): await MainActor.run { self.invitePending = false }
            case .failed: break
            }
        }
    }
    private func inviteWorkoutFinished(_ workoutId: Int64, sets: Int) {
        guard let saved = inviteWorkout else { return }
        let parts = saved.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0] == String(workoutId) else { return }
        inviteWorkout = nil
        let wasFounder = invite?.founder?.number
        Task {
            if case .ok(let f) = await SocialAPI.inviteFinish(token: parts[1], sets: sets), f.counted {
                if let n = f.founder, wasFounder == nil { await MainActor.run { self.founderCelebration = n } }
                _ = await loadInvite()
            }
        }
    }

    func refreshServerPro() {
        guard let t = SessionKeychain.token else { return }
        Task {
            for p in await purchases.proofs() { _ = await IroncueAPI.linkApplePurchase(t, transaction: p) }
            switch await IroncueAPI.proStatus(t) {
            case .ok(let s):
                let until = s.pro ? Double(s.expiresAt ?? 0) / 1000 : 0
                UserDefaults.standard.set(until, forKey: "serverProUntil")
                UserDefaults.standard.set(s.gift, forKey: "serverProGift")
                await MainActor.run { serverGift = s.gift; serverPro = until > Date().timeIntervalSince1970 }
            case .rejected(401):
                UserDefaults.standard.removeObject(forKey: "serverProUntil")
                await MainActor.run { serverPro = false }
            default: break
            }
        }
    }
    private(set) var blockStatus: BlockStatus?
    /// Finished programs' pieces, oldest first.
    private(set) var shelf: [ShelfPiece] = []
    /// The piece on Home right now: which one, and how far (0 to 12).
    var forge: (piece: IronPiece, stage: Int) {
        let v = programView
        let part = v.map { Forge.part(completed: $0.active.completed, daysPerWeek: $0.progress.daysPerWeek, weeks: $0.progress.weeks) }
            ?? Forge.part(completed: history.count, daysPerWeek: profile?.daysPerWeek ?? 3, weeks: nil)
        return (IronPiece.of(program: v?.program.id, goal: profile?.goal), Forge.stage(part))
    }
    /// The last workout's plate.
    var lastGrooves: [Int]? {
        history.max { $0.workout.startedAt < $1.workout.startedAt }.map { h in
            IronPlate.grooves(h.workout.blocks.compactMap { b in (b.sets.first.flatMap { exercise($0.exerciseId)?.muscle }).map { ($0, b.sets.filter(\.completed).count) } })
        }
    }
    private(set) var goals: [GoalView] = []
    private(set) var streak: Streak?
    private(set) var recap: MonthlyRecap?
    var celebration: Celebration?

    /// Rating prompt: after a personal record or the 5th workout (the App Store decides whether it shows).
    var askReview = false
    private func maybeAskReview(records: Int, workoutsDone: Int) {
        guard records > 0 || workoutsDone == 5 else { return }
        let d = UserDefaults.standard
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let asks = d.integer(forKey: "reviewAsks")
        guard ReviewRules.shouldAsk(asks: asks, lastAt: Int64(d.double(forKey: "reviewAskedAt")), now: now) else { return }
        d.set(asks + 1, forKey: "reviewAsks")
        d.set(Double(now), forKey: "reviewAskedAt")
        askReview = true
    }
    /// The post-workout story: a few plain sentences about what you did.
    private(set) var celebrationStory: [String] = []
    /// First names of the people you trained with live (for the "Trained together" card).
    private(set) var celebrationTogether: [String] = []
    /// The finished workout, ready to post to the public feed.
    private(set) var postSummary: [String: Any]?
    /// XP and level: every workout counts.
    var xpLevel: Xp.Level { Xp.level(Xp.fromHistory(completedSets)) }
    private(set) var chat: [ChatLine] = []
    private(set) var chatSuggestions: [String] = CoachQA.starters

    private(set) var restEndsAt: Date?
    private(set) var restTotal: TimeInterval = 90

    var exercises: [ExerciseInfo] { store.exercises }

    /// Automatic backup to your Ironcue account (while signed in).
    let backup = BackupManager()

    // MARK: backup and terms on the account

    func backupSnapshot() -> Backup { store.backupSnapshot(forUpload: true) }

    /// Brings in a backup (another phone, or this one before a reinstall). Returns how many workouts were added.
    func mergeBackup(_ b: Backup) -> Int {
        let n = store.mergeBackup(b)
        refresh()
        return n
    }

    /// Show "Back up your workouts?": signed in, not asked yet, terms accepted, no workout open.
    var askBackup: Bool {
        account != nil && backup.needsChoice && active == nil && (stage == .healthCheck || stage == .details || stage == .main)
    }
    /// Signed in, backup on, and the first look for a backup hasn't finished: hold the setup questions briefly.
    var lookingForBackup: Bool { account != nil && SessionKeychain.token != nil && backup.enabled && !backup.checked }

    /// Saves the terms acceptance on the account (once per version), so a reinstall doesn't ask again.
    func syncTerms() {
        guard account != nil, let t = SessionKeychain.token, legal.termsAccepted,
              UserDefaults.standard.string(forKey: "termsSyncedVersion") != LegalText.version else { return }
        Task {
            if case .ok = await IroncueAPI.acceptTerms(t, version: LegalText.version) {
                UserDefaults.standard.set(LegalText.version, forKey: "termsSyncedVersion")
            }
        }
    }
    var useLbs: Bool { profile?.useLbs == true }

    init(store: RepWiseStore = RepWiseStore(fileURL: RepWiseStore.defaultURL())) {
        self.store = store
        backup.model = self
        purchases.onChange = { [weak self] in self?.refreshServerPro() }
        // First frame fast: the light state now, history, stats and today's plan right after.
        refresh(light: true)
        Task { @MainActor in
            await Task.yield()
            self.refresh()
        }
        syncTerms()
        // Done / +30 s / Skip from the lock screen.
        NotificationCenter.default.addObserver(forName: WorkoutActivityAction.notification, object: nil, queue: .main) { [weak self] n in
            let raw = n.object as? String ?? ""
            Task { @MainActor in self?.onLockScreenAction(WorkoutActivityAction(rawValue: raw)) }
        }
    }

    func exercise(_ id: Int64) -> ExerciseInfo? { store.exercise(id) }

    // MARK: Lock-screen workout (Live Activity)

    /// The next set to do in the workout in progress.
    private var currentSet: WorkoutSet? {
        active?.sets.filter { !$0.completed }.sorted { ($0.order, $0.index) < ($1.order, $1.index) }.first
    }

    private func updateLiveActivity() {
        // Nothing on the lock screen while you're still planning.
        guard let w = active, clockStarted else { LiveWorkout.end(); return }
        let rest = restEndsAt.flatMap { $0 > Date() ? $0 : nil }
        var state = WorkoutActivityAttributes.ContentState(exercise: tr("All sets done"), detail: tr("Finish the workout in the app."),
                                                           restEndsAt: rest, canLog: false)
        if let s = currentSet {
            let total = w.sets.filter { $0.order == s.order }.count
            let load = s.weightKg > 0 ? "\(Units.w(s.weightKg)) × \(s.reps)" : tr("{0} reps", s.reps)
            state = .init(exercise: exercise(s.exerciseId)?.name ?? tr("Exercise"),
                          detail: tr("Set {0} of {1} · {2}", s.index + 1, total, load), restEndsAt: rest, canLog: true)
        }
        state.done = w.sets.filter(\.completed).count; state.total = w.sets.count
        LiveWorkout.update(title: w.title, state: state)
    }

    private func onLockScreenAction(_ a: WorkoutActivityAction?) {
        switch a {
        case .done: if let s = currentSet { logSet(s) }
        case .add30: extendRest(30)
        case .skip: skipRest()
        case nil: break
        }
        updateLiveActivity()
    }

    private func refresh(light: Bool = false) {
        let d = store.data
        hasSampleWorkouts = store.hasSampleWorkouts
        routines = store.routines
        completedSets = store.completedSets
        updateFirstWeek()
        bodyLog = store.bodyLog
        profile = d.profile
        account = d.account
        legal = d.legal
        Units.lbs = d.profile?.useLbs == true
        stage = store.stage()
        active = store.activeWorkout
        deleted = active == nil ? store.deletedWorkout() : nil
        inviteWatch()
        friendsWatch()
        testPro = d.pro
        updateLiveActivity()
        if light { return }
        history = store.historyItems()
        recordHistory = RecordHistory.compute(completedSets, names: Dictionary(store.exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }), timed: store.timedIds)
        stats = store.stats()
        testPro = d.pro
        blockStatus = store.blockStatus
        goals = store.goalViews()
        shelf = store.data.shelf
        streak = store.streak()
        recap = store.monthlyRecap()
        replan()
        backup.changed()
    }

    /// Only the workout you're in changed. Everything else (history, records, stats, the next plan) comes from finished
    /// workouts, so working it all out again for each set only made the screen wait.
    private func refreshWorkout() {
        active = store.activeWorkout
        deleted = active == nil ? store.deletedWorkout() : nil
        inviteWatch()
        friendsWatch()
        updateLiveActivity()
        backup.changed()
    }

    /// A workout just opened: show it now, work out the rest once the page is there.
    private func refreshOpened() {
        refreshWorkout()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            self?.refresh()
        }
    }

    private func replan() {
        var options = choices.options
        options.programDay = store.programDayToday(pro: pro, crewUnlocked: crewUnlocked)
        if let today = syncedToday() {
            options.forcedDay = today.day
            options.syncedWith = partnerSync?.name
        }
        plan = store.generatePlan(options)
        if let p = plan, !choices.feelingOff, choices.swaps.isEmpty {
            let pv = PlanPreview(title: p.title, minutes: p.estimatedMinutes, exercises: p.items.map(\.exercise.name))
            if pv != lastSavedPreview { pv.save(); lastSavedPreview = pv }
        }
    }
    @ObservationIgnored private var lastSavedPreview: PlanPreview?

    // MARK: synced program & fair fight (partner mode)

    /// The pair's synced program and the partner's name (set by PartnerModel).
    private(set) var partnerSync: (sync: IroncueAPI.CrewSync, name: String)?

    func setPartnerSync(_ sync: IroncueAPI.CrewSync?, name: String?) {
        partnerSync = sync.map { ($0, name ?? "") }
        replan()
        if sync != nil || name != nil { refreshFairScore() }
    }

    static func parseDay(_ s: String) -> Date? {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        f.timeZone = .current
        return f.date(from: s)
    }

    func syncedToday(_ date: Date = Date()) -> SyncedDay? {
        guard let p = partnerSync, let split = SyncSplit(rawValue: p.sync.split), let anchor = Self.parseDay(p.sync.anchor) else { return nil }
        return SyncedSchedule.dayFor(split, days: Set(p.sync.days), anchor: anchor, date: date)
    }

    /// Your fair-fight score this month, from your full history.
    private(set) var myFairScore: FairScore?

    func refreshFairScore() {
        let history = store.history
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let now = Date()
        func bounds(_ monthOffset: Int) -> (String, Int64, Int64) {
            let start = cal.date(byAdding: .month, value: monthOffset, to: cal.dateInterval(of: .month, for: now)!.start)!
            let end = cal.date(byAdding: .month, value: 1, to: start)!
            let c = cal.dateComponents([.year, .month], from: start)
            return (String(format: "%04d-%02d", c.year!, c.month!), Int64(start.timeIntervalSince1970 * 1000), Int64(end.timeIntervalSince1970 * 1000))
        }
        let (period, s, e) = bounds(0)
        let mine = FairFight.score(history, periodStart: s, periodEnd: e)
        myFairScore = mine
        guard let partner else { return }
        var send = [(period, mine)]
        if cal.component(.day, from: now) <= 7 {
            let (p2, s2, e2) = bounds(-1)
            send.append((p2, FairFight.score(history, periodStart: s2, periodEnd: e2)))
        }
        Task { @MainActor in for (p, sc) in send { partner.postScore(period: p, pct: sc.pct, lifts: sc.lifts, sessions: sc.sessions) } }
    }

    // MARK: onboarding & account

    func signedIn(_ a: Account) { store.signedIn(a); refresh() }

    /// Partner mode and the server session (set by the app at launch).
    var partner: PartnerModel?
    var friends: FriendsModel?

    /// Sign in with Apple: saves the account on this iPhone and links it to an Ironcue account on the server.
    /// Why the last Sign in with Apple didn't reach the Ironcue server (shown in Account), or nil.
    var serverSignInProblem: String?

    func signedInWithApple(_ a: Account, identityToken: String?) {
        signedIn(a)
        guard let partner else { return }
        guard let identityToken else {
            serverSignInProblem = tr("Apple didn't send a sign-in token. Sign out and try again.")
            return
        }
        let name = a.name
        Task {
            switch await IroncueAPI.signInWithApple(idToken: identityToken, name: name, device: await PartnerModel.deviceName) {
            case .ok(let s):
                self.serverSignInProblem = nil
                await self.linked(s, partner)
            case .rejected(let code):
                self.serverSignInProblem = tr("The Ironcue server didn't accept the sign-in (code {0}). Sign out and try again.", String(code))
            case .offline:
                self.serverSignInProblem = tr("Couldn't reach the Ironcue server. Check your connection, then sign out and in again.")
            }
        }
    }

    /// The server confirmed the sign-in (Apple or Google): keep the session and bring everything in.
    private func linked(_ s: IroncueAPI.Session, _ partner: PartnerModel) async {
        await partner.didSignIn(token: s.token, userId: s.userId)
        Push.register()
        await self.friends?.refresh()
        if s.termsVersion == LegalText.version {
            // Accepted on this account before (another phone or an earlier install): don't ask again.
            UserDefaults.standard.set(LegalText.version, forKey: "termsSyncedVersion")
            if !self.legal.termsAccepted { self.acceptTerms() }
        } else {
            UserDefaults.standard.removeObject(forKey: "termsSyncedVersion")
            if s.termsVersion != nil { self.store.markAcceptedBefore(); self.refresh() }
            self.syncTerms()
        }
        self.backup.reset()
        self.backup.syncSoon()   // restores a previous backup on a new or reinstalled phone
        self.refreshServerPro()
    }

    /// Google's window is open, or the server is confirming the sign-in.
    private(set) var signingIn = false
    /// Why the last Google sign-in didn't work (shown on the sign-in screen), or nil.
    private(set) var signInError: String?

    /// Sign in with Google. Nothing is saved on the phone until the Ironcue server has accepted it.
    func signInWithGoogle() {
        guard !signingIn, let partner else { return }
        signingIn = true; signInError = nil
        Task { @MainActor in
            defer { signingIn = false }
            let token: String
            switch await GoogleWeb.signIn() {
            case .token(let t): token = t
            case .cancelled: return
            case .failed: signInError = tr("Google's sign-in didn't work. Please try again."); return
            case .offline: signInError = tr("No connection. Check your internet and try again."); return
            }
            switch await IroncueAPI.signInWithGoogle(idToken: token, device: await PartnerModel.deviceName) {
            case .ok(let s):
                serverSignInProblem = nil
                signedIn(Account(userId: s.userId, name: s.name, email: nil, provider: "google"))
                await linked(s, partner)
            case .rejected(let code): signInError = tr("Google's sign-in didn't work. Please try again.") + " (" + tr("error {0}", String(code)) + ")"
            case .offline: signInError = tr("No connection. Check your internet and try again.")
            }
        }
    }

    /// Remembers the name, photo and kind of sign-in for next time (not the session).
    private func rememberLogin() {
        guard let a = account else { return }
        let name = socialProfile?.displayName ?? profile?.displayName ?? a.name ?? ""
        SavedLogin(name: name, provider: a.provider).save(picture: Photos.shared.of(socialProfile?.username))
    }

    /// Account → Delete account and all data. Deletes the server account first; returns a message if that failed.
    func deleteAccountAndData() async -> String? {
        if let t = SessionKeychain.token {
            // Apple confirms it's you and gives a one-time code; the server uses it to end the Apple sign-in for Ironcue.
            // Only for an Apple account: with Google there is nothing at Apple to end.
            let confirm = account?.provider == "google" ? .unavailable : await AppleConfirm.ask()
            if confirm == .cancelled { return tr("Nothing was deleted.") }
            var code: String?
            if case .code(let c) = confirm { code = c }
            switch await IroncueAPI.deleteAccount(t, appleCode: code) {
            case .ok, .rejected(401): break
            case .rejected: return tr("Couldn't delete your Ironcue account. Please try again.")
            case .offline: return tr("Connect to the internet to delete your Ironcue account, then try again. Nothing was deleted.")
            }
        }
        await Push.unregister(sessionToken: nil)
        await MainActor.run { friends?.reset() }
        await partner?.reset()
        UserDefaults.standard.removeObject(forKey: "serverProUntil")
        UserDefaults.standard.removeObject(forKey: "termsSyncedVersion")
        SavedLogin.forget()
        await MainActor.run { backup.reset(forget: true); serverPro = false; deleteAllData() }
        return nil
    }

    private func canonicalName(_ exerciseId: Int64) -> String? { exercise(exerciseId).map { I18n.english($0.name) } }

    /// Starts today's workout if none is running, then opens a live session for both of you.
    func startTrainTogether(then: @escaping () -> Void) {
        if active == nil {
            if let p = plan, !p.items.isEmpty { startPlannedWorkout() } else { startEmptyWorkout() }
        }
        let items = (active?.blocks ?? []).compactMap { b in canonicalName(b.sets[0].exerciseId).map { IroncueAPI.PlanItem(exercise: $0, sets: b.sets.count) } }
        let title = active?.title ?? tr("Train together")
        guard let partner else { return }
        Task { @MainActor in partner.startLive(title: title, plan: items, then: then) }
    }

    /// What you train when you start training together (when no workout is open yet).
    enum StartChoice: Equatable { case plan, routine(Int64), empty }

    /// Train together: start your workout (if none is open) and invite friends or crew to it. They join without
    /// asking. Works even when you're hidden from everyone else (only the people you invite can see it).
    func inviteToTrain(_ userIds: [String], start: StartChoice?, then: @escaping () -> Void) {
        if active == nil {
            switch start ?? .plan {
            case .plan: if let p = plan, !p.items.isEmpty { startPlannedWorkout() } else { startEmptyWorkout() }
            case .routine(let id): if let r = routines.first(where: { $0.id == id }) { startRoutine(r) } else { startEmptyWorkout() }
            case .empty: startEmptyWorkout()
            }
        }
        let items = (active?.blocks ?? []).compactMap { b in canonicalName(b.sets[0].exerciseId).map { IroncueAPI.PlanItem(exercise: $0, sets: b.sets.count) } }
        let title = active?.title ?? tr("Train together")
        then()
        guard let friends, !userIds.isEmpty else { return }
        Task { @MainActor in await friends.invite(userIds, title: title, plan: items) }
    }

    /// Joins your crew's live session. By default you do your own workout (your own program) and see each
    /// other's sets live. `theirs` = "Join their workout": their exercises with your own weights, as an extra
    /// session (your program waits).
    func joinTrainTogether(_ s: IroncueAPI.LiveSession, theirs: Bool, then: @escaping () -> Void) {
        joinTrainTogether(s, choice: theirs ? .theirs(fromStart: true) : (active == nil ? .plan : .keep), then: then)
    }

    /// Joins your crew's live session with the workout you picked (see `JoinChoice`).
    func joinTrainTogether(_ s: IroncueAPI.LiveSession, choice: JoinChoice, then: @escaping () -> Void) {
        guard let partner else { return }
        Task { @MainActor in
            partner.join(s)
            await setUpJoined(s, choice: choice, countAsProgram: false, friend: false)
            then()
        }
    }
    func skipSignIn() { store.skipSignIn(); refresh() }
    func signOut() {
        rememberLogin()
        guard let partner else { store.signOut(); refresh(); return }
        Task {
            await backup.sync()   // last backup before signing out
            backup.reset()
            UserDefaults.standard.removeObject(forKey: "termsSyncedVersion")
            store.signOut()
            refresh()
            await Push.unregister(sessionToken: SessionKeychain.token)
            self.friends?.reset()
            Photos.shared.clear()
            MyPage.clear(); self.socialProfile = nil; self.blockedUsers = []
            if let t = SessionKeychain.token { _ = await IroncueAPI.signOut(t) }
            await partner.reset()
        }
        UserDefaults.standard.removeObject(forKey: "serverProUntil")
        serverPro = false
        resetInvite()
    }
    func acceptTerms() { store.acceptTerms(); refresh(); syncTerms() }
    func completeHealthCheck(clearanceAdvised: Bool) { store.completeHealthCheck(clearanceAdvised: clearanceAdvised); refresh() }
    func retakeHealthCheck() { store.resetHealthCheck(); refresh() }

    func deleteAllData() {
        MyPage.clear(); socialProfile = nil
        resetInvite()
        cancelRestNotification()
        Notifier.clear()
        PlatePrefs.clear()
        WidgetBridge.clear()
        HealthSync.enabled = false
        restEndsAt = nil
        choices = SessionChoices()
        chat = []
        store.deleteAllData()
        refresh()
    }

    // MARK: profile & session options

    func saveProfile(_ p: Profile) { store.saveProfile(p); refresh(); pushName(p.displayName) }

    /// The name changed in the training profile: change it on your public profile too.
    private func pushName(_ name: String?) {
        let n = String((name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !n.isEmpty, var sp = socialProfile, sp.displayName != n else { return }
        sp.displayName = n
        Task { if case .ok(let saved) = await SocialAPI.setProfile(sp) { socialProfile = saved } }
    }

    /// The three setup answers, held until the backup check is done (a restored profile wins).
    var quickAnswers: QuickAnswers?

    /// Profile from the three answers. Name from the account; pounds where the phone's region uses them. Rest stays empty until asked.
    func saveQuickProfile(_ a: QuickAnswers) {
        let name = (account?.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).filter { !$0.isNewline }
        let lbs = Locale.current.measurementSystem == .us
        saveProfile(Profile(goal: a.goal, experience: a.experience, daysPerWeek: min(max(a.daysPerWeek, 2), 6), equipment: a.equipment,
                            useLbs: lbs, displayName: name.isEmpty ? nil : String(name.prefix(40)), createdAt: Int64(Date().timeIntervalSince1970 * 1000)))
        quickAnswers = nil
    }
    func toggleUnits() { store.toggleUnits(); refresh() }
    /// After the in-app language changes: rebuild today's plan and clear the coach chat in the new language.
    func languageChanged() { chat = []; chatSuggestions = CoachQA.starters; refresh() }
    func setSessionMinutes(_ m: Int?) { store.setSessionMinutes(m); refresh() }

    func giveFeedback(_ exerciseId: Int64, _ kind: FeedbackKind) {
        store.addFeedback(exerciseId, kind)
        let delta = kind == .tooHeavy ? -1 : 1
        choices.loadAdjust[exerciseId] = min(4, max(-4, (choices.loadAdjust[exerciseId] ?? 0) + delta))
    }

    // MARK: swaps

    private func preview(_ from: ExerciseInfo, _ to: ExerciseInfo, _ weight: Double?) -> String {
        let converted = SessionPlanner.convertLoad(from, to, weight)
        let load: String
        if to.timed { load = tr("timed") }
        else if converted == nil { load = tr("you pick the weight") }
        else if converted == 0 { load = tr("bodyweight") }
        else if to.equipType == .dumbbell { load = tr("≈ {0} per dumbbell", Units.w(converted!)) }
        else { load = "≈ \(Units.w(converted!))" }
        return "\(to.gear.label) · \(to.pattern == from.pattern ? tr("same movement") : tr("same muscle")) · \(load)"
    }

    func swapOptions(forPlanned item: PlannedExercise) -> [SwapChoice] {
        let inPlan = Set(plan?.items.map(\.exercise.id) ?? [])
        let options = SessionPlanner.swapOptions(item.exercise, exercises, profile?.equipment ?? .fullGym, inPlan)
        return bestFirst(item.exercise, options) { preview(item.exercise, $0, item.sets.first?.weightKg) }
    }

    /// The 3 best alternatives (marked), then everything else in the usual order.
    private func bestFirst(_ from: ExerciseInfo, _ options: [ExerciseInfo], _ text: (ExerciseInfo) -> String) -> [SwapChoice] {
        var workouts: [Int64: Set<Int64>] = [:]
        for s in completedSets { workouts[s.exerciseId, default: []].insert(s.workoutId) }
        let best = SessionPlanner.bestSwaps(from, options, timesDone: workouts.mapValues(\.count))
        let ids = Set(best.map(\.id))
        return best.map { SwapChoice(exercise: $0, preview: text($0), best: true) }
            + options.filter { !ids.contains($0.id) }.map { SwapChoice(exercise: $0, preview: text($0)) }
    }

    func swapPlanned(_ currentId: Int64, to newId: Int64) {
        var c = choices
        let original = c.swaps.first { $0.value == currentId }?.key ?? currentId
        if newId == original { c.swaps[original] = nil } else { c.swaps[original] = newId }
        c.loadAdjust[currentId] = nil
        choices = c
    }

    func swapOptions(inWorkout exerciseId: Int64, refWeight: Double?) -> [SwapChoice] {
        guard let from = exercise(exerciseId) else { return [] }
        let inWorkout = Set(active?.sets.map(\.exerciseId) ?? [])
        let options = SessionPlanner.swapOptions(from, exercises, profile?.equipment ?? .fullGym, inWorkout)
        return bestFirst(from, options) { preview(from, $0, refWeight) }
    }

    func swapInWorkout(order: Int, to newId: Int64) { store.swapInWorkout(order: order, newExerciseId: newId); refresh() }

    // MARK: too heavy today

    func tooHeavyToday(order: Int) -> RepWiseStore.TooHeavyResult? {
        let r = store.tooHeavyToday(order: order)
        refresh()
        return r
    }

    func undoTooHeavy(_ r: RepWiseStore.TooHeavyResult) { store.undoTooHeavy(r); refresh() }

    // MARK: your own exercises that are now ours

    var joinOffers: [JoinOffer] { store.joinOffers }
    var joined: [JoinedExercise] { store.data.joined }
    func joinExercises(_ ids: Set<Int64>) { store.join(ids); refresh() }
    func undoJoin() { store.undoJoin(); refresh() }

    // MARK: workout logging

    func startPlannedWorkout() {
        guard let p = plan, active == nil, !p.items.isEmpty else { return }
        store.startFromPlan(p)
        refreshOpened()
    }

    /// Before the app goes away: everything you logged is on the phone.
    func flush() { store.flush() }

    func startEmptyWorkout() { store.startEmpty(); refreshOpened() }
    func addExercise(_ id: Int64) { store.addExercise(id); refresh() }
    /// Several at once, in the order you picked them.
    func addExercises(_ ids: [Int64]) {
        var seen = Set<Int64>()
        for id in ids where seen.insert(id).inserted { store.addExercise(id) }
        refresh()
    }
    /// "Coach's next" on the exercise page.
    func coachNext(_ id: Int64) -> PlannedExercise? { store.nextFor(id) }
    /// Your recent numbers per exercise, for the exercise picker cards.
    func exerciseTrends() -> [Int64: ExerciseTrend] { ExerciseTrends.compute(completedSets) }
    func addSet(order: Int) { store.addSet(order: order); refreshWorkout() }
    func removeLastSet(order: Int) { store.removeLastSet(order: order); refreshWorkout() }
    func removeExercise(order: Int) {
        // Training live: a removed exercise you hadn't started counts as skipped for friends doing your workout.
        if let partner, partner.live != nil, let b = active?.blocks.first(where: { $0.order == order }),
           !b.sets.contains(where: \.completed), let name = canonicalName(b.sets[0].exerciseId) { partner.sendSkip(name) }
        store.removeExercise(order: order); refresh()
    }
    func updateSet(_ s: WorkoutSet) { store.saveBehind { store.updateSet(s) }; refreshWorkout() }

    /// Logs a set (completes it) and starts the rest timer.
    /// (exercise position, message) after the coach changed the rest of an exercise mid-workout.
    private(set) var adjustNote: (order: Int, text: String)?

    /// First time doing this exercise (nothing logged in an earlier workout): its first set finds your weight.
    func isFindingWeight(_ exerciseId: Int64) -> Bool {
        let current = active?.id
        return !completedSets.contains { $0.exerciseId == exerciseId && $0.workoutId != current }
    }

    /// Your history with one exercise, for the exercise page.
    func exerciseStats(_ exerciseId: Int64) -> ExerciseStats { ExerciseDetail.compute(completedSets, exerciseId: exerciseId) }

    /// After a set: set the remaining sets of that exercise from how it went (only sets you haven't changed).
    private func adjustRemaining(after logged: WorkoutSet) {
        guard let w = active, let tReps = logged.targetReps, let planned = logged.targetWeightKg, logged.weightKg > 0,
              let ex = exercise(logged.exerciseId) else { return }
        let same = w.sets.filter { $0.order == logged.order && $0.id != logged.id }
        let finding = !same.contains { $0.completed } && isFindingWeight(logged.exerciseId)
        guard let next = InSession.nextWeight(loggedKg: logged.weightKg, loggedReps: logged.reps, loggedRir: logged.rir,
                                              targetReps: tReps, targetRir: logged.targetRir ?? 2, plannedKg: planned,
                                              step: ProgressionEngine.stepOf(ex), finding: finding) else { return }
        let todo = same.filter { !$0.completed && $0.targetWeightKg != nil && $0.weightKg == $0.targetWeightKg }
        guard !todo.isEmpty else { return }
        for var t in todo {
            t.weightKg = next
            t.targetWeightKg = next
            store.updateSet(t)
        }
        let text: String
        switch InSession.why(nextKg: next, loggedKg: logged.weightKg, finding: finding) {
        case .found: text = tr("Found your weight: next sets at {0}.", Units.w(next))
        case .lower: text = tr("That looked hard, so I lowered your next sets to {0}.", Units.w(next))
        case .sameAsYours: text = tr("Nice set. Your next sets are {0} too.", Units.w(next))
        case .higher: text = tr("That looked easy, so I raised your next sets to {0}.", Units.w(next))
        }
        adjustNote = (logged.order, text)
    }

    /// "How many more?" answered after the set was logged: kept with it, and the next sets are worked out again.
    /// The set the workout screen asks "How many more?" about. Kept here so it is still asked after you leave the screen.
    var askFor: Int64?

    func rateSet(_ id: Int64, _ rir: Int) {
        guard let w = active, let s = w.sets.first(where: { $0.id == id && $0.completed }) else { return }
        store.saveBehind { rate(s, rir, w) }
        refreshWorkout()
    }

    private func rate(_ s: WorkoutSet, _ rir: Int, _ w: Workout) {
        var rated = s
        rated.rir = min(3, max(0, rir))
        store.updateSet(rated)
        if let planned = s.targetWeightKg, let tReps = s.targetReps, s.weightKg > 0, let ex = exercise(s.exerciseId) {
            let same = w.sets.filter { $0.order == s.order && $0.id != s.id }
            let finding = !same.contains { $0.completed } && isFindingWeight(s.exerciseId)
            func next(_ r: Int?) -> Double? {
                InSession.nextWeight(loggedKg: s.weightKg, loggedReps: s.reps, loggedRir: r, targetReps: tReps, targetRir: s.targetRir ?? 2,
                                     plannedKg: planned, step: ProgressionEngine.stepOf(ex), finding: finding)
            }
            if let before = next(s.rir), next(rated.rir) == nil {
                // It went as planned after all: back to the coach's weight.
                for var t in same where !t.completed && t.weightKg == before && t.targetWeightKg == before { t.weightKg = planned; t.targetWeightKg = planned; store.updateSet(t) }
                adjustNote = nil
            } else { adjustRemaining(after: rated) }
        }
    }

    /// The clock started for the active workout (a set logged or Start tapped). Until then nothing goes live.
    var clockTapped = false
    var clockStarted: Bool { WorkoutClock.started(anyLogged: active?.sets.contains { $0.completed } == true, startTapped: clockTapped) }

    /// Start the clock now (the Start button), or at the first logged set (minus about a minute).
    func startClock(logged: Bool = false) {
        guard let w = active else { return }
        if clockStarted && !logged { return }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        store.startClock(at: logged ? WorkoutClock.startFor(firstSetAt: now, createdAt: w.startedAt) : now)
        clockTapped = true
        refreshWorkout()
        goLive()
    }

    /// Leaving a workout with nothing logged: keep its exercises as a routine instead.
    func saveActiveAsRoutine(_ name: String) -> String? {
        guard let w = active, !w.sets.isEmpty else { return tr("Add an exercise first.") }
        let items = w.blocks.map { b in
            RoutineItem(exerciseId: b.sets[0].exerciseId, sets: min(max(b.sets.count, 1), 10), reps: min(max(b.sets[0].targetReps ?? b.sets[0].reps, 1), 50))
        }
        let n = name.trimmingCharacters(in: .whitespaces)
        return saveRoutine(Routine(id: 0, name: String((n.isEmpty ? tr("My routine") : n).prefix(40)), items: Array(items.prefix(Routine.maxItems))))
    }

    /// The heaviest set last time on this exercise (weight kg, reps), for the typo check.
    func lastSet(of exerciseId: Int64) -> (Double, Int)? {
        let rows = completedSets.filter { $0.exerciseId == exerciseId }
        guard let last = rows.map(\.startedAt).max() else { return nil }
        return rows.filter { $0.startedAt == last }.max { $0.weightKg < $1.weightKg }.map { ($0.weightKg, $0.reps) }
    }
    func bestKg(of exerciseId: Int64) -> Double? { completedSets.filter { $0.exerciseId == exerciseId }.map(\.weightKg).max() }

    /// Bumped when a set beats your best on that exercise (before this workout): the record burst plays.
    private(set) var recordBurst = 0
    private(set) var recordName = ""
    /// The old and the new best (kg) and the reps, for "break the old number".
    struct Broke { var from = 0.0, to = 0.0, reps = 0 }
    private(set) var broke = Broke()

    func logSet(_ s: WorkoutSet) {
        let firstSet = active?.sets.contains { $0.completed } == false && !clockTapped
        var t = s
        t.completed = true
        let before = completedSets.filter { $0.exerciseId == s.exerciseId && $0.workoutId != active?.id }.map(\.weightKg).max()
        if let before, t.weightKg > before, t.reps > 0, AntiCheat.plausibleRecord(weightKg: t.weightKg, reps: t.reps, previousBestKg: before) {
            recordName = exercise(s.exerciseId)?.name ?? ""
            broke = Broke(from: before, to: t.weightKg, reps: t.reps)
            recordBurst += 1
        }
        store.saveBehind {
            store.updateSet(t)
            adjustRemaining(after: t)
            if firstSet { startClock(logged: true) }
        }
        let rest = TimeInterval(restAfter(t))
        restExercise = exercise(s.exerciseId).map { I18n.english($0.name) }
        if rest <= 0 {
            // Superset partner or a drop is next: go straight on.
            restEndsAt = nil
            cancelRestNotification()
        } else {
            restTotal = rest
            restEndsAt = Date().addingTimeInterval(rest)
            scheduleRestNotification()
        }
        refreshWorkout()
        if let partner, let name = canonicalName(s.exerciseId) {
            let set = s.index + 1, kg = t.weightKg, reps = t.reps
            Task { @MainActor in
                guard partner.live != nil else { return }
                partner.sendSet(exercise: name, set: set, weightKg: kg, reps: reps)
                partner.sendRest(seconds: Int(rest))
            }
        }
    }

    func undoSet(_ s: WorkoutSet) {
        var t = s
        t.completed = false
        updateSet(t)
        if let partner, let name = canonicalName(s.exerciseId) {
            let set = s.index + 1
            Task { @MainActor in if partner.live != nil { partner.sendUnset(exercise: name, set: set) } }
        }
    }

    func extendRest(_ seconds: TimeInterval) {
        let base = max(restEndsAt ?? Date(), Date())
        restEndsAt = base.addingTimeInterval(seconds)
        restTotal = max(restTotal + seconds, 15)
        // Remember your own rest time for this exercise.
        if let n = restExercise { Self.setRestOverride(n, Int(restTotal)) }
        scheduleRestNotification()
        updateLiveActivity()
    }

    /// The exercise whose rest is running (to remember a changed rest time).
    private var restExercise: String?

    static func restOverride(_ exercise: String) -> Int? {
        let d = UserDefaults.standard.dictionary(forKey: "restOverrides") as? [String: Int] ?? [:]
        return d[exercise].flatMap { $0 > 0 ? $0 : nil }
    }

    static func setRestOverride(_ exercise: String, _ seconds: Int?) {
        var d = UserDefaults.standard.dictionary(forKey: "restOverrides") as? [String: Int] ?? [:]
        d[String(exercise.prefix(80))] = seconds.map { min(max($0, 15), 600) }
        if d.count <= 300 { UserDefaults.standard.set(d, forKey: "restOverrides") }
    }

    /// Rest after logging `s`: by exercise and reps, your own time if you set one, none inside a superset round or before a drop.
    private func restAfter(_ s: WorkoutSet) -> Int {
        let ex = exercise(s.exerciseId)
        let name = ex.map { I18n.english($0.name) } ?? ""
        let base = RestRules.seconds(name: name, compound: ex?.isCompound == true, pattern: ex?.pattern, repsOnly: ex?.repsOnly == true,
                                     targetReps: s.targetReps ?? s.reps, override: Self.restOverride(name))
        let all = (active?.sets ?? []).map {
            RestRules.Slot(order: $0.order, index: $0.index, group: $0.supersetGroup, drop: $0.drop == true, completed: $0.completed || $0.id == s.id)
        }
        let done = RestRules.Slot(order: s.order, index: s.index, group: s.supersetGroup, drop: s.drop == true, completed: true)
        return RestRules.restAfter(done, all, base: base)
    }

    /// Show your top 3 lifts on your public profile (off by default).
    var showTopLifts: Bool = UserDefaults.standard.bool(forKey: "showTopLifts")

    func setShowTopLifts(_ on: Bool) {
        showTopLifts = on
        UserDefaults.standard.set(on, forKey: "showTopLifts")
        let lifts = RecordsWall.top3(bestLifts).map { SocialAPI.TopLift(name: I18n.english($0.name), kg: $0.weightKg, reps: $0.reps, at: $0.at) }
        Task { _ = await SocialAPI.setTopLifts(on && !lifts.isEmpty ? lifts : nil) }
    }

    func supersetWithNext(order: Int) { store.supersetWithNext(order: order); refresh() }
    func leaveSuperset(order: Int) { store.leaveSuperset(order: order); refresh() }
    func addDrop(after s: WorkoutSet) { store.addDrop(after: s, increment: exercise(s.exerciseId)?.incrementKg ?? 2.5); refresh() }

    /// Whether "Add drop" fits this exercise (isolation, cable or machine moves).
    func dropAllowed(_ exerciseId: Int64) -> Bool {
        guard let ex = exercise(exerciseId), ex.equipType != .bodyweight else { return false }
        return RestRules.dropAllowed(name: I18n.english(ex.name), compound: ex.isCompound, machineOrCable: ex.gear == .machine || ex.gear == .cable)
    }

    func skipRest() {
        restEndsAt = nil
        cancelRestNotification()
        updateLiveActivity()
    }

    /// True once every warm-up set of an exercise was ticked in the workout that's open.
    var warmedUp = false

    func repeatWorkout(_ id: Int64) { store.repeatWorkout(id); refreshOpened() }
    /// A post's muscles for the small body; from its exercises when it doesn't say.
    /// The plate for a post: sets per muscle, from the post itself or from its exercises (older posts).
    func postGrooves(_ p: SocialAPI.Post) -> [Int] {
        let g = IronPlate.grooves(keys: p.extras.muscles.map { ($0.key, $0.sets) })
        if g.contains(where: { $0 > 0 }) { return g }
        return IronPlate.grooves(p.workout.exercises.compactMap { e in muscle(named: e.name).map { ($0, e.sets) } })
    }
    /// The muscle an exercise (English name) trains.
    func muscle(named n: String) -> Muscle? { let l = n.lowercased(); return exercises.first { (canonicalName($0.id) ?? $0.name).lowercased() == l }?.muscle }
    /// The record a post can show as a broken number: the biggest weight jump of the workout.
    private func broken(_ sets: [LoggedSet], before: [LoggedSet]) -> [String: Any]? {
        var best: (id: Int64, from: Double, to: Double, reps: Int)?
        for (id, rows) in Dictionary(grouping: sets, by: \.exerciseId) {
            guard let top = rows.max(by: { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }), let old = before.filter({ $0.exerciseId == id }).map(\.weightKg).max(), old > 0, top.weightKg > old,
                  AntiCheat.plausibleRecord(weightKg: top.weightKg, reps: top.reps, previousBestKg: old) else { continue }
            if best.map({ (top.weightKg - old) / old > ($0.to - $0.from) / $0.from }) ?? true { best = (id, old, top.weightKg, top.reps) }
        }
        return best.map { ["name": canonicalName($0.id) ?? "", "from": $0.from, "to": $0.to, "reps": min(max($0.reps, 1), 100)] }
    }
    private static func piece(_ s: ShelfPiece) -> [String: Any]? {
        guard let p = ProgramCatalog.byId(s.program), let w = p.weeks else { return nil }
        return ["kind": s.piece.rawValue, "weeks": w, "workouts": s.workouts, "program": s.program]
    }

    func postHeat(_ p: SocialAPI.Post) -> [String: Double] {
        let m = heatOfMuscles(p.extras.muscles.map { ($0.key, $0.sets) })
        return m.isEmpty ? heatOfNames(p.workout.exercises.map(\.name)) : m
    }

    func noteCrewWeeks(_ weeks: Int) { store.badgeFacts = store.badgeFacts.atLeast(.crewGoal, weeks, now: nowMs) }

    /// Muscles a list of (English) exercise names works, for the small bodies on programs and days.
    func heatOfNames(_ names: [String]) -> [String: Double] {
        let want = Set(names.map { $0.lowercased() })
        return heatOf(exercises.filter { want.contains((canonicalName($0.id) ?? $0.name).lowercased()) })
    }

    func finishWorkout() {
        let summary = active.flatMap(partnerSummary)
        let finishing = active.map { ($0.id, $0.sets.filter(\.completed).count) }
        let started = active.map { Date(timeIntervalSince1970: Double($0.startedAt) / 1000) }
        // Who was in the live session with you (before leaving it below).
        var togetherWith: [String] = []
        if let partner, partner.live != nil {
            // Everyone who logged something in the session with you (crew or friends).
            var names: [String: String] = [:]
            for e in partner.events where e.userId != partner.myId && !e.name.isEmpty { names[e.userId] = e.name }
            let ids = Array(Set(names.keys).union(partner.online)).filter { $0 != partner.myId }.sorted()
            togetherWith = ids.compactMap { id in
                (partner.crew?.members.first { $0.id == id }?.name ?? names[id]).map { String($0.split(separator: " ").first ?? "") }
            }.filter { !$0.isEmpty }
        }
        celebrationTogether = togetherWith
        let finishingId = active?.id
        celebration = store.finishWorkout(warmedUp: warmedUp, trainedLive: !togetherWith.isEmpty)
        warmedUp = false
        // Strength goals are part of Pro.
        if !pro { celebration?.wins.removeAll { $0.kind == .strength } }
        if let c = celebration {
            celebrationStory = Self.story(c.facts, togetherWith: togetherWith)
            if var s = summary {
                s["records"] = Array(c.records.prefix(10).map(\.text))
                if let f = c.facts {
                    s["muscles"] = f.muscleSets.map { ["key": $0.0.rawValue.lowercased(), "sets": $0.1] as [String: Any] }
                    if let pct = f.changePct { s["changePct"] = pct }
                }
                if let id = finishingId, let full = postSummary(for: id) { s["broken"] = full["broken"] }
                if let done = c.finished, let p = Self.piece(done) { s["piece"] = p }
                postSummary = s
            } else { postSummary = nil }
            Task { await syncCommunity(force: true) }
        }
        if celebration != nil, let started { HealthSync.saveWorkout(start: started, end: Date()) }
        if celebration != nil { Telemetry.shared.workoutFinished() }
        if celebration != nil, let finishing { inviteWorkoutFinished(finishing.0, sets: finishing.1) }
        if let c = celebration { maybeAskReview(records: c.records.count, workoutsDone: store.finishedWorkouts.count) }
        restEndsAt = nil
        cancelRestNotification()
        choices = SessionChoices()
        refresh()
        refreshFairScore()
        if let partner, let summary {
            let sets = summary["sets"] as? Int ?? 0, volume = summary["volumeKg"] as? Double ?? 0
            Task { @MainActor in
                if partner.live != nil { partner.sendFinish(sets: sets, volumeKg: volume); partner.leaveAfterWorkout() }
                partner.postSummary(summary)
            }
        }
    }

    /// What your partner sees of a finished workout: title, time, sets, volume, best set per exercise, records.
    private func partnerSummary(_ w: Workout) -> [String: Any]? {
        let done = w.sets.filter(\.completed)
        guard !done.isEmpty else { return nil }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let volume = done.reduce(0.0) { $0 + $1.weightKg * Double($1.reps) }
        let exercises: [[String: Any]] = w.blocks.prefix(20).compactMap { b in
            let d = b.sets.filter(\.completed)
            guard let best = d.max(by: { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }) else { return nil }
            let reps = d.map { $0.targetReps ?? $0.reps }.sorted()[d.count / 2]
            return ["name": canonicalName(b.sets[0].exerciseId) ?? "", "sets": d.count, "reps": min(max(reps, 1), 100),
                    "best": store.timedIds.contains(best.exerciseId) ? "\(best.reps) s"
                        : best.weightKg > 0 ? PostUnits.bestText(kg: best.weightKg, reps: best.reps, lbs: Units.lbs) : "\(best.reps) reps"]
        }
        return ["startedAt": w.startedAt, "finishedAt": now, "title": w.title, "minutes": Int((now - w.startedAt) / 60_000),
                "sets": done.count, "volumeKg": volume, "exercises": exercises, "records": [String](), "unit": PostUnits.mine]
    }

    func discardWorkout() {
        // A discarded workout also leaves the train-together session (and closes it if you were the last one in it).
        if let partner, partner.live != nil { Task { @MainActor in partner.leaveAfterWorkout() } }
        store.discardActiveWorkout()
        restEndsAt = nil
        cancelRestNotification()
        refresh()
    }

    /// Brings back the workout you deleted in the last 24 hours.
    func restoreWorkout() { if store.restoreDeleted() { refresh() } }

    /// Signs every other phone out of this account. How many, or nil when it didn't work.
    func signOutOthers() async -> Int? {
        guard let t = SessionKeychain.token, case .ok(let n) = await IroncueAPI.signOutOthers(t) else { return nil }
        Push.register()   // notifications stay on here
        return n
    }

    // MARK: training now with friends

    /// You're doing the workout of this session's host (you get told when they move on).
    @ObservationIgnored private var following: String?
    @ObservationIgnored private var joiningFriend = false
    @ObservationIgnored private var seenActive: Int64?
    @ObservationIgnored private var lastExerciseSent: String?
    @ObservationIgnored private var seenEvents = 0
    @ObservationIgnored private var seenSession: String?
    /// "Priya moved on to Barbell Row." while doing a friend's workout, or "Priya finished."
    var livePrompt: String?

    /// `hostIndex`: the exercise they're on now, when known (0 otherwise).
    struct JoinCheck { let recovery: [Muscle]; let programDay: String?; var hostIndex: Int = 0 }

    func joinCheck(_ s: IroncueAPI.LiveSession) -> JoinCheck {
        var byName: [String: Muscle] = [:]
        for e in store.exercises { byName[I18n.english(e.name).lowercased()] = e.muscle }
        let today = Set(s.plan.compactMap { byName[$0.exercise.lowercased()] })
        let since = Int64(Date().timeIntervalSince1970 * 1000) - FriendTraining.recentMs
        let recent = Set(completedSets.filter { $0.startedAt >= since }.compactMap { exercise($0.exerciseId)?.muscle })
        let day = programView.flatMap { $0.progress.finished ? nil : $0.progress.day.title }
        var at = 0
        if let partner, partner.live?.id == s.id {
            let marks = partner.events.map { FriendTraining.Mark(type: $0.type, userId: $0.userId, exercise: $0.exercise, index: $0.index) }
            at = FriendTraining.hostIndex(plan: s.plan.map(\.exercise), marks: marks, hostId: s.hostId)
        }
        return JoinCheck(recovery: FriendTraining.recoveryOverlap(today: today, recent: recent), programDay: day, hostIndex: at)
    }

    /// Ask to join a friend's session; once they accept, the workout is set up and `then` runs.
    func askToJoinFriend(_ s: IroncueAPI.LiveSession, theirs: Bool, fromStart: Bool, countAsProgram: Bool, then: @escaping () -> Void) {
        askToJoinFriend(s, choice: theirs ? .theirs(fromStart: fromStart) : (active == nil ? .plan : .keep), countAsProgram: countAsProgram, then: then)
    }

    func askToJoinFriend(_ s: IroncueAPI.LiveSession, choice: JoinChoice, countAsProgram: Bool, then: @escaping () -> Void) {
        friends?.ask(s) { [weak self] accepted in
            Task { @MainActor in
                guard let self, let partner = self.partner else { return }
                self.joiningFriend = true
                defer { self.joiningFriend = false }
                partner.join(accepted, friend: true)
                await self.setUpJoined(accepted, choice: choice, countAsProgram: countAsProgram, friend: true)
                then()
            }
        }
    }

    /// Which workout you do when you join someone:
    /// - `theirs`: their exercises with your own weights (an extra session; your program waits). From where they are now,
    ///   or from the beginning. If you have a workout open with nothing logged, it's replaced.
    /// - `plan` / `routine` / `empty`: your own workout side by side (only when nothing is open).
    /// - `keep`: keep the workout you have open. `append`: keep it and add their exercises after yours.
    enum JoinChoice: Equatable { case theirs(fromStart: Bool), plan, routine(Int64), empty, keep, append }

    /// Sets your workout up for a session you just joined (the live channel is already open).
    private func setUpJoined(_ s: IroncueAPI.LiveSession, choice: JoinChoice, countAsProgram: Bool, friend: Bool) async {
        guard let partner else { return }
        let name = s.hostName.isEmpty ? (friend ? tr("Your friend") : tr("Your partner")) : s.hostName
        switch choice {
        case .keep:
            following = nil
        case .append:
            // Your logged sets stay; their exercises come next (ones you already have aren't added twice).
            var byName: [String: Int64] = [:]
            for e in store.exercises { byName[I18n.english(e.name).lowercased()] = byName[I18n.english(e.name).lowercased()] ?? e.id }
            let have = Set((active?.blocks ?? []).map { $0.sets[0].exerciseId })
            let ids = s.plan.compactMap { byName[$0.exercise.lowercased()] }.filter { !have.contains($0) }
            if active == nil { startEmptyWorkout() }
            addExercises(ids)
            following = s.id
        case .plan:
            if active == nil { if let p = plan, !p.items.isEmpty { startPlannedWorkout() } else { startEmptyWorkout() } }
            following = nil
        case .routine(let id):
            if active == nil { if let r = routines.first(where: { $0.id == id }) { startRoutine(r) } else { startEmptyWorkout() } }
            following = nil
        case .empty:
            if active == nil { startEmptyWorkout() }
            following = nil
        case .theirs(let fromStart):
            // A workout with nothing logged yet is replaced. Logged sets are never deleted.
            var open = active != nil
            if let a = active, !a.blocks.contains(where: { $0.sets.contains(where: \.completed) }) { store.discardActiveWorkout(); open = false }
            if open { following = s.id; break }   // sets already logged: keep them (the sheet offers "add after yours")
            if s.plan.isEmpty { startEmptyWorkout(); following = s.id; break }
            do {
                // Wait briefly for the session's events, to start where they are now.
                for _ in 0..<20 where !partner.liveConnected { try? await Task.sleep(for: .milliseconds(200)) }
                let marks = partner.events.map { FriendTraining.Mark(type: $0.type, userId: $0.userId, exercise: $0.exercise, index: $0.index) }
                let at = FriendTraining.hostIndex(plan: s.plan.map(\.exercise), marks: marks, hostId: s.hostId)
                let (order, missed) = FriendTraining.joinOrder(s.plan, hostIndex: at, fromStart: fromStart)
                var o = choices.options
                o.forcedDay = nil
                o.programDay = ProgramCatalog.joinPlan(partnerName: name, exercises: order.map { ($0.exercise, $0.sets) })
                if let p = store.generatePlan(o), !p.items.isEmpty { _ = store.startFromPlan(p); refresh() } else { startEmptyWorkout() }
                if countAsProgram, let id = active?.id { store.countAsProgramDay(id) }
                following = s.id
                if missed > 0 { livePrompt = tr("You start where {0} is. Warm up first; the {1} exercises you missed are at the end.", name, missed) }
            }
        }
        refresh()
        seenActive = active?.id
    }

    /// Host: accept or decline someone asking to join.
    /// `never`: "No, and don't ask me again".
    func answerFriend(_ userId: String, accept: Bool, never: Bool = false) {
        friends?.answer(userId, accept: accept, never: never) { [weak self] in self?.sendCurrentExercise(force: true) }
    }

    /// Called on every refresh: a workout started or ended (friends may see it), and where you are.
    private func friendsWatch() {
        let id = active?.id
        if id != seenActive {
            let was = seenActive
            seenActive = id
            clockTapped = false
            if id == nil, was != nil {
                friends?.workoutEnded(); following = nil; livePrompt = nil
            } else if id != nil, clockStarted {
                // Building a workout isn't training: friends see you once the clock starts (first set or Start).
                goLive()
            }
        }
        sendCurrentExercise()
    }

    /// Friends who may see you can now see you training.
    private func goLive() {
        guard !joiningFriend, partner?.live == nil, let w = active, let friends else { return }
        let items = w.blocks.compactMap { b in canonicalName(b.sets[0].exerciseId).map { IroncueAPI.PlanItem(exercise: $0, sets: b.sets.count) } }
        let title = w.title
        Task { await friends.workoutStarted(title: title, plan: items) }
    }

    /// The exercise you're on now (English name and place), for friends doing your workout.
    private func sendCurrentExercise(force: Bool = false) {
        guard let partner, let live = partner.live, partner.liveConnected, let w = active else { return }
        let blocks = w.blocks
        guard let i = blocks.firstIndex(where: { $0.sets.contains { !$0.completed } }),
              let name = canonicalName(blocks[i].sets[0].exerciseId) else { return }
        let key = "\(live.id):\(name):\(i)"
        if !force && key == lastExerciseSent { return }
        lastExerciseSent = key
        partner.sendExercise(name, index: i)
    }

    /// New live events while training with friends: prompts when the host moves on, skips or finishes.
    func liveEventsChanged() {
        guard let partner, let live = partner.live, partner.liveIsFriend else { seenEvents = 0; seenSession = nil; return }
        sendCurrentExercise()
        if seenSession != live.id { seenSession = live.id; seenEvents = partner.events.count; return }
        let fresh = partner.events.dropFirst(min(seenEvents, partner.events.count))
        seenEvents = partner.events.count
        let me = partner.myId
        for e in fresh where e.userId != me {
            if e.type == "finish", e.userId == live.hostId, live.hostId != me {
                livePrompt = tr("{0} finished. Keep going, your workout is yours.", e.name.isEmpty ? live.hostName : e.name)
                continue
            }
            guard following == live.id else { continue }
            let mine = active?.blocks.first { $0.sets.contains { !$0.completed } }.flatMap { canonicalName($0.sets[0].exerciseId) }
            if let p = FriendTraining.prompt(FriendTraining.Mark(type: e.type, userId: e.userId, exercise: e.exercise, index: e.index),
                                             hostId: live.hostId, hostName: live.hostName, mine: mine) { livePrompt = p }
        }
    }

    func deleteWorkout(_ id: Int64) {
        let startedAt = store.workout(id)?.startedAt
        store.deleteWorkout(id)
        refresh()
        // Also removes the workout's public post; then goals, boards and challenges are updated.
        if let partner, let startedAt { Task { @MainActor in partner.deleteSummary(startedAt: startedAt) } }
        Task { await syncCommunity(force: true) }
    }

    // MARK: past workouts

    func workout(_ id: Int64) -> Workout? { store.workout(id) }
    func editSet(workoutId: Int64, _ s: WorkoutSet) { store.editSet(workoutId: workoutId, s); refresh() }
    func deleteSet(workoutId: Int64, setId: Int64) { store.deleteSet(workoutId: workoutId, setId: setId); refresh() }
    func renameWorkout(_ id: Int64, _ title: String) { store.renameWorkout(id, title); refresh() }

    // MARK: checklist editing (live and past workouts)

    /// Deletes a set from the live workout; returns the Undo action.
    func deleteActiveSet(_ set: WorkoutSet) -> () -> Void {
        guard let wid = active?.id else { return {} }
        store.deleteActiveSet(set.id); refresh()
        return { [weak self] in self?.store.restoreSet(workoutId: wid, set); self?.refresh() }
    }

    func moveSet(workoutId: Int64, _ set: WorkoutSet, toOrder: Int) { store.moveSet(workoutId: workoutId, setId: set.id, toOrder: toOrder); refresh() }

    func moveSetToNewExercise(workoutId: Int64, _ set: WorkoutSet, exerciseId: Int64) {
        store.moveSetToNewExercise(workoutId: workoutId, setId: set.id, exerciseId: exerciseId); refresh()
    }

    /// Puts a set back exactly as it was (Undo after a move or edit).
    func restoreExactly(workoutId: Int64, _ set: WorkoutSet) { store.editSet(workoutId: workoutId, set); refresh() }
    func shareSummary(_ item: HistoryItem) -> ShareSummary { store.shareSummary(item) }

    // MARK: custom exercises

    /// nil on success, otherwise a message for the user.
    func addCustomExercise(name: String, muscle: Muscle, equip: EquipType, compound: Bool) -> String? {
        let err = store.addCustomExercise(name: name, muscle: muscle, equip: equip, compound: compound)
        refresh()
        return err
    }

    // MARK: Pro, programs, goals

    func setPro(_ on: Bool) { store.setPro(on); refresh() }

    // MARK: Testing tools (test builds only, see BuildInfo)

    private(set) var hasSampleWorkouts = false

    // MARK: Your own programs (free)

    private(set) var routines: [Routine] = []
    /// Every completed set (for Pro advanced charts).
    private(set) var completedSets: [LoggedSet] = []
    /// "First week: 3 workouts" for new people (counted on the phone); nil when not shown.
    private(set) var firstWeek: FirstWeek.State?

    /// Decided once, from the real history: anyone whose first workout is more than a week old never gets it (a
    /// restored backup with older workouts turns it off too). Stored: start time, or -1 for "not new".
    private func updateFirstWeek() {
        let key = "firstWeekStart"
        let starts = Array(Set(completedSets.map(\.startedAt)))
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        var start: Int64
        if let saved = UserDefaults.standard.object(forKey: key) as? NSNumber { start = saved.int64Value }
        else {
            start = FirstWeek.startFor(workoutStarts: starts, now: now, setupAt: nil) ?? -1
            UserDefaults.standard.set(NSNumber(value: start), forKey: key)
        }
        if start >= 0, starts.contains(where: { $0 < start - FirstWeek.lengthMs }) {
            start = -1
            UserDefaults.standard.set(NSNumber(value: start), forKey: key)
        }
        let next = start < 0 ? nil : FirstWeek.state(start: start, workoutStarts: starts, now: now)
        if next != firstWeek { firstWeek = next }
    }
    /// Every record you've set, newest first (Progress → Records).
    private(set) var recordHistory: [DatedRecord] = []
    /// nil on success, otherwise a message for the user.
    func saveRoutine(_ r: Routine) -> String? {
        if r.id == 0 && !Routine.canCreate(count: routines.count, pro: pro) {
            return tr("Free accounts can keep {0} programs. Ironcue Pro makes it unlimited.", Routine.freeLimit)
        }
        let e = store.saveRoutine(r); refresh(); return e
    }
    func deleteRoutine(_ id: Int64) { store.deleteRoutine(id); refresh() }
    func startRoutine(_ r: Routine) { store.startRoutine(r); refreshOpened() }
    @discardableResult func addSampleWorkouts() -> Int { let n = store.addSampleWorkouts(); refresh(); return n }
    func removeSampleWorkouts() { store.removeSampleWorkouts(); refresh() }
    func startBlock(weeks: Int) { store.startBlock(weeks: weeks); refresh() }

    static func story(_ f: WorkoutFacts?, togetherWith: [String]) -> [String] {
        guard let f else { return [] }
        var out: [String] = []
        let total = Units.whole(f.volumeKg)
        if f.volumeKg <= 0 {
            out.append(tr("{0} sets done.", f.sets))
        } else if let pct = f.changePct {
            if pct > 0 { out.append(tr("You lifted {0} in total, {1}% more than last time.", total, pct)) }
            else if pct < 0 { out.append(tr("You lifted {0} in total, {1}% less than last time. Easier days are part of the plan.", total, -pct)) }
            else { out.append(tr("You lifted {0} in total, the same as last time.", total)) }
        } else {
            out.append(tr("You lifted {0} in total.", total))
        }
        if !f.topMuscles.isEmpty {
            out.append(tr("Most of the work: {0}.", f.topMuscles.map { $0.label.lowercased() }.joined(separator: tr(" and "))))
        }
        if !togetherWith.isEmpty { out.append(tr("You trained together with {0}.", togetherWith.joined(separator: ", "))) }
        return out
    }

    // MARK: Community and share links

    /// Your public profile, if you made one.
    var socialProfile: SocialAPI.Profile?
    var blockedUsers: [String] = []
    /// A shared-routine link that was opened (its code), waiting to be shown.
    var pendingShareCode: String?

    /// At app start: your last profile shows at once, then your profile and your page are refreshed in the background.
    func warmProfile() async {
        guard account != nil else { return }
        if socialProfile == nil { socialProfile = MyPage.savedProfile() }
        async let mine: Void = loadSocial()
        if let u = socialProfile?.username { _ = await SocialAPI.user(u); await mine }
        else { await mine; if let u = socialProfile?.username { _ = await SocialAPI.user(u) } }
    }

    func loadSocial() async {
        if case .ok(let (p, blocked)) = await SocialAPI.me() {
            socialProfile = p; blockedUsers = blocked
            if let p { syncLocalName(p.displayName) }
        }
    }

    /// One name everywhere: the coach welcome, Home and History read the name on the phone,
    /// Community reads the profile name. Saving the profile copies the name to the phone too.
    func syncLocalName(_ name: String) {
        let n = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !n.isEmpty, var p = profile, p.displayName != n else { return }
        p.displayName = n
        saveProfile(p)
    }

    /// "Restore from my posts": your own workout posts whose workout isn't in your history.
    /// .failed carries a message ready to show.
    func postsMissingFromHistory() async -> SocialAPI.Outcome<[PostRestore.PostWorkout]> {
        if socialProfile == nil { await loadSocial() }
        guard let me = socialProfile, me.isPublic else {
            return .failed(tr("You need a public profile with posts to restore from them."), code: 403)
        }
        switch await SocialAPI.user(me.username) {
        case .failed(let m, let code): return .failed(m, code: code)
        case .ok(let page):
            let posts = page.posts.filter { $0.mine && $0.kind == "workout" && !$0.workout.cardio }.map { p in
                PostRestore.PostWorkout(startedAt: p.workout.startedAt, minutes: p.workout.minutes, title: p.workout.title,
                    exercises: p.workout.exercises.enumerated().map { i, e in
                        PostRestore.PostExercise(name: e.name, sets: e.sets, reps: i < p.extras.reps.count && p.extras.reps[i] > 0 ? p.extras.reps[i] : nil, best: e.best)
                    })
            }
            return .ok(store.postsMissingFromHistory(posts))
        }
    }

    /// Adds them to your history (never doubles a workout you already have), then backs up. Returns how many were added.
    func restoreFromPosts(_ posts: [PostRestore.PostWorkout]) -> Int {
        let n = store.restoreFromPosts(posts)
        refresh()
        backup.syncSoon()
        return n
    }

    /// Shares a routine as a link. Returns the link, or nil when it failed.
    func shareRoutineLink(_ r: Routine) async -> String? {
        let items = r.items.compactMap { i in canonicalName(i.exerciseId).map { ($0, i.sets, i.reps) } }
        if case .ok(let url) = await SocialAPI.shareRoutine(name: r.name, items: items) { return url }
        return nil
    }

    /// Saves a shared routine as one of yours. nil on success, otherwise a message.
    func importShared(_ shared: SocialAPI.SharedRoutine) -> String? {
        var byName: [String: Int64] = [:]
        for e in exercises { byName[(canonicalName(e.id) ?? e.name).lowercased()] = e.id }
        let items = shared.items.compactMap { i -> RoutineItem? in
            guard let id = byName[i.name.lowercased()] else { return nil }
            return RoutineItem(exerciseId: id, sets: min(max(i.sets, Routine.setRange.lowerBound), Routine.setRange.upperBound),
                               reps: min(max(i.reps, Routine.repRange.lowerBound), Routine.repRange.upperBound))
        }
        if items.isEmpty { return tr("None of these exercises are in your exercise list.") }
        return saveRoutine(Routine(name: String(shared.name.prefix(40)), items: items))
    }

    // MARK: Activity inbox

    var activity: [SocialAPI.ActivityItem] = []
    private(set) var activitySeen = Int64(UserDefaults.standard.double(forKey: "activity_seen"))
    var activityUnseen: Int { activity.filter { $0.at > activitySeen }.count }
    /// Bumped when a community notification is tapped: Community opens its inbox.
    private(set) var openCommunityRequest = 0
    func requestCommunity() { openCommunityRequest += 1 }
    /// Go to Community and open people search (from Friends' "Find people").
    private(set) var openSearchRequest = 0
    func requestCommunitySearch() { openSearchRequest += 1 }

    func loadActivity() async {
        if case .ok(let list) = await SocialAPI.activity() { activity = list }
    }

    /// Live banners waiting to show (newest activity while the app is open), at most 3.
    var banners: [SocialAPI.ActivityItem] = []
    /// What a notification opens: one post (with its comments) or one profile. Set by a push tap, a banner or an Activity row.
    struct OpenTarget: Identifiable { let id = UUID(); var postId: String?; var username: String?; var comments = false }
    var openTarget: OpenTarget?
    private var bannerSince = Int64(Date().timeIntervalSince1970 * 1000)

    /// Checks for new activity while the app is open; new items become banners (not while you log a workout).
    func pollActivity() async {
        guard account != nil, socialProfile != nil else { return }
        await loadActivity()
        let fresh = activity.filter { $0.at > bannerSince }.sorted { $0.at < $1.at }
        if let newest = fresh.last?.at { bannerSince = newest }
        guard active == nil, !fresh.isEmpty else { return }
        banners = Array((banners + fresh).suffix(3))
    }
    func markActivitySeen() {
        guard let newest = activity.map(\.at).max() else { return }
        activitySeen = newest
        UserDefaults.standard.set(Double(newest), forKey: "activity_seen")
    }

    /// A finished workout as a post (any past workout, from History).
    func postSummary(for workoutId: Int64) -> [String: Any]? {
        guard let w = store.workout(workoutId), var s = partnerSummary(w) else { return nil }
        if let f = w.finishedAt { s["finishedAt"] = f; s["minutes"] = Int((f - w.startedAt) / 60_000) }
        let logged = w.sets.filter { $0.completed && $0.reps > 0 }.map {
            LoggedSet(exerciseId: $0.exerciseId, workoutId: w.id, weightKg: $0.weightKg, reps: $0.reps, rir: $0.rir, startedAt: w.startedAt)
        }
        let before = completedSets.filter { $0.startedAt < w.startedAt }
        var infos: [Int64: ExerciseInfo] = [:]
        for e in exercises { infos[e.id] = e }
        var names: [Int64: String] = [:]
        for e in exercises { names[e.id] = e.name }
        // Records that look impossible (a huge jump over your best, or past human limits) get no gold tag.
        var bestBefore: [Int64: Double] = [:]
        for b in before where b.weightKg > 0 { bestBefore[b.exerciseId] = max(bestBefore[b.exerciseId] ?? 0, b.weightKg) }
        let records = Records.detect(logged, before: before, names: names, timed: store.timedIds).filter { r in
            guard let top = logged.filter({ $0.exerciseId == r.exerciseId }).max(by: { $0.weightKg < $1.weightKg }) else { return true }
            return AntiCheat.plausibleRecord(weightKg: top.weightKg, reps: top.reps, previousBestKg: bestBefore[r.exerciseId])
        }
        let f = WorkoutSummary.compute(workout: logged, history: before, infos: infos, records: records.count)
        s["records"] = Array(records.prefix(10).map(\.text))
        s["muscles"] = f.muscleSets.map { ["key": $0.0.rawValue.lowercased(), "sets": $0.1] as [String: Any] }
        if let pct = f.changePct { s["changePct"] = pct }
        let end = w.finishedAt ?? w.startedAt
        let minutes = Int((end - w.startedAt) / 60_000)
        s["badges"] = PostBadges.earnedIn(trophies.earned, startedAt: w.startedAt, finishedAt: end).map { ["key": PostBadges.key($0), "tier": min(max($0.tier, 0), 5)] as [String: Any] }
        if let b = broken(logged, before: before) { s["broken"] = b }
        if let done = store.data.shelf.first(where: { abs($0.at - end) < 60_000 }), let p = Self.piece(done) { s["piece"] = p }
        s["live"] = AntiCheat.loggedLive(minutes: minutes, sets: logged.count)
        return s
    }

    // MARK: Community: stats, challenges, copy workout

    var communityChallenges: SocialAPI.Challenges?
    private var lastStatsSync = Date.distantPast

    private func monthKey(_ d: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let c = cal.dateComponents([.year, .month], from: d)
        return String(format: "%04d-%02d", c.year!, c.month!)
    }
    /// This month's workouts, sets and records (UTC month, like the server).
    /// Workouts that count for boards, challenges and duels: logged live, 10+ minutes, sets that fit the time, 2 a day.
    func competitionIds() -> Set<Int64> {
        let ws = store.finishedWorkouts.map { w in
            AntiCheat.W(id: w.id, startedAt: w.startedAt, minutes: Int(((w.finishedAt ?? w.startedAt) - w.startedAt) / 60_000),
                        sets: w.sets.filter { $0.completed && $0.drop != true }.count)
        }
        return Set(AntiCheat.competitionWorkouts(ws).map(\.id))
    }

    func monthProgress() -> [String: Int] {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let start = Int64(cal.dateInterval(of: .month, for: Date())!.start.timeIntervalSince1970 * 1000)
        let all = completedSets.filter { $0.reps > 0 }
        let counted = competitionIds()
        let rows = all.filter { $0.startedAt >= start && counted.contains($0.workoutId) }
        // Records are recounted from history every time, so deleting a workout takes its records out too.
        var names: [Int64: String] = [:]
        for e in exercises { names[e.id] = e.name }
        var records = 0
        for (wid, sets) in Dictionary(grouping: rows, by: \.workoutId) {
            let t = sets[0].startedAt
            records += Records.detect(sets, before: all.filter { $0.startedAt < t && $0.workoutId != wid }, names: names, timed: store.timedIds).count
        }
        return ["workouts": Set(rows.map(\.workoutId)).count, "sets": rows.count, "records": records]
    }

    var duels: SocialAPI.Duels?
    var ownChallenges: [SocialAPI.OwnChallenge]?

    func loadDuels() async {
        if case .ok(let d) = await SocialAPI.duels() {
            duels = d
            store.badgeFacts = d.list.filter { $0.status == "done" }.reduce(store.badgeFacts) { $0.plus(.goodSport, now: nowMs, id: $1.id) }
            await pushScores()
        }
    }
    func loadOwnChallenges() async {
        if case .ok(let l) = await SocialAPI.ownChallenges() { ownChallenges = l; await pushScores() }
    }
    /// Workouts and sets that count for competitions, done at or after `since`.
    func countsSince(_ since: Int64) -> [String: Int] {
        let counted = competitionIds()
        let rows = completedSets.filter { $0.reps > 0 && $0.startedAt >= since && counted.contains($0.workoutId) }
        return ["workouts": Set(rows.map(\.workoutId)).count, "sets": rows.count]
    }
    private func scoreMaps() -> ([String: Int], [String: Int]) {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        var d: [String: Int] = [:], o: [String: Int] = [:]
        for x in duels?.list ?? [] where x.status == "active" { if let s = x.startsAt { d[x.id] = countsSince(s)[x.metric] ?? 0 } }
        for c in ownChallenges ?? [] where c.joined && c.endsAt > now { o[c.id] = countsSince(c.startsAt)[c.metric] ?? 0 }
        return (d, o)
    }
    /// Progress for running duels and joined friends' challenges, sent right away.
    private func pushScores() async {
        let (d, o) = scoreMaps()
        if d.isEmpty && o.isEmpty { return }
        _ = await SocialAPI.putStats(nil, challenges: [:], duels: d, own: o)
    }
    /// nil on success, otherwise a message.
    func startDuel(_ username: String, metric: String, days: Int) async -> String? {
        switch await SocialAPI.startDuel(username, metric: metric, days: days) {
        case .ok: await loadDuels(); return nil
        case .failed(let m, let code):
            switch code {
            case 409: return tr("You already have a duel with this person.")
            case 429: return tr("You can have 3 open duels at a time.")
            case 404: return tr("This person isn't taking duels from you.")
            default: return m.isEmpty ? tr("Couldn't reach Ironcue. Try again.") : m
            }
        }
    }
    func answerDuel(_ id: String, _ action: String) async { _ = await SocialAPI.answerDuel(id, action); await loadDuels() }
    func setDuelMode(_ mode: String) async {
        if case .ok = await SocialAPI.setDuelMode(mode) { duels = SocialAPI.Duels(list: duels?.list ?? [], setting: mode) }
    }
    func createOwnChallenge(title: String, metric: String, target: Int, days: Int) async -> String? {
        switch await SocialAPI.createOwn(title: title, metric: metric, target: target, days: days) {
        case .ok: await loadOwnChallenges(); return nil
        case .failed(_, let code):
            switch code {
            case 403: return tr("Make a public profile first.")
            case 429: return tr("You can run 3 challenges at a time.")
            case 400: return tr("Check the name (no links or bad words) and the goal.")
            default: return tr("Couldn't reach Ironcue. Try again.")
            }
        }
    }
    func joinOwnChallenge(_ id: String, _ on: Bool) async { _ = await SocialAPI.joinOwn(id, on); await loadOwnChallenges() }
    func deleteOwnChallenge(_ id: String) async { _ = await SocialAPI.deleteOwn(id); await loadOwnChallenges() }

    func loadChallenges() async {
        if case .ok(let c) = await SocialAPI.challenges() { communityChallenges = c }
    }
    func joinChallenge(_ id: String, _ on: Bool) async {
        if case .ok(let c) = await SocialAPI.joinChallenge(id, on) {
            communityChallenges = c
            if on { await syncCommunity(force: true) }
        }
    }

    /// Sends the small totals (level, goal, streak, 30-day change, program, challenge counts). The server keeps only
    /// what the profile's switches allow. At most every 30 minutes unless forced.
    func syncCommunity(force: Bool = false) async {
        guard account != nil else { return }
        if !force && Date().timeIntervalSince(lastStatsSync) < 30 * 60 { return }
        lastStatsSync = Date()
        let progress = monthProgress()
        var joined: [String: Int] = [:]
        for c in communityChallenges?.list ?? [] where c.joined { joined[c.id] = progress[c.kind] ?? 0 }
        var stats: [String: Any]?
        if socialProfile?.isPublic == true {
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            let day: Int64 = 86_400_000
            var starts: [Int64: Int64] = [:]
            let counted = competitionIds()
            for s in completedSets where s.reps > 0 && counted.contains(s.workoutId) { starts[s.workoutId] = s.startedAt }
            let times = Array(starts.values)
            let goal = min(max(profile?.daysPerWeek ?? 3, 1), 7)
            let streak = Streaks.compute(times, target: goal, now: now).weeks
            let improve = FairFight.score(store.history, periodStart: now - 30 * day, periodEnd: now).pct
            var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
            var perDay: [Int: Int] = [:]
            for t in times where t > now - 28 * day {
                let wd = cal.component(.weekday, from: Date(timeIntervalSince1970: TimeInterval(t) / 1000)) // 1 = Sunday
                perDay[(wd + 5) % 7, default: 0] += 1                                                   // 0 = Monday
            }
            var days = 0
            for (d, n) in perDay where n >= 2 { days |= 1 << d }
            stats = [
                "level": min(max(xpLevel.level, 1), 500), "goal": goal, "days": days, "streak": min(max(streak, 0), 520),
                "workouts30": min(times.filter { $0 > now - 30 * day }.count, 120),
                "experience": (profile?.experience.rawValue ?? "INTERMEDIATE").lowercased(),
                "improvePct": improve.map { $0 as Any } ?? NSNull(),
                "programId": (store.data.program?.id).map { $0 as Any } ?? NSNull(),
            ]
            // This week's sets per muscle group, for the you-vs-friend radar.
            let muscleOf = Dictionary(exercises.map { ($0.id, $0.muscle) }, uniquingKeysWith: { a, _ in a })
            let monday = Radar.monday(of: now)
            var mw: [String: Int] = [:]
            for (g, n) in Radar.counts(completedSets.filter { counted.contains($0.workoutId) }, muscleOf: muscleOf, from: monday, to: monday + 7 * day) {
                mw[g.rawValue] = min(max(n, 0), 80)
            }
            // Which body friends see you on (crew side by side).
            if bodyFemale { mw["female"] = 1 }
            stats?["musclesWeek"] = mw
        }
        let (d, o) = scoreMaps()
        if stats == nil && joined.isEmpty && d.isEmpty && o.isEmpty { return }
        _ = await SocialAPI.putStats(stats, challenges: joined, duels: d, own: o)
    }

    /// Copy a posted workout as your routine; the coach picks your own weights. nil on success, otherwise a message.
    func copyWorkout(_ post: SocialAPI.Post, start: Bool) -> String? {
        guard post.copyable else { return tr("This person doesn't let others copy their workouts.") }
        var byName: [String: Int64] = [:]
        for e in exercises { byName[(canonicalName(e.id) ?? e.name).lowercased()] = e.id }
        var items: [RoutineItem] = []
        for (i, e) in post.workout.exercises.prefix(20).enumerated() {
            guard let id = byName[e.name.lowercased()] else { continue }
            let reps = i < post.extras.reps.count && post.extras.reps[i] > 0 ? post.extras.reps[i] : 10
            items.append(RoutineItem(exerciseId: id, sets: min(max(e.sets, Routine.setRange.lowerBound), Routine.setRange.upperBound),
                                     reps: min(max(reps, Routine.repRange.lowerBound), Routine.repRange.upperBound)))
        }
        if items.isEmpty { return tr("None of these exercises are in your exercise list.") }
        let name = String((post.workout.title.isEmpty ? tr("Copied workout") : post.workout.title).prefix(40))
        if let err = saveRoutine(Routine(name: name, items: items)) { return err }
        if start, let r = routines.last(where: { $0.name == name }) { startRoutine(r) }
        return nil
    }

    // MARK: Ironcue programs

    /// Following this crew's program together, in a crew whose owner has Pro: Pro programs are included.
    private var crewUnlocked: Bool {
        guard let a = store.data.program, a.together, let c = partner?.crew, c.ownerPro, c.program?.id == a.id else { return false }
        return true
    }

    /// Week whose Monday plan card was closed.
    var planSeenWeek: Int64 = Int64(UserDefaults.standard.object(forKey: "planSeenWeek") as? Int ?? Int.min)

    /// The Monday plan card on Today: shown on Monday and Tuesday until you close it. Recomputed from your history,
    /// profile, program and streak, so it always matches what the coach will do.
    var weekPlan: WeekPlan? {
        guard let p = profile else { return nil }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: Date()) // 1 = Sunday, 2 = Monday
        guard weekday == 2 || weekday == 3 else { return nil }
        let week = Streaks.weekIndex(now)
        guard week != planSeenWeek else { return nil }
        var muscleOf: [Int64: Muscle] = [:]
        for e in exercises { muscleOf[e.id] = e.muscle }
        let balance = MuscleBalance.compute(completedSets, muscleOf: muscleOf, days: 14, now: now)
        let pv = programView
        return WeekPlanner.compute(week: week, daysPerWeek: p.daysPerWeek, balance: balance, block: blockStatus,
                                   programName: pv?.program.name, program: pv?.progress, streak: streak)
    }

    func dismissWeekPlan() {
        guard let w = weekPlan?.week else { return }
        planSeenWeek = w
        UserDefaults.standard.set(Int(w), forKey: "planSeenWeek")
    }

    /// The program you follow and where you are in it.
    var programView: ProgramView? {
        guard let a = store.data.program, let p = ProgramCatalog.byId(a.id) else { return nil }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let inTrial = !pro && !p.free && ProgramCatalog.trialActive(store.data.trial, p.id, now: now)
        return ProgramView(program: p, active: a, progress: ProgramCatalog.progress(p, a),
                           locked: !store.canFollow(p, pro: pro, crewUnlocked: crewUnlocked),
                           trialWorkoutsLeft: inTrial ? ProgramCatalog.trialWorkoutsLeft(store.data.trial) : nil)
    }
    func canFollow(_ p: TrainingProgram) -> Bool { store.canFollow(p, pro: pro, crewUnlocked: store.data.program?.id == p.id && crewUnlocked) }
    func canTry(_ p: TrainingProgram) -> Bool { ProgramCatalog.canStartTrial(p, pro: pro, trial: store.data.trial) }

    /// Starts (or switches to) a program; false when Pro is needed.
    @discardableResult func startProgram(_ p: TrainingProgram, daysPerWeek: Int, trial: Bool = false, together: Bool = false, startedAt: Int64? = nil) -> Bool {
        let unlocked = together && (partner?.crew.map { $0.ownerPro && $0.program?.id == p.id } ?? false)
        let ok = store.startProgram(p, daysPerWeek: daysPerWeek, pro: pro, trial: trial, together: together, crewUnlocked: unlocked, startedAt: startedAt)
        refresh(); return ok
    }
    func stopProgram() { store.stopProgram(); refresh() }

    // MARK: do a different day

    /// This week's program days (done, today, later). Empty without a usable program.
    var programWeek: [WeekDayEntry] {
        guard let v = programView, !v.locked, !v.progress.finished else { return [] }
        return ProgramCatalog.weekDays(v.program, v.active)
    }

    func swapProgramDay(_ position: Int) {
        guard active == nil, programView?.locked == false, store.swapProgramDay(position: position) else { return }
        swapDismissed = nil
        refresh()
        replan()
    }

    /// "Keep X": hide the coach's swap card for this workout.
    var swapDismissed: Int?
    func keepTodaysDay() { swapDismissed = store.data.program?.completed }

    /// The coach's swap card: today's main muscles had many hard sets in the last 48 hours and a fresher day is later this week.
    var swapSuggestion: (SwapSuggestion<Muscle>, WeekDayEntry)? {
        guard active == nil, let v = programView, !v.locked else { return nil }
        let week = programWeek
        let a = v.active
        let perWeek = max(1, a.daysPerWeek)
        guard !week.isEmpty, a.swapWeek != a.completed / perWeek, swapDismissed != a.completed else { return nil }
        let byName = Dictionary(exercises.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { x, _ in x })
        let byId = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        func muscles(_ d: ProgramDay) -> Set<Muscle> {
            let slots = d.slots.filter(\.primary).isEmpty ? d.slots : d.slots.filter(\.primary)
            return Set(slots.compactMap { s in s.names.lazy.compactMap { byName[$0.lowercased()] ?? byName[I18n.english($0).lowercased()] }.first?.muscle })
        }
        let since = Int64(Date().timeIntervalSince1970 * 1000) - 48 * 3_600_000
        var recent: [Muscle: Int] = [:]
        for s in completedSets where s.startedAt >= since && s.reps > 0 { if let m = byId[s.exerciseId]?.muscle { recent[m, default: 0] += 1 } }
        guard let today = week.first(where: { $0.state == .today }) else { return nil }
        let later = week.filter { $0.state == .later && $0.day.englishTitle != today.day.englishTitle }
        guard let s = ProgramCatalog.suggestSwap(today: muscles(today.day), later: later.map { ($0.position, muscles($0.day)) }, recent: recent),
              let day = later.first(where: { $0.position == s.position }) else { return nil }
        return (s, day)
    }

    // MARK: follow a program together

    /// Chooses a program for the whole crew and starts it for you. Everyone else gets "Join in".
    func startCrewProgram(_ p: TrainingProgram, daysPerWeek: Int) {
        partner?.setCrewProgram(p.id, daysPerWeek: daysPerWeek) { [weak self] in
            guard let self, let cp = self.partner?.crew?.program else { return }
            self.startProgram(p, daysPerWeek: daysPerWeek, together: true, startedAt: cp.startedAt)
        }
    }

    /// Follows the program your crew picked, from week 1, with your own weights and level. Returns a message if it can't.
    func joinCrewProgram() -> String? {
        guard let cp = partner?.crew?.program else { return nil }
        guard let p = ProgramCatalog.byId(cp.id) else { return tr("Update Ironcue to follow this program.") }
        return startProgram(p, daysPerWeek: cp.daysPerWeek, together: true, startedAt: cp.startedAt) ? nil : tr("{0} is part of Ironcue Pro.", p.name)
    }

    /// Stops the crew's program for everyone (your own program stays, now just yours).
    func stopCrewProgram() {
        partner?.setCrewProgram(nil, daysPerWeek: 0)
        store.leaveTogether(); refresh()
    }

    // MARK: CSV import

    /// Adds the workouts from a CSV import (nothing is overwritten; duplicates are skipped). Returns how many were added.
    func importCsv(_ p: CsvImport.Parsed, mapping: [String: String?], lbs: Bool) -> Int {
        let n = store.importCsv(p, mapping: mapping, lbs: lbs)
        refresh()
        backup.syncSoon()
        return n
    }
    func endBlock() { store.endBlock(); refresh() }
    /// target is in the unit the user sees.
    func addGoal(exerciseId: Int64, targetDisplay: Double, deadline: Date) {
        store.addGoal(exerciseId: exerciseId, targetKg: Units.fromDisplay(targetDisplay), deadline: Int64(deadline.timeIntervalSince1970 * 1000))
        refresh()
    }
    func removeGoal(_ exerciseId: Int64) { store.removeGoal(exerciseId); refresh() }

    // MARK: ask the coach (offline)

    func ask(_ question: String) {
        // Only the questions on screen can be asked: no free text anywhere in the coach.
        let q = question
        guard chatSuggestions.contains(q) else { return }
        let a = store.ask(q)
        chat = Array((chat + [ChatLine(fromUser: true, text: q), ChatLine(fromUser: false, text: a.text)]).suffix(40))
        var next: [String] = []
        for s in a.suggestions + CoachQA.starters where s != q && !next.contains(s) { next.append(s) }
        chatSuggestions = Array(next.prefix(6))
    }

    func clearChat() { chat = []; chatSuggestions = CoachQA.starters }

    // MARK: export

    /// Writes the CSV to a temporary file for the share sheet.
    func exportCsvFile() -> URL? {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ironcue-workouts-\(fmt.string(from: Date())).csv")
        do {
            try store.csv().write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    // MARK: records, badges, body log

    /// Every badge earned so far, plus progress toward the next one of each kind.
    var trophies: Trophies {
        Achievements.compute(completedSets, infos: Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }),
                             weeklyGoal: profile?.daysPerWeek ?? 3, facts: store.badgeFacts)
    }

    /// Your best set on every exercise.
    var bestLifts: [BestLift] {
        BestLifts.compute(completedSets, names: Dictionary(exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }))
    }

    private(set) var bodyLog: [BodyEntry] = []

    /// `shown` is in the unit on screen. Returns an error message, or nil when saved.
    func addBody(_ metric: BodyMetric, shown: Double?, takenAt: Date) -> String? {
        guard let shown else { return tr("Enter a number.") }
        let stored = metric.fromDisplay(shown)
        guard metric.validStored.contains(stored) else { return tr("That number looks off. Check it and try again.") }
        let e = store.addBody(metric, value: stored, takenAt: Int64(takenAt.timeIntervalSince1970 * 1000))
        bodyLog = store.bodyLog
        profile = store.data.profile
        HealthSync.saveBody(e)
        return nil
    }

    func deleteBody(_ id: Int64) {
        store.deleteBody(id)
        bodyLog = store.bodyLog
    }

    // MARK: weekly goal + reminders

    /// Coach hero ring: workouts this week against the days per week the user picked.
    var weekGoal: WeekGoal? {
        guard let days = profile?.daysPerWeek else { return nil }
        return WeekGoal.compute(completedSets, daysPerWeek: days, now: Int64(Date().timeIntervalSince1970 * 1000))
    }

    /// Re-plans reminders, the weekly recap and the comeback nudge from the latest workouts.
    func refreshNotifications() {
        Notifier.refresh(sets: completedSets, daysPerWeek: profile?.daysPerWeek)
    }

    // MARK: rest-timer notification (so the phone can stay in your pocket)

    private func scheduleRestNotification() {
        #if TEST_TOOLS && targetEnvironment(simulator)
        if Gallery.on { return }   // no system pop-up over the pictures
        #endif
        guard let end = restEndsAt, Notifier.settings.restDone else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = tr("Rest is over")
            content.body = tr("Time for your next set.")
            content.sound = .default
            let interval = max(1, end.timeIntervalSinceNow)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            center.removePendingNotificationRequests(withIdentifiers: [restNotificationId])
            center.add(UNNotificationRequest(identifier: restNotificationId, content: content, trigger: trigger))
        }
    }

    private func cancelRestNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [restNotificationId])
    }
}

// MARK: - 3D body screens (approved Dec 13)

extension AppModel {
    /// Your body on the 3D screens: the woman when your profile says F, the man otherwise.
    var bodyFemale: Bool { BodyMaps.female(profile?.sex) }
    var muscleOf: [Int64: Muscle] { Dictionary(exercises.map { ($0.id, $0.muscle) }, uniquingKeysWith: { a, _ in a }) }
    var nowMs: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
    /// Exercises picked for the next workout (+ on the muscle sheet, "Fix the gap").
    var upNext: [Int64] { store.upNext }
    /// Adds to the live workout, or queues it for the next one. False when it was already there (or the queue is full).
    @discardableResult
    func queueNext(_ id: Int64) -> Bool { let ok = store.queueNext(id); refresh(); return ok }
    func unqueueNext(_ id: Int64) { store.unqueueNext(id); refresh() }
    /// How often you've done each exercise (finished workouts), for "best first" lists.
    var timesDone: [Int64: Int] {
        var seen: [Int64: Set<Int64>] = [:]
        for s in completedSets { seen[s.exerciseId, default: []].insert(s.workoutId) }
        return seen.mapValues(\.count)
    }
}
