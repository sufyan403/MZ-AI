//
//  PurchaseManager.swift
//  MZ-AI-Workspace
//
//  Muse Pro through StoreKit 2: loads the subscriptions, buys them,
//  verifies every transaction (StoreKit's signed JWS — unverified ones are
//  ignored), finishes them, follows renewals / refunds / Ask to Buy while
//  the app runs, and restores. `isPro` is the one thing the app checks.
//
//  For testing, the scheme runs with `Muse.storekit` (Product › Scheme ›
//  Edit Scheme › Run › Options › StoreKit Configuration). Manage test
//  purchases in Xcode with Debug › StoreKit › Manage Transactions.
//

import Foundation
import StoreKit
import Observation
import os

/// The product ids — match these in App Store Connect.
enum ProductID {
    static let weekly = "com.mz.ai.weekly"
    static let monthly = "com.mz.ai.monthly"
    static let yearly = "com.mz.ai.yearly"

    static let all = [weekly, monthly, yearly]
}

@MainActor
@Observable
final class PurchaseManager {

    enum LoadState: Equatable {
        case idle, loading, loaded, failed(String)
    }

    enum PurchaseOutcome {
        case purchased, pending, cancelled
    }

    /// Products in display order (weekly, monthly, yearly).
    private(set) var products: [Product] = []
    private(set) var loadState: LoadState = .idle
    /// True while a purchase or restore is in flight.
    private(set) var isWorking = false
    /// The active subscription product id, if any.
    private(set) var activeProductID: String?
    /// Set once entitlements have been checked at least once this launch.
    private(set) var hasCheckedEntitlements = false

    var isPro: Bool { activeProductID != nil }

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "co.mz.ai.workspace", category: "purchases")

    deinit {
        updatesTask?.cancel()
    }

    // MARK: Launch

    /// Starts listening for transactions, checks what the user owns, and
    /// loads the products — in that order, so `isPro` is right as early as possible.
    func start() async {
        if updatesTask == nil {
            updatesTask = listenForTransactions()
        }
        await refreshEntitlements()
        await loadProducts()
    }

    // MARK: Products

    func loadProducts() async {
        guard loadState != .loading else { return }
        loadState = .loading
        do {
            let fetched = try await Product.products(for: ProductID.all)
            products = ProductID.all.compactMap { id in fetched.first { $0.id == id } }
            loadState = products.isEmpty
                ? .failed("No plans are available right now.")
                : .loaded
            log.info("Loaded \(self.products.count) products")
        } catch {
            loadState = .failed("Plans couldn't be loaded. Check your connection and try again.")
            log.error("Product load failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func product(_ id: String) -> Product? {
        products.first { $0.id == id }
    }

    // MARK: Purchase

    /// Buys a product. Throws only for real failures; cancelling isn't one.
    func purchase(_ product: Product) async throws -> PurchaseOutcome {
        isWorking = true
        defer { isWorking = false }

        let result = try await product.purchase()
        switch result {
        case .success(let verification):
            let transaction = try checkVerified(verification)
            await transaction.finish()
            await refreshEntitlements()
            log.info("Purchased \(transaction.productID, privacy: .public)")
            return .purchased
        case .pending:
            // Ask to Buy or Strong Customer Authentication — it arrives later
            // through `Transaction.updates`.
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    /// Restore Purchases: syncs with the App Store, then re-reads entitlements.
    /// Returns true when an active subscription was found.
    @discardableResult
    func restore() async throws -> Bool {
        isWorking = true
        defer { isWorking = false }
        try await AppStore.sync()
        await refreshEntitlements()
        return isPro
    }

    // MARK: Entitlements

    /// Reads the user's current, verified, unrevoked, unexpired subscription.
    func refreshEntitlements() async {
        var active: String?
        for await result in Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result),
                  ProductID.all.contains(transaction.productID),
                  transaction.revocationDate == nil
            else { continue }
            if let expiry = transaction.expirationDate, expiry < .now { continue }
            active = transaction.productID
        }
        activeProductID = active
        hasCheckedEntitlements = true
    }

    /// Renewals, refunds, Ask to Buy approvals and purchases made on another
    /// device arrive here while the app is running.
    private func listenForTransactions() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if let transaction = try? self.checkVerified(result) {
                    await transaction.finish()
                }
                await self.refreshEntitlements()
            }
        }
    }

    /// StoreKit signs every transaction; only verified ones count.
    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let value):
            return value
        case .unverified(_, let error):
            log.error("Unverified transaction: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    // MARK: Display helpers

    var activePlanName: String? {
        activeProductID.flatMap(product).map(Self.planName)
    }

    /// "Weekly", "Monthly", "Yearly" — from the product id, since every
    /// plan shares one display name in App Store Connect.
    static func planName(_ product: Product) -> String {
        switch product.id {
        case ProductID.weekly: "Weekly"
        case ProductID.monthly: "Monthly"
        case ProductID.yearly: "Yearly"
        default: product.displayName
        }
    }

    /// "$0.77/week" for a monthly or yearly plan.
    func perWeekPrice(_ product: Product) -> String? {
        guard let period = product.subscription?.subscriptionPeriod else { return nil }
        let weeks: Decimal
        switch period.unit {
        case .week: return nil
        case .month: weeks = Decimal(period.value) * 52 / 12
        case .year: weeks = Decimal(period.value) * 52
        case .day: weeks = Decimal(period.value) / 7
        @unknown default: return nil
        }
        guard weeks > 0 else { return nil }
        let perWeek = product.price / weeks
        return perWeek.formatted(product.priceFormatStyle) + "/week"
    }

    /// Yearly saving against paying monthly for a year ("SAVE 67%").
    var yearlySavingsPercent: Int? {
        guard let yearly = product(ProductID.yearly), let monthly = product(ProductID.monthly) else { return nil }
        let monthlyYear = monthly.price * 12
        guard monthlyYear > 0 else { return nil }
        let saving = (monthlyYear - yearly.price) / monthlyYear * 100
        let value = NSDecimalNumber(decimal: saving).intValue
        return value > 0 ? value : nil
    }

    /// "3 days free" when the product has a free-trial introductory offer
    /// the user is still eligible for.
    func freeTrialText(_ product: Product) async -> String? {
        guard let subscription = product.subscription,
              let offer = subscription.introductoryOffer,
              offer.paymentMode == .freeTrial
        else { return nil }
        guard await subscription.isEligibleForIntroOffer else { return nil }
        return "\(offer.period.value) \(Self.unitName(offer.period.unit, count: offer.period.value)) free"
    }

    static func unitName(_ unit: Product.SubscriptionPeriod.Unit, count: Int) -> String {
        let singular: String
        switch unit {
        case .day: singular = "day"
        case .week: singular = "week"
        case .month: singular = "month"
        case .year: singular = "year"
        @unknown default: singular = "period"
        }
        return count == 1 ? singular : singular + "s"
    }

    /// "per week", "per month", "per year".
    static func periodName(_ product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else { return "" }
        if period.value == 1 { return "per \(unitName(period.unit, count: 1))" }
        return "every \(period.value) \(unitName(period.unit, count: period.value))"
    }
}
