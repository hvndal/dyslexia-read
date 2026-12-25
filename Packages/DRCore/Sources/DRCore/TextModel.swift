import Foundation

/// A paragraph or heading, already split into words.
public struct Block: Equatable, Sendable {
    public var heading: Bool
    /// 1...6 for a heading (the number of `#` marks), 0 for a paragraph. It never changes how words are cut.
    public var level: Int
    /// Global index of this block's first word.
    public var start: Int
    public var words: [String]
    /// Indices in `words` that follow the word before them without a space (`Segmentation.marked`). Empty otherwise.
    public var tight: Set<Int>

    /// A heading without a `level` is a main heading, so calls from before there were levels mean what they meant.
    public init(heading: Bool, level: Int? = nil, start: Int, words: [String], tight: Set<Int> = []) {
        self.heading = heading
        self.level = heading ? min(max(level ?? 1, 1), 6) : 0
        self.start = start
        self.words = words
        self.tight = tight
    }

    /// The first words as one line, with a space only where the text has one. Pictures are left out.
    func line(_ count: Int) -> String {
        var out = "", taken = 0
        for (i, word) in words.enumerated() where word != TextModel.pictureWord && taken < count {
            if !out.isEmpty, !tight.contains(i) { out += " " }
            out += word
            taken += 1
        }
        return out
    }

    /// True for a paragraph that holds nothing but the picture mark: the place of a picture.
    public var isPicture: Bool { words.count == 1 && words[0] == TextModel.pictureWord }
}

/// A run of words turned into one string for TextKit.
public struct RenderedText: Sendable {
    /// Words joined by one space; blocks separated by one "\n".
    public let string: String
    /// Global index of the first word included.
    public let firstWord: Int
    /// UTF-16 offsets of each word inside `string` (what NSString, TextKit and AVSpeechSynthesizer use).
    /// Index 0 is `firstWord`.
    public let wordRanges: [Range<Int>]
    /// Global indices of words that belong to headings.
    public let headingWords: Set<Int>
    /// Global indices of words that start a paragraph (heading or body). A page that begins mid-paragraph
    /// does not list its first word here.
    public let blockStartWords: [Int]
    /// Word indices counted from `firstWord` that follow the word before them without a space.
    public let tightWords: Set<Int>

    public init(string: String, firstWord: Int, wordRanges: [Range<Int>], headingWords: Set<Int>, blockStartWords: [Int], tightWords: Set<Int> = []) {
        self.string = string
        self.firstWord = firstWord
        self.wordRanges = wordRanges
        self.headingWords = headingWords
        self.blockStartWords = blockStartWords
        self.tightWords = tightWords
    }
}

public enum TextModel {
    /// Words rendered at once by the reader.
    public static let windowSize: Int = 2500

    // MARK: Parsing

    /// Splits text into paragraphs and headings of words.
    ///
    /// These rules are frozen. A saved place is a word number, so a rule that cuts a stored text differently moves every
    /// place in it. New rules belong into the import, before a text is stored (FrozenWordsTests, OldDataTests).
    ///
    /// - Soft line wraps inside a paragraph are joined; a blank line ends a paragraph.
    /// - Lines starting with `#` to `######` and a space are headings (in plain text too).
    /// - A line starting with a bullet (`-`, `*`, `+`, `•`) is its own block and loses the bullet.
    ///   With `markdown == true`, numbered items (`1.`) are their own blocks too (the number stays).
    /// - With `markdown == true` light markup is stripped: emphasis, inline code, links and images
    ///   (keeping their text), block quote marks, rules, code fences (the code text is kept) and
    ///   backslash escapes. Underscores inside words (`snake_case`) are left alone.
    /// - Text is first normalised: invisible characters that only break words (zero-width space U+200B, BOM U+FEFF,
    ///   word joiner U+2060, soft hyphen U+00AD) are removed (zero-width joiner U+200D is kept), then the text is
    ///   composed to NFC, so decomposed accents ("e" + U+0301, as pasted from some apps and file names) become single
    ///   characters. Fonts and speech engines then see the same letters whatever the source.
    /// - French punctuation spacing: a no-break space (U+00A0) before `?` `!` `:` `;` `»` or after `«` keeps that mark
    ///   in the same word as its neighbour, so no one-character "word" is left to highlight. The narrow no-break
    ///   space (U+202F) never splits a word. Ordinary spaces still separate words.
    /// - `segmentation` is `Document.segmentation`: nil and 0 cut at white space only; `Segmentation.marked` also at the
    ///   zero-width spaces that `Segmentation.prepare` put where a word starts without a space.
    public static func blocks(from raw: String, markdown: Bool, segmentation: Int? = nil) -> [Block] {
        let marked = (segmentation ?? Segmentation.none) >= Segmentation.marked
        let source = normalized(raw, keepingMarks: marked)
        var blocks: [Block] = []
        var count = 0
        var para: [String] = []
        var inFence = false

        func add(_ text: String, heading: Bool, level: Int = 0) {
            var words: [String] = []
            var tight = Set<Int>()
            if marked { (words, tight) = splitMarked(text) } else { words = cutIntoWords(text) }
            guard !words.isEmpty else { return }
            blocks.append(Block(heading: heading, level: level, start: count, words: words, tight: tight))
            count += words.count
        }
        func flush() {
            guard !para.isEmpty else { return }
            let joined = para.joined(separator: " ")
            para.removeAll(keepingCapacity: true)
            add(markdown ? stripInline(joined) : joined, heading: false)
        }

        for original in splitLines(source) {
            var line = trimmed(original)

            if markdown, isFence(line) {
                flush()
                inFence.toggle()
                continue
            }
            if inFence {
                if !line.isEmpty { add(line, heading: false) }
                continue
            }
            if line.isEmpty { flush(); continue }
            if markdown {
                if isRule(line) { flush(); continue }
                line = stripQuote(line)
                if line.isEmpty { flush(); continue }
            }
            if let h = headingText(line) {
                flush()
                add(markdown ? stripInline(h.text) : h.text, heading: true, level: h.level)
                continue
            }
            if let item = bulletText(line) {
                flush()
                para.append(item)
                continue
            }
            if markdown, isNumbered(line) {
                flush()
                para.append(line)
                continue
            }
            para.append(line)
        }
        flush()
        return blocks
    }

    /// Number of words in the blocks.
    public static func wordCount(_ blocks: [Block]) -> Int {
        blocks.reduce(0) { $0 + $1.words.count }
    }

    /// A short title: the file name without extension (dashes and underscores become spaces),
    /// otherwise the first line of text without heading marks and pictures, otherwise "Untitled".
    /// At most 80 characters; long ones are cut at a word and end with an ellipsis.
    public static func title(from raw: String, filename: String?) -> String {
        if var filename {
            filename = nfc(filename)   // file names from Apple file systems are often decomposed
            let last = filename.split(separator: "/", omittingEmptySubsequences: true).last.map(String.init) ?? filename
            var base = last
            if let dot = base.lastIndex(of: "."), dot != base.startIndex { base = String(base[..<dot]) }
            let spaced = collapse(base.map { $0 == "-" || $0 == "_" ? " " : $0 }.map(String.init).joined())
            if !spaced.isEmpty && !spaced.hasPrefix(".") { return shorten(spaced) }
        }
        for line in splitLines(normalized(raw)) {
            var t = trimmed(line)
            if t.isEmpty { continue }
            if let h = headingText(t) { t = h.text }
            // A book may open with a picture. Its mark is no title, and a title never holds one.
            t = collapse(t.contains(pictureWord) ? t.replacingOccurrences(of: pictureWord, with: " ") : t)
            if !t.isEmpty { return shorten(t) }
        }
        return "Untitled"
    }

    // MARK: Rendering

    /// Turns the words in `words` (global indices) into one string. The range is clamped to the words that
    /// exist, may start or end in the middle of a paragraph, and an empty result is safe.
    public static func render(_ blocks: [Block], words: Range<Int>) -> RenderedText {
        guard let first = blocks.first, let last = blocks.last else {
            return RenderedText(string: "", firstWord: max(0, words.lowerBound), wordRanges: [], headingWords: [], blockStartWords: [])
        }
        let totalStart = first.start
        let totalEnd = last.start + last.words.count
        let lo = min(max(words.lowerBound, totalStart), totalEnd)
        let hi = min(max(words.upperBound, lo), totalEnd)

        var string = ""
        var ranges: [Range<Int>] = []
        var headings = Set<Int>()
        var starts: [Int] = []
        var tight = Set<Int>()
        var offset = 0
        var wroteBlock = false

        var bi = blockIndex(containing: lo, in: blocks)
        while bi < blocks.count {
            let b = blocks[bi]
            bi += 1
            if b.start >= hi { break }
            let from = max(lo, b.start) - b.start
            let to = min(hi, b.start + b.words.count) - b.start
            if from >= to { continue }
            if wroteBlock { string.append("\n"); offset += 1 }
            wroteBlock = true
            if from == 0 { starts.append(b.start) }
            for k in from..<to {
                if k > from { if b.tight.contains(k) { tight.insert(ranges.count) } else { string.append(" "); offset += 1 } }
                let w = b.words[k]
                let n = w.utf16.count
                ranges.append(offset..<(offset + n))
                offset += n
                string.append(w)
                if b.heading { headings.insert(b.start + k) }
            }
        }
        return RenderedText(string: string, firstWord: lo, wordRanges: ranges, headingWords: headings, blockStartWords: starts, tightWords: tight)
    }

    // MARK: Pictures

    /// A picture is a paragraph that holds only this character. It counts as one word, so windows and places need no
    /// special case. Importers remove stray ones.
    public static let pictureWord = "\u{FFFC}"

    /// Global word numbers of the pictures, in order. The nth one shows `Document.pictures[n]`.
    public static func pictureWords(_ blocks: [Block]) -> [Int] {
        blocks.compactMap { $0.isPicture ? $0.start : nil }
    }

    /// Words without the pictures: for "1,671 words" and reading times.
    public static func readableWordCount(_ blocks: [Block]) -> Int {
        blocks.reduce(0) { $0 + ($1.isPicture ? 0 : $1.words.count) }
    }

    // MARK: Private helpers

    /// Index of the last block whose `start <= index` (0 when none, `blocks.count` when index is past the end).
    private static func blockIndex(containing index: Int, in blocks: [Block]) -> Int {
        var lo = 0, hi = blocks.count - 1, found = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if blocks[mid].start <= index { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        let b = blocks[found]
        return index >= b.start + b.words.count && found + 1 <= blocks.count ? found + 1 : found
    }

    // MARK: Normalisation

    /// Invisible characters removed from imported text: zero-width space, BOM / zero-width no-break space,
    /// word joiner and soft hyphen. Zero-width joiner (U+200D) and non-joiner (U+200C) are kept.
    private static func isStrippedInvisible(_ v: UInt32) -> Bool {
        v == 0x200B || v == 0xFEFF || v == 0x2060 || v == 0x00AD
    }

    /// Imported text with invisible characters removed, composed to NFC. Text that cannot change is returned as it is.
    static func normalized(_ raw: String, keepingMarks: Bool = false) -> String {
        let settled = raw.unicodeScalars.allSatisfy { u in
            u.value < 0x80 || isSettled(u.value) || u.value == noBreakSpace || u.value == narrowNoBreakSpace
        }
        if settled { return raw }
        var kept = String.UnicodeScalarView()
        var removed = false
        for u in raw.unicodeScalars {
            if isStrippedInvisible(u.value), !(keepingMarks && u.value == 0x200B) { removed = true } else { kept.append(u) }
        }
        return nfc(removed ? String(kept) : raw)
    }

    private static func nfc(_ s: String) -> String {
        s.precomposedStringWithCanonicalMapping
    }

    // MARK: Quick ways
    //
    // A book of 5 MB is cut into words each time it is opened. The exact rules below look at every character several times,
    // so text that needs none of them takes a quick way first. A quick way never decides anything of its own: it answers only
    // where the exact rule gives the same answer, and leaves the rest to it.

    /// Letters and marks outside ASCII that composing never changes, that never join the character before them, and that are
    /// neither white space nor invisible: Latin, Greek, Cyrillic, Chinese, Japanese and Korean letters and common marks.
    static func isSettled(_ v: UInt32) -> Bool {
        switch v {
        case 0xA1...0xAC, 0xAE...0x2FF: return true                                    // Latin
        case 0x2010...0x2027, 0x2030...0x205E, 0x20A0...0x20C0: return true            // dashes, quotes, dots, currencies
        case 0x388...0x3FF, 0x400...0x482, 0x48A...0x52F, 0x1E00...0x1EFF: return true // Greek, Cyrillic, more Latin
        case 0x3001...0x3029, 0x3041...0x3096, 0x309D...0x30FF: return true            // Japanese
        case 0x4E00...0x9FFF, 0xAC00...0xD7A3, 0xFF01...0xFF9D, 0xFFFC: return true    // Chinese, Korean, full width, pictures
        default: return false
        }
    }

    /// True for a scalar that is no white space and starts a character of its own.
    private static func standsAlone(_ v: UInt32) -> Bool { (0x21...0x7E).contains(v) || isSettled(v) }

    private static func isPlainSpace(_ v: UInt32) -> Bool { v == 0x20 || (0x09...0x0D).contains(v) }

    /// `splitWords` and `cleanWord` in one pass over the bytes. Only a paragraph with a no-break space, a soft hyphen or white
    /// space outside ASCII needs the exact rules.
    private static func cutIntoWords(_ text: String) -> [String] {
        var text = text
        let quick: [String]? = text.withUTF8 { bytes in
            var words: [String] = []
            words.reserveCapacity(bytes.count / 6 + 1)
            var start = -1
            for i in bytes.indices {
                let b = bytes[i]
                if b == 0x20 || (b >= 0x09 && b <= 0x0D) {
                    if start >= 0 { words.append(String(decoding: UnsafeBufferPointer(rebasing: bytes[start..<i]), as: UTF8.self)) }
                    start = -1
                    continue
                }
                if start < 0 { start = i }
                if b >= 0xC2, b <= 0xE3, needsExactRules(bytes, at: i) { return nil }
            }
            if start >= 0 { words.append(String(decoding: UnsafeBufferPointer(rebasing: bytes[start...]), as: UTF8.self)) }
            return words
        }
        return quick ?? splitWords(text).compactMap(cleanWord)
    }

    /// True where a no-break space, a soft hyphen or white space outside ASCII begins. `bytes` are well-formed UTF-8.
    private static func needsExactRules(_ bytes: UnsafeBufferPointer<UInt8>, at i: Int) -> Bool {
        let second = i + 1 < bytes.count ? bytes[i + 1] : 0, third = i + 2 < bytes.count ? bytes[i + 2] : 0
        switch bytes[i] {
        case 0xC2: return second == 0xA0 || second == 0xAD || second == 0x85                  // U+00A0, U+00AD, U+0085
        case 0xE1: return second == 0x9A && third == 0x80                                      // U+1680
        case 0xE2: return (second == 0x80 && (third <= 0x8A || (0xA8...0xAF).contains(third))) // U+2000...200A, 2028...202F
            || (second == 0x81 && third == 0x9F)                                               // U+205F
        case 0xE3: return second == 0x80 && third == 0x80                                      // U+3000
        default: return false
        }
    }

    // MARK: Words

    private static let noBreakSpace: UInt32 = 0x00A0
    private static let narrowNoBreakSpace: UInt32 = 0x202F

    /// Marks French typography keeps next to a no-break space: `?` `!` `:` `;` `»` on its right, `«` on its left.
    private static func isGluedMarkAfterSpace(_ v: UInt32) -> Bool {
        v == 0x3F || v == 0x21 || v == 0x3A || v == 0x3B || v == 0xBB
    }

    /// Splits one paragraph into raw word tokens. Any white space separates words, except a narrow no-break space
    /// (always inside its word) and a no-break space next to French punctuation (see `blocks(from:markdown:)`).
    private static func splitWords(_ text: String) -> [String] {
        let scalars = Array(text.unicodeScalars)
        var words: [String] = []
        var current = String.UnicodeScalarView()
        func flush() {
            if !current.isEmpty { words.append(String(current)); current = String.UnicodeScalarView() }
        }
        for (i, u) in scalars.enumerated() {
            if u.value == narrowNoBreakSpace { current.append(u); continue }
            if u.value == noBreakSpace {
                // Look past a run of no-break spaces for the scalars on either side.
                var before = i - 1
                while before >= 0, scalars[before].value == noBreakSpace || scalars[before].value == narrowNoBreakSpace { before -= 1 }
                var after = i + 1
                while after < scalars.count, scalars[after].value == noBreakSpace || scalars[after].value == narrowNoBreakSpace { after += 1 }
                let afterOpeningQuote = before >= 0 && scalars[before].value == 0xAB
                let beforeMark = after < scalars.count && isGluedMarkAfterSpace(scalars[after].value)
                if afterOpeningQuote || beforeMark { current.append(u) } else { flush() }
                continue
            }
            if u.properties.isWhitespace { flush() } else { current.append(u) }
        }
        flush()
        return words
    }

    /// `splitWords` for a text with `Segmentation.marked`: U+200B separates words too. `tight` are the words that
    /// follow such a mark, with no white space before them.
    private static func splitMarked(_ text: String) -> (words: [String], tight: Set<Int>) {
        var words: [String] = []
        var tight = Set<Int>()
        for run in splitWords(text) {
            var first = true
            for piece in run.unicodeScalars.split(whereSeparator: { $0.value == 0x200B }) {
                guard let w = cleanWord(String(piece)) else { continue }
                if !first { tight.insert(words.count) }
                words.append(w)
                first = false
            }
        }
        return (words, tight)
    }

    /// Turns narrow no-break spaces (U+202F, French "1 234", "Quoi !") into no-break spaces (U+00A0), which the
    /// bundled fonts have, and trims white space off both ends. The no-break space stays inside its word.
    /// Returns nil when nothing is left.
    private static func cleanWord(_ w: String) -> String? {
        var scalars = String.UnicodeScalarView()
        for u in w.unicodeScalars {
            switch u.value {
            case 0x00AD: continue
            case narrowNoBreakSpace: scalars.append(Unicode.Scalar(noBreakSpace)!)
            default: scalars.append(u)
            }
        }
        var out = Substring(String(scalars))
        while let f = out.first, f.isWhitespace { out.removeFirst() }
        while let l = out.last, l.isWhitespace { out.removeLast() }
        return out.isEmpty ? nil : String(out)
    }

    /// Splits on \n, \r, \r\n, vertical tab, form feed, NEL, LS and PS. Drops a leading BOM.
    private static func splitLines(_ raw: String) -> [String] {
        var raw = raw
        return raw.withUTF8 { bytes in
            var lines: [String] = []
            var start = bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0
            var i = start
            while i < bytes.count {
                let b = bytes[i]
                var length = 0
                if b <= 0x0D {
                    if b >= 0x0A { length = b == 0x0D && i + 1 < bytes.count && bytes[i + 1] == 0x0A ? 2 : 1 }
                } else if b == 0xC2 {
                    if bytes[i + 1] == 0x85 { length = 2 }                                    // NEL
                } else if b == 0xE2, bytes[i + 1] == 0x80 {
                    if bytes[i + 2] == 0xA8 || bytes[i + 2] == 0xA9 { length = 3 }            // LS and PS
                }
                guard length > 0 else { i += 1; continue }
                lines.append(String(decoding: UnsafeBufferPointer(rebasing: bytes[start..<i]), as: UTF8.self))
                i += length
                start = i
            }
            lines.append(String(decoding: UnsafeBufferPointer(rebasing: bytes[start...]), as: UTF8.self))
            return lines
        }
    }

    private static func trimmed(_ s: String) -> String {
        // The quick way: plain spaces beside a letter or mark that stands alone. A space before a loose accent does not.
        let scalars = s.unicodeScalars
        var from = scalars.startIndex, to = scalars.endIndex
        while from < to, isPlainSpace(scalars[from].value) { from = scalars.index(after: from) }
        guard from < to else { return "" }
        var last = scalars.index(before: to)
        while isPlainSpace(scalars[last].value) { to = last; last = scalars.index(before: last) }
        if standsAlone(scalars[from].value), standsAlone(scalars[last].value) {
            return from == scalars.startIndex && to == scalars.endIndex ? s : String(scalars[from..<to])
        }
        var sub = Substring(s)
        while let f = sub.first, f.isWhitespace { sub.removeFirst() }
        while let l = sub.last, l.isWhitespace { sub.removeLast() }
        return String(sub)
    }

    private static func collapse(_ s: String) -> String {
        s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func shorten(_ s: String, limit: Int = 80) -> String {
        guard s.count > limit else { return s }
        var cut = String(s.prefix(limit - 1))
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) >= limit / 2 {
            cut = String(cut[..<space])
        }
        while let l = cut.last, l == " " || l == "," || l == ";" || l == ":" { cut.removeLast() }
        return cut + "…"
    }

    /// Text after `#`...`######` plus a space with the number of marks, or nil when the line is not a heading.
    private static func headingText(_ line: String) -> (text: String, level: Int)? {
        var hashes = 0
        for ch in line { if ch == "#" { hashes += 1 } else { break } }
        guard (1...6).contains(hashes) else { return nil }
        let rest = line.dropFirst(hashes)
        guard rest.isEmpty || rest.first!.isWhitespace else { return nil }
        var text = trimmed(String(rest))
        // Optional closing hashes: "## Title ##"
        if text.hasSuffix("#") {
            var t = Substring(text)
            while t.last == "#" { t.removeLast() }
            if t.isEmpty || t.last!.isWhitespace { text = trimmed(String(t)) }
        }
        return (text, hashes)
    }

    private static func bulletText(_ line: String) -> String? {
        guard let f = line.first, "-*+•".contains(f) else { return nil }
        let rest = line.dropFirst()
        guard let n = rest.first, n.isWhitespace else { return nil }
        let t = trimmed(String(rest))
        return t.isEmpty ? nil : t
    }

    private static func isNumbered(_ line: String) -> Bool {
        var digits = 0
        var it = line.makeIterator()
        while let c = it.next() {
            if c.isASCII && c.isNumber { digits += 1; if digits > 3 { return false }; continue }
            guard digits > 0, c == "." || c == ")" else { return false }
            if let n = it.next() { return n.isWhitespace }
            return false
        }
        return false
    }

    private static func isFence(_ line: String) -> Bool {
        line.hasPrefix("```") || line.hasPrefix("~~~")
    }

    private static func isRule(_ line: String) -> Bool {
        guard let mark = line.utf8.first, mark == 0x2D || mark == 0x2A || mark == 0x5F else { return false }   // - * _
        let chars = line.filter { !$0.isWhitespace }
        guard chars.count >= 3, let f = chars.first, "-*_".contains(f) else { return false }
        return chars.allSatisfy { $0 == f }
    }

    private static func stripQuote(_ line: String) -> String {
        var s = Substring(line)
        while s.first == ">" {
            s.removeFirst()
            while let f = s.first, f.isWhitespace { s.removeFirst() }
        }
        return String(s)
    }

    // MARK: Inline markdown

    // Link and image targets may hold one level of balanced parentheses, as in `https://en.wikipedia.org/wiki/Foo_(bar)`.
    private static let linkTarget = #"\((?:[^()]|\([^()]*\))*\)"#

    private static let inlineRules: [(NSRegularExpression, String)] = {
        let patterns: [(String, String)] = [
            (#"!\[([^\]]*)\]"# + linkTarget, "$1"),                         // image -> alt text
            (#"\[([^\]]+)\]"# + linkTarget, "$1"),                          // [text](url) -> text
            (#"\[([^\]]+)\]\[[^\]]*\]"#, "$1"),                            // [text][ref] -> text
            (#"<((?:https?://|mailto:)[^>\s]+)>"#, "$1"),                    // <https://x> -> https://x
            (#"\*\*(?=\S)(.+?)(?<=\S)\*\*"#, "$1"),                         // **bold**
            (#"(?<!\w)__(?=\S)(.+?)(?<=\S)__(?!\w)"#, "$1"),               // __bold__ (not inside a word: a__b__c stays)
            (#"~~(?=\S)(.+?)(?<=\S)~~"#, "$1"),                              // strike
            (#"(?<![*\w])\*(?=[^\s*])([^*]+?)(?<=[^\s*])\*(?![*\w])"#, "$1"), // *italic*
            (#"(?<![\w_])_(?=[^\s_])([^_]+?)(?<=[^\s_])_(?![\w_])"#, "$1"),  // _italic_ (not snake_case)
        ]
        return patterns.compactMap { p, t in
            (try? NSRegularExpression(pattern: p, options: [])).map { ($0, t) }
        }
    }()

    /// One left-to-right scan for the two things that must reach the output untouched: a backslash escape
    /// (`\*` of any ASCII punctuation) and an inline code span. Scanning them together gives the CommonMark
    /// precedence: an escaped backtick cannot open a span, and a backslash inside a span stays a backslash.
    private static let shieldedSpans: NSRegularExpression? =
        try? NSRegularExpression(pattern: #"\\([!-/:-@\[-`{-~])|`+([^`]+)`+"#, options: [])

    // While the emphasis and link rules run, shielded punctuation is swapped for a private-use stand-in
    // (U+E000 + the ASCII value) that no rule looks at. Text that already holds such scalars is left alone.
    private static let shieldBase: UInt32 = 0xE000

    private static func isASCIIPunctuation(_ v: UInt32) -> Bool {
        (0x21...0x2F).contains(v) || (0x3A...0x40).contains(v) || (0x5B...0x60).contains(v) || (0x7B...0x7E).contains(v)
    }

    private static func shield(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for u in text.unicodeScalars {
            if isASCIIPunctuation(u.value), let stand = Unicode.Scalar(shieldBase + u.value) { out.append(stand) } else { out.append(u) }
        }
        return String(out)
    }

    private static func unshield(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for u in text.unicodeScalars {
            if u.value >= shieldBase, isASCIIPunctuation(u.value - shieldBase), let plain = Unicode.Scalar(u.value - shieldBase) {
                out.append(plain)
            } else {
                out.append(u)
            }
        }
        return String(out)
    }

    private static func shieldEscapesAndCode(_ s: String) -> String {
        guard let re = shieldedSpans else { return s }
        let ns = NSString(string: s)
        var out = ""
        var last = 0
        for m in re.matches(in: s, options: [], range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let escaped = m.range(at: 1)
            let code = m.range(at: 2)
            out += shield(ns.substring(with: escaped.location != NSNotFound ? escaped : code))
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }

    private static func stripInline(_ s: String) -> String {
        // No byte of the marks * _ ` [ ~ < \ means no mark. Their bytes never occur inside another character.
        guard s.utf8.contains(where: { $0 == 0x2A || $0 == 0x5F || $0 == 0x60 || $0 == 0x5B || $0 == 0x7E || $0 == 0x3C || $0 == 0x5C })
        else { return s }
        guard s.contains(where: { "*_`[~<\\".contains($0) }) else { return s }
        if s.unicodeScalars.contains(where: { $0.value >= shieldBase && $0.value <= shieldBase + 0x7F }) { return s }
        var out = shieldEscapesAndCode(s)
        for (re, template) in inlineRules {
            let range = NSRange(out.startIndex..<out.endIndex, in: out)
            out = re.stringByReplacingMatches(in: out, options: [], range: range, withTemplate: template)
        }
        return unshield(out)
    }
}
