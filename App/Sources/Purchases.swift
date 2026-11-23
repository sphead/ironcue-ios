import Foundation
import StoreKit
import RepWiseCore

/// RepWise Pro on the App Store: two auto-renewing subscriptions in one group ("RepWise Pro"),
/// com.repwise.app.pro.monthly and com.repwise.app.pro.yearly, each with a 7-day free-trial introductory offer.
/// Set them up in App Store Connect > Subscriptions; prices and regional prices come from there.
@MainActor
@Observable
final class Purchases {
    static let monthlyId = "com.repwise.app.pro.monthly"
    static let yearlyId = "com.repwise.app.pro.yearly"

    enum Status { case loading, ready, unavailable }

    private(set) var products: [Product] = []
    private(set) var status: Status = .loading
    private(set) var entitled = false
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
            let list = try await Product.products(for: [Self.yearlyId, Self.monthlyId])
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
            message = entitled ? tr("Pro restored on this iPhone.") : tr("No RepWise Pro subscription found for this Apple Account.")
        } catch {
            message = tr("Couldn't reach the App Store. Check your connection and try again.")
        }
    }

    func refreshEntitlement() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.revocationDate == nil,
               t.productID == Self.monthlyId || t.productID == Self.yearlyId {
                active = true
            }
        }
        entitled = active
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
