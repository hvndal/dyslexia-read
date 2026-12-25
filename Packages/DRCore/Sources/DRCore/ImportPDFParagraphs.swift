import Foundation

/// Notes at the foot of a page, and lines that become paragraphs again.
extension ImportPDFBook {
    // MARK: Marks of notes

    /// A mark that is glued to a word: "not.16", "algérien1,", "left*". Offsets in Unicode scalars.
    struct GluedMark { var mark: String; var range: Range<Int> }

    private static let noteSigns: Set<UInt32> = [0x2A, 0x2020, 0x2021, 0xA7, 0xB6]

    static func gluedMarks(_ text: String) -> [GluedMark] {
        let s = Array(text.unicodeScalars)
        var out: [GluedMark] = []
        func digit(_ i: Int) -> Bool { s[i].value >= 0x30 && s[i].value <= 0x39 || superscript(s[i].value) != nil }
        var i = 1
        while i < s.count {
            let sign = noteSigns.contains(s[i].value)
            guard sign || digit(i), !(digit(i) && digit(i - 1)), s[i - 1] != " " else { i += 1; continue }
            var e = i + 1
            if sign { while e < s.count, s[e] == s[i] { e += 1 } } else { while e < s.count, digit(e) { e += 1 } }
            defer { i = e }
            guard e - i <= 3 else { continue }
            // What follows closes the word.
            if e < s.count, s[e] != " ", !closes(s[e].value) { continue }
            if e < s.count, s[e] == "." || s[e] == ",", e + 1 < s.count, digit(e + 1) { continue }        // 3.5
            let before = s[i - 1]
            if before.properties.isAlphabetic {
                var letters = 0, k = i - 1
                while k >= 0, s[k].properties.isAlphabetic { letters += 1; k -= 1 }
                // "B12", "CO2", "km2" and "x1" are words.
                guard sign || (before.properties.isLowercase && letters >= 4) || superscript(s[i].value) != nil else { continue }
                if !sign, k >= 0, s[k] == "-" || digit(k) || s[k] == "_" || s[k] == "/" { continue }
            } else if closes(before.value) || before.value == 0x2026 {
                // "3.16" is a number, "in 1999.16" ends with a year.
                if i >= 2, digit(i - 2) {
                    var d = 0, k = i - 2
                    while k >= 0, digit(k) { d += 1; k -= 1 }
                    if before == "." || before == "," || before == ":" { if d != 4 || (k >= 0 && s[k] != " ") { continue } }
                }
                if before == "'" || before.value == 0x2019, i >= 2, s[i - 2] == " " { continue }          // '45
            } else { continue }
            let mark = String(String.UnicodeScalarView(s[i..<e].map { superscript($0.value).map { Unicode.Scalar(0x30 + $0)! } ?? $0 }))
            if mark == "0" { continue }
            out.append(GluedMark(mark: mark, range: i..<e))
        }
        return out
    }

    private static func superscript(_ v: UInt32) -> UInt32? {
        switch v {
        case 0xB9: return 1
        case 0xB2: return 2
        case 0xB3: return 3
        case 0x2070: return 0
        case 0x2074...0x2079: return v - 0x2070
        default: return nil
        }
    }

    private static func closes(_ v: UInt32) -> Bool {
        switch v {
        case 0x2E, 0x2C, 0x3B, 0x3A, 0x21, 0x3F, 0x29, 0x5D, 0x22, 0x27, 0x2019, 0x201D, 0x201C, 0xBB, 0xAB, 0x203A, 0x2039: return true
        default: return false
        }
    }

    /// The mark a note begins with: "4We note", "12 See", "* Corresponding author".
    static func noteStart(_ text: String) -> String? {
        let s = Array(text.unicodeScalars.prefix(8))
        guard let f = s.first else { return nil }
        if noteSigns.contains(f.value) {
            var e = 1
            while e < s.count, s[e] == f { e += 1 }
            return e < s.count && e <= 3 ? String(String.UnicodeScalarView(s[0..<e])) : nil
        }
        var digits = "", e = 0
        while e < s.count, let d = superscript(s[e].value) ?? (s[e].value >= 0x30 && s[e].value <= 0x39 ? s[e].value - 0x30 : nil) { digits += String(d); e += 1 }
        guard !digits.isEmpty, digits.count <= 3, digits.first != "0" else { return nil }
        if e == s.count { return text.unicodeScalars.count == e ? digits : nil }
        // "1.2", "3%", "12-14" are not notes.
        if s[e] == " " || s[e].properties.isAlphabetic || Self.closes(s[e].value) || s[e].value == 0xA0 {
            if s[e] == ".", e + 1 < s.count, s[e + 1].value >= 0x30, s[e + 1].value <= 0x39 { return nil }
            return digits
        }
        return nil
    }

    /// "4We note", "12 See": a mark with a sentence or a link right behind it. "2. Build a list" is a step, "5 of 8" goes on with a line.
    private static func beginsNote(_ text: String, _ mark: String) -> Bool {
        let rest = text.unicodeScalars.dropFirst(mark.unicodeScalars.count).drop { $0 == " " || $0.value == 0xA0 }
        guard let f = rest.first else { return false }
        if f.properties.isUppercase || [0x22, 0x27, 0x201C, 0x2018, 0x201E, 0xAB].contains(f.value) { return true }
        if !f.properties.isAlphabetic { return false }
        let start = String(String.UnicodeScalarView(rest.prefix(8))).lowercased()
        return start.hasPrefix("http") || start.hasPrefix("www.") || (Int(mark) == nil && !start.isEmpty)
    }

    /// Words or a link, not a line of a formula or a table.
    private func readsLikeNote(_ list: ArraySlice<Int>) -> Bool {
        let t = list.prefix(4).map { lines[$0].text }.joined(separator: " ")
        if t.contains("http") || t.contains("www.") { return true }
        let letters = ImportText.letters(t), visible = t.unicodeScalars.reduce(0) { $0 + ($1.properties.isWhitespace ? 0 : 1) }
        let words = t.split(separator: " ").filter { ImportText.letters(String($0)) >= 3 }.count
        return (words >= 2 && letters * 2 >= visible) || (words == 1 && letters >= 4 && letters * 10 >= visible * 6)
    }

    /// Small lines that begin with a mark which also stands behind a word on the same page.
    mutating func markPageNotes() {
        var last = 0                       // the number of the note before
        var runsOn = false                 // the last note of the page before is not finished
        for p in pages.indices {
            let list = kept(p)
            guard !list.isEmpty else { continue }
            let size = pageSizes[p] > 0 ? min(pageSizes[p], bodySize > 0 ? bodySize : pageSizes[p]) : 0
            func small(_ i: Int) -> Bool { size > 0 && lines[i].size > 0 && lines[i].size <= size * 0.93 && lines[i].heading == 0 }
            var marks: Set<String> = []
            for i in list where !small(i) { for g in Self.gluedMarks(lines[i].text) { marks.insert(g.mark) } }
            defer { if !list.contains(where: { small($0) }) { runsOn = false } }
            let hasSizes = size > 0 && list.contains { lines[$0].size > 0 }

            var k = 0
            var found = false
            while k < list.count {
                if hasSizes ? !small(list[k]) : k * 10 < list.count * 5 { k += 1; continue }
                var e = k
                if hasSizes { while e < list.count, small(list[e]) { e += 1 } } else { e = list.count }
                let run = Array(list[k..<e])
                defer { k = e }
                // Where every note of the run begins.
                var starts: [(at: Int, mark: String)] = []
                for (n, i) in run.enumerated() {
                    guard let m = Self.noteStart(lines[i].text) else { continue }
                    if let v = Int(m) {
                        let expected = starts.last.flatMap { Int($0.mark) } ?? last
                        guard v > expected && v <= expected + 2 || (starts.isEmpty && (v == 1 || marks.contains(m))) else { continue }
                        if !hasSizes, !marks.contains(m) { continue }
                    } else if !marks.contains(m) { continue }
                    if !hasSizes, !Self.beginsNote(lines[i].text, m) { continue }
                    starts.append((n, m))
                }
                starts = starts.enumerated().filter { n, s in readsLikeNote(run[s.at..<(n + 1 < starts.count ? starts[n + 1].at : run.count)]) }.map(\.element)
                let known = starts.filter { marks.contains($0.mark) }.count
                // The rest of a note from the page before.
                if runsOn, hasSizes, e == list.count, starts.first?.at != 0 {
                    let stop = starts.first?.at ?? run.count
                    if stop <= 25 { leaveOut(run[0..<stop], .footnotes) }
                }
                guard !starts.isEmpty, known > 0, known * 2 >= starts.count else { continue }
                if hasSizes {
                    for (n, s) in starts.enumerated() {
                        let stop = n + 1 < starts.count ? starts[n + 1].at : run.count
                        leaveOut(run[s.at..<stop], .footnotes)
                        notesOnPage[p, default: []].insert(s.mark)
                    }
                    found = true
                } else {
                    // Without letter sizes only the very bottom of a page counts: from the first note down there is nothing but notes,
                    // and none of them has a paragraph break in it. Steps of a recipe and exercises look too much alike.
                    let ends = starts.dropFirst().map(\.at) + [run.count]
                    let isClean = zip(starts, ends).allSatisfy { s, end in
                        end - s.at <= 7 && !run[s.at..<(end - 1)].contains { ImportText.endsSentence(lines[$0].text) && Double(lines[$0].length) < fullLine($0) * 0.85 }
                    }
                    guard isClean else { continue }
                    for (s, end) in zip(starts, ends) {
                        let close = lines[run[end - 1]].text
                        // One that runs on over the page stays: its end could not be told from the text there.
                        guard ImportText.endsSentence(close) || close.contains("http") || close.contains("www.") else { continue }
                        leaveOut(run[s.at..<end], .footnotes)
                        notesOnPage[p, default: []].insert(s.mark)
                    }
                }
                if let v = starts.last.flatMap({ Int($0.mark) }) { last = v }
            }
            if found, let end = list.last, lines[end].reason == .footnotes { runsOn = !ImportText.endsSentence(lines[end].text) } else if found { runsOn = false }
        }
        markNoteMarks()
    }

    /// Marks in the text go only where their note was found.
    private mutating func markNoteMarks() {
        for (p, marks) in notesOnPage {
            // One place for every note, the likeliest one: behind a sentence, then behind a word, then behind a bracket.
            var best: [String: (line: Int, range: Range<Int>, rank: Int)] = [:]
            for i in kept(p) {
                for g in Self.gluedMarks(lines[i].text) where marks.contains(g.mark) {
                    let before = lines[i].text.unicodeScalars[lines[i].text.unicodeScalars.index(lines[i].text.unicodeScalars.startIndex, offsetBy: g.range.lowerBound - 1)]
                    let rank = before == ")" || before == "]" ? 2 : before.properties.isAlphabetic ? 1 : 0
                    if best[g.mark].map({ rank < $0.rank }) ?? true { best[g.mark] = (i, g.range, rank) }
                }
            }
            for b in best.values { cuts[b.line, default: []].append(b.range) }
        }
        guard !endnotes.isEmpty else { return }
        // Notes behind the text: their marks count up and begin again with a chapter.
        var expected = 0, restart = true
        for i in lines.indices where lines[i].reason == nil {
            if lines[i].heading > 0 { restart = true }
            for g in Self.gluedMarks(lines[i].text) {
                guard let v = Int(g.mark), endnotes.contains(v), !(cuts[i]?.contains(g.range) ?? false) else { continue }
                if (v > expected && v <= expected + 3) || (v == 1 && restart && expected != 0) {
                    cuts[i, default: []].append(g.range)
                    expected = v
                    restart = false
                }
            }
        }
    }

    // MARK: Paragraphs

    /// Lines of a poem, an address or a list: short, uneven, and nearly all begin with a capital.
    private func markVerse(_ list: [Int]) -> Set<Int> {
        var verse: Set<Int> = []
        let share = (language ?? "").hasPrefix("de") ? 0.95 : 0.8
        var s = 0
        while s < list.count {
            var e = s
            while e < list.count, lines[list[e]].heading == 0, lines[list[e]].page == lines[list[s]].page, Double(lines[list[e]].length) < fullLine(list[e]) * 0.82,
                  abs(lines[list[e]].size - lines[list[s]].size) <= lines[list[s]].size * 0.06 { e += 1 }
            defer { s = max(e, s + 1) }
            guard e - s >= 3 else { continue }
            let run = list[s..<e]
            let capitals = run.filter { !ImportText.startsLowercase(lines[$0].text) }.count
            let widest = run.map { lines[$0].length }.max() ?? 1, mean = Double(run.reduce(0) { $0 + lines[$1].length }) / Double(run.count)
            let hyphens = run.contains { lines[$0].text.hasSuffix("-") || lines[$0].text.unicodeScalars.last?.value == 0xAD }
            if !hyphens, Double(capitals) >= Double(run.count) * share, mean < Double(widest) * 0.86 || Double(widest) < fullLine(run.first!) * 0.5 { verse.formUnion(run) }
        }
        return verse
    }

    /// Letters in a full line around `i`: a column or a box may be narrower than the page.
    private func room(_ i: Int) -> Double {
        var widest = lines[i].length
        for k in max(pages[lines[i].page].lowerBound, i - 5)..<min(pages[lines[i].page].upperBound, i + 6)
            where lines[k].reason == lines[i].reason && lines[k].heading == 0 && abs(lines[k].size - lines[i].size) <= lines[i].size * 0.06 { widest = max(widest, lines[k].length) }
        return Double(widest)
    }

    private static func isDash(_ s: String) -> Bool { s.unicodeScalars.first.map { $0.value == 0x2014 || $0.value == 0x2013 || $0.value == 0x2015 } ?? false }

    /// Does line `b` begin a paragraph when it follows line `a`?
    private func startsParagraph(_ b: Int, after a: Int, _ verse: Set<Int>) -> Bool {
        let x = lines[a], y = lines[b]
        if x.heading != y.heading { return !isDropCap([a], next: b) }
        if x.heading > 0 { return false }
        if x.reason == .contents || x.reason == .index { return true }
        if ImportText.startsWithBullet(y.text) { return true }
        if isDropCap([a], next: b) { return false }
        let ended = ImportText.endsSentence(x.text), low = ImportText.startsLowercase(y.text)
        if !ended, low { return false }
        if x.size > 0, y.size > 0, abs(x.size - y.size) > x.size * 0.06 { return true }
        if y.gap, x.page == y.page { return true }
        if verse.contains(a), verse.contains(b) { return true }
        if ended, Self.isDash(y.text) { return true }
        let width = max(room(a), fullLine(a) * 0.45)
        let word = y.text.prefix { $0 != " " }.unicodeScalars.count
        let fits = Double(x.length + 1 + word) <= width * 0.92
        if ended, fits { return true }
        if fits, Double(x.length) < width * 0.6, ImportText.startsLikeSentence(y.text) { return true }
        if let n = BookStructure.leadingNumber(y.text), n.dotted || n.bracket, ended || fits, !n.rest.isEmpty { return true }
        return false
    }

    /// Lines in paragraphs.
    func paragraphs(of list: [Int]) -> [[Int]] {
        let verse = markVerse(list)
        var out: [[Int]] = []
        for i in list {
            if let a = out.last?.last, !startsParagraph(i, after: a, verse) { out[out.count - 1].append(i) } else { out.append([i]) }
        }
        return out
    }

    /// One paragraph as pieces of text and marks that are left out.
    private func pieces(_ list: [Int]) -> [ImportPiece] {
        var out: [ImportPiece] = []
        func add(_ text: String, tight: Bool) {
            guard !text.isEmpty else { return }
            if let l = out.last, l.reason == nil {
                if tight { out[out.count - 1].text += text } else { ImportText.join(&out[out.count - 1].text, text, compounds: compounds) }
            } else if !out.isEmpty, let c = text.unicodeScalars.first, Self.closes(c.value), c != "\"" && c.value != 0x201C && c.value != 0xAB, out.count >= 2, out[out.count - 2].reason == nil {
                // The full stop behind a mark belongs to the sentence before it.
                let marks = text.unicodeScalars.prefix { Self.closes($0.value) }
                out[out.count - 2].text += String(marks)
                let rest = String(text.unicodeScalars.dropFirst(marks.count)).trimmingCharacters(in: .whitespaces)
                if !rest.isEmpty { out.append(ImportPiece(text: rest, reason: nil)) }
            } else { out.append(ImportPiece(text: text, reason: nil)) }
        }
        for (n, i) in list.enumerated() {
            let tight = n > 0 && isDropCap([list[n - 1]], next: i) && dropCapJoins(list[n - 1], i)
            guard let ranges = cuts[i]?.sorted(by: { $0.lowerBound < $1.lowerBound }), !ranges.isEmpty else { add(lines[i].text, tight: tight); continue }
            let s = Array(lines[i].text.unicodeScalars)
            var from = 0
            for r in ranges where r.lowerBound >= from {
                add(String(String.UnicodeScalarView(s[from..<r.lowerBound])).trimmingCharacters(in: .whitespaces), tight: tight && from == 0)
                out.append(ImportPiece(text: String(String.UnicodeScalarView(s[r])), reason: .footnotes))
                from = r.upperBound
            }
            add(String(String.UnicodeScalarView(s[from...])).trimmingCharacters(in: .whitespaces), tight: false)
        }
        if let first = list.first, lines[first].heading > 0 {
            if !out.isEmpty { out[0].text = ImportText.heading(out[0].text, level: lines[first].level == 0 ? 2 : lines[first].level) }
        } else {
            if referenceCount > 0 {
                out = out.flatMap { $0.reason == nil ? ImportCitations.split($0.text, upTo: referenceCount, glued: citesGlued) : [$0] }
            }
            if !out.isEmpty { out[0].text = ImportText.plain(out[0].text) }
        }
        return out
    }

    /// "A" and "lice": is it one word? "A" and "I" may also stand alone.
    private func dropCapJoins(_ cap: Int, _ next: Int) -> Bool {
        let letter = lines[cap].text.lowercased()
        let word = lines[next].text.prefix { $0.isLetter || $0 == "'" || $0 == "\u{2019}" }
        guard ["a", "i", "o", "e", "y"].contains(letter) else { return true }
        let whole = letter + word.lowercased()
        let from = max(0, next - 3000)
        for k in from..<min(lines.count, next + 6000) where k != next {
            if lines[k].text.range(of: whole, options: .caseInsensitive) != nil,
               lines[k].text.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "\u{2019}" }).contains(Substring(whole)) { return true }
        }
        return false
    }

    /// Does the text put its citations right behind the word, without a space?
    mutating func findCitationStyle() {
        guard referenceCount > 0 else { return }
        var spaced: Set<Int> = [], glued: Set<Int> = []
        for l in lines where l.reason == nil && l.text.utf8.contains(0x5B) {
            for c in ImportCitations.find(l.text, upTo: referenceCount) { if c.glued { glued.formUnion(c.values) } else { spaced.formUnion(c.values) } }
        }
        citesGlued = glued.count * 2 >= referenceCount
        if (spaced.count + glued.count) * 10 < referenceCount { referenceCount = 0 }
    }

    /// Everything in reading order. What interrupts a paragraph comes behind it.
    func finished() -> ImportCleanup {
        var builder = ImportPartsBuilder()
        var open: [Int] = []
        var waiting: [(piece: Int, reason: LeftOutReason, list: [Int])] = []
        var verse: Set<Int> = []
        var page = -1

        func flush() {
            if !open.isEmpty { builder.add(pieces(open)) }
            open = []
            var k = 0
            while k < waiting.count {
                var text = blocks(waiting[k].list)
                let reason = waiting[k].reason
                // The foot of a page and the head of the next one are one place.
                if reason == .pageFurniture, k + 1 < waiting.count, waiting[k + 1].reason == reason { k += 1; text += blocks(waiting[k].list) }
                builder.leaveOut(text, reason)
                k += 1
            }
            waiting = []
        }
        func blocks(_ list: [Int]) -> [String] {
            if lines[list[0]].reason == .pageFurniture { return [list.map { lines[$0].text }.joined(separator: "\n")].map(ImportText.plain) }
            return paragraphs(of: list).map { paragraph in
                var text = ""
                for i in paragraph { if text.isEmpty { text = lines[i].text } else { ImportText.join(&text, lines[i].text, compounds: compounds) } }
                return lines[paragraph[0]].heading > 0 ? ImportText.heading(text, level: 2) : ImportText.plain(text)
            }
        }
        for i in lines.indices {
            if let reason = lines[i].reason {
                // A section goes on behind the head of the next page.
                if let k = waiting.lastIndex(where: { $0.piece == lines[i].piece }) { waiting[k].list.append(i) } else { waiting.append((lines[i].piece, reason, [i])) }
                continue
            }
            if lines[i].page != page {
                page = lines[i].page
                verse.formUnion(markVerse(kept(page)))
            }
            if let a = open.last { if startsParagraph(i, after: a, verse) { flush() } } else if !waiting.isEmpty { flush() }
            open.append(i)
        }
        flush()
        return builder.finished()
    }
}
