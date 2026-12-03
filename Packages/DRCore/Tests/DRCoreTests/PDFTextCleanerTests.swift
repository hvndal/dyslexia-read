import XCTest
@testable import DRCore

final class PDFTextCleanerTests: XCTestCase {
    func testEmptyInput() {
        XCTAssertEqual(PDFTextCleaner.clean(pages: []), "")
        XCTAssertEqual(PDFTextCleaner.clean(pages: ["", "  \n\n "]), "")
    }

    func testHardWrappedLinesRejoin() {
        let page = "The quick brown fox jumps\nover the lazy dog and keeps\nrunning through the field."
        XCTAssertEqual(PDFTextCleaner.clean(pages: [page]),
                       "The quick brown fox jumps over the lazy dog and keeps running through the field.")
    }

    func testBlankLinesKeepParagraphBreaks() {
        let page = "First paragraph line one\nline two.\n\n\n\nSecond paragraph\nline two."
        XCTAssertEqual(PDFTextCleaner.clean(pages: [page]),
                       "First paragraph line one line two.\n\nSecond paragraph line two.")
    }

    func testSoftHyphenSplitJoinsWhenNextLineIsLowercase() {
        XCTAssertEqual(PDFTextCleaner.clean(pages: ["It was a won-\nderful day and the con-\ntinuing sun."]),
                       "It was a wonderful day and the continuing sun.")
    }

    func testHyphenKeptBeforeUppercaseOrDigit() {
        XCTAssertEqual(PDFTextCleaner.clean(pages: ["He was an Anglo-\nSaxon king."]), "He was an Anglo-Saxon king.")
        XCTAssertEqual(PDFTextCleaner.clean(pages: ["Built in a pre-\n1990 plant."]), "Built in a pre-1990 plant.")
    }

    func testDashWithSpaceIsNotAHyphenSplit() {
        XCTAssertEqual(PDFTextCleaner.clean(pages: ["Wait -\nthen go."]), "Wait - then go.")
    }

    func testSoftHyphenCharacterAtLineEnd() {
        XCTAssertEqual(PDFTextCleaner.clean(pages: ["inter\u{00AD}\nNational thing"]), "interNational thing")
    }

    func testRepeatedHeaderAndFooterRemoved() {
        let pages = (1...5).map { n in
            "My Book Title\nBody text for page \(n) starts here and\ncontinues a little.\nAuthor Name   \(n)"
        }
        let out = PDFTextCleaner.clean(pages: pages)
        XCTAssertFalse(out.contains("My Book Title"))
        XCTAssertFalse(out.contains("Author Name"))
        XCTAssertTrue(out.contains("Body text for page 3 starts here"))
        XCTAssertTrue(out.contains("page 5 starts"))
    }

    func testBarePageNumbersRemovedButBodyNumbersKept() {
        let pages = [
            "Alpha text goes on and on.\n\n1",
            "Beta text goes on and on.\nPage 2",
            "- 3 -\nGamma text goes on.\n42\nstill gamma.",
        ]
        let out = PDFTextCleaner.clean(pages: pages)
        XCTAssertFalse(out.contains("Page 2"))
        XCTAssertFalse(out.contains("- 3 -"))
        XCTAssertTrue(out.contains("Gamma text goes on. 42 still gamma."), out)
    }

    func testRomanAndOfStylePageNumbers() {
        XCTAssertTrue(PDFTextCleaner.isPageNumber("iv"))
        XCTAssertTrue(PDFTextCleaner.isPageNumber("12 of 40"))
        XCTAssertTrue(PDFTextCleaner.isPageNumber(" 7 / 9 "))
        XCTAssertTrue(PDFTextCleaner.isPageNumber("— 18 —"))
        XCTAssertFalse(PDFTextCleaner.isPageNumber("mix"))
        XCTAssertFalse(PDFTextCleaner.isPageNumber("Chapter 3"))
        XCTAssertFalse(PDFTextCleaner.isPageNumber(""))
    }

    func testRareRepeatedLineIsKept() {
        let pages = ["Intro line\nBody one here.", "Other line\nBody two here.", "Third line\nBody three here."]
        let out = PDFTextCleaner.clean(pages: pages)
        XCTAssertTrue(out.contains("Intro line"))
        XCTAssertTrue(out.contains("Other line"))
    }

    func testTwoPagesNeedBothToRepeat() {
        let out = PDFTextCleaner.clean(pages: ["Running head\nOne.", "Running head\nTwo."])
        XCTAssertFalse(out.contains("Running head"))
        let out2 = PDFTextCleaner.clean(pages: ["Running head\nOne.", "Different\nTwo."])
        XCTAssertTrue(out2.contains("Running head"))
    }

    func testParagraphContinuesAcrossPageBreak() {
        let pages = ["The story begins on this page and carries", "on to the next page without a stop."]
        XCTAssertEqual(PDFTextCleaner.clean(pages: pages),
                       "The story begins on this page and carries on to the next page without a stop.")
    }

    func testPageEndingWithSentenceStartsNewParagraph() {
        let pages = ["Page one ends here.", "Page two starts here."]
        XCTAssertEqual(PDFTextCleaner.clean(pages: pages), "Page one ends here.\n\nPage two starts here.")
    }

    func testHyphenatedWordSplitAcrossPages() {
        XCTAssertEqual(PDFTextCleaner.clean(pages: ["a very won-", "derful ending."]), "a very wonderful ending.")
    }

    func testShortSentenceEndingLineBreaksParagraph() {
        let long = "This line is quite long and fills the whole width of the column nicely."
        let page = [long, long, long, "A short last line.", "Next paragraph starts with a capital and goes", "on for a while longer than that."]
            .joined(separator: "\n")
        let out = PDFTextCleaner.clean(pages: [page])
        XCTAssertTrue(out.contains("A short last line.\n\nNext paragraph starts"), out)
    }

    func testBulletsStartNewParagraphs() {
        let out = PDFTextCleaner.clean(pages: ["Intro sentence here\n• first point\n• second point"])
        XCTAssertEqual(out, "Intro sentence here\n\n• first point\n\n• second point")
    }

    func testWindowsAndFormFeedLineEndingsAndSpaces() {
        let out = PDFTextCleaner.clean(pages: ["One   two\r\nthree\u{0C}four\tfive"])
        XCTAssertEqual(out, "One two three four five")
    }

    func testOutputFeedsTextModel() {
        let out = PDFTextCleaner.clean(pages: ["First para line\nsecond line.\n\nSecond para."])
        XCTAssertEqual(TextModel.blocks(from: out, markdown: false).count, 2)
    }
}
