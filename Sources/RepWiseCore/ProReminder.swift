import Foundation

/// When to remind someone that Pro is about to renew: before free days end, and well before a yearly plan renews.
/// Same rules as ProReminder.kt; the Terms promise these days.
public enum ProReminder {
    public static let day: Int64 = 86_400_000
    /// The in-app card shows from 5 days before free days end; the notification comes 3 days before.
    public static let firstFrom: Int64 = 5, firstNotify: Int64 = 3
    /// Yearly renewal: the card shows from 90 to 60 days before; the notification comes 75 days before.
    public static let yearlyFrom: Int64 = 90, yearlyTo: Int64 = 60, yearlyNotify: Int64 = 75

    /// A gift from Ironcue (no store, no card, never renews): the card and the notification come a week before it ends.
    public static let giftFrom: Int64 = 7

    public struct Plan: Equatable, Sendable {
        public let endsAt: Int64, autoRenew: Bool, yearly: Bool, free: Bool, gift: Bool
        public let price: String?
        /// The plan it renews as is yearly (a free year-plan trial renews as a year).
        public init(endsAt: Int64, autoRenew: Bool, yearly: Bool, free: Bool, price: String? = nil, gift: Bool = false) {
            self.endsAt = endsAt; self.autoRenew = autoRenew; self.yearly = yearly; self.free = free; self.price = price; self.gift = gift
        }
    }

    /// Stable per renewal, so closing the card keeps it closed until the next one.
    public static func key(_ p: Plan) -> String { (p.gift ? "gift-" : p.free ? "first-" : "yearly-") + String(p.endsAt / day) }

    public static func due(_ p: Plan?, now: Int64) -> Bool {
        guard let p, p.endsAt > now else { return false }
        let left = p.endsAt - now
        if p.gift { return left <= giftFrom * day }
        guard p.autoRenew else { return false }
        return p.free ? left <= firstFrom * day : p.yearly && left <= yearlyFrom * day && left >= yearlyTo * day
    }

    /// When to send the notification; nil if that moment has passed or there's nothing to say.
    public static func notifyAt(_ p: Plan?, now: Int64) -> Int64? {
        if let p, p.gift { let at = p.endsAt - giftFrom * day; return at > now ? at : nil }
        guard let p, p.autoRenew, p.free || p.yearly else { return nil }
        let at = p.endsAt - (p.free ? firstNotify : yearlyNotify) * day
        return at > now ? at : nil
    }
}
