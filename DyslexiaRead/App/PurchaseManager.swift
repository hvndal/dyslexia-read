import Foundation
import Observation
import StoreKit

/// Lagom Plus through StoreKit 2 (docs/CONTRACT-R4.md section 6). One non-consumable product, Family Sharing on,
/// no subscription, no account of our own. Apple handles payment; the app never sees payment details.
///
/// - `isPlus` starts from the cached value (`PlusEntitlementCache`) so the app opens unlocked offline, then is
///   confirmed from `Transaction.currentEntitlements` and kept current by the `Transaction.updates` listener
///   (purchases on another device, Family Sharing, Ask to Buy approvals, refunds).
/// - `start()` runs once at launch (DyslexiaReadApp). It is safe to call again.
/// - Nothing here shows an alert. `statusMessage` is a calm, already-localised line the Plus screen shows inline.
///
/// Use `PurchaseManager.shared`, which RootView also puts in the environment (`@Environment(PurchaseManager.self)`).
/// Written without Xcode: unverified until the CI build.
@MainActor
@Observable
final class PurchaseManager {
    static let shared = PurchaseManager()

    enum Activity: Equatable {
        case idle
        case loadingProducts
        case purchasing
        case restoring
    }

    /// True when Lagom Plus is unlocked (bought, restored, or shared by the family).
    private(set) var isPlus: Bool

    /// The products loaded from the App Store. Holds Lagom Plus once it loads.
    private(set) var products: [Product] = []

    /// Lagom Plus, when it has loaded.
    var plusProduct: Product? { products.first { $0.id == PlusProduct.id } }

    /// The one-time price as the App Store shows it in the person's currency ("$7.99"). Nil until loaded.
    var displayPrice: String? { plusProduct?.displayPrice }

    /// What the store is doing now. The Plus screen says it in words (no spinner).
    private(set) var activity: Activity = .idle

    /// A calm note after a purchase, restore or failed load. Already localised. Nil when there is nothing to say.
    private(set) var statusMessage: String?

    /// True when the product could not be loaded (offline, or the App Store did not answer).
    private(set) var productLoadFailed = false

    @ObservationIgnored private let cache: PlusEntitlementCache
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init(cache: PlusEntitlementCache = PlusEntitlementCache()) {
        self.cache = cache
        self.isPlus = cache.isPlus
        #if DEBUG
        if Self.forcePlusForRecording { self.isPlus = true }
        #endif
    }

    #if DEBUG
    private static var forcePlusForRecording: Bool { ProcessInfo.processInfo.arguments.contains("-LagomPlus") }
    #endif

    /// Starts listening for transactions and checks what the person owns. Call once at launch.
    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(result)
            }
        }
        Task { [weak self] in
            await self?.refreshEntitlements()
            await self?.loadProducts()
        }
    }

    // MARK: Products

    /// Loads Lagom Plus from the App Store (or the Lagom.storekit file in Xcode). Safe to call again.
    func loadProducts() async {
        guard activity == .idle || activity == .loadingProducts else { return }
        if plusProduct != nil { return }
        activity = .loadingProducts
        defer { if activity == .loadingProducts { activity = .idle } }
        do {
            let loaded = try await Product.products(for: [PlusProduct.id])
            products = loaded
            productLoadFailed = loaded.isEmpty
        } catch {
            productLoadFailed = true
        }
    }

    // MARK: Purchase

    /// "Unlock". Shows Apple's own purchase confirmation. Returns true when Plus is unlocked afterwards.
    @discardableResult
    func purchase() async -> Bool {
        guard activity == .idle else { return isPlus }
        statusMessage = nil
        if plusProduct == nil { await loadProducts() }
        guard let product = plusProduct else {
            statusMessage = String(localized: "Could not reach the App Store. Check your connection and try again.")
            return isPlus
        }
        activity = .purchasing
        defer { activity = .idle }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    await refreshEntitlements()
                    if !isPlus, transaction.productID == PlusProduct.id, transaction.revocationDate == nil {
                        setPlus(true)
                    }
                    if isPlus {
                        statusMessage = String(localized: "Lagom Plus is unlocked. Thank you.")
                    }
                case .unverified:
                    statusMessage = String(localized: "The App Store could not confirm this purchase. Nothing was unlocked. Try Restore purchase later.")
                }
            case .pending:
                statusMessage = String(localized: "Waiting for approval. Plus unlocks by itself once the purchase is approved.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            statusMessage = String(localized: "The purchase did not go through. Nothing was charged. You can try again.")
        }
        return isPlus
    }

    /// Drops an old message, so a new offer starts clean.
    func clearStatus() {
        if activity == .idle { statusMessage = nil }
    }

    // MARK: Restore

    /// "Restore purchase". Asks the App Store to sync (it may ask the person to sign in), then checks again.
    func restore() async {
        guard activity == .idle else { return }
        statusMessage = nil
        activity = .restoring
        defer { activity = .idle }
        do {
            try await AppStore.sync()
        } catch {
            // A cancelled sign-in also lands here. What is already on the device is still checked below.
        }
        await refreshEntitlements()
        statusMessage = isPlus
            ? String(localized: "Lagom Plus is unlocked. Thank you.")
            : String(localized: "No purchase of Lagom Plus was found for this Apple Account.")
    }

    // MARK: Entitlements

    /// Checks what the person owns right now. Works offline from the device's own records.
    func refreshEntitlements() async {
        var owned = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productID == PlusProduct.id && transaction.revocationDate == nil {
                owned = true
            }
        }
        setPlus(owned)
    }

    private func handle(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        if transaction.productID == PlusProduct.id {
            if transaction.revocationDate == nil {
                setPlus(true)
            } else {
                // Refunded, or no longer shared by the family: check everything again.
                await refreshEntitlements()
            }
        }
        await transaction.finish()
    }

    private func setPlus(_ value: Bool) {
        #if DEBUG
        // The preview-video job (preview.yml) shows Plus features. Compiled out of release builds.
        let value = value || Self.forcePlusForRecording
        #endif
        if isPlus != value { isPlus = value }
        cache.isPlus = value
    }
}
