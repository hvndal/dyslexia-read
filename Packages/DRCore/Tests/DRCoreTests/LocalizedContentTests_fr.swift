import XCTest
@testable import DRCore

/// Checks the French samples and calibration passages (Content/Localized/Content_fr.swift)
/// through the public `LocalizedContent` API.
final class LocalizedContentTests_fr: XCTestCase {

    private let code = "fr"

    // MARK: Helpers

    /// Whitespace separated words, the same way `CalibrationPassage.wordCount` and `TextModel` count.
    private func wordCount(_ s: String) -> Int {
        s.split(whereSeparator: { $0.isWhitespace }).count
    }

    private var samples: [(title: String, text: String, isMarkdown: Bool)] {
        LocalizedContent.samples(for: code)
    }

    private var passages: [CalibrationPassage] {
        LocalizedContent.passages(for: code)
    }

    private var englishExplainer: (title: String, text: String, isMarkdown: Bool)? {
        Samples.all.first { $0.title.hasPrefix("How your eyes") }
    }

    private var englishWelcome: (title: String, text: String, isMarkdown: Bool)? {
        Samples.all.first { $0.isMarkdown }
    }

    private func headings(_ s: String) -> [String] {
        s.components(separatedBy: "\n").filter { $0.hasPrefix("## ") }
    }

    private func paragraphs(_ s: String) -> [String] {
        s.components(separatedBy: "\n\n").filter { !$0.isEmpty }
    }

    private func allPassageStrings(_ p: CalibrationPassage) -> String {
        ([p.text, p.question] + p.options).joined(separator: " ")
    }

    /// Lowercased letter-only tokens, so a check for the word "lire" does not trip on "faire".
    private func tokens(_ s: String) -> Set<String> {
        Set(s.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
    }

    // MARK: Dispatch

    func testLanguageIsRegisteredAndHasPassages() {
        XCTAssertTrue(LocalizedContent.languages.contains(code))
        XCTAssertTrue(LocalizedContent.hasPassages(for: code))
        // Region tags map to the same content.
        XCTAssertTrue(LocalizedContent.hasPassages(for: "fr-CA"))
        XCTAssertTrue(LocalizedContent.hasPassages(for: "fr_FR"))
        XCTAssertEqual(LocalizedContent.samples(for: "fr-CA").map { $0.title }, samples.map { $0.title })
    }

    // MARK: Samples

    func testThreeSamplesTwoLocalisedPlusEnglishAlice() throws {
        XCTAssertEqual(samples.count, 3)
        for s in samples.prefix(2) {
            XCTAssertFalse(s.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(Samples.all.contains { $0.title == s.title }, "\(s.title) should not be an English title")
        }
        let alice = try XCTUnwrap(Samples.all.first { $0.title.hasPrefix("Alice") })
        XCTAssertEqual(samples[2].title, alice.title)
        XCTAssertEqual(samples[2].text, alice.text)
        XCTAssertEqual(Set(samples.map { $0.title }).count, 3, "titles must be unique")
    }

    func testFirstSampleIsTheLocalisedExplainer() throws {
        let en = try XCTUnwrap(englishExplainer)
        let s = samples[0]
        XCTAssertFalse(s.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCTAssertNotEqual(s.text, en.text)
        XCTAssertNotEqual(s.title, en.title)
        XCTAssertFalse(s.isMarkdown, "the explainer is plain text")
    }

    func testWelcomeIsMarkdownWithHeadings() throws {
        let en = try XCTUnwrap(englishWelcome)
        let s = samples[1]
        XCTAssertTrue(s.isMarkdown)
        XCTAssertTrue(s.text.contains("## "))
        XCTAssertNotEqual(s.text, en.text)
        XCTAssertEqual(headings(s.text).count, headings(en.text).count, "same number of sections as the English guide")
        XCTAssertTrue(headings(s.text).allSatisfy { $0.count > 3 }, "no empty headings")
    }

    func testSampleLengthsStayWithinFifteenPercentOfEnglish() throws {
        let enExplainer = wordCount(try XCTUnwrap(englishExplainer).text)
        let enWelcome = wordCount(try XCTUnwrap(englishWelcome).text)
        let explainer = wordCount(samples[0].text)
        let welcome = wordCount(samples[1].text)
        XCTAssertTrue((Double(enExplainer) * 0.85 ... Double(enExplainer) * 1.15).contains(Double(explainer)),
                      "explainer has \(explainer) words, English has \(enExplainer)")
        XCTAssertTrue((Double(enWelcome) * 0.85 ... Double(enWelcome) * 1.15).contains(Double(welcome)),
                      "welcome has \(welcome) words, English has \(enWelcome)")
    }

    func testSampleParagraphStructureMatchesEnglish() throws {
        let en = try XCTUnwrap(englishExplainer)
        XCTAssertEqual(paragraphs(samples[0].text).count, paragraphs(en.text).count)
        let enWelcome = try XCTUnwrap(englishWelcome)
        XCTAssertEqual(paragraphs(samples[1].text).count, paragraphs(enWelcome.text).count)
        for s in samples.prefix(2) {
            XCTAssertFalse(s.text.contains("\n\n\n"), s.title)
            for p in paragraphs(s.text) {
                XCTAssertFalse(p.contains("\n"), "\(s.title) has a hard-wrapped paragraph")
            }
        }
    }

    func testSamplesAreTidyAndUsePlainSpacesOnly() {
        for s in samples.prefix(2) {
            XCTAssertEqual(s.text, s.text.trimmingCharacters(in: .whitespacesAndNewlines), "\(s.title) has stray outer whitespace")
            XCTAssertFalse(s.text.contains("\t"), "\(s.title) contains a tab")
            XCTAssertFalse(s.text.contains("\r"), "\(s.title) contains a carriage return")
            XCTAssertFalse(s.text.contains("\u{FFFD}"), "\(s.title) contains a replacement character")
            // A non-breaking space would split a word for TextModel and the speech offsets.
            let odd = s.text.filter { $0.isWhitespace && $0 != " " && $0 != "\n" }
            XCTAssertTrue(odd.isEmpty, "\(s.title) contains a whitespace character other than a plain space or newline")
            XCTAssertFalse(s.text.contains("  "), "\(s.title) contains a double space")
        }
    }

    func testExplainerCoversTheRequiredIdeas() {
        let lower = samples[0].text.lowercased()
        XCTAssertTrue(lower.contains("saccade"))
        XCTAssertTrue(lower.contains("fixation"))
        XCTAssertTrue(lower.contains("balayage de retour"))
        XCTAssertTrue(lower.contains("régressions"))
        XCTAssertTrue(lower.contains("lignes plus courtes"))
        XCTAssertTrue(lower.contains("quarante"))
    }

    func testWelcomeMentionsTheRequiredControls() {
        let lower = samples[1].text.lowercased()
        XCTAssertTrue(lower.contains("page suivante"))
        XCTAssertTrue(lower.contains("page précédente"))
        XCTAssertTrue(lower.contains("côté droit"))
        XCTAssertTrue(lower.contains("côté gauche"))
        XCTAssertTrue(lower.contains("barre grise"))
        XCTAssertTrue(lower.contains("flèche vers le bas"))
        XCTAssertTrue(lower.contains("flèche vers le haut"))
        XCTAssertTrue(lower.contains("écouter"))
        XCTAssertTrue(lower.contains("réglages"))
        XCTAssertTrue(lower.contains("longueur des lignes"))
        XCTAssertTrue(lower.contains("police"))
        XCTAssertTrue(lower.contains("appareil"))
        XCTAssertTrue(lower.contains("bibliothèque"))
    }

    func testSamplesMakeNoMedicalClaims() {
        let banned = ["guéri", "guérison", "thérapi", "diagnos", "garanti", "dyslexi", "traitement", "traiter", "soigne"]
        for s in samples.prefix(2) {
            let lower = s.text.lowercased()
            for word in banned {
                XCTAssertFalse(lower.contains(word), "\(s.title) should not use \"\(word)\"")
            }
        }
    }

    func testSamplesParseWithTextModel() throws {
        for s in samples.prefix(2) {
            let blocks = TextModel.blocks(from: s.text, markdown: s.isMarkdown)
            XCTAssertFalse(blocks.isEmpty, s.title)
            XCTAssertGreaterThan(TextModel.wordCount(blocks), 200, s.title)
            XCTAssertFalse(TextModel.title(from: s.text, filename: nil).isEmpty, s.title)
        }
        let blocks = TextModel.blocks(from: samples[1].text, markdown: true)
        let enBlocks = TextModel.blocks(from: try XCTUnwrap(englishWelcome).text, markdown: true)
        XCTAssertEqual(blocks.filter { $0.heading }.count, enBlocks.filter { $0.heading }.count)
        XCTAssertFalse(blocks.contains { $0.words.contains("##") })
        // No stray punctuation-only "words" (a sign of a space before ? ! : ; or a lone quote mark).
        for s in samples.prefix(2) {
            for b in TextModel.blocks(from: s.text, markdown: s.isMarkdown) {
                for w in b.words {
                    XCTAssertTrue(w.contains { $0.isLetter }, "\(s.title) has a word without letters: \(w)")
                }
            }
        }
    }

    // MARK: Calibration passages

    func testSevenPassagesWithTheEnglishIds() {
        XCTAssertEqual(passages.count, 7)
        XCTAssertEqual(passages.map { $0.id }, ["p1", "p2", "p3", "p4", "p5", "p6", "p7"])
        XCTAssertEqual(passages.map { $0.id }, CalibrationContent.passages.map { $0.id })
    }

    func testPassagesAreNotTheEnglishOnes() {
        XCTAssertNotEqual(passages, CalibrationContent.passages)
        for (fr, en) in zip(passages, CalibrationContent.passages) {
            XCTAssertNotEqual(fr.text, en.text, fr.id)
            XCTAssertNotEqual(fr.question, en.question, fr.id)
        }
    }

    func testEachPassageHasOneQuestionThreeOptionsAndAValidAnswer() {
        for p in passages {
            XCTAssertEqual(p.options.count, 3, p.id)
            XCTAssertTrue(p.options.indices.contains(p.answerIndex), "\(p.id) answerIndex out of range")
            XCTAssertFalse(p.question.trimmingCharacters(in: .whitespaces).isEmpty, p.id)
            XCTAssertTrue(p.question.hasSuffix("?"), p.id)
            XCTAssertEqual(p.question.filter { $0 == "?" }.count, 1, "\(p.id) should have exactly one question")
            XCTAssertTrue(p.options.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, p.id)
            XCTAssertEqual(Set(p.options).count, p.options.count, "\(p.id) has duplicate options")
        }
    }

    func testPassageWordCountsAreInBandAndSimilar() {
        var counts: [Int] = []
        for p in passages {
            let n = wordCount(p.text)
            counts.append(n)
            XCTAssertTrue((100...120).contains(n), "\(p.id) has \(n) words")
            XCTAssertEqual(p.wordCount, n, "\(p.id) wordCount disagrees with whitespace split")
        }
        let lo = Double(counts.min() ?? 1)
        let hi = Double(counts.max() ?? 1)
        XCTAssertLessThanOrEqual(hi / lo, 1.12, "passage lengths \(counts) differ by more than 12 percent")
    }

    func testPassagesContainNoDigits() {
        for p in passages {
            let all = allPassageStrings(p)
            XCTAssertFalse(all.contains { "0123456789".contains($0) }, "\(p.id) contains an ASCII digit")
            XCTAssertFalse(all.contains { $0.isNumber }, "\(p.id) contains a digit")
        }
    }

    func testAnswerPositionsAreNotAllTheSame() {
        let positions = Set(passages.map { $0.answerIndex })
        XCTAssertGreaterThanOrEqual(positions.count, 2, "correct answers should not always sit in the same slot")
        XCTAssertEqual(positions, [0, 1, 2])
    }

    func testPassagesUsePlainSpacesOnly() {
        for p in passages {
            for text in [p.text, p.question] + p.options {
                XCTAssertEqual(text, text.trimmingCharacters(in: .whitespacesAndNewlines), "\(p.id) has stray outer whitespace")
                XCTAssertFalse(text.contains("\u{FFFD}"), p.id)
                let odd = text.filter { $0.isWhitespace && $0 != " " }
                XCTAssertTrue(odd.isEmpty, "\(p.id) contains a whitespace character other than a plain space")
                XCTAssertFalse(text.contains("  "), "\(p.id) contains a double space")
            }
            // Every whitespace-separated word has a letter, so no lone "?" or quote mark counts as a word.
            XCTAssertTrue(p.text.split(whereSeparator: { $0.isWhitespace }).allSatisfy { $0.contains { $0.isLetter } }, p.id)
        }
    }

    func testNoPassageMentionsDyslexiaReadingOrFonts() {
        let bannedSubstrings = ["dyslexi", "police", "typograph", "lecture"]
        // "lit" is left out on purpose: it is also the noun "bed", which p7 uses.
        let bannedTokens: Set<String> = ["lire", "lisez", "lisent", "lisons", "relire"]
        for p in passages {
            let all = allPassageStrings(p)
            let lower = all.lowercased()
            for word in bannedSubstrings {
                XCTAssertFalse(lower.contains(word), "\(p.id) mentions \"\(word)\"")
            }
            XCTAssertTrue(tokens(all).isDisjoint(with: bannedTokens), "\(p.id) mentions reading")
        }
    }

    func testCorrectAnswerIsStatedInThePassage() {
        // The key words of the correct option should mostly appear in the passage (compared on the
        // first four letters, so plurals and similar forms still match). Whether the wrong options
        // are equally plausible is a writing judgement, reviewed by hand.
        func keyWords(_ s: String) -> [String] {
            s.lowercased()
                .split(whereSeparator: { !$0.isLetter })
                .map(String.init)
                .filter { $0.count > 3 }
        }
        for p in passages {
            let passageWords = Set(keyWords(p.text))
            let correct = keyWords(p.options[p.answerIndex])
            XCTAssertFalse(correct.isEmpty, p.id)
            let hits = correct.filter { w in passageWords.contains { $0.hasPrefix(String(w.prefix(4))) } }
            XCTAssertGreaterThanOrEqual(Double(hits.count) / Double(correct.count), 0.5,
                                        "\(p.id): the correct option is not clearly stated in the passage")
        }
    }

    func testCalibrationPlanWorksWithThePassages() {
        let fonts = ["atkinson", "lexend", "literata", "system"]
        let plan = Calibration.plan(fontIds: fonts, passages: passages, seed: 7)
        XCTAssertEqual(plan.count, fonts.count)
        let ids = Set(passages.map { $0.id })
        XCTAssertTrue(plan.allSatisfy { ids.contains($0.passageId) })
        XCTAssertEqual(Set(plan.map { $0.passageId }).count, plan.count, "each font should get a different passage")
    }
}
