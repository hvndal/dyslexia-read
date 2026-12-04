import Foundation

/// A paragraph or heading, already split into words.
public struct Block: Equatable, Sendable {
    public var heading: Bool
    /// Global index of this block's first word.
    public var start: Int
    public var words: [String]

    public init(heading: Bool, start: Int, words: [String]) {
        self.heading = heading
        self.start = start
        self.words = words
    }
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

    public init(string: String, firstWord: Int, wordRanges: [Range<Int>], headingWords: Set<Int>, blockStartWords: [Int]) {
        self.string = string
        self.firstWord = firstWord
        self.wordRanges = wordRanges
        self.headingWords = headingWords
        self.blockStartWords = blockStartWords
    }
}

public enum TextModel {
    /// Words rendered at once by the reader.
    public static let windowSize: Int = 2500

    // MARK: Parsing

    /// Splits text into paragraphs and headings of words.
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
    public static func blocks(from raw: String, markdown: Bool) -> [Block] {
        let source = normalized(raw)
        var blocks: [Block] = []
        var count = 0
        var para: [String] = []
        var inFence = false

        func add(_ text: String, heading: Bool) {
            let words = splitWords(text).compactMap(cleanWord)
            guard !words.isEmpty else { return }
            blocks.append(Block(heading: heading, start: count, words: words))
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
                add(markdown ? stripInline(h) : h, heading: true)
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
    /// otherwise the first line of text without heading marks, otherwise "Untitled".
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
            if let h = headingText(t) { t = h }
            t = collapse(t)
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
                if k > from { string.append(" "); offset += 1 }
                let w = b.words[k]
                let n = w.utf16.count
                ranges.append(offset..<(offset + n))
                offset += n
                string.append(w)
                if b.heading { headings.insert(b.start + k) }
            }
        }
        return RenderedText(string: string, firstWord: lo, wordRanges: ranges, headingWords: headings, blockStartWords: starts)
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

    /// Imported text with invisible characters removed, composed to NFC. Pure ASCII text is returned as it is.
    static func normalized(_ raw: String) -> String {
        var needsWork = false
        for u in raw.unicodeScalars where u.value >= 0x80 { needsWork = true; break }
        guard needsWork else { return raw }
        var kept = String.UnicodeScalarView()
        var removed = false
        for u in raw.unicodeScalars {
            if isStrippedInvisible(u.value) { removed = true } else { kept.append(u) }
        }
        return nfc(removed ? String(kept) : raw)
    }

    private static func nfc(_ s: String) -> String {
        s.precomposedStringWithCanonicalMapping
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
        var lines: [String] = []
        var cur = String.UnicodeScalarView()
        var previousWasCR = false
        var firstScalar = true
        for u in raw.unicodeScalars {
            if firstScalar { firstScalar = false; if u.value == 0xFEFF { continue } }
            switch u.value {
            case 0x0A where previousWasCR:
                previousWasCR = false
            case 0x0A, 0x0B, 0x0C, 0x0D, 0x85, 0x2028, 0x2029:
                lines.append(String(cur))
                cur = String.UnicodeScalarView()
                previousWasCR = (u.value == 0x0D)
            default:
                previousWasCR = false
                cur.append(u)
            }
        }
        lines.append(String(cur))
        return lines
    }

    private static func trimmed(_ s: String) -> String {
        var sub = Substring(s)
        while let f = sub.first, f.isWhitespace { sub.removeFirst() }
        while let l = sub.last, l.isWhitespace { sub.removeLast() }
        return String(sub)
    }

    private static func collapse(_ s: String) -> String {
        s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private static func shorten(_ s: String, limit: Int = 80) -> String {
        guard s.count > limit else { return s }
        var cut = String(s.prefix(limit - 1))
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) >= limit / 2 {
            cut = String(cut[..<space])
        }
        while let l = cut.last, l == " " || l == "," || l == ";" || l == ":" { cut.removeLast() }
        return cut + "…"
    }

    /// Text after `#`...`######` plus a space, or nil when the line is not a heading.
    private static func headingText(_ line: String) -> String? {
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
        return text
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
