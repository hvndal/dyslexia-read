import Foundation

// "Where was I?" and the rest reminder (CONTRACT-R4 section 4). Pure logic; the app shows a calm, never animated card.

/// After 15 or more minutes away from a document, show the last two sentences read before the stop point and a
/// "Continue" button. Can be switched off (`ReaderSettings.recapEnabled`).
public enum ResumeRecap {
    /// Minimum time away, in seconds (15 minutes).
    public static let awayThreshold: TimeInterval = 15 * 60
    /// Sentences shown.
    public static let sentenceCount: Int = 2
    /// Longest recap in words, so a run-on paragraph never fills the screen.
    public static let maxWords: Int = 80

    /// True when the card should show: enabled, there is reading to recap (`position` > 0), and the person has been
    /// away at least `awayThreshold`. A missing `lastRead` or a clock that went backwards gives false.
    public static func shouldShow(lastRead: Date?, now: Date, position: Int, enabled: Bool) -> Bool {
        guard enabled, position > 0, let last = lastRead else { return false }
        let away = now.timeIntervalSince(last)
        return away.isFinite && away >= awayThreshold
    }

    /// Global word range to show: the sentence holding word `index - 1` (cut at `index`, so a page that started
    /// mid-sentence shows only what was already read) and the sentence before it. Never more than `maxWords`
    /// (the second sentence is dropped first, then the oldest words). nil when nothing comes before `index`.
    public static func recapRange(blocks: [Block], before index: Int) -> Range<Int>? {
        let total = TextModel.wordCount(blocks)
        let end = min(index, total)
        guard end > 0 else { return nil }
        let lookBack = max(0, end - 2 * maxWords - 1)
        let sentences = TextModel.sentenceRanges(blocks, overlapping: lookBack..<end)
        guard let pos = sentences.lastIndex(where: { $0.contains(end - 1) }) else { return nil }
        var start = sentences[pos].lowerBound
        if sentenceCount > 1, pos > 0, end - sentences[pos - 1].lowerBound <= maxWords {
            start = sentences[pos - 1].lowerBound
        }
        start = max(start, end - maxWords)
        return start..<end
    }

    /// The recap as text: words joined by spaces, paragraphs by "\n". nil when `recapRange` is nil.
    public static func recapText(blocks: [Block], before index: Int) -> String? {
        guard let r = recapRange(blocks: blocks, before: index) else { return nil }
        var parts: [String] = []
        for b in blocks {
            let lo = max(r.lowerBound, b.start), hi = min(r.upperBound, b.start + b.words.count)
            guard lo < hi else { continue }
            var line = ""
            for k in (lo - b.start)..<(hi - b.start) {
                if !line.isEmpty, !b.tight.contains(k) { line += " " }
                line += b.words[k]
            }
            parts.append(line)
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }

    /// The same recap for a text that may hold pictures: a picture is no sentence, so it is passed over and never counted. It
    /// looks only at the words around `index`, however long the text is.
    public static func recapRange(_ text: ReadingText, before index: Int) -> Range<Int>? {
        guard let last = PictureText.readable(from: min(index, text.total) - 1, forward: false, in: text),
              let sentence = text.sentence(at: last) else { return nil }
        let end = last + 1
        // A run without any sentence end is not a sentence: then the last words are the recap.
        var start = text.isCutForLength(sentence.lowerBound) ? 0 : sentence.lowerBound
        if sentenceCount > 1, let before = PictureText.readable(from: start - 1, forward: false, in: text),
           let earlier = text.sentence(at: before), end - earlier.lowerBound <= maxWords {
            start = earlier.lowerBound
        }
        return max(start, end - maxWords)..<end
    }

    /// `recapRange` as text, without the marks of pictures: words joined by spaces, paragraphs by "\n".
    public static func recapText(_ text: ReadingText, before index: Int) -> String? {
        guard let r = recapRange(text, before: index) else { return nil }
        var parts: [String] = []
        text.eachPart(of: r) { block, part in
            let words = block.words[part].filter { $0 != TextModel.pictureWord }
            if !words.isEmpty { parts.append(words.joined(separator: " ")) }
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }
}

/// Opt-in rest reminder (default off). Counts reading time between page turns; at a page turn after 20 minutes it
/// suggests "Look up and away for 20 seconds", after 45 minutes a longer break. It only ever fires at a page turn
/// that ends on a sentence boundary, so it never lands mid-sentence; a due reminder waits for such a turn.
public struct RestReminder: Equatable, Sendable {
    public enum Prompt: String, Equatable, Sendable {
        /// "Look up and away for 20 seconds", with "Done".
        case lookAway
        /// A suggestion to take a longer break.
        case longBreak
    }

    /// Reading time before the short reminder (20 minutes).
    public static let shortAfter: TimeInterval = 20 * 60
    /// Reading time before the longer-break suggestion (45 minutes).
    public static let longAfter: TimeInterval = 45 * 60
    /// Longest gap between two page turns that still counts fully as reading (a slow page).
    public static let countCap: TimeInterval = 5 * 60
    /// A gap this long counts as a break: both clocks start again.
    public static let breakAfter: TimeInterval = 10 * 60

    /// Reading seconds since the last short reminder was done (or since the start).
    public private(set) var sinceShort: TimeInterval = 0
    /// Reading seconds since the last long break (or since the start).
    public private(set) var sinceLong: TimeInterval = 0
    private var lastActivity: Date?

    public init() {}

    /// Counts the time since the last call as reading (capped at `countCap`; a gap of `breakAfter` or more restarts
    /// both clocks). Call it on reading activity that is not a page turn, such as a ruler step.
    public mutating func noteActivity(now: Date) {
        if let last = lastActivity {
            let gap = now.timeIntervalSince(last)
            if !gap.isFinite || gap < 0 {
                // Clock went backwards: count nothing.
            } else if gap >= Self.breakAfter {
                sinceShort = 0
                sinceLong = 0
            } else {
                let counted = min(gap, Self.countCap)
                sinceShort += counted
                sinceLong += counted
            }
        }
        lastActivity = now
    }

    /// The reminder that is due now, if any (the long one wins).
    public var due: Prompt? {
        if sinceLong >= Self.longAfter { return .longBreak }
        if sinceShort >= Self.shortAfter { return .lookAway }
        return nil
    }

    /// A page turn. Returns the reminder to show, or nil. With `enabled` false it only keeps time.
    /// A due reminder is held back (returned later) unless the new page starts on a sentence boundary.
    public mutating func pageTurned(now: Date, enabled: Bool, atSentenceBoundary: Bool) -> Prompt? {
        noteActivity(now: now)
        guard enabled, atSentenceBoundary else { return nil }
        return due
    }

    /// The person tapped "Done". `lookAway` restarts the 20-minute clock; `longBreak` restarts both.
    public mutating func done(_ prompt: Prompt, now: Date) {
        switch prompt {
        case .lookAway: sinceShort = 0
        case .longBreak: sinceShort = 0; sinceLong = 0
        }
        lastActivity = now
    }

    /// Back to zero (a new document, or the setting was switched on).
    public mutating func reset() {
        self = RestReminder()
    }
}
