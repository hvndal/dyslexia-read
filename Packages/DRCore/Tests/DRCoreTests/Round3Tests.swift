import XCTest
@testable import DRCore

final class Round3Tests: XCTestCase {
    // MARK: ReaderFont language coverage

    func testAtkinsonDoesNotSupportVietnamese() {
        XCTAssertFalse(ReaderFont.atkinson.supports(language: "vi"))
        XCTAssertFalse(ReaderFont.atkinson.supports(language: "vi-VN"))
        XCTAssertFalse(ReaderFont.atkinson.supports(language: "VI_vn"))
    }

    func testOtherFontsCoverEverything() {
        for lang in ["en", "es", "fr", "fr-CA", "de", "it", "pt-BR", "pt-PT", "nl", "sv", "da", "nb", "fi", "pl", "cs", "sk",
                     "hu", "ro", "hr", "ca", "tr", "id", "ms", "vi", "et", "lv", "lt", "", "xx"] {
            XCTAssertTrue(ReaderFont.lexend.supports(language: lang), lang)
            XCTAssertTrue(ReaderFont.literata.supports(language: lang), lang)
            XCTAssertTrue(ReaderFont.system.supports(language: lang), lang)
            if lang != "vi" { XCTAssertTrue(ReaderFont.atkinson.supports(language: lang), lang) }
        }
    }

    func testAvailableFontsForLanguage() {
        XCTAssertEqual(ReaderFont.available(for: "en"), ReaderFont.all)
        XCTAssertEqual(ReaderFont.available(for: "tr"), ReaderFont.all)
        let vietnamese = ["inclusivesans", "system", "lexend", "verdana", "literata", "newyork", "aleo", "opendyslexic", "rounded"]
        XCTAssertEqual(ReaderFont.available(for: "vi").map(\.id), vietnamese)
        XCTAssertEqual(ReaderFont.available(for: "vi-VN").map(\.id), vietnamese)
        XCTAssertFalse(ReaderFont.available(for: "").isEmpty)
    }

    func testDefaultFontIdForLanguage() {
        XCTAssertEqual(ReaderFont.defaultId(for: "en"), "atkinson")
        XCTAssertEqual(ReaderFont.defaultId(for: "pt-BR"), "atkinson")
        XCTAssertEqual(ReaderFont.defaultId(for: "vi"), "lexend")
        for lang in ["en", "vi", "pl", ""] {
            XCTAssertTrue(ReaderFont.available(for: lang).map(\.id).contains(ReaderFont.defaultId(for: lang)), lang)
        }
    }

    func testResolvedFont() {
        XCTAssertEqual(ReaderFont.resolved(id: "atkinson", for: "vi").id, "lexend")
        XCTAssertEqual(ReaderFont.resolved(id: "atkinson", for: "en").id, "atkinson")
        XCTAssertEqual(ReaderFont.resolved(id: "literata", for: "vi").id, "literata")
        XCTAssertEqual(ReaderFont.resolved(id: "nonsense", for: "vi").id, "lexend")
    }

    // MARK: TextModel soft hyphen and narrow no-break space

    private func words(_ raw: String) -> [String] { TextModel.blocks(from: raw, markdown: false).flatMap(\.words) }

    func testSoftHyphensAreStripped() {
        XCTAssertEqual(words("won\u{00AD}der\u{00AD}ful day"), ["wonderful", "day"])
        XCTAssertEqual(words("\u{00AD} alone \u{00AD}"), ["alone"])
        XCTAssertEqual(TextModel.blocks(from: "\u{00AD}\n\nreal", markdown: false).count, 1)
    }

    func testSoftHyphenStrippedInMarkdownAndHeadings() {
        let b = TextModel.blocks(from: "# Intro\u{00AD}duction\n\nsome\u{00AD}thing", markdown: true)
        XCTAssertEqual(b[0].words, ["Introduction"])
        XCTAssertEqual(b[1].words, ["something"])
    }

    func testNarrowNoBreakSpaceBecomesNoBreakSpaceInsideTheWord() {
        XCTAssertEqual(words("Prix : 1\u{202F}234\u{202F}\u{20AC} ok\u{202F}!"), ["Prix", ":", "1\u{00A0}234\u{00A0}\u{20AC}", "ok\u{00A0}!"])
        for w in words("a\u{202F}b") { XCTAssertFalse(w.unicodeScalars.contains { $0.value == 0x202F }) }
    }

    func testNarrowNoBreakSpaceAtEdgesIsTrimmed() {
        XCTAssertEqual(words("\u{202F}hello\u{202F} world"), ["hello", "world"])
        XCTAssertEqual(TextModel.blocks(from: "\u{202F}", markdown: false).count, 0)
    }

    func testPlainNoBreakSpaceStillSeparatesWords() {
        XCTAssertEqual(words("a\u{00A0}b"), ["a", "b"])
    }

    // MARK: en-US spelling

    func testEnglishStringsUseUSSpelling() {
        let strings = RulerMode.allCases.flatMap { [$0.label, $0.blurb] }
            + Preset.all.flatMap { [$0.name, $0.blurb] }
            + Theme.all.flatMap { [$0.name, $0.blurb] }
            + Samples.all.flatMap { [$0.title, $0.text] }
        let banned = ["colour", "grey", "centre", "favour", "organis", "recognis", "behaviour", "licence"]
        for s in strings {
            let lower = s.lowercased()
            for b in banned { XCTAssertFalse(lower.contains(b), "\(b) in: \(s.prefix(60))") }
        }
        XCTAssertEqual(RulerMode.grey.label, "Gray bar")
        XCTAssertEqual(RulerMode.grey.rawValue, "grey", "stored value is unchanged")
    }
}
