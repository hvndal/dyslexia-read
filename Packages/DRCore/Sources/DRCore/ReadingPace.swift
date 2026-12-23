import Foundation

/// How fast this person reads, for "About 12 minutes left" (CONTRACT-R5 section 2.7). It learns slowly from page turns
/// and scroll stops, and throws away what cannot be reading: leafing through, or a phone left on the table.
public struct ReadingPace: Codable, Equatable, Sendable {
    public private(set) var wordsPerMinute: Double

    public static let startWordsPerMinute: Double = 150
    public static let range: ClosedRange<Double> = 60...400
    /// Shorter or longer gaps between two page turns say nothing about reading.
    public static let gapRange: ClosedRange<Double> = 2...300
    /// Rates outside this are not reading at all, so they are ignored rather than pulled into `range`.
    static let believable: ClosedRange<Double> = 30...700
    /// Weight of one full sample (100 words or more).
    static let learning = 0.1
    public static let storageKey = "lagom.pace.v1"

    public init() {
        wordsPerMinute = Self.startWordsPerMinute
    }

    /// `words` were on screen for `seconds`. Returns true when the sample counted.
    @discardableResult
    public mutating func record(words: Int, seconds: Double) -> Bool {
        guard words > 0, seconds.isFinite, Self.gapRange.contains(seconds) else { return false }
        let rate = Double(words) * 60 / seconds
        guard Self.believable.contains(rate) else { return false }
        let sample = min(max(rate, Self.range.lowerBound), Self.range.upperBound)
        let weight = Self.learning * min(1, Double(words) / 100)
        wordsPerMinute += (sample - wordsPerMinute) * weight
        return true
    }

    /// Minutes to read `words`, at least 1.
    public func minutes(for words: Int) -> Int {
        max(1, Int((Double(max(words, 0)) / wordsPerMinute).rounded()))
    }

    private enum CodingKeys: String, CodingKey { case wordsPerMinute }

    public init(from decoder: Decoder) throws {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self),
              let v = try? c.decode(Double.self, forKey: .wordsPerMinute), v.isFinite else { return }
        wordsPerMinute = min(max(v, Self.range.lowerBound), Self.range.upperBound)
    }

    public static func load(_ defaults: UserDefaults = .standard) -> ReadingPace {
        guard let data = defaults.data(forKey: storageKey),
              let p = try? JSONDecoder().decode(ReadingPace.self, from: data) else {
            return ReadingPace()
        }
        return p
    }

    public func save(_ defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
