import Foundation

// Sentence splitting for the read-aloud sentence band, double-tap "listen from this sentence", "Where was I?" and
// the one-word-at-a-time rewind (CONTRACT-R4 sections 3-5). Works on the reader's words (text already split on
// whitespace by `TextModel.blocks`), so decimals like "3.14" are one word and never split.
//
// A word ends a sentence when its last meaningful character (after closing quotes and brackets, NBSP and narrow
// NBSP) is . ! ? … or a CJK full stop, unless:
// - it is a known abbreviation ("e.g.", "Mr.", "z.B.", "Mme.", "Sra.", "Dott." ...) or a one-letter initial ("J.";
//   the pronoun "I." is not an initial),
// - the next word starts with a lowercase letter ("approx. three", "\"Why?\" she asked", "¿Qué? —dijo él"),
// - it is a list number ("1.") at the start of a paragraph.
// Leading « “ ¿ ¡ ( and dashes are skipped when looking at the next word. A word made only of closing marks
// (French "»" after a space) stays with the sentence before it. A paragraph or heading always ends a sentence.

/// One sentence inside a `RenderedText`.
public struct SentenceSpan: Equatable, Sendable {
    /// Global word indices.
    public let words: Range<Int>
    /// UTF-16 offsets inside `RenderedText.string` (from the first word's start to the last word's end).
    public let utf16: Range<Int>

    public init(words: Range<Int>, utf16: Range<Int>) {
        self.words = words
        self.utf16 = utf16
    }
}

extension TextModel {
    /// Sentences of a rendered window, as ranges of global word indices, in order, covering every word of `text`
    /// exactly once. The first range may start mid-sentence when the window starts mid-sentence (and the last may
    /// end mid-sentence). Empty text gives [].
    public static func sentenceRanges(_ text: RenderedText) -> [Range<Int>] {
        let words = renderedWords(text)
        var starts = Set(text.blockStartWords.map { $0 - text.firstWord })
        starts.insert(0)
        return sentenceRanges(words: words, paragraphStarts: starts, tight: text.tightWords).map {
            ($0.lowerBound + text.firstWord)..<($0.upperBound + text.firstWord)
        }
    }

    /// `sentenceRanges(_:)` with the UTF-16 range of each sentence, for drawing the sentence band.
    public static func sentenceSpans(_ text: RenderedText) -> [SentenceSpan] {
        sentenceRanges(text).compactMap { r in
            let a = r.lowerBound - text.firstWord, b = r.upperBound - 1 - text.firstWord
            guard a >= 0, b < text.wordRanges.count, a <= b else { return nil }
            return SentenceSpan(words: r, utf16: text.wordRanges[a].lowerBound..<text.wordRanges[b].upperBound)
        }
    }

    /// Whole sentences of a document (global word indices) that overlap `words`. Sentences are found per block,
    /// so they are never cut at the edges of `words`. A range outside the document gives [].
    public static func sentenceRanges(_ blocks: [Block], overlapping words: Range<Int>) -> [Range<Int>] {
        guard !words.isEmpty else { return [] }
        var out: [Range<Int>] = []
        for b in blocks {
            let end = b.start + b.words.count
            if end <= words.lowerBound { continue }
            if b.start >= words.upperBound { break }
            for r in sentenceRanges(words: b.words, paragraphStarts: [0], tight: b.tight) {
                let g = (r.lowerBound + b.start)..<(r.upperBound + b.start)
                if g.overlaps(words) { out.append(g) }
            }
        }
        return out
    }

    /// The sentence (from `ranges`) that contains global word `word`, or nil.
    public static func sentence(containing word: Int, in ranges: [Range<Int>]) -> Range<Int>? {
        var lo = 0, hi = ranges.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            let r = ranges[mid]
            if word < r.lowerBound { hi = mid - 1 } else if word >= r.upperBound { lo = mid + 1 } else { return r }
        }
        return nil
    }

    /// The splitter. `words` are one run of text; `paragraphStarts` are local indices where a new paragraph or
    /// heading begins (a sentence always ends before them). Returns local ranges covering every word once.
    public static func sentenceRanges(words: [String], paragraphStarts: Set<Int>, tight: Set<Int> = []) -> [Range<Int>] {
        guard !words.isEmpty else { return [] }
        var out: [Range<Int>] = []
        var start = 0
        var i = 0
        while i < words.count {
            var end = i + 1
            var breakHere = paragraphStarts.contains(end)
            if !breakHere, end < words.count,
               SentenceRules.endsSentence(words[i], next: SentenceRules.nextInitial(words, from: end),
                                          paragraphStart: paragraphStarts.contains(i)) {
                // Closing marks written as their own word ("»", "”") stay with this sentence.
                while end < words.count, !paragraphStarts.contains(end), SentenceRules.isOnlyClosers(words[end]) { end += 1 }
                breakHere = true
            }
            // Thai and Lao have no full stop: a space is the pause. Units of at least 6 words, so the band stays calm.
            if !breakHere, end < words.count, !tight.isEmpty, !tight.contains(end), end - start >= SentenceRules.minimumPhrase,
               SentenceRules.isSpacePaused(words[i]), SentenceRules.isSpacePaused(words[end]) { breakHere = true }
            if breakHere || end >= words.count {
                out.append(start..<min(end, words.count))
                start = end
            }
            i = end
        }
        if start < words.count { out.append(start..<words.count) }
        return out
    }

    /// The words of a rendered window, cut from its string by `wordRanges`.
    static func renderedWords(_ text: RenderedText) -> [String] {
        let units = Array(text.string.utf16)
        return text.wordRanges.map { r in
            let a = max(0, min(r.lowerBound, units.count)), b = max(a, min(r.upperBound, units.count))
            return String(decoding: units[a..<b], as: UTF16.self)
        }
    }
}

/// The rules behind the splitter, shared with `RSVPPlan` and `ResumeRecap`.
enum SentenceRules {
    static let terminals: Set<Character> = [".", "!", "?", "…", "‼", "⁇", "⁈", "⁉"]
    /// These end a sentence whatever comes next (no letter case in CJK).
    static let cjkTerminals: Set<Character> = ["。", "！", "？", "｡", "．", "﹖", "﹗", "؟", "۔", "।", "॥", "։", "។", "៕", "။", "۞"]
    static let closers: Set<Character> = ["\"", "'", ")", "]", "}", "”", "’", "»", "›", "」", "』", "）", "】", "》", "〉", "〕", "\u{00A0}", "\u{202F}"]
    static let openers: Set<Character> = ["\"", "'", "(", "[", "{", "“", "‘", "„", "‚", "«", "‹", "¿", "¡", "—", "–", "-", "「", "『", "（", "【", "\u{00A0}", "\u{202F}"]

    /// Lowercased abbreviations without their final period. Multi-language (en fr es de it pt nl sv pl tr).
    /// Words like "etc." that often end a sentence are left out on purpose: the next-word case decides those.
    static let abbreviations: Set<String> = [
        // English
        "mr", "mrs", "ms", "mx", "dr", "prof", "sr", "jr", "st", "vs", "e.g", "i.e", "cf", "approx", "fig", "vol", "pp",
        "dept", "mt",
        // French
        "mme", "mmes", "mlle", "mlles", "pr", "p.ex", "env", "bd",
        // Spanish
        "sra", "sras", "srta", "srtas", "dra", "dras", "ud", "uds", "p.ej", "pág", "núm", "aprox", "avda", "sres",
        // German
        "nr", "ca", "bzw", "vgl", "z.b", "d.h", "u.a", "evtl", "ggf", "inkl", "hr", "fr", "str",
        // Italian
        "sig", "sig.ra", "sigg", "dott", "dott.ssa", "ing", "avv", "pag",
        // Portuguese
        "sr.ª", "dr.ª", "v.ex", "exmo", "exma",
        // Dutch
        "dhr", "mevr", "bijv", "d.w.z", "o.a", "blz",
        // Swedish
        "t.ex", "bl.a", "s.k", "dvs",
        // Polish
        "np", "tzn", "tj", "ul",
        // Turkish
        "bkz", "yy",
    ]

    /// True when `word` ends a sentence. `next` is the first meaningful character of the following word.
    static func endsSentence(_ word: String, next: Character?, paragraphStart: Bool) -> Bool {
        let core = stripped(word)
        guard let last = core.last else { return false }
        if cjkTerminals.contains(last) { return true }
        // NFC turns the Greek question mark (U+037E) into ";". It only ends a sentence after a Greek letter.
        if last == ";", let l = core.dropLast().last(where: { $0.isLetter })?.unicodeScalars.first, ScriptProfile.script(of: l) == .greek {
            return !(next.map { $0.isLetter && $0.isLowercase } ?? false)
        }
        guard terminals.contains(last) else { return false }
        if let n = next, n.isLetter, n.isLowercase, !isGeorgian(n) { return false }
        if last == "." {
            let body = String(core.dropLast()).lowercased()
            let bare = String(body.drop { openers.contains($0) })
            if abbreviations.contains(bare) { return false }
            // One-letter initial: "J. K. Rowling". The English pronoun "I." ends a sentence ("So am I. Then ...").
            if bare.count == 1, bare != "i", let c = bare.first, c.isLetter, core.drop(while: { openers.contains($0) }).first?.isUppercase == true {
                return false
            }
            // "1." opening a list paragraph.
            if paragraphStart, !bare.isEmpty, bare.allSatisfy({ $0.isNumber }) { return false }
        }
        return true
    }

    static let minimumPhrase = 6

    /// Thai and Lao words: the scripts that mark a pause with a space and nothing else.
    static func isSpacePaused(_ word: String) -> Bool {
        guard let s = word.unicodeScalars.lazy.compactMap({ ScriptProfile.script(of: $0) }).first else { return false }
        return s == .thai || s == .lao
    }

    /// Unicode gives Georgian letters capital forms that nobody starts a sentence with, so they all count as small.
    static func isGeorgian(_ c: Character) -> Bool { c.unicodeScalars.first.map { (0x10D0...0x10FF).contains($0.value) } ?? false }

    /// `word` without trailing closing quotes, brackets and no-break spaces.
    static func stripped(_ word: String) -> Substring {
        var s = Substring(word)
        while let l = s.last, closers.contains(l) || l == " " { s = s.dropLast() }
        return s
    }

    /// True for a word made only of closing marks ("»", "”").
    static func isOnlyClosers(_ word: String) -> Bool {
        !word.isEmpty && word.allSatisfy { closers.contains($0) }
    }

    /// First character after opening marks in `words[from]`, looking one word further if that word is only marks.
    static func nextInitial(_ words: [String], from: Int) -> Character? {
        var i = from
        while i < words.count && i <= from + 1 {
            if let c = words[i].first(where: { !openers.contains($0) && !closers.contains($0) }) { return c }
            i += 1
        }
        return nil
    }
}
