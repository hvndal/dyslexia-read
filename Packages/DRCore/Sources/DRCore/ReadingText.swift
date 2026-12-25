import Foundation

/// The whole text of a document by global word number, the number a saved place is. It knows nothing about pages, tiles
/// or windows, so a sentence is never cut where a page happens to end.
///
/// `blocks` are the blocks of a whole document (`Document.blocks`): word numbers start at 0 and have no gaps. One object
/// can be shared between threads; the only thing that changes inside is a small memory of sentences behind a lock.
public final class ReadingText: @unchecked Sendable {
    public let blocks: [Block]
    /// All words, pictures included. Word numbers run from 0 to `total - 1`.
    public let total: Int
    /// Word numbers of the pictures that can be shown, in order. Empty without pictures, and also when the text holds more
    /// or fewer marks than there are pictures: then none is certain to be the right one, and a mark is a plain word.
    public let pictureWords: [Int]

    private let pictures: [DocumentPicture]
    private let starts: [Int]
    private let lock = NSLock()
    private var knownWords = 0..<0
    private var knownSentences: [Range<Int>] = []

    /// A longer paragraph is not split as a whole: a text without blank lines is one paragraph of a whole book.
    private static let longParagraph = 3_000
    /// In such a paragraph, a run of words this long without a sentence end is cut into pieces.
    private static let longRun = 1_000

    public init(blocks: [Block], pictures: [DocumentPicture] = []) {
        self.blocks = blocks
        self.starts = blocks.map(\.start)
        self.total = TextModel.wordCount(blocks)
        let marks = pictures.isEmpty ? [] : TextModel.pictureWords(blocks)
        let fits = marks.count == pictures.count
        self.pictureWords = fits ? marks : []
        self.pictures = fits ? pictures : []
    }

    // MARK: Words

    /// Index of the paragraph that holds global word `word`, nil when there is no such word.
    public func blockIndex(of word: Int) -> Int? {
        guard word >= 0, word < total, let i = Self.last(atOrBefore: word, in: starts),
              word - starts[i] < blocks[i].words.count else { return nil }
        return i
    }

    /// The word as it stands in the text, nil when there is no such word.
    public func token(_ word: Int) -> String? {
        blockIndex(of: word).map { blocks[$0].words[word - starts[$0]] }
    }

    /// The words of a range, cut to the words that exist.
    public func tokens(_ words: Range<Int>) -> [String] {
        var out: [String] = []
        eachPart(of: words) { block, part in out.append(contentsOf: block.words[part]) }
        return out
    }

    /// Calls `body` for every paragraph that `words` touches, with the indices inside that paragraph.
    func eachPart(of words: Range<Int>, _ body: (Block, Range<Int>) -> Void) {
        let r = words.clamped(to: 0..<total)
        guard !r.isEmpty, var b = blockIndex(of: r.lowerBound) else { return }
        while b < blocks.count, starts[b] < r.upperBound {
            let lo = max(r.lowerBound, starts[b]) - starts[b]
            let hi = min(r.upperBound, starts[b] + blocks[b].words.count) - starts[b]
            if lo < hi { body(blocks[b], lo..<hi) }
            b += 1
        }
    }

    // MARK: Sentences

    /// The whole sentence that holds `word`. A paragraph, a heading and a picture always end a sentence.
    public func sentence(at word: Int) -> Range<Int>? {
        guard let b = blockIndex(of: word) else { return nil }
        let block = blocks[b], end = block.start + block.words.count
        if block.words.count > Self.longParagraph {
            let r = Self.piece(at: word - block.start, in: block.words)
            return (r.lowerBound + block.start)..<(r.upperBound + block.start)
        }
        lock.lock(); defer { lock.unlock() }
        if !knownWords.contains(word) {
            knownSentences = TextModel.sentenceRanges([block], overlapping: block.start..<end)
            knownWords = block.start..<end
        }
        return TextModel.sentence(containing: word, in: knownSentences)
    }

    /// True when a sentence begins with `word`, and for every number outside the text (nothing is cut there).
    public func startsSentence(_ word: Int) -> Bool {
        sentence(at: word).map { $0.lowerBound == word } ?? true
    }

    /// The first word in `words` that begins a sentence, for example on a line. nil when none does.
    public func sentenceStart(in words: Range<Int>) -> Int? {
        let r = words.clamped(to: 0..<total)
        guard !r.isEmpty, let s = sentence(at: r.lowerBound) else { return nil }
        if s.lowerBound == r.lowerBound { return r.lowerBound }
        return s.upperBound < r.upperBound ? s.upperBound : nil
    }

    /// Whole sentences from `word`, about `target` words: one thing to say aloud. Never cut inside a sentence, so one long
    /// sentence may be longer than the target. Starts at `word` itself, also in the middle of a sentence. Empty only at
    /// the end of the text.
    public func utterance(from word: Int, target: Int = 350) -> Range<Int> {
        let from = min(max(0, word), total)
        let target = min(max(1, target), 10_000)
        guard let first = sentence(at: from) else { return from..<from }
        var end = first.upperBound
        while end - from < target, let next = sentence(at: end), next.upperBound - from <= 2 * target {
            end = next.upperBound
        }
        return from..<end
    }

    /// True when a very long run without any sentence end was cut before `word` for its length only.
    func isCutForLength(_ word: Int) -> Bool {
        guard let b = blockIndex(of: word), blocks[b].words.count > Self.longParagraph else { return false }
        return !Self.beginsSentence(word - starts[b], in: blocks[b].words)
    }

    /// The sentence at index `at` of a very long paragraph, found by looking only at the words around it. It follows the
    /// rules of `TextModel.sentenceRanges`. A run of `longRun` words without an end is cut on a fixed grid, so the pieces
    /// join up whatever word was asked for.
    private static func piece(at: Int, in words: [String]) -> Range<Int> {
        let grid = at / longRun * longRun
        let stop = max(0, grid - longRun + 1)
        var start = at
        while start > stop, !beginsSentence(start, in: words) { start -= 1 }
        // Where the sentence really begins, as far as that matters for the next cut.
        var real = start
        if start == stop, !beginsSentence(start, in: words) { start = grid; real = grid - longRun }
        var end = at + 1
        while end < words.count, !beginsSentence(end, in: words), !(end % longRun == 0 && end - longRun >= real) { end += 1 }
        return start..<end
    }

    /// True when a sentence begins at index `p` of a paragraph, by the rules of `TextModel.sentenceRanges`.
    private static func beginsSentence(_ p: Int, in words: [String]) -> Bool {
        if p == 0 { return true }
        // Most words end in a plain letter, so the full check below is rare.
        if let last = words[p - 1].utf8.last, isLetter(last) { return false }
        if SentenceRules.isOnlyClosers(words[p]) { return false }
        var before = p - 1
        while before > 0, SentenceRules.isOnlyClosers(words[before]) { before -= 1 }
        return SentenceRules.endsSentence(words[before], next: SentenceRules.nextInitial(words, from: before + 1), paragraphStart: before == 0)
    }

    private static func isLetter(_ byte: UInt8) -> Bool {
        (0x61...0x7A).contains(byte) || (0x41...0x5A).contains(byte)
    }

    // MARK: Pictures

    /// True when a picture is shown at `word`.
    public func isPicture(_ word: Int) -> Bool { pictureIndex(word) != nil }

    /// The picture shown at `word`, nil for every other word.
    public func picture(_ word: Int) -> DocumentPicture? { pictureIndex(word).map { pictures[$0] } }

    private func pictureIndex(_ word: Int) -> Int? {
        guard let i = Self.last(atOrBefore: word, in: pictureWords), pictureWords[i] == word else { return nil }
        return i
    }

    /// Words without the pictures: for "1,671 words" and reading times.
    public var readableTotal: Int { total - pictureWords.count }

    // MARK: Places

    /// The words at a place, for the list of saved places: "Alice was beginning to get very tired…". Words of one paragraph,
    /// without pictures, about 60 characters at most. "" when the text has no words.
    public func snippet(at word: Int, words count: Int = 8) -> String {
        let place = min(max(0, word), max(0, total - 1))
        guard let from = PictureText.readable(from: place, forward: true, in: self)
                ?? PictureText.readable(from: place, forward: false, in: self),
              let b = blockIndex(of: from) else { return "" }
        let end = starts[b] + blocks[b].words.count
        let to = min(end, from + min(max(1, count), 100))
        let text = tokens(from..<to).filter { $0 != TextModel.pictureWord }.joined(separator: " ")
        // A paragraph in a script without spaces is one word, so characters count too.
        if text.count > 60 { return TextModel.shorten(text, limit: 60) }
        return to < end ? text + "…" : text
    }

    // MARK: Private helpers

    /// Index of the last number at or below `value` in ascending `numbers`.
    private static func last(atOrBefore value: Int, in numbers: [Int]) -> Int? {
        var lo = 0, hi = numbers.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if numbers[mid] <= value { lo = mid + 1 } else { hi = mid }
        }
        return lo > 0 ? lo - 1 : nil
    }
}
