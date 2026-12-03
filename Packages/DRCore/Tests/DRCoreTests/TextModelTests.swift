import XCTest
@testable import DRCore

final class TextModelTests: XCTestCase {
    private func words(_ blocks: [Block]) -> [[String]] { blocks.map(\.words) }

    // MARK: Parsing

    func testSoftWrapsAreJoinedAndBlankLinesSeparateParagraphs() {
        let b = TextModel.blocks(from: "The quick brown\nfox jumps over\n\nSecond paragraph here.", markdown: false)
        XCTAssertEqual(words(b), [["The", "quick", "brown", "fox", "jumps", "over"], ["Second", "paragraph", "here."]])
        XCTAssertEqual(b.map(\.start), [0, 6])
        XCTAssertEqual(b.map(\.heading), [false, false])
    }

    func testHeadingsAreOwnBlocksEvenWithoutABlankLine() {
        let b = TextModel.blocks(from: "## Title\nBody line one\ncontinues here.\n\n### Sub\n\nMore", markdown: true)
        XCTAssertEqual(words(b), [["Title"], ["Body", "line", "one", "continues", "here."], ["Sub"], ["More"]])
        XCTAssertEqual(b.map(\.heading), [true, false, true, false])
        XCTAssertEqual(b.map(\.start), [0, 1, 6, 7])
    }

    func testHeadingsAreRecognisedInPlainTextToo() {
        let b = TextModel.blocks(from: "# One\ntext", markdown: false)
        XCTAssertEqual(words(b), [["One"], ["text"]])
        XCTAssertTrue(b[0].heading)
    }

    func testHashesThatAreNotHeadings() {
        XCTAssertEqual(words(TextModel.blocks(from: "#hashtag stays", markdown: true)), [["#hashtag", "stays"]])
        XCTAssertEqual(words(TextModel.blocks(from: "#1 priority", markdown: true)), [["#1", "priority"]])
        XCTAssertEqual(words(TextModel.blocks(from: "####### seven", markdown: true)), [["#######", "seven"]])
        XCTAssertTrue(TextModel.blocks(from: "#\n##   \n", markdown: true).isEmpty)
    }

    func testClosingHashesAreDropped() {
        XCTAssertEqual(words(TextModel.blocks(from: "## Title ##", markdown: true)), [["Title"]])
    }

    func testBulletsBecomeSeparateBlocksWithoutTheMarker() {
        let b = TextModel.blocks(from: "- one\n- two words\n* three\n• four", markdown: false)
        XCTAssertEqual(words(b), [["one"], ["two", "words"], ["three"], ["four"]])
    }

    func testNumberedItemsSplitOnlyInMarkdown() {
        XCTAssertEqual(words(TextModel.blocks(from: "1. first\n2. second", markdown: true)), [["1.", "first"], ["2.", "second"]])
        XCTAssertEqual(words(TextModel.blocks(from: "1. first\n2. second", markdown: false)), [["1.", "first", "2.", "second"]])
    }

    func testInlineMarkdownIsStripped() {
        let raw = "This is **bold**, *italic*, _also italic_, `code`, and [a link](http://x.com/a_b) plus ![alt text](img.png)."
        let b = TextModel.blocks(from: raw, markdown: true)
        XCTAssertEqual(words(b), [["This", "is", "bold,", "italic,", "also", "italic,", "code,", "and", "a", "link", "plus", "alt", "text."]])
    }

    func testPlainTextKeepsItsSymbols() {
        XCTAssertEqual(words(TextModel.blocks(from: "a **b** c", markdown: false)), [["a", "**b**", "c"]])
    }

    func testUnderscoresInsideWordsSurviveMarkdown() {
        let b = TextModel.blocks(from: "use my_var_name and other_var here", markdown: true)
        XCTAssertEqual(words(b), [["use", "my_var_name", "and", "other_var", "here"]])
    }

    func testStrayAsterisksInMathSurvive() {
        XCTAssertEqual(words(TextModel.blocks(from: "5 * 3 = 15", markdown: true)), [["5", "*", "3", "=", "15"]])
    }

    func testEmphasisCanSpanASoftWrap() {
        let b = TextModel.blocks(from: "this is *very\nimportant* stuff", markdown: true)
        XCTAssertEqual(words(b), [["this", "is", "very", "important", "stuff"]])
    }

    func testQuotesRulesAndFences() {
        XCTAssertEqual(words(TextModel.blocks(from: "> quoted text\n> more\n\n---\n\nafter", markdown: true)),
                       [["quoted", "text", "more"], ["after"]])
        XCTAssertEqual(words(TextModel.blocks(from: "```swift\nlet x = 1\n```\nafter", markdown: true)),
                       [["let", "x", "=", "1"], ["after"]])
    }

    func testBackslashEscapes() {
        XCTAssertEqual(words(TextModel.blocks(from: #"Price \* 2"#, markdown: true)), [["Price", "*", "2"]])
    }

    func testLineEndingsAndOddWhitespace() {
        XCTAssertEqual(words(TextModel.blocks(from: "a b\r\nc d\r\n\r\ne", markdown: false)), [["a", "b", "c", "d"], ["e"]])
        XCTAssertEqual(words(TextModel.blocks(from: "a\rb\r\rc", markdown: false)), [["a", "b"], ["c"]])
        XCTAssertEqual(words(TextModel.blocks(from: "a\u{2028}b", markdown: false)), [["a", "b"]])
        XCTAssertEqual(words(TextModel.blocks(from: "a\u{00A0}b\tc", markdown: false)), [["a", "b", "c"]])
        XCTAssertEqual(words(TextModel.blocks(from: "\u{FEFF}Hello", markdown: false)), [["Hello"]])
    }

    func testEmptyAndWhitespaceOnlyInput() {
        XCTAssertTrue(TextModel.blocks(from: "", markdown: false).isEmpty)
        XCTAssertTrue(TextModel.blocks(from: "  \n\t\n  ", markdown: true).isEmpty)
        XCTAssertEqual(TextModel.wordCount([]), 0)
    }

    func testStartsAreContiguousAndWordCountAddsUp() {
        let raw = "One two three\n\n## Head here\n\nfour five\nsix\n\n- seven\n- eight nine"
        let b = TextModel.blocks(from: raw, markdown: true)
        var expected = 0
        for block in b {
            XCTAssertEqual(block.start, expected)
            expected += block.words.count
        }
        XCTAssertEqual(TextModel.wordCount(b), 11)
        XCTAssertEqual(expected, 11)
    }

    func testWindowSize() {
        XCTAssertEqual(TextModel.windowSize, 2500)
    }

    // MARK: Title

    func testTitleFromFilename() {
        XCTAssertEqual(TextModel.title(from: "x", filename: "my-great_notes.txt"), "my great notes")
        XCTAssertEqual(TextModel.title(from: "x", filename: "/a/b/Report 2026.md"), "Report 2026")
        XCTAssertEqual(TextModel.title(from: "x", filename: "archive.tar.gz"), "archive.tar")
    }

    func testTitleFromFirstLine() {
        XCTAssertEqual(TextModel.title(from: "# Chapter One\nText", filename: nil), "Chapter One")
        XCTAssertEqual(TextModel.title(from: "\n\n  Hello   world  \nmore", filename: nil), "Hello world")
        XCTAssertEqual(TextModel.title(from: "Body", filename: ".txt"), "Body")
        XCTAssertEqual(TextModel.title(from: "Body", filename: "   "), "Body")
    }

    func testEmptyTitleIsUntitled() {
        XCTAssertEqual(TextModel.title(from: "", filename: nil), "Untitled")
        XCTAssertEqual(TextModel.title(from: " \n \n", filename: nil), "Untitled")
        XCTAssertEqual(TextModel.title(from: "#\n", filename: nil), "Untitled")
    }

    func testLongTitleIsCutAtAWordWithAnEllipsis() {
        let raw = (1...40).map { "word\($0)" }.joined(separator: " ")
        let t = TextModel.title(from: raw, filename: nil)
        XCTAssertLessThanOrEqual(t.count, 80)
        XCTAssertTrue(t.hasSuffix("…"))
        let stem = String(t.dropLast())
        XCTAssertTrue(raw.hasPrefix(stem))
        let next = raw[raw.index(raw.startIndex, offsetBy: stem.count)]
        XCTAssertEqual(next, " ", "cut should fall between words")
    }

    // MARK: Render

    private var fixture: [Block] {
        [Block(heading: true, start: 0, words: ["Chapter", "One"]),
         Block(heading: false, start: 2, words: ["Hello", "world.", "Bye"]),
         Block(heading: false, start: 5, words: ["Last", "one"])]
    }

    func testRenderWholeText() {
        let r = TextModel.render(fixture, words: 0..<7)
        XCTAssertEqual(r.string, "Chapter One\nHello world. Bye\nLast one")
        XCTAssertEqual(r.firstWord, 0)
        XCTAssertEqual(r.wordRanges.count, 7)
        XCTAssertEqual(r.headingWords, [0, 1])
        XCTAssertEqual(r.blockStartWords, [0, 2, 5])
    }

    func testRenderMayStartMidParagraph() {
        let r = TextModel.render(fixture, words: 3..<6)
        XCTAssertEqual(r.string, "world. Bye\nLast")
        XCTAssertEqual(r.firstWord, 3)
        XCTAssertTrue(r.headingWords.isEmpty)
        XCTAssertEqual(r.blockStartWords, [5], "a page that starts mid-paragraph does not list its first word")
        XCTAssertEqual(r.wordRanges, [0..<6, 7..<10, 11..<15])
    }

    func testRenderStartingExactlyAtAParagraph() {
        let r = TextModel.render(fixture, words: 2..<5)
        XCTAssertEqual(r.string, "Hello world. Bye")
        XCTAssertEqual(r.blockStartWords, [2])
    }

    func testRenderOnlyPartOfAHeading() {
        let r = TextModel.render(fixture, words: 1..<3)
        XCTAssertEqual(r.string, "One\nHello")
        XCTAssertEqual(r.headingWords, [1])
        XCTAssertEqual(r.blockStartWords, [2])
    }

    func testRenderClampsRanges() {
        let all = TextModel.render(fixture, words: 0..<7)
        let wide = TextModel.render(fixture, words: -5..<100)
        XCTAssertEqual(wide.string, all.string)
        XCTAssertEqual(wide.firstWord, 0)
        let past = TextModel.render(fixture, words: 100..<200)
        XCTAssertEqual(past.string, "")
        XCTAssertEqual(past.firstWord, 7)
        XCTAssertTrue(past.wordRanges.isEmpty)
        let empty = TextModel.render(fixture, words: 4..<4)
        XCTAssertEqual(empty.string, "")
        XCTAssertEqual(empty.firstWord, 4)
        let tail = TextModel.render(fixture, words: 6..<50)
        XCTAssertEqual(tail.string, "one")
        XCTAssertEqual(tail.firstWord, 6)
    }

    func testRenderEmptyInputIsSafe() {
        let r = TextModel.render([], words: 0..<10)
        XCTAssertEqual(r.string, "")
        XCTAssertEqual(r.firstWord, 0)
        XCTAssertTrue(r.wordRanges.isEmpty)
        XCTAssertTrue(r.headingWords.isEmpty)
        XCTAssertTrue(r.blockStartWords.isEmpty)
        let negative = TextModel.render([], words: -4..<3)
        XCTAssertEqual(negative.firstWord, 0)
        // Blocks that hold no words at all
        let hollow = TextModel.render([Block(heading: false, start: 0, words: [])], words: 0..<5)
        XCTAssertEqual(hollow.string, "")
    }

    func testRangesAreUTF16OffsetsForAccentsEmojiQuotesAndCJK() {
        let list = ["café", "cafe\u{301}", "naïve", "😀", "👨‍👩‍👧", "日本語", "“quoted”", "𠮷野家", "don’t", "Zoë…"]
        let blocks = [Block(heading: false, start: 0, words: Array(list[0..<5])),
                      Block(heading: false, start: 5, words: Array(list[5...]))]
        let r = TextModel.render(blocks, words: 0..<list.count)
        XCTAssertEqual(r.wordRanges.count, list.count)
        for (i, w) in list.enumerated() {
            XCTAssertEqual(utf16Slice(r.string, r.wordRanges[i]), w, "word \(i)")
            XCTAssertEqual(r.wordRanges[i].count, w.utf16.count, "length \(i)")
        }
        XCTAssertEqual(r.wordRanges.last!.upperBound, r.string.utf16.count)
        XCTAssertEqual(r.wordRanges[1].count, 5)   // decomposed é is two UTF-16 units
        XCTAssertEqual(r.wordRanges[3].count, 2)   // emoji outside the BMP is a surrogate pair
        XCTAssertEqual(r.wordRanges[4].count, 8)   // family emoji: 3 people + 2 joiners
    }

    func testEveryWindowOfAParsedDocumentAgreesWithTheFullRender() {
        let raw = (0..<8).map { p in
            "Paragraph \(p) " + (0..<(5 + p * 3)).map { "w\($0)é" }.joined(separator: " ")
        }.joined(separator: "\n\n")
        let blocks = TextModel.blocks(from: "## Intro\n\n" + raw, markdown: true)
        let total = TextModel.wordCount(blocks)
        let flat = blocks.flatMap(\.words)
        XCTAssertEqual(flat.count, total)
        for lo in stride(from: 0, to: total, by: 7) {
            for len in [1, 5, 17, 200] {
                let hi = min(total, lo + len)
                let r = TextModel.render(blocks, words: lo..<hi)
                XCTAssertEqual(r.firstWord, lo)
                XCTAssertEqual(r.wordRanges.count, hi - lo)
                for i in 0..<(hi - lo) {
                    XCTAssertEqual(utf16Slice(r.string, r.wordRanges[i]), flat[lo + i])
                }
                if r.wordRanges.count > 0 {
                    XCTAssertEqual(r.wordRanges.last!.upperBound, r.string.utf16.count)
                }
                for h in r.headingWords { XCTAssertTrue((lo..<hi).contains(h)) }
                for s in r.blockStartWords { XCTAssertTrue((lo..<hi).contains(s)) }
            }
        }
    }

    func testLargeDocumentWindowIsCheapAndExact() {
        let para = (0..<100).map { "word\($0)" }.joined(separator: " ")
        let raw = Array(repeating: para, count: 600).joined(separator: "\n\n")   // 60,000 words
        let blocks = TextModel.blocks(from: raw, markdown: false)
        XCTAssertEqual(TextModel.wordCount(blocks), 60_000)
        let r = TextModel.render(blocks, words: 31_234..<(31_234 + TextModel.windowSize))
        XCTAssertEqual(r.wordRanges.count, 2500)
        XCTAssertEqual(r.firstWord, 31_234)
        XCTAssertTrue(r.string.hasPrefix("word34 "))   // 31,234 mod 100 = 34
    }
}
