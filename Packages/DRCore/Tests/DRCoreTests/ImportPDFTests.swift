import XCTest
@testable import DRCore

/// Made-up books, printed on made-up pages the way PDFKit hands them over: one line of text for every line on the page.
struct MadeUpBook {
    private var random: SplitMix64
    private var count = 0
    static let vocabulary = """
    the a and then slowly river morning quiet garden window letter table lamp winter road mother brother stone bread water evening under over behind between small old
    green yellow silver walked looked opened closed carried waited listened remembered followed nobody somebody again never always perhaps almost early late warm cold
    """.split(whereSeparator: \.isWhitespace).map(String.init)

    init(seed: UInt64 = 7) { random = SplitMix64(seed: seed) }

    /// A paragraph with a word of its own in every sentence, so nothing can get lost unseen. Its last line is short.
    mutating func paragraph(sentences: Int = 5, width: Int = 64) -> [String] {
        while true {
            var words: [String] = []
            for _ in 0..<sentences {
                var s = (0..<Int.random(in: 8...16, using: &random)).map { _ in Self.vocabulary.randomElement(using: &random)! }
                s.append("Ada\(Self.letters(count))")
                count += 1
                s[0] = s[0].prefix(1).uppercased() + s[0].dropFirst()
                s[s.count - 1] += "."
                words += s
            }
            let lines = Self.wrap(words, width)
            if lines.count >= 2, lines.last!.count < width * 2 / 3 { return lines }
        }
    }

    static func letters(_ n: Int) -> String {
        var n = n, s = ""
        repeat { s = String(UnicodeScalar(UInt8(97 + n % 26))) + s; n /= 26 } while n > 0
        return s
    }

    static func wrap(_ words: [String], _ width: Int) -> [String] {
        var lines: [String] = [], line = ""
        for w in words {
            if line.isEmpty { line = w } else if line.count + 1 + w.count <= width { line += " " + w } else { lines.append(line); line = w }
        }
        if !line.isEmpty { lines.append(line) }
        return lines
    }

    mutating func lines(_ paragraphs: Int, sentences: Int = 5) -> [String] { (0..<paragraphs).flatMap { _ in paragraph(sentences: sentences) } }

    /// Cuts lines into pages and prints heads and feet around them.
    static func pages(_ lines: [String], perPage: Int = 28, from first: Int = 0, head: (Int) -> [String] = { _ in [] }, foot: (Int) -> [String] = { _ in [] }) -> [String] {
        stride(from: 0, to: lines.count, by: perPage).enumerated().map { n, start in
            (head(first + n) + lines[start..<min(lines.count, start + perPage)] + foot(first + n)).joined(separator: "\n")
        }
    }
}

final class ImportPDFTests: XCTestCase {
    private func words(_ s: String) -> [String] { TextModel.blocks(from: s, markdown: false).flatMap(\.words) }
    private func words(_ lines: [String]) -> [String] { lines.flatMap { $0.split(separator: " ").map(String.init) } }
    private func clean(_ pages: [String], outline: [PDFOutlineItem] = [], language: String? = nil) -> ImportCleanup {
        PDFTextCleaner.cleanup(pages: pages.map { PDFPageText(text: $0) }, outline: outline, language: language)
    }
    private func reasons(_ c: ImportCleanup) -> [LeftOutReason] { c.summary.map(\.reason) }
    private func left(_ c: ImportCleanup, _ r: LeftOutReason) -> String { c.parts.filter { $0.reason == r }.map(\.text).joined(separator: "\n") }

    // MARK: Nothing to leave out

    func testFirstPageIsAlreadyTheStory() {
        var book = MadeUpBook()
        let story = book.lines(40)
        let c = clean(MadeUpBook.pages(story))
        XCTAssertTrue(c.summary.isEmpty, "\(c.summary)")
        XCTAssertEqual(words(c.text()), words(story))
    }

    func testShortFilesStayWhole() {
        var book = MadeUpBook()
        let story = book.lines(3)
        for text in [["Hello."], ["Hello"], ["One word", "Two"], [story.joined(separator: "\n")], ["Copyright"], ["Contents"], ["Dear Anna,\nthe key is under the stone.\nYours, Ada"], ["12"]] {
            let c = clean(text)
            XCTAssertEqual(words(c.text()), words(text.flatMap { $0.components(separatedBy: "\n") }), "\(text)")
        }
    }

    func testParagraphsComeBackWhole() {
        var book = MadeUpBook()
        let paragraphs = (0..<30).map { _ in book.paragraph() }
        let c = clean(MadeUpBook.pages(paragraphs.flatMap { $0 }, perPage: 23, head: { ["\($0 + 1)"] }))
        XCTAssertEqual(c.text(), paragraphs.map { $0.joined(separator: " ") }.joined(separator: "\n\n"), "Paragraphs join over the end of a page, under a page number")
    }

    // MARK: Page furniture

    func testHeadsOnLeftAndRightPages() {
        var book = MadeUpBook()
        let story = book.lines(60)
        let c = clean(MadeUpBook.pages(story, from: 10, head: { n in [n % 2 == 0 ? "\(n) THE LONG WAY HOME" : "The River \(n)"] }))
        XCTAssertEqual(words(c.text()), words(story))
        XCTAssertEqual(reasons(c), [.pageFurniture])
    }

    func testHeadsWithoutNumbers() {
        var book = MadeUpBook()
        let story = book.lines(60)
        let c = clean(MadeUpBook.pages(story, head: { [$0 % 2 == 0 ? "The Long Way Home" : "A. Writer"] }))
        // Over the first page of a file it may be the only title there is, so it stays there.
        XCTAssertEqual(words(c.text()), words(["The Long Way Home"] + story))
    }

    func testPageNumbersInManyForms() {
        let forms: [(String, (Int) -> String)] = [
            ("12", { "\($0)" }), ("- 12 -", { "- \($0) -" }), ("\u{2014} 12 \u{2014}", { "\u{2014} \($0) \u{2014}" }), ("Page 12 of 40", { "Page \($0) of 40" }), ("12/40", { "\($0)/40" }),
            ("12 | Chapter Two", { "\($0) | Chapter Two" }), ("Chapter Two | 12", { "Chapter Two | \($0)" }), ("[12]", { "[\($0)]" }), ("Seite 12", { "Seite \($0)" }), ("Sida 12 av 40", { "Sida \($0) av 40" }),
            ("p. 12", { "p. \($0)" }), ("Home12", { "The Long Way Home\($0)" }), ("xii", { Self.roman($0) }),
        ]
        for (name, form) in forms {
            for atTop in [true, false] {
                var book = MadeUpBook()
                let story = book.lines(45)
                let c = clean(MadeUpBook.pages(story, from: 5, head: { atTop ? [form($0)] : [] }, foot: { atTop ? [] : [form($0)] }))
                XCTAssertEqual(words(c.text()), words(story), "\(name) \(atTop)")
                XCTAssertEqual(reasons(c), [.pageFurniture], name)
            }
        }
    }

    private static func roman(_ n: Int) -> String {
        var n = n, s = ""
        for (v, t) in [(10, "x"), (9, "ix"), (5, "v"), (4, "iv"), (1, "i")] { while n >= v { s += t; n -= v } }
        return s
    }

    // MARK: Titles that look like running heads

    /// The heads of a chapter repeat its title. The title itself, on the first page of the chapter, stays, and it stays once.
    func testTitlesThatTheHeadsRepeat() {
        let titles = ["The Letter", "A Boat in the Rain", "What the Keeper Saw", "Seven Lamps", "The Long Bridge", "Home by Winter"]
        for (label, atFoot, stamp, list, dots) in [(false, false, false, false, ""), (true, false, false, false, ""), (false, true, false, false, ""), (true, true, true, false, ""), (false, true, true, true, ""),
                                                   (false, false, false, true, ""), (false, false, false, true, " . . . . . . . . . . . . . . . . . . . . . . . . . . . ."), (false, true, false, true, " ..............................")] {
            var book = MadeUpBook()
            var pages: [String] = [], wanted: [String] = []
            if list { pages.append((["Contents"] + titles.enumerated().map { "\($1)\(dots) \($0 * 6 + 2)" }).joined(separator: "\n")) }
            for (n, title) in titles.enumerated() {
                let text = book.lines(24)
                let top = (label ? ["CHAPTER \(n + 1)"] : []) + [title]
                wanted += words(top) + words(text)
                for (k, page) in MadeUpBook.pages(text).enumerated() {
                    let number = pages.count + 1
                    let head = k == 0 ? top : [atFoot ? title : "\(title) \(number)"]
                    pages.append((head + [page] + (atFoot ? ["\(number)"] : []) + (stamp ? ["Read more at www.example.org/books"] : [])).joined(separator: "\n"))
                }
            }
            let c = clean(pages)
            XCTAssertEqual(words(c.text()), wanted, "label \(label), number at the foot \(atFoot), stamp \(stamp), contents \(list)")
            XCTAssertEqual(reasons(c), list ? [.pageFurniture, .contents] : [.pageFurniture])
        }
    }

    func testTheTitleOfAnArticleIsAlsoItsHead() {
        var book = MadeUpBook()
        let story = ["Rivers and Lakes of the North"] + book.lines(20)
        let c = clean(MadeUpBook.pages(story, head: { $0 == 0 ? [] : ["Rivers and Lakes of the North"] }, foot: { ["\($0 + 1)"] }))
        XCTAssertEqual(words(c.text()), words(story))
    }

    /// One numbered poem or lesson on every page: its number counts along with the pages and is no page number all the same.
    func testNumberedTitlesOnEveryPage() {
        for foot in [0, 1, 5] {
            var book = MadeUpBook()
            var pages: [String] = [], wanted: [String] = []
            for n in 1...30 {
                let title = "\(n) The \(MadeUpBook.vocabulary[n].capitalized) and the \(MadeUpBook.vocabulary[n + 19].capitalized)"
                let text = book.lines(3)
                wanted += words([title] + text)
                pages.append(([title] + text + (foot > 0 ? ["\(n + foot - 1)"] : [])).joined(separator: "\n"))
            }
            XCTAssertEqual(words(clean(pages).text()), wanted, "page number at the foot: \(foot)")
        }
    }

    /// A new section on every page, right under the running head that names it as well.
    func testSectionsAtThePaceOfThePages() {
        var book = MadeUpBook()
        var pages: [String] = [], wanted: [String] = []
        for n in 1...30 {
            let title = "The \(MadeUpBook.vocabulary[n].capitalized) \(MadeUpBook.vocabulary[n + 19].capitalized)"
            let text = book.lines(3)
            wanted += words(["3.\(n) \(title)"] + text)
            pages.append(([n % 2 == 0 ? "\(n + 40) Chapter 3. Lists" : "3.\(n). \(title) \(n + 40)", "3.\(n) \(title)"] + text).joined(separator: "\n"))
        }
        let c = clean(pages)
        XCTAssertEqual(words(c.text()), wanted)
        XCTAssertEqual(reasons(c), [.pageFurniture])
    }

    /// Books of every make. Whatever they look like, no title and no sentence may be missing in the text.
    /// IMPORT_BOOKS=2000 in the environment looks at more of them than there is time for every day.
    func testRandomBooksLoseNoTitleAndNoSentence() {
        var random = SplitMix64(seed: 21)
        var pageCount = 0, heads = 0, stayed = 0
        for round in 0..<(Int(ProcessInfo.processInfo.environment["IMPORT_BOOKS"] ?? "") ?? 80) {
            var book = MadeUpBook(seed: UInt64(round + 1))
            func pick(_ n: Int) -> Int { Int.random(in: 0..<n, using: &random) }
            let label = pick(6), head = pick(6), foot = pick(5), stamp = pick(4) == 0, runsOn = pick(4) == 0, headOnOpener = pick(4) == 0, sized = pick(2) == 0, first = pick(3) * 7 + 1
            var lines: [(text: String, size: Double, opens: Bool)] = [], titles: [String] = [], marks: [String] = []
            for n in 1...(pick(9) + 1) {
                let title = "The \(MadeUpBook.vocabulary[pick(50)].capitalized) \(["Bo", "Cy", "Di"][pick(3)])\(MadeUpBook.letters(n * 31 + round))"
                titles.append(title)
                switch label {
                case 0: lines.append(("Chapter \(n)", 15, true)); lines.append((title, 15, false))
                case 1: lines.append(("\(n) \(title)", 15, true))
                case 2: lines.append(("\(n). \(title)", 15, true))
                case 3: lines.append(("\(n)", 15, true)); lines.append((title, 15, false))
                default: lines.append((title, 15, true))
                }
                let text = book.lines(pick(4) == 0 ? 3 : pick(24) + 4)
                marks += words(text).filter { $0.hasPrefix("Ada") }
                lines += text.map { ($0, 10, false) }
            }
            var pages: [[(text: String, size: Double)]] = [], heading = ""
            for l in lines {
                if pages.isEmpty || pages.last!.count >= 28 || (l.opens && !runsOn) { pages.append([]) }
                pages[pages.count - 1].append((l.text, l.size))
            }
            var title = 0
            var made: [PDFPageText] = []
            for (k, page) in pages.enumerated() {
                let number = k + first
                let opens = page.first.map { l in l.size > 10 } ?? false
                while title < titles.count, page.contains(where: { $0.text.hasSuffix(titles[title]) }) { heading = titles[title]; title += 1 }
                var all = page
                if !opens || headOnOpener {
                    var h = ""
                    switch head {
                    case 0: h = "\(heading) \(number)"
                    case 1: h = number % 2 == 0 ? "\(number) THE LONG WAY HOME" : "\(heading.uppercased()) \(number)"
                    case 2: h = heading
                    case 3: h = "\(number) | \(heading)"
                    case 4: h = number % 2 == 0 ? "The Long Way Home" : heading
                    default: break
                    }
                    if !h.isEmpty { all.insert((h, pick(2) == 0 ? 9 : 10), at: 0); heads += 1 }
                }
                switch foot {
                case 0: all.append(("\(number)", 10))
                case 1: all.append(("- \(number) -", 9))
                case 2: all.append(("Page \(number) of \(pages.count + first)", 9))
                default: break
                }
                if stamp { all.append(("Free books at www.example.org", 8)) }
                made.append(PDFPageText(text: all.map(\.text).joined(separator: "\n"), lineSizes: sized ? all.map(\.size) : nil))
            }
            pageCount += made.count
            let c = PDFTextCleaner.cleanup(pages: made)
            let text = c.text(), kept = words(text)
            let make = "book \(round): label \(label), head \(head), foot \(foot), stamp \(stamp), runs on \(runsOn), head on first page \(headOnOpener), sizes \(sized), pages \(made.count)"
            XCTAssertEqual(kept.filter { $0.hasPrefix("Ada") }, marks, make)
            for t in titles where !text.contains(t) { XCTFail("\(t) is missing. \(make)") }
            stayed += titles.reduce(0) { $0 + max(0, text.lowercased().components(separatedBy: $1.lowercased()).count - 2) } + text.lowercased().components(separatedBy: "the long way home").count - 1
        }
        print("random books: \(pageCount) pages, \(heads) running heads, \(stayed) stayed in the text")
        XCTAssertLessThan(stayed * 10, heads, "Running heads that stay are clutter")
    }

    func testDownloadStamps() {
        var book = MadeUpBook()
        let story = book.lines(45)
        let c = clean(MadeUpBook.pages(story, head: { ["Quiet Journal, 12 (2019)", "\($0 + 101)"] }, foot: { _ in ["Downloaded from https://example.org on 12 May 2026. Personal use only."] }))
        XCTAssertEqual(words(c.text()), words(story))
        XCTAssertTrue(left(c, .pageFurniture).contains("example.org"))
    }

    /// Steps, years and sums at the edge of a page are the text itself.
    func testRealNumbersAtTheBeginningOfLinesStay() {
        var steps: [String] = []
        for n in 1...60 { steps += ["\(n). Boil the water and add \(n * 3) grams of salt to the pot,", "then stir for \(n % 7 + 2) minutes."] }
        let recipe = clean(MadeUpBook.pages(steps, perPage: 8))
        XCTAssertEqual(words(recipe.text()), words(steps))

        var book = MadeUpBook()
        var diary: [String] = []
        for year in 1901...1930 { diary += ["\(year) was a year without rain, and the river was low."] + book.paragraph(sentences: 6) }
        let years = clean(MadeUpBook.pages(diary, perPage: 9))
        XCTAssertEqual(words(years.text()), words(diary))
    }

    func testBareNumbersInsideAPageStay() {
        var book = MadeUpBook()
        var story: [String] = []
        for n in 1...24 { story += book.lines(2) + ["\(n)"] + book.lines(1) }
        let c = clean(MadeUpBook.pages(story, perPage: 31, head: { ["\($0 + 1)"] }))
        // The numbers of the short chapters stay. Only one number for each page goes.
        let numbers = words(c.text()).filter { Int($0) != nil }.compactMap(Int.init)
        XCTAssertGreaterThanOrEqual(numbers.count, 22)
        XCTAssertEqual(words(c.text()).filter { Int($0) == nil }, words(story).filter { Int($0) == nil })
    }

    func testALineThatComesBackInThePageStays() {
        // The refrain of a poem is no running head.
        var book = MadeUpBook()
        var story: [String] = []
        for _ in 0..<20 { story += book.lines(2) + ["And still the river ran."] }
        let c = clean(MadeUpBook.pages(story, perPage: 26, head: { ["\($0 + 1)"] }))
        XCTAssertEqual(words(c.text()).filter { $0 == "ran." }.count, 20)
    }

    func testBlankPages() {
        var book = MadeUpBook()
        let story = book.lines(45)
        var pages = MadeUpBook.pages(story)
        pages.insert("This page intentionally left blank", at: 3)
        pages.insert("", at: 4)
        let c = clean(pages.enumerated().map { $1.isEmpty ? "" : $1 + "\n\($0 + 1)" })
        XCTAssertEqual(words(c.text()), words(story))
        XCTAssertEqual(left(c, .blankPages), "This page intentionally left blank")
    }

    // MARK: Lines and words

    func testWordsSplitAtLineAndPageEnds() {
        var book = MadeUpBook()
        let filler = book.lines(14)
        let first = filler[..<27] + ["The keeper walked to the self-evident end of the pier and saw the light-"]
        let second = ["house, which was a self-", "evident sign of a co-", "operation between the towns of Upper-", "Norrland and the sea.", "It was late, and the long corri\u{AD}", "dor was dark."]
        let c = clean([(["1"] + first).joined(separator: "\n"), (["2"] + second + book.lines(6)).joined(separator: "\n"), (["3"] + book.lines(6)).joined(separator: "\n")])
        let text = c.text()
        for piece in ["saw the lighthouse, which", "a self-evident sign", "Upper-Norrland", "long corridor was"] { XCTAssertTrue(text.contains(piece), piece) }
    }

    func testListsKeepTheirLines() {
        let page = "Bring these things:\n\u{2022} a lamp\n\u{2022} bread and\nwater\n\u{2022} a map\nThen wait for me."
        let c = clean([page])
        XCTAssertEqual(TextModel.blocks(from: c.text(), markdown: false).map { $0.words.joined(separator: " ") }, ["Bring these things:", "a lamp", "bread and water", "a map", "Then wait for me."])
    }

    // MARK: A whole book

    private struct Whole { var pages: [PDFPageText]; var outline: [PDFOutlineItem]; var story: [String] }

    /// Half title, title, copyright, dedication, contents, preface, six chapters, references, index, also by.
    private func wholeBook(sizes: Bool, contents: String = "Contents", references: String = "References", index: String = "Index", chapter: String = "Chapter") -> Whole {
        var book = MadeUpBook(seed: 11)
        var pages: [(lines: [(String, Double)], numbered: Bool)] = []
        var outline: [PDFOutlineItem] = [], story: [String] = []
        func plain(_ l: [String]) -> [(String, Double)] { l.map { ($0, 11) } }
        pages.append(([("The Long Way Home", 20)], false))
        pages.append(([("The Long Way Home", 28), ("A Story of the North", 16), ("by Ada Writer", 14), ("Quiet House Publishing", 11), ("Stockholm", 11)], false))
        pages.append((plain(["Copyright \u{A9} 2019 Ada Writer", "All rights reserved. No part of this book may be reproduced in any form.", "First published 2019 by Quiet House Publishing", "ISBN 978-0-00-000000-2", "10 9 8 7 6 5 4 3 2 1"]), false))
        pages.append((plain(["For my mother"]), false))
        story.append("For my mother")
        let titles = ["The Letter", "The River", "A Winter Road", "The Old Lamp", "Bread and Water", "The Window"]
        let contentsPage = pages.count
        pages.append(([], false))
        outline.append(PDFOutlineItem(title: "Preface", page: pages.count, level: 1))
        var entries = ["Preface \(pages.count + 1)"]
        func add(_ heading: [(String, Double)], _ body: [String]) {
            let lines = heading + plain(body)
            for s in stride(from: 0, to: lines.count, by: 30) { pages.append((Array(lines[s..<min(lines.count, s + 30)]), s > 0)) }
        }
        let preface = book.lines(5)
        add([("Preface", 18)], preface)
        story += ["Preface"] + preface
        for (n, t) in titles.enumerated() {
            outline.append(PDFOutlineItem(title: "\(chapter) \(n + 1): \(t)", page: pages.count, level: 1))
            entries.append("\(chapter) \(n + 1). \(t) . . . . . . . . \(pages.count + 1)")
            let body = book.lines(26)
            add([("\(chapter) \(n + 1)", 18), (t, 18)], body)
            story += ["\(chapter) \(n + 1)", t] + body
        }
        pages[contentsPage] = ([(contents, 18)] + plain(entries + ["\(references) \(pages.count + 1)", "\(index) \(pages.count + 2)"]), false)
        let list = (1...24).map { "Writer, A. (\(1980 + $0)). The quiet book of \(MadeUpBook.vocabulary[$0]). Journal of Rest, \($0), 45\u{2013}\(60 + $0)." }
        outline.append(PDFOutlineItem(title: references, page: pages.count, level: 1))
        pages.append(([(references, 18)] + plain(list), false))
        outline.append(PDFOutlineItem(title: index, page: pages.count, level: 1))
        pages.append(([(index, 18)] + plain((0..<26).map { "\(MadeUpBook.vocabulary[$0 + 4]), \($0 + 9), \($0 * 2 + 14)" }), false))
        pages.append((plain(["Also by Ada Writer", "The Short Way Back", "A House of Stone", "Rain"]), false))
        let printed = pages.enumerated().map { n, p -> PDFPageText in
            let head: [(String, Double)] = p.numbered ? [(n % 2 == 0 ? "\(n + 1) The Long Way Home" : "Ada Writer \(n + 1)", 9)] : []
            let lines = head + p.lines
            return PDFPageText(text: lines.map(\.0).joined(separator: "\n"), lineSizes: sizes ? lines.map(\.1) : nil)
        }
        return Whole(pages: printed, outline: outline, story: story)
    }

    func testWholeBook() {
        for (sizes, withOutline) in [(true, true), (true, false), (false, true), (false, false)] {
            let book = wholeBook(sizes: sizes, withOutline ? "outline" : "")
            let c = PDFTextCleaner.cleanup(pages: book.pages, outline: withOutline ? book.outline : [], language: "en")
            let kept = words(c.text())
            XCTAssertEqual(kept, words(book.story), "sizes \(sizes) outline \(withOutline)")
            XCTAssertEqual(reasons(c), [.pageFurniture, .titlePage, .copyrightPage, .contents, .references, .index, .publisherPages], "sizes \(sizes) outline \(withOutline)")
            if sizes || withOutline {
                let chapters = Chapters.list(TextModel.blocks(from: c.text(), markdown: false)).map(\.title).filter { !$0.isEmpty }
                XCTAssertEqual(chapters.count, 7, "\(chapters)")
                XCTAssertTrue(chapters[0].contains("Preface"))
                XCTAssertTrue(chapters[6].contains("The Window"))
            }
        }
    }

    private func wholeBook(sizes: Bool, _ unused: String) -> Whole { wholeBook(sizes: sizes) }

    func testWholeBookInOtherLanguages() {
        for (language, contents, references, index, chapter) in [
            ("de", "Inhaltsverzeichnis", "Literaturverzeichnis", "Sachregister", "Kapitel"), ("fr", "Table des mati\u{E8}res", "Bibliographie", "Index", "Chapitre"),
            ("es", "\u{CD}ndice", "Referencias", "\u{CD}ndice alfab\u{E9}tico", "Cap\u{ED}tulo"), ("sv", "Inneh\u{E5}llsf\u{F6}rteckning", "Referenser", "Register", "Kapitel"),
            ("pl", "Spis tre\u{15B}ci", "Bibliografia", "Indeks", "Rozdzia\u{142}"), ("tr", "\u{130}\u{E7}indekiler", "Kaynak\u{E7}a", "Dizin", "B\u{F6}l\u{FC}m"),
            ("fi", "Sis\u{E4}llysluettelo", "L\u{E4}hteet", "Hakemisto", "Luku"), ("vi", "M\u{1EE5}c l\u{1EE5}c", "T\u{E0}i li\u{1EC7}u tham kh\u{1EA3}o", "Ch\u{1EC9} m\u{1EE5}c", "Ch\u{1B0}\u{1A1}ng"),
        ] {
            let book = wholeBook(sizes: true, contents: contents, references: references, index: index, chapter: chapter)
            let c = PDFTextCleaner.cleanup(pages: book.pages, outline: book.outline, language: language)
            XCTAssertEqual(words(c.text()), words(book.story), language)
            for r in [LeftOutReason.contents, .references, .index] { XCTAssertTrue(reasons(c).contains(r), "\(language) \(r)") }
        }
    }

    func testEverythingCanComeBack() {
        let book = wholeBook(sizes: true)
        var c = PDFTextCleaner.cleanup(pages: book.pages, outline: book.outline)
        c.putBack = Set(LeftOutReason.allCases)
        XCTAssertEqual(words(c.text()).sorted(), words(book.pages.map(\.text)).flatMap { $0.split(separator: "\n") }.map(String.init).sorted())
    }

    func testCopyrightInsideTheStoryStays() {
        var book = MadeUpBook()
        var story = book.lines(12)
        story += ["Copyright 1984 by nobody, he read on the last page, all rights reserved.", "First published in a year without rain, it said."]
        story += book.lines(30) + ["Contents", "of the box: a lamp, a letter and bread."] + book.lines(30)
        let c = clean(MadeUpBook.pages(story, from: 1, head: { ["\($0)"] }))
        XCTAssertEqual(words(c.text()), words(story))
    }

    // MARK: Notes and citations

    /// An article with marks behind sentences and notes at the foot of the page.
    private func article(references: Bool, notes: Bool, _ footnotes: inout [String]) -> (pages: [PDFPageText], story: [String]) {
        var book = MadeUpBook(seed: 3)
        var pages: [PDFPageText] = [], story: [String] = []
        for p in 0..<8 {
            var lines = book.lines(5), plain = lines
            story += plain
            if notes {
                let i = lines.firstIndex { $0.hasSuffix(".") }!
                lines[i] += "\(p + 1)"
            } else {
                let i = lines.firstIndex { $0.hasSuffix(".") }!
                lines[i] = lines[i].dropLast() + " [\(p + 1)]."
                plain[i] = lines[i]
            }
            var foot = notes ? book.paragraph(sentences: 2, width: 76) : []
            if notes { foot[0] = "\(p + 1) " + foot[0]; footnotes += foot }
            pages.append(PDFPageText(text: (lines + foot).joined(separator: "\n"), lineSizes: lines.map { _ in 11 } + foot.map { _ in 8 }))
        }
        if references {
            let list = (1...12).map { "[\($0)] Writer, A. The quiet book, Journal of Rest, vol. \($0), pp. 4\u{2013}\($0 + 9), \(1990 + $0)." }
            pages.append(PDFPageText(text: (["References"] + list).joined(separator: "\n"), lineSizes: [14] + list.map { _ in 11 }))
        }
        return (pages, story)
    }

    func testFootnotes() {
        var notes: [String] = []
        let a = article(references: false, notes: true, &notes)
        let c = PDFTextCleaner.cleanup(pages: a.pages)
        XCTAssertEqual(words(c.text()), words(a.story))
        XCTAssertEqual(reasons(c), [.footnotes])
        XCTAssertEqual(words(left(c, .footnotes)).filter { Int($0) == nil }, words(notes).filter { Int($0) == nil })
        var back = c
        back.putBack = [.footnotes]
        XCTAssertEqual(words(back.text()).count, words(a.story).count + words(notes).count + 8, "The eight marks come back too")
    }

    /// Photographed pages have no letter sizes. Notes are only found at the very bottom, and a list of exercises there stays.
    func testNotesWithoutLetterSizes() {
        var book = MadeUpBook()
        func page(_ foot: [String]) -> String {
            var lines = book.lines(5)
            let i = lines.firstIndex { $0.hasSuffix(".") }!
            lines[i] += "2"
            return (lines + foot).joined(separator: "\n")
        }
        let note = clean([page(["2 See the long report on rivers and lakes that was printed in the", "year of the great rain."])])
        XCTAssertEqual(note.parts.filter { $0.reason == .footnotes }.map(\.text), ["2", "2 See the long report on rivers and lakes that was printed in the year of the great rain."])
        for foot in [["1. Draw the river as it was in the old days before the rain.", "2. Build a list of all the bridges you know and count them.", "3. Read it to a friend."], ["2 of 8 for the river and 1 of 3 for the lake."],
                     ["2 See the long report on rivers.", "Then they walked home and nobody said a word about the rain", "until the morning."], ["2 3 5 7 11 13"], ["2 The note that never ends and"]] {
            let c = clean([page(foot)])
            XCTAssertTrue(c.summary.isEmpty, "\(foot[0]) \(c.summary)")
        }
    }

    func testCitationMarksGoOnlyWithTheirList() {
        var notes: [String] = []
        let with = article(references: true, notes: false, &notes)
        let c = PDFTextCleaner.cleanup(pages: with.pages)
        XCTAssertEqual(reasons(c), [.citationMarks, .references])
        XCTAssertFalse(c.text().contains("["))
        XCTAssertEqual(words(c.text()).joined().filter(\.isLetter), words(with.story).joined().filter(\.isLetter))
        let without = PDFTextCleaner.cleanup(pages: article(references: false, notes: false, &notes).pages)
        XCTAssertTrue(without.summary.isEmpty)
        XCTAssertTrue(without.text().contains("[8]"))
    }

    // From "The 9/11 Commission Report" (2004), a work of the United States government (public domain).
    func testReportPage() {
        let pages = [
            "2 THE 9/11 COMMISSION REPORT\nBoarding the Flights\nBoston: American 11 and United 175. Atta and Omari boarded a 6:00 A.M.\nflight from Portland to Boston\u{2019}s Logan International Airport.1",
            "\u{201C}WE HAVE SOME PLANES\u{201D} 3\nWhen he checked in for his flight to Boston, Atta was selected by a com-\nputerized prescreening system known as CAPPS.",
            "4 THE 9/11 COMMISSION REPORT\nWhile Atta had been selected by CAPPS in Portland, three members of his\nhijacking team were selected in Boston.",
            "\u{201C}WE HAVE SOME PLANES\u{201D} 5\nTheir selection affected only the handling of their checked bags.",
            "6 THE 9/11 COMMISSION REPORT\nAll five men cleared the checkpoint and made their way to the gate.",
        ]
        let c = clean(pages)
        XCTAssertEqual(left(c, .pageFurniture).split(separator: "\n").count, 5)
        XCTAssertTrue(c.text().contains("selected by a computerized prescreening system"))
        XCTAssertFalse(c.text().contains("COMMISSION REPORT"))
        XCTAssertTrue(c.text().contains("Boarding the Flights"))
    }

    // MARK: Odd input

    func testOddInput() {
        XCTAssertEqual(clean([]).text(), "")
        XCTAssertEqual(clean(["", "", ""]).text(), "")
        XCTAssertEqual(clean(["\n\n\n", " \t ", "\u{0}\u{FEFF}"]).text(), "")
        var book = MadeUpBook()
        let story = book.lines(12)
        let text = story.joined(separator: "\n")
        let bad: [[Double]] = [[], [11], Array(repeating: .nan, count: story.count), Array(repeating: -3, count: story.count), Array(repeating: .infinity, count: 9999), [0, 1e300, -1e300]]
        for sizes in bad {
            let c = PDFTextCleaner.cleanup(pages: [PDFPageText(text: text, lineSizes: sizes), PDFPageText(text: text, lineSizes: sizes)], outline: [
                PDFOutlineItem(title: "", page: 0, level: 1), PDFOutlineItem(title: "Nowhere", page: -5, level: 0), PDFOutlineItem(title: "Far", page: Int.max, level: Int.min), PDFOutlineItem(title: "Deep", page: 1, level: 99),
            ], language: "xx")
            XCTAssertEqual(words(c.text()).count, words(story).count * 2)
        }
        for odd in ["\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467} went home.", "\u{5E9}\u{5DC}\u{5D5}\u{5DD} \u{5E2}\u{5D5}\u{5DC}\u{5DD}.", "\u{65E5}\u{672C}\u{8A9E}\u{306E}\u{672C}\u{3002}", "e\u{301}te\u{301} is over.", "a\u{2028}b\u{2029}c", String(repeating: "x", count: 50_000), "# no heading\n- 5 degrees"] {
            let c = clean([odd, odd + "!"])
            XCTAssertFalse(c.text().isEmpty)
            XCTAssertTrue(c.summary.isEmpty, odd.prefix(20) + "")
        }
    }

    /// What the app does with every text before it is stored must not change it: places count on that.
    func testTextIsTidy() {
        let c = PDFTextCleaner.cleanup(pages: wholeBook(sizes: true).pages)
        let t = c.text()
        XCTAssertEqual(t, t.trimmingCharacters(in: .whitespacesAndNewlines))
        for bad in ["\r", "\u{0}", "\u{FEFF}", "\n\n\n", " \n", "  "] { XCTAssertFalse(t.contains(bad), bad.debugDescription) }
    }

    /// Pages put together at random: no crash, and with everything put back every word of the file is there.
    func testRandomPages() {
        var random = SplitMix64(seed: 5)
        var book = MadeUpBook(seed: 5)
        let odd = ["12", "xiv", "Contents", "References", "Index", "Chapter 3", "The Long Way Home", "[1] Writer, A. (1999). Rain. Journal of Rest, 2, 3.", "Copyright \u{A9} 2001 Ada", "ISBN 978-0-00-000000-2", "All rights reserved.",
                   "1 See page 4.", "* A note.", "\u{2022} bread", "Preface . . . . . 7", "river, 3, 17", "Also by Ada Writer", "", "NOTES", "3.2 The Road 45", "\u{FFFC}", "# #", "- 4 -", "Page 3 of 9"]
        for round in 0..<150 {
            var pages: [PDFPageText] = []
            for p in 0..<Int.random(in: 1...12, using: &random) {
                var lines: [String] = []
                for _ in 0..<Int.random(in: 0...9, using: &random) { lines += Bool.random(using: &random) ? [odd.randomElement(using: &random)!] : book.paragraph(sentences: Int.random(in: 1...3, using: &random)) }
                if Bool.random(using: &random) { lines.append("\(p + 1)") }
                let sizes: [Double]? = Bool.random(using: &random) ? lines.map { _ in [9, 11, 11, 11, 18].randomElement(using: &random)! } : nil
                pages.append(PDFPageText(text: lines.joined(separator: "\n"), lineSizes: sizes))
            }
            var c = PDFTextCleaner.cleanup(pages: pages, outline: [PDFOutlineItem(title: "Chapter 3", page: 1, level: 1)])
            let short = c
            c.putBack = Set(LeftOutReason.allCases)
            func letters(_ s: String) -> [Character] { s.filter { $0.isLetter || $0.isNumber }.sorted() }
            XCTAssertEqual(letters(c.text()), letters(pages.map(\.text).joined(separator: "\n")), "round \(round)")
            let total = words(short.text()).count
            for w in [0, total / 2, total] { XCTAssertTrue((0..<max(1, words(c.text()).count)).contains(short.place(w, movingTo: c))) }
        }
    }

    func testSpeedOf500Pages() {
        var book = MadeUpBook()
        let story = book.lines(2200)
        let pages = Array(MadeUpBook.pages(story, perPage: 32, from: 1, head: { [$0 % 2 == 0 ? "\($0) The Long Way Home" : "The River \($0)"] }).prefix(500))
        XCTAssertEqual(pages.count, 500)
        let input = pages.map { p in PDFPageText(text: p, lineSizes: p.split(separator: "\n").map { _ in 11 }) }
        let start = Date()
        let c = PDFTextCleaner.cleanup(pages: input)
        let seconds = Date().timeIntervalSince(start)
        print("500 pages, \(pages.reduce(0) { $0 + $1.utf8.count }) bytes: \(String(format: "%.2f", seconds)) s")
        XCTAssertEqual(reasons(c), [.pageFurniture])
        XCTAssertLessThan(seconds, 20)
    }
}
