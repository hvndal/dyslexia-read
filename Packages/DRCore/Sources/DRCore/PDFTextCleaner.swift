import Foundation

/// Cleans text pulled out of a PDF page by page (the app extracts each page with PDFKit; this is the pure part).
/// Rejoins hard-wrapped lines into paragraphs, removes line-end hyphenation, drops running headers and footers and
/// bare page numbers, and keeps blank-line paragraph breaks. Foundation only.
/// The text of one PDF page as PDFKit gives it (`PDFPage.string`).
public struct PDFPageText: Equatable, Sendable {
    public var text: String
    /// The letter size of each line of `text` (split at line breaks), when it is known. A list of another length is ignored.
    public var lineSizes: [Double]?

    public init(text: String, lineSizes: [Double]? = nil) {
        self.text = text
        self.lineSizes = lineSizes
    }
}

/// An entry of the outline inside a PDF.
public struct PDFOutlineItem: Equatable, Sendable {
    public var title: String
    /// Which of the pages it points to, counted from 0.
    public var page: Int
    /// 0 for the top level.
    public var level: Int

    public init(title: String, page: Int, level: Int) {
        self.title = title
        self.page = page
        self.level = level
    }
}

public enum PDFTextCleaner {
    /// Turns the pages of a PDF into a text that can be read: running heads, page numbers, title and copyright pages, contents, notes
    /// and references are marked as left out, headings get their marks, and lines become paragraphs again, also across pages.
    /// Nothing is thrown away: every line is in one of the parts. `language` is only a hint.
    public static func cleanup(pages: [PDFPageText], outline: [PDFOutlineItem] = [], language: String? = nil) -> ImportCleanup {
        var book = ImportPDFBook(pages: pages, outline: outline, language: language)
        book.markFurniture()
        book.markBlankPages()
        book.markLicence()
        book.measure()
        book.markHeadings()
        book.markFrontMatter()
        book.markBackMatter()
        book.markPageNotes()
        book.findCitationStyle()
        book.setLevels()
        return book.finished()
    }

    /// Pages, one string each (in order). Returns paragraphs separated by one blank line.
    public static func clean(pages: [String]) -> String {
        var pageLines: [[String]] = pages.map { page in
            normalizedLines(page)
        }
        removeRunningLines(&pageLines)

        // Flatten. A line that opens a page (not the first) is marked so a paragraph can continue across the break.
        struct Item { var text: String?; var pageStart: Bool }
        var items: [Item] = []
        var firstPage = true
        for lines in pageLines {
            var opened = false
            for l in lines {
                if l.isEmpty { items.append(Item(text: nil, pageStart: false)); continue }
                items.append(Item(text: l, pageStart: !firstPage && !opened))
                opened = true
            }
            if opened { firstPage = false }
        }

        // Typical full line width, for the "short line ends a paragraph" rule.
        let lengths = items.compactMap { $0.text?.count }.sorted()
        let fullWidth: Int? = lengths.count >= 6 ? lengths[min(lengths.count - 1, Int(Double(lengths.count) * 0.9))] : nil

        var paragraphs: [String] = []
        var cur = ""
        var prevLen = 0
        func flush() {
            let t = cur.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { paragraphs.append(t) }
            cur = ""
        }

        for item in items {
            guard let line = item.text else { flush(); continue }
            if cur.isEmpty { cur = line; prevLen = line.count; continue }

            var startsNew = false
            if isBullet(line) { startsNew = true }
            else if item.pageStart && endsSentence(cur) { startsNew = true }
            else if let w = fullWidth, prevLen < Int(Double(w) * 0.6), endsSentence(cur), startsLikeSentence(line) { startsNew = true }

            if startsNew {
                flush()
                cur = line
            } else {
                cur = join(cur, line)
            }
            prevLen = line.count
        }
        flush()
        return paragraphs.joined(separator: "\n\n")
    }

    // MARK: Lines

    private static func normalizedLines(_ page: String) -> [String] {
        var text = page.replacingOccurrences(of: "\r\n", with: "\n")
        for sep in ["\r", "\u{0C}", "\u{0B}", "\u{85}", "\u{2028}", "\u{2029}"] {
            text = text.replacingOccurrences(of: sep, with: "\n")
        }
        var lines = text.components(separatedBy: "\n").map { collapseSpaces($0) }
        // Trim leading and trailing blank lines of the page.
        while let f = lines.first, f.isEmpty { lines.removeFirst() }
        while let l = lines.last, l.isEmpty { lines.removeLast() }
        return lines
    }

    private static func collapseSpaces(_ s: String) -> String {
        var out = ""
        var lastSpace = false
        for ch in s {
            if ch == " " || ch == "\t" {
                if !lastSpace { out.append(" ") }
                lastSpace = true
            } else {
                out.append(ch); lastSpace = false
            }
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    // MARK: Running headers, footers, page numbers

    /// How many lines at the top and bottom of a page can be a running header or footer. Short pages only use one,
    /// so a page that is mostly body text never loses its body.
    private static func edgeCount(_ nonEmpty: Int) -> Int { nonEmpty >= 6 ? 2 : 1 }

    private static func removeRunningLines(_ pages: inout [[String]]) {
        guard !pages.isEmpty else { return }
        // Indices of the first and last `edgeLines` non-empty lines of each page.
        func edgeIndices(_ lines: [String]) -> [Int] {
            let nonEmpty = lines.indices.filter { !lines[$0].isEmpty }
            let k = edgeCount(nonEmpty.count)
            return Array(Set(nonEmpty.prefix(k) + nonEmpty.suffix(k))).sorted()
        }
        var counts: [String: Int] = [:]
        for lines in pages {
            var seen = Set<String>()
            for i in edgeIndices(lines) {
                let key = fingerprint(lines[i])
                if !key.isEmpty, seen.insert(key).inserted { counts[key, default: 0] += 1 }
            }
        }
        let needed = max(2, Int((Double(pages.count) * 0.6).rounded(.up)))
        for p in pages.indices {
            var drop = Set<Int>()
            for i in edgeIndices(pages[p]) {
                let line = pages[p][i]
                let key = fingerprint(line)
                // A bare page number only counts on the very first or very last line of the page.
                let outermost = i == pages[p].firstIndex(where: { !$0.isEmpty }) || i == pages[p].lastIndex(where: { !$0.isEmpty })
                if (outermost && isPageNumber(line)) || (counts[key] ?? 0) >= needed { drop.insert(i) }
            }
            if drop.isEmpty { continue }
            var kept: [String] = []
            for (i, l) in pages[p].enumerated() where !drop.contains(i) { kept.append(l) }
            pages[p] = kept
        }
    }

    /// Lower case, digits as "#", spaces collapsed. "Chapter 3   |  12" and "chapter 3 | 14" share a fingerprint.
    private static func fingerprint(_ line: String) -> String {
        var out = ""
        for ch in line.lowercased() {
            if ch.isNumber { if out.last != "#" { out.append("#") } } else { out.append(ch) }
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// "12", "- 12 -", "Page 12", "12 of 40", "12 / 40", and roman numerals i to xxxix.
    private static let pageWords = ["第", "стр.", "сторінка", "с.", "σελίδα", "σελ.", "עמוד", "עמ׳", "صفحة", "ص", "صفحه", "صفحہ", "पृष्ठ", "পৃষ্ঠা", "பக்கம்", "หน้า", "გვერდი", "էջ"]
    private static let pageTails = ["頁", "页", "ページ", "쪽", "페이지"]
    static func isPageNumber(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: CharacterSet(charactersIn: " -–—.\u{00A0}"))
        if t.isEmpty { return false }
        let lower = t.lowercased()
        var body = Substring(lower)
        if body.hasPrefix("page ") { body = body.dropFirst(5) }
        else if body.hasPrefix("p. ") { body = body.dropFirst(3) }
        else if body.hasPrefix("p.") { body = body.dropFirst(2) }
        else if let w = pageWords.first(where: { body.hasPrefix($0) }) { body = body.dropFirst(w.count) }
        if let w = pageTails.first(where: { body.hasSuffix($0) }) { body = body.dropLast(w.count) }
        let s = body.trimmingCharacters(in: .whitespaces)
        func allDigits(_ x: String, max: Int) -> Bool { !x.isEmpty && x.count <= max && x.unicodeScalars.allSatisfy { $0.properties.numericType == .decimal } }
        if allDigits(s, max: 5) { return true }
        for sep in [" of ", "/", " / "] {
            let parts = s.components(separatedBy: sep)
            if parts.count == 2, allDigits(parts[0].trimmingCharacters(in: .whitespaces), max: 5),
               allDigits(parts[1].trimmingCharacters(in: .whitespaces), max: 5) { return true }
        }
        // Roman numerals i ... xxxix (front matter), whole line only.
        if !s.isEmpty, s.range(of: "^x{0,3}(ix|iv|v?i{0,3})$", options: .regularExpression) != nil { return true }
        return false
    }

    // MARK: Joining

    private static let closers: Set<Character> = ["\"", "'", "\u{201D}", "\u{2019}", ")", "]", "\u{00BB}", "}", "」", "』", "）", "】", "》"]
    private static let enders: Set<Character> = Set([".", "?", "!", ":", "\u{2026}"]).union(SentenceRules.cjkTerminals)

    private static func endsSentence(_ s: String) -> Bool {
        var i = s.endIndex
        while i > s.startIndex {
            i = s.index(before: i)
            let c = s[i]
            if closers.contains(c) { continue }
            return enders.contains(c)
        }
        return false
    }

    private static func startsLikeSentence(_ s: String) -> Bool {
        guard let f = s.first else { return false }
        if f.isUppercase || f.isNumber { return true }
        // Scripts without capital letters: any letter can open a sentence, the line before decides.
        if let u = f.unicodeScalars.first, let s = ScriptProfile.script(of: u), !ScriptProfile.of(s).hasLetterCase { return true }
        return ["\"", "\u{201C}", "\u{2018}", "'", "\u{00AB}", "(", "\u{2014}", "\u{2013}"].contains(f)
    }

    private static func isBullet(_ line: String) -> Bool {
        for m in ["\u{2022} ", "\u{25AA} ", "\u{25E6} ", "\u{25CF} ", "- ", "* ", "\u{2013} ", "\u{2014} "] where line.hasPrefix(m) { return true }
        return line == "\u{2022}"
    }

    private static let hyphens: Set<Character> = ["-", "\u{2010}", "\u{00AD}"]

    /// Joins two lines of one paragraph. "word-" + "break" becomes "wordbreak"; "Anglo-" + "Saxon" keeps its hyphen.
    private static func join(_ a: String, _ b: String) -> String {
        guard let last = a.last else { return b }
        if hyphens.contains(last) {
            let before = a.dropLast()
            if let prev = before.last, prev.isLetter {
                if last == "\u{00AD}" { return String(before) + b }
                if let first = b.first, first.isLowercase { return String(before) + b }
                if last == "-" || last == "\u{2010}" { return a + b }
            }
        }
        if let x = a.unicodeScalars.last, let y = b.unicodeScalars.first, Segmentation.joinsTight(x, y) { return a + b }
        return a + " " + b
    }
}
