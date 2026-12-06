import XCTest
@testable import DRCore

/// Sentence splitting (CONTRACT-R4 section 3) over real `TextModel.blocks` output, in six languages.
final class R4SentenceTests: XCTestCase {
    /// The sentences of `raw` as strings (words joined by single spaces).
    private func sentences(_ raw: String, markdown: Bool = false) -> [String] {
        let blocks = TextModel.blocks(from: raw, markdown: markdown)
        let words = blocks.flatMap(\.words)
        let ranges = TextModel.sentenceRanges(blocks, overlapping: 0..<words.count)
        // Every word belongs to exactly one sentence, in order.
        XCTAssertEqual(ranges.first?.lowerBound ?? 0, 0)
        for (a, b) in zip(ranges, ranges.dropFirst()) { XCTAssertEqual(a.upperBound, b.lowerBound) }
        XCTAssertEqual(ranges.last?.upperBound ?? 0, words.count)
        return ranges.map { words[$0].joined(separator: " ") }
    }

    // MARK: English

    func testEnglishBasics() {
        XCTAssertEqual(sentences("The cat sat. The dog ran! Did it stop? Yes."),
                       ["The cat sat.", "The dog ran!", "Did it stop?", "Yes."])
    }

    func testEnglishAbbreviationsInitialsAndDecimals() {
        XCTAssertEqual(sentences("Mr. Smith met Dr. Jones at 3.30 today. Bring fruit, e.g. Apples or pears. It costs $4.50. J. K. Rowling wrote it."),
                       ["Mr. Smith met Dr. Jones at 3.30 today.", "Bring fruit, e.g. Apples or pears.", "It costs $4.50.",
                        "J. K. Rowling wrote it."])
    }

    func testEnglishQuotesAndLowercaseContinuation() {
        XCTAssertEqual(sentences("\"Why?\" she asked. \"Stop.\" Then he left. It weighs approx. three kilos... maybe more. Done."),
                       ["\"Why?\" she asked.", "\"Stop.\"", "Then he left.", "It weighs approx. three kilos... maybe more.", "Done."])
    }

    func testThePronounIEndsASentence() {
        XCTAssertEqual(sentences("So am I. Then we left. Ask J. Smith."), ["So am I.", "Then we left.", "Ask J. Smith."])
    }

    func testParagraphsAndHeadingsAlwaysEndASentence() {
        let raw = "# A heading\n\nFirst paragraph has no stop\n\nSecond one. Has two"
        XCTAssertEqual(sentences(raw, markdown: true),
                       ["A heading", "First paragraph has no stop", "Second one.", "Has two"])
    }

    func testListNumberAtParagraphStartIsNotASentence() {
        XCTAssertEqual(sentences("1. Open the app. Then read.\n\nIt was 2024. Then came 2025."),
                       ["1. Open the app.", "Then read.", "It was 2024.", "Then came 2025."])
    }

    // MARK: French (spacing before ? ! : ; and inside « »)

    func testFrenchNoBreakSpacesAndGuillemets() {
        // Typed with no-break spaces (U+00A0 and U+202F), as French publishers do.
        let raw = "« Bonjour\u{00A0}! » dit-il. Vraiment\u{202F}? M. Dupont arrive. Il est là\u{00A0}: c’est bien."
        // TextModel keeps the punctuation glued to its word (the narrow NBSP comes back as a plain NBSP).
        XCTAssertEqual(sentences(raw),
                       ["« Bonjour\u{00A0}! » dit-il.", "Vraiment\u{00A0}?", "M. Dupont arrive.", "Il est là\u{00A0}: c’est bien."])
    }

    func testFrenchWithPlainSpacesBeforePunctuationAndClosingGuillemet() {
        // Typed with ordinary spaces: the lone "?" and "»" stay with their sentence.
        let raw = "Tu viens ? « Oui. » Mme Martin sourit."
        XCTAssertEqual(sentences(raw), ["Tu viens ?", "« Oui. »", "Mme Martin sourit."])
    }

    // MARK: Spanish (inverted marks)

    func testSpanishInvertedMarks() {
        let raw = "¿Vienes mañana? ¡Claro que sí! La Sra. García llega a las 5. Si vienes, ¿me llamas? —preguntó él."
        XCTAssertEqual(sentences(raw),
                       ["¿Vienes mañana?", "¡Claro que sí!", "La Sra. García llega a las 5.", "Si vienes, ¿me llamas? —preguntó él."])
    }

    // MARK: German (capitalised nouns after abbreviations)

    func testGermanAbbreviations() {
        let raw = "Wir kaufen Obst, z.B. Äpfel und Birnen. Das kostet ca. 20 Euro. Dr. Weber kommt um 3 Uhr. Gut."
        XCTAssertEqual(sentences(raw),
                       ["Wir kaufen Obst, z.B. Äpfel und Birnen.", "Das kostet ca. 20 Euro.", "Dr. Weber kommt um 3 Uhr.", "Gut."])
    }

    // MARK: Italian

    func testItalianAbbreviationsAndEllipsis() {
        let raw = "Il Sig. Rossi e il Dott. Bianchi parlano… Poi escono. Costa 2,50 euro. Va bene?"
        XCTAssertEqual(sentences(raw),
                       ["Il Sig. Rossi e il Dott. Bianchi parlano…", "Poi escono.", "Costa 2,50 euro.", "Va bene?"])
    }

    // MARK: Portuguese

    func testPortugueseAbbreviationsAndQuotes() {
        let raw = "O Sr. Silva disse: “Vamos embora.” Ela respondeu que não. A Dra. Costa concordou!"
        XCTAssertEqual(sentences(raw),
                       ["O Sr. Silva disse: “Vamos embora.”", "Ela respondeu que não.", "A Dra. Costa concordou!"])
    }

    // MARK: Over RenderedText

    func testRenderedSentencesAreGlobalAndCarryUTF16Ranges() {
        let blocks = TextModel.blocks(from: "Zero one. Two three four.\n\nFive é six? Seven.", markdown: false)
        let all = TextModel.wordCount(blocks)
        let rendered = TextModel.render(blocks, words: 0..<all)
        let ranges = TextModel.sentenceRanges(rendered)
        XCTAssertEqual(ranges, [0..<2, 2..<5, 5..<8, 8..<9])
        let spans = TextModel.sentenceSpans(rendered)
        XCTAssertEqual(spans.map(\.words), ranges)
        XCTAssertEqual(spans.map { utf16Slice(rendered.string, $0.utf16) },
                       ["Zero one.", "Two three four.", "Five é six?", "Seven."])
    }

    func testRenderedWindowStartingMidSentenceGivesAPartialFirstSpan() {
        let blocks = TextModel.blocks(from: "Zero one two. Three four five. Six seven.", markdown: false)
        let rendered = TextModel.render(blocks, words: 1..<8)
        XCTAssertEqual(rendered.firstWord, 1)
        let ranges = TextModel.sentenceRanges(rendered)
        XCTAssertEqual(ranges, [1..<3, 3..<6, 6..<8])
        XCTAssertEqual(TextModel.sentence(containing: 4, in: ranges), 3..<6)
        XCTAssertEqual(TextModel.sentence(containing: 1, in: ranges), 1..<3)
        XCTAssertNil(TextModel.sentence(containing: 0, in: ranges))
        XCTAssertNil(TextModel.sentence(containing: 8, in: ranges))
    }

    func testBlockSentencesAreNeverCutAtTheWindowEdges() {
        let blocks = TextModel.blocks(from: "Zero one two. Three four five. Six seven.", markdown: false)
        XCTAssertEqual(TextModel.sentenceRanges(blocks, overlapping: 4..<5), [3..<6])
        XCTAssertEqual(TextModel.sentenceRanges(blocks, overlapping: 2..<4), [0..<3, 3..<6])
        XCTAssertEqual(TextModel.sentenceRanges(blocks, overlapping: 50..<60), [])
        XCTAssertEqual(TextModel.sentenceRanges(blocks, overlapping: 3..<3), [])
    }

    func testEmptyInputs() {
        XCTAssertEqual(TextModel.sentenceRanges(words: [], paragraphStarts: [0]), [])
        let rendered = TextModel.render([], words: 0..<0)
        XCTAssertEqual(TextModel.sentenceRanges(rendered), [])
        XCTAssertEqual(TextModel.sentenceSpans(rendered), [])
        XCTAssertEqual(TextModel.sentenceRanges(words: ["one"], paragraphStarts: []), [0..<1])
    }

    func testCJKFullStopEndsASentenceWithoutCase() {
        XCTAssertEqual(TextModel.sentenceRanges(words: ["今日は。", "明日も。"], paragraphStarts: [0]), [0..<1, 1..<2])
    }
}
