import XCTest
@testable import DRCore

/// Checks the Dutch ("nl") samples and calibration passages (Content/Localized/Content_nl.swift).
final class LocalizedContentTests_nl: XCTestCase {

    private let code = "nl"

    /// Whitespace separated words, the same way `CalibrationPassage.wordCount` counts.
    private func wordCount(_ s: String) -> Int {
        s.split(whereSeparator: { $0.isWhitespace }).count
    }

    /// Words in a Markdown text, not counting bare heading marks such as `##`.
    private func markdownWordCount(_ s: String) -> Int {
        s.split(whereSeparator: { $0.isWhitespace }).filter { token in
            !token.allSatisfy { $0 == "#" }
        }.count
    }

    private func hasASCIIDigit(_ s: String) -> Bool {
        s.unicodeScalars.contains { $0.value >= 0x30 && $0.value <= 0x39 }
    }

    // MARK: Samples

    func testSamplesAreTwoLocalizedPlusEnglishAlice() {
        let samples = LocalizedContent.samples(for: code)
        XCTAssertEqual(samples.count, 3)
        XCTAssertTrue(samples[2].title.hasPrefix("Alice"), "third sample is the English Alice excerpt")
        XCTAssertEqual(samples[2].text, Samples.all.first { $0.title.hasPrefix("Alice") }?.text)
    }

    func testExplainerIsTranslatedNotEnglish() throws {
        let samples = LocalizedContent.samples(for: code)
        let eyes = samples[0]
        let english = try XCTUnwrap(Samples.all.first { !$0.isMarkdown && $0.title.hasPrefix("How your eyes") })
        XCTAssertFalse(eyes.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCTAssertNotEqual(eyes.text, english.text)
        XCTAssertNotEqual(eyes.title, english.title)
        XCTAssertFalse(eyes.title.isEmpty)
        XCTAssertFalse(eyes.isMarkdown, "the explainer is plain text")
        XCTAssertFalse(eyes.text.contains("## "), "the explainer is plain text, no Markdown headings")
    }

    func testExplainerKeepsStructureAndLength() throws {
        let eyes = LocalizedContent.samples(for: code)[0]
        let english = try XCTUnwrap(Samples.all.first { !$0.isMarkdown && $0.title.hasPrefix("How your eyes") })
        let paragraphs = { (s: String) in s.components(separatedBy: "\n\n").filter { !$0.isEmpty }.count }
        XCTAssertEqual(paragraphs(eyes.text), paragraphs(english.text), "same paragraph structure")
        let n = Double(wordCount(eyes.text))
        let e = Double(wordCount(english.text))
        XCTAssertTrue(abs(n - e) / e <= 0.15, "explainer has \(Int(n)) words, English has \(Int(e))")
    }

    func testWelcomeIsMarkdownWithHeadings() throws {
        let samples = LocalizedContent.samples(for: code)
        let welcome = samples[1]
        let english = try XCTUnwrap(Samples.all.first { $0.isMarkdown })
        XCTAssertTrue(welcome.isMarkdown)
        XCTAssertTrue(welcome.text.contains("## "))
        XCTAssertNotEqual(welcome.text, english.text)
        XCTAssertNotEqual(welcome.title, english.title)
        XCTAssertFalse(welcome.title.isEmpty)
        XCTAssertTrue(welcome.text.hasPrefix("## "), "starts with a heading")
        let headings = { (s: String) in s.components(separatedBy: "\n").filter { $0.hasPrefix("## ") }.count }
        XCTAssertEqual(headings(welcome.text), headings(english.text), "same number of sections")
        let n = Double(markdownWordCount(welcome.text))
        let e = Double(markdownWordCount(english.text))
        XCTAssertTrue(abs(n - e) / e <= 0.15, "welcome has \(Int(n)) words, English has \(Int(e))")
    }

    func testSamplesAreTidyAndFreeOfMedicalWording() {
        for s in LocalizedContent.samples(for: code).prefix(2) {
            XCTAssertFalse(s.text.contains("\t"), "\(s.title) contains a tab")
            XCTAssertFalse(s.text.contains("\r"), "\(s.title) contains a carriage return")
            XCTAssertFalse(s.text.contains("\u{FFFD}"), "\(s.title) contains a replacement character")
            XCTAssertEqual(s.text, s.text.trimmingCharacters(in: .whitespacesAndNewlines), "\(s.title) has stray outer whitespace")
            XCTAssertFalse(s.text.contains("  "), "\(s.title) has a double space")
            let lower = s.text.lowercased()
            for banned in ["therap", "diagnos", "genezen", "genezing", "behandel", "dyslexie", "garantie"] {
                XCTAssertFalse(lower.contains(banned), "\(s.title) should not use \"\(banned)\"")
            }
        }
    }

    // MARK: Calibration passages

    func testHasPassages() {
        XCTAssertTrue(LocalizedContent.hasPassages(for: code))
        XCTAssertTrue(LocalizedContent.languages.contains(code))
        XCTAssertTrue(LocalizedContent.hasPassages(for: "nl-BE"), "regional codes normalise to nl")
    }

    func testSevenPassagesWithIdsP1ToP7() {
        let passages = LocalizedContent.passages(for: code)
        XCTAssertEqual(passages.count, 7)
        XCTAssertEqual(passages.map { $0.id }, ["p1", "p2", "p3", "p4", "p5", "p6", "p7"])
        XCTAssertEqual(passages.map { $0.id }, CalibrationContent.passages.map { $0.id }, "same ids as English")
    }

    func testPassagesAreNotEnglish() {
        let english = CalibrationContent.passages
        for (p, e) in zip(LocalizedContent.passages(for: code), english) {
            XCTAssertNotEqual(p.text, e.text, p.id)
            XCTAssertNotEqual(p.question, e.question, p.id)
        }
    }

    func testEachPassageHasOneQuestionAndThreeValidOptions() {
        for p in LocalizedContent.passages(for: code) {
            XCTAssertFalse(p.question.trimmingCharacters(in: .whitespaces).isEmpty, p.id)
            XCTAssertTrue(p.question.hasSuffix("?"), "\(p.id) question ends with a question mark")
            XCTAssertEqual(p.options.count, 3, p.id)
            XCTAssertTrue(p.options.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, p.id)
            XCTAssertEqual(Set(p.options).count, p.options.count, "\(p.id) options are distinct")
            XCTAssertTrue((0..<p.options.count).contains(p.answerIndex), "\(p.id) answerIndex \(p.answerIndex)")
            XCTAssertFalse(hasASCIIDigit(p.question) || p.options.contains(where: hasASCIIDigit), "\(p.id) question or options contain a digit")
        }
    }

    func testPassageWordCountsAreInBandAndClose() {
        let counts = LocalizedContent.passages(for: code).map { $0.wordCount }
        for (i, n) in counts.enumerated() {
            XCTAssertTrue((95...125).contains(n), "p\(i + 1) has \(n) words")
        }
        let lo = Double(counts.min() ?? 0)
        let hi = Double(counts.max() ?? 0)
        XCTAssertTrue(lo > 0 && hi / lo <= 1.12, "passage lengths \(counts) differ by more than 12 percent")
    }

    func testPassagesHaveNoASCIIDigits() {
        for p in LocalizedContent.passages(for: code) {
            XCTAssertFalse(hasASCIIDigit(p.text), "\(p.id) contains a digit")
        }
    }

    func testPassageTextIsTidy() {
        for p in LocalizedContent.passages(for: code) {
            XCTAssertFalse(p.text.contains("\n"), "\(p.id) is a single paragraph")
            XCTAssertFalse(p.text.contains("  "), "\(p.id) has a double space")
            XCTAssertFalse(p.text.contains("\u{FFFD}"), p.id)
            XCTAssertEqual(p.text, p.text.trimmingCharacters(in: .whitespacesAndNewlines), p.id)
        }
    }

    func testAnswerIndexesAreNotAllTheSame() {
        let indexes = LocalizedContent.passages(for: code).map { $0.answerIndex }
        XCTAssertGreaterThan(Set(indexes).count, 1, "answer positions \(indexes) should vary")
    }

    /// The answer is stated directly in the text, and only the correct option mentions it.
    func testCorrectAnswerIsStatedInThePassage() {
        let key: [String: String] = [
            "p1": "muts", "p2": "bakpapier", "p3": "ketting", "p4": "soep",
            "p5": "weer", "p6": "bankje", "p7": "chocolademelk",
        ]
        for p in LocalizedContent.passages(for: code) {
            guard let term = key[p.id] else { XCTFail("no key term for \(p.id)"); continue }
            XCTAssertTrue(p.text.lowercased().contains(term), "\(p.id) text should state \"\(term)\"")
            for (i, option) in p.options.enumerated() {
                let mentions = option.lowercased().contains(term)
                XCTAssertEqual(mentions, i == p.answerIndex, "\(p.id) option \(i) \"\(option)\"")
            }
        }
    }
}
