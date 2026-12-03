import Foundation

// "Find my fastest font" logic. Pure and deterministic so it can be unit tested without UI.
// The passages themselves live in Content/CalibrationPassages.swift and are passed in as parameters.

/// One comprehension passage with a single multiple-choice question.
public struct CalibrationPassage: Identifiable, Equatable, Sendable {
    public let id: String
    public let text: String
    public let question: String
    public let options: [String]
    public let answerIndex: Int

    public init(id: String, text: String, question: String, options: [String], answerIndex: Int) {
        self.id = id
        self.text = text
        self.question = question
        self.options = options
        self.answerIndex = answerIndex
    }

    /// Whitespace separated words in `text`. Used to turn a reading time into words per minute.
    public var wordCount: Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }
}

/// One planned trial: read `passageId` set in `fontId`.
public struct CalibrationTrial: Equatable, Sendable {
    public let fontId: String
    public let passageId: String

    public init(fontId: String, passageId: String) {
        self.fontId = fontId
        self.passageId = passageId
    }
}

/// What the reader did on one trial.
public struct TrialResult: Equatable, Sendable {
    public let fontId: String
    public let passageId: String
    public let seconds: Double
    public let correct: Bool

    public init(fontId: String, passageId: String, seconds: Double, correct: Bool) {
        self.fontId = fontId
        self.passageId = passageId
        self.seconds = seconds
        self.correct = correct
    }
}

/// A ranked line in the result list. `wpm` is nil when the trial does not count.
public struct FontScore: Equatable, Sendable {
    public let fontId: String
    public let wpm: Double?
    public let correct: Bool

    public init(fontId: String, wpm: Double?, correct: Bool) {
        self.fontId = fontId
        self.wpm = wpm
        self.correct = correct
    }
}

/// Small, fixed, platform independent random generator (SplitMix64).
/// The same seed gives the same sequence on every platform and Swift version, which
/// `SystemRandomNumberGenerator` and `Hasher` based shuffles do not.
public struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Unbiased value in `0..<upper` (rejection sampling). `upper` must be > 0.
    public mutating func bounded(_ upper: Int) -> Int {
        precondition(upper > 0, "upper must be positive")
        let u = UInt64(upper)
        let limit = UInt64.max - (UInt64.max % u)   // largest multiple of u that fits
        while true {
            let r = next()
            if r < limit { return Int(r % u) }
        }
    }

    /// Fisher-Yates shuffle driven by this generator.
    public mutating func shuffled<T>(_ items: [T]) -> [T] {
        var a = items
        var i = a.count - 1
        while i > 0 {
            let j = bounded(i + 1)
            if i != j { a.swapAt(i, j) }
            i -= 1
        }
        return a
    }
}

public enum Calibration {
    /// Builds the trial list. Every font appears exactly once (repeats in `fontIds` are dropped).
    /// Passages are dealt out by a seeded shuffle, so which passage a font gets is random and
    /// not tied to the font's position in the list. They are all different while there are at
    /// least as many passages as fonts; with fewer passages they are reused round robin.
    /// The final trial order is shuffled as well. Same seed, same plan.
    public static func plan(fontIds: [String], passages: [CalibrationPassage], seed: UInt64) -> [CalibrationTrial] {
        var seenFonts = Set<String>()
        let fonts = fontIds.filter { seenFonts.insert($0).inserted }
        var seenPassages = Set<String>()
        let uniquePassages = passages.filter { seenPassages.insert($0.id).inserted }
        guard !fonts.isEmpty, !uniquePassages.isEmpty else { return [] }

        var rng = SplitMix64(seed: seed)
        let dealt = rng.shuffled(uniquePassages)
        let trials = fonts.enumerated().map { index, font in
            CalibrationTrial(fontId: font, passageId: dealt[index % dealt.count].id)
        }
        return rng.shuffled(trials)
    }

    /// Words per minute. Returns 0 for a non-positive time or word count.
    public static func wpm(words: Int, seconds: Double) -> Double {
        guard words > 0, seconds.isFinite, seconds > 0 else { return 0 }
        return Double(words) / (seconds / 60.0)
    }

    /// Ranks results. Correct answers come first, fastest first (ties keep the order given).
    /// Wrong answers come last, in the order given, with `wpm == nil`.
    /// A result whose passage is not in `passages` cannot be timed fairly, so it is listed
    /// with `correct == false` and `wpm == nil`.
    public static func rank(_ results: [TrialResult], passages: [CalibrationPassage]) -> [FontScore] {
        var words: [String: Int] = [:]
        for p in passages where words[p.id] == nil { words[p.id] = p.wordCount }

        var timed: [(index: Int, score: FontScore)] = []
        var untimed: [FontScore] = []
        for (index, r) in results.enumerated() {
            if r.correct, let count = words[r.passageId] {
                timed.append((index, FontScore(fontId: r.fontId, wpm: wpm(words: count, seconds: r.seconds), correct: true)))
            } else {
                let known = words[r.passageId] != nil
                untimed.append(FontScore(fontId: r.fontId, wpm: nil, correct: r.correct && known))
            }
        }
        timed.sort { a, b in
            let wa = a.score.wpm ?? 0, wb = b.score.wpm ?? 0
            if wa != wb { return wa > wb }
            return a.index < b.index
        }
        return timed.map { $0.score } + untimed
    }

    /// One honest sentence for the result screen.
    public static let caveat =
        "Each font was tested on a single passage, so this result is noisy and you should run it again to confirm."
}
