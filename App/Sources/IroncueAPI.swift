import Foundation
import Security

/// The Ironcue server (api.ironcue.app). Only used once you sign in; the app works fully offline.
enum IroncueAPI {
    static let base = URL(string: "https://api.ironcue.app")!

    enum Result<T> {
        case ok(T)
        /// The server said no (401 = signed out, 409 = conflict…).
        case rejected(Int)
        /// No connection, or the server couldn't be reached.
        case offline
    }

    struct Session { let token: String; let userId: String; let name: String? }
    struct PairSync: Hashable { let split: String; let days: [Int]; let anchor: String; let by: String? }
    struct Partner: Hashable, Identifiable { let id: String; let name: String; let since: Int64; var weeklyGoal: Int; var sync: PairSync? = nil }
    struct Score: Hashable { let userId: String; let period: String; let pct: Double?; let lifts: Int; let sessions: Int }
    struct Invite: Hashable { let code: String; let expiresAt: Int64 }
    struct FeedExercise: Hashable { let name: String; let sets: Int; let best: String }
    struct FeedItem: Hashable, Identifiable {
        let userId: String, startedAt: Int64, title: String, minutes: Int, sets: Int, volumeKg: Double
        let exercises: [FeedExercise], records: [String]
        var id: String { "\(userId)-\(startedAt)" }
    }
    struct PlanItem: Hashable { let exercise: String; let sets: Int }
    struct LiveSession: Hashable, Identifiable { let id: String, hostId: String, hostName: String, title: String, plan: [PlanItem], createdAt: Int64 }

    // MARK: auth

    static func signInWithApple(idToken: String, name: String?, device: String) async -> Result<Session> {
        await call("POST", "/v1/auth/apple", nil, ["idToken": idToken, "name": name ?? "", "device": device]) { o in
            let user = o["user"] as? [String: Any]
            guard let token = o["token"] as? String else { return nil }
            return Session(token: token, userId: user?["id"] as? String ?? "", name: user?["name"] as? String)
        }
    }

    static func me(_ t: String) async -> Result<String> {
        await call("GET", "/v1/me", t, nil) { ($0["user"] as? [String: Any])?["id"] as? String }
    }

    static func signOut(_ t: String) async -> Result<Void> { await call("POST", "/v1/auth/signout", t, [:]) { _ in () } }
    static func deleteAccount(_ t: String) async -> Result<Void> { await call("DELETE", "/v1/account", t, nil) { _ in () } }

    struct ProStatus { let pro: Bool; let expiresAt: Int64? }

    /// Pro on the account, checked by the server with the store it was bought in.
    static func proStatus(_ t: String) async -> Result<ProStatus> {
        await call("GET", "/v1/pro", t, nil) { o in ProStatus(pro: o["pro"] as? Bool ?? false, expiresAt: (o["expiresAt"] as? NSNumber)?.int64Value) }
    }

    // MARK: partners

    private static func partner(_ o: [String: Any]) -> Partner? {
        guard let id = o["id"] as? String else { return nil }
        var sync: PairSync?
        if let s = o["sync"] as? [String: Any], let split = s["split"] as? String, let anchor = s["anchor"] as? String {
            sync = PairSync(split: split, days: (s["days"] as? [NSNumber] ?? []).map(\.intValue), anchor: anchor, by: s["by"] as? String)
        }
        return Partner(id: id, name: o["name"] as? String ?? "", since: (o["since"] as? NSNumber)?.int64Value ?? 0,
                       weeklyGoal: (o["weeklyGoal"] as? NSNumber)?.intValue ?? 6, sync: sync)
    }

    static func partners(_ t: String) async -> Result<[Partner]> {
        await call("GET", "/v1/partners", t, nil) { ($0["partners"] as? [[String: Any]])?.compactMap(partner) }
    }

    static func createInvite(_ t: String) async -> Result<Invite> {
        await call("POST", "/v1/partners/invite", t, [:]) { o in
            guard let c = o["code"] as? String else { return nil }
            return Invite(code: c, expiresAt: (o["expiresAt"] as? NSNumber)?.int64Value ?? 0)
        }
    }

    static func acceptInvite(_ t: String, code: String) async -> Result<Partner> {
        await call("POST", "/v1/partners/accept", t, ["code": code]) { ($0["partner"] as? [String: Any]).flatMap(partner) }
    }

    static func unlink(_ t: String, partnerId: String) async -> Result<Void> {
        await call("DELETE", "/v1/partners/\(partnerId)", t, nil) { _ in () }
    }

    static func setWeeklyGoal(_ t: String, partnerId: String, goal: Int) async -> Result<Void> {
        await call("PUT", "/v1/partners/\(partnerId)/goal", t, ["weeklyGoal": goal]) { _ in () }
    }

    static func putActivity(_ t: String, _ summary: [String: Any]) async -> Result<Void> {
        await call("PUT", "/v1/activity", t, summary) { _ in () }
    }

    static func deleteActivity(_ t: String, startedAt: Int64) async -> Result<Void> {
        await call("DELETE", "/v1/activity/\(startedAt)", t, nil) { _ in () }
    }

    /// split nil turns syncing off.
    static func setSync(_ t: String, partnerId: String, split: String?, days: [Int], anchor: String) async -> Result<Void> {
        let body: [String: Any] = split.map { ["split": $0, "days": days, "anchor": anchor] } ?? ["split": NSNull()]
        return await call("PUT", "/v1/partners/\(partnerId)/sync", t, body) { _ in () }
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
                    records: i["records"] as? [String] ?? []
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
            guard (200..<300).contains(code) else { return .rejected(code) }
            let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            guard let v = parse(o) else { return .rejected(-1) }
            return .ok(v)
        } catch {
            return .offline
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
