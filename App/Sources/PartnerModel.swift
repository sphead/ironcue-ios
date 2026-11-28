import Foundation
import Observation
import UIKit
import RepWiseCore

/// Something that happened in a live session, from either person.
struct LiveEvent: Hashable {
    let type: String, userId: String, name: String, at: Int64
    var exercise: String?, set: Int?, weightKg: Double?, reps: Int?, seconds: Int?, sets: Int?, emoji: String?
}

/// Partner mode on this iPhone: linking, the shared feed and couple goal, and live "train together"
/// sessions over a WebSocket that reconnects on its own.
@MainActor
@Observable
final class PartnerModel {
    static let cheers = ["🔥", "💪", "👏", "😅", "⏱️"]

    private(set) var signedIn = SessionKeychain.token != nil
    private(set) var myId: String? = SessionKeychain.userId
    private(set) var partner: IroncueAPI.Partner?
    private(set) var invite: IroncueAPI.Invite?
    private(set) var feed: [IroncueAPI.FeedItem] = []
    private(set) var scores: [IroncueAPI.Score] = []
    /// Tells the app model when the synced program changes (it re-plans today's workout).
    var onSyncChanged: ((IroncueAPI.PairSync?, String?) -> Void)?
    private var lastSync: IroncueAPI.PairSync?? = .none
    private(set) var liveAvailable: IroncueAPI.LiveSession?
    private(set) var busy = false
    var message: String?

    // Live session
    private(set) var live: IroncueAPI.LiveSession?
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
        signedIn = false; myId = nil; partner = nil; invite = nil; feed = []; scores = []; liveAvailable = nil; message = nil
        notifySync()
    }

    // MARK: loading

    func refresh() async {
        guard let t = token else { signedIn = false; return }
        signedIn = true
        if myId == nil, case .ok(let id) = await IroncueAPI.me(t) { myId = id; SessionKeychain.userId = id }
        switch await IroncueAPI.partners(t) {
        case .ok(let list):
            partner = list.first
            if partner != nil { invite = nil }
        case .rejected(401):
            message = tr("Sign in again to use partner mode.")
            return
        case .rejected: break
        case .offline:
            message = tr("No connection. Partner updates will show when you're back online.")
            return
        }
        notifySync()
        guard partner != nil else { feed = []; scores = []; liveAvailable = nil; return }
        if case .ok(let f) = await IroncueAPI.feed(t) { feed = f.0; scores = f.1 }
        if case .ok(let cur) = await IroncueAPI.currentLive(t) {
            liveAvailable = cur
            if let cur, live == nil, defaults.string(forKey: "partnerJoined") == cur.id { join(cur) }
            if cur == nil, live != nil { leave(end: false) }
        }
    }

    /// While the app is open: look for a partner's new session every 30 s.
    func startPolling() {
        guard poller == nil, token != nil else { return }
        poller = Task { [weak self] in
            while !Task.isCancelled {
                if let self, self.partner != nil, let t = self.token, case .ok(let cur) = await IroncueAPI.currentLive(t) {
                    self.liveAvailable = cur
                }
                try? await Task.sleep(for: .seconds(30))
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

    func createInvite() {
        act { t in
            switch await IroncueAPI.createInvite(t) {
            case .ok(let i): self.invite = i
            case .rejected(409): await self.refresh()
            case .rejected: self.failed()
            case .offline: self.offline()
            }
        }
    }

    func accept(code: String) {
        act { t in
            switch await IroncueAPI.acceptInvite(t, code: code.trimmingCharacters(in: .whitespaces)) {
            case .ok(let p): self.partner = p; self.invite = nil; await self.refresh()
            case .rejected(409): self.message = tr("One of you is already linked with a partner. Unlink first, then try again.")
            case .rejected: self.message = tr("That code didn't work. Check it, or ask your partner for a new one (codes last 24 hours).")
            case .offline: self.offline()
            }
        }
    }

    func unlink() {
        guard let p = partner else { return }
        act { t in
            switch await IroncueAPI.unlink(t, partnerId: p.id) {
            case .ok: self.leave(end: false); self.partner = nil; self.feed = []; self.scores = []; self.liveAvailable = nil; self.notifySync()
            case .rejected: self.failed()
            case .offline: self.offline()
            }
        }
    }

    func setWeeklyGoal(_ goal: Int) {
        guard var p = partner else { return }
        let old = p
        p.weeklyGoal = min(28, max(1, goal))
        partner = p
        act { t in
            if case .ok = await IroncueAPI.setWeeklyGoal(t, partnerId: p.id, goal: p.weeklyGoal) { return }
            self.partner = old
            self.failed()
        }
    }

    private func notifySync() {
        let s = partner?.sync
        if case .some(let old) = lastSync, old == s { return }
        lastSync = .some(s)
        onSyncChanged?(s, partner?.name)
    }

    /// Synced program: split nil turns it off. The rotation starts on this week's Monday.
    func setSync(split: SyncSplit?, days: Set<Int>) {
        guard let p = partner else { return }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let anchor = f.string(from: SyncedSchedule.mondayOf(Date()))
        act { t in
            switch await IroncueAPI.setSync(t, partnerId: p.id, split: split?.rawValue, days: days.sorted(), anchor: anchor) {
            case .ok: await self.refresh()
            case .rejected: self.failed()
            case .offline: self.offline()
            }
        }
    }

    func postScore(period: String, pct: Double?, lifts: Int, sessions: Int) {
        guard partner != nil, let t = token else { return }
        Task {
            if case .ok = await IroncueAPI.putScore(t, period: period, pct: pct, lifts: lifts, sessions: sessions),
               case .ok(let f) = await IroncueAPI.feed(t) {
                feed = f.0; scores = f.1
            }
        }
    }

    func postSummary(_ s: [String: Any]) {
        guard partner != nil, let t = token else { return }
        Task { if case .ok = await IroncueAPI.putActivity(t, s) { await refresh() } }
    }

    func deleteSummary(startedAt: Int64) {
        guard partner != nil, let t = token else { return }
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

    func join(_ s: IroncueAPI.LiveSession) {
        guard let t = token else { return }
        if live?.id == s.id, socket != nil { return }
        socket?.cancel(with: .goingAway, reason: nil)
        defaults.set(s.id, forKey: "partnerJoined")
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
        if [401, 404, 410].contains(code) { leave(end: false); return }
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
            emoji: o["emoji"] as? String
        )
    }

    /// Leaves on this phone; `end` also closes the session for both.
    func leave(end: Bool) {
        let s = live
        defaults.removeObject(forKey: "partnerJoined")
        let task = socket
        socket = nil
        live = nil
        liveConnected = false
        events = []
        task?.cancel(with: .normalClosure, reason: nil)
        if end, let s, let t = token { Task { _ = await IroncueAPI.endLive(t, id: s.id); self.liveAvailable = nil } }
    }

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
    func cheer(_ emoji: String) { send(["type": "cheer", "emoji": emoji]) }

    /// Your partner's progress in the live session.
    struct PartnerLive { let name: String; let online: Bool; let setsDone: Int; let last: String?; let finished: Bool; let restLeft: Int? }

    func partnerLive(now: Date = Date()) -> PartnerLive? {
        guard live != nil, let p = partner else { return nil }
        var done = Set<String>()
        var last: String?
        var finished = false
        var restUntil: Int64?
        for e in events where e.userId == p.id {
            switch e.type {
            case "set":
                done.insert("\(e.exercise ?? "")#\(e.set ?? 0)")
                let load = (e.weightKg ?? 0) > 0 ? "\(Units.w(e.weightKg!)) × \(e.reps ?? 0)" : tr("{0} reps", e.reps ?? 0)
                last = tr("{0} set {1} ✓ {2}", tr(e.exercise ?? ""), e.set ?? 0, load)
            case "unset": done.remove("\(e.exercise ?? "")#\(e.set ?? 0)")
            case "rest": restUntil = e.at + Int64(e.seconds ?? 0) * 1000
            case "finish": finished = true
            default: break
            }
        }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)
        let rest = restUntil.map { Int(($0 - nowMs) / 1000) }.flatMap { $0 > 0 ? $0 : nil }
        return PartnerLive(name: p.name, online: online.contains(p.id), setsDone: done.count, last: last, finished: finished, restLeft: rest)
    }

    func recentCheer(now: Date = Date()) -> String? {
        guard let p = partner, let e = events.last(where: { $0.type == "cheer" && $0.userId == p.id }) else { return nil }
        return Int64(now.timeIntervalSince1970 * 1000) - e.at < 6000 ? e.emoji : nil
    }

    static var deviceName: String { UIDevice.current.model }
}
