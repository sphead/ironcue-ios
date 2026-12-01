import Foundation
import RepWiseCore

/// The opt-in public profile and feed, and share links, on api.ironcue.app.
enum SocialAPI {
    enum Outcome<T> {
        case ok(T)
        /// A message ready to show.
        case failed(String, code: Int)
    }

    struct Profile: Hashable { let username: String; let displayName: String; let isPublic: Bool }
    struct Post: Hashable, Identifiable {
        let id: String, username: String, displayName: String, mine: Bool, caption: String, createdAt: Int64
        var likes: Int, liked: Bool
        let workout: IroncueAPI.FeedItem
    }
    struct UserPage: Hashable {
        let username: String, displayName: String, mine: Bool, followers: Int, following: Int, isFollowing: Bool
        let posts: [Post]
    }
    struct SharedRoutine: Hashable { let name: String; let items: [(name: String, sets: Int, reps: Int)]; let by: String?
        static func == (a: SharedRoutine, b: SharedRoutine) -> Bool { a.name == b.name && a.by == b.by && a.items.count == b.items.count }
        func hash(into h: inout Hasher) { h.combine(name); h.combine(by) }
    }
    enum Shared { case routine(SharedRoutine), program(id: String, daysPerWeek: Int) }

    static func message(_ error: String, code: Int) -> String {
        switch error {
        case "bad_username": return tr("Usernames are 3–20 letters, numbers, dots or underscores.")
        case "username_taken": return tr("That username is taken.")
        case "not_allowed": return tr("That word isn't allowed.")
        case "no_links": return tr("Links and @mentions aren't allowed.")
        case "bad_name": return tr("Enter a display name (no links).")
        case "no_profile": return tr("Make your profile public to post.")
        case "signed_out": return tr("Sign in to use the community.")
        case "offline": return tr("No connection. Try again.")
        default: return code == 404 ? tr("This profile isn't available.") : tr("Something went wrong. Try again.")
        }
    }

    // MARK: profile and feed

    static func me() async -> Outcome<(Profile?, [String])> {
        await call("GET", "/v1/social/profile", nil) { o in
            ((o["profile"] as? [String: Any]).flatMap(profile), o["blocked"] as? [String] ?? [])
        }
    }
    static func setProfile(username: String, displayName: String, isPublic: Bool) async -> Outcome<Profile> {
        await call("PUT", "/v1/social/profile", ["username": username, "displayName": displayName, "public": isPublic]) {
            ($0["profile"] as? [String: Any]).flatMap(profile)
        }
    }
    static func deleteProfile() async -> Outcome<Void> { await call("DELETE", "/v1/social/profile", nil) { _ in () } }
    static func createPost(_ summary: [String: Any], caption: String) async -> Outcome<String> {
        await call("POST", "/v1/social/posts", ["summary": summary, "caption": caption]) { $0["id"] as? String }
    }
    static func deletePost(_ id: String) async -> Outcome<Void> { await call("DELETE", "/v1/social/posts/\(id)", nil) { _ in () } }
    static func feed(discover: Bool, before: Int64? = nil) async -> Outcome<[Post]> {
        var path = "/v1/social/feed?kind=\(discover ? "discover" : "following")"
        if let before { path += "&before=\(before)" }
        return await call("GET", path, nil) { o in (o["posts"] as? [[String: Any]])?.compactMap(post) }
    }
    static func user(_ username: String) async -> Outcome<UserPage> {
        await call("GET", "/v1/social/users/\(username)", nil) { o in
            guard let u = o["username"] as? String else { return nil }
            return UserPage(username: u, displayName: o["displayName"] as? String ?? u, mine: o["mine"] as? Bool ?? false,
                            followers: int(o["followers"]), following: int(o["following"]), isFollowing: o["isFollowing"] as? Bool ?? false,
                            posts: (o["posts"] as? [[String: Any]] ?? []).compactMap(post))
        }
    }
    static func like(_ postId: String, _ on: Bool) async -> Outcome<Void> { await call(on ? "PUT" : "DELETE", "/v1/social/likes/\(postId)", nil) { _ in () } }
    static func follow(_ username: String, _ on: Bool) async -> Outcome<Void> {
        await call("POST", on ? "/v1/social/follow" : "/v1/social/unfollow", ["username": username]) { _ in () }
    }
    static func block(_ username: String, _ on: Bool) async -> Outcome<Void> {
        await call("POST", on ? "/v1/social/block" : "/v1/social/unblock", ["username": username]) { _ in () }
    }
    static func report(postId: String?, username: String?, reason: String) async -> Outcome<Void> {
        var b: [String: Any] = ["reason": reason]
        if let postId { b["postId"] = postId }
        if let username { b["username"] = username }
        return await call("POST", "/v1/social/report", b) { _ in () }
    }

    // MARK: share links

    static func shareRoutine(name: String, items: [(String, Int, Int)]) async -> Outcome<String> {
        let list: [[String: Any]] = items.map { ["name": $0.0, "sets": $0.1, "reps": $0.2] }
        return await call("POST", "/v1/share", ["kind": "routine", "data": ["name": name, "items": list]]) { $0["url"] as? String }
    }
    /// Opening a link needs no account.
    static func open(_ code: String) async -> Outcome<Shared> {
        await call("GET", "/v1/share/\(code)", nil, auth: false) { o in
            guard let d = o["data"] as? [String: Any] else { return nil }
            if o["kind"] as? String == "routine" {
                let items = (d["items"] as? [[String: Any]] ?? []).map { (name: $0["name"] as? String ?? "", sets: int($0["sets"], 3), reps: int($0["reps"], 10)) }
                return .routine(SharedRoutine(name: d["name"] as? String ?? "", items: items, by: o["by"] as? String))
            }
            return .program(id: d["id"] as? String ?? "", daysPerWeek: int(d["daysPerWeek"], 3))
        }
    }

    // MARK: parsing and plumbing

    private static func int(_ v: Any?, _ fallback: Int = 0) -> Int { (v as? NSNumber)?.intValue ?? fallback }
    private static func profile(_ o: [String: Any]) -> Profile? {
        guard let u = o["username"] as? String else { return nil }
        return Profile(username: u, displayName: o["displayName"] as? String ?? u, isPublic: o["public"] as? Bool ?? false)
    }
    private static func post(_ o: [String: Any]) -> Post? {
        guard let id = o["id"] as? String else { return nil }
        let w = o["workout"] as? [String: Any] ?? [:]
        let item = IroncueAPI.FeedItem(
            userId: "", startedAt: (w["startedAt"] as? NSNumber)?.int64Value ?? 0, title: w["title"] as? String ?? "",
            minutes: int(w["minutes"]), sets: int(w["sets"]), volumeKg: (w["volumeKg"] as? NSNumber)?.doubleValue ?? 0,
            exercises: (w["exercises"] as? [[String: Any]] ?? []).map {
                IroncueAPI.FeedExercise(name: $0["name"] as? String ?? "", sets: int($0["sets"]), best: $0["best"] as? String ?? "")
            },
            records: w["records"] as? [String] ?? []
        )
        return Post(id: id, username: o["username"] as? String ?? "", displayName: o["displayName"] as? String ?? "",
                    mine: o["mine"] as? Bool ?? false, caption: o["caption"] as? String ?? "",
                    createdAt: (o["createdAt"] as? NSNumber)?.int64Value ?? 0, likes: int(o["likes"]), liked: o["liked"] as? Bool ?? false,
                    workout: item)
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c)
    }()

    private static func call<T>(_ method: String, _ path: String, _ body: [String: Any]?, auth: Bool = true,
                                parse: ([String: Any]) -> T?) async -> Outcome<T> {
        let token = SessionKeychain.token
        if auth && token == nil { return .failed(message("signed_out", code: 401), code: 401) }
        guard let url = URL(string: IroncueAPI.base.absoluteString + path) else { return .failed(message("", code: 0), code: 0) }
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.setValue("application/json", forHTTPHeaderField: "accept")
        if auth, let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "authorization") }
        if let body {
            r.setValue("application/json", forHTTPHeaderField: "content-type")
            r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        do {
            let (data, resp) = try await session.data(for: r)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            guard (200..<300).contains(code) else { return .failed(message(o["error"] as? String ?? "", code: code), code: code) }
            guard let v = parse(o) else { return .failed(message("", code: code), code: code) }
            return .ok(v)
        } catch {
            return .failed(message("offline", code: 0), code: 0)
        }
    }
}
