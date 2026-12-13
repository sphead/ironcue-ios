import Foundation
import Observation
import RepWiseCore

/// Training now with friends: who can see you, close friends, your session while you train, and requests to join
/// (sent and received). The live channel itself is the crew's `PartnerModel` socket.
@MainActor
@Observable
final class FriendsModel {
    private(set) var loaded = false
    private(set) var settings = IroncueAPI.FriendSettings(visibility: "nobody", notify: false)
    private(set) var friends: [IroncueAPI.Friend] = []
    /// Your own session while you train (friends may ask to join).
    private(set) var mine: IroncueAPI.MySession?
    /// Hide this workout from friends (cleared when it ends).
    private(set) var invisible = UserDefaults.standard.bool(forKey: "friendsInvisible")
    /// Requests you sent: session id → "pending" | "accepted" | "quiet" (they aren't taking anyone right now).
    private(set) var asked: [String: String] = [:]
    var message: String?
    /// Opened from a notification: the Friends screen offers this session.
    var openSession: String?
    var showFriends = false
    var showRequests = false
    /// Requests whose banner you closed (they still wait on the Requests screen).
    private(set) var hidden: Set<String> = []
    /// The last person you said no to, for "Undo" (cleared after `undoSeconds`).
    private(set) var lastNo: IroncueAPI.FriendRequest?
    private(set) var lastNoAt: Date?
    static let undoSeconds = 10
    /// People you said "don't ask again" to (Privacy).
    private(set) var notAsking: [IroncueAPI.NotAsking] = []

    @ObservationIgnored private let partner: PartnerModel
    @ObservationIgnored private var poller: Task<Void, Never>?
    private var token: String? { SessionKeychain.token }

    init(partner: PartnerModel) { self.partner = partner }

    var pendingRequests: [IroncueAPI.FriendRequest] { mine?.requests.filter { $0.status == "pending" } ?? [] }
    var trainingNow: [IroncueAPI.Friend] { friends.filter { $0.live != nil } }
    /// Waiting requests whose banner is still showing.
    var bannerRequests: [IroncueAPI.FriendRequest] { pendingRequests.filter { !hidden.contains($0.userId) } }
    /// People you said no to in this workout ("Let in" still works).
    var declinedRequests: [IroncueAPI.FriendRequest] { mine?.requests.filter { $0.status == "declined" } ?? [] }

    func refresh() async {
        guard let t = token else { reset(); return }
        switch await IroncueAPI.friends(t) {
        case .ok(let p):
            loaded = true; settings = p.settings; friends = p.friends; mine = p.mine; message = nil; notAsking = p.notAsking
            for f in p.friends { if let l = f.live, let st = l.status { asked[l.session.id] = st } }
            // A close friend came in without asking: open the live channel for them.
            if let m = p.mine, m.requests.contains(where: { $0.status == "accepted" }), partner.live == nil {
                partner.join(m.session, friend: true, onOpen: {})
            }
        case .offline: message = tr("No connection. Try again when you're online.")
        case .rejected: break
        }
    }

    func setVisibility(_ v: String) {
        guard let t = token else { return }
        Task {
            if case .ok = await IroncueAPI.setFriendSettings(t, visibility: v) {
                settings.visibility = v
                if v == "nobody" { endMine() }
            }
        }
    }

    func setNotify(_ on: Bool) {
        guard let t = token else { return }
        Task { if case .ok = await IroncueAPI.setFriendSettings(t, notify: on) { settings.notify = on } }
    }

    func setCloseAuto(_ on: Bool) {
        guard let t = token else { return }
        Task { if case .ok = await IroncueAPI.setFriendSettings(t, closeAuto: on) { settings.closeAuto = on } }
    }

    func setClose(_ id: String, _ close: Bool) {
        guard let t = token else { return }
        Task {
            if case .ok = await IroncueAPI.setCloseFriend(t, userId: id, close: close),
               let i = friends.firstIndex(where: { $0.id == id }) { friends[i].close = close }
        }
    }

    /// "Go invisible" for this workout: friends can't see it (your session ends if one is open).
    func setInvisible(_ on: Bool) {
        invisible = on
        UserDefaults.standard.set(on, forKey: "friendsInvisible")
        if on { endMine() }
    }

    /// A workout started: open your session if friends may see you (not when hidden, invisible or already live).
    func workoutStarted(title: String, plan: [IroncueAPI.PlanItem]) async {
        guard let t = token else { return }
        if !loaded { await refresh() }
        guard settings.visibility != "nobody", !invisible, partner.live == nil, mine == nil else { return }
        if case .ok(let s?) = await IroncueAPI.startFriendLive(t, title: title, plan: plan) {
            mine = IroncueAPI.MySession(session: s, requests: [])
            startPolling()
        }
    }

    /// The workout finished or was discarded: your session ends, and "invisible" resets for next time.
    func workoutEnded() {
        invisible = false
        UserDefaults.standard.set(false, forKey: "friendsInvisible")
        endMine()
        asked = [:]; hidden = []; lastNo = nil; lastNoAt = nil
    }

    private func endMine() {
        guard let m = mine else { return }
        mine = nil
        poller?.cancel(); poller = nil
        if partner.live?.id == m.session.id { partner.leave(end: true) }
        else if let t = token { Task { _ = await IroncueAPI.endFriendLive(t, id: m.session.id) } }
    }

    /// Ask to join; `onAccepted` runs once they say yes (checked every few seconds while waiting).
    func ask(_ s: IroncueAPI.LiveSession, onAccepted: @escaping (IroncueAPI.LiveSession) -> Void) {
        guard let t = token else { return }
        Task {
            switch await IroncueAPI.askToJoin(t, id: s.id) {
            case .ok(let status):
                asked[s.id] = status
                if status == "accepted" { onAccepted(s) } else { await waitForAnswer(s, t, onAccepted) }
            case .rejected(let code):
                asked[s.id] = nil
                message = code == 404 ? tr("They aren't training any more.") : tr("Their workout is full right now.")
            case .offline: message = tr("No connection. Try again when you're online.")
            }
        }
    }

    private func waitForAnswer(_ s: IroncueAPI.LiveSession, _ t: String, _ onAccepted: @escaping (IroncueAPI.LiveSession) -> Void) async {
        for _ in 0..<120 {   // about 10 minutes
            try? await Task.sleep(for: .seconds(5))
            guard asked[s.id] == "pending" || asked[s.id] == "quiet" else { return }
            switch await IroncueAPI.friendSession(t, id: s.id) {
            case .ok(let v):
                if v.status == "accepted" { asked[s.id] = "accepted"; onAccepted(v.session); return }
                // Not taking anyone right now: keep listening, they can still let you in. You're never told "no".
                if let st = v.status, st == "pending" || st == "quiet" { asked[s.id] = st }
            case .rejected(404):
                asked[s.id] = nil; message = tr("They aren't training any more."); return
            default: break
            }
        }
    }

    func cancelAsk(_ id: String) {
        asked[id] = nil
        guard let t = token else { return }
        Task { _ = await IroncueAPI.endFriendLive(t, id: id) }
    }

    /// Host: accept (also someone you said no to: "Let in") or say no. Accepting opens the live channel; `onOpen`
    /// runs when it's connected. Saying no can be undone for a few seconds (`undoNo`).
    func answer(_ userId: String, accept: Bool, never: Bool = false, onOpen: @escaping () -> Void) {
        guard let t = token, let m = mine, let before = m.requests.first(where: { $0.userId == userId }) else { return }
        Task {
            switch await IroncueAPI.answerJoin(t, id: m.session.id, userId: userId, accept: accept, never: never) {
            case .ok:
                setStatus(userId, accept ? "accepted" : "declined")
                if accept {
                    lastNo = nil
                    if partner.live?.id != m.session.id { partner.join(m.session, friend: true, onOpen: onOpen) }
                } else {
                    lastNo = before
                    let at = Date()
                    lastNoAt = at
                    if never { await refresh() }
                    Task { try? await Task.sleep(for: .seconds(Self.undoSeconds)); if lastNoAt == at { lastNo = nil; lastNoAt = nil } }
                }
            case .rejected:
                message = accept && before.status == "declined" ? tr("Your workout is full (5 friends at most).") : nil
                await refresh()
            case .offline: message = tr("No connection. Try again when you're online.")
            }
        }
    }

    /// Take back a no: they're waiting again.
    func undoNo(_ userId: String) {
        guard let t = token, let m = mine else { return }
        lastNo = nil; lastNoAt = nil
        Task {
            if case .ok = await IroncueAPI.answerJoin(t, id: m.session.id, userId: userId, accept: false, undo: true) {
                setStatus(userId, "pending")
                hidden.remove(userId)
                await refresh()
            }
        }
    }

    /// Privacy: turn someone you said "don't ask again" to back on.
    func askAgain(_ userId: String) {
        guard let t = token else { return }
        Task { if case .ok = await IroncueAPI.askAgain(t, userId: userId) { notAsking.removeAll { $0.userId == userId } } }
    }

    /// Invite friends to the workout you're doing (it opens a session for them if there isn't one, even when you're
    /// hidden from everyone else). They join without asking.
    func invite(_ userIds: [String], title: String, plan: [IroncueAPI.PlanItem]) async {
        guard let t = token, !userIds.isEmpty else { return }
        if mine == nil {
            guard case .ok(let s?) = await IroncueAPI.startFriendLive(t, title: title, plan: plan, invite: true) else {
                message = tr("Couldn't send the invite. Try again."); return
            }
            mine = IroncueAPI.MySession(session: s, requests: [])
            startPolling()
        }
        guard let m = mine else { return }
        switch await IroncueAPI.inviteToLive(t, id: m.session.id, userIds: userIds) {
        case .ok: message = nil
        case .offline: message = tr("No connection. Try again when you're online.")
        case .rejected: message = tr("Couldn't send the invite. Try again.")
        }
    }

    /// Close a request's banner: it keeps waiting on the Requests screen.
    func hideRequest(_ userId: String) { hidden.insert(userId) }

    private func setStatus(_ userId: String, _ status: String) {
        if let i = mine?.requests.firstIndex(where: { $0.userId == userId }) { mine?.requests[i].status = status }
    }

    private func startPolling() {
        guard poller == nil else { return }
        poller = Task { [weak self] in
            while let self, self.mine != nil, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                await self.refresh()
            }
        }
    }

    func reset() {
        poller?.cancel(); poller = nil
        loaded = false; friends = []; mine = nil; asked = [:]; message = nil; hidden = []; lastNo = nil; lastNoAt = nil; notAsking = []
        settings = IroncueAPI.FriendSettings(visibility: "nobody", notify: false)
    }
}
