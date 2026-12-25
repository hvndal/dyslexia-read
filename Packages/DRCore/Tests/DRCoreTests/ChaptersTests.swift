import XCTest
@testable import DRCore

final class ChaptersTests: XCTestCase {
    private func words(_ n: Int) -> String { Array(repeating: "word", count: n).joined(separator: " ") }
    private func list(_ parts: [String]) -> [Chapter] {
        Chapters.list(TextModel.blocks(from: parts.joined(separator: "\n\n"), markdown: false))
    }
    private func titles(_ parts: [String]) -> [String] { list(parts).map(\.title) }

    // MARK: Real books

    func testABookWithTitleAuthorNumbersAndNames() {
        let parts = ["# The Wonderful Wizard of Oz", "by L. Frank Baum", "## Chapter I", "### The Cyclone", words(900),
                     "## Chapter II", "### The Council with the Munchkins", words(800), "## Chapter III", "### How Dorothy saved the Scarecrow", words(700)]
        let blocks = TextModel.blocks(from: parts.joined(separator: "\n\n"), markdown: false)
        let chapters = Chapters.list(blocks)
        XCTAssertEqual(chapters.map(\.title), ["Chapter I. The Cyclone", "Chapter II. The Council with the Munchkins", "Chapter III. How Dorothy saved the Scarecrow"])
        XCTAssertEqual(chapters.map(\.index), [0, 1, 2])
        XCTAssertEqual(chapters.map(\.id), [0, 1, 2])
        // From its heading to the next heading, and the last one to the end.
        XCTAssertEqual(chapters[0].words.lowerBound, blocks[2].start)
        XCTAssertEqual(chapters[1].words, blocks[5].start..<blocks[8].start)
        XCTAssertEqual(chapters[2].words.upperBound, TextModel.wordCount(blocks))
    }

    func testABookWithOnlyOneLevelOfHeadings() {
        XCTAssertEqual(titles(["# The Wonderful Wizard of Oz", "by L. Frank Baum", "# Chapter I", "# The Cyclone", words(900),
                               "# Chapter II", "# The Council", words(800)]), ["Chapter I. The Cyclone", "Chapter II. The Council"])
        XCTAssertEqual(titles(["# The Wonderful Wizard of Oz", "# Chapter I", "# The Cyclone", words(900), "# Chapter II", "# The Council", words(800)]),
                       ["Chapter I. The Cyclone", "Chapter II. The Council"], "the title stands right above the first chapter")
        XCTAssertEqual(titles(["# Down the Rabbit-Hole", words(300), "# The Pool of Tears", words(250), "# A Caucus-Race", words(280)]),
                       ["Down the Rabbit-Hole", "The Pool of Tears", "A Caucus-Race"], "names without numbers")
        XCTAssertEqual(titles(["# I", words(300), "# II", words(250), "# III.", words(280)]), ["I", "II", "III."])
    }

    func testNotesAtTheEndDoNotHideTheChapters() {
        let chapters = (1...12).flatMap { ["## Chapter \($0)", words(400)] }
        XCTAssertEqual(titles(["# The Secret Garden", "Frances Hodgson Burnett"] + chapters + ["# Notes", words(120)]),
                       (1...12).map { "Chapter \($0)" } + ["Notes"])
    }

    func testAForewordIsAChapterAndSoAreManyWordsBeforeTheFirstHeading() {
        XCTAssertEqual(titles(["# Foreword", words(300), "# One", words(900), "# Two", words(900)]), ["Foreword", "One", "Two"])
        let parts = [words(51), "# One", words(100), "# Two", words(100)]
        XCTAssertEqual(titles(parts), ["", "One", "Two"])
        XCTAssertEqual(list(parts)[0].words, 0..<51)
        XCTAssertEqual(titles([words(50), "# One", words(100), "# Two", words(100)]), ["One", "Two"], "50 words are a title page")
        XCTAssertEqual(titles(["# My Life", words(200), "## One", words(500), "## Two", words(500)]), ["My Life", "One", "Two"])
    }

    func testPartsOfABookLeadToTheirChapters() {
        var parts = ["# Treasure Island", "Robert Louis Stevenson"]
        for p in 1...3 {
            parts.append("# PART \(p): THE SEA")
            for c in 1...4 { parts += ["## \(c). A chapter", words(1_500)] }
        }
        XCTAssertEqual(titles(parts).count, 12)
        XCTAssertEqual(titles(parts)[0], "PART 1: THE SEA. 1. A chapter")
        XCTAssertEqual(titles(parts)[1], "2. A chapter")
        // Short sections inside parts are not chapters.
        let sections = (1...3).flatMap { p in ["# Part \(p)"] + (1...4).flatMap { ["## Section \($0)", words(60)] } }
        XCTAssertEqual(titles(sections).count, 3)
        // Very long chapters without the word "part" are divided too.
        let long = (1...2).flatMap { p in ["# Book of summer \(p)"] + (1...6).flatMap { ["## Day \($0)", words(4_000)] } }
        XCTAssertEqual(titles(long).count, 12)
    }

    func testAListOfContentsIsNotAChapterTitle() {
        let names = (1...20).map { "Story number \($0)" }
        let parts = ["# Tales", "# Contents"] + names.map { "# \($0)" } + names.flatMap { ["# \($0)", words(300)] }
        let got = titles(parts)
        XCTAssertEqual(got.count, 20)
        XCTAssertEqual(got[0], "Story number 1")
        XCTAssertEqual(got[19], "Story number 20")
    }

    /// The contents list the names with a page number, and an illustrated book shows each name on a page of its own first.
    func testANameThatIsRepeatedIsOneChapter() {
        let stories = ["The Happy Prince", "The Nightingale and the Rose", "The Selfish Giant"]
        let contents = stories.enumerated().flatMap { ["# \($1)", "page \($0 + 7)"] }
        let book = stories.flatMap { ["# \($0)", "He was very lonely", "# \($0.uppercased())", words(900)] }
        let got = list(["# Contents"] + contents + book)
        XCTAssertEqual(got.map(\.title), stories)
        XCTAssertEqual(got[1].words.count, got[2].words.count + 4, "from the page with the picture to the next one")
        // Numbers come again in every part.
        let parts = (1...2).flatMap { p in ["# Part \(p)"] + (1...3).flatMap { ["# \($0)", words(40)] } }
        XCTAssertEqual(titles(parts), ["Part 1. 1", "2", "3", "Part 2. 1", "2", "3"])
    }

    /// Books count adventures, letters and days too, in every language.
    func testTheWordABookCountsWith() {
        XCTAssertEqual(titles(["# Adventures of Sherlock Holmes", "# Adventure I A SCANDAL IN BOHEMIA", "## I", words(900), "## II", words(700),
                               "# Adventure II THE RED-HEADED LEAGUE", words(950), "# Adventure III A CASE OF IDENTITY", words(800)]),
                       ["Adventure I A SCANDAL IN BOHEMIA", "Adventure II THE RED-HEADED LEAGUE", "Adventure III A CASE OF IDENTITY"])
        XCTAssertEqual(titles(["# A Scandal in Bohemia", "# I", words(900), "# II", words(700)]), ["A Scandal in Bohemia. I", "II"], "a number alone does not push the name away")
        XCTAssertEqual(titles(["# The Wonderful Wizard of Oz", "# I", "# The Cyclone", words(900), "# II", "# The Council", words(700)]), ["I. The Cyclone", "II. The Council"])
        XCTAssertEqual(titles(["# Listy", "# List 1", words(200), "# List 2", words(200)]), ["List 1", "List 2"])
        XCTAssertEqual(titles(["# Henry V", "# The King", words(200), "# The Field", words(200)]), ["Henry V. The King", "The Field"], "one number counts nothing")
    }

    func testTheTitleOfTheBookIsNotPartOfAChapter() {
        XCTAssertEqual(titles(["# The Aesop for Children", "with pictures", "# THE AESOP FOR CHILDREN", "# By Milo Winter", "Chicago", "# The Aesop for children", "# The Wolf and the Kid", words(300),
                               "# The Tortoise and the Ducks", words(290), "# Belling the Cat", words(200)]),
                       ["The Wolf and the Kid", "The Tortoise and the Ducks", "Belling the Cat"])
    }

    func testPartsAndSectionNumbersInTitles() {
        XCTAssertEqual(titles(["# BOOK I", "# THE TWO LADS", "a line under a picture", "## CHAPTER I", "## IN THE FEN", words(400), "## CHAPTER II", "### I", words(300),
                               "# BOOK II", "## CHAPTER I", "## THE SHIELD", words(400), "## CHAPTER II", words(300)]),
                       ["BOOK I. THE TWO LADS. CHAPTER I. IN THE FEN", "CHAPTER II", "BOOK II. CHAPTER I. THE SHIELD", "CHAPTER II"])
    }

    func testALineBetweenNumberAndNameSeparatesNothing() {
        let line = "Marley's face in the knocker"
        XCTAssertEqual(titles(["# A Christmas Carol", "# Preface", words(70), "# STAVE ONE", line, "# MARLEY'S GHOST", words(900), "# STAVE TWO", line, "# THE FIRST OF THE THREE SPIRITS", words(800)]),
                       ["A Christmas Carol. Preface", "STAVE ONE. MARLEY'S GHOST", "STAVE TWO. THE FIRST OF THE THREE SPIRITS"])
        XCTAssertEqual(titles(["# I.", words(9), "# II.", words(8), "# III.", words(9)]), ["I.", "II.", "III."], "short verses with numbers only")
        XCTAssertEqual(titles(["# Preface", words(100), "# Norway", "# Chapter I", "# The Land of the Vikings", words(900), "# Chapter II", "# Modern Norway", words(900)]),
                       ["Preface", "Chapter I. The Land of the Vikings", "Chapter II. Modern Norway"], "the title of the book again")
    }

    func testAPictureBetweenNumberAndNameSeparatesNothing() {
        let p = TextModel.pictureWord
        XCTAssertEqual(titles([p, "# Chapter 1", p, "# The boat", words(90), "# Chapter 2", "# \(p)", "# The shore", p, words(90)]),
                       ["Chapter 1. The boat", "Chapter 2. The shore"])
        XCTAssertEqual(titles(["# One \(p) two", words(90), "# Three", words(90)]), ["One two", "Three"])
    }

    func testTitlesAreJoinedAsAPersonWouldWriteThem() {
        func one(_ a: String, _ b: String) -> String { titles(["# \(a)", "# \(b)", words(80), "# Last", words(80)])[0] }
        XCTAssertEqual(one("Chapter 1", "The Cyclone"), "Chapter 1. The Cyclone")
        XCTAssertEqual(one("CHAPTER I.", "Down the Rabbit-Hole"), "CHAPTER I. Down the Rabbit-Hole")
        XCTAssertEqual(one("Chapter 1:", "The Cyclone"), "Chapter 1: The Cyclone")
        XCTAssertEqual(one("Where am I?", "The Cyclone"), "Where am I? The Cyclone")
        XCTAssertEqual(one("第一章", "旋风"), "第一章 旋风")
        XCTAssertEqual(one("Chapter 1", "Chapter 1"), "Chapter 1", "the same words twice are said once")
        XCTAssertLessThanOrEqual(one("Chapter 1", words(200)).count, 100)
    }

    // MARK: Edges

    func testFewerThanTwoHeadingsGiveNothing() {
        XCTAssertEqual(Chapters.list([]), [])
        XCTAssertEqual(titles(["one"]), [])
        XCTAssertEqual(titles([words(500)]), [])
        XCTAssertEqual(titles(["# Only one", words(500)]), [])
        XCTAssertEqual(titles([words(80), "# Only one", words(500)]), [])
        XCTAssertEqual(titles(["# A title", "# With a second line", words(500)]), [])
        XCTAssertEqual(titles(["# * * *", words(100), "# ---", words(100), "# \(TextModel.pictureWord)", words(100)]), [], "headings without a letter name nothing")
        XCTAssertEqual(titles(["# The title", "by somebody", "# Chapter one", words(500)]), [], "a title page and one chapter")
    }

    func testHeadingsWithoutAnyTextGiveNothingAndDoNotGrow() {
        XCTAssertEqual(titles((1...500).map { "# Heading \($0)" }), [])
    }

    func testFiveHundredChapters() {
        let parts = (1...500).flatMap { ["## Chapter \($0)", words(20 + $0 % 7)] }
        let blocks = TextModel.blocks(from: parts.joined(separator: "\n\n"), markdown: false)
        let started = Date()
        let chapters = Chapters.list(blocks)
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
        XCTAssertEqual(chapters.count, 500)
        XCTAssertEqual(chapters.map(\.index), Array(0..<500))
        XCTAssertEqual(chapters[499].title, "Chapter 500")
    }

    /// "Tom" is also the word for a volume, "Del" the word for a part.
    func testNamesThatLookLikeNumbersOfABook() {
        XCTAssertEqual(titles(["# Tom Sawyer", "# Chapter I", "# Tom Plays, Fights and Hides", words(900), "# Chapter II", "# The Glorious Whitewasher", words(800)]),
                       ["Chapter I. Tom Plays, Fights and Hides", "Chapter II. The Glorious Whitewasher"])
        XCTAssertEqual(titles(["# Tom Sawyer", words(20)] + (1...3).flatMap { ["## Day \($0)", words(300)] }), ["Day 1", "Day 2", "Day 3"])
        let volumes = (1...3).flatMap { v in ["# Tom \(["I", "II", "III"][v - 1])"] + (1...4).flatMap { ["## Rozdział \($0)", words(400)] } }
        XCTAssertEqual(titles(volumes).count, 12)
    }

    func testDifferentLevelsThatComeOnceAllCount() {
        XCTAssertEqual(titles(["# One", words(200), "## Two", words(200), "### Three", words(200)]), ["One", "Two", "Three"])
    }

    func testHugeNumberOfHeadingsStaysQuick() {
        let blocks = (0..<60_000).map { Block(heading: $0 % 2 == 0, level: 1 + $0 % 6, start: $0, words: ["w\($0)"]) }
        let started = Date()
        XCTAssertGreaterThan(Chapters.list(blocks).count, 1_000)
        XCTAssertLessThan(Date().timeIntervalSince(started), 8)
    }

    /// Whatever the headings are like, chapters lie side by side up to the end, in order, and begin where a heading begins.
    func testChaptersAlwaysJoinUp() {
        var seed: UInt64 = 11
        func random(_ n: Int) -> Int { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return Int(seed % UInt64(n)) }
        for _ in 0..<400 {
            var parts: [String] = []
            for i in 0..<(1 + random(24)) {
                switch random(5) {
                case 0, 1: parts.append(String(repeating: "#", count: 1 + random(6)) + " " + ["Chapter \(i)", "Part \(i)", "* *", "Name \(i)", "IV."][random(5)])
                case 2: parts.append(TextModel.pictureWord)
                default: parts.append(words(1 + random(140)))
                }
            }
            let blocks = TextModel.blocks(from: parts.joined(separator: "\n\n"), markdown: false)
            let total = TextModel.wordCount(blocks), starts = Set(blocks.filter(\.heading).map(\.start))
            let chapters = Chapters.list(blocks)
            guard let first = chapters.first else { continue }
            XCTAssertGreaterThanOrEqual(chapters.count, 2)
            XCTAssertEqual(chapters.last?.words.upperBound, total)
            XCTAssertEqual(chapters.map(\.index), Array(chapters.indices))
            for (a, b) in zip(chapters, chapters.dropFirst()) { XCTAssertEqual(a.words.upperBound, b.words.lowerBound) }
            for c in chapters {
                XCTAssertFalse(c.words.isEmpty)
                XCTAssertTrue(c.title.isEmpty ? c == first && c.words.lowerBound == 0 : starts.contains(c.words.lowerBound), "\(parts)")
            }
            for w in 0..<total {
                let c = Chapters.current(chapters, at: w)
                XCTAssertTrue(c.map { $0.words.contains(w) || ($0 == first && w < first.words.lowerBound) } ?? false)
            }
        }
    }

    func testCurrentAtTheEdges() {
        let c = [Chapter(index: 0, title: "a", words: 5..<20), Chapter(index: 1, title: "b", words: 20..<30)]
        XCTAssertNil(Chapters.current([], at: 0))
        XCTAssertEqual(Chapters.current(c, at: -9)?.title, "a")
        XCTAssertEqual(Chapters.current(c, at: 0)?.title, "a", "the title page belongs to the first chapter")
        XCTAssertEqual(Chapters.current(c, at: 19)?.title, "a")
        XCTAssertEqual(Chapters.current(c, at: 20)?.title, "b")
        XCTAssertEqual(Chapters.current(c, at: .max)?.title, "b")
    }

    func testNumbers() {
        for t in ["Chapter One", "CHAPTER THE FIRST", "Kapitel 3", "Rozdział IV", "3. Kapitel", "Erstes Kapitel", "12", "IV.", "XII", "I", "第三章 旋风", "7:", "XLIX. The end", "CXII"] {
            XCTAssertTrue(Chapters.isNumbered(t), t)
        }
        for t in ["The Cyclone", "I am here", "Mild weather", "1984 was long ago", "Civil war", "", "—", "Lagom", "Vi bor här", "Livid", "IIII", "Mix", "I"  + " am"] {
            XCTAssertFalse(Chapters.isNumbered(t), t)
        }
    }
}
