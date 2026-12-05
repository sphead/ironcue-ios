import Foundation

/// When the app may offer the store's rating prompt: at most twice, at least 60 days apart.
public enum ReviewRules {
    public static let maxAsks = 2
    public static let gapMs: Int64 = 60 * 86_400_000

    public static func shouldAsk(asks: Int, lastAt: Int64, now: Int64) -> Bool {
        asks < maxAsks && (asks == 0 || now - lastAt >= gapMs)
    }
}
