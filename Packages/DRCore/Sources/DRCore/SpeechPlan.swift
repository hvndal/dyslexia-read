import Foundation

/// Timing and offset maths for text-to-speech with a word highlight. Platform independent.
/// All offsets are UTF-16 offsets, because `AVSpeechSynthesizer` reports an `NSRange` in UTF-16 units.
public enum SpeechPlan {
    /// If no word callback arrives within this many seconds of speech starting, switch to estimated timing.
    public static let fallbackDelay: Double = 0.7

    /// UTF-16 start offset of each word in `words.joined(separator: " ")`.
    public static func offsets(for words: [String]) -> [Int] {
        var out: [Int] = []
        out.reserveCapacity(words.count)
        var pos = 0
        for w in words {
            out.append(pos)
            pos += w.utf16.count + 1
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
    public static func estimatedDurations(words: [String], rate: Double) -> [Double] {
        guard !words.isEmpty else { return [] }
        let r = rate.isFinite ? max(0.3, rate) : 1
        let perWord = 60.0 / (baseWordsPerMinute * r)
        let lengths = words.map { w in w.reduce(0) { $0 + (($1.isLetter || $1.isNumber) ? 1 : 0) } }
        let average = max(1.0, Double(lengths.reduce(0, +)) / Double(words.count))
        return zip(words, lengths).map { w, len in
            var t = perWord * (0.55 + 0.45 * Double(len) / average)
            switch lastMeaningfulCharacter(w) {
            case ".", "!", "?", "…", "。", "！", "？": t += perWord * 0.9
            case ",", ";", ":", "，", "；", "：", "、": t += perWord * 0.4
            default: break
            }
            return max(0.09, t)
        }
    }

    /// Maps the app's `ttsRate` (0.6...1.4, 1.0 = normal) onto `AVSpeechUtterance.rate`.
    /// 1.0 gives exactly 0.5, the system default (`AVSpeechUtteranceDefaultSpeechRate`). The mapping is
    /// increasing and clamped to 0.1...0.65 so speech stays understandable.
    public static func avRate(for ttsRate: Double) -> Float {
        guard ttsRate.isFinite else { return 0.5 }
        let v = 0.5 + (ttsRate - 1.0) * 0.3
        return Float(min(0.65, max(0.1, v)))
    }

    // Last character that is not a closing quote or bracket: `done.")` ends in ".".
    private static func lastMeaningfulCharacter(_ word: String) -> Character? {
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
