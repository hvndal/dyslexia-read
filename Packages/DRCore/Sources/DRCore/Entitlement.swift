import Foundation

// Lagom Plus, the one-time unlock (CONTRACT-R4 section 6). Pure rules only; StoreKit lives in the app
// (PurchaseManager). Names differ from the app's own `PlusFeature` / `FreeLimits` / `SharedAllowance` on purpose so
// neither shadows the other; Plus raw values equal the app's `PlusFeature` raw values so the two bridge by rawValue.
// Rule that never changes: reading text already in the library is never blocked.

/// Everything the free / Plus split talks about, exactly as CONTRACT-R4 section 6 lists it.
public enum LagomFeature: String, CaseIterable, Codable, Sendable {
    // Free
    /// The reader itself, including opening anything already in the library.
    case reader
    /// Gray bar and the other reading guides.
    case rulers
    /// Page colours (themes) and the dimmer.
    case pageColors
    /// Letter, line, paragraph spacing and densities.
    case spacing
    /// Paste, and .txt / .md import.
    case pasteAndTextImport
    /// Read aloud at 0.7x-1.25x with highlight.
    case readAloud
    /// Press and hold a word to hear it.
    case hearWord
    /// Look up (the system dictionary).
    case lookUp
    /// "Where was I?"
    case recap
    /// The Comfort filter.
    case comfortFilter
    /// "Find my fastest font".
    case fontTest
    case restReminder
    /// The study timer with all its plans (CONTRACT-R5 section 3.1), with the four plain noises.
    case study
    /// The Scroll layout.
    case scrolling
    /// The free picture books.
    case freeBooks
    /// Search inside a text.
    case search
    /// The "Try" section.
    case compare

    // Plus (raw values match the app's PlusFeature)
    /// EPUB and PDF import.
    case books
    /// Opening Share extension saves beyond the free ones (saving itself is always free).
    case shareSaves
    case fetchLink
    case lockScreenListening
    case sleepTimer
    /// Read aloud faster than 1.25x.
    case fastSpeech
    case personalVoice
    case labs
    /// Scan a page with the camera or from a photo.
    case scan
    /// Rain, Stream, Waves and the other nature and machine sounds (`StudySound.isPlus`).
    case sounds

    /// True for features that need Lagom Plus.
    public var requiresPlus: Bool { Entitlement.plusFeatures.contains(self) }
}

public enum Entitlement {
    /// The non-consumable product (Family Sharing on).
    public static let productID = "com.lagomreader.app.plus"
    /// Fastest free read-aloud speed (inclusive).
    public static let freeMaxTTSRate: Double = 1.25
    /// Shared items that open without Plus. Later ones are saved and wait.
    public static let freeSharedItemLimit: Int = 3

    public static let freeFeatures: [LagomFeature] = [
        .reader, .rulers, .pageColors, .spacing, .pasteAndTextImport, .readAloud, .hearWord, .lookUp, .recap,
        // Comfort for the eyes and finding a readable font are never sold.
        .comfortFilter, .fontTest, .restReminder,
        .study, .scrolling, .freeBooks, .search, .compare,
    ]
    public static let plusFeatures: [LagomFeature] = [
        .books, .shareSaves, .fetchLink, .lockScreenListening, .sleepTimer, .fastSpeech,
        .personalVoice, .labs, .scan, .sounds,
    ]

    /// Free features are always allowed; Plus features only with Plus.
    public static func isAllowed(_ feature: LagomFeature, isPlus: Bool) -> Bool {
        isPlus || !plusFeatures.contains(feature)
    }

    /// True when `rate` may be used: anything with Plus, up to 1.25x without.
    public static func isAllowed(ttsRate rate: Double, isPlus: Bool) -> Bool {
        isPlus || (rate.isFinite && rate <= freeMaxTTSRate + 1e-9)
    }

    /// The speed to actually speak at: `rate` with Plus, otherwise at most 1.25x. The stored setting is not changed.
    public static func allowedTTSRate(_ rate: Double, isPlus: Bool) -> Double {
        guard rate.isFinite else { return 1.0 }
        return isPlus ? rate : min(rate, freeMaxTTSRate)
    }
}

/// The free shared items (simple counter, CONTRACT-R4 section 6). The first `Entitlement.freeSharedItemLimit` items
/// that arrive through Share open as usual; later ones are still saved and wait for Plus. An item that was ever free
/// stays free, and with Plus nothing waits. Codable (tolerant) so the app can keep it in UserDefaults.
public struct FreeShareCounter: Codable, Equatable, Sendable {
    /// Items that opened free, in arrival order.
    public private(set) var freeIDs: [String]
    /// Items saved past the free ones.
    public private(set) var waitingIDs: [String]

    public init() {
        freeIDs = []
        waitingIDs = []
    }

    public var usedFree: Int { min(freeIDs.count, Entitlement.freeSharedItemLimit) }
    public var remainingFree: Int { max(0, Entitlement.freeSharedItemLimit - freeIDs.count) }

    /// A shared item was saved as `id`. Returns true when it opens now, false when it waits for Plus.
    /// Registering the same id again gives the same answer and changes nothing (unless Plus arrived meanwhile).
    @discardableResult
    public mutating func register(_ id: String, isPlus: Bool) -> Bool {
        if freeIDs.contains(id) { return true }
        if waitingIDs.contains(id) { return isPlus }
        if isPlus { return true }
        if freeIDs.count < Entitlement.freeSharedItemLimit {
            freeIDs.append(id)
            return true
        }
        waitingIDs.append(id)
        return false
    }

    /// True when `id` may be opened. Only items that arrived past the free ones, without Plus, wait.
    public func canOpen(_ id: String, isPlus: Bool) -> Bool {
        isPlus || !waitingIDs.contains(id)
    }

    /// The item was deleted: it no longer waits. (A used free slot is not given back, so deleting is not a loophole.)
    public mutating func forget(_ id: String) {
        waitingIDs.removeAll { $0 == id }
    }

    private enum CodingKeys: String, CodingKey { case freeIDs, waitingIDs }

    public init(from decoder: Decoder) throws {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        freeIDs = ((try? c.decodeIfPresent([String].self, forKey: .freeIDs)) ?? nil) ?? []
        waitingIDs = ((try? c.decodeIfPresent([String].self, forKey: .waitingIDs)) ?? nil) ?? []
        waitingIDs.removeAll { freeIDs.contains($0) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(freeIDs, forKey: .freeIDs)
        try c.encode(waitingIDs, forKey: .waitingIDs)
    }
}
