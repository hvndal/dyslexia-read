import XCTest
@testable import DRCore

final class ReadingTilesTests: XCTestCase {
    /// Paragraphs of 3 to 140 words, with a heading and a picture now and then.
    private func book(paragraphs: Int, seed start: UInt64 = 7) -> ReadingText {
        var seed = start
        func random(_ n: Int) -> Int { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return Int(seed % UInt64(n)) }
        var parts: [String] = []
        for p in 0..<paragraphs {
            if p % 29 == 0 { parts.append("# Part \(p)"); continue }
            if p % 31 == 5 { parts.append(TextModel.pictureWord); continue }
            parts.append((0..<(3 + random(138))).map { $0 % 9 == 8 ? "end." : ($0 % 9 == 0 ? "The" : "word") }.joined(separator: " "))
        }
        return ReadingText(blocks: TextModel.blocks(from: parts.joined(separator: "\n\n"), markdown: false))
    }

    private func assertCovers(_ tiles: [Range<Int>], _ text: ReadingText, _ note: String = "") {
        XCTAssertEqual(tiles.first?.lowerBound, 0, note)
        XCTAssertEqual(tiles.last?.upperBound, text.total, note)
        XCTAssertTrue(zip(tiles, tiles.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound }, note)
        XCTAssertTrue(tiles.allSatisfy { !$0.isEmpty }, note)
    }

    // MARK: Cutting

    func testTilesAreWholeParagraphs() {
        let text = book(paragraphs: 400), tiles = ReadingTiles.cut(text)
        assertCovers(tiles, text)
        let starts = Set(text.blocks.map(\.start))
        XCTAssertTrue(tiles.allSatisfy { starts.contains($0.lowerBound) })
        XCTAssertTrue(tiles.dropLast().allSatisfy { (ReadingTiles.target..<(ReadingTiles.target + 141)).contains($0.count) }, "\(tiles.map(\.count))")
    }

    func testAnEndlessParagraphIsCutAtSentenceEnds() {
        let words = (0..<30_000).map { $0 % 13 == 12 ? "end." : ($0 % 13 == 0 ? "The" : "word") }
        let text = ReadingText(blocks: [Block(heading: true, start: 0, words: ["T"]), Block(heading: false, start: 1, words: words), Block(heading: false, start: 30_001, words: ["e"])])
        let tiles = ReadingTiles.cut(text)
        assertCovers(tiles, text)
        XCTAssertTrue(tiles.allSatisfy { $0.count <= TextModel.windowSize && text.startsSentence($0.lowerBound) })
        XCTAssertEqual(tiles.first, 0..<1)
        XCTAssertEqual(tiles.last, 30_001..<30_002, "what follows starts a tile of its own")
        let endless = ReadingText(blocks: [Block(heading: false, start: 0, words: Array(repeating: "word", count: 9_000))])
        let cut = ReadingTiles.cut(endless)
        assertCovers(cut, endless)
        XCTAssertTrue(cut.allSatisfy { $0.count <= TextModel.windowSize })
        XCTAssertLessThanOrEqual(cut.count, 7)
    }

    func testEdges() {
        XCTAssertEqual(ReadingTiles.cut(ReadingText(blocks: [])), [])
        XCTAssertEqual(ReadingTiles.cut(ReadingText(blocks: TextModel.blocks(from: "one", markdown: false))), [0..<1])
        XCTAssertEqual(ReadingTiles.cut(ReadingText(blocks: TextModel.blocks(from: TextModel.pictureWord, markdown: false))), [0..<1])
        let text = book(paragraphs: 60)
        for (target, limit) in [(0, 0), (-4, -9), (1, 1), (.max, .max), (.max, 7), (3, .max), (100, 90)] {
            let tiles = ReadingTiles.cut(text, target: target, limit: limit)
            assertCovers(tiles, text, "target \(target), limit \(limit)")
            XCTAssertTrue(tiles.allSatisfy { $0.count <= max(1, limit) })
        }
    }

    func testFindingATile() {
        let text = book(paragraphs: 120), tiles = ReadingTiles.cut(text)
        for word in 0..<text.total { XCTAssertTrue(tiles[ReadingTiles.index(of: word, in: tiles)].contains(word)) }
        XCTAssertEqual(ReadingTiles.index(of: -3, in: tiles), 0)
        XCTAssertEqual(ReadingTiles.index(of: .max, in: tiles), tiles.count - 1)
        XCTAssertEqual(ReadingTiles.index(of: 4, in: []), 0)
    }

    func testAMillionWordsAreCutQuickly() {
        var blocks: [Block] = [], start = 0
        let words = Array(repeating: "word", count: 90)
        while start < 1_000_000 { blocks.append(Block(heading: false, start: start, words: words)); start += 90 }
        let started = Date()
        let tiles = ReadingTiles.cut(ReadingText(blocks: blocks))
        var heights = TileHeights(estimates: tiles.map { Double($0.count) })
        for i in tiles.indices { heights.measure(Double(i % 900), at: i) }
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
        XCTAssertEqual(tiles.count, blocks.count / 4 + (blocks.count % 4 == 0 ? 0 : 1))
    }

    // MARK: Heights

    func testTopsAndLookUpsAgreeWithPlainSums() {
        var seed: UInt64 = 3
        func random(_ n: Int) -> Int { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return Int(seed % UInt64(n)) }
        for count in [1, 2, 3, 7, 8, 9, 100, 1_000] {
            var plain = (0..<count).map { Double($0 % 7) + 1 }
            var heights = TileHeights(estimates: plain)
            XCTAssertEqual(heights.measured, Array(repeating: false, count: count))
            for _ in 0..<(count * 2) {
                let i = random(count), h = Double(random(4_000)) / 8
                XCTAssertEqual(heights.measure(h, at: i), h - plain[i], accuracy: 1e-9)
                plain[i] = h
                XCTAssertTrue(heights.measured[i])
            }
            var top = 0.0
            for i in 0..<count {
                XCTAssertEqual(heights.top(of: i), top, accuracy: 1e-6)
                if plain[i] > 0.02 {
                    XCTAssertEqual(heights.tile(atY: top + 0.01), i)
                    XCTAssertEqual(heights.tile(atY: top + plain[i] - 0.01), i)
                }
                top += plain[i]
            }
            XCTAssertEqual(heights.total, top, accuracy: 1e-6)
            XCTAssertEqual(heights.top(of: count), top, accuracy: 1e-6)
            XCTAssertEqual(heights.heights, plain)
        }
    }

    func testHeightsAtTheEdges() {
        var h = TileHeights(estimates: [10, .nan, -5, .infinity, 5])
        XCTAssertEqual(h.heights, [10, 0, 0, 0, 5])
        XCTAssertEqual(h.total, 15)
        XCTAssertEqual([-9, 0, 9.9, 10, 14.9, 15, 1e9, .infinity, .nan, -.infinity].map { h.tile(atY: $0) }, [0, 0, 0, 4, 4, 4, 4, 4, 0, 0])
        XCTAssertEqual(h.top(of: -4), 0)
        XCTAssertEqual(h.top(of: 99), 15)
        XCTAssertEqual(h.measure(7, at: 5), 0)
        XCTAssertEqual(h.measure(7, at: -1), 0)
        XCTAssertEqual(h.measure(.nan, at: 0), -10)
        XCTAssertEqual(h.measure(12, at: 0), 12)
        XCTAssertEqual(h.total, 17)
        let none = TileHeights(estimates: [])
        XCTAssertEqual(none.total, 0)
        XCTAssertEqual(none.tile(atY: 40), 0)
    }

    // MARK: Lines

    func testTheFirstWholeLine() {
        let tops: [Double] = [0, 28, 56, 84]
        let lines = tops.enumerated().map { LineBox(top: $1, height: 28, firstWord: $0) }
        for (edge, first) in [(0, 0), (100, 0), (100.4, 0), (100.6, 1), (128, 1), (156.5, 2), (184.5, 3), (190, nil)] as [(Double, Int?)] {
            XCTAssertEqual(ScrollLines.firstWholeLine(tops: tops, tileTop: 100, viewportTop: edge), first, "\(edge)")
            XCTAssertEqual(ScrollLines.firstWholeLine(lines, tileTop: 100, viewportTop: edge), first, "\(edge)")
        }
        for (edge, last) in [(100, nil), (127, nil), (127.6, 0), (128, 0), (183, 1), (212, 3), (900, 3)] as [(Double, Int?)] {
            XCTAssertEqual(ScrollLines.lastWholeLine(lines, tileTop: 100, viewportBottom: edge), last, "\(edge)")
        }
        XCTAssertNil(ScrollLines.firstWholeLine(tops: [], tileTop: 0, viewportTop: 0))
        XCTAssertNil(ScrollLines.lastWholeLine([], tileTop: 0, viewportBottom: 9))
        XCTAssertNil(ScrollLines.firstWholeLine(tops: tops, tileTop: .nan, viewportTop: 0))
    }

    // MARK: Nothing jumps

    /// Scrolls the way the reader does: tiles near the screen are laid out, and when a tile above the text on show turns out
    /// higher or lower than its estimate, the content offset moves by the difference.
    private struct Scroller {
        let lines: [[LineBox]], real: [Double], corrects: Bool
        var heights: TileHeights
        var offset = 0.0, corrections = 0
        let screen = 560.0

        init(_ text: ReadingText, corrects: Bool) {
            let tiles = ReadingTiles.cut(text)
            var lines: [[LineBox]] = [], real: [Double] = []
            for tile in tiles {
                var y = 0.0, boxes: [LineBox] = []
                text.eachPart(of: tile) { block, part in
                    for w in stride(from: part.lowerBound, to: part.upperBound, by: 8) {
                        boxes.append(LineBox(top: y, height: block.heading ? 40 : 28, firstWord: block.start + w))
                        y += block.heading ? 40 : 28
                    }
                    y += 28
                }
                lines.append(boxes)
                real.append(y)
            }
            self.lines = lines
            self.real = real
            self.corrects = corrects
            // Wrong on purpose: 0.6 to 1.5 times the real height.
            heights = TileHeights(estimates: real.enumerated().map { $1 * (0.6 + Double(($0 * 37) % 90) / 100) })
            offset = heights.top(of: tiles.count / 2)
            layOut()
        }

        mutating func layOut() {
            let first = heights.tile(atY: offset)
            var shift = 0.0, i = heights.tile(atY: offset - screen)
            while i < real.count, heights.top(of: i) < offset + shift + 2 * screen {
                if !heights.measured[i] {
                    let change = heights.measure(real[i], at: i)
                    if i < first { shift += change }
                }
                i += 1
            }
            if corrects, shift != 0 { offset += shift; corrections += 1 }
        }

        /// Every line on screen: its first word and where it is.
        var shown: [Int: Double] {
            var out: [Int: Double] = [:], i = heights.tile(atY: offset)
            while i < real.count, heights.top(of: i) < offset + screen {
                for l in lines[i] {
                    let y = heights.top(of: i) + l.top - offset
                    if y > -l.height, y < screen { out[l.firstWord] = y }
                }
                i += 1
            }
            return out
        }

        /// How often a line moved by anything else than the finger did.
        mutating func jumps() -> Int {
            var jumps = 0
            for (distance, times) in [(-37.0, 600), (211, 150), (-450, 60), (13, 300)] {
                for _ in 0..<times {
                    let before = shown
                    offset += distance
                    layOut()
                    let now = shown
                    let both = before.filter { now[$0.key] != nil }
                    if both.isEmpty || both.contains(where: { abs($0.value - distance - now[$0.key]!) > 1e-6 }) { jumps += 1 }
                }
            }
            return jumps
        }
    }

    func testNothingJumpsWhenEstimatesAreWrong() {
        let text = book(paragraphs: 420, seed: 5)
        var good = Scroller(text, corrects: true)
        XCTAssertEqual(good.jumps(), 0)
        XCTAssertGreaterThan(good.corrections, 10, "the test must meet wrong estimates above the text")
        var bad = Scroller(text, corrects: false)
        XCTAssertGreaterThan(bad.jumps(), 10, "without the correction the text does jump, so this test can see it")
    }
}
