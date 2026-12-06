import XCTest
@testable import DRCore

final class SpeechPlanTests: XCTestCase {
    private let tricky = ["café", "cafe\u{301}", "😀", "“Hello,”", "日本語", "𠮷野家", "don’t", "👨‍👩‍👧", "end."]

    func testOffsetsForASCII() {
        XCTAssertEqual(SpeechPlan.offsets(for: ["a", "bb", "ccc"]), [0, 2, 5])
        XCTAssertEqual(SpeechPlan.offsets(for: []), [])
        XCTAssertEqual(SpeechPlan.offsets(for: ["only"]), [0])
    }

    func testOffsetsAreUTF16UnitsForAccentsEmojiQuotesAndCJK() {
        let joined = tricky.joined(separator: " ")
        let offsets = SpeechPlan.offsets(for: tricky)
        XCTAssertEqual(offsets.count, tricky.count)
        for (i, w) in tricky.enumerated() {
            let end = offsets[i] + w.utf16.count
            XCTAssertEqual(utf16Slice(joined, offsets[i]..<end), w, "word \(i)")
        }
        // 😀 is a surrogate pair, so the word after it starts 3 units later (2 + space).
        XCTAssertEqual(offsets[3] - offsets[2], 3)
        // “Hello,” is 8 BMP units, so the next word starts 9 later.
        XCTAssertEqual(offsets[4] - offsets[3], 9)
        // They are NOT character (grapheme) counts: the family emoji is one Character but 8 units.
        XCTAssertEqual(tricky[7].count, 1)
        XCTAssertEqual(tricky[7].utf16.count, 8)
    }

    func testWordIndexAtEveryUTF16PositionLandsOnTheRightWord() {
        let joined = tricky.joined(separator: " ")
        let offsets = SpeechPlan.offsets(for: tricky)
        for p in 0..<joined.utf16.count {
            let i = SpeechPlan.wordIndex(atUTF16: p, offsets: offsets)
            let start = offsets[i]
            let end = start + tricky[i].utf16.count
            XCTAssertTrue(p >= start && p <= end, "position \(p) -> word \(i) (\(start)...\(end))")
        }
    }

    func testWordIndexEdges() {
        let offsets = [0, 4, 9, 15]
        XCTAssertEqual(SpeechPlan.wordIndex(atUTF16: 0, offsets: offsets), 0)
        XCTAssertEqual(SpeechPlan.wordIndex(atUTF16: 3, offsets: offsets), 0)
        XCTAssertEqual(SpeechPlan.wordIndex(atUTF16: 4, offsets: offsets), 1)
        XCTAssertEqual(SpeechPlan.wordIndex(atUTF16: 14, offsets: offsets), 2)
        XCTAssertEqual(SpeechPlan.wordIndex(atUTF16: 15, offsets: offsets), 3)
        XCTAssertEqual(SpeechPlan.wordIndex(atUTF16: 999, offsets: offsets), 3)
        XCTAssertEqual(SpeechPlan.wordIndex(atUTF16: -7, offsets: offsets), 0)
        XCTAssertEqual(SpeechPlan.wordIndex(atUTF16: 5, offsets: []), 0)
        XCTAssertEqual(SpeechPlan.wordIndex(atUTF16: 5, offsets: [0]), 0)
    }

    func testWordIndexAgreesWithTextModelRanges() {
        let words = ["alpha", "bêta", "γάμμα", "😀", "end."]
        let block = Block(heading: false, start: 0, words: words)
        let r = TextModel.render([block], words: 0..<words.count)
        XCTAssertEqual(SpeechPlan.offsets(for: words), r.wordRanges.map(\.lowerBound))
    }

    func testFallbackDelay() {
        XCTAssertEqual(SpeechPlan.fallbackDelay, 0.7)
    }

    // MARK: Estimated durations

    func testEstimatedDurationsBasics() {
        let words = ["The", "quick", "brown", "fox."]
        let d = SpeechPlan.estimatedDurations(words: words, rate: 1.0)
        XCTAssertEqual(d.count, words.count)
        XCTAssertTrue(d.allSatisfy { $0 >= 0.09 && $0.isFinite })
        XCTAssertEqual(SpeechPlan.estimatedDurations(words: [], rate: 1.0), [])
    }

    func testFasterRateMeansShorterWords() {
        let words = ["Reading", "takes", "a", "little", "while,", "doesn't", "it?"]
        let slow = SpeechPlan.estimatedDurations(words: words, rate: 0.6)
        let normal = SpeechPlan.estimatedDurations(words: words, rate: 1.0)
        let fast = SpeechPlan.estimatedDurations(words: words, rate: 1.4)
        XCTAssertGreaterThan(slow.reduce(0, +), normal.reduce(0, +))
        XCTAssertGreaterThan(normal.reduce(0, +), fast.reduce(0, +))
    }

    func testPausesAfterSentenceEndsAndCommas() {
        let plain = SpeechPlan.estimatedDurations(words: ["house", "house", "house"], rate: 1)[0]
        let comma = SpeechPlan.estimatedDurations(words: ["house,", "house", "house"], rate: 1)[0]
        let stop = SpeechPlan.estimatedDurations(words: ["house.", "house", "house"], rate: 1)[0]
        let quoted = SpeechPlan.estimatedDurations(words: ["house.”", "house", "house"], rate: 1)[0]
        let cjk = SpeechPlan.estimatedDurations(words: ["家。", "家", "家"], rate: 1)[0]
        XCTAssertGreaterThan(comma, plain)
        XCTAssertGreaterThan(stop, comma)
        XCTAssertEqual(quoted, stop, accuracy: 1e-9, "closing quotes do not hide the full stop")
        XCTAssertGreaterThan(cjk, SpeechPlan.estimatedDurations(words: ["家", "家", "家"], rate: 1)[0])
    }

    func testLongerWordsTakeLonger() {
        let d = SpeechPlan.estimatedDurations(words: ["a", "extraordinarily", "it"], rate: 1)
        XCTAssertGreaterThan(d[1], d[0])
        XCTAssertGreaterThan(d[1], d[2])
    }

    func testNonLatinWordsAreNotTreatedAsEmpty() {
        let d = SpeechPlan.estimatedDurations(words: ["日本語の文章", "Привет", "γειά"], rate: 1)
        let floor = 0.09
        XCTAssertTrue(d.allSatisfy { $0 > floor + 0.05 }, "\(d)")
    }

    func testAboutOneHundredSixtyFiveWordsPerMinuteAtNormalRate() {
        let words = Array(repeating: "hello", count: 165)
        let total = SpeechPlan.estimatedDurations(words: words, rate: 1.0).reduce(0, +)
        XCTAssertEqual(total, 60, accuracy: 6)
    }

    func testBadRatesAreSafe() {
        for r in [0.0, -2.0, .nan, .infinity] {
            let d = SpeechPlan.estimatedDurations(words: ["one", "two."], rate: r)
            XCTAssertTrue(d.allSatisfy { $0.isFinite && $0 > 0 }, "\(r)")
        }
    }

    // MARK: AV rate

    func testAVRateAtNormalSpeedIsTheSystemDefault() {
        XCTAssertEqual(SpeechPlan.avRate(for: 1.0), 0.5)
    }

    func testAVRateIsStrictlyIncreasingAcrossTheRange() {
        // CONTRACT-R4: 0.7x ... 2.0x in 0.05 steps (27 steps), every step faster than the one before.
        var last: Float = -1
        for step in 0...26 {
            let r = 0.7 + Double(step) * 0.05
            let v = SpeechPlan.avRate(for: r)
            XCTAssertGreaterThan(v, last, "rate \(r)")
            XCTAssertTrue(SpeechPlan.avRateBounds.contains(v), "rate \(r)")
            last = v
        }
        XCTAssertLessThan(SpeechPlan.avRate(for: 0.7), 0.5)
        XCTAssertGreaterThan(SpeechPlan.avRate(for: 2.0), 0.5)
        XCTAssertEqual(SpeechPlan.avRate(for: 0.7), 0.38, accuracy: 1e-6)
        XCTAssertEqual(SpeechPlan.avRate(for: 2.0), 0.75, accuracy: 1e-6)
    }

    func testAVRateIsClampedAndNeverNaN() {
        XCTAssertEqual(SpeechPlan.avRate(for: 100), SpeechPlan.avRate(for: 2.0))
        XCTAssertEqual(SpeechPlan.avRate(for: -100), SpeechPlan.avRate(for: 0.7))
        XCTAssertEqual(SpeechPlan.avRate(for: .nan), 0.5)
        XCTAssertEqual(SpeechPlan.avRate(for: .infinity), 0.5)
    }
}
