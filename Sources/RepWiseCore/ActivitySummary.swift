/// The last seven days of Activity in one line: cheers, comments and new followers.
public enum ActivitySummary {
    public struct Item { public let kind: String, at: Int64, count: Int
        public init(kind: String, at: Int64, count: Int) { self.kind = kind; self.at = at; self.count = count } }
    public struct Week: Equatable { public let cheers: Int, comments: Int, followers: Int
        public init(cheers: Int, comments: Int, followers: Int) { self.cheers = cheers; self.comments = comments; self.followers = followers }
        public var any: Bool { cheers + comments + followers > 0 } }

    public static func of(_ items: [Item], now: Int64) -> Week {
        let week = items.filter { $0.at > now - 7 * 86_400_000 && $0.at <= now }
        return Week(cheers: week.filter { $0.kind == "likes" }.reduce(0) { $0 + max($1.count, 1) },
                    comments: week.filter { $0.kind == "comment" }.count, followers: week.filter { $0.kind == "follow" }.count)
    }
}
