import XCTest
@testable import DRCore

final class ReadingTextTests: XCTestCase {
    private func text(_ s: String, pictures: [DocumentPicture] = []) -> ReadingText {
        ReadingText(blocks: TextModel.blocks(from: s, markdown: false), pictures: pictures)
    }
    private func picture(_ name: String, _ alt: String = "") -> DocumentPicture { DocumentPicture(file: name, width: 8, height: 6, alt: alt) }

    /// Sentences of all lengths with everything that makes ending one hard.
    private func untidyWords(_ count: Int, seed start: UInt64, stops: Bool = true) -> [String] {
        var seed = start
        func random(_ n: Int) -> Int { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return Int(seed % UInt64(n)) }
        let plain = ["word", "Word", "a", "I", "it’s", "e.g.", "Mr.", "3.14", "1.", "né", "-", "—", "“", "(so", "etc."]
        let ends = ["end.", "end!", "End?”", "»", "”", ")", "…", "。", "end.)", "J.", "I."]
        return (0..<count).map { _ in stops && random(7) == 0 ? ends[random(ends.count)] : plain[random(stops ? plain.count : 5)] }
    }

    // MARK: Words

    func testWordsByGlobalNumber() {
        let t = text("# One two\n\nthree four five\n\nsix")
        XCTAssertEqual(t.total, 6)
        XCTAssertEqual((-1...6).map { t.blockIndex(of: $0) }, [nil, 0, 0, 1, 1, 1, 2, nil])
        XCTAssertEqual((-1...6).map { t.token($0) }, [nil, "One", "two", "three", "four", "five", "six", nil])
        XCTAssertEqual(t.tokens(1..<4), ["two", "three", "four"])
        XCTAssertEqual(t.tokens(-9..<99), ["One", "two", "three", "four", "five", "six"])
        XCTAssertEqual(t.tokens(3..<3), [])
        XCTAssertEqual(t.tokens(6..<9), [])
        XCTAssertNil(t.token(.max)); XCTAssertNil(t.token(.min))
    }

    func testNoText() {
        let t = ReadingText(blocks: [])
        XCTAssertEqual(t.total, 0)
        XCTAssertNil(t.blockIndex(of: 0)); XCTAssertNil(t.token(0)); XCTAssertNil(t.sentence(at: 0)); XCTAssertNil(t.picture(0))
        XCTAssertEqual(t.tokens(0..<5), [])
        XCTAssertEqual(t.utterance(from: 0), 0..<0)
        XCTAssertEqual(t.utterance(from: 7), 0..<0)
        XCTAssertTrue(t.startsSentence(0))
        XCTAssertNil(t.sentenceStart(in: 0..<9))
        XCTAssertEqual(t.snippet(at: 0), "")
    }

    // MARK: Sentences

    func testSentencesAreThoseOfTheWholeDocument() {
        for seed in 1...20 as ClosedRange<UInt64> {
            var blocks: [Block] = [], start = 0
            for i in 0..<12 {
                let words = untidyWords(1 + Int(seed) * i % 60, seed: seed &* 7919 &+ UInt64(i))
                blocks.append(Block(heading: i % 5 == 0, start: start, words: words))
                start += words.count
            }
            let t = ReadingText(blocks: blocks)
            let all = TextModel.sentenceRanges(blocks, overlapping: 0..<start)
            for r in all { for w in r { XCTAssertEqual(t.sentence(at: w), r) } }
            for w in 0..<start { XCTAssertEqual(t.startsSentence(w), all.contains { $0.lowerBound == w }) }
        }
        XCTAssertTrue(text("a b.").startsSentence(-1) && text("a b.").startsSentence(2), "nothing is cut outside the text")
    }

    /// A text without blank lines is one paragraph of a whole book. It must not be slower, nor cut differently.
    func testAParagraphOfAWholeBook() {
        let words = untidyWords(60_000, seed: 77)
        let block = Block(heading: false, start: 10, words: words)
        let t = ReadingText(blocks: [Block(heading: true, start: 0, words: Array(repeating: "T", count: 10)), block])
        let all = TextModel.sentenceRanges([block], overlapping: 10..<60_010)
        XCTAssertGreaterThan(all.count, 1_000)
        let started = Date()
        for r in all where r.count <= 900 { for w in [r.lowerBound, r.upperBound - 1, (r.lowerBound + r.upperBound) / 2] { XCTAssertEqual(t.sentence(at: w), r) } }
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
    }

    func testAVeryLongRunWithoutSentenceEndsIsCutTheSameWayEverywhere() {
        // 2,500 words and an end, 7,321 words and an end, 41 words.
        let words = untidyWords(2_500, seed: 3, stops: false) + ["end.", "Then"] + untidyWords(7_320, seed: 4, stops: false) + ["End.", "The"]
            + Array(repeating: "last", count: 40)
        let t = ReadingText(blocks: [Block(heading: false, start: 0, words: words)])
        var at = 0, pieces: [Range<Int>] = []
        while let r = t.sentence(at: at) {
            XCTAssertEqual(r.lowerBound, at, "pieces join up")
            pieces.append(r)
            at = r.upperBound
        }
        XCTAssertEqual(at, t.total)
        XCTAssertTrue(pieces.allSatisfy { $0.count <= 2_000 && !$0.isEmpty }, "\(pieces)")
        XCTAssertTrue(pieces.contains { $0.upperBound == 2_501 } && pieces.contains { $0.upperBound == 9_823 }, "real ends stay ends")
        for r in pieces { for w in stride(from: r.lowerBound, to: r.upperBound, by: 97) { XCTAssertEqual(t.sentence(at: w), r) } }
        XCTAssertTrue(t.isCutForLength(pieces[1].lowerBound))
        XCTAssertFalse(t.isCutForLength(0)); XCTAssertFalse(t.isCutForLength(2_501)); XCTAssertFalse(t.isCutForLength(-1))
    }

    func testTheFirstSentenceStartOnALine() {
        let t = text("One two. Three four five.\n\nSix.")
        XCTAssertEqual(t.sentenceStart(in: 0..<2), 0)
        XCTAssertEqual(t.sentenceStart(in: 1..<4), 2)
        XCTAssertNil(t.sentenceStart(in: 3..<5))
        XCTAssertEqual(t.sentenceStart(in: 3..<6), 5)
        XCTAssertNil(t.sentenceStart(in: 4..<4))
        XCTAssertEqual(t.sentenceStart(in: -4..<99), 0)
    }

    // MARK: Utterances

    func testUtterancesAreWholeSentencesAndCoverTheText() {
        let words = untidyWords(9_000, seed: 21)
        let t = ReadingText(blocks: stride(from: 0, to: 9_000, by: 450).map { Block(heading: false, start: $0, words: Array(words[$0..<($0 + 450)])) })
        for target in [1, 20, 350, 5_000] {
            var at = 0
            while at < t.total {
                let u = t.utterance(from: at, target: target)
                XCTAssertEqual(u.lowerBound, at)
                XCTAssertGreaterThan(u.count, 0)
                XCTAssertTrue(t.startsSentence(u.upperBound), "cut inside a sentence")
                if let first = t.sentence(at: at), first.count <= 2 * target { XCTAssertLessThanOrEqual(u.count, 2 * target) }
                at = u.upperBound
            }
            XCTAssertEqual(at, t.total)
        }
    }

    func testUtterancesAtTheEdges() {
        let t = text("One two three. Four five six. Seven eight.")
        XCTAssertEqual(t.utterance(from: 1, target: 2), 1..<3, "from the middle of a sentence to its end")
        XCTAssertEqual(t.utterance(from: 0, target: 4), 0..<6)
        XCTAssertEqual(t.utterance(from: 0), 0..<8)
        XCTAssertEqual(t.utterance(from: 8), 8..<8)
        XCTAssertEqual(t.utterance(from: 99), 8..<8)
        XCTAssertEqual(t.utterance(from: -5), 0..<8)
        XCTAssertEqual(t.utterance(from: 0, target: .max), 0..<8, "an absurd target must not overflow")
        XCTAssertEqual(t.utterance(from: 0, target: .min), 0..<3)
        XCTAssertEqual(t.utterance(from: .max), 8..<8)
    }

    // MARK: Pictures

    func testPicturesByOrder() {
        let p = TextModel.pictureWord
        let t = text("one\n\n\(p)\n\ntwo \(p) three\n\n\(p)", pictures: [picture("a.jpg"), picture("b.jpg")])
        XCTAssertEqual(t.pictureWords, [1, 5])
        XCTAssertEqual((-1...6).map { t.picture($0)?.file }, [nil, nil, "a.jpg", nil, nil, nil, "b.jpg", nil])
        XCTAssertEqual((0..<6).filter(t.isPicture), [1, 5])
        XCTAssertEqual(t.readableTotal, 4)
        XCTAssertEqual(t.sentence(at: 1), 1..<2, "a picture is a sentence of its own")
    }

    /// When the numbers differ, no picture is certain to be the right one. Then there are none, and nothing else changes.
    func testNoPicturesWhenTheNumbersDiffer() {
        let p = TextModel.pictureWord, s = "one\n\n\(p)\n\ntwo"
        for pictures in [[], [picture("a.jpg"), picture("b.jpg")]] {
            let t = text(s, pictures: pictures)
            XCTAssertEqual(t.pictureWords, [])
            XCTAssertFalse(t.isPicture(1))
            XCTAssertNil(t.picture(1))
            XCTAssertEqual(t.total, 3)
            XCTAssertEqual(t.token(1), p)
        }
        XCTAssertEqual(text("one", pictures: [picture("a.jpg")]).pictureWords, [])
    }

    // MARK: Places

    func testSnippets() {
        let p = TextModel.pictureWord
        let t = text("Alice was beginning to get very tired of sitting.\n\n\(p)\n\nThe end.", pictures: [picture("a.jpg")])
        XCTAssertEqual(t.snippet(at: 0), "Alice was beginning to get very tired of…")
        XCTAssertEqual(t.snippet(at: 1, words: 3), "was beginning to…")
        XCTAssertEqual(t.snippet(at: 6), "tired of sitting.")
        XCTAssertEqual(t.snippet(at: 9), "The end.", "a picture has no words, so the next ones stand for it")
        XCTAssertEqual(t.snippet(at: 500), "end.")
        XCTAssertEqual(t.snippet(at: -3, words: 1), "Alice…")
        XCTAssertEqual(t.snippet(at: 0, words: -7), "Alice…")
        XCTAssertEqual(text(String(repeating: "山", count: 400)).snippet(at: 0).count, 60)
        XCTAssertEqual(text(p, pictures: [picture("a.jpg")]).snippet(at: 0), "")
        XCTAssertEqual(text("The end.\n\n\(p)", pictures: [picture("a.jpg")]).snippet(at: 2), "end.", "a picture at the very end")
    }

    func testManyThreadsMayAskAtOnce() {
        let words = untidyWords(4_000, seed: 9)
        let blocks = (0..<40).map { Block(heading: false, start: $0 * 100, words: Array(words[($0 * 100)..<($0 * 100 + 100)])) }
        let t = ReadingText(blocks: blocks)
        let all = TextModel.sentenceRanges(blocks, overlapping: 0..<4_000)
        let failures = NSLock(); nonisolated(unsafe) var wrong = 0
        DispatchQueue.concurrentPerform(iterations: 8) { k in
            for i in 0..<800 {
                let w = (i * 37 + k * 511) % 4_000
                if t.sentence(at: w) != TextModel.sentence(containing: w, in: all) { failures.lock(); wrong += 1; failures.unlock() }
            }
        }
        XCTAssertEqual(wrong, 0)
    }
}
