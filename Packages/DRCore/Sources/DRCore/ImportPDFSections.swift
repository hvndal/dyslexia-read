import Foundation

/// Headings of a PDF, and the pages in front of and behind its text.
extension ImportPDFBook {
    // MARK: Neighbours

    /// The kept line in front of `i` on the same page.
    func before(_ i: Int) -> Int? {
        var k = i - 1
        while k >= pages[lines[i].page].lowerBound { if lines[k].reason == nil { return k }; k -= 1 }
        return nil
    }

    /// The kept line after `i` on the same page.
    func after(_ i: Int) -> Int? {
        var k = i + 1
        while k < pages[lines[i].page].upperBound { if lines[k].reason == nil { return k }; k += 1 }
        return nil
    }

    /// The text before this line has come to an end, so a heading may stand here.
    func standsFree(_ i: Int) -> Bool {
        guard let a = before(i) else { return true }
        if lines[i].gap || lines[a].heading > 0 || ImportText.endsSentence(lines[a].text) { return true }
        if Double(lines[a].length) < fullLine(a) * 0.6 { return true }
        return lines[a].size > 0 && lines[i].size > 0 && abs(lines[a].size - lines[i].size) > lines[i].size * 0.06
    }

    private mutating func newHeading() -> Int { lastHeading += 1; return lastHeading }

    // MARK: Headings

    /// Titles of the outline, lines in clearly larger type, and lines such as "Chapter 4" or "References".
    mutating func markHeadings() {
        markOutlineHeadings()
        if bodySize > 0 { markLargeHeadings() }
        markNamedHeadings()
    }

    /// What may stand in front of a title in one place and not in the other: "1", "iv", "chapter4".
    private static func isLabel(_ s: Substring) -> Bool {
        guard !s.isEmpty, s.utf8.count <= 16 else { return false }
        if s.allSatisfy({ $0.isNumber }) || BookStructure.roman(s) != nil || s.count == 1 { return true }
        for k in 3..<max(4, s.count) {
            let word = s.prefix(k), rest = s.dropFirst(k)
            if !rest.isEmpty, BookStructure.isCounted(String(word)), rest.allSatisfy({ $0.isNumber }) || BookStructure.roman(rest) != nil { return true }
        }
        return false
    }

    private mutating func markOutlineHeadings() {
        var squeezed: [Int: String] = [:]
        func flat(_ i: Int) -> String {
            if let s = squeezed[i] { return s }
            let s = BookStructure.squeeze(lines[i].text)
            squeezed[i] = s
            return s
        }
        func search(_ title: String, _ page: Int) -> [Int]? {
            for p in [page, page + 1, page - 1] where pages.indices.contains(p) {
                let list = kept(p)
                for s in list.indices {
                    guard lines[list[s]].heading == 0, lines[list[s]].length <= 400 else { continue }
                    var joined = ""
                    for e in s..<min(s + 5, list.count) {
                        let f = flat(list[e])
                        joined += f
                        let a = joined.utf8.count, b = title.utf8.count
                        if a > b + 16 || (a < b && !title.hasPrefix(joined) && !title.hasSuffix(joined)) { break }
                        let hit = joined == title || (a > b && joined.hasSuffix(title) && Self.isLabel(joined.prefix(joined.count - title.count)))
                            || (a < b && a >= 4 && title.hasSuffix(joined) && Self.isLabel(title.prefix(title.count - joined.count)))
                        if hit, standsFree(list[s]) { return Array(list[s...e]) }
                    }
                }
            }
            return nil
        }
        for item in outline.prefix(6000) {
            let title = BookStructure.squeeze(item.title)
            guard ImportText.letters(item.title) >= 2, title.utf8.count <= 300, let found = search(title, item.page) else { continue }
            let number = newHeading()
            for i in found {
                lines[i].heading = number
                lines[i].outlineLevel = max(0, item.level)
            }
        }
    }

    /// "Chapter 4" or "IV" alone on its line; the title follows in the next one.
    func isBareLabel(_ s: String) -> Bool {
        let words = BookStructure.fold(s).split(separator: " ")
        if words.count == 1 { return words[0].allSatisfy { $0.isNumber } || BookStructure.roman(words[0]) != nil }
        return words.count == 2 && BookStructure.isChapterHeading(s)
    }

    private mutating func markLargeHeadings() {
        for p in pages.indices {
            let list = kept(p)
            guard !list.isEmpty else { continue }
            // A page that is set in large type as a whole has its own measure.
            let ownWords = list.reduce(0) { $0 + (abs(lines[$1].size - pageSizes[p]) < 0.01 ? ImportText.words(lines[$1].text) : 0) }
            let usual = pageSizes[p] > bodySize && ownWords >= 40 ? pageSizes[p] : bodySize
            var k = 0
            while k < list.count {
                let size = lines[list[k]].size
                guard size >= usual * 1.12 else { k += 1; continue }
                var e = k + 1
                while e < list.count, abs(lines[list[e]].size - size) <= size * 0.06 { e += 1 }
                let run = Array(list[k..<e])
                defer { k = e }
                let text = run.map { lines[$0].text }.joined(separator: " ")
                let visible = text.unicodeScalars.reduce(0) { $0 + ($1.properties.isWhitespace ? 0 : 1) }
                let letters = ImportText.letters(text)
                let isNumber = letters < 2 && run.count == 1 && isBareLabel(text) && size >= usual * 1.25
                guard run.count <= 5, text.unicodeScalars.count <= 260, isNumber || (letters >= 2 && letters * 2 >= visible) else { continue }
                if isDropCap(run, next: e < list.count ? list[e] : nil) { continue }
                var number = 0
                for (n, i) in run.enumerated() where lines[i].heading == 0 {
                    let startsNew = n == 0 || number == 0 || isBareLabel(lines[run[n - 1]].text) || lines[run[n - 1]].heading != number
                        || BookStructure.isChapterHeading(lines[i].text)
                    if startsNew { number = newHeading() }
                    lines[i].heading = number
                }
            }
        }
    }

    /// The large first letter of a chapter: "A" in front of "lice was beginning to get very tired".
    func isDropCap(_ run: [Int], next: Int?) -> Bool {
        guard run.count == 1, let next, lines[run[0]].text.count <= 2, let c = lines[run[0]].text.last, c.isUppercase, lines[run[0]].size > lines[next].size * 1.5,
              let first = lines[next].text.first, first.isLetter else { return false }
        return lines[next].length >= 12
    }

    private mutating func markNamedHeadings() {
        for i in lines.indices where lines[i].reason == nil && lines[i].heading == 0 && lines[i].length <= 90 {
            let line = lines[i]
            if bodySize > 0, line.size > 0, line.size < bodySize * 0.97 { continue }
            if let end = line.text.last, end == "," || end == "-" || end == ";" { continue }
            let chapter = BookStructure.isChapterHeading(line.text)
            guard chapter || BookStructure.section(of: line.text) != nil, Double(line.length) < fullLine(i) * 0.8, standsFree(i) else { continue }
            if let n = after(i), ImportText.startsLowercase(lines[n].text) { continue }
            lines[i].heading = newHeading()
            // Without letter sizes the title under "Chapter 4" can only be told by its length.
            guard chapter, isBareLabel(line.text), let t = after(i), lines[t].heading == 0, lines[t].size == 0 || lines[t].size >= bodySize * 0.97 else { continue }
            let title = lines[t]
            guard Double(title.length) < fullLine(t) * 0.75, title.text.first?.isUppercase == true || title.text.first?.isPunctuation == true,
                  !title.text.hasSuffix(","), !title.text.hasSuffix(".") || title.text == title.text.uppercased(),
                  let u = after(t), ImportText.startsLikeSentence(lines[u].text), Double(lines[u].length) > Double(title.length) else { continue }
            lines[t].heading = newHeading()
        }
    }

    /// Chapters get two marks, everything below them three, so the list of chapters stays short.
    mutating func setLevels() {
        struct Group { var first: Int; var last: Int; var size: Double; var outline: Int }
        var groups: [Group] = []
        for i in lines.indices where lines[i].heading > 0 && lines[i].reason == nil {
            if let g = groups.last, lines[g.last].heading == lines[i].heading { groups[groups.count - 1].last = i; continue }
            groups.append(Group(first: i, last: i, size: lines[i].size, outline: lines[i].outlineLevel))
        }
        var perLevel: [Int: Int] = [:]
        for g in groups where g.outline >= 0 { perLevel[g.outline, default: 0] += 1 }
        let topOutline = perLevel.filter { $0.value >= 2 }.keys.min()
        // The largest size that comes back. A title that stands there once is a top heading as well.
        var perSize: [Int: Int] = [:]
        for g in groups where g.size > 0 && (topOutline == nil || g.outline == topOutline) { perSize[Int((g.size * 2).rounded()), default: 0] += 1 }
        let top = (perSize.filter { $0.value >= 2 }.keys.max() ?? perSize.keys.max()).map { Double($0) / 2 }
        var levels = groups.map { g -> Int in
            if let topOutline, g.outline >= 0 { return g.outline <= topOutline ? 2 : 3 }
            if BookStructure.isChapterHeading(lines[g.first].text) { return 2 }
            guard let top, g.size > 0 else { return topOutline == nil ? 2 : 3 }
            return g.size >= top * 0.97 ? 2 : 3
        }
        // "Chapter 4" and the title under it are one heading, whichever of the two is larger.
        for k in groups.indices.dropLast() where groups[k].first == groups[k].last && isBareLabel(lines[groups[k].first].text) && !(groups[k].last + 1..<groups[k + 1].first).contains(where: { lines[$0].reason == nil }) {
            let level = min(levels[k], levels[k + 1])
            levels[k] = level
            levels[k + 1] = level
        }
        for (g, level) in zip(groups, levels) { for i in g.first...g.last where lines[i].heading > 0 { lines[i].level = level } }
    }

    // MARK: Where the text begins and ends

    private func section(_ i: Int) -> BookStructure.Section? { BookStructure.section(of: lines[i].text) }

    /// "Appendix B", "Anhang: Tabellen", and "A Proofs" in a paper.
    func isAppendix(_ i: Int) -> Bool {
        if section(i) == .appendix { return true }
        guard let first = lines[i].text.split(separator: " ").first else { return false }
        return first.count >= 4 && BookStructure.section(of: String(first)) == .appendix
    }

    /// Prose words from `i` to the next heading, at most `limit`.
    private func proseAfter(_ i: Int, limit: Int = 200) -> Int {
        var n = 0, k = i + 1
        while k < lines.count, n < limit {
            if lines[k].reason == nil {
                if lines[k].heading > 0, lines[k].heading != lines[i].heading, n > 0 { return n }
                if isProse(k) { n += ImportText.words(lines[k].text) }
            }
            k += 1
        }
        return n
    }

    /// Is there another chapter behind line `i`? Then a list of references in front of it belongs to the text. An appendix does not count.
    private func chaptersFollow(_ i: Int) -> Bool {
        var k = i, letters = 0
        while k < lines.count {
            defer { k += 1 }
            guard lines[k].reason == nil, lines[k].heading > 0, k == 0 || lines[k - 1].heading != lines[k].heading else { continue }
            if isAppendix(k) { return false }
            // "A Details", "B More tables": the appendix of a paper.
            let words = lines[k].text.split(separator: " ", maxSplits: 1)
            if words.count == 2, let c = words[0].unicodeScalars.first, c.value == 0x41 + UInt32(letters), words[0].count <= 2, words[1].first?.isUppercase == true { letters += 1; continue }
            if letters > 0 { continue }
            switch section(k) {
            case .references?, .index?, .notes?, .aboutAuthor?, .alsoBy?, .acknowledgements?, .copyright?, .contents?, .contentsOrIndex?, .appendix?: continue
            case .text?, nil: if proseAfter(k, limit: 160) >= 150 { return true }
            }
        }
        return false
    }

    private func pageText(_ p: Int) -> String { kept(p).map { lines[$0].text }.joined(separator: "\n") }

    /// The page the text begins on. Title and copyright pages are only looked for in front of it.
    private func textStart() -> Int {
        let last = min(pages.count, 90)
        func isText(_ p: Int) -> Bool {
            guard p < pages.count, proseWords(p) >= 60 else { return false }
            return !(BookStructure.copyrightSigns(pageText(p)).isCopyrightPage && ImportText.words(pageText(p)) < 450)
        }
        var named: Int?
        for i in lines.indices where lines[i].outlineLevel >= 0 && lines[i].reason == nil && lines[i].page < last {
            switch section(i) {
            case nil, .text?, .appendix?: break
            default: continue
            }
            let p = lines[i].page
            if isText(p) || isText(p + 1) { named = p; break }
        }
        if let named { return named }
        var first: Int?
        for p in 0..<last where isText(p) {
            if kept(p).contains(where: { lines[$0].heading > 0 && (section($0) == nil || section($0) == .text) }) { return first.map { p - $0 <= 1 ? $0 : p } ?? p }
            if first == nil { first = p }
        }
        return first ?? 0
    }

    // MARK: In front

    mutating func markFrontMatter() {
        markContents()
        let start = textStart()
        for p in 0..<min(start + 1, pages.count) { markCopyright(p, wholePage: p < start) }
        for p in max(start + 1, pages.count - 3)..<max(start + 1, pages.count) { markCopyright(p, wholePage: p > start && proseWords(p) < 160) }
        for p in 0..<start {
            let list = kept(p)
            guard let first = list.first, section(first) == .alsoBy, list.reduce(0, { $0 + ImportText.words(lines[$1].text) }) <= 450 else { continue }
            leaveOut(list, .publisherPages)
        }
        markTitlePages(before: start)
    }

    /// Sentences, not a list of names or addresses: most words begin with a small letter.
    private static func isRunningText(_ s: String) -> Bool {
        let words = s.split(separator: " ")
        return words.reduce(0) { $0 + ($1.unicodeScalars.first?.properties.isLowercase == true ? 1 : 0) } * 100 >= words.count * 55
    }

    private mutating func markCopyright(_ p: Int, wholePage: Bool) {
        let list = kept(p)
        guard !list.isEmpty else { return }
        let text = pageText(p)
        guard BookStructure.copyrightSigns(text).isCopyrightPage else {
            // The line at the foot of the first page of an article.
            if p == 0, pages.count > 1 {
                for i in list.suffix(3) where lines[i].length <= 160 && lines[i].text.contains("\u{00A9}") && BookStructure.copyrightSigns(lines[i].text).strong > 0 { leaveOut([i], .copyrightPage) }
            }
            return
        }
        let blocks = paragraphs(of: list)
        var other = 0
        for b in blocks {
            let t = b.map { lines[$0].text }.joined(separator: " "), n = ImportText.words(t)
            let s = BookStructure.copyrightSigns(t)
            if n >= 25, s.strong + s.weak == 0, Self.isRunningText(t) { other += n }
        }
        let hasChapter = list.contains { lines[$0].heading > 0 && (BookStructure.isChapterHeading(lines[$0].text) || section($0) == .text) }
        if wholePage, !hasChapter, other <= 130, ImportText.words(text) <= 700 { leaveOut(list, .copyrightPage); return }
        for b in blocks where b.count <= 16 {
            let t = b.map { lines[$0].text }.joined(separator: " ")
            guard ImportText.words(t) <= 160 else { continue }
            let s = BookStructure.copyrightSigns(t)
            if s.strong >= 2 || (s.strong == 1 && s.weak >= 1 && t.contains("\u{00A9}")) { leaveOut(b, .copyrightPage) }
        }
    }

    private mutating func markTitlePages(before start: Int) {
        guard start > 0, pages.count >= 6 else { return }
        // Slides, worksheets and picture books keep their first page: it is one like the others.
        let filled = pages.indices.filter { !pages[$0].isEmpty }
        guard filled.reduce(0, { $0 + (proseWords($1) >= 80 ? 1 : 0) }) * 10 >= filled.count * 4 else { return }

        func texts(_ p: Int) -> [String] { kept(p).map { lines[$0].text } }
        var known = Set(runningHeads.filter { $0.value >= 3 }.keys.map { $0.replacingOccurrences(of: " ", with: "") })
        // What may be the title on this page: lines that make up a good part of it, or the largest ones.
        func runs(_ p: Int) -> Set<String> {
            let list = kept(p), flat = list.map { BookStructure.squeeze(lines[$0].text) }
            let all = flat.reduce(0) { $0 + $1.utf8.count }, largest = list.map { lines[$0].size }.max() ?? 0
            var out: Set<String> = []
            for s in flat.indices {
                var j = ""
                for e in s..<min(s + 4, flat.count) {
                    j += flat[e]
                    let large = bodySize > 0 && largest >= bodySize * 1.25 && list[s...e].allSatisfy { lines[$0].size >= largest * 0.94 }
                    if j.utf8.count >= 6, j.utf8.count * 4 >= all || large { out.insert(j) }
                }
            }
            return out
        }
        let front = (0..<start).filter { !kept($0).isEmpty }
        let own = Dictionary(uniqueKeysWithValues: front.map { ($0, runs($0)) })
        var changed = true
        while changed {
            changed = false
            for p in front {
                let list = kept(p)
                guard !list.isEmpty, list.count <= 34, proseWords(p) < 45 else { continue }
                let t = texts(p), words = t.reduce(0) { $0 + ImportText.words($1) }
                guard words <= 140, !list.contains(where: { BookStructure.isChapterHeading(lines[$0].text) || section($0) == .text }) else { continue }
                let elsewhere = !own[p]!.isDisjoint(with: known) || front.contains { $0 != p && !own[$0]!.isDisjoint(with: own[p]!) }
                let named = BookStructure.titlePageSigns(t)
                guard elsewhere || named > 0, elsewhere || named >= 2 || !BookStructure.isDedication(t) else { continue }
                var signs = (elsewhere ? 1 : 0) + named
                if bodySize > 0, list.contains(where: { lines[$0].size >= bodySize * 1.3 }) { signs += 1 }
                // Next to another page that is no part of the text.
                let around = [stride(from: p - 1, through: 0, by: -1).first { !pages[$0].isEmpty }, ((p + 1)..<pages.count).first { !pages[$0].isEmpty }]
                if around.contains(where: { q in q.map { q in kept(q).isEmpty && pages[q].contains { lines[$0].reason != .pageFurniture } } ?? false }) { signs += 1 }
                // A page with more on it than a title needs a sign in its words.
                guard signs >= 2, words <= 25 || named >= 2 || (elsewhere && named >= 1 && words <= 80) else { continue }
                leaveOut(list, .titlePage)
                known.formUnion(own[p]!.filter { $0.utf8.count >= 10 })
                changed = true
            }
        }
    }

    // MARK: Contents

    private mutating func markContents() {
        var titles: [String: Int] = [:]          // the last place of every heading
        for i in lines.indices where lines[i].heading > 0 && lines[i].reason == nil {
            let t = BookStructure.squeeze(lines[i].text)
            if t.utf8.count >= 3 { titles[t] = i }
        }
        let prose = pages.indices.map { proseWords($0) >= 80 }
        var before = 0, seenChapter = false
        for p in pages.indices {
            let behind = p + 1 < pages.count ? prose[(p + 1)...].prefix(12).filter { $0 }.count : 0
            let atEnd = p * 10 >= pages.count * 8 && behind <= 1
            if atEnd || (before <= 14 && !seenChapter) {
                var tries = 0
                while tries < 8, let (first, last) = contents(on: p, titles) {
                    leaveOut((first...last).filter { lines[$0].reason == nil }, .contents)
                    tries += 1
                }
            }
            if prose[p] {
                before += 1
                if kept(p).contains(where: { lines[$0].heading > 0 && BookStructure.isChapterHeading(lines[$0].text) }) { seenChapter = true }
            }
        }
    }

    /// An entry of a list of contents: a title with its page, or in a list without pages the title of a later heading.
    private func entryValue(_ i: Int, _ titles: [String: Int]) -> (value: Int?, leader: Bool, title: Bool)? {
        let t = lines[i].text
        guard lines[i].length <= 400 else { return nil }
        if BookStructure.isLeader(t) { return (nil, true, false) }
        // Some extractors put the numbers of the pages in a column of their own.
        if t.hasSuffix(" . . .") || t.hasSuffix(".....") || t.hasSuffix("\u{2026}\u{2026}") { return (nil, true, true) }
        if let e = BookStructure.entryEnd(t) {
            if e.leader { return (e.value, true, e.hasText) }
            if !e.hasText { return (e.value, false, false) }
            if e.value <= max(pages.count + 60, 400), !ImportText.startsLowercase(t) || Double(lines[i].length) < fullLine(i) * 0.7 { return (e.value, false, true) }
        }
        if let later = titles[BookStructure.squeeze(t)], later > i { return (nil, false, true) }
        return nil
    }

    private func contents(on p: Int, _ titles: [String: Int]) -> (Int, Int)? {
        let list = kept(p)
        func rising(_ v: [Int]) -> Bool { v.count >= 3 && zip(v, v.dropFirst()).filter { $0 <= $1 }.count * 10 >= (v.count - 1) * 7 }
        func following(_ i: Int, _ n: Int) -> [Int] {
            var out: [Int] = [], k = i + 1
            while k < lines.count, out.count < n, lines[k].page <= p + 1 { if lines[k].reason == nil { out.append(k) }; k += 1 }
            return out
        }
        var first: Int?
        for i in list where lines[i].length <= 70 {
            guard let s = section(i), s == .contents || s == .contentsOrIndex else { continue }
            if s == .contentsOrIndex {
                // "river, 10, 16": the words at the end of a book, not its chapters.
                let next = keptLines((i + 1)..<min(lines.count, i + 40)).prefix(12)
                if next.filter({ BookStructure.isIndexLine(lines[$0].text) && Self.hasNumberBehindComma(lines[$0].text) }).count * 2 >= max(next.count, 6) { continue }
            }
            let next = following(i, 16).compactMap { entryValue($0, titles) }
            let matches = next.filter { $0.title && $0.value == nil }.count
            if next.count >= 3, rising(next.compactMap(\.value).filter { $0 < 5000 }) || matches >= 3 || next.filter(\.leader).count >= 3 { first = i; break }
        }
        if first == nil {
            // Without a heading only a clear picture counts: dots that lead to numbers that rise.
            let dotted = list.filter { BookStructure.entryEnd(lines[$0].text)?.leader == true }
            if dotted.count >= 6, dotted.count * 3 >= list.count, rising(dotted.compactMap { BookStructure.entryEnd(lines[$0].text)?.value }) { first = dotted[0] }
        }
        guard let first else { return nil }
        let numbered = following(first, 16).compactMap { entryValue($0, titles)?.value }.count >= 3
        var last = first, misses = 0, prose = 0, i = first + 1, value = 0
        while i < lines.count {
            defer { i += 1 }
            guard lines[i].reason == nil else { continue }
            if let s = section(i), s == .contents { misses = 0; value = 0; continue }          // a list of figures follows
            if let e = entryValue(i, titles), e.leader || !isProse(i) || BookStructure.entryEnd(lines[i].text) != nil {
                let fits = e.value.map { $0 >= value - 2 && $0 <= value + 400 } ?? (e.leader || !numbered)
                if fits, numbered || e.title {
                    if let v = e.value { value = v }
                    last = i
                    misses = 0
                    prose = 0
                    continue
                }
            }
            if lines[i].length <= 8 { continue }          // "2.1", "Page"
            misses += 1
            if isProse(i) { prose += 1 }
            if misses > 7 || prose >= 3 { break }
        }
        guard last > first else { return nil }
        // The rest of the page, when it is no text: titles that lost their number.
        let rest = pages[lines[last].page].filter { $0 > last && lines[$0].reason == nil }
        if !rest.isEmpty, rest.count <= 8 || rest.reduce(0, { $0 + lines[$1].length }) <= rest.count * 8,
           !rest.contains(where: { isProse($0) || lines[$0].heading > 0 || (ImportText.endsSentence(lines[$0].text) && lines[$0].length > 8) }) { last = rest[rest.count - 1] }
        return (first, last)
    }

    // MARK: Behind the text

    private func isHeadingLike(_ i: Int) -> Bool {
        if lines[i].heading > 0 { return true }
        return Double(lines[i].length) < fullLine(i) * 0.8 && standsFree(i)
    }

    /// The next line that begins another section, or the end of the file.
    private func sectionEnd(_ i: Int, passing isPart: (Int) -> Bool) -> Int {
        var k = i + 1
        while k < lines.count {
            if lines[k].reason == nil, lines[k].heading != lines[i].heading || lines[k].heading == 0 {
                if let s = section(k), s != .text, s != .contentsOrIndex, isHeadingLike(k), Double(lines[k].length) < fullLine(k) * 0.7 { if !isPart(k) { return k } }
                else if lines[k].heading > 0, !isPart(k) { return k }
            }
            k += 1
        }
        return lines.count
    }

    /// "river, 10, 16", not "2. The River 16".
    private static func hasNumberBehindComma(_ line: String) -> Bool {
        let parts = line.split(separator: ",").dropFirst()
        return !parts.isEmpty && parts.allSatisfy { $0.drop { $0 == " " }.first?.isNumber == true }
    }

    private func keptLines(_ r: Range<Int>) -> [Int] { r.filter { lines[$0].reason == nil } }

    mutating func markBackMatter() {
        var ranges: [(Range<Int>, LeftOutReason)] = []
        var thanks: [Range<Int>] = []
        for i in lines.indices where lines[i].reason == nil && lines[i].length <= 90 {
            guard let s = section(i), isHeadingLike(i) else { continue }
            if let l = ranges.last, l.0.contains(i) { continue }
            switch s {
            case .references:
                guard let (end, count) = references(from: i), !chaptersFollow(end) else { continue }
                referenceCount = max(referenceCount, count)
                ranges.append((i..<end, .references))
            case .notes:
                guard let (end, numbers) = notes(from: i), !chaptersFollow(end) else { continue }
                endnotes.formUnion(numbers)
                ranges.append((i..<end, .footnotes))
            case .index, .contentsOrIndex:
                guard let end = index(from: i), !chaptersFollow(end) else { continue }
                ranges.append((i..<end, .index))
            case .aboutAuthor, .alsoBy, .copyright:
                let end = sectionEnd(i) { _ in false }
                let list = keptLines(i..<end), words = list.reduce(0) { $0 + ImportText.words(lines[$1].text) }
                let place = lines[i].page * 10 >= pages.count * 8 && pages.count >= 4
                guard place, words <= 700, words > 3, !chaptersFollow(end) else { continue }
                if s == .copyright, !BookStructure.copyrightSigns(list.map { lines[$0].text }.joined(separator: "\n")).isCopyrightPage { continue }
                ranges.append((i..<end, s == .copyright ? .copyrightPage : .publisherPages))
            case .acknowledgements:
                thanks.append(i..<sectionEnd(i) { _ in false })
            default: continue
            }
        }
        for (r, reason) in ranges { leaveOut(keptLines(r), reason) }
        // Thanks at the very end, with nothing but such pages around them.
        for r in thanks {
            let list = keptLines(r)
            guard !list.isEmpty, list.reduce(0, { $0 + ImportText.words(lines[$1].text) }) <= 600, lines[r.lowerBound].page * 10 >= pages.count * 8,
                  !lines[r.upperBound...].contains(where: { $0.reason == nil }),
                  ranges.contains(where: { $0.0.upperBound == r.lowerBound || $0.0.lowerBound == r.upperBound }) else { continue }
            leaveOut(list, .publisherPages)
        }
    }

    /// The end of a list of references, and the highest number when its entries are numbered. nil when it does not look like one.
    private func references(from heading: Int) -> (end: Int, count: Int)? {
        var i = heading + 1
        while i < lines.count, lines[i].reason != nil || (lines[i].heading > 0 && lines[i].heading == lines[heading].heading) { i += 1 }
        guard i < lines.count else { return nil }

        // Numbered from 1.
        if let start = keptLines(i..<min(lines.count, i + 40)).prefix(12).first(where: { BookStructure.leadingNumber(lines[$0].text)?.value == 1 }),
           let style = BookStructure.leadingNumber(lines[start].text) {
            var entries: [Int] = [start], value = 1, k = start + 1, size = 0
            while k < lines.count {
                defer { k += 1 }
                guard lines[k].reason == nil else { continue }
                if let n = BookStructure.leadingNumber(lines[k].text), n.bracket == style.bracket, n.dotted == style.dotted, n.value > value, n.value <= value + 3 {
                    value = n.value
                    entries.append(k)
                    size = 0
                    continue
                }
                size += 1
                if size > 16 || (lines[k].heading > 0 && !continuesList(k, value)) { break }
            }
            let good = entries.indices.filter { e in
                BookStructure.referenceSigns(keptLines(entries[e]..<(e + 1 < entries.count ? entries[e + 1] : min(lines.count, entries[e] + 5))).map { lines[$0].text }.joined(separator: " ")) >= 2
            }.count
            guard entries.count >= 3, good * 10 >= entries.count * 6 else { return nil }
            return (entryClose(entries[entries.count - 1]), value)
        }

        // By name: every few lines have to look like an entry.
        var lastGood = i, checked = 0, bad = 0, good = 0
        var window: [Int] = []
        var k = i
        func closeWindow() -> Bool {
            guard !window.isEmpty else { return true }
            checked += 1
            let text = window.map { lines[$0].text }.joined(separator: " "), signs = BookStructure.referenceSigns(text)
            if signs >= 3 || (signs >= 2 && (ImportText.words(text) <= 30 || BookStructure.hasEntryYear(text))) { good += 1; bad = 0; lastGood = window.last! } else { bad += 1 }
            window = []
            return bad < 2
        }
        while k < lines.count {
            defer { k += 1 }
            guard lines[k].reason == nil else { continue }
            if lines[k].heading > 0 || (isHeadingLike(k) && section(k) != nil) {
                if !closeWindow() { break }
                let next = keptLines((k + 1)..<min(lines.count, k + 14)).filter { lines[$0].heading == 0 }.prefix(6).map { lines[$0].text }.joined(separator: " ")
                if (section(k) != nil && section(k) != .references) || isAppendix(k) || BookStructure.referenceSigns(next) < 3 { break }
                continue
            }
            window.append(k)
            if window.count >= 6, !closeWindow() { break }
        }
        if k >= lines.count { _ = closeWindow() }
        guard good >= 1, good * 10 >= (checked - bad) * 7, lastGood > i else { return nil }
        // Good up to the end of the entry the last good line is in.
        return (entryClose(lastGood, within: 4), 0)
    }

    /// A running head or a page in between does not end a numbered list.
    private func continuesList(_ k: Int, _ value: Int) -> Bool {
        keptLines((k + 1)..<min(lines.count, k + 8)).contains { l in BookStructure.leadingNumber(lines[l].text).map { $0.value > value && $0.value <= value + 2 } ?? false }
    }

    /// Where the last entry of a list ends: the first line that closes a sentence and is not full, or something else begins.
    private func entryClose(_ start: Int, within limit: Int = 9) -> Int {
        var end = start + 1, n = 0, k = start
        while k < lines.count {
            defer { k += 1 }
            guard lines[k].reason == nil else { continue }
            if k > start, lines[k].heading > 0 || lines[k].gap || (section(k) != nil && isHeadingLike(k)) || (lines[k].size > 0 && lines[start].size > 0 && abs(lines[k].size - lines[start].size) > lines[start].size * 0.06) { return end }
            n += 1
            end = k + 1
            let t = lines[k].text
            let closed = ImportText.endsSentence(t) || t.lowercased().contains("http") || (t.last?.isNumber ?? false)
            if closed, Double(lines[k].length) < fullLine(k) * 0.9 || n >= limit { return end }
            if n >= limit { return start + 1 > end ? end : (closed ? end : max(start + 1, end)) }
        }
        return lines.count
    }

    /// Notes that stand together behind the text: numbers that count up, and begin again under every chapter.
    private func notes(from heading: Int) -> (end: Int, numbers: Set<Int>)? {
        var value = 0, found = 0, last = heading, quiet = 0, k = heading + 1
        var before = 0                  // where the count stood when it began again at 1: that 1 may have been a figure in a note
        var numbers: Set<Int> = []
        // "12. See" or "12 See": the kind most of the lines have. The name of a chapter in between may begin with a number too.
        let starts = keptLines((heading + 1)..<min(lines.count, heading + 400)).compactMap { BookStructure.leadingNumber(lines[$0].text) }
        let dotted = starts.filter(\.dotted).count * 2 >= starts.count
        while k < lines.count {
            defer { k += 1 }
            guard lines[k].reason == nil else { continue }
            if let n = BookStructure.leadingNumber(lines[k].text), n.rest.unicodeScalars.first?.properties.isLowercase != true || n.bracket {
                let goesOn = (n.value > value && n.value <= value + 3) || (n.value > before && n.value <= before + 3 && before > 0)
                if n.dotted == dotted, goesOn || n.value == 1 {
                    if n.value == 1, value > 1 { before = value } else if goesOn, n.value > value + 3 { before = 0 }
                    value = n.value
                    found += 1
                    numbers.insert(value)
                    last = k
                    quiet = 0
                    continue
                }
            }
            if let s = section(k), s != .notes, s != .text, isHeadingLike(k), !startsNotes(k) { break }
            if lines[k].heading > 0, lines[k].heading != lines[heading].heading, !startsNotes(k), !continuesList(k, value) { break }
            quiet += 1
            // Notes may be long, but a note of three pages is none.
            if quiet > 130 { break }
        }
        guard found >= 4 else { return nil }
        return (k >= lines.count ? lines.count : max(entryClose(last), min(k, lines.count)), numbers)
    }

    /// The name of a chapter between the notes: the next notes begin at 1.
    private func startsNotes(_ k: Int) -> Bool {
        keptLines((k + 1)..<min(lines.count, k + 8)).contains { BookStructure.leadingNumber(lines[$0].text)?.value == 1 }
    }

    private func index(from heading: Int) -> Int? {
        let end = sectionEnd(heading) { k in lines[k].length <= 3 || ImportText.words(lines[k].text) <= 3 && section(k) == nil }
        let list = keptLines(heading + 1..<end)
        guard list.count >= 8, lines[heading].page * 10 >= pages.count * 6 else { return nil }
        let hits = list.filter { BookStructure.isIndexLine(lines[$0].text) }
        guard hits.count * 100 >= list.count * 45, let last = hits.last else { return nil }
        // Text behind the index stays.
        return list.filter { $0 > last }.count <= 3 ? end : last + 1
    }
}
