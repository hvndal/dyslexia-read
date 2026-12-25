import Foundation
import DRCore

// Lagom Plus, the one-time unlock (docs/CONTRACT-R5.md section 3.1). Foundation only: no StoreKit, no UI.
// StoreKit lives in PurchaseManager.swift. This file holds what the rest of the app needs to decide what is
// free, so it can be tested on Linux and used by code that must not import StoreKit.
//
// Rule that never changes: reading text that is already in the library is never blocked. Plus only gates
// ways of bringing new text in (books, scans, links, shares beyond the free ones) and more to listen to.

/// The App Store product for Lagom Plus. A non-consumable, Family Sharing on.
enum PlusProduct {
    static let id = "com.lagomreader.app.plus"
}

/// What the free app includes, in numbers other screens share.
enum FreeLimits {
    /// Fastest free read-aloud speed. Speeds above this are Plus.
    static let maxTTSRate = Entitlement.freeMaxTTSRate
    /// Slowest read-aloud speed (free).
    static let minTTSRate = 0.7
    /// Shared texts (Share > "Send to reader") that open without Plus. The rest are saved but wait for Plus.
    static let sharedTexts = Entitlement.freeSharedItemLimit
}

/// A Plus feature a screen may ask for. The paywall says which one was tapped, in one calm sentence.
enum PlusFeature: String, CaseIterable, Sendable {
    case books              // EPUB and PDF import
    case shareSaves         // shared texts beyond the free ones
    case fetchLink          // fetch text from a link (online)
    case lockScreenListening
    case sleepTimer
    case fastSpeech         // read-aloud faster than 1.25x
    case personalVoice
    case labs
    case scan               // take photos of a page and read it
    case sounds             // rain, stream, waves and the other sounds from outdoors and machines

    /// One line for the paywall: why the person is here. Already localised.
    var reason: String {
        switch self {
        case .books:
            return String(localized: "Importing EPUB and PDF books is part of Lagom Plus.")
        case .shareSaves:
            return String(localized: "Your shared text is saved. Opening more than 3 shared texts is part of Lagom Plus.")
        case .fetchLink:
            return String(localized: "Fetching text from a link is part of Lagom Plus.")
        case .lockScreenListening:
            return String(localized: "Listening from the Lock Screen is part of Lagom Plus.")
        case .sleepTimer:
            return String(localized: "The sleep timer is part of Lagom Plus.")
        case .fastSpeech:
            return String(localized: "Reading aloud faster than 1.25x is part of Lagom Plus.")
        case .personalVoice:
            return String(localized: "Using your own voice (Personal Voice) is part of Lagom Plus.")
        case .labs:
            return String(localized: "Labs experiments are part of Lagom Plus.")
        case .scan:
            return String(localized: "Reading a printed page with the camera is part of Lagom Plus.")
        case .sounds:
            return String(localized: "Rain, waves and the other sounds are part of Lagom Plus.")
        }
    }
}

/// The last known unlock, kept so the app starts unlocked with no network. PurchaseManager writes it after every
/// StoreKit check; everything else only reads it. A copy goes to the App Group so the Share extension can word
/// its message honestly (it never decides anything from it).
struct PlusEntitlementCache {
    static let key = "lagom.plus.unlocked.v1"

    let defaults: UserDefaults
    let groupDefaults: UserDefaults?

    init(defaults: UserDefaults = .standard, groupDefaults: UserDefaults? = UserDefaults(suiteName: SharedInbox.appGroupID)) {
        self.defaults = defaults
        self.groupDefaults = groupDefaults
    }

    var isPlus: Bool {
        get { defaults.bool(forKey: Self.key) }
        nonmutating set {
            defaults.set(newValue, forKey: Self.key)
            groupDefaults?.set(newValue, forKey: Self.key)
        }
    }
}

/// The free shared texts. The first `FreeLimits.sharedTexts` texts that arrive through Share open as usual.
/// Later ones are still saved (nothing is lost) and are marked as waiting for Plus. Once Plus is unlocked
/// nothing is waiting. A text that was ever free stays free.
struct SharedAllowance {
    static let usedKey = "lagom.shared.freeUsed.v1"
    static let lockedKey = "lagom.shared.waitingForPlus.v1"

    let defaults: UserDefaults
    let groupDefaults: UserDefaults?

    init(defaults: UserDefaults = .standard, groupDefaults: UserDefaults? = UserDefaults(suiteName: SharedInbox.appGroupID)) {
        self.defaults = defaults
        self.groupDefaults = groupDefaults
    }

    /// How many free shared texts have been used (never more than the limit).
    var usedFree: Int { max(0, defaults.integer(forKey: Self.usedKey)) }

    /// Free shared texts left.
    var remainingFree: Int { max(0, FreeLimits.sharedTexts - usedFree) }

    /// Documents saved from Share that wait for Plus.
    var waitingIDs: Set<UUID> {
        let raw = defaults.stringArray(forKey: Self.lockedKey) ?? []
        return Set(raw.compactMap { UUID(uuidString: $0) })
    }

    /// A text arrived through Share and was saved as `id`. Returns true if it opens now, false if it waits for Plus.
    @discardableResult
    func register(_ id: UUID, isPlus: Bool) -> Bool {
        if isPlus { return true }
        let used = usedFree
        if used < FreeLimits.sharedTexts {
            defaults.set(used + 1, forKey: Self.usedKey)
            groupDefaults?.set(used + 1, forKey: Self.usedKey)
            return true
        }
        var waiting = waitingIDs
        waiting.insert(id)
        store(waiting)
        return false
    }

    /// True when `id` was saved from Share past the free ones and Plus is not unlocked.
    func isWaiting(_ id: UUID, isPlus: Bool) -> Bool {
        !isPlus && waitingIDs.contains(id)
    }

    /// The document was deleted: forget it.
    func forget(_ id: UUID) {
        var waiting = waitingIDs
        guard waiting.remove(id) != nil else { return }
        store(waiting)
    }

    private func store(_ ids: Set<UUID>) {
        if ids.isEmpty {
            defaults.removeObject(forKey: Self.lockedKey)
        } else {
            defaults.set(ids.map { $0.uuidString }.sorted(), forKey: Self.lockedKey)
        }
    }
}
