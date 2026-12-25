import Foundation

/// Words handed to a voice in one go. `words` has one entry for each word of the text, so a spoken entry and its place are
/// found by adding `firstWord`. A picture is one entry: its description, or "" when it is passed over in silence.
public struct SpokenRun: Equatable, Sendable {
    /// What the voice says. Words of a paragraph are separated by a space, paragraphs by a line end.
    public var text: String
    public var words: [String]
    /// UTF-16 offset of each entry inside `text`.
    public var wordOffsets: [Int]
    /// Global number of the first word.
    public var firstWord: Int

    public init(text: String, words: [String], wordOffsets: [Int], firstWord: Int) {
        self.text = text
        self.words = words
        self.wordOffsets = wordOffsets
        self.firstWord = firstWord
    }

    /// Nothing to say (only pictures without a description). A voice may never report the end of an empty text, so the
    /// reader has to go on by itself.
    public var isSilent: Bool { words.allSatisfy(\.isEmpty) }
}

/// What the rest of the app does with a picture. The mark of a picture is one word of the text, but nobody should ever see
/// or hear that character: "Where was I?" and One word pass over it, and the voice says the description or nothing.
public enum PictureText {
    /// Longest description said aloud, in characters. The natural voice takes at most 300 in one piece and never cuts an entry.
    public static let spokenLimit = 250

    /// What a picture shows, in the words that came with it: the description, then the caption. "" when it has neither.
    /// For VoiceOver and for press and hold. The app adds its own word for "Picture".
    public static func description(_ picture: DocumentPicture) -> String {
        let alt = oneLine(picture.alt), caption = oneLine(picture.caption ?? "")
        if caption.isEmpty || alt.contains(caption) { return alt }
        if alt.isEmpty || caption.contains(alt) { return caption }
        let ended = alt.last.map { SentenceRules.terminals.contains($0) || SentenceRules.cjkTerminals.contains($0) } ?? false
        return alt + (ended ? " " : ". ") + caption
    }

    /// The description as the voice says it, at most `spokenLimit` characters.
    public static func spoken(_ picture: DocumentPicture) -> String {
        TextModel.shorten(description(picture), limit: spokenLimit)
    }

    /// The next word at or after `word` (or at or before it, going back) that is not a picture. nil when there is none.
    /// One word at a time uses it in both directions.
    public static func readable(from word: Int, forward: Bool, in text: ReadingText) -> Int? {
        var i = forward ? max(0, word) : min(word, text.total - 1)
        while i >= 0, i < text.total {
            if !text.isPicture(i) { return i }
            i += forward ? 1 : -1
        }
        return nil
    }

    /// What the voice says for `words`, nil when none of them exists. With `describing`, a picture is said as its description;
    /// otherwise it is silent. A mark without a picture is always silent.
    public static func run(_ words: Range<Int>, in text: ReadingText, describing: Bool = false) -> SpokenRun? {
        let r = words.clamped(to: 0..<text.total)
        guard !r.isEmpty else { return nil }
        var said = "", parts: [String] = [], offsets: [Int] = [], length = 0
        parts.reserveCapacity(r.count)
        offsets.reserveCapacity(r.count)
        text.eachPart(of: r) { block, part in
            for i in part {
                if !parts.isEmpty {
                    said += i == part.lowerBound ? "\n" : " "
                    length += 1
                }
                var word = block.words[i]
                if word == TextModel.pictureWord {
                    word = describing ? text.picture(block.start + i).map(spoken) ?? "" : ""
                }
                offsets.append(length)
                parts.append(word)
                said += word
                length += word.utf16.count
            }
        }
        return SpokenRun(text: said, words: parts, wordOffsets: offsets, firstWord: r.lowerBound)
    }

    private static func oneLine(_ s: String) -> String {
        s.replacingOccurrences(of: TextModel.pictureWord, with: " ")
            .split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }
}
