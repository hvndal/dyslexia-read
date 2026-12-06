import Foundation

// Opt-in Labs experiments (CONTRACT-R4 section 5). Both are off by default, are switched off while the comfort filter
// is on (`ReaderSettings.effective()`), and carry the label "No study shows this helps; try it if you like it" or the
// cited study. Pure timing and range maths only; the app draws them with zero motion beyond the word swap.

/// One word at a time: a single centred word that changes at a steady pace, with longer holds at punctuation,
/// a "Back sentence" button and a pause prompt every 10 minutes.
public enum RSVPPlan {
    /// Words per minute the setting allows (CONTRACT-R4: 180-280).
    public static let wpmRange: ClosedRange<Int> = 180...280
    public static let defaultWPM: Int = 220
    /// Extra time after a word ending in , ; : and similar.
    public static let commaHold: Double = 0.15
    /// Extra time after a word ending in . ! ? … and similar.
    public static let sentenceHold: Double = 0.30
    /// A pause prompt is due after this much continuous one-word reading.
    public static let pausePromptInterval: TimeInterval = 600

    static let commaMarks: Set<Character> = [",", ";", ":", "，", "；", "：", "、", "—", "–"]

    /// Seconds each word stays on screen: 60 / wpm (wpm clamped into `wpmRange`), plus `commaHold` or `sentenceHold`
    /// when the word ends in that punctuation (closing quotes and brackets are looked through: `done."` holds as a
    /// sentence end).
    public static func durations(words: [String], wpm: Int) -> [Double] {
        let base = 60.0 / Double(min(max(wpm, wpmRange.lowerBound), wpmRange.upperBound))
        return words.map { w in
            guard let last = SentenceRules.stripped(w).last else { return base }
            if SentenceRules.terminals.contains(last) || SentenceRules.cjkTerminals.contains(last) { return base + sentenceHold }
            if commaMarks.contains(last) { return base + commaHold }
            return base
        }
    }

    /// When each word appears, counted from the first one (seconds). Same length as `durations`.
    public static func startTimes(durations: [Double]) -> [Double] {
        var t = 0.0
        return durations.map { d in
            defer { t += max(0, d.isFinite ? d : 0) }
            return t
        }
    }

    /// The word on screen `elapsed` seconds after the first word appeared. Clamped to the word list; empty gives 0.
    public static func wordIndex(at elapsed: Double, startTimes: [Double]) -> Int {
        guard !startTimes.isEmpty, elapsed.isFinite else { return 0 }
        return lastIndex(atOrBefore: elapsed, in: startTimes)
    }

    /// "Back sentence": the start of the sentence that holds `index`, or of the sentence before it when `index` is
    /// already that sentence's first word. `sentences` come from `TextModel.sentenceRanges` (same index space as
    /// `index`). An index outside every sentence is returned unchanged (never below 0).
    public static func backSentenceIndex(from index: Int, sentences: [Range<Int>]) -> Int {
        guard let pos = sentences.firstIndex(where: { $0.contains(index) }) else { return max(0, index) }
        let s = sentences[pos]
        if index > s.lowerBound || pos == 0 { return s.lowerBound }
        return sentences[pos - 1].lowerBound
    }

    /// True when the mandatory pause prompt is due after `secondsSinceLastPause` of one-word reading.
    public static func pausePromptDue(secondsSinceLastPause: TimeInterval) -> Bool {
        secondsSinceLastPause.isFinite && secondsSinceLastPause >= pausePromptInterval
    }

    private static func lastIndex(atOrBefore t: Double, in starts: [Double]) -> Int {
        var lo = 0, hi = starts.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if starts[mid] <= t { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }
}

/// Bold word starts: the first ~40% of the letters of every word longer than 3 letters is drawn semibold.
/// Plain typography, no claims; the app's label says no study shows it helps.
public enum BoldStart {
    /// Share of a word's letters drawn bold.
    public static let fraction: Double = 0.4
    /// Words need at least this many letters to get a bold start.
    public static let minLetters: Int = 4

    /// Letters to draw bold for a word with `letters` letters: 0 for 3 or fewer, else 40% rounded, at least 1.
    public static func boldLetterCount(letters: Int) -> Int {
        guard letters >= minLetters else { return 0 }
        return max(1, Int((Double(letters) * fraction).rounded()))
    }

    /// UTF-16 range inside `word` to draw bold, or nil. Counts letters only: leading quotes, « ¿ ¡ and brackets are
    /// skipped, and marks inside the word (the apostrophe in "l’école") are carried along.
    public static func range(in word: String) -> Range<Int>? {
        let letters = word.reduce(0) { $0 + ($1.isLetter ? 1 : 0) }
        let n = boldLetterCount(letters: letters)
        guard n > 0 else { return nil }
        var offset = 0, start: Int?, seen = 0
        for ch in word {
            let len = ch.utf16.count
            if ch.isLetter {
                if start == nil { start = offset }
                seen += 1
                if seen == n, let s = start { return s..<(offset + len) }
            }
            offset += len
        }
        return nil
    }

    /// UTF-16 ranges inside `text.string` to draw semibold, one per qualifying word, in order.
    public static func ranges(in text: RenderedText) -> [Range<Int>] {
        let words = TextModel.renderedWords(text)
        var out: [Range<Int>] = []
        for (i, w) in words.enumerated() {
            guard let r = range(in: w), i < text.wordRanges.count else { continue }
            let base = text.wordRanges[i].lowerBound
            out.append((base + r.lowerBound)..<(base + r.upperBound))
        }
        return out
    }
}
