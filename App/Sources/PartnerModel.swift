import Foundation
import Observation
import UIKit
import RepWiseCore

/// Something that happened in a live session, from either person.
struct LiveEvent: Hashable {
    let type: String, userId: String, name: String, at: Int64
    var exercise: String?, set: Int?, weightKg: Double?, reps: Int?, seconds: Int?, sets: Int?, emoji: String?
    /// For a reaction to someone's set: who it's for.
    var to: String? = nil
    /// For "exercise": its place in the sender's workout.
    var index: Int? = nil
}

/// Crews (training partners) on this iPhone: invites, the shared feed and goal, and live "train together"
/// sessions over a WebSocket that reconnects on its own.
@MainActor
@Observable
final class PartnerModel {
    static let cheers = ["🔥", "💪", "👏", "😅", "⏱️", "❤️", "🎉", "😮"]
    /// Reactions offered on someone's set.
    static let reactions = ["🔥", "💪", "👏", "❤️", "🎉", "😮"]

    private(set) var signedIn = SessionKeychain.token != nil
    private(set) var myId: String? = SessionKeychain.userId
    /// Your crew (a partner is a crew of two). Nil until someone has joined.
    private(set) var crew: IroncueAPI.Crew?
    private(set) var invite: IroncueAPI.Invite?
    /// A code from an invite link, waiting for you to confirm joining.
    var pendingCode: String?
    /// You just joined a crew: show the welcome screen once.
    var justJoined = false
    /// Share a summary of each finished workout with the crew (your choice; on by default).
    var shareSummaries: Bool {
        get { shareSetting }
        set { shareSetting = newValue; UserDefaults.standard.set(newValue, forKey: "crewShareSummaries") }
    }
    private var shareSetting: Bool = UserDefaults.standard.object(forKey: "crewShareSummaries") as? Bool ?? true
    private(set) var feed: [IroncueAPI.FeedItem] = []
    private(set) var scores: [IroncueAPI.Score] = []
    /// Tells the app model when the synced program changes (it re-plans today's workout).
    var onSyncChanged: ((IroncueAPI.CrewSync?, String?) -> Void)?
    private var lastSync: IroncueAPI.CrewSync?? = .none

    var isOwner: Bool { crew != nil && crew?.ownerId == myId }
    var hasRoom: Bool { crew.map { $0.members.count < $0.maxMembers } ?? true }
    private(set) var liveAvailable: IroncueAPI.LiveSession?
    private(set) var busy = false
    var message: String?

    // Live session
    private(set) var live: IroncueAPI.LiveSession?
    /// The live session is with friends (not your crew): the host ends it when they finish; guests just leave.
    private(set) var liveIsFriend = false
    @ObservationIgnored private var onOpen: (() -> Void)?
    private(set) var liveConnected = false
    private(set) var online: Set<String> = []
    private(set) var events: [LiveEvent] = []

    private var socket: URLSessionWebSocketTask?
    private var attempt = 0
    private var poller: Task<Void, Never>?
    private let defaults = UserDefaults.standard

    private var token: String? { SessionKeychain.token }

    // MARK: account

    func didSignIn(token: String, userId: String) {
        SessionKeychain.token = token
        SessionKeychain.userId = userId.isEmpty ? nil : userId
        signedIn = true
        myId = SessionKeychain.userId
        Task { await refresh() }
    }

    func reset() {
        leave(end: false)
        poller?.cancel()
        SessionKeychain.token = nil
        SessionKeychain.userId = nil
        defaults.removeObject(forKey: "partnerJoined")
        signedIn = false; myId = nil; crew = nil; invite = nil; feed = []; scores = []; liveAvailable = nil; message = nil
        notifySync()
    }

    // MARK: loading

    func refresh() async {
        guard let t = token else { signedIn = false; return }
        lastLoad = Date()
        signedIn = true
        if myId == nil, case .ok(let id) = await IroncueAPI.me(t) { myId = id; SessionKeychain.userId = id }
        var crewResult = await IroncueAPI.crew(t)
        // One quick retry: a request often drops when the phone switches networks or the app wakes up.
        if case .offline = crewResult {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            crewResult = await IroncueAPI.crew(t)
        }
        let connectionMessages = [tr("No connection. Partner updates will show when you're back online."), tr("Sign in again to use partner mode.")]
        switch crewResult {
        case .ok(let c):
            // Back online: drop the old connection message (it stayed up before even after a good load).
            if let m = message, connectionMessages.contains(m) { message = nil }
            crew = c
            if let c, c.members.count >= c.maxMembers { invite = nil }
        case .rejected(401):
            message = tr("Sign in again to use partner mode.")
            return
        case .rejected: break
        case .offline:
            message = tr("No connection. Partner updates will show when you're back online.")
            return
        }
        notifySync()
        guard crew != nil else { feed = []; scores = []; liveAvailable = nil; return }
        if case .ok(let f) = await IroncueAPI.feed(t) { feed = f.0; scores = f.1 }
        if case .ok(let cur) = await IroncueAPI.currentLive(t) {
            liveAvailable = cur
            if let cur, live == nil, defaults.string(forKey: "partnerJoined") == cur.id { join(cur) }
            if cur == nil, live != nil, !liveIsFriend { leave(end: false) }
        }
    }

    @ObservationIgnored private var lastLoad = Date.distantPast
    @ObservationIgnored private var focused = false

    /// On app resume: skip the server calls if we loaded less than a minute ago.
    func refreshIfStale() async {
        guard Date().timeIntervalSince(lastLoad) > 60 else { return }
        await refresh()
    }

    /// The Together tab is on screen: check for sessions every 30 s instead of every 2 min.
    func setFocused(_ on: Bool) {
        let was = focused
        focused = on
        if on && !was {
            Task { await refreshIfStale() }
            if poller != nil { stopPolling(); startPolling() }
        }
    }

    /// While the app is open: look for a new crew session (30 s on the Together tab, 2 min elsewhere,
    /// never while connected to a live session — the socket already pushes updates).
    func startPolling() {
        guard poller == nil, token != nil else { return }
        poller = Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.focused == true ? 30 : 120))
            while !Task.isCancelled {
                if let self, self.crew != nil, self.live == nil, let t = self.token, case .ok(let cur) = await IroncueAPI.currentLive(t) {
                    self.liveAvailable = cur
                }
                try? await Task.sleep(for: .seconds(self?.focused == true ? 30 : 120))
            }
        }
    }

    func stopPolling() { poller?.cancel(); poller = nil }

    // MARK: actions

    private func act(_ work: @escaping (String) async -> Void) {
        guard let t = token else { return }
        busy = true
        message = nil
        Task {
            await work(t)
            busy = false
        }
    }

    private func offline() { message = tr("No connection. Try again when you're online.") }
    private func failed() { message = tr("Something went wrong. Please try again.") }

    /// From an invite link (ironcue://join/CODE or ironcue.app/join/?c=CODE).
    func setPendingCode(_ raw: String?) {
        let c = (raw ?? "").uppercased().filter { $0.isLetter || $0.isNumber }
        pendingCode = c.count == 8 ? c : nil
    }

    func createInvite(fresh: Bool = false) {
        act { t in
            switch await IroncueAPI.createInvite(t, fresh: fresh) {
            case .ok(let i): self.invite = i
            case .rejected(409):
                self.message = tr("Your crew is full. Ironcue Pro lets the crew's owner have up to 6 people.")
                await self.refresh()
            case .rejected: self.failed()
            case .offline: self.offline()
            }
        }
    }

    func join(code: String) {
        act { t in
            let outcome = await IroncueAPI.joinCrew(t, code: code.trimmingCharacters(in: .whitespaces))
            if case .offline = outcome { self.offline(); return }
            self.pendingCode = nil
            switch outcome {
            case .joined(let c): self.crew = c; self.invite = nil; self.justJoined = true; await self.refresh()
            case .alreadyInCrew: self.message = tr("You're already in a crew. Leave it first, then try again.")
            case .crewFull: self.message = tr("That crew is full.")
            case .ownCrew: self.message = tr("That's your own invite. Share it with the people you train with.")
            case .invalidCode, .failed, .offline: self.message = tr("That code didn't work. Check it, or ask for a new link (codes last 7 days).")
            }
        }
    }

    func leaveCrew() {
        act { t in
            switch await IroncueAPI.leaveCrew(t) {
            case .ok, .rejected:
                self.leave(end: false); self.crew = nil; self.invite = nil; self.feed = []; self.scores = []; self.liveAvailable = nil
                self.notifySync()
                await self.refresh()
            case .offline: self.offline()
            }
        }
    }

    /// After Pro ends: who stays active (the owner's choice).
    func keep(_ ids: [String]) {
        act { t in
            switch await IroncueAPI.keepInCrew(t, ids: ids) {
            case .ok(let c): if let c { self.crew = c }; await self.refresh()
            case .rejected(409): await self.refresh()
            case .rejected: self.failed()
            case .offline: self.offline()
            }
        }
    }

    /// Paused in someone's crew: leave it and start your own.
    func startOwn() {
        act { t in
            if case .offline = await IroncueAPI.leaveCrew(t) { self.offline(); return }
            self.leave(end: false); self.crew = nil; self.invite = nil; self.feed = []; self.scores = []; self.liveAvailable = nil
            self.notifySync()
            if case .ok(let i) = await IroncueAPI.createInvite(t, fresh: false) { self.invite = i }
            await self.refresh()
        }
    }

    func removeMember(_ id: String) {
        act { t in
            switch await IroncueAPI.removeMember(t, id: id) {
            case .ok: await self.refresh()
            case .rejected: self.failed()
            case .offline: self.offline()
            }
        }
    }

    func setCrewStatus(_ target: Int?) {
        guard var c = crew else { return }
        let old = c
        if let i = c.members.firstIndex(where: { $0.id == myId }) { c.members[i].target = target; if target == nil { c.members[i].back = false } }
        crew = c
        act { t in
            if case .ok = await IroncueAPI.setCrewStatus(t, target: target) { return }
            self.crew = old
            self.failed()
        }
    }

    /// The week to look back on, when it's time (Sunday evening to Tuesday).
    func weekRecap(now: Int64 = nowMillis()) -> CrewWeekRecap? {
        guard let c = crew, let monday = CrewRecap.week(now: now) else { return nil }
        return CrewRecap.make(sessions: feed.map { .init(userId: $0.userId, startedAt: $0.startedAt, record: $0.records.first) },
                              members: crewOrder(c, myId).map { .init(id: $0.id, target: $0.target) }, weeklyGoal: c.weeklyGoal, monday: monday, since: c.createdAt)
    }

    /// "Send a cheer to everyone". True when the server took it.
    func cheerCrew() async -> Bool {
        guard let t = token else { return false }
        if case .ok = await IroncueAPI.cheerCrew(t) { return true }
        return false
    }

    func setWeeklyGoal(_ goal: Int) {
        guard var c = crew else { return }
        let old = c
        c.weeklyGoal = min(42, max(1, goal))
        crew = c
        act { t in
            if case .ok = await IroncueAPI.setWeeklyGoal(t, goal: c.weeklyGoal) { return }
            self.crew = old
            self.failed()
        }
    }

    private func notifySync() {
        let s = crew?.sync
        if case .some(let old) = lastSync, old == s { return }
        lastSync = .some(s)
        onSyncChanged?(s, crew?.othersLabel(myId))
    }

    /// Synced program: split nil turns it off. The rotation starts on this week's Monday.
    /// Picks the crew's program (everyone starts at week 1), or nil to stop.
    func setCrewProgram(_ programId: String?, daysPerWeek: Int, then: (() -> Void)? = nil) {
        guard crew != nil else { return }
        act { t in
            switch await IroncueAPI.setCrewProgram(t, programId: programId, daysPerWeek: daysPerWeek) {
            case .ok: await self.refresh(); then?()
            case .rejected: self.failed()
            case .offline: self.offline()
            }
        }
    }

    func setSync(split: SyncSplit?, days: Set<Int>) {
        guard crew != nil else { return }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let anchor = f.string(from: SyncedSchedule.mondayOf(Date()))
        act { t in
            switch await IroncueAPI.setSync(t, split: split?.rawValue, days: days.sorted(), anchor: anchor) {
            case .ok: await self.refresh()
            case .rejected: self.failed()
            case .offline: self.offline()
            }
        }
    }

    func postScore(period: String, pct: Double?, lifts: Int, sessions: Int) {
        guard crew != nil, let t = token else { return }
        Task {
            if case .ok = await IroncueAPI.putScore(t, period: period, pct: pct, lifts: lifts, sessions: sessions),
               case .ok(let f) = await IroncueAPI.feed(t) {
                feed = f.0; scores = f.1
            }
        }
    }

    func postSummary(_ s: [String: Any]) {
        guard crew != nil, shareSummaries, let t = token else { return }
        Task { if case .ok = await IroncueAPI.putActivity(t, s) { await refresh() } }
    }

    /// Also removes the workout's public post, so it runs whenever you're signed in (crew or not).
    func deleteSummary(startedAt: Int64) {
        guard let t = token else { return }
        Task { _ = await IroncueAPI.deleteActivity(t, startedAt: startedAt) }
    }

    // MARK: live

    func startLive(title: String, plan: [IroncueAPI.PlanItem], then: @escaping () -> Void) {
        act { t in
            switch await IroncueAPI.startLive(t, title: title, plan: plan) {
            case .ok(let s): self.liveAvailable = s; self.join(s); then()
            case .rejected: self.failed()
            case .offline: self.offline()
            }
        }
    }

    func join(_ s: IroncueAPI.LiveSession, friend: Bool = false, onOpen: (() -> Void)? = nil) {
        guard let t = token else { return }
        if live?.id == s.id, socket != nil { return }
        socket?.cancel(with: .goingAway, reason: nil)
        if friend { defaults.removeObject(forKey: "partnerJoined") } else { defaults.set(s.id, forKey: "partnerJoined") }
        liveIsFriend = friend
        self.onOpen = onOpen
        live = s
        events = []
        online = []
        attempt = 0
        connect(s, t)
    }

    private func connect(_ s: IroncueAPI.LiveSession, _ t: String) {
        let task = URLSession.shared.webSocketTask(with: IroncueAPI.liveSocketRequest(t, id: s.id))
        socket = task
        task.resume()
        receive(task, s, t)
        ping(task)
    }

    private func receive(_ task: URLSessionWebSocketTask, _ s: IroncueAPI.LiveSession, _ t: String) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.socket === task else { return }
                switch result {
                case .success(let msg):
                    self.liveConnected = true
                    self.attempt = 0
                    if let open = self.onOpen { self.onOpen = nil; open() }
                    if case .string(let text) = msg { self.handle(text) }
                    self.receive(task, s, t)
                case .failure:
                    self.dropped(task, s, t)
                }
            }
        }
    }

    private func ping(_ task: URLSessionWebSocketTask) {
        Task { [weak self] in
            while let self, self.socket === task {
                try? await Task.sleep(for: .seconds(20))
                guard self.socket === task else { return }
                task.send(.string("ping")) { _ in }
            }
        }
    }

    private func dropped(_ task: URLSessionWebSocketTask, _ s: IroncueAPI.LiveSession, _ t: String) {
        liveConnected = false
        let code = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        if [401, 404, 410].contains(code) || task.closeCode.rawValue == 4001 {   // session over or not ours
            leave(end: false)
            if liveAvailable?.id == s.id { liveAvailable = nil }
            return
        }
        guard live?.id == s.id else { return }
        let wait = [1.0, 2.0, 5.0, 10.0][min(attempt, 3)]
        attempt += 1
        Task {
            try? await Task.sleep(for: .seconds(wait))
            if self.live?.id == s.id, self.socket === task { self.connect(s, t) }
        }
    }

    private func handle(_ text: String) {
        guard text != "pong", let data = text.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        switch o["type"] as? String {
        case "snapshot":
            events = (o["events"] as? [[String: Any]] ?? []).compactMap(Self.event)
            online = Set(o["online"] as? [String] ?? [])
        case "event":
            if let e = (o["event"] as? [String: Any]).flatMap(Self.event) { events.append(e); if events.count > 3000 { events.removeFirst() } }
        case "presence":
            online = Set(o["online"] as? [String] ?? [])
        default: break
        }
    }

    private static func event(_ o: [String: Any]) -> LiveEvent? {
        guard let type = o["type"] as? String, let user = o["userId"] as? String else { return nil }
        return LiveEvent(
            type: type, userId: user, name: o["name"] as? String ?? "", at: (o["at"] as? NSNumber)?.int64Value ?? 0,
            exercise: o["exercise"] as? String, set: (o["set"] as? NSNumber)?.intValue, weightKg: (o["weightKg"] as? NSNumber)?.doubleValue,
            reps: (o["reps"] as? NSNumber)?.intValue, seconds: (o["seconds"] as? NSNumber)?.intValue, sets: (o["sets"] as? NSNumber)?.intValue,
            emoji: o["emoji"] as? String, to: o["to"] as? String, index: (o["index"] as? NSNumber)?.intValue
        )
    }

    /// Leaves on this phone; `end` also closes the session for both.
    /// Your workout is over (finished or discarded): leave the session. If nobody else is still in it,
    /// close it too, so it doesn't linger and block a new one.
    func leaveAfterWorkout() {
        guard live != nil else { return }
        if liveIsFriend { leave(end: true); return }
        leave(end: !online.contains { $0 != myId })
    }

    func leave(end: Bool) {
        let s = live
        let wasFriend = liveIsFriend
        liveIsFriend = false
        defaults.removeObject(forKey: "partnerJoined")
        let task = socket
        socket = nil
        live = nil
        liveConnected = false
        events = []
        task?.cancel(with: .normalClosure, reason: nil)
        // A friend session: the host ends it (nothing is kept), a guest leaves it.
        if wasFriend { if let s, let t = token { Task { _ = await IroncueAPI.endFriendLive(t, id: s.id) } }; return }
        if end, let s, let t = token { Task { _ = await IroncueAPI.endLive(t, id: s.id); self.liveAvailable = nil } }
    }

    /// You moved on to an exercise (friends doing your workout follow), or skipped one.
    func sendExercise(_ exercise: String, index: Int) { send(["type": "exercise", "exercise": exercise, "index": index]) }
    func sendSkip(_ exercise: String) { send(["type": "skip", "exercise": exercise]) }

    private func send(_ o: [String: Any]) {
        guard let task = socket, let d = try? JSONSerialization.data(withJSONObject: o), let text = String(data: d, encoding: .utf8) else { return }
        task.send(.string(text)) { _ in }
    }

    func sendSet(exercise: String, set: Int, weightKg: Double, reps: Int) {
        send(["type": "set", "exercise": exercise, "set": set, "weightKg": weightKg, "reps": reps])
    }
    func sendUnset(exercise: String, set: Int) { send(["type": "unset", "exercise": exercise, "set": set]) }
    func sendRest(seconds: Int) { send(["type": "rest", "seconds": seconds]) }
    func sendFinish(sets: Int, volumeKg: Double) { send(["type": "finish", "sets": sets, "volumeKg": volumeKg]) }
    /// A cheer for everyone, or (with `to`) a reaction to someone's exercise or set.
    /// It flies up on your screen too, so you see it left. Nil emoji: it couldn't be sent.
    struct SentCheer: Equatable { let id = UUID(); let emoji: String?; let text: String }
    private(set) var sentCheer: SentCheer?
    @ObservationIgnored private var lastCheer = Date.distantPast

    func cheer(_ emoji: String, to: String? = nil, exercise: String? = nil, set: Int? = nil) {
        // Tapping very fast sends one, so cheers can't use up the session's room for sets.
        guard Date().timeIntervalSince(lastCheer) > 0.6 else { return }
        lastCheer = Date()
        guard liveConnected, socket != nil else { sentCheer = SentCheer(emoji: nil, text: tr("Not sent. Reconnecting…")); return }
        let others = crewLive().map(\.progress)
        let who = to != nil ? others.first { $0.userId == to }?.name : others.count == 1 ? others[0].name : nil
        let text = who.map { tr("Sent {0} to {1}", emoji, $0) } ?? tr("Sent {0} to everyone", emoji)
        sentCheer = SentCheer(emoji: emoji, text: text)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        UIAccessibility.post(notification: .announcement, argument: text)
        var m: [String: Any] = ["type": "cheer", "emoji": emoji]
        if let to {
            m["to"] = to
            if let exercise { m["exercise"] = exercise; if let set { m["set"] = set } }
        }
        send(m)
    }

    /// Everyone else in the live session (crew mates, plus anyone who has sent something), with where they are,
    /// and whether they're online.
    func crewLive(now: Date = Date()) -> [(progress: LiveProgress, online: Bool)] {
        guard let session = live else { return [] }
        let ids = ((liveIsFriend ? [] : (crew?.others(myId).map(\.id) ?? [])) + events.map(\.userId) + Array(online))
            .filter { !$0.isEmpty && $0 != myId }
        var seen = Set<String>()
        let marks = events.map { LiveMark(type: $0.type, userId: $0.userId, name: $0.name, at: $0.at, exercise: $0.exercise,
                                          set: $0.set, weightKg: $0.weightKg, reps: $0.reps, seconds: $0.seconds) }
        let plan = session.plan.map { ($0.exercise, $0.sets) }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)
        return ids.filter { seen.insert($0).inserted }.compactMap { id in
            let name = crew?.members.first { $0.id == id }?.name
                ?? events.last { $0.userId == id && !$0.name.isEmpty }?.name
                ?? (id == session.hostId && !session.hostName.isEmpty ? session.hostName : (liveIsFriend ? tr("Friend") : tr("Partner")))
            let p = LiveTracker.progress(marks, userId: id, fallbackName: name,
                                         plan: plan, now: nowMs)
            let on = online.contains(id)
            return (on || p.setsDone > 0 || p.finished) ? (p, on) : nil
        }
    }

    /// The latest cheer from someone else, if it's from the last few seconds: (name, emoji).
    func recentCheer(now: Date = Date()) -> (String, String)? {
        guard let e = events.last(where: { $0.type == "cheer" && $0.userId != myId }), let emoji = e.emoji else { return nil }
        return Int64(now.timeIntervalSince1970 * 1000) - e.at < 6000 ? (e.name, emoji) : nil
    }

    static var deviceName: String { UIDevice.current.model }
}
