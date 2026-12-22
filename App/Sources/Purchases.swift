import Foundation
import StoreKit
import RepWiseCore

/// Ironcue Pro on the App Store: two auto-renewing subscriptions in one group ("Ironcue Pro"),
/// com.ironcue.app.pro.monthly and com.ironcue.app.pro.yearly, each with a 7-day free-trial introductory offer.
/// Set them up in App Store Connect > Subscriptions; prices and regional prices come from there.
@MainActor
@Observable
final class Purchases {
    static let monthlyId = "com.ironcue.app.pro.monthly"
    static let yearlyId = "com.ironcue.app.pro.yearly"
    /// Pro for life: a non-consumable in-app purchase (pay once).
    static let lifetimeId = "com.ironcue.app.pro.lifetime"

    enum Status { case loading, ready, unavailable }

    private(set) var products: [Product] = []
    private(set) var lifetime: Product?
    private(set) var status: Status = .loading
    private(set) var entitled = false
    /// The current subscription's next renewal, for the reminder card and notification.
    private(set) var renewal: ProReminder.Plan?
    /// Free-trial eligibility per product id (Apple gives one trial per subscription group).
    private(set) var trialDays: [String: Int] = [:]
    var message: String?

    private var updates: Task<Void, Never>?

    init() {
        // Renewals, refunds and purchases made on another device arrive here.
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refreshEntitlement()
            }
        }
        Task { await load() }
    }

    func load() async {
        await refreshEntitlement()
        do {
            let all = try await Product.products(for: [Self.yearlyId, Self.monthlyId, Self.lifetimeId])
            lifetime = all.first { $0.id == Self.lifetimeId }
            let list = all.filter { $0.id != Self.lifetimeId }
            products = list.sorted { ($0.subscription?.subscriptionPeriod.unit == .year ? 0 : 1) < ($1.subscription?.subscriptionPeriod.unit == .year ? 0 : 1) }
            var trials: [String: Int] = [:]
            for p in products {
                if let offer = p.subscription?.introductoryOffer, offer.paymentMode == .freeTrial,
                   await p.subscription?.isEligibleForIntroOffer == true {
                    trials[p.id] = Self.days(offer.period)
                }
            }
            trialDays = trials
            status = products.isEmpty ? .unavailable : .ready
            await refreshRenewal()
        } catch {
            status = .unavailable
        }
    }

    func buy(_ product: Product) async {
        do {
            switch try await product.purchase() {
            case .success(let result):
                if case .verified(let t) = result {
                    await t.finish()
                    await refreshEntitlement()
                } else {
                    message = tr("The purchase couldn't be verified. You weren't charged.")
                }
            case .userCancelled, .pending: break
            @unknown default: break
            }
        } catch {
            message = tr("The purchase didn't go through. You weren't charged.")
        }
    }

    /// "Restore purchases": syncs with the App Store, then re-checks what this Apple Account owns.
    func restore() async {
        do {
            try await AppStore.sync()
            await refreshEntitlement()
            message = entitled ? tr("Pro restored on this iPhone.") : tr("No Ironcue Pro purchase found for this Apple Account.")
        } catch {
            message = tr("Couldn't reach the App Store. Check your connection and try again.")
        }
    }

    func refreshEntitlement() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.revocationDate == nil,
               t.productID == Self.monthlyId || t.productID == Self.yearlyId || t.productID == Self.lifetimeId {
                active = true
            }
        }
        entitled = active
        await refreshRenewal()
    }

    private func refreshRenewal() async {
        guard let group = products.first?.subscription?.subscriptionGroupID,
              let list = try? await Product.SubscriptionInfo.status(for: group) else { return }
        var found: ProReminder.Plan?
        for s in list where s.state == .subscribed || s.state == .inGracePeriod {
            guard case .verified(let t) = s.transaction, case .verified(let r) = s.renewalInfo, let ends = t.expirationDate else { continue }
            let next = r.autoRenewPreference ?? t.productID
            found = .init(endsAt: Int64(ends.timeIntervalSince1970 * 1000), autoRenew: r.willAutoRenew, yearly: next == Self.yearlyId,
                          free: t.offerType == .introductory || t.offerType == .code,
                          price: products.first { $0.id == next }?.displayPrice)
        }
        renewal = found
    }

    static func days(_ p: Product.SubscriptionPeriod) -> Int {
        switch p.unit {
        case .day: return p.value
        case .week: return p.value * 7
        case .month: return p.value * 30
        case .year: return p.value * 365
        @unknown default: return 7
        }
    }
}
