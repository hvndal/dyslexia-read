import Foundation

/// Timing and offset maths for text-to-speech with a word highlight. Platform independent.
/// All offsets are UTF-16 offsets, because `AVSpeechSynthesizer` reports an `NSRange` in UTF-16 units.
public enum SpeechPlan {
    /// If no word callback arrives within this many seconds of speech starting, switch to estimated timing.
    public static let fallbackDelay: Double = 0.7

    /// UTF-16 start offset of each word in `words.joined(separator: " ")`.
    public static func offsets(for words: [String], tight: Set<Int> = []) -> [Int] {
        var out: [Int] = []
        out.reserveCapacity(words.count)
        var pos = 0
        for (i, w) in words.enumerated() {
            if i > 0, !tight.contains(i) { pos += 1 }
            out.append(pos)
            pos += w.utf16.count
        }
        return out
    }

    /// Index of the word that contains `offset`: the last word starting at or before it (binary search).
    /// Offsets before the first word give 0, offsets past the end give the last word, empty `offsets` give 0.
    public static func wordIndex(atUTF16 offset: Int, offsets: [Int]) -> Int {
        guard !offsets.isEmpty else { return 0 }
        var lo = 0, hi = offsets.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if offsets[mid] <= offset { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    /// Normal speaking speed used by the estimate, in words per minute.
    public static let baseWordsPerMinute: Double = 165

    /// Estimated speaking time of each word in seconds, for voices that send no word callbacks.
    /// Longer words take longer; sentence ends and commas add a pause. `rate` is the `ttsRate` multiplier
    /// (1.0 = normal). Counts letters and digits in any script, so non-Latin words are not treated as empty.
    ///
    /// A picture is one entry of a `SpokenRun` but is said as a whole description, or not at all: an entry with spaces takes
    /// the time of all its words, an empty one takes none.
    public static func estimatedDurations(words: [String], rate: Double) -> [Double] {
        guard !words.isEmpty else { return [] }
        if words.contains(where: { $0.isEmpty || $0.utf8.contains(0x20) }) {
            let parts = words.map { $0.split(separator: " ").map(String.init) }
            let each = estimatedDurations(words: parts.flatMap { $0 }, rate: rate)
            var next = 0
            return parts.map { p in
                defer { next += p.count }
                return each[next..<(next + p.count)].reduce(0, +)
            }
        }
        let r = rate.isFinite ? max(0.3, rate) : 1
        let perWord = 60.0 / (baseWordsPerMinute * r)
        let lengths = words.map { w in w.reduce(0) { $0 + (($1.isLetter || $1.isNumber) ? 1 : 0) } }
        let average = max(1.0, Double(lengths.reduce(0, +)) / Double(words.count))
        return zip(words, lengths).map { w, len in
            var t = perWord * (0.55 + 0.45 * Double(len) / average)
            switch lastMeaningfulCharacter(w) {
            case ".", "!", "?", "…", "。", "！", "？", "؟", "۔", "।", "॥", "։": t += perWord * 0.9
            case ",", ";", ":", "，", "；", "：", "、", "،", "؛": t += perWord * 0.4
            default: break
            }
            return max(0.09, t)
        }
    }

    /// `AVSpeechUtteranceMinimumSpeechRate` and `AVSpeechUtteranceMaximumSpeechRate` (0 and 1 on every iOS so far).
    public static let avRateBounds: ClosedRange<Float> = 0...1

    /// Maps the app's `ttsRate` (0.7...2.0 in 0.05 steps, 1.0 = normal; CONTRACT-R4 section 3) onto
    /// `AVSpeechUtterance.rate`. 1.0 gives exactly 0.5, the system default (`AVSpeechUtteranceDefaultSpeechRate`).
    /// AVSpeech's scale is not linear in words per minute (above 0.5 it speeds up quickly), so slower speeds use a
    /// steeper slope (0.4 per 1x: 0.7 -> 0.38) than faster ones (0.25 per 1x: 2.0 -> 0.75). Strictly increasing over
    /// the whole app range; input outside it is clamped to it first, and the result always lies in `avRateBounds`.
    public static func avRate(for ttsRate: Double) -> Float {
        guard ttsRate.isFinite else { return 0.5 }
        let range = ReaderSettings.ttsRateRange
        let r = min(max(ttsRate, range.lowerBound), range.upperBound)
        let v = r <= 1 ? 0.5 - (1 - r) * 0.4 : 0.5 + (r - 1) * 0.25
        return Float(min(Double(avRateBounds.upperBound), max(Double(avRateBounds.lowerBound), v)))
    }

    /// Word to restart from for "Back 5 s" (CONTRACT-R4 section 3): walks back from `index` through the estimated
    /// `durations` (see `estimatedDurations`) until at least `seconds` of speech lie between the result and `index`.
    /// Never below 0; an empty `durations` or non-positive `seconds` returns `index` clamped into the word list.
    public static func wordIndex(goingBack seconds: Double, from index: Int, durations: [Double]) -> Int {
        guard !durations.isEmpty else { return max(0, index) }
        var i = min(max(0, index), durations.count - 1)
        guard seconds.isFinite, seconds > 0 else { return i }
        var total = 0.0
        while i > 0 && total < seconds {
            i -= 1
            total += max(0, durations[i])
        }
        return i
    }

    // Last character that is not a closing quote or bracket: `done.")` ends in ".".
    static func lastMeaningfulCharacter(_ word: String) -> Character? {
        let closers: Set<Character> = ["\"", "'", ")", "]", "}", "”", "’", "»", "›", "」", "』", "）", "】"]
        var idx = word.endIndex
        while idx > word.startIndex {
            idx = word.index(before: idx)
            let ch = word[idx]
            if !closers.contains(ch) { return ch }
        }
        return nil
    }
}
