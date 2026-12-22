import Foundation

/// Things a badge needs that your logged sets don't say: warm-ups done, sessions trained together, lighter weeks and
/// programs finished, duels finished, and weeks your crew hit its goal. Only counts and dates. Same as Android BadgeFacts.
public struct BadgeFacts: Equatable, Sendable {
    public private(set) var counts: [BadgeKind: Int]
    public private(set) var reachedAt: [BadgeKind: Int64]
    public private(set) var seen: [String]
    public init(counts: [BadgeKind: Int] = [:], reachedAt: [BadgeKind: Int64] = [:], seen: [String] = []) { self.counts = counts; self.reachedAt = reachedAt; self.seen = seen }

    public func count(_ k: BadgeKind) -> Int { counts[k] ?? 0 }

    /// One more. `id` counts the same thing only once (a duel you open twice).
    public func plus(_ k: BadgeKind, now: Int64, id: String? = nil) -> BadgeFacts {
        let key = id.map { "\(k.rawValue):\($0.prefix(64))" }
        if let key, seen.contains(key) { return self }
        var f = set(k, count(k) + 1, now)
        if let key { f.seen = Array((f.seen + [key]).suffix(200)) }
        return f
    }

    /// Raises a count (never lowers it), for things measured elsewhere, like the crew's weeks in a row.
    public func atLeast(_ k: BadgeKind, _ n: Int, now: Int64) -> BadgeFacts { n <= count(k) ? self : set(k, n, now) }

    private func set(_ k: BadgeKind, _ n: Int, _ now: Int64) -> BadgeFacts {
        guard let need = Achievements.all.first(where: { $0.kind == k })?.threshold else { return self }
        var f = self
        f.counts[k] = min(n, 100_000)
        if Int64(n) >= need, f.reachedAt[k] == nil { f.reachedAt[k] = now }
        return f
    }

    public static let kinds: [BadgeKind] = [.warmedUp, .easyWeek, .gymPartner, .crewGoal, .goodSport, .finisher]

    /// "warmed_up=3@0;good_sport=5@1766400000000|good_sport:id,…" Anything that doesn't fit is dropped.
    public static func decode(_ s: String?) -> BadgeFacts {
        let halves = (s ?? "").split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        var c: [BadgeKind: Int] = [:], at: [BadgeKind: Int64] = [:]
        for part in (halves.first ?? "").split(separator: ";") {
            let kv = part.split(separator: "=").map(String.init)
            guard kv.count == 2, let k = BadgeKind(rawValue: kv[0]), kinds.contains(k) else { continue }
            let v = kv[1].split(separator: "@").map(String.init)
            guard v.count == 2, let n = Int(v[0]), (0...100_000).contains(n), let t = Int64(v[1]), t >= 0 else { continue }
            c[k] = n
            if t > 0 { at[k] = t }
        }
        let ids = (halves.count > 1 ? halves[1] : "").split(separator: ",").map(String.init).filter { id in
            let p = id.split(separator: ":").map(String.init)
            return p.count == 2 && BadgeKind(rawValue: p[0]) != nil && p[1].count <= 64 && p[1].allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
        return BadgeFacts(counts: c, reachedAt: at, seen: Array(ids.prefix(200)))
    }

    public func encode() -> String {
        Self.kinds.filter { count($0) > 0 }.map { "\($0.rawValue)=\(count($0))@\(reachedAt[$0] ?? 0)" }.joined(separator: ";") + "|" + seen.joined(separator: ",")
    }
}
