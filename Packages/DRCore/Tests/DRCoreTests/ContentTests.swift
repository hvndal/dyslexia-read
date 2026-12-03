import XCTest
@testable import DRCore

/// Checks the built-in sample texts and the calibration passages (Content/*.swift).
final class ContentTests: XCTestCase {

    // MARK: Helpers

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

    /// Average number of letters per word (punctuation and digits ignored).
    private func averageWordLength(_ s: String) -> Double {
        let lengths = s.split(whereSeparator: { $0.isWhitespace })
            .map { $0.filter { $0.isLetter }.count }
            .filter { $0 > 0 }
        guard !lengths.isEmpty else { return 0 }
        return Double(lengths.reduce(0, +)) / Double(lengths.count)
    }

    private func sample(_ title: String) -> (title: String, text: String, isMarkdown: Bool)? {
        Samples.all.first { $0.title == title }
    }

    // MARK: Samples

    func testSampleCountIsThree() {
        XCTAssertEqual(Samples.all.count, 3)
    }

    func testSampleTitlesAreUniqueAndNonEmpty() {
        let titles = Samples.all.map { $0.title }
        XCTAssertTrue(titles.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        XCTAssertEqual(Set(titles).count, titles.count)
        XCTAssertEqual(titles, [
            "How your eyes move when you read",
            "Alice in Wonderland (excerpt)",
            "Welcome",
        ])
    }

    func testEverySampleIsNonEmptyAndTidy() {
        for s in Samples.all {
            XCTAssertFalse(s.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, s.title)
            XCTAssertFalse(s.text.contains("\t"), "\(s.title) contains a tab")
            XCTAssertFalse(s.text.contains("\r"), "\(s.title) contains a carriage return")
            XCTAssertFalse(s.text.contains("\u{FFFD}"), "\(s.title) contains a replacement character")
            XCTAssertEqual(s.text, s.text.trimmingCharacters(in: .whitespacesAndNewlines), "\(s.title) has stray outer whitespace")
        }
    }

    func testExplainerWordCountBand() throws {
        let s = try XCTUnwrap(sample("How your eyes move when you read"))
        XCTAssertFalse(s.isMarkdown)
        let n = wordCount(s.text)
        XCTAssertTrue((450...520).contains(n), "explainer has \(n) words")
        let paragraphs = s.text.components(separatedBy: "\n\n").filter { !$0.isEmpty }
        XCTAssertGreaterThanOrEqual(paragraphs.count, 5, "explainer should have several paragraphs")
    }

    func testExplainerCoversTheRequiredIdeas() throws {
        let s = try XCTUnwrap(sample("How your eyes move when you read"))
        let lower = s.text.lowercased()
        XCTAssertTrue(lower.contains("saccade"))
        XCTAssertTrue(lower.contains("return sweep"))
        XCTAssertTrue(lower.contains("shorter lines"))
        for banned in ["cure", "treat", "diagnos", "therapy", "guarantee", "dyslexia"] {
            XCTAssertFalse(lower.contains(banned), "explainer should not use \"\(banned)\"")
        }
    }

    func testAliceExcerptBandAndShape() throws {
        let s = try XCTUnwrap(sample("Alice in Wonderland (excerpt)"))
        XCTAssertFalse(s.isMarkdown)
        let n = wordCount(s.text)
        XCTAssertTrue((400...500).contains(n), "Alice excerpt has \(n) words")
        XCTAssertTrue(s.text.hasPrefix("Alice was beginning to get very tired of sitting by her sister on the bank"))
        XCTAssertTrue(s.text.contains("“ORANGE MARMALADE”"))
        XCTAssertFalse(s.text.contains("_"), "italics markers must be removed")
        XCTAssertFalse(s.text.contains("\n\n\n"))
        // Hard-wrapped lines were rejoined: a paragraph break is exactly one blank line.
        for paragraph in s.text.components(separatedBy: "\n\n") {
            XCTAssertFalse(paragraph.contains("\n"), "paragraph still has a hard wrap")
        }
        XCTAssertFalse(s.text.contains("Gutenberg"), "license header must not be part of the sample text")
    }

    func testWelcomeIsMarkdownWithHeadings() throws {
        let s = try XCTUnwrap(sample("Welcome"))
        XCTAssertTrue(s.isMarkdown)
        XCTAssertTrue(s.text.contains("## "))
        let headings = s.text.components(separatedBy: "\n").filter { $0.hasPrefix("## ") }
        XCTAssertGreaterThanOrEqual(headings.count, 5)
        let n = markdownWordCount(s.text)
        XCTAssertTrue((250...330).contains(n), "welcome guide has \(n) words")
        XCTAssertTrue((250...330).contains(wordCount(s.text)), "welcome guide raw word count \(wordCount(s.text))")
    }

    func testWelcomeMentionsTheRequiredControls() throws {
        let s = try XCTUnwrap(sample("Welcome"))
        let lower = s.text.lowercased()
        XCTAssertTrue(lower.contains("right side"))
        XCTAssertTrue(lower.contains("left side"))
        XCTAssertTrue(lower.contains("gray bar"))
        XCTAssertTrue(lower.contains("down key"))
        XCTAssertTrue(lower.contains("up key"))
        XCTAssertTrue(lower.contains("listen"))
        XCTAssertTrue(lower.contains("settings"))
        XCTAssertTrue(lower.contains("line length"))
        XCTAssertTrue(lower.contains("font"))
        XCTAssertTrue(lower.contains("device"))
        for banned in ["cure", "treat", "diagnos", "therapy", "guarantee", "dyslexia"] {
            XCTAssertFalse(lower.contains(banned), "welcome guide should not use \"\(banned)\"")
        }
    }

    func testSamplesParseWithTextModel() {
        for s in Samples.all {
            let blocks = TextModel.blocks(from: s.text, markdown: s.isMarkdown)
            XCTAssertFalse(blocks.isEmpty, s.title)
            XCTAssertGreaterThan(TextModel.wordCount(blocks), 200, s.title)
            XCTAssertFalse(TextModel.title(from: s.text, filename: nil).isEmpty, s.title)
        }
        let welcome = Samples.all.first { $0.isMarkdown }
        if let welcome {
            let blocks = TextModel.blocks(from: welcome.text, markdown: true)
            XCTAssertGreaterThanOrEqual(blocks.filter { $0.heading }.count, 5)
            // Heading marks are not words once parsed.
            XCTAssertFalse(blocks.contains { $0.words.contains("##") })
        }
    }

    // MARK: Calibration passages

    func testAtLeastSixPassages() {
        XCTAssertGreaterThanOrEqual(CalibrationContent.passages.count, 6)
    }

    func testPassageIdsAreUnique() {
        let ids = CalibrationContent.passages.map { $0.id }
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(ids.allSatisfy { !$0.isEmpty })
    }

    func testEachPassageIsAboutOneHundredToOneHundredTwentyWords() {
        for p in CalibrationContent.passages {
            let n = wordCount(p.text)
            XCTAssertTrue((100...120).contains(n), "\(p.id) has \(n) words")
            XCTAssertEqual(p.wordCount, n, "\(p.id) wordCount disagrees with whitespace split")
        }
    }

    func testEachPassageHasThreeOptionsAndAValidAnswer() {
        for p in CalibrationContent.passages {
            XCTAssertEqual(p.options.count, 3, p.id)
            XCTAssertTrue(p.options.indices.contains(p.answerIndex), "\(p.id) answerIndex out of range")
            XCTAssertFalse(p.question.trimmingCharacters(in: .whitespaces).isEmpty, p.id)
            XCTAssertTrue(p.question.hasSuffix("?"), p.id)
            XCTAssertTrue(p.options.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, p.id)
            XCTAssertEqual(Set(p.options).count, p.options.count, "\(p.id) has duplicate options")
        }
    }

    func testAnswersAreSpreadAcrossPositions() {
        let positions = Set(CalibrationContent.passages.map { $0.answerIndex })
        XCTAssertEqual(positions, [0, 1, 2], "correct answers should not always sit in the same slot")
    }

    func testNoPassageMentionsDyslexiaReadingOrFonts() {
        for p in CalibrationContent.passages {
            let all = ([p.text, p.question] + p.options).joined(separator: " ").lowercased()
            XCTAssertFalse(all.contains("dyslexia"), "\(p.id) mentions dyslexia")
            XCTAssertFalse(all.contains("dyslexic"), "\(p.id) mentions dyslexic")
            XCTAssertFalse(all.contains("font"), "\(p.id) mentions fonts")
            XCTAssertFalse(all.contains("typeface"), "\(p.id) mentions typefaces")
            XCTAssertFalse(all.contains("reading"), "\(p.id) mentions reading")
        }
    }

    func testPassagesContainNoDigits() {
        for p in CalibrationContent.passages {
            let all = ([p.text, p.question] + p.options).joined(separator: " ")
            XCTAssertFalse(all.contains { $0.isNumber }, "\(p.id) contains a digit")
        }
    }

    func testPassagesHaveSimilarAverageWordLength() {
        let lengths = CalibrationContent.passages.map { averageWordLength($0.text) }
        let spread = (lengths.max() ?? 0) - (lengths.min() ?? 0)
        XCTAssertLessThanOrEqual(spread, 0.3, "average word length spread is \(spread): \(lengths)")
    }

    func testPassagesHaveSimilarSentenceLength() {
        // Rough check that no passage is much choppier or wordier than the others.
        let averages: [Double] = CalibrationContent.passages.map { p in
            let sentences = p.text.split(whereSeparator: { ".!?".contains($0) })
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            return Double(wordCount(p.text)) / Double(max(sentences.count, 1))
        }
        for a in averages {
            XCTAssertTrue((13.0...23.0).contains(a), "average sentence length \(a) is outside 13...23 words")
        }
    }

    func testCorrectAnswerIsStatedInThePassage() {
        // The correct option's key words must mostly appear in the passage, so the answer is stated
        // directly and does not depend on outside knowledge. (Whether the wrong options are equally
        // plausible is a writing judgement and is reviewed by hand, not tested here.)
        let stop: Set<String> = ["a", "an", "the", "and", "of", "in", "on", "she", "he", "for", "to", "her", "his", "by", "at", "or", "next", "each"]
        func keyWords(_ s: String) -> [String] {
            s.lowercased()
                .split(whereSeparator: { !$0.isLetter && $0 != "'" })
                .map(String.init)
                .filter { !stop.contains($0) && $0.count > 2 }
        }
        for p in CalibrationContent.passages {
            let passageWords = Set(keyWords(p.text))
            let correct = keyWords(p.options[p.answerIndex])
            XCTAssertFalse(correct.isEmpty, p.id)
            // Compare on the first four letters so plurals and similar forms still match.
            let hits = correct.filter { w in passageWords.contains { $0.hasPrefix(String(w.prefix(4))) } }
            XCTAssertGreaterThanOrEqual(Double(hits.count) / Double(correct.count), 0.5,
                                        "\(p.id): the correct option is not clearly stated in the passage")
        }
    }

    func testCalibrationPlanWorksWithTheBundledPassages() {
        let fonts = ["atkinson", "lexend", "literata", "system"]
        let plan = Calibration.plan(fontIds: fonts, passages: CalibrationContent.passages, seed: 42)
        XCTAssertEqual(plan.count, fonts.count)
        XCTAssertEqual(Set(plan.map { $0.fontId }), Set(fonts))
        let ids = Set(CalibrationContent.passages.map { $0.id })
        XCTAssertTrue(plan.allSatisfy { ids.contains($0.passageId) })
        XCTAssertEqual(Set(plan.map { $0.passageId }).count, plan.count, "each font should get a different passage")
    }
}
