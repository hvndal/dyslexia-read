import Foundation

// "Try" (CONTRACT-R5 section 2.9): two ways of showing the same kind of text, one after the other, and the person says
// which was nicer. No score and no claim about how well anyone reads. Results never leave the phone.

public enum CompareTopic: String, CaseIterable, Codable, Sendable {
    case letters, spacing, pageColor, guide, listening
}

public struct CompareRound: Equatable, Sendable {
    public var text: String
    /// True when look A is shown first in this round.
    public var firstIsA: Bool

    public init(text: String, firstIsA: Bool) {
        self.text = text
        self.firstIsA = firstIsA
    }
}

public struct ComparePlan: Equatable, Sendable {
    static let maxRounds = 100

    /// The rounds of one comparison. Each look comes first in half of them (2 and 3 of 5), no text comes twice in a row
    /// (when there are two different ones), and the same seed gives the same plan.
    public static func make(texts: [String], rounds: Int = 5, seed: UInt64) -> [CompareRound] {
        var unique: [String] = []
        for t in texts where !t.isEmpty && !unique.contains(t) { unique.append(t) }
        let count = min(max(rounds, 0), maxRounds)
        guard !unique.isEmpty, count > 0 else { return [] }
        var random = SeededRandom(seed: seed)
        let half = count / 2 + (count % 2 == 1 && random.next() & 1 == 0 ? 1 : 0)
        var orders = Array(repeating: true, count: half) + Array(repeating: false, count: count - half)
        orders.shuffle(using: &random)
        var deck: [String] = []
        var last: String?
        return orders.map { firstIsA in
            if deck.isEmpty {
                deck = unique.shuffled(using: &random)
                if deck.count > 1, deck.last == last { deck.swapAt(0, deck.count - 1) }
            }
            let text = deck.removeLast()
            last = text
            return CompareRound(text: text, firstIsA: firstIsA)
        }
    }
}

public enum CompareAnswer: String, Codable, Sendable {
    case first, second, same
}

public struct CompareResult: Codable, Equatable, Sendable {
    public var topic: CompareTopic
    /// The two looks compared, as ids the app understands (a font id, a theme id, a spacing density...).
    public var a: String
    public var b: String
    public var forA: Int
    public var forB: Int
    public var same: Int
    public var date: Date

    public static let storageKey = "lagom.try.v1"

    public init(topic: CompareTopic, a: String, b: String, forA: Int, forB: Int, same: Int, date: Date) {
        self.topic = topic
        self.a = a
        self.b = b
        self.forA = forA
        self.forB = forB
        self.same = same
        self.date = date
    }

    /// Counts the answers of a comparison: "first" and "second" mean what was shown first and second in that round.
    /// Rounds without an answer are not counted.
    public init(topic: CompareTopic, a: String, b: String, rounds: [CompareRound], answers: [CompareAnswer], date: Date) {
        self.init(topic: topic, a: a, b: b, forA: 0, forB: 0, same: 0, date: date)
        for (round, answer) in zip(rounds, answers) {
            if answer == .same {
                same += 1
            } else if (answer == .first) == round.firstIsA {
                forA += 1
            } else {
                forB += 1
            }
        }
    }

    /// "a" or "b" when it won by at least 2 rounds, otherwise nil: "They felt the same".
    public var winner: String? {
        let (difference, overflow) = forA.subtractingReportingOverflow(forB)
        if overflow { return forA > forB ? "a" : "b" }
        if difference >= 2 { return "a" }
        if difference <= -2 { return "b" }
        return nil
    }

    /// Every kept result, oldest first. One that cannot be read does not take the others with it.
    public static func load(_ defaults: UserDefaults = .standard) -> [CompareResult] {
        struct Lossy: Decodable {
            let value: CompareResult?
            init(from decoder: Decoder) throws { value = try? CompareResult(from: decoder) }
        }
        guard let data = defaults.data(forKey: storageKey),
              let list = try? JSONDecoder().decode([Lossy].self, from: data) else { return [] }
        return list.compactMap(\.value)
    }

    public static func save(_ results: [CompareResult], _ defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(results) else { return }
        defaults.set(data, forKey: storageKey)
    }
}

/// SplitMix64: small, fast and the same on every system, so a seed always gives the same plan or sound.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 0 ..< 1
    mutating func unit() -> Double { Double(next() >> 11) * (1.0 / 9_007_199_254_740_992) }

    mutating func between(_ low: Double, _ high: Double) -> Double { low + (high - low) * unit() }
}
