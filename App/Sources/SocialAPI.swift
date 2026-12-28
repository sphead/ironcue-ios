import Foundation
import RepWiseCore

/// The opt-in public profile and feed, and share links, on api.ironcue.app.
enum SocialAPI {
    enum Outcome<T> {
        case ok(T)
        /// A message ready to show.
        case failed(String, code: Int)
    }

    struct Profile: Hashable {
        var username: String; var displayName: String; var isPublic: Bool
        var discoverable = true; var onBoards = false; var showProgram = true; var gym: String? = nil
        var allowCopy = true
        /// Who can comment on all your posts: everyone | followers | close | off.
        var commentsMode = "followers"
        /// The official Ironcue account (set by the server only).
        var official = false
        /// Founding member number (set by the server only).
        var founder: Int? = nil
    }
    struct Post: Hashable, Identifiable {
        let id: String, username: String, displayName: String, mine: Bool, caption: String, createdAt: Int64
        var likes: Int, liked: Bool
        let workout: IroncueAPI.FeedItem
        var extras = PostExtras(changePct: nil, muscles: [], reps: [])
        /// The author lets people copy this workout (the server leaves out reps otherwise).
        var copyable = false
        /// "workout", "text" (official announcement) or "tip" (official weekly tip, by number).
        var kind = "workout"
        var text: String? = nil, tip: Int? = nil
        /// Posted by the official Ironcue account.
        var official = false
        /// strong / fire / clap counts, and the ones you gave.
        var reactions: [String: Int] = [:], myReactions: Set<String> = []
        var comments = 0, canComment = false
        /// You saved (bookmarked) this post.
        var saved = false
        /// Only on your own posts: who sees it and who can comment.
        var audience: String? = nil, commentsMode: String? = nil
    }
    struct Comment: Hashable, Identifiable { let id: String, username: String, displayName: String, text: String, at: Int64, mine: Bool, canDelete: Bool; var official = false }
    static let reactionKinds: [(String, String)] = [("strong", "💪"), ("fire", "🔥"), ("clap", "👏")]
    struct UserPage: Hashable {
        let username: String, displayName: String, mine: Bool, followers: Int, following: Int, isFollowing: Bool
        let posts: [Post]
        var level: Int? = nil, programId: String? = nil, streak: Int? = nil, gym: String? = nil
        var official = false
        var pinned: Post? = nil
        var founder: Int? = nil
        /// Their top 3 lifts, when they chose to show them.
        var topLifts: [TopLift] = []
        /// Workouts per week from the posts you may see, oldest first (training rings).
        var weeks: [Int] = []
    }
    struct TopLift: Hashable { let name: String, kg: Double, reps: Int, at: Int64 }
    /// Extra post data for the story line (kept beside the shared FeedItem).
    struct PostExtras: Hashable {
        let changePct: Int?; let muscles: [MuscleSets]; let reps: [Int]
        /// Badge keys earned in that workout ("streak_4"); false = added later; tracked with a watch.
        var badges: [String] = [], live = true, watch = false
        /// What the post shows on top: "plate", "number", "record" or "program".
        var cover = "number"
        var broken: Broken?, piece: Piece?
    }
    struct Broken: Hashable { let name: String, from: Double, to: Double, reps: Int }
    struct Piece: Hashable { let kind: IronPiece, weeks: Int, workouts: Int, program: String }
    /// Counts for one stamp; `names`: up to 3 people you may see.
    struct Stamp: Hashable { let stamp: StampWord, count: Int, mine: Bool, names: [String] }
    struct Talk: Hashable { let comments: [Comment], stamps: [Stamp] }
    struct MuscleSets: Hashable { let key: String; let sets: Int }
    struct Person: Hashable, Identifiable {
        var id: String { username }
        let username: String, displayName: String, level: Int?
        var isFollowing = false
        var reason: String? = nil, programId: String? = nil, count: Int? = nil
        var official = false
    }
    struct FoundRoutine: Hashable, Identifiable { var id: String { code }; let code: String, name: String, exercises: Int, by: String }
    struct BoardEntry: Hashable, Identifiable { var id: String { username }; let rank: Int, username: String, displayName: String, value: Double, goal: Int, mine: Bool }
    /// `nextRank`/`nextValue`: the closest score above yours (to say what it takes to pass them), when there is one.
    struct Board: Hashable { let entries: [BoardEntry]; let youRank: Int?; let youValue: Double?; let onBoards: Bool
                             var nextRank: Int? = nil; var nextValue: Double? = nil }
    struct Challenge: Hashable, Identifiable { let id: String, kind: String, target: Int, endsAt: Int64, members: Int, joined: Bool, progress: Int, following: Int }
    struct Challenges: Hashable { let month: String; let list: [Challenge]; let badges: [String] }

    /// Same rule as the server; anything else is never put into a URL.
    static func validUsername(_ u: String) -> Bool { u.range(of: "^[a-z0-9_.]{3,20}$", options: .regularExpression) != nil }
    private static func validPostId(_ id: String) -> Bool { id.range(of: "^[0-9a-f-]{36}$", options: .regularExpression) != nil }
    private static func q(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics; allowed.insert(charactersIn: "-._~")
        return String(s.prefix(40)).addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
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
        case "bad_gym": return tr("Enter your gym's name (no links).")
        case "gym_unavailable": return tr("Gym names aren't available yet. Try again later.")
        case "signed_out": return tr("Sign in to use the community.")
        case "offline": return tr("No connection. Try again.")
        case "invalid_code": return tr("That code doesn't exist. Check it and try again.")
        case "own_code": return tr("That's your own code. Share it with a friend instead.")
        case "not_new": return tr("Invite codes are for new accounts, within 7 days of signing up.")
        case "already_joined": return tr("You already used an invite code.")
        case "limit_reached": return tr("This code was used a lot today. Try again tomorrow.")
        default: return code == 404 ? tr("This profile isn't available.") : tr("Something went wrong. Try again.")
        }
    }

    // MARK: profile and feed

    static func me() async -> Outcome<(Profile?, [String])> {
        let token = SessionKeychain.token
        var raw: [String: Any]?
        let r: Outcome<(Profile?, [String])> = await call("GET", "/v1/social/profile", nil) { o in
            raw = o["profile"] as? [String: Any]
            return (raw.flatMap(profile), o["blocked"] as? [String] ?? [])
        }
        if case .ok = r { await MyPage.keep(profile: raw, token: token) }
        return r
    }
    /// Shows your top 3 lifts on your public profile, or hides them (nil).
    static func setTopLifts(_ lifts: [TopLift]?) async -> Outcome<Bool> {
        let list: Any = lifts.map { l in l.prefix(3).map { ["name": String($0.name.prefix(40)), "kg": $0.kg, "reps": $0.reps, "at": $0.at] as [String: Any] } } ?? NSNull()
        return await call("PUT", "/v1/social/top-lifts", ["lifts": list]) { _ in true }
    }

    static func setProfile(_ p: Profile) async -> Outcome<Profile> {
        await call("PUT", "/v1/social/profile", ["username": p.username, "displayName": p.displayName, "public": p.isPublic,
                                                 "discoverable": p.discoverable, "onBoards": p.onBoards, "showProgram": p.showProgram, "gym": p.gym ?? "",
                                                 "allowCopy": p.allowCopy, "commentsMode": p.commentsMode]) {
            ($0["profile"] as? [String: Any]).flatMap(profile)
        }
    }
    static func deleteProfile() async -> Outcome<Void> { await call("DELETE", "/v1/social/profile", nil) { _ in () } }
    static func createPost(_ summary: [String: Any], caption: String, audience: String = "everyone", comments: String = "followers") async -> Outcome<String> {
        await call("POST", "/v1/social/posts", ["summary": summary, "caption": caption, "audience": audience, "comments": comments]) { $0["id"] as? String }
    }
    static func react(_ postId: String, _ emoji: String, _ on: Bool) async -> Outcome<Void> {
        guard validPostId(postId), reactionKinds.contains(where: { $0.0 == emoji }) else { return .failed(message("", code: 400), code: 400) }
        return await call(on ? "PUT" : "DELETE", "/v1/social/posts/\(postId)/reactions/\(emoji)", nil) { _ in () }
    }
    /// Save (bookmark) a post or unsave it; only you see your saved posts.
    /// One post by id (what a notification opens).
    static func onePost(_ id: String) async -> Outcome<Post> {
        guard validPostId(id) else { return .failed(message("", code: 404), code: 404) }
        return await call("GET", "/v1/social/post/\(id)", nil) { o in (o["post"] as? [String: Any]).flatMap(post) }
    }
    /// Which phone notifications are on: comments, reactions, follows, invites, announce, quiet.
    static func pushPrefs() async -> Outcome<[String: Bool]> {
        await call("GET", "/v1/push/prefs", nil) { o in (o["prefs"] as? [String: Any])?.compactMapValues { $0 as? Bool } }
    }
    static func setPushPref(_ key: String, _ on: Bool) async -> Outcome<[String: Bool]> {
        await call("PUT", "/v1/push/prefs", [key: on]) { o in (o["prefs"] as? [String: Any])?.compactMapValues { $0 as? Bool } }
    }
    static func save(_ postId: String, _ on: Bool) async -> Outcome<Void> {
        guard validPostId(postId) else { return .failed(message("", code: 404), code: 404) }
        return await call(on ? "PUT" : "DELETE", "/v1/social/posts/\(postId)/save", nil) { _ in () }
    }
    static func saved() async -> Outcome<[Post]> {
        await call("GET", "/v1/social/saved", nil) { o in (o["posts"] as? [[String: Any]])?.prefix(100).compactMap(post) }
    }

    static func comments(_ postId: String) async -> Outcome<Talk> {
        guard validPostId(postId) else { return .failed(message("", code: 404), code: 404) }
        return await call("GET", "/v1/social/posts/\(postId)/comments", nil) { o in
            guard let rows = o["comments"] as? [[String: Any]] else { return nil }
            let stamps = (o["stamps"] as? [[String: Any]] ?? []).prefix(6).compactMap { s -> Stamp? in
                guard let w = (s["stamp"] as? String).flatMap(StampWord.init(rawValue:)), int(s["count"]) > 0 else { return nil }
                return Stamp(stamp: w, count: int(s["count"]), mine: s["mine"] as? Bool ?? false, names: (s["names"] as? [String] ?? []).prefix(3).map { String($0.prefix(40)) })
            }
            return Talk(comments: rows.prefix(200).compactMap { c in
                guard let id = c["id"] as? String else { return nil }
                return Comment(id: id, username: c["username"] as? String ?? "", displayName: c["displayName"] as? String ?? "",
                               text: String((c["text"] as? String ?? "").prefix(300)), at: (c["at"] as? NSNumber)?.int64Value ?? 0,
                               mine: c["mine"] as? Bool ?? false, canDelete: c["canDelete"] as? Bool ?? false, official: c["official"] as? Bool ?? false)
            }, stamps: Array(stamps))
        }
    }
    /// Stamp a post, or take your stamp back.
    static func stamp(_ postId: String, _ s: StampWord, _ on: Bool) async -> Outcome<Void> {
        guard validPostId(postId) else { return .failed(message("", code: 404), code: 404) }
        return await call(on ? "PUT" : "DELETE", "/v1/social/posts/\(postId)/stamps/\(s.rawValue)", nil) { _ in () }
    }
    static func addComment(_ postId: String, _ text: String) async -> Outcome<String> {
        guard validPostId(postId) else { return .failed(message("", code: 404), code: 404) }
        return await call("POST", "/v1/social/posts/\(postId)/comments", ["text": String(text.prefix(300))]) { $0["id"] as? String }
    }
    static func deleteComment(_ id: String) async -> Outcome<Void> {
        guard validPostId(id) else { return .failed(message("", code: 404), code: 404) }
        return await call("DELETE", "/v1/social/comments/\(id)", nil) { _ in () }
    }
    static func setPostComments(_ postId: String, _ mode: String) async -> Outcome<Void> {
        guard validPostId(postId) else { return .failed(message("", code: 404), code: 404) }
        return await call("PUT", "/v1/social/posts/\(postId)/settings", ["comments": mode]) { _ in () }
    }
    static func mute(_ username: String, _ on: Bool) async -> Outcome<Void> {
        guard validUsername(username) else { return .failed(message("", code: 400), code: 400) }
        return await call("POST", on ? "/v1/social/mute" : "/v1/social/unmute", ["username": username]) { _ in () }
    }
    static func reportComment(_ id: String, reason: String) async -> Outcome<Void> {
        await call("POST", "/v1/social/report", ["reason": reason, "commentId": id]) { _ in () }
    }
    static func deletePost(_ id: String) async -> Outcome<Void> {
        guard validPostId(id) else { return .failed(message("", code: 400), code: 400) }
        return await call("DELETE", "/v1/social/posts/\(id)", nil) { _ in () }
    }
    static func feed(discover: Bool, before: Int64? = nil) async -> Outcome<[Post]> {
        var path = "/v1/social/feed?v=2&kind=\(discover ? "discover" : "following")"
        if let before { path += "&before=\(before)" }
        return await call("GET", path, nil) { o in (o["posts"] as? [[String: Any]])?.compactMap(post) }
    }
    static func user(_ username: String) async -> Outcome<UserPage> {
        guard validUsername(username) else { return .failed(message("", code: 404), code: 404) }
        let token = SessionKeychain.token
        var raw: [String: Any]?
        let r: Outcome<UserPage> = await call("GET", "/v1/social/users/\(username)?v=2", nil) { o in raw = o; return userPage(o) }
        // Your own page is kept on the phone, so the You tab opens at once next time.
        if case .ok(let p) = r, p.mine, let raw { await MyPage.keep(page: raw, token: token) }
        return r
    }
    /// A profile page from the server's answer (or from the copy of your own page on this phone).
    static func userPage(_ o: [String: Any]) -> UserPage? {
        guard let u = o["username"] as? String else { return nil }
        var page = UserPage(username: u, displayName: o["displayName"] as? String ?? u, mine: o["mine"] as? Bool ?? false,
                            followers: int(o["followers"]), following: int(o["following"]), isFollowing: o["isFollowing"] as? Bool ?? false,
                            posts: (o["posts"] as? [[String: Any]] ?? []).compactMap(post))
        page.level = o["level"] as? Int
        page.programId = o["programId"] as? String
        page.streak = o["streak"] as? Int
        page.gym = o["gym"] as? String
        page.official = o["official"] as? Bool ?? false
        page.founder = founderNumber(o["founder"])
        page.weeks = (o["weeks"] as? [Any] ?? []).suffix(52).map { min(max(int($0), 0), 14) }
        page.pinned = (o["pinned"] as? [String: Any]).flatMap(post)
        page.topLifts = (o["topLifts"] as? [[String: Any]] ?? []).prefix(3).compactMap { t in
            guard let n = t["name"] as? String, let kg = (t["kg"] as? NSNumber)?.doubleValue, (0...450).contains(kg),
                  let reps = t["reps"] as? Int, (1...100).contains(reps) else { return nil }
            return TopLift(name: String(n.prefix(40)), kg: kg, reps: reps, at: (t["at"] as? NSNumber)?.int64Value ?? 0)
        }
        return page
    }
    static func like(_ postId: String, _ on: Bool) async -> Outcome<Void> {
        guard validPostId(postId) else { return .failed(message("", code: 400), code: 400) }
        return await call(on ? "PUT" : "DELETE", "/v1/social/likes/\(postId)", nil) { _ in () }
    }
    static func follow(_ username: String, _ on: Bool) async -> Outcome<Void> {
        guard validUsername(username) else { return .failed(message("", code: 404), code: 404) }
        return await call("POST", on ? "/v1/social/follow" : "/v1/social/unfollow", ["username": username]) { _ in () }
    }
    static func mutedList() async -> Outcome<[String]> {
        await call("GET", "/v1/social/muted", nil) { o in (o["muted"] as? [String] ?? []).filter(validUsername) }
    }
    static func block(_ username: String, _ on: Bool) async -> Outcome<Void> {
        guard validUsername(username) else { return .failed(message("", code: 400), code: 400) }
        return await call("POST", on ? "/v1/social/block" : "/v1/social/unblock", ["username": username]) { _ in () }
    }
    static func report(postId: String?, username: String?, reason: String) async -> Outcome<Void> {
        var b: [String: Any] = ["reason": reason]
        if let postId { b["postId"] = postId }
        if let username { b["username"] = username }
        return await call("POST", "/v1/social/report", b) { _ in () }
    }

    // MARK: community: search, suggestions, boards, challenges

    private static func person(_ o: [String: Any]) -> Person? {
        guard let u = o["username"] as? String else { return nil }
        return Person(username: u, displayName: o["displayName"] as? String ?? u, level: o["level"] as? Int,
                      isFollowing: o["isFollowing"] as? Bool ?? false, reason: o["reason"] as? String,
                      programId: o["programId"] as? String, count: o["count"] as? Int,
                      official: o["official"] as? Bool ?? false)
    }
    private static func challengesOf(_ o: [String: Any]) -> Challenges? {
        guard let list = o["challenges"] as? [[String: Any]] else { return nil }
        return Challenges(month: o["month"] as? String ?? "", list: list.compactMap { c in
            guard let id = c["id"] as? String else { return nil }
            return Challenge(id: id, kind: c["kind"] as? String ?? "", target: int(c["target"]), endsAt: (c["endsAt"] as? NSNumber)?.int64Value ?? 0,
                             members: int(c["members"]), joined: c["joined"] as? Bool ?? false, progress: int(c["progress"]), following: int(c["following"]))
        }, badges: o["badges"] as? [String] ?? [])
    }

    static func searchPeople(_ text: String) async -> Outcome<[Person]> {
        await call("GET", "/v1/social/search?q=\(q(text))", nil) { o in (o["people"] as? [[String: Any]])?.compactMap(person) }
    }
    static func searchRoutines(_ text: String) async -> Outcome<[FoundRoutine]> {
        await call("GET", "/v1/social/search?kind=routines&q=\(q(text))", nil) { o in
            (o["routines"] as? [[String: Any]])?.compactMap { r in
                guard let code = r["code"] as? String else { return nil }
                return FoundRoutine(code: code, name: r["name"] as? String ?? "", exercises: int(r["exercises"]), by: r["by"] as? String ?? "")
            }
        }
    }
    static func suggestions() async -> Outcome<[Person]> {
        await call("GET", "/v1/social/suggestions", nil) { o in (o["people"] as? [[String: Any]])?.compactMap(person) }
    }
    static func board(improvers: Bool, scope: String) async -> Outcome<Board> {
        await call("GET", "/v1/social/boards?kind=\(improvers ? "improvers" : "consistent")&scope=\(q(scope))", nil) { o in
            let you = o["you"] as? [String: Any]
            return Board(entries: (o["entries"] as? [[String: Any]] ?? []).compactMap { e in
                guard let u = e["username"] as? String else { return nil }
                return BoardEntry(rank: int(e["rank"]), username: u, displayName: e["displayName"] as? String ?? u,
                                  value: (e["value"] as? NSNumber)?.doubleValue ?? 0, goal: int(e["goal"]), mine: e["mine"] as? Bool ?? false)
            }, youRank: you?["rank"] as? Int, youValue: (you?["value"] as? NSNumber)?.doubleValue, onBoards: o["onBoards"] as? Bool ?? false,
               nextRank: (you?["next"] as? [String: Any])?["rank"] as? Int,
               nextValue: ((you?["next"] as? [String: Any])?["value"] as? NSNumber)?.doubleValue)
        }
    }
    static func challenges() async -> Outcome<Challenges> { await call("GET", "/v1/social/challenges", nil, parse: challengesOf) }
    static func joinChallenge(_ id: String, _ on: Bool) async -> Outcome<Challenges> {
        await call("POST", on ? "/v1/social/challenges/join" : "/v1/social/challenges/leave", ["id": id], parse: challengesOf)
    }
    /// One line in the activity inbox. kind: follow, likes, badge, post.
    struct ActivityItem: Hashable, Identifiable {
        var id: String { "\(kind)-\(at)-\(postId ?? "")-\(username ?? "")" }
        let kind: String, at: Int64
        var username: String? = nil, displayName: String? = nil, postId: String? = nil, title: String? = nil
        var count = 0, names: [String] = [], challengeId: String? = nil, muscles: [String] = []
        var users: [String] = [], following = false
    }
    static func activity(since: Int64? = nil) async -> Outcome<[ActivityItem]> {
        await call("GET", "/v1/social/activity" + (since.map { "?since=\($0)" } ?? ""), nil) { o in
            (o["items"] as? [[String: Any]])?.compactMap { i in
                guard let kind = i["kind"] as? String, ["follow", "likes", "badge", "post", "record", "comment"].contains(kind) else { return nil }
                return ActivityItem(kind: kind, at: (i["at"] as? NSNumber)?.int64Value ?? 0, username: i["username"] as? String,
                                    displayName: i["displayName"] as? String, postId: i["postId"] as? String, title: i["title"] as? String,
                                    count: int(i["count"]), names: i["names"] as? [String] ?? [], challengeId: i["challengeId"] as? String,
                                    muscles: i["muscles"] as? [String] ?? [], users: i["users"] as? [String] ?? [],
                                    following: i["following"] as? Bool ?? false)
            }
        }
    }
    /// A post built from a summary on the phone, for the composer's preview.
    static func previewPost(_ summary: [String: Any], username: String, displayName: String, caption: String) -> Post? {
        post(["id": "preview", "username": username, "displayName": displayName, "mine": true, "caption": caption,
              "createdAt": Int64(Date().timeIntervalSince1970 * 1000), "likes": 0, "liked": false, "workout": summary])
    }

    /// Small totals for suggestions, boards and challenges. stats nil = only challenge progress.
    static func putStats(_ stats: [String: Any]?, challenges: [String: Int], duels: [String: Int] = [:], own: [String: Int] = [:]) async -> Outcome<Void> {
        var body: [String: Any] = ["challenges": challenges]
        if let stats { body["stats"] = stats }
        if !duels.isEmpty { body["duels"] = duels }
        if !own.isEmpty { body["own"] = own }
        return await call("PUT", "/v1/social/stats", body) { _ in () }
    }

    // MARK: duels, friends' challenges, compare

    static let duelModes = ["everyone", "followers", "mutual", "off"]
    /// status: pending | active | done. result: won | lost | tie when done.
    struct Duel: Hashable, Identifiable {
        let id: String, metric: String, days: Int, status: String, incoming: Bool, username: String, displayName: String
        let startsAt: Int64?, endsAt: Int64?, mine: Int, theirs: Int, result: String?
    }
    struct Duels: Hashable { let list: [Duel]; let setting: String }
    struct OwnEntry: Hashable { let username: String, displayName: String, progress: Int, you: Bool }
    struct OwnChallenge: Hashable, Identifiable {
        let id: String, title: String, metric: String, target: Int, startsAt: Int64, endsAt: Int64
        let ownerName: String, mine: Bool, members: Int, joined: Bool, progress: Int, top: [OwnEntry]
    }
    struct Compare: Hashable { let username: String, displayName: String; let you: [String: Int]; let them: [String: Int] }

    private static func i64(_ v: Any?) -> Int64? { (v as? NSNumber)?.int64Value }
    static func duels() async -> Outcome<Duels> {
        await call("GET", "/v1/social/duels", nil) { o in
            let list = (o["duels"] as? [[String: Any]] ?? []).compactMap { d -> Duel? in
                guard let id = d["id"] as? String else { return nil }
                return Duel(id: id, metric: d["metric"] as? String ?? "workouts", days: d["days"] as? Int ?? 7, status: d["status"] as? String ?? "pending",
                            incoming: d["incoming"] as? Bool ?? false, username: d["username"] as? String ?? "", displayName: d["displayName"] as? String ?? "",
                            startsAt: i64(d["startsAt"]), endsAt: i64(d["endsAt"]), mine: d["mine"] as? Int ?? 0, theirs: d["theirs"] as? Int ?? 0,
                            result: d["result"] as? String)
            }
            return Duels(list: list, setting: o["setting"] as? String ?? "followers")
        }
    }
    static func startDuel(_ username: String, metric: String, days: Int) async -> Outcome<Void> {
        guard validUsername(username) else { return .failed(message("", code: 404), code: 404) }
        return await call("POST", "/v1/social/duels", ["username": username, "metric": metric, "days": days]) { _ in () }
    }
    static func answerDuel(_ id: String, _ action: String) async -> Outcome<Void> {
        guard validPostId(id), ["accept", "decline", "cancel"].contains(action) else { return .failed(message("", code: 400), code: 400) }
        return await call("POST", "/v1/social/duels/\(id)/\(action)", [:]) { _ in () }
    }
    static func setDuelMode(_ mode: String) async -> Outcome<Void> {
        guard duelModes.contains(mode) else { return .failed(message("", code: 400), code: 400) }
        return await call("PUT", "/v1/social/duel-setting", ["mode": mode]) { _ in () }
    }
    static func ownChallenges() async -> Outcome<[OwnChallenge]> {
        await call("GET", "/v1/social/own-challenges", nil) { o in
            (o["challenges"] as? [[String: Any]] ?? []).compactMap { c -> OwnChallenge? in
                guard let id = c["id"] as? String else { return nil }
                let owner = c["owner"] as? [String: Any] ?? [:]
                let top = (c["top"] as? [[String: Any]] ?? []).map {
                    OwnEntry(username: $0["username"] as? String ?? "", displayName: $0["displayName"] as? String ?? "", progress: $0["progress"] as? Int ?? 0, you: $0["you"] as? Bool ?? false)
                }
                return OwnChallenge(id: id, title: c["title"] as? String ?? "", metric: c["metric"] as? String ?? "workouts", target: c["target"] as? Int ?? 1,
                                    startsAt: i64(c["startsAt"]) ?? 0, endsAt: i64(c["endsAt"]) ?? 0, ownerName: owner["displayName"] as? String ?? "",
                                    mine: c["mine"] as? Bool ?? false, members: c["members"] as? Int ?? 0, joined: c["joined"] as? Bool ?? false,
                                    progress: c["progress"] as? Int ?? 0, top: top)
            }
        }
    }
    static func createOwn(title: String, metric: String, target: Int, days: Int) async -> Outcome<Void> {
        await call("POST", "/v1/social/own-challenges", ["title": title, "metric": metric, "target": target, "days": days]) { _ in () }
    }
    static func joinOwn(_ id: String, _ on: Bool) async -> Outcome<Void> {
        guard validPostId(id) else { return .failed(message("", code: 400), code: 400) }
        return await call("POST", "/v1/social/own-challenges/\(id)/\(on ? "join" : "leave")", [:]) { _ in () }
    }
    static func deleteOwn(_ id: String) async -> Outcome<Void> {
        guard validPostId(id) else { return .failed(message("", code: 400), code: 400) }
        return await call("DELETE", "/v1/social/own-challenges/\(id)", nil) { _ in () }
    }
    static func compare(_ username: String) async -> Outcome<Compare> {
        guard validUsername(username) else { return .failed(message("", code: 404), code: 404) }
        return await call("GET", "/v1/social/compare/\(username)", nil) { o in
            func m(_ k: String) -> [String: Int] { (o[k] as? [String: Any] ?? [:]).compactMapValues { ($0 as? Int).map { min(max($0, 0), 80) } } }
            return Compare(username: o["username"] as? String ?? username, displayName: o["displayName"] as? String ?? username, you: m("you"), them: m("them"))
        }
    }

    // MARK: the official account's tools (only it gets answers)

    struct UpcomingTip: Hashable, Identifiable { var id: Int { tip }; let tip: Int; let english: String }
    struct OfficialTools: Hashable { let upcoming: [UpcomingTip]; let skipped: [Int]; let nextAt: Int64?; let lastPosted: Int? }
    private static func toolsOf(_ o: [String: Any]) -> OfficialTools? {
        guard let up = o["upcoming"] as? [[String: Any]] else { return nil }
        let next = (o["nextAt"] as? NSNumber)?.int64Value
        return OfficialTools(
            upcoming: up.map { UpcomingTip(tip: int($0["tip"]), english: $0["text"] as? String ?? "") }.filter { (1...999).contains($0.tip) },
            skipped: (o["skipped"] as? [Any] ?? []).map { int($0) },
            nextAt: (next ?? 0) > 0 ? next : nil, lastPosted: (o["lastPosted"] as? NSNumber)?.intValue)
    }
    static func officialTools() async -> Outcome<OfficialTools> { await call("GET", "/v1/official", nil, parse: toolsOf) }
    static func skipTip(_ tip: Int, skip: Bool) async -> Outcome<OfficialTools> {
        await call("POST", "/v1/official/tips/skip", ["tip": tip, "skip": skip], parse: toolsOf)
    }
    static func announce(_ text: String) async -> Outcome<String> {
        await call("POST", "/v1/official/announce", ["text": String(text.prefix(500))]) { $0["id"] as? String }
    }
    static func pinPost(_ postId: String?) async -> Outcome<Void> {
        if let postId, !validPostId(postId) { return .failed(message("", code: 400), code: 400) }
        return await call("POST", "/v1/social/pin", ["postId": postId.map { $0 as Any } ?? NSNull()]) { _ in () }
    }

    // MARK: invite a friend

    struct InviteJoined: Hashable { let progress: Int, needed: Int, qualified: Bool }
    /// kind: friend | inviter1 | inviter3 | inviter6 | founder; days of Pro.
    struct InviteReward: Hashable { let kind: String; let days: Int; let code: String?; let platform: String? }
    struct Milestone: Hashable { let friends: Int, days: Int, reached: Bool }
    struct Founder: Hashable { let number: Int?, total: Int, left: Int, progress: Int, needed: Int }
    struct InviteInfo: Hashable {
        let code: String, url: String, friendsJoined: Int, friendsQualified: Int, inviterRewarded: Bool
        let joined: InviteJoined?, rewards: [InviteReward]
        let milestones: [Milestone], nextMilestone: Milestone?
        let founder: Founder?, timeWorkouts: Bool
    }
    struct InviteFinish: Hashable { let counted: Bool, progress: Int, qualified: Bool, founder: Int? }
    static let rewardKinds: Set<String> = ["friend", "inviter1", "inviter3", "inviter6", "founder"]
    static func validInviteCode(_ c: String) -> Bool { c.range(of: "^[A-Z2-9]{8}$", options: .regularExpression) != nil }
    private static func storeCode(_ v: Any?) -> String? {
        (v as? String).flatMap { $0.range(of: "^[A-Za-z0-9-]{6,40}$", options: .regularExpression) != nil ? $0 : nil }
    }
    private static func rewardOf(_ o: [String: Any]) -> InviteReward? {
        guard let kind = o["kind"] as? String, rewardKinds.contains(kind) else { return nil }
        return InviteReward(kind: kind, days: min(max(int(o["days"], 14), 1), 366), code: storeCode(o["code"]), platform: o["platform"] as? String)
    }
    private static func inviteOf(_ o: [String: Any]) -> InviteInfo? {
        guard let code = o["code"] as? String, validInviteCode(code) else { return nil }
        let url = (o["url"] as? String).flatMap { $0.hasPrefix("https://ironcue.app/") ? $0 : nil } ?? "https://ironcue.app/invite/?c=\(code)"
        let j = o["joined"] as? [String: Any]
        let f = o["founder"] as? [String: Any]
        let n = o["nextMilestone"] as? [String: Any]
        return InviteInfo(
            code: code, url: url, friendsJoined: int(o["friendsJoined"]), friendsQualified: int(o["friendsQualified"]),
            inviterRewarded: o["inviterRewarded"] as? Bool ?? false,
            joined: j.map { InviteJoined(progress: int($0["progress"]), needed: int($0["needed"], 2), qualified: $0["qualified"] as? Bool ?? false) },
            rewards: (o["rewards"] as? [[String: Any]] ?? []).compactMap(rewardOf),
            milestones: (o["milestones"] as? [[String: Any]] ?? []).map { Milestone(friends: int($0["friends"]), days: int($0["days"]), reached: $0["reached"] as? Bool ?? false) },
            nextMilestone: n.map { Milestone(friends: int($0["friends"]), days: int($0["days"]), reached: false) },
            founder: f.map {
                let num = ($0["number"] as? NSNumber)?.intValue
                return Founder(number: num.flatMap { (1...1000).contains($0) ? $0 : nil }, total: int($0["total"], 100), left: max(int($0["left"]), 0),
                               progress: int($0["progress"]), needed: int($0["needed"], 2))
            },
            timeWorkouts: o["timeWorkouts"] as? Bool ?? false
        )
    }
    static func invite() async -> Outcome<InviteInfo> { await call("GET", "/v1/invite", nil, parse: inviteOf) }
    static func claimInvite(_ code: String) async -> Outcome<InviteInfo> {
        let clean = String(code.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8))
        return await call("POST", "/v1/invite/claim", ["code": clean], parse: inviteOf)
    }
    /// The server notes when the workout started (the phone's clock isn't trusted). nil token = nothing pending.
    static func inviteStart() async -> Outcome<String?> { await call("POST", "/v1/invite/start", [:]) { .some($0["token"] as? String) } }
    static func inviteFinish(token: String, sets: Int) async -> Outcome<InviteFinish> {
        await call("POST", "/v1/invite/finish", ["token": token, "sets": min(max(sets, 0), 500)]) { o in
            InviteFinish(counted: o["counted"] as? Bool ?? false, progress: int(o["progress"]), qualified: o["qualified"] as? Bool ?? false,
                         founder: (o["founder"] as? NSNumber)?.intValue)
        }
    }
    /// The App Store offer code for one reward (handed out once). code 409 = no codes uploaded yet.
    static func rewardCode(kind: String) async -> Outcome<InviteReward> {
        await call("POST", "/v1/invite/reward", ["platform": "ios", "kind": kind]) { o in
            rewardOf(o) ?? InviteReward(kind: kind, days: int(o["days"], 14), code: storeCode(o["code"]), platform: o["platform"] as? String)
        }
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
    static func profile(_ o: [String: Any]) -> Profile? {
        guard let u = o["username"] as? String else { return nil }
        return Profile(username: u, displayName: o["displayName"] as? String ?? u, isPublic: o["public"] as? Bool ?? false,
                       discoverable: o["discoverable"] as? Bool ?? true, onBoards: o["onBoards"] as? Bool ?? false,
                       showProgram: o["showProgram"] as? Bool ?? true, gym: o["gym"] as? String, allowCopy: o["allowCopy"] as? Bool ?? true,
                       commentsMode: ["everyone", "followers", "close", "off"].contains(o["commentsMode"] as? String ?? "") ? o["commentsMode"] as! String : "followers",
                       official: o["official"] as? Bool ?? false, founder: founderNumber(o["founder"]))
    }
    private static func founderNumber(_ v: Any?) -> Int? { ((v as? NSNumber)?.intValue).flatMap { (1...1000).contains($0) ? $0 : nil } }
    private static func postKind(_ v: Any?) -> String {
        let k = v as? String ?? "workout"
        return ["workout", "text", "tip"].contains(k) ? k : "workout"
    }
    private static func broken(_ v: Any?) -> Broken? {
        guard let o = v as? [String: Any], let n = o["name"] as? String, !n.isEmpty, let a = (o["from"] as? NSNumber)?.doubleValue, let b = (o["to"] as? NSNumber)?.doubleValue,
              a > 0, b > a, b <= 1000, (1...100).contains(int(o["reps"])) else { return nil }
        return Broken(name: String(n.prefix(80)), from: a, to: b, reps: int(o["reps"]))
    }
    private static func piece(_ v: Any?) -> Piece? {
        guard let o = v as? [String: Any], let k = (o["kind"] as? String).flatMap(IronPiece.init(rawValue:)), (1...104).contains(int(o["weeks"])) else { return nil }
        return Piece(kind: k, weeks: int(o["weeks"]), workouts: min(max(int(o["workouts"]), 0), 2000), program: String((o["program"] as? String ?? "").prefix(40)))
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
            records: w["records"] as? [String] ?? [],
            unit: (w["unit"] as? String).flatMap { $0 == "kg" || $0 == "lb" ? $0 : nil }
        )
        let muscles = (w["muscles"] as? [[String: Any]] ?? []).compactMap { m -> MuscleSets? in
            guard let k = m["key"] as? String, int(m["sets"]) > 0 else { return nil }
            return MuscleSets(key: k, sets: int(m["sets"]))
        }
        let reps = (w["exercises"] as? [[String: Any]] ?? []).map { int($0["reps"]) }
        return Post(id: id, username: o["username"] as? String ?? "", displayName: o["displayName"] as? String ?? "",
                    mine: o["mine"] as? Bool ?? false, caption: o["caption"] as? String ?? "",
                    createdAt: (o["createdAt"] as? NSNumber)?.int64Value ?? 0, likes: int(o["likes"]), liked: o["liked"] as? Bool ?? false,
                    workout: item, extras: PostExtras(changePct: w["changePct"] as? Int, muscles: muscles, reps: reps,
                                                      badges: (w["badges"] as? [[String: Any]] ?? []).compactMap { b in
                                                          (b["key"] as? String).flatMap { $0.range(of: "^[a-z0-9_]{2,40}$", options: .regularExpression) != nil ? $0 : nil }
                                                      }.prefix(5).map { $0 },
                                                      live: w["live"] as? Bool ?? true, watch: w["watch"] as? Bool ?? false,
                                                      cover: ["plate", "number", "record", "program"].first { $0 == w["cover"] as? String } ?? "number",
                                                      broken: broken(w["broken"]), piece: piece(w["piece"])),
                    copyable: o["copyable"] as? Bool ?? false,
                    kind: postKind(o["kind"]),
                    text: (o["text"] as? String).map { String($0.prefix(600)) }, tip: (o["tip"] as? NSNumber)?.intValue,
                    official: o["official"] as? Bool ?? false,
                    reactions: Dictionary(uniqueKeysWithValues: reactionKinds.map { k, _ in (k, max(int((o["reactions"] as? [String: Any])?[k]), 0)) }),
                    myReactions: Set((o["myReactions"] as? [String] ?? []).filter { k in reactionKinds.contains { $0.0 == k } }),
                    comments: max(int(o["comments"]), 0), canComment: o["canComment"] as? Bool ?? false,
                    saved: o["saved"] as? Bool ?? false,
                    audience: o["audience"] as? String, commentsMode: o["commentsMode"] as? String)
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c)
    }()

    // MARK: Profile photos

    private static func validKey(_ k: String) -> Bool { k.range(of: "^[0-9a-f]{32}$", options: .regularExpression) != nil }

    /// Photo keys by username, for people whose photo you may see.
    static func photoKeys(_ usernames: [String]) async -> Outcome<[String: String]> {
        let u = usernames.filter { $0.range(of: "^[a-z0-9_.]{3,20}$", options: .regularExpression) != nil }.prefix(50)
        if u.isEmpty { return .ok([:]) }
        return await call("GET", "/v1/photos?u=" + u.joined(separator: ","), nil) { o in
            (o["photos"] as? [String: String])?.filter { validKey($0.value) }
        }
    }
    static func reportPhoto(_ username: String) async -> Outcome<Void> {
        await call("POST", "/v1/social/report", ["reason": "offensive", "username": username, "photo": true]) { _ in () }
    }
    static func removePhoto() async -> Outcome<Void> { await call("DELETE", "/v1/me/photo", nil) { _ in () } }

    /// The picture itself (at most 60 kB); nil when it's gone or offline.
    static func photo(_ key: String) async -> Data? {
        guard validKey(key), let token = SessionKeychain.token, let url = URL(string: IroncueAPI.base.absoluteString + "/v1/photo?k=\(key)") else { return nil }
        var r = URLRequest(url: url)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
        guard let (d, resp) = try? await session.data(for: r), (resp as? HTTPURLResponse)?.statusCode == 200, d.count <= 60_000 else { return nil }
        return d
    }

    /// What happened to a photo you sent. `up`: it's there. `review`: a person looks first. `nudity`: refused, not kept.
    /// `noCheck`: the check didn't work, nothing changed.
    enum PhotoAnswer { case up, review, nudity, noCheck }

    static func photoAnswer(code: Int, _ body: [String: Any]?) -> PhotoAnswer? {
        if (200..<300).contains(code), let body {
            if body["review"] as? Bool == true { return .review }
            return (body["key"] as? String).map(validKey) == true ? .up : nil
        }
        switch body?["error"] as? String { case "nudity": return .nudity; case "check_down": return .noCheck; default: return nil }
    }

    /// Your photo that waits for a person ("waiting", with its key), "declined" or "none".
    static func photoState() async -> Outcome<(state: String, key: String?)> {
        await call("GET", "/v1/me/photo", nil) { o in (o["state"] as? String).map { ($0, (o["key"] as? String).flatMap { validKey($0) ? $0 : nil }) } }
    }

    /// `ask`: "you got it wrong", so a person looks.
    static func setPhoto(_ jpeg: Data, ask: Bool = false) async -> Outcome<PhotoAnswer> {
        guard let token = SessionKeychain.token else { return .failed(message("signed_out", code: 401), code: 401) }
        guard let url = URL(string: IroncueAPI.base.absoluteString + "/v1/me/photo" + (ask ? "?ask=1" : "")) else { return .failed(message("", code: 0), code: 0) }
        var r = URLRequest(url: url)
        r.httpMethod = "PUT"
        r.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
        r.setValue("image/jpeg", forHTTPHeaderField: "content-type")
        r.httpBody = jpeg
        guard let (d, resp) = try? await session.data(for: r) else { return .failed(message("offline", code: 0), code: 0) }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        if let a = photoAnswer(code: code, o) { return .ok(a) }
        let e = o?["error"] as? String
        return .failed(e == "too_many_photos" ? tr("That's a lot of photos for one day. Try again tomorrow.") : e == "under_review" ? tr("Your photo was reported and is being reviewed. You can change it after that.") : tr("Your photo couldn't be saved. Try again."), code: code)
    }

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
