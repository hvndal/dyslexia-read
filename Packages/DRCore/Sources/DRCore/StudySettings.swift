import Foundation

/// How a study session is cut into reading and rest (CONTRACT-R5 section 2.7).
public struct StudyPlan: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case short, classic, long, chapter, own
    }

    public var kind: Kind
    /// Minutes of reading in one round. Not used by `.chapter`, which ends with the chapter.
    public var readMinutes: Int
    public var restMinutes: Int
    public var rounds: Int

    public init(kind: Kind, readMinutes: Int, restMinutes: Int, rounds: Int) {
        self.kind = kind
        self.readMinutes = readMinutes
        self.restMinutes = restMinutes
        self.rounds = rounds
    }

    public static let short = StudyPlan(kind: .short, readMinutes: 10, restMinutes: 3, rounds: 2)
    public static let classic = StudyPlan(kind: .classic, readMinutes: 25, restMinutes: 5, rounds: 4)
    public static let long = StudyPlan(kind: .long, readMinutes: 50, restMinutes: 10, rounds: 2)
    /// To the end of the chapter: one round without a time limit.
    public static let chapter = StudyPlan(kind: .chapter, readMinutes: 0, restMinutes: 0, rounds: 1)

    /// Limits of "My own session".
    public static let ownReadRange: ClosedRange<Int> = 5...60
    public static let ownRestRange: ClosedRange<Int> = 1...30
    public static let ownRoundsRange: ClosedRange<Int> = 1...8

    /// Numbers a session can run with, whatever was stored.
    func sanitized() -> StudyPlan {
        var p = self
        p.readMinutes = kind == .chapter ? 0 : min(max(readMinutes, 1), 600)
        p.restMinutes = min(max(restMinutes, 0), 600)
        p.rounds = min(max(rounds, 1), 99)
        return p
    }

    /// Numbers inside what "My own session" offers.
    func asOwn() -> StudyPlan {
        func clamp(_ v: Int, _ r: ClosedRange<Int>) -> Int { min(max(v, r.lowerBound), r.upperBound) }
        return StudyPlan(kind: .own, readMinutes: clamp(readMinutes, Self.ownReadRange),
                         restMinutes: clamp(restMinutes, Self.ownRestRange), rounds: clamp(rounds, Self.ownRoundsRange))
    }
}

/// What the Study screen remembers. Tolerant like `ReaderSettings`: a damaged field keeps its default and takes
/// nothing else with it.
public struct StudySettings: Codable, Equatable, Sendable {
    public var plan: StudyPlan
    /// "My own session".
    public var own: StudyPlan
    /// A `StudySound` raw value; empty for silence, which is the default.
    public var sound: String
    public var volume: Double
    public var quieterWhileListening: Bool
    public var finishSentence: Bool
    public var chime: Bool
    public var notify: Bool
    public var keepAwake: Bool
    public var lastDocumentID: UUID?
    /// The running session, so it survives the app being closed.
    public var active: StudySession?

    public static let volumeRange: ClosedRange<Double> = 0.1...1
    public static let defaultVolume = 0.3
    public static let storageKey = "lagom.study.v1"

    public init() {
        plan = .classic
        own = StudyPlan(kind: .own, readMinutes: 20, restMinutes: 5, rounds: 3)
        sound = ""
        volume = Self.defaultVolume
        quieterWhileListening = true
        finishSentence = true
        chime = true
        notify = false
        keepAwake = true
        lastDocumentID = nil
        active = nil
    }

    /// The chosen sound, or nil for silence (also for an id this version does not know).
    public var studySound: StudySound? { StudySound(rawValue: sound) }

    public mutating func sanitize() {
        own = own.asOwn()
        plan = plan.kind == .own ? plan.asOwn() : plan.sanitized()
        volume = volume.isFinite ? min(max(volume, Self.volumeRange.lowerBound), Self.volumeRange.upperBound) : Self.defaultVolume
    }

    public static func load(_ defaults: UserDefaults = .standard) -> StudySettings {
        guard let data = defaults.data(forKey: storageKey),
              let s = try? JSONDecoder().decode(StudySettings.self, from: data) else {
            return StudySettings()
        }
        return s
    }

    public func save(_ defaults: UserDefaults = .standard) {
        var copy = self
        copy.sanitize()
        guard let data = try? JSONEncoder().encode(copy) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    private enum CodingKeys: String, CodingKey {
        case plan, own, sound, volume, quieterWhileListening, finishSentence, chime, notify, keepAwake, lastDocumentID, active
    }

    public init(from decoder: Decoder) throws {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        func get<T: Decodable>(_ key: CodingKeys, _ current: T) -> T {
            ((try? c.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? current
        }
        plan = get(.plan, plan)
        own = get(.own, own)
        sound = get(.sound, sound)
        volume = get(.volume, volume)
        quieterWhileListening = get(.quieterWhileListening, quieterWhileListening)
        finishSentence = get(.finishSentence, finishSentence)
        chime = get(.chime, chime)
        notify = get(.notify, notify)
        keepAwake = get(.keepAwake, keepAwake)
        lastDocumentID = get(.lastDocumentID, lastDocumentID)
        active = get(.active, active)
        sanitize()
    }
}
