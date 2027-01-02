import Foundation
import Security
import RepWiseCore

/// The Ironcue server (api.ironcue.app). Only used once you sign in; the app works fully offline.
enum IroncueAPI {
    #if TEST_TOOLS && targetEnvironment(simulator)
    static let base = URL(string: Gallery.on ? "http://127.0.0.1:8787" : "https://api.ironcue.app")!
    #else
    static let base = URL(string: "https://api.ironcue.app")!
    #endif

    enum Result<T> {
        case ok(T)
        /// The server said no (401 = signed out, 409 = conflict…).
        case rejected(Int)
        /// No connection, or the server couldn't be reached.
        case offline
    }

    struct Session { let token: String; let userId: String; let name: String?; var termsVersion: String? = nil }
    struct CrewSync: Hashable { let split: String; let days: [Int]; let anchor: String; let by: String? }
    /// The Ironcue program a crew follows together.
    struct CrewProgram: Hashable { let id: String; let daysPerWeek: Int; let startedAt: Int64; let by: String? }
    /// `target`, `back`: only for people who chose to show them to the crew.
    struct Member: Hashable, Identifiable { let id: String; let name: String; let since: Int64; var target: Int? = nil; var back = false
        /// Paused (the owner's Pro ended); `keep`: the owner picked them to stay, only the owner sees it.
        var paused = false; var keep = false }
    /// A training partner is a crew of two; with a Pro owner a crew can have up to 6.
    struct Crew: Hashable, Identifiable {
        let id: String; let ownerId: String; let createdAt: Int64
        var weeklyGoal: Int; var sync: CrewSync?
        /// Everyone, you included, oldest member first.
        var members: [Member]; let maxMembers: Int
        var program: CrewProgram? = nil
        /// The owner has Pro (bigger crew): members can follow Pro programs together.
        var ownerPro: Bool = false
        /// During the 7 days' notice: when the crew goes back to 3 active people. `shrunk`: that has happened.
        var shrinkAt: Int64? = nil; var shrunk = false
        /// The people whose workouts count.
        var active: [Member] { members.filter { !$0.paused } }
        func paused(_ me: String?) -> Bool { members.contains { $0.id == me && $0.paused } }

        func others(_ me: String?) -> [Member] { members.filter { $0.id != me } }
        /// "Priya" for a pair, "Priya, Alex and Sam" for a crew.
        func othersLabel(_ me: String?) -> String {
            let names = others(me).map(\.name)
            switch names.count {
            case 0: return ""
            case 1: return names[0]
            default: return tr("{0} and {1}", names.dropLast().joined(separator: ", "), names.last!)
            }
        }
    }
    struct Score: Hashable { let userId: String; let period: String; let pct: Double?; let lifts: Int; let sessions: Int }
    struct Invite: Hashable { let code: String; let expiresAt: Int64; let url: String; let maxMembers: Int; let members: Int }
    enum JoinOutcome { case joined(Crew), invalidCode, ownCrew, alreadyInCrew, crewFull, offline, failed }
    struct FeedExercise: Hashable { let name: String; let sets: Int; let best: String }
    struct FeedItem: Hashable, Identifiable {
        let userId: String, startedAt: Int64, title: String, minutes: Int, sets: Int, volumeKg: Double
        let exercises: [FeedExercise], records: [String]
        /// A run or ride from Apple Health ("cardio"; sport "run" | "ride"): counts toward the crew goal.
        var kind = "workout", sport: String? = nil, distanceKm: Double? = nil
        /// The poster's unit ("kg" / "lb"): weights on the post are shown in it. Older posts: nil.
        var unit: String? = nil
        var cardio: Bool { kind == "cardio" }
        var id: String { "\(userId)-\(startedAt)" }
    }
    struct PlanItem: Hashable { let exercise: String; let sets: Int }
    struct LiveSession: Hashable, Identifiable { let id: String, hostId: String, hostName: String, title: String, plan: [PlanItem], createdAt: Int64 }

    // MARK: auth

    static func signInWithApple(idToken: String, name: String?, device: String) async -> Result<Session> {
        await call("POST", "/v1/auth/apple", nil, ["idToken": idToken, "name": name ?? "", "device": device], parse: session)
    }

    static func signInWithGoogle(idToken: String, device: String) async -> Result<Session> {
        await call("POST", "/v1/auth/google", nil, ["idToken": idToken, "device": device], parse: session)
    }

    private static func session(_ o: [String: Any]) -> Session? {
        let user = o["user"] as? [String: Any]
        guard let token = o["token"] as? String else { return nil }
        return Session(token: token, userId: user?["id"] as? String ?? "", name: user?["name"] as? String,
                       termsVersion: user?["termsVersion"] as? String)
    }

    /// Records on the account that this version of the terms was accepted.
    static func acceptTerms(_ t: String, version: String) async -> Result<Void> {
        await call("PUT", "/v1/me/terms", t, ["version": version]) { _ in () }
    }

    // MARK: backup (same format as Android; the server stores the gzip file as-is)

    struct BackupMeta { let version: Int; let updatedAt: Int64 }
    enum Upload { case saved(Int), conflict }

    /// nil = no backup yet.
    static func backupMeta(_ t: String) async -> Result<BackupMeta?> {
        await call("GET", "/v1/backup/meta", t, nil) { o -> BackupMeta?? in
            guard let b = o["backup"] as? [String: Any] else { return .some(nil) }
            guard let v = (b["version"] as? NSNumber)?.intValue else { return nil }
            return .some(BackupMeta(version: v, updatedAt: (b["updatedAt"] as? NSNumber)?.int64Value ?? 0))
        }
    }

    /// The gzip backup and its version.
    static func downloadBackup(_ t: String) async -> Result<(Int, Data)> {
        var r = URLRequest(url: base.appendingPathComponent("/v1/backup"))
        r.setValue("Bearer \(t)", forHTTPHeaderField: "authorization")
        do {
            let (data, resp) = try await transfer.data(for: r)
            guard let h = resp as? HTTPURLResponse else { return .offline }
            guard (200..<300).contains(h.statusCode) else { return .rejected(h.statusCode) }
            guard let v = (h.value(forHTTPHeaderField: "x-backup-version")).flatMap(Int.init) else { return .rejected(-1) }
            return .ok((v, data))
        } catch {
            return .offline
        }
    }

    static func uploadBackup(_ t: String, base version: Int, gz: Data, device: String) async -> Result<Upload> {
        var r = URLRequest(url: base.appendingPathComponent("/v1/backup"))
        r.httpMethod = "PUT"
        r.setValue("Bearer \(t)", forHTTPHeaderField: "authorization")
        r.setValue("application/gzip", forHTTPHeaderField: "content-type")
        r.setValue(String(version), forHTTPHeaderField: "x-backup-base")
        r.setValue("ios", forHTTPHeaderField: "x-platform")
        r.setValue(String(device.unicodeScalars.filter { (32...126).contains($0.value) }.prefix(60).map(Character.init)), forHTTPHeaderField: "x-device")
        do {
            let (data, resp) = try await transfer.upload(for: r, from: gz)
            guard let h = resp as? HTTPURLResponse else { return .offline }
            let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            switch h.statusCode {
            case 200..<300:
                guard let v = (o["version"] as? NSNumber)?.intValue else { return .rejected(-1) }
                return .ok(.saved(v))
            case 409: return .ok(.conflict)
            default: return .rejected(h.statusCode)
            }
        } catch {
            return .offline
        }
    }

    /// Longer timeouts for backup files.
    private static let transfer: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 60
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    static func me(_ t: String) async -> Result<String> {
        await call("GET", "/v1/me", t, nil) { ($0["user"] as? [String: Any])?["id"] as? String }
    }

    static func signOut(_ t: String) async -> Result<Void> { await call("POST", "/v1/auth/signout", t, [:]) { _ in () } }
    /// `appleCode`: a fresh one-time code, so the server can end the Apple sign-in too.
    static func deleteAccount(_ t: String, appleCode: String?) async -> Result<Void> { await call("DELETE", "/v1/account", t, appleCode.map { ["appleCode": $0] }) { _ in () } }

    /// gift = free days from Ironcue itself: no store, never renews.
    struct ProStatus { let pro: Bool; let expiresAt: Int64?; let gift: Bool }

    /// Pro on the account, checked by the server with the store it was bought in.
    static func proStatus(_ t: String) async -> Result<ProStatus> {
        await call("GET", "/v1/pro", t, nil) { o in ProStatus(pro: o["pro"] as? Bool ?? false, expiresAt: (o["expiresAt"] as? NSNumber)?.int64Value, gift: o["plan"] as? String == "gift") }
    }

    /// Sends an App Store purchase (signed by Apple) to the server, which checks it and links it to the account.
    static func linkApplePurchase(_ t: String, transaction: String) async -> Result<Void> {
        await call("POST", "/v1/pro/apple", t, ["transaction": transaction]) { _ in () }
    }

    // MARK: crew

    private static func crew(_ o: [String: Any]) -> Crew? {
        guard let id = o["id"] as? String, let owner = o["ownerId"] as? String else { return nil }
        var sync: CrewSync?
        if let s = o["sync"] as? [String: Any], let split = s["split"] as? String, let anchor = s["anchor"] as? String {
            sync = CrewSync(split: split, days: (s["days"] as? [NSNumber] ?? []).map(\.intValue), anchor: anchor, by: s["by"] as? String)
        }
        let members = (o["members"] as? [[String: Any]] ?? []).compactMap { m -> Member? in
            guard let mid = m["id"] as? String else { return nil }
            return Member(id: mid, name: m["name"] as? String ?? "", since: (m["since"] as? NSNumber)?.int64Value ?? 0,
                          target: (m["target"] as? NSNumber).map(\.intValue).flatMap { (1...7).contains($0) ? $0 : nil }, back: m["back"] as? Bool ?? false,
                          paused: m["paused"] as? Bool ?? false, keep: m["keep"] as? Bool ?? false)
        }
        var program: CrewProgram?
        if let p = o["program"] as? [String: Any], let pid = p["id"] as? String {
            program = CrewProgram(id: pid, daysPerWeek: (p["daysPerWeek"] as? NSNumber)?.intValue ?? 3,
                                  startedAt: (p["startedAt"] as? NSNumber)?.int64Value ?? 0, by: p["by"] as? String)
        }
        return Crew(id: id, ownerId: owner, createdAt: (o["createdAt"] as? NSNumber)?.int64Value ?? 0,
                    weeklyGoal: (o["weeklyGoal"] as? NSNumber)?.intValue ?? 6, sync: sync,
                    members: members, maxMembers: (o["maxMembers"] as? NSNumber)?.intValue ?? 3, program: program,
                    // Older servers didn't send ownerPro: free crews were 2 then.
                    ownerPro: (o["ownerPro"] as? Bool) ?? (((o["maxMembers"] as? NSNumber)?.intValue ?? 2) > 2),
                    shrinkAt: (o["shrinkAt"] as? NSNumber)?.int64Value, shrunk: o["shrunk"] as? Bool ?? false)
    }

    /// programId nil stops following a program together.
    static func setCrewProgram(_ t: String, programId: String?, daysPerWeek: Int) async -> Result<Void> {
        let body: [String: Any] = programId.map { ["programId": $0, "daysPerWeek": daysPerWeek] } ?? ["programId": NSNull()]
        return await call("PUT", "/v1/crew/program", t, body) { _ in () }
    }

    /// `.ok(nil)` until someone has joined you.
    static func crew(_ t: String) async -> Result<Crew?> {
        await call("GET", "/v1/crew", t, nil) { o -> Crew?? in .some((o["crew"] as? [String: Any]).flatMap(crew)) }
    }

    /// The crew's invite link and code (starts a crew if you don't have one). 409 = the crew is full.
    static func createInvite(_ t: String, fresh: Bool = false) async -> Result<Invite> {
        await call("POST", "/v1/crew/invite", t, ["fresh": fresh]) { o in
            guard let c = o["code"] as? String else { return nil }
            return Invite(code: c, expiresAt: (o["expiresAt"] as? NSNumber)?.int64Value ?? 0, url: o["url"] as? String ?? "",
                          maxMembers: (o["maxMembers"] as? NSNumber)?.intValue ?? 2, members: (o["members"] as? NSNumber)?.intValue ?? 1)
        }
    }

    static func joinCrew(_ t: String, code: String) async -> JoinOutcome {
        guard let (status, o) = await raw("POST", "/v1/crew/join", t, ["code": code]) else { return .offline }
        if (200..<300).contains(status) { return (o["crew"] as? [String: Any]).flatMap(crew).map(JoinOutcome.joined) ?? .failed }
        switch o["error"] as? String {
        case "own_crew": return .ownCrew
        case "already_in_crew": return .alreadyInCrew
        case "crew_full": return .crewFull
        case "invalid_code": return .invalidCode
        default: return .failed
        }
    }

    /// Cheers the whole crew (once a day; the server decides).
    static func cheerCrew(_ t: String) async -> Result<Void> { await call("POST", "/v1/crew/cheer", t, [:]) { _ in () } }
    static func leaveCrew(_ t: String) async -> Result<Void> { await call("POST", "/v1/crew/leave", t, [:]) { _ in () } }

    /// Owner only: who stays active after Pro ended.
    static func keepInCrew(_ t: String, ids: [String]) async -> Result<Crew?> {
        await call("PUT", "/v1/crew/keep", t, ["ids": ids]) { o -> Crew?? in .some((o["crew"] as? [String: Any]).flatMap(crew)) }
    }

    /// Every other phone is signed out; returns how many.
    static func signOutOthers(_ t: String) async -> Result<Int> { await call("POST", "/v1/auth/signout-others", t, [:]) { ($0["ended"] as? NSNumber)?.intValue ?? 0 } }

    /// Owner only.
    static func removeMember(_ t: String, id: String) async -> Result<Void> { await call("DELETE", "/v1/crew/members/\(id)", t, nil) { _ in () } }

    static func setWeeklyGoal(_ t: String, goal: Int) async -> Result<Void> {
        await call("PUT", "/v1/crew/goal", t, ["weeklyGoal": goal]) { _ in () }
    }
    /// Shows the crew your workouts left this week and that you're back after a break; nil hides them.
    static func setCrewStatus(_ t: String, target: Int?) async -> Result<Void> {
        await call("PUT", "/v1/crew/status", t, ["target": target.map { $0 as Any } ?? NSNull()]) { _ in () }
    }

    static func putActivity(_ t: String, _ summary: [String: Any]) async -> Result<Void> {
        await call("PUT", "/v1/activity", t, summary) { _ in () }
    }

    static func deleteActivity(_ t: String, startedAt: Int64) async -> Result<Void> {
        await call("DELETE", "/v1/activity/\(startedAt)", t, nil) { _ in () }
    }

    /// split nil turns syncing off.
    static func setSync(_ t: String, split: String?, days: [Int], anchor: String) async -> Result<Void> {
        let body: [String: Any] = split.map { ["split": $0, "days": days, "anchor": anchor] } ?? ["split": NSNull()]
        return await call("PUT", "/v1/crew/sync", t, body) { _ in () }
    }

    static func putScore(_ t: String, period: String, pct: Double?, lifts: Int, sessions: Int) async -> Result<Void> {
        await call("PUT", "/v1/scores", t, ["period": period, "pct": pct.map { $0 as Any } ?? NSNull(), "lifts": lifts, "sessions": sessions]) { _ in () }
    }

    static func scores(_ o: [String: Any]) -> [Score] {
        (o["scores"] as? [[String: Any]] ?? []).compactMap { s in
            guard let u = s["userId"] as? String, let p = s["period"] as? String else { return nil }
            return Score(userId: u, period: p, pct: (s["pct"] as? NSNumber)?.doubleValue,
                         lifts: (s["lifts"] as? NSNumber)?.intValue ?? 0, sessions: (s["sessions"] as? NSNumber)?.intValue ?? 0)
        }
    }

    static func feed(_ t: String) async -> Result<([FeedItem], [Score])> {
        await call("GET", "/v1/feed", t, nil) { o in
            let items: [FeedItem]? = (o["items"] as? [[String: Any]])?.compactMap { i in
                guard let u = i["userId"] as? String, let s = (i["startedAt"] as? NSNumber)?.int64Value else { return nil }
                return FeedItem(
                    userId: u, startedAt: s, title: i["title"] as? String ?? "",
                    minutes: (i["minutes"] as? NSNumber)?.intValue ?? 0, sets: (i["sets"] as? NSNumber)?.intValue ?? 0,
                    volumeKg: (i["volumeKg"] as? NSNumber)?.doubleValue ?? 0,
                    exercises: (i["exercises"] as? [[String: Any]] ?? []).map {
                        FeedExercise(name: $0["name"] as? String ?? "", sets: ($0["sets"] as? NSNumber)?.intValue ?? 0, best: $0["best"] as? String ?? "")
                    },
                    records: i["records"] as? [String] ?? [],
                    kind: i["kind"] as? String == "cardio" ? "cardio" : "workout",
                    sport: (i["sport"] as? String).flatMap { $0 == "run" || $0 == "ride" ? $0 : nil },
                    distanceKm: ((i["distanceKm"] as? NSNumber)?.doubleValue).flatMap { $0 > 0 && $0.isFinite ? $0 : nil },
                    unit: (i["unit"] as? String).flatMap { $0 == "kg" || $0 == "lb" ? $0 : nil }
                )
            }
            return items.map { ($0, scores(o)) }
        }
    }

    // MARK: live

    private static func live(_ o: [String: Any]) -> LiveSession? {
        guard let id = o["id"] as? String, let host = o["hostId"] as? String else { return nil }
        return LiveSession(
            id: id, hostId: host, hostName: o["hostName"] as? String ?? "", title: o["title"] as? String ?? "",
            plan: (o["plan"] as? [[String: Any]] ?? []).compactMap { p in
                (p["exercise"] as? String).map { PlanItem(exercise: $0, sets: (p["sets"] as? NSNumber)?.intValue ?? 3) }
            },
            createdAt: (o["createdAt"] as? NSNumber)?.int64Value ?? 0
        )
    }

    static func startLive(_ t: String, title: String, plan: [PlanItem]) async -> Result<LiveSession> {
        await call("POST", "/v1/live", t, ["title": title, "plan": plan.map { ["exercise": $0.exercise, "sets": $0.sets] }]) {
            ($0["session"] as? [String: Any]).flatMap(live)
        }
    }

    /// `.ok(nil)` = no open session.
    static func currentLive(_ t: String) async -> Result<LiveSession?> {
        await call("GET", "/v1/live/current", t, nil) { o -> LiveSession?? in
            .some((o["session"] as? [String: Any]).flatMap(live))
        }
    }

    static func endLive(_ t: String, id: String) async -> Result<Void> { await call("POST", "/v1/live/\(id)/end", t, [:]) { _ in () } }

    // MARK: training now with friends

    struct FriendSettings: Hashable { var visibility: String; var notify: Bool; var closeAuto: Bool = false }
    /// `at`: when they asked (server time, ms).
    /// `quiet`: arrived without an alert (you said no several times lately, or "don't ask again").
    struct FriendRequest: Hashable, Identifiable { let userId: String, name: String; var status: String; var at: Int64 = 0; var quiet = false; var id: String { userId } }
    /// `status`: nil, "pending", "accepted" or "quiet" (not taking anyone right now). `invited`: the host invited you.
    struct FriendLive: Hashable { let session: LiveSession; let status: String?; var invited = false }
    /// Someone you said "don't ask again" to (Privacy, to turn back on).
    struct NotAsking: Hashable, Identifiable { let userId: String, name: String; let since: Int64; var id: String { userId } }
    struct Friend: Hashable, Identifiable { let id: String, name: String, username: String?; var close: Bool; let crew: Bool; let live: FriendLive? }
    struct MySession: Hashable { let session: LiveSession; var requests: [FriendRequest] }
    struct FriendsPage: Hashable { let settings: FriendSettings; let friends: [Friend]; let mine: MySession?; var notAsking: [NotAsking] = [] }
    struct FriendSessionView: Hashable { let session: LiveSession; let role: String; let status: String?; let requests: [FriendRequest] }

    static func validId(_ s: String) -> Bool { s.range(of: "^[0-9a-f-]{36}$", options: .regularExpression) != nil }
    private static func visibility(_ v: Any?) -> String { (v as? String).flatMap { $0 == "all" || $0 == "close" ? $0 : nil } ?? "nobody" }
    private static func requests(_ v: Any?) -> [FriendRequest] {
        (v as? [[String: Any]] ?? []).compactMap { r in
            guard let id = r["userId"] as? String, validId(id) else { return nil }
            return FriendRequest(userId: id, name: String((r["name"] as? String ?? "").prefix(60)), status: r["status"] as? String ?? "",
                                 at: (r["at"] as? NSNumber)?.int64Value ?? 0, quiet: r["quiet"] as? Bool ?? false)
        }
    }

    static func friends(_ t: String) async -> Result<FriendsPage> {
        await call("GET", "/v1/friends", t, nil) { o in
            let st = o["settings"] as? [String: Any]
            let friends: [Friend] = (o["friends"] as? [[String: Any]] ?? []).compactMap { f in
                guard let id = f["id"] as? String, validId(id) else { return nil }
                let username = (f["username"] as? String).flatMap { $0.range(of: "^[a-z0-9_.]{3,20}$", options: .regularExpression) != nil ? $0 : nil }
                let l = (f["live"] as? [String: Any]).flatMap { lo in live(lo).map { FriendLive(session: $0, status: lo["status"] as? String, invited: lo["invited"] as? Bool ?? false) } }
                return Friend(id: id, name: String((f["name"] as? String ?? "").prefix(60)), username: username,
                              close: f["close"] as? Bool ?? false, crew: f["crew"] as? Bool ?? false, live: l)
            }
            let mine = (o["mine"] as? [String: Any]).flatMap { m in live(m).map { MySession(session: $0, requests: requests(m["requests"])) } }
            return FriendsPage(settings: FriendSettings(visibility: visibility(st?["visibility"]), notify: st?["notify"] as? Bool ?? false,
                                                        closeAuto: st?["closeAuto"] as? Bool ?? false),
                               friends: friends, mine: mine,
                               notAsking: (o["notAsking"] as? [[String: Any]] ?? []).compactMap { n in
                                   guard let id = n["userId"] as? String, validId(id) else { return nil }
                                   return NotAsking(userId: id, name: String((n["name"] as? String ?? "").prefix(60)), since: (n["since"] as? NSNumber)?.int64Value ?? 0)
                               })
        }
    }
    static func setFriendSettings(_ t: String, visibility v: String? = nil, notify: Bool? = nil, closeAuto: Bool? = nil) async -> Result<Void> {
        var b: [String: Any] = [:]
        if let v { b["visibility"] = visibility(v) }
        if let notify { b["notify"] = notify }
        if let closeAuto { b["closeAuto"] = closeAuto }
        return await call("PUT", "/v1/friends/settings", t, b) { _ in () }
    }
    static func setCloseFriend(_ t: String, userId: String, close: Bool) async -> Result<Void> {
        guard validId(userId) else { return .rejected(400) }
        return await call("PUT", "/v1/friends/close", t, ["userId": userId, "close": close]) { _ in () }
    }
    /// `.ok(nil)` = you're hidden (nobody can see you train).
    /// `invite`: start it to invite people (made even when you're hidden; then only invitees see it).
    static func startFriendLive(_ t: String, title: String, plan: [PlanItem], invite: Bool = false) async -> Result<LiveSession?> {
        var b: [String: Any] = ["title": title, "plan": plan.map { ["exercise": $0.exercise, "sets": $0.sets] }]
        if invite { b["invite"] = true }
        return await call("POST", "/v1/friends/live", t, b) { o -> LiveSession?? in
            .some((o["session"] as? [String: Any]).flatMap(live))
        }
    }
    static func friendSession(_ t: String, id: String) async -> Result<FriendSessionView> {
        guard validId(id) else { return .rejected(404) }
        return await call("GET", "/v1/friends/live/\(id)", t, nil) { o in
            (o["session"] as? [String: Any]).flatMap(live).map {
                FriendSessionView(session: $0, role: o["role"] as? String ?? "", status: o["status"] as? String, requests: requests(o["requests"]))
            }
        }
    }
    /// "pending", "accepted" or "quiet" (they aren't taking anyone right now); rejected(409) = full.
    static func askToJoin(_ t: String, id: String) async -> Result<String> {
        guard validId(id) else { return .rejected(404) }
        return await call("POST", "/v1/friends/live/\(id)/join", t, [:]) { $0["status"] as? String }
    }
    /// Accept (also after a no: "Let in") or decline; `undo` takes back a no (they're waiting again).
    /// `never`: "No, and don't ask me again" (until you turn them back on in Privacy).
    static func answerJoin(_ t: String, id: String, userId: String, accept: Bool, undo: Bool = false, never: Bool = false) async -> Result<Void> {
        guard validId(id), validId(userId) else { return .rejected(400) }
        let body: [String: Any] = undo ? ["userId": userId, "undo": true] : ["userId": userId, "accept": accept, "never": !accept && never]
        return await call("POST", "/v1/friends/live/\(id)/answer", t, body) { _ in () }
    }
    /// Invite friends to the workout you're doing (they join without asking). Returns how many were invited.
    static func inviteToLive(_ t: String, id: String, userIds: [String]) async -> Result<Int> {
        let ids = Array(Set(userIds.filter(validId))).prefix(5)
        guard validId(id), !ids.isEmpty else { return .rejected(400) }
        return await call("POST", "/v1/friends/live/\(id)/invite", t, ["userIds": Array(ids)]) { ($0["invited"] as? NSNumber)?.intValue }
    }
    /// Turn someone you said "don't ask again" to back on.
    static func askAgain(_ t: String, userId: String) async -> Result<Void> {
        guard validId(userId) else { return .rejected(400) }
        return await call("PUT", "/v1/friends/ask-again", t, ["userId": userId]) { _ in () }
    }
    /// The host ends the session; a guest leaves (or takes back a request).
    static func endFriendLive(_ t: String, id: String) async -> Result<Void> {
        guard validId(id) else { return .rejected(404) }
        return await call("POST", "/v1/friends/live/\(id)/end", t, [:]) { _ in () }
    }
    static func savePushToken(_ t: String, token: String, tz: String) async -> Result<Void> {
        await call("POST", "/v1/push/token", t, ["token": token, "platform": "ios", "tz": tz]) { _ in () }
    }
    static func deletePushToken(_ t: String, token: String) async -> Result<Void> {
        await call("POST", "/v1/push/token/delete", t, ["token": token]) { _ in () }
    }

    static func liveSocketRequest(_ t: String, id: String) -> URLRequest {
        var c = URLComponents(url: base.appendingPathComponent("/v1/live/\(id)/ws"), resolvingAgainstBaseURL: false)!
        c.scheme = "wss"
        var r = URLRequest(url: c.url!)
        r.setValue("Bearer \(t)", forHTTPHeaderField: "authorization")
        return r
    }

    // MARK: plumbing

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    private static func call<T>(_ method: String, _ path: String, _ token: String?, _ body: [String: Any]?,
                                parse: ([String: Any]) -> T?) async -> Result<T> {
        guard let (code, o) = await raw(method, path, token, body) else { return .offline }
        guard (200..<300).contains(code) else { return .rejected(code) }
        guard let v = parse(o) else { return .rejected(-1) }
        return .ok(v)
    }

    /// Status code and JSON body, or nil when offline.
    private static func raw(_ method: String, _ path: String, _ token: String?, _ body: [String: Any]?) async -> (Int, [String: Any])? {
        var r = URLRequest(url: base.appendingPathComponent(path))
        r.httpMethod = method
        r.setValue("application/json", forHTTPHeaderField: "accept")
        if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "authorization") }
        if let body {
            r.setValue("application/json", forHTTPHeaderField: "content-type")
            r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        do {
            let (data, resp) = try await session.data(for: r)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            return (code, (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:])
        } catch {
            return nil
        }
    }
}

/// The sign-in session lives in the Keychain (this device only, not in backups).
enum SessionKeychain {
    private static let service = "app.ironcue.session"

    static var token: String? {
        get { read("token") }
        set { write("token", newValue) }
    }

    static var userId: String? {
        get { read("userId") }
        set { write("userId", newValue) }
    }

    private static func read(_ account: String) -> String? {
        #if TEST_TOOLS && targetEnvironment(simulator)
        if Gallery.on { return UserDefaults.standard.string(forKey: account == "token" ? "galleryToken" : "galleryUser") }
        #endif
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    private static func write(_ account: String, _ value: String?) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
        guard let value, let d = value.data(using: .utf8) else { return }
        var add = q
        add[kSecValueData as String] = d
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}
