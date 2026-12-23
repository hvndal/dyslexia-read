import XCTest
@testable import DRCore

final class CompareTextsTests: XCTestCase {
    func testFiveShortPassagesInEveryLanguage() {
        for code in ["en"] + LocalizedContent.languages {
            let texts = LocalizedContent.compareTexts(for: code)
            XCTAssertEqual(texts.count, 5, code)
            XCTAssertEqual(Set(texts).count, 5, code)
            if code != "en" { XCTAssertNotEqual(texts, LocalizedContent.compareTexts(for: "en"), code) }
            var lengths: [Int] = []
            for t in texts {
                let words = TextModel.wordCount(TextModel.blocks(from: t, markdown: false))
                lengths.append(words)
                XCTAssertTrue((35...50).contains(words), "\(code) \(words): \(t)")
                let sentences = t.filter { ".!?".contains($0) }.count
                XCTAssertTrue((2...3).contains(sentences), "\(code): \(t)")
                XCTAssertNil(t.rangeOfCharacter(from: .decimalDigits), code)
                XCTAssertFalse(t.contains("\n") || t.contains("  "), code)
            }
            XCTAssertLessThanOrEqual(lengths.max()! - lengths.min()!, 10, "\(code) similar length \(lengths)")
        }
    }

    func testRegionCodesAndUnknownLanguages() {
        XCTAssertEqual(LocalizedContent.compareTexts(for: "pt-BR"), LocalizedContent.compareTexts(for: "pt"))
        XCTAssertEqual(LocalizedContent.compareTexts(for: "ja"), LocalizedContent.compareTexts(for: "en"))
        XCTAssertEqual(LocalizedContent.compareTexts(for: ""), LocalizedContent.compareTexts(for: "en"))
    }
}
