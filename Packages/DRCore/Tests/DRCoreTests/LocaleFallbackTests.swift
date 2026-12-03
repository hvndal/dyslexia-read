import XCTest
@testable import DRCore

/// Language fallback of `LocalizedContent` (CONTRACT-R2 section 5). Unknown languages must give the English
/// content, and region or case variants must resolve to the base language.
final class LocaleFallbackCore2Tests: XCTestCase {
    private func titlesAndTexts(_ s: [(title: String, text: String, isMarkdown: Bool)]) -> [String] {
        s.map { "\($0.title)\u{1F}\($0.text)\u{1F}\($0.isMarkdown)" }
    }

    func testUnknownLanguageFallsBackToTheEnglishSamples() {
        for code in ["xx", "zz-ZZ", "", "klingon", "en", "en-CA", "en_US", "ja", "ar", "zh-Hans"] {
            XCTAssertEqual(titlesAndTexts(LocalizedContent.samples(for: code)), titlesAndTexts(Samples.all), "samples \(code.debugDescription)")
        }
    }

    func testUnknownLanguageFallsBackToTheEnglishPassages() {
        for code in ["xx", "zz-ZZ", "", "klingon", "en", "en-CA", "en_US", "ja", "ar", "zh-Hans"] {
            XCTAssertEqual(LocalizedContent.passages(for: code), CalibrationContent.passages, "passages \(code.debugDescription)")
        }
    }

    func testFallbackIsNeverEmpty() {
        XCTAssertFalse(LocalizedContent.samples(for: "xx").isEmpty)
        XCTAssertGreaterThanOrEqual(LocalizedContent.passages(for: "xx").count, 6, "the contract promises at least 6 passages")
    }

    func testNormalizedKeepsOnlyTheBaseLanguageInLowercase() {
        XCTAssertEqual(LocalizedContent.normalized("pt-BR"), "pt")
        XCTAssertEqual(LocalizedContent.normalized("pt_PT"), "pt")
        XCTAssertEqual(LocalizedContent.normalized("PT_pt"), "pt")
        XCTAssertEqual(LocalizedContent.normalized("PT"), "pt")
        XCTAssertEqual(LocalizedContent.normalized("fr-CA"), "fr")
        XCTAssertEqual(LocalizedContent.normalized("zh-Hans-CN"), "zh")
        XCTAssertEqual(LocalizedContent.normalized("de"), "de")
    }

    func testNormalizedOfNothingIsEnglish() {
        XCTAssertEqual(LocalizedContent.normalized(""), "en")
        XCTAssertEqual(LocalizedContent.normalized("-"), "en")
        XCTAssertEqual(LocalizedContent.normalized("_"), "en")
    }

    func testRegionVariantsResolveToTheSameContentAsTheBaseLanguage() {
        for code in LocalizedContent.languages {
            XCTAssertEqual(LocalizedContent.passages(for: code + "-XX"), LocalizedContent.passages(for: code), code)
            XCTAssertEqual(LocalizedContent.passages(for: code.uppercased()), LocalizedContent.passages(for: code), code)
            XCTAssertEqual(titlesAndTexts(LocalizedContent.samples(for: code + "_XX")), titlesAndTexts(LocalizedContent.samples(for: code)), code)
        }
        // The case the contract names explicitly.
        XCTAssertEqual(LocalizedContent.passages(for: "pt-BR"), LocalizedContent.passages(for: "pt"))
        XCTAssertEqual(LocalizedContent.passages(for: "pt-PT"), LocalizedContent.passages(for: "pt"))
    }

    func testHasPassagesAgreesWithTheFallback() {
        XCTAssertTrue(LocalizedContent.hasPassages(for: "en"))
        XCTAssertTrue(LocalizedContent.hasPassages(for: "en-CA"))
        XCTAssertFalse(LocalizedContent.hasPassages(for: "xx"))
        XCTAssertTrue(LocalizedContent.hasPassages(for: ""), "an empty code normalises to English")
        // A region variant answers exactly like its base language (whether a language is complete is the content agent's test).
        for code in LocalizedContent.languages {
            XCTAssertEqual(LocalizedContent.hasPassages(for: code + "-XX"), LocalizedContent.hasPassages(for: code), code)
        }
    }
}
