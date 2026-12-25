import Foundation

/// One line of a PDF page on its way to the reader.
struct ImportPDFLine {
    var text: String
    var page: Int
    /// Letter size, 0 when it is not known.
    var size: Double
    /// Letters and spaces.
    var length: Int
    /// An empty line stands in front of it.
    var gap: Bool
    var reason: LeftOutReason?
    /// Lines that are left out as one piece share a number.
    var piece = 0
    /// Lines of one heading share a number, 0 for text.
    var heading = 0
    /// 2 or 3, set at the end.
    var level = 0
    /// How deep the heading is in the PDF's own outline, -1 when it is not in there.
    var outlineLevel = -1
}

/// A PDF while it is being cleaned: every line keeps its place, and a line that is left out only gets a reason.
struct ImportPDFBook {
    var lines: [ImportPDFLine] = []
    /// The lines of each page.
    var pages: [Range<Int>] = []
    let outline: [PDFOutlineItem]
    let language: String?
    /// The letter size most pages use, 0 when sizes are not known.
    var bodySize = 0.0
    /// The letter size most of each page uses.
    var pageSizes: [Double] = []
    /// Letters in a full line of text.
    var width = 60.0
    /// Running heads that were found, folded, with the number of their pages.
    var runningHeads: [String: Int] = [:]
    var lastPiece = 0
    var lastHeading = 0
    /// Marks of the notes at the foot of each page.
    var notesOnPage: [Int: Set<String>] = [:]
    /// Numbers of the notes that stand together behind the text.
    var endnotes: Set<Int> = []
    /// Highest number of the list of references, 0 when it is not numbered.
    var referenceCount = 0
    /// Words the book writes with a hyphen inside a line.
    var compounds: Set<String> = []
    /// Marks of notes inside a line, by line, in Unicode scalars.
    var cuts: [Int: [Range<Int>]] = [:]
    /// Citations stand right behind the word: "word[12]".
    var citesGlued = false

    init(pages input: [PDFPageText], outline: [PDFOutlineItem], language: String?) {
        // Outlines point to pages that do not exist, or have no title, more often than one would think.
        self.outline = outline.filter { input.indices.contains($0.page) && !$0.title.isEmpty }.map { PDFOutlineItem(title: $0.title, page: $0.page, level: min(max($0.level, 1), 20)) }
        self.language = language
        for (p, page) in input.enumerated() {
            let start = lines.count
            var text = page.text
            if text.utf8.contains(0x0D) { text = text.replacingOccurrences(of: "\r\n", with: "\n") }
            // Which of the lines between "\n" every line belongs to: the sizes are counted that way.
            var owner: [Int] = [], raw: [Substring] = []
            for (n, whole) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                for piece in whole.split(omittingEmptySubsequences: false, whereSeparator: { ["\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}"].contains($0) }) {
                    raw.append(piece)
                    owner.append(n)
                }
            }
            let cleaned = raw.map { ImportText.line(String($0)) }
            // When the sizes do not fit, the page is read without them.
            var sizes: [Double]?
            if let given = page.lineSizes {
                if given.count == (owner.last ?? 0) + 1 { sizes = owner.map { given[$0] } } else if given.count == cleaned.filter({ !$0.isEmpty }).count {
                    var k = 0
                    sizes = cleaned.map { line in
                        if line.isEmpty { return 0 }
                        defer { k += 1 }
                        return given[k]
                    }
                }
            }
            var gap = false
            for (i, line) in cleaned.enumerated() {
                if line.isEmpty { gap = lines.count > start; continue }
                let size = sizes.map { $0[i] } ?? 0
                lines.append(ImportPDFLine(text: line, page: p, size: size.isFinite && size > 0 && size < 2000 ? size : 0, length: line.unicodeScalars.count, gap: gap))
                gap = false
            }
            pages.append(start..<lines.count)
        }
        measure()
        for l in lines where l.text.utf8.contains(0x2D) {
            for w in l.text.split(separator: " ") where w.dropFirst().dropLast().contains("-") {
                let word = ImportText.trimmedWord(w.lowercased())
                if word.utf8.count <= 40, word.contains("-") { compounds.insert(word) }
            }
        }
    }

    // MARK: Measures

    /// Lines of a page that are still part of the text.
    func kept(_ p: Int) -> [Int] { pages[p].filter { lines[$0].reason == nil } }

    mutating func newPiece() -> Int { lastPiece += 1; return lastPiece }

    mutating func leaveOut<S: Sequence>(_ which: S, _ reason: LeftOutReason, piece: Int? = nil) where S.Element == Int {
        let number = piece ?? newPiece()
        for i in which where lines[i].reason == nil {
            lines[i].reason = reason
            lines[i].piece = number
        }
    }

    /// The usual letter size and line length. A size counts by the pages that mostly use it: long notes in small type at the back must
    /// not make the text look like headings.
    mutating func measure() {
        pageSizes = pages.map { range in
            var weight: [Double: Int] = [:]
            for i in range where lines[i].size > 0 && lines[i].reason == nil { weight[lines[i].size, default: 0] += lines[i].length }
            return weight.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key ?? 0
        }
        var votes: [Double: Int] = [:]
        for (p, size) in pageSizes.enumerated() where size > 0 {
            votes[size, default: 0] += min(1500, pages[p].reduce(0) { $0 + (lines[$1].reason == nil ? lines[$1].length : 0) })
        }
        bodySize = votes.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key ?? 0
        var lengths: [Int] = []
        for l in lines where l.reason == nil && (l.size == 0 || abs(l.size - bodySize) <= bodySize * 0.03) { lengths.append(l.length) }
        lengths.sort()
        width = lengths.isEmpty ? 60 : Double(max(20, lengths[min(lengths.count - 1, lengths.count * 3 / 4)]))
    }

    /// Letters in a full line of this line's size.
    func fullLine(_ i: Int) -> Double {
        let s = lines[i].size
        return s > 0 && bodySize > 0 ? width * bodySize / min(max(s, bodySize / 2), bodySize * 2) : width
    }

    /// A line of running text: nearly full, and next to another one.
    func isProse(_ i: Int) -> Bool {
        func full(_ k: Int) -> Bool { lines.indices.contains(k) && lines[k].page == lines[i].page && Double(lines[k].length) >= fullLine(k) * 0.7 }
        return full(i) && (full(i - 1) || full(i + 1)) && ImportText.words(lines[i].text) >= 5
    }

    func proseWords(_ p: Int) -> Int { kept(p).reduce(0) { $0 + (isProse($1) ? ImportText.words(lines[$1].text) : 0) } }

    // MARK: Running heads and page numbers

    /// Which numbers count along with the pages. A number at the edge of a page is only its page number when other pages near it
    /// show theirs at the same distance: a chapter may well be called "12".
    private struct Numbering {
        var pages: [String: Set<Int>] = [:]
        /// Pages with any number of a style. In a list of notes every page has some year at its edge.
        var styles: [String: Set<Int>] = [:]
        let count: Int

        static func key(_ m: ImportPageMark, _ p: Int) -> String { "\(m.style)|\(m.value - p)" }

        mutating func add(_ m: ImportPageMark, _ p: Int) {
            pages[Self.key(m, p), default: []].insert(p)
            styles[m.style, default: []].insert(p)
        }

        func accepts(_ m: ImportPageMark, _ p: Int) -> Bool {
            guard let seen = pages[Self.key(m, p)] else { return false }
            let near = ImportPDFBook.near(seen, p, 10)
            if near >= 2, near * 3 >= ImportPDFBook.near(styles[m.style] ?? [], p, 10) { return true }
            if count >= 2, count <= 4, seen.count == count { return true }
            // "Page 3 of 10" says itself what it is.
            return near >= 1 && (m.named || m.total != nil) || (m.total == count && m.value == p + 1)
        }
    }

    static func near(_ pages: Set<Int>, _ p: Int, _ distance: Int) -> Int {
        var n = 0
        for q in (p - distance)...(p + distance) where q != p && pages.contains(q) { n += 1 }
        return n
    }

    private struct Parsed {
        var whole: ImportPageMark?
        var edges: [(mark: ImportPageMark, key: String, leading: Bool)]
        var key: String
        /// `key` without spaces.
        var flat: String
    }

    /// Everything known about a text that stands at the edge of pages.
    private struct Group {
        var pages: Set<Int> = []
        var numbered: Set<Int> = []
        /// Pages with a page number on a line of its own at the same edge.
        var beside: Set<Int> = []
        var leading = 0, trailing = 0
        /// Pages where a sentence runs on across the edge.
        var runsOn = 0
        /// How often it has which letter size, in tenths, and the usual one.
        var sizes: [Int: Int] = [:]
        var usualSize = 0.0

        mutating func add(size: Double) {
            guard size > 0 else { return }
            let k = Int((size * 10).rounded())
            sizes[k, default: 0] += 1
            if sizes[k]! >= sizes[Int((usualSize * 10).rounded())] ?? 0 { usualSize = Double(k) / 10 }
        }
    }

    /// A stamp that is written downwards at the side of every page comes as a run of tiny lines, a few letters each and in a
    /// different order every time. The letters are the same.
    private mutating func markSideStamps() {
        guard pages.count >= 3 else { return }
        func tiny(_ i: Int) -> Bool {
            let words = lines[i].text.split(separator: " ")
            return lines[i].length <= 260 && words.filter { $0.utf8.count <= 2 }.count * 10 >= words.count * 8
        }
        func signature(_ r: Range<Int>) -> String {
            var all: [UInt8] = []
            for i in r { all.append(contentsOf: lines[i].text.utf8.filter { $0 != 0x20 }) }
            // Words, not a table of figures that comes back on the next page.
            let letters = all.filter { ($0 | 0x20) >= 0x61 && ($0 | 0x20) <= 0x7A || $0 >= 0x80 }.count
            return all.count >= 14 && letters * 2 >= all.count ? String(decoding: all.sorted(), as: UTF8.self) : ""
        }
        var seen: [String: Set<Int>] = [:]
        var candidates: [Int: [(range: Range<Int>, sign: String)]] = [:]
        for p in pages.indices {
            var s = pages[p].lowerBound
            while s < pages[p].upperBound {
                var e = s
                while e < pages[p].upperBound, tiny(e) { e += 1 }
                defer { s = max(e, s + 1) }
                guard e - s >= 3 || (e > s && lines[s].length >= 24) else { continue }
                // A table or the page number may touch the stamp.
                for a in s..<min(e, s + 4) {
                    for z in stride(from: e, to: max(a, e - 4), by: -1) {
                        let sign = signature(a..<z)
                        if sign.isEmpty { continue }
                        candidates[p, default: []].append((a..<z, sign))
                        seen[sign, default: []].insert(p)
                    }
                }
            }
        }
        for (p, list) in candidates {
            guard let best = list.filter({ Self.near(seen[$0.sign]!, p, 6) >= 2 }).max(by: { $0.sign.utf8.count < $1.sign.utf8.count }) else { continue }
            leaveOut(best.range, .pageFurniture)
        }
    }

    /// Finds what is printed on many pages. Works from the outside in: when the outermost line of a page turns out to be furniture,
    /// the next one is looked at, so two or three lines of it, or a stamp written downwards letter by letter, are found as well.
    mutating func markFurniture() {
        let count = pages.count
        guard count > 0 else { return }
        markSideStamps()
        var open = pages.indices.map { kept($0) }
        var numbers = Numbering(count: count)
        var parsed = [Parsed?](repeating: nil, count: lines.count)
        var fed: Set<Int> = []
        var registered: Set<Int> = []
        var groups: [String: Group] = [:]
        var topBlocked = Array(repeating: false, count: count), bottomBlocked = topBlocked
        var numberFound = topBlocked
        var numberedTop: Set<Int> = [], numberedBottom: Set<Int> = []
        var wholeTop: Set<Int> = [], wholeBottom: Set<Int> = []
        var removedKeys: [Int: Set<String>] = [:]
        var pieces = Array(repeating: 0, count: count)
        let source = lines

        func parse(_ i: Int) -> Parsed {
            if let p = parsed[i] { return p }
            let text = source[i].text
            var key = BookStructure.fold(text)
            if key.isEmpty { key = text }
            let p = Parsed(whole: ImportPageNumbers.whole(text[...]), edges: ImportPageNumbers.edges(text).map { ($0.mark, BookStructure.fold($0.rest), $0.leading) }, key: key,
                           flat: key.replacingOccurrences(of: " ", with: ""))
            parsed[i] = p
            return p
        }
        func squeezed(_ key: String) -> String { key.replacingOccurrences(of: " ", with: "") }
        var outlineTitles: [Int: Set<String>] = [:]
        for item in outline.prefix(5000) { outlineTitles[item.page, default: []].insert(BookStructure.squeeze(item.title)) }

        /// The text of a line without its page number, and whether it had one.
        func reading(_ i: Int, _ p: Int) -> (key: String, numbered: Bool, leading: Bool) {
            let info = parse(i)
            for e in info.edges where numbers.accepts(e.mark, p) && !e.key.isEmpty { return (e.key, true, e.leading) }
            return (info.key, false, false)
        }

        var realHeadings: Set<Int> = []
        for round in 0..<24 {
            for p in 0..<count {
                let list = open[p]
                for i in list.prefix(3) + list.suffix(3) where fed.insert(i).inserted {
                    let info = parse(i)
                    if let m = info.whole { numbers.add(m, p) }
                    for e in info.edges where !ImportPageNumbers.isCounted(e.key) || e.mark.named { numbers.add(e.mark, p) }
                }
            }
            struct Edge { var line: Int; var page: Int; var top: Bool; var key: String; var numbered: Bool }
            var edges: [Edge] = []
            for p in 0..<count {
                let list = open[p]
                guard let first = list.first, let last = list.last else { continue }
                for (i, top) in first == last ? [(first, true)] : [(first, true), (last, false)] {
                    if top ? topBlocked[p] : bottomBlocked[p] { continue }
                    if let m = parse(i).whole, numbers.accepts(m, p) {
                        if top { wholeTop.insert(p) } else { wholeBottom.insert(p) }
                        edges.append(Edge(line: i, page: p, top: top, key: "", numbered: true))
                        continue
                    }
                    let r = reading(i, p)
                    edges.append(Edge(line: i, page: p, top: top, key: r.key, numbered: r.numbered))
                    guard registered.insert(i).inserted else { continue }
                    groups[r.key, default: Group()].pages.insert(p)
                    if r.numbered {
                        groups[r.key]!.numbered.insert(p)
                        if r.leading { groups[r.key]!.leading += 1 } else { groups[r.key]!.trailing += 1 }
                        if top { numberedTop.insert(p) } else { numberedBottom.insert(p) }
                    }
                    let zone = top ? list.prefix(4) : list.suffix(4)
                    if numberFound[p] || zone.contains(where: { k in k != i && parse(k).whole.map { numbers.accepts($0, p) } == true }) { groups[r.key]!.beside.insert(p) }
                    let inner = top ? list.dropFirst().first : list.dropLast().last
                    if let k = inner, top ? ImportText.startsLowercase(source[k].text) : !ImportText.endsSentence(source[k].text) { groups[r.key]!.runsOn += 1 }
                    groups[r.key]!.add(size: source[i].size)
                }
            }

            /// The real heading that a running head repeats: larger, or named by the outline, or the first of its kind.
            func isHeading(_ e: Edge, _ g: Group) -> Bool {
                let size = source[e.line].size
                if size > 0, g.pages.count > 1 {
                    if size >= g.usualSize * 1.12 { return true }
                    if bodySize > 0, size < bodySize * 0.97 { return false }
                }
                guard !e.numbered, e.top else { return false }
                let flat = squeezed(e.key)
                let others = open[e.page].dropFirst().prefix(6).contains { parse($0).flat.hasSuffix(flat) }
                if others { return false }
                if outlineTitles[e.page]?.contains(flat) == true { return true }
                // "Bibliography" over the first page of the bibliography, and then on every page of it.
                if g.pages.count > 1, BookStructure.section(of: e.key) != nil { return !(1...8).contains { g.pages.contains(e.page - $0) } }
                let span = (g.pages.max() ?? 0) - (g.pages.min() ?? 0) + 1
                let sectionHead = g.numbered.count + g.beside.count > g.pages.count / 2 || span * 10 < count * 7
                guard sectionHead, !g.beside.contains(e.page), !(1...8).contains(where: { g.pages.contains(e.page - $0) }) else { return false }
                // Nothing with this text on the pages before, and the page before ends a sentence.
                var q = e.page - 1
                while q >= 0, open[q].isEmpty { q -= 1 }
                guard q >= 0 else { return true }
                if let l = open[q].last(where: { ImportText.letters(source[$0].text) > 3 }), !ImportText.endsSentence(source[l].text) { return false }
                for k in max(0, e.page - 3)..<e.page { if pages[k].contains(where: { source[$0].length <= 160 && parse($0).flat.contains(flat) }) { return false } }
                return true
            }

            func isFurniture(_ e: Edge) -> Bool {
                let line = source[e.line], p = e.page
                if e.key.isEmpty {
                    if line.size > 0, pageSizes[p] > 0, line.size > max(pageSizes[p], bodySize) * 1.3 { return false }
                    // Chapter 1 begins on page 1: of two equal numbers the one at the unusual edge is the chapter.
                    if e.top, let last = open[p].last, last != e.line, let m = parse(last).whole, m == parse(e.line).whole,
                       Self.near(wholeBottom, p, 30) >= Self.near(wholeTop, p, 30) { return false }
                    return true
                }
                guard let g = groups[e.key] else { return false }
                // A dot or a bar next to a running head.
                if line.length <= 2, pieces[p] != 0, !line.text.unicodeScalars.contains(where: { $0.properties.isAlphabetic || $0.properties.numericType != nil }) { return true }
                if isHeading(e, g) { return false }
                let around = Self.near(g.pages, p, 6)
                let isSentence = line.text.unicodeScalars.last.map { [0x2E, 0x2C, 0x3B, 0x3A, 0x21, 0x3F].contains($0.value) } ?? false
                if e.numbered {
                    let words = e.key.split(separator: " ")
                    // "1912 was a year without rain." at the top of page 1912 of a chronicle is a sentence.
                    if isSentence, words.count >= 6, line.text.split(separator: " ").contains(where: { $0.count > 3 && $0.first!.isLowercase }), !ImportPageNumbers.hasSiteSign(line.text) { return false }
                    if ImportPageNumbers.isCounted(e.key) || (words.count == 1 && BookStructure.section(of: e.key) == nil) {
                        // "Fable 12" on page 12: a title, unless sentences run on across it or the number changes sides.
                        guard g.runsOn * 5 >= g.pages.count || min(g.leading, g.trailing) >= 2 else { return false }
                    }
                    if around >= 1 || Self.near(e.top ? numberedTop : numberedBottom, p, 4) >= 2 { return line.length <= 160 }
                    return false
                }
                if ImportPageNumbers.isStamp(line.text) { return true }
                let site = ImportPageNumbers.hasSiteSign(line.text)
                if around >= 2 {
                    if ImportText.letters(line.text) < 3 { return around >= 5 }
                    if line.length > 200 { return around >= 4 && site }
                    if isSentence, !site { return around >= 4 && g.pages.count >= 5 && pages[p].count >= 12 }
                    if pages[p].count < 8 {
                        // Few lines on the page: a picture book may repeat a line on purpose. A second sign is needed.
                        let small = line.size > 0 && pageSizes[p] > 0 && line.size < pageSizes[p] * 0.95
                        return site || small || g.numbered.count >= 2 || (g.pages.count >= 5 && g.pages.count * 10 >= count * 6 && ImportText.words(line.text) <= 10 && !isSentence)
                    }
                    return true
                }
                // Two or three pages: the same line on every one of them, next to a page number or with an address in it.
                return count >= 2 && count <= 3 && g.pages.count == count && !isSentence && (site || g.beside.count + g.numbered.count >= count - 1)
            }

            var changed = false
            for e in edges {
                guard isFurniture(e) else {
                    // A heading ends the search on this side. Other lines may still turn out to be furniture when more pages are open.
                    if !e.key.isEmpty, let g = groups[e.key], g.pages.count >= 2, isHeading(e, g) {
                        realHeadings.insert(e.line)
                        if e.top { topBlocked[e.page] = true } else { bottomBlocked[e.page] = true }
                    }
                    if e.key.isEmpty { if e.top { topBlocked[e.page] = true } else { bottomBlocked[e.page] = true } }
                    continue
                }
                open[e.page].removeAll { $0 == e.line }
                if pieces[e.page] == 0 { pieces[e.page] = newPiece() }
                lines[e.line].reason = .pageFurniture
                lines[e.line].piece = pieces[e.page]
                if e.key.isEmpty || e.numbered { numberFound[e.page] = true }
                if !e.key.isEmpty { removedKeys[e.page, default: []].insert(e.key) }
                changed = true
            }
            if !changed || round == 23 { break }
        }

        // What the page's own order put a little deeper: a number behind the heading, a head between two lines of text.
        let foundPages = Set(numberFound.indices.filter { numberFound[$0] })
        var headPages: [String: Set<Int>] = [:]
        for (p, keys) in removedKeys { for k in keys { headPages[k, default: []].insert(p) } }
        for p in 0..<count {
            let list = open[p]
            for i in Array(list.prefix(6)) + (list.count > 6 ? Array(list.suffix(min(6, list.count - 6))) : []) where !realHeadings.contains(i) {
                let info = parse(i)
                var hit = false
                let small = lines[i].size == 0 || pageSizes[p] == 0 || lines[i].size <= max(pageSizes[p], bodySize) * 1.05
                if let m = info.whole, !numberFound[p], small, m.style != "r" || m.value > 1, numbers.accepts(m, p), Self.near(foundPages, p, 4) >= 2 {
                    hit = true
                    numberFound[p] = true
                } else if let pagesWithIt = headPages[info.key], pagesWithIt.count >= 4, removedKeys[p]?.contains(info.key) != true, small,
                          Self.near(pagesWithIt, p, 6) >= 2, ImportText.letters(info.key) >= 3, let g = groups[info.key],
                          lines[i].size == 0 || g.usualSize == 0 || abs(lines[i].size - g.usualSize) < 0.6 {
                    hit = true
                    removedKeys[p, default: []].insert(info.key)
                }
                if hit {
                    if pieces[p] == 0 { pieces[p] = newPiece() }
                    lines[i].reason = .pageFurniture
                    lines[i].piece = pieces[p]
                }
            }
        }

        // A head that changes with every section shows up once or twice. It is one when it stands where the pages around it have
        // theirs and repeats a title of the outline or a heading.
        let topHeads = Set(removedKeys.keys)
        for p in 0..<count where Self.near(topHeads, p, 4) >= 3 && removedKeys[p] == nil {
            guard let i = kept(p).first, lines[i].length <= 120, numberFound[p] else { continue }
            let flat = squeezed(parse(i).key)
            guard flat.count >= 3 else { continue }
            let titled = outline.contains { $0.page <= p && $0.page >= p - 40 && flat.hasSuffix(BookStructure.squeeze($0.title)) && $0.title.count >= 3 }
            let elsewhere = (max(0, p - 40)...p).contains { q in
                pages[q].contains { k in k != i && lines[k].reason == nil && lines[k].length <= 160 && lines[k].length >= flat.count && parse(k).flat == flat }
            }
            if titled && elsewhere { leaveOut([i], .pageFurniture, piece: pieces[p] == 0 ? nil : pieces[p]) }
        }
        for (key, where_) in headPages { runningHeads[key] = where_.count }
        measure()
    }

    // MARK: Empty pages

    mutating func markBlankPages() {
        for p in pages.indices {
            let list = kept(p)
            guard !list.isEmpty, list.count <= 4 else { continue }
            if BookStructure.isBlankNotice(list.map { lines[$0].text }.joined(separator: " ")) { leaveOut(list, .blankPages) }
        }
    }

    // MARK: Project Gutenberg

    mutating func markLicence() {
        var start: Int?, end: Int?
        for (i, l) in lines.enumerated() where l.text.utf8.first == 0x2A {
            switch BookStructure.gutenbergMarker(l.text) {
            case .start?: if start == nil { start = i }
            case .end?: end = i
            case nil: break
            }
        }
        guard var s = start, var e = end, e > s else { return }
        // The marker may go on in the next lines.
        for k in s..<min(s + 4, e) where lines[k].text.hasSuffix("***") { s = k; break }
        for k in stride(from: e - 1, through: max(s + 1, e - 3), by: -1) where BookStructure.isGutenbergFarewell(lines[k].text) { e = k }
        guard (s + 1..<e).contains(where: { lines[$0].reason == nil }) else { return }
        leaveOut(0..<(s + 1), .licence)
        leaveOut(e..<lines.count, .licence)
    }
}
