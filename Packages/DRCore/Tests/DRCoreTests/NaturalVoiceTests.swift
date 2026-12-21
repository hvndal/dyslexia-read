import Foundation
import XCTest
@testable import DRCore

final class NaturalVoiceTests: XCTestCase {
    func testPreparedTextMatchesTheOfficialProcessor() {
        for row in naturalVoiceGolden {
            let ours = NaturalVoiceText.prepare(row.input, language: row.lang)
            // Scalar by scalar: Swift strings call composed and decomposed letters equal, the model does not.
            XCTAssertEqual(Array(ours.unicodeScalars), Array(row.output.unicodeScalars), row.input)
        }
    }

    func testIdsSkipUnknownCharacters() {
        var indexer = [Int](repeating: -1, count: 128)
        indexer[97] = 5
        XCTAssertEqual(NaturalVoiceText.ids(for: "aba€", indexer: indexer), [5, 5])
    }

    func testPiecesKeepEveryWordAndPreferSentenceEnds() {
        let words = ["One", "two.", "Three", "four", "five."]
        XCTAssertEqual(NaturalVoiceText.pieces(of: words, limit: 18), [0..<2, 2..<5])
        XCTAssertEqual(NaturalVoiceText.pieces(of: words, limit: 1000), [0..<5])
        let long = [String](repeating: "word", count: 50)
        let pieces = NaturalVoiceText.pieces(of: long, limit: 30)
        XCTAssertEqual(pieces.flatMap { Array($0) }, Array(0..<50))
        XCTAssertTrue(pieces.allSatisfy { $0.count <= 6 })
    }

    func testWordStartsFillTheAudio() {
        let starts = NaturalVoiceText.wordStarts(words: ["a", "longer", "word."], seconds: 3)
        XCTAssertEqual(starts.first, 0)
        XCTAssertEqual(starts, starts.sorted())
        XCTAssertLessThan(starts.last!, 3)
    }

    func testVoiceIdsAndLanguages() {
        XCTAssertEqual(NaturalVoice.style(fromVoiceId: NaturalVoice.voiceId(style: "M1")), "M1")
        XCTAssertNil(NaturalVoice.style(fromVoiceId: "com.apple.voice.premium"))
        XCTAssertEqual(NaturalVoice.language(for: "pt-BR"), "pt")
        XCTAssertNil(NaturalVoice.language(for: "ca"))
        XCTAssertNil(NaturalVoice.language(for: nil))
        XCTAssertEqual(NaturalVoice.files.filter { $0.path.hasPrefix("voice_styles/") }.count, NaturalVoice.styles.count)
    }
}
