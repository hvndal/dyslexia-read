import XCTest
@testable import DRCore

/// Checks the Spanish ("es") samples and calibration passages (Content/Localized/Content_es.swift).
final class LocalizedContentTests_es: XCTestCase {

    private let code = "es"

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

    /// Lower-case words made of letters only, so "procura" is never mistaken for "cura".
    private func tokens(_ s: String) -> [String] {
        s.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
    }

    private var englishExplainer: (title: String, text: String, isMarkdown: Bool)? {
        Samples.all.first { !$0.isMarkdown && $0.title.hasPrefix("How your eyes") }
    }

    private var englishWelcome: (title: String, text: String, isMarkdown: Bool)? {
        Samples.all.first { $0.isMarkdown }
    }

    // MARK: Samples

    func testSamplesAreTwoLocalizedPlusEnglishAlice() {
        let samples = LocalizedContent.samples(for: code)
        XCTAssertEqual(samples.count, 3)
        XCTAssertTrue(samples[2].title.hasPrefix("Alice"), "third sample is the English Alice excerpt")
        XCTAssertEqual(samples[2].text, Samples.all.first { $0.title.hasPrefix("Alice") }?.text)
        let titles = samples.map { $0.title }
        XCTAssertTrue(titles.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        XCTAssertEqual(Set(titles).count, titles.count, "sample titles are unique")
    }

    func testExplainerIsTranslatedNotEnglish() throws {
        let eyes = LocalizedContent.samples(for: code)[0]
        let english = try XCTUnwrap(englishExplainer)
        XCTAssertFalse(eyes.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCTAssertNotEqual(eyes.text, english.text)
        XCTAssertNotEqual(eyes.title, english.title)
        XCTAssertFalse(eyes.title.isEmpty)
        XCTAssertFalse(eyes.isMarkdown, "the explainer is plain text")
        XCTAssertFalse(eyes.text.contains("## "), "the explainer is plain text, no Markdown headings")
    }

    func testExplainerKeepsStructureAndLength() throws {
        let eyes = LocalizedContent.samples(for: code)[0]
        let english = try XCTUnwrap(englishExplainer)
        let paragraphs = { (s: String) in s.components(separatedBy: "\n\n").filter { !$0.isEmpty }.count }
        XCTAssertEqual(paragraphs(eyes.text), paragraphs(english.text), "same paragraph structure")
        let n = Double(wordCount(eyes.text))
        let e = Double(wordCount(english.text))
        XCTAssertTrue(abs(n - e) / e <= 0.15, "explainer has \(Int(n)) words, English has \(Int(e))")
    }

    func testExplainerCoversTheRequiredIdeas() {
        let lower = LocalizedContent.samples(for: code)[0].text.lowercased()
        for term in ["sacada", "fijaci", "regresion", "barrido de retorno", "líneas más cortas"] {
            XCTAssertTrue(lower.contains(term), "explainer should mention \"\(term)\"")
        }
    }

    func testWelcomeIsMarkdownWithHeadings() throws {
        let welcome = LocalizedContent.samples(for: code)[1]
        let english = try XCTUnwrap(englishWelcome)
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

    /// The words a native user sees in iOS apps: Listen, Settings, grey bar, next and previous page.
    /// Settings is "Configuración" in Latin America and "Ajustes" in Spain, so the guide names both.
    func testWelcomeUsesTheCommonUITerms() {
        let text = LocalizedContent.samples(for: code)[1].text
        for term in ["Escuchar", "Configuración", "Ajustes", "barra gris", "página siguiente", "página anterior"] {
            XCTAssertTrue(text.contains(term), "welcome guide should mention \"\(term)\"")
        }
    }

    func testSamplesAreTidyAndFreeOfMedicalWording() {
        let stems = ["dislex", "diagnos", "diagnóstic", "terapi", "terapéutic", "tratamient", "curar", "curaci", "garant"]
        for s in LocalizedContent.samples(for: code).prefix(2) {
            XCTAssertFalse(s.text.contains("\t"), "\(s.title) contains a tab")
            XCTAssertFalse(s.text.contains("\r"), "\(s.title) contains a carriage return")
            XCTAssertFalse(s.text.contains("\u{FFFD}"), "\(s.title) contains a replacement character")
            XCTAssertEqual(s.text, s.text.trimmingCharacters(in: .whitespacesAndNewlines), "\(s.title) has stray outer whitespace")
            XCTAssertFalse(s.text.contains("  "), "\(s.title) has a double space")
            for token in tokens(s.text) {
                XCTAssertNotEqual(token, "cura", "\(s.title) should not use \"cura\"")
                for stem in stems {
                    XCTAssertFalse(token.hasPrefix(stem), "\(s.title) should not use \"\(token)\"")
                }
            }
        }
    }

    // MARK: Calibration passages

    func testHasPassages() {
        XCTAssertTrue(LocalizedContent.hasPassages(for: code))
        XCTAssertTrue(LocalizedContent.languages.contains(code))
    }

    func testRegionalCodesNormaliseToSpanish() {
        for variant in ["es-MX", "es_ES", "ES", "es-419"] {
            XCTAssertTrue(LocalizedContent.hasPassages(for: variant), variant)
            XCTAssertEqual(LocalizedContent.passages(for: variant), LocalizedContent.passages(for: code), variant)
            XCTAssertEqual(LocalizedContent.samples(for: variant).map { $0.title }, LocalizedContent.samples(for: code).map { $0.title }, variant)
        }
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
            XCTAssertTrue(p.question.hasPrefix("¿") && p.question.hasSuffix("?"), "\(p.id) question is framed by ¿ and ?")
            XCTAssertEqual(p.question.filter { $0 == "?" }.count, 1, "\(p.id) has exactly one question")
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
            XCTAssertTrue((100...120).contains(n), "p\(i + 1) has \(n) words")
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
            "p1": "gorro", "p2": "bandejas", "p3": "cadena", "p4": "sopa",
            "p5": "tiempo", "p6": "banco", "p7": "chocolate",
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
