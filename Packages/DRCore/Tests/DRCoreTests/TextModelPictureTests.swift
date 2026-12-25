import XCTest
@testable import DRCore

/// Heading levels, pictures and titles, and the quick ways through a long text.
final class TextModelPictureTests: XCTestCase {
    private let mark = TextModel.pictureWord

    // MARK: Levels

    func testLevelsComeFromTheMarks() {
        let text = "# One\n## Two\n### Three\n#### Four\n##### Five\n###### Six\n####### Seven\n\ntext"
        for markdown in [false, true] {
            let blocks = TextModel.blocks(from: text, markdown: markdown)
            XCTAssertEqual(blocks.map(\.level), [1, 2, 3, 4, 5, 6, 0, 0])
            XCTAssertEqual(blocks.map(\.heading), [true, true, true, true, true, true, false, false])
        }
    }

    func testOldCallsAndAbsurdLevels() {
        XCTAssertEqual(Block(heading: true, start: 0, words: ["A"]).level, 1)
        XCTAssertEqual(Block(heading: false, start: 0, words: ["A"]).level, 0)
        XCTAssertEqual(Block(heading: false, level: 3, start: 0, words: ["A"]).level, 0, "a paragraph has no level")
        XCTAssertEqual(Block(heading: true, level: 0, start: 0, words: ["A"]).level, 1)
        XCTAssertEqual(Block(heading: true, level: -5, start: 0, words: ["A"]).level, 1)
        XCTAssertEqual(Block(heading: true, level: 99, start: 0, words: ["A"]).level, 6)
    }

    func testLevelsDoNotChangeWordsOrDrawnText() {
        let a = TextModel.blocks(from: "# One two\n\nthree four\n\n#### Five", markdown: false)
        let r = TextModel.render(a, words: 0..<5)
        XCTAssertEqual(r.string, "One two\nthree four\nFive")
        XCTAssertEqual(r.headingWords, [0, 1, 4])
    }

    // MARK: Pictures

    func testAPictureIsAParagraphWithOnlyTheMark() {
        let text = "# The boat\n\nA boy.\n\n\(mark)\n\nThe \(mark) boat\(mark)\n\n\(mark)\(mark)\n\n  \(mark)  \n\nend"
        for markdown in [false, true] {
            let blocks = TextModel.blocks(from: text, markdown: markdown)
            XCTAssertEqual(blocks.map(\.isPicture), [false, false, true, false, false, true, false])
            XCTAssertEqual(TextModel.pictureWords(blocks), [4, 9])
            XCTAssertEqual(TextModel.wordCount(blocks), 11)
            XCTAssertEqual(TextModel.readableWordCount(blocks), 9)
            for w in TextModel.pictureWords(blocks) {
                XCTAssertEqual(TextModel.render(blocks, words: w..<(w + 1)).string, mark)
            }
        }
        XCTAssertEqual(TextModel.pictureWords([]), [])
        XCTAssertEqual(TextModel.readableWordCount([]), 0)
        XCTAssertFalse(Block(heading: false, start: 0, words: []).isPicture)
    }

    // MARK: Titles

    func testATitleSkipsALeadingPicture() {
        XCTAssertEqual(TextModel.title(from: "\(mark)\n\nThe red boat\n\nA boy.", filename: nil), "The red boat")
        XCTAssertEqual(TextModel.title(from: "# \(mark)\n\n \(mark) \n\n# The red boat", filename: nil), "The red boat")
        XCTAssertEqual(TextModel.title(from: "\(mark)The\(mark)boat\(mark)", filename: nil), "The boat")
        XCTAssertEqual(TextModel.title(from: "\(mark)\n\n\(mark)", filename: nil), "Untitled")
        XCTAssertEqual(TextModel.title(from: "\(mark)\n\nText", filename: "My book.epub"), "My book")
        XCTAssertEqual(TextModel.title(from: "## Two ##\n\ntext", filename: nil), "Two")
    }

    // MARK: Quick ways

    /// The quick ways trust `isSettled`. Everything it claims is checked here for every character there is.
    func testSettledCharactersReallyNeverChange() {
        var settled = 0
        var joinsBefore = Set<UInt32>()
        for v in UInt32(0x80)..<0x30000 {
            guard let u = Unicode.Scalar(v) else { continue }
            let parts = Array(String(u).decomposedStringWithCanonicalMapping.unicodeScalars)
            if parts.count > 1 { for p in parts.dropFirst() { joinsBefore.insert(p.value) } }
            guard TextModel.isSettled(v) else { continue }
            settled += 1
            XCTAssertEqual(Array(String(u).precomposedStringWithCanonicalMapping.unicodeScalars), [u], String(v, radix: 16))
            XCTAssertEqual(u.properties.canonicalCombiningClass, .notReordered, String(v, radix: 16))
            XCTAssertFalse(u.properties.isWhitespace, String(v, radix: 16))
            XCTAssertFalse(u.properties.isGraphemeExtend, String(v, radix: 16))
            XCTAssertEqual(("a" + String(u)).count, 2, "\(String(v, radix: 16)) joins the character before it")
        }
        XCTAssertGreaterThan(settled, 30_000)
        XCTAssertTrue(joinsBefore.contains(0x301))
        XCTAssertEqual(joinsBefore.filter(TextModel.isSettled), [], "these can be composed with the letter before them")
        for v in [0x85, 0xA0, 0xAD, 0x301, 0x1161, 0x11A8, 0x2028, 0x200B, 0x200D, 0x202F, 0x205F, 0x212B, 0x3000, 0x3099, 0xFEFF, 0xFF9E] as [UInt32] {
            XCTAssertFalse(TextModel.isSettled(v), String(v, radix: 16))
        }
    }

    /// The same words whether a paragraph takes the quick way or, because of one no-break space at its end, the exact one.
    func testQuickAndExactWordsAgree() {
        let lines = ["Plain words, and more.", "  indented\ttabs ", "Café “quoted” l’été…", "猫は\u{3042}。 ねこ", "Все счастливые семьи", "a\u{301} \u{301}b", "* * *"]
        for a in lines {
            for b in lines {
                let quick = TextModel.blocks(from: a + "\n" + b, markdown: false).flatMap(\.words)
                let exact = TextModel.blocks(from: a + "\n" + b + " x\u{A0}y", markdown: false).flatMap(\.words)
                XCTAssertEqual(quick + ["x", "y"], exact, "\(a) | \(b)")
            }
        }
    }

    func testABookOf5MBIsCutQuickly() {
        let page = Samples.all[0].text + "\n\n# Heading\n\n“Café,” said l’enfant.\n\n"
        let text = String(repeating: page, count: 5_000_000 / page.utf8.count + 1)
        let started = Date()
        let blocks = TextModel.blocks(from: text, markdown: false)
        // About 0.05 s in the app. This limit is for the slow test build on a busy machine; the exact rules alone need far more.
        XCTAssertLessThan(Date().timeIntervalSince(started), 12)
        XCTAssertGreaterThan(TextModel.wordCount(blocks), 700_000)
    }
}
