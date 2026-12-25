import Foundation

/// Marks word starts in text written without spaces. Done once, when a text is imported, and saved with it, so a
/// saved place (a word number) can never move because of a new iOS or app version.
public enum Segmentation {
    /// Words are split at white space only: every text saved by version 1.1 or older, and every Latin text.
    public static let none = 0
    /// U+200B in `Document.text` is a word start that shows no space. U+3000 at the start of a line starts a paragraph.
    public static let marked = 1

    static let mark: Unicode.Scalar = "\u{200B}"

    /// `raw` with word starts marked, and the value for `Document.segmentation`. Text without such a script comes back
    /// exactly as it was, with `none`.
    public static func prepare(_ raw: String, markdown: Bool, using segmenter: any WordSegmenting) -> (text: String, segmentation: Int) {
        guard hasLongUnspacedRun(raw) else { return (raw, none) }
        let main = ScriptProfile.dominant(in: raw)
        // Lines are only re-read in a text that is mostly in such a script; an English text with a Chinese quote keeps its lines.
        let relines = ScriptProfile.of(main).needsSegmenter
        let han = ScriptProfile.hanScript(in: raw)
        var source = TextModel.normalized(raw)       // drops old U+200B, BOM, joiners; NFC
        source.makeContiguousUTF8()
        if relines { source = relined(source, markdown: markdown) }
        // Built with `String.append`: appending a view to `String.UnicodeScalarView` copies the whole text every time.
        var out = ""
        out.reserveCapacity(source.utf8.count * 3 / 2)
        var run = String.UnicodeScalarView()
        var runNeedsWork = false
        func flush() {
            if run.isEmpty { return }
            out.append(runNeedsWork ? marked(String(run), han: han, using: segmenter) : String(run))
            run = String.UnicodeScalarView()
            runNeedsWork = false
        }
        for u in source.unicodeScalars {
            if u.properties.isWhitespace { flush(); out.unicodeScalars.append(u) } else {
                run.append(u)
                if !runNeedsWork { runNeedsWork = isUnspaced(u) }
            }
        }
        flush()
        return (out, marked)
    }

    /// One run without white space, with a mark at every allowed word start.
    static func marked(_ run: String, han: Script, using segmenter: any WordSegmenting) -> String {
        let v = run.unicodeScalars
        let first = v.lazy.compactMap { ScriptProfile.script(of: $0) }.first { ScriptProfile.of($0).needsSegmenter } ?? han
        let starts = Set(segmenter.wordStarts(in: run, script: first == .chinese || first == .japanese ? han : first))
        let quotes = shortQuotes(v)
        var out = String.UnicodeScalarView()
        var previous: Unicode.Scalar?
        for i in v.indices {
            let u = v[i]
            if let p = previous, !quotes.contains(i), mayBreak(between: p, and: u), starts.contains(i) || alwaysBreaks(after: p) { out.append(mark) }
            out.append(u)
            previous = u
        }
        return String(out)
    }

    /// Places inside a quotation of at most four letters (「はい」), which stays in one piece.
    private static func shortQuotes(_ v: String.UnicodeScalarView) -> Set<String.Index> {
        var out = Set<String.Index>()
        var inside: [String.Index] = []
        var open = false
        for i in v.indices {
            switch v[i].value {
            case 0x300C, 0x300E, 0x201C: open = true; inside = []
            case 0x300D, 0x300F, 0x201D: if open, inside.count <= 4 { out.formUnion(inside) }; open = false
            default: if open { inside.append(i) }
            }
        }
        return out
    }

    /// At least four letters of such a script in a row: a text worth marking.
    static func hasLongUnspacedRun(_ raw: String) -> Bool {
        var n = 0
        for u in raw.unicodeScalars {
            if isUnspaced(u) { n += 1; if n >= 4 { return true } } else if u.properties.isAlphabetic || u.properties.isWhitespace { n = 0 }
        }
        return false
    }

    /// Never inside a letter with its marks, before a closing mark, after an opening one, or inside a Latin word,
    /// number or web address.
    static func mayBreak(between a: Unicode.Scalar, and b: Unicode.Scalar) -> Bool {
        switch b.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark, .closePunctuation, .finalPunctuation, .modifierLetter: return false
        default: break
        }
        if b.value == 0xE33 || b.value == 0xEB3 || b.value == 0x200D || a.value == 0x200D { return false }   // sara am, ZWJ
        if notAtStart.contains(b) || notAtEnd.contains(a) { return false }
        // "３．１４" and "１，０００" stay whole.
        if a.value == 0xFF0E || a.value == 0xFF0C || a.value == 0xFF1A, b.properties.numericType == .decimal { return false }
        if a.properties.generalCategory == .openPunctuation || a.properties.generalCategory == .initialPunctuation { return false }
        return !(isPlain(a) && isPlain(b))
    }

    private static func alwaysBreaks(after a: Unicode.Scalar) -> Bool { pauses.contains(a) }

    private static func isPlain(_ u: Unicode.Scalar) -> Bool {
        (0x21...0x7E).contains(u.value) || (u.properties.isAlphabetic && ScriptProfile.script(of: u) == .latin) || (0xFF10...0xFF19).contains(u.value)
    }

    static let pauses: Set<Unicode.Scalar> = ["、", "，", "。", "！", "？", "；", "：", "．", "｡", "､", "﹐", "﹔", "﹕", "﹖", "﹗", "」", "』", "）", "】", "》", "〉", "〕", "”"]
    static let notAtStart: Set<Unicode.Scalar> = pauses.union(["・", "ー", "々", "ゝ", "ゞ", "ヽ", "ヾ", "…", "‥", "～", "〜", "%", "％", "℃", "°", ".", ",", "!", "?", ":", ";", ")", "]", "}", "’", "»", "ๆ", "ฯ", "ໆ", "។", "៕", "၊", "။",
        "ぁ", "ぃ", "ぅ", "ぇ", "ぉ", "っ", "ゃ", "ゅ", "ょ", "ゎ", "ァ", "ィ", "ゥ", "ェ", "ォ", "ッ", "ャ", "ュ", "ョ", "ヮ", "ヵ", "ヶ"])
    static let notAtEnd: Set<Unicode.Scalar> = ["「", "『", "（", "【", "《", "〈", "〔", "“", "‘", "(", "[", "{", "«", "¥", "￥", "$", "＄", "#", "＃", "@"]

    /// Letters (and full stops) of scripts written without spaces between words.
    static func isUnspaced(_ u: Unicode.Scalar) -> Bool {
        switch ScriptProfile.script(of: u) {
        case .chinese?, .japanese?, .thai?, .lao?, .khmer?, .myanmar?: return true
        default: return false
        }
    }

    /// Settles what a line end means, so that afterwards only a blank line ends a paragraph (`TextModel.blocks`).
    /// - Lines wrapped by hand (most lines equally long) are joined, without a gap when both sides belong to a script
    ///   without spaces (CSS Text 3, 4.1.3). A line that starts with U+3000 still starts a paragraph.
    /// - Otherwise every line is a paragraph, as in Japanese and Chinese e-books. Markdown keeps its own rule.
    static func relined(_ text: String, markdown: Bool) -> String {
        let v = text.unicodeScalars
        var lines: [Substring] = []
        var from = v.startIndex, i = v.startIndex
        while i != v.endIndex {
            let u = v[i]
            guard u.value == 0x0A || u.value == 0x0D || u.value == 0x2028 || u.value == 0x2029 else { i = v.index(after: i); continue }
            lines.append(text[from..<i])
            var j = v.index(after: i)
            if u.value == 0x0D, j != v.endIndex, v[j].value == 0x0A { j = v.index(after: j) }
            i = j
            from = j
        }
        lines.append(text[from...])
        let wrapped = markdown || isWrapped(lines.map(\.unicodeScalars.count))

        var out = ""
        out.reserveCapacity(text.utf8.count + lines.count)
        for (n, line) in lines.enumerated() {
            if n > 0 {
                let before = lines[n - 1].unicodeScalars.last, after = line.unicodeScalars.first
                if line.isEmpty || lines[n - 1].isEmpty { out.append("\n") }
                else if !wrapped || after?.value == 0x3000 { out.append("\n\n") }
                else if let a = before, let b = after, joinsWithoutSpace(a), joinsWithoutSpace(b) {}
                else { out.append("\n") }
            }
            out.append(contentsOf: line)
        }
        return out
    }

    /// True when at least half of the non-empty lines are within two characters of the longest usual line (the 90th
    /// percentile), and that line is no longer than 100 characters. Fewer than 6 lines: all but the last must be.
    static func isWrapped(_ lengths: [Int]) -> Bool {
        let shown = lengths.filter { $0 > 0 }
        let n = shown.sorted()
        if n.count < 6 {        // a few pasted lines: wrapped when all but the last fill the same width
            guard n.count >= 2, let long = n.last, (12...100).contains(long) else { return false }
            return shown.dropLast().allSatisfy { long - $0 <= 2 }
        }
        let long = n[min(n.count - 1, n.count * 9 / 10)]
        guard long <= 100 else { return false }
        return n.filter { abs($0 - long) <= 2 }.count * 2 >= n.count
    }

    /// `<br>` between `a` and `b` (EPUB and web pages): Japanese and Chinese books end paragraphs with it. True after a
    /// full stop or closing quote, or before the full-width space that opens a paragraph.
    public static func breakEndsParagraph(_ a: Unicode.Scalar, _ b: Unicode.Scalar) -> Bool {
        if b.value == 0x3000 { return true }
        guard involvesUnspaced(a, b) else { return false }
        return SentenceRules.cjkTerminals.contains(Character(a)) || ["」", "』", "）", "”"].contains(a)
    }

    /// True when a line ending in `a` and a line starting with `b` belong together without a space. For the importers
    /// (`PDFTextCleaner.join`, `EPUBImporter.collapse`, `ArticleExtractor`).
    public static func joinsTight(_ a: Unicode.Scalar, _ b: Unicode.Scalar) -> Bool {
        joinsWithoutSpace(a) && joinsWithoutSpace(b) && involvesUnspaced(a, b)
    }

    /// Curly quotes and "…" are shared with Latin texts, so one side must be a letter or a full-width mark of such a script.
    private static func involvesUnspaced(_ a: Unicode.Scalar, _ b: Unicode.Scalar) -> Bool {
        func wide(_ u: Unicode.Scalar) -> Bool { (0x3001...0x303F).contains(u.value) || (0xFF01...0xFF60).contains(u.value) }
        return isUnspaced(a) || isUnspaced(b) || wide(a) || wide(b)
    }

    private static func joinsWithoutSpace(_ u: Unicode.Scalar) -> Bool {
        isUnspaced(u) || pauses.contains(u) || notAtEnd.contains(u) || u == "…" || u == "ー"
    }
}

extension Segmentation {
    /// Turns word numbers of a text cut the old way into word numbers of the same text with marks. Works on the letters:
    /// both versions show the same characters in the same order, so the n-th visible character is the same one.
    public struct WordMap: Sendable {
        private let oldStarts: [Int]
        private let newStarts: [Int]

        public init(from old: [Block], to new: [Block]) {
            oldStarts = Self.starts(old)
            newStarts = Self.starts(new)
        }

        /// The new word that holds the first character of old word `index`. Rising, never outside the text.
        public func newIndex(forOld index: Int) -> Int {
            guard !oldStarts.isEmpty, !newStarts.isEmpty else { return 0 }
            let target = oldStarts[min(max(0, index), oldStarts.count - 1)]
            return SpeechPlan.wordIndex(atUTF16: target, offsets: newStarts)
        }

        /// Characters (UTF-16, spaces left out) before each word.
        private static func starts(_ blocks: [Block]) -> [Int] {
            var out: [Int] = []
            var n = 0
            for b in blocks { for w in b.words { out.append(n); n += w.utf16.count } }
            return out
        }
    }
}

extension Segmentation {
    /// `prepare` for the app. Reads only the phrase files this text needs: `load` gets "ja", "zh-hans", "zh-hant" or
    /// "th" and returns the file's bytes. Without its file a text is still cut, at commas and full stops only.
    public static func prepare(_ raw: String, markdown: Bool, load: (String) -> Data?) -> (text: String, segmentation: Int) {
        guard hasLongUnspacedRun(raw) else { return (raw, none) }
        let found = Set(raw.unicodeScalars.lazy.compactMap { ScriptProfile.script(of: $0) })
        var models: [Script: PhraseModel] = [:]
        func add(_ script: Script, _ name: String) { if let d = load(name), let m = try? PhraseModel(json: d) { models[script] = m } }
        if found.contains(.chinese) || found.contains(.japanese) {
            if ScriptProfile.hanScript(in: raw) == .japanese { add(.japanese, "ja") }
            else { add(.chinese, ScriptProfile.isTraditional(raw) ? "zh-hant" : "zh-hans") }
        }
        if found.contains(.thai) { add(.thai, "th") }
        return prepare(raw, markdown: markdown, using: SegmenterSet(models: models))
    }

    /// Words as one string for a voice or VoiceOver: spaces between them, except inside a script written without spaces.
    public static func spoken(_ words: [String]) -> String {
        var out = ""
        for w in words {
            if let a = out.unicodeScalars.last, let b = w.unicodeScalars.first, !joinsTight(a, b) { out += " " }
            out += w
        }
        return out
    }
}
