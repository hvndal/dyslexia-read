import Foundation

/// One place where the words were found. `before + match + after` is the text around it as it stands there, on one line.
public struct FoundWord: Equatable, Sendable, Identifiable {
    /// Global number of the word in which the match begins: the place to go to. No two results have the same one.
    public var word: Int
    /// About six words, with a space at the end when the match begins a word. Begins with "…" when the paragraph does not.
    public var before: String
    /// What matched, as it is written in the text ("Don’t" for "dont").
    public var match: String
    public var after: String
    public var id: Int { word }

    public init(word: Int, before: String, match: String, after: String) {
        self.word = word
        self.before = before
        self.match = match
        self.after = after
    }
}

/// Finds words in a text. People who mix up letters should not also have to get capitals, accents, apostrophes and dashes
/// right: "dont" finds "Don’t", "cafe" finds "Café", "well known" finds "well-known".
public enum TextSearch {
    /// Words shown on each side of a match, and the most characters they may take.
    static let around = 6, aroundCharacters = 60

    /// Ignores case and accents, finds a phrase across words, whole text, in order, at most `limit`. Punctuation is ignored on
    /// both sides. A match lies inside one paragraph. Up to three letters only match at the start of a word ("cat" finds
    /// "cats", not "education"); more letters are found inside words too. A word is listed once.
    public static func find(_ query: String, in blocks: [Block], limit: Int = 200) -> [FoundWord] {
        guard limit > 0 else { return [] }
        var letters = Letters()
        guard let needle = Needle(query, &letters) else { return [] }
        var found: [FoundWord] = []
        var line = Line()
        for block in blocks where !block.isPicture {
            line.read(block.words, tight: block.tight, &letters)
            var from = 0
            while let hit = needle.first(in: line, from: from) {
                let word = line.word(at: hit)
                found.append(result(needle.bytes.count, at: hit, word: word, line, block, &letters))
                if found.count == limit { return found }
                let next = word + 1 < line.starts.count ? line.starts[word + 1] : line.bytes.count
                from = max(hit + needle.bytes.count, next)
            }
        }
        return found
    }

    // MARK: Results

    private static func result(_ length: Int, at hit: Int, word: Int, _ line: Line, _ block: Block, _ letters: inout Letters) -> FoundWord {
        let lastWord = line.word(at: hit + length - 1)
        let first = block.words[word], last = block.words[lastWord]
        let from = letters.character(in: first, holding: hit - line.starts[word])
        let to = letters.character(in: last, holding: hit + length - 1 - line.starts[lastWord])
        let begin = from.lowerBound, end = to.upperBound

        let match = word == lastWord ? String(first[begin..<end])
            : Segmentation.spoken([String(first[begin...])] + block.words[(word + 1)..<lastWord] + [String(last[..<end])])
        let left = max(0, word - around), right = min(block.words.count, lastWord + 1 + around)
        let before = readable(block.words[left..<word]) + [String(first[..<begin])]
        let after = [String(last[end...])] + readable(block.words[(lastWord + 1)..<right])
        return FoundWord(word: block.start + word, before: clipStart(besideText(before, block), isCut: left > 0),
                         match: match, after: clipEnd(besideText(after, block), isCut: right < block.words.count))
    }

    private static func besideText(_ words: [String], _ block: Block) -> String {
        block.tight.isEmpty ? words.joined(separator: " ") : Segmentation.spoken(words)
    }

    private static func readable(_ words: ArraySlice<String>) -> [String] { words.filter { $0 != TextModel.pictureWord } }

    /// Long words and scripts without spaces fill the line long before six words do.
    private static func clipStart(_ s: String, isCut: Bool) -> String {
        guard s.count > aroundCharacters else { return isCut ? "…" + s : s }
        let end = s.suffix(aroundCharacters)
        let space = end.dropLast().firstIndex(of: " ").map { end[end.index(after: $0)...] }
        return "…" + (space ?? end)
    }

    private static func clipEnd(_ s: String, isCut: Bool) -> String {
        guard s.count > aroundCharacters else { return isCut ? s + "…" : s }
        let start = s.prefix(aroundCharacters)
        let space = start.dropFirst().lastIndex(of: " ").map { start[..<$0] }
        return (space ?? start) + "…"
    }

    // MARK: Letters

    /// How a character counts: as folded UTF-8 letters, as a mark that separates, or not at all (accents).
    private struct Folded {
        var bytes: [UInt8] = []
        var separates = false
    }

    /// Folds characters, and remembers the ones outside ASCII, because a text uses only a few of them.
    private struct Letters {
        private var known: [UInt32: Folded] = [:]

        /// Folded ASCII: small letters, digits and signs that carry a meaning ("100%", "C#", "a@b"). 0 separates.
        static let ascii: [UInt8] = (0..<128).map { v in
            switch UInt8(v) {
            case 0x41...0x5A: return UInt8(v) + 0x20
            case 0x61...0x7A, 0x30...0x39: return UInt8(v)
            case 0x23, 0x24, 0x25, 0x26, 0x2B, 0x3C, 0x3D, 0x3E, 0x40, 0x5E, 0x7C, 0x7E: return UInt8(v)   // # $ % & + < = > @ ^ | ~
            default: return 0
            }
        }

        mutating func fold(_ u: Unicode.Scalar) -> Folded {
            if u.value < 0x80 {
                let b = Self.ascii[Int(u.value)]
                return b == 0 ? Folded(separates: true) : Folded(bytes: [b])
            }
            if let f = known[u.value] { return f }
            let f = Self.work(u)
            known[u.value] = f
            return f
        }

        private static func work(_ u: Unicode.Scalar) -> Folded {
            if isAccent(u.value) { return Folded() }
            if u.value == 0xFFFC { return Folded(separates: true) }
            if let plain = special[u.value] { return Folded(bytes: Array(plain.utf8)) }
            if (0xFF01...0xFF5E).contains(u.value) {                                        // full width "Ａ" is "a"
                let b = ascii[Int(u.value - 0xFEE0)]
                return b == 0 ? Folded(separates: true) : Folded(bytes: [b])
            }
            switch u.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .letterNumber, .otherNumber,
                 .nonspacingMark, .spacingMark, .enclosingMark, .otherSymbol, .mathSymbol, .currencySymbol, .modifierSymbol, .privateUse:
                break
            case .decimalNumber:
                if let n = u.properties.numericValue, (0...9).contains(n) { return Folded(bytes: [0x30 + UInt8(n)]) }
            default:
                return Folded(separates: true)
            }
            // Only alphabets that use accents are taken apart. In other scripts the marks are letters of their own.
            let hasAccents = u.value < 0x700 || (0x1E00...0x1FFF).contains(u.value) || (0xFB1D...0xFB4F).contains(u.value)
            let parts = hasAccents ? String(u).decomposedStringWithCanonicalMapping : String(u)
            var out = String.UnicodeScalarView()
            for part in parts.lowercased().unicodeScalars where !isAccent(part.value) { out.append(part) }
            if out.count == 1, let one = out.first, let plain = special[one.value] { return Folded(bytes: Array(plain.utf8)) }
            return Folded(bytes: Array(String(out).utf8))
        }

        /// Loose accents, Hebrew points, Arabic vowel marks, joiners and variation marks.
        private static func isAccent(_ v: UInt32) -> Bool {
            switch v {
            case 0x300...0x36F, 0x483...0x487, 0x591...0x5BD, 0x5BF, 0x5C1...0x5C2, 0x5C4...0x5C5, 0x5C7: return true
            case 0x610...0x61A, 0x640, 0x64B...0x65F, 0x670, 0x6D6...0x6DC, 0x6DF...0x6E4, 0x6E7...0x6E8, 0x6EA...0x6ED: return true
            case 0x1AB0...0x1AFF, 0x1DC0...0x1DFF, 0x20D0...0x20FF, 0xFE00...0xFE0F, 0xFE20...0xFE2F, 0x200C, 0x200D, 0xAD: return true
            default: return false
            }
        }

        /// Letters people type in another way and that no rule of Unicode takes apart.
        private static let special: [UInt32: String] = [
            0xDF: "ss", 0x1E9E: "ss", 0xE6: "ae", 0xC6: "ae", 0x153: "oe", 0x152: "oe", 0xF8: "o", 0xD8: "o", 0x142: "l", 0x141: "l",
            0x111: "d", 0x110: "d", 0xF0: "d", 0xD0: "d", 0xFE: "th", 0xDE: "th", 0x131: "i", 0x127: "h", 0x126: "h", 0x167: "t", 0x166: "t",
            0x14B: "n", 0x14A: "n", 0x133: "ij", 0x132: "ij", 0x17F: "s", 0x3C2: "σ", 0xAA: "a", 0xBA: "o",
            0xFB00: "ff", 0xFB01: "fi", 0xFB02: "fl", 0xFB03: "ffi", 0xFB04: "ffl", 0xFB05: "st", 0xFB06: "st",
        ]

        /// The character of `word` that gave folded byte number `byte`.
        mutating func character(in word: String, holding byte: Int) -> Range<String.Index> {
            var at = 0
            for i in word.indices {
                for u in word[i].unicodeScalars { at += fold(u).bytes.count }
                if at > byte { return i..<word.index(after: i) }
            }
            return word.startIndex..<word.endIndex
        }
    }

    /// What may lie between a letter and the one before it.
    private static let none: UInt8 = 0, mark: UInt8 = 1, gap: UInt8 = 2

    /// The letters of one paragraph in a row, with what lies before each of them and where each word begins.
    private struct Line {
        var bytes: [UInt8] = []
        var borders: [UInt8] = []
        var starts: [Int] = []

        /// A word in `tight` follows the word before it without a space, so letters go on across it.
        mutating func read(_ words: [String], tight: Set<Int>, _ letters: inout Letters) {
            bytes.removeAll(keepingCapacity: true)
            borders.removeAll(keepingCapacity: true)
            starts.removeAll(keepingCapacity: true)
            for (number, word) in words.enumerated() {
                let lead = tight.contains(number) ? none : gap
                let start = bytes.count
                starts.append(start)
                var border = lead
                var isPlain = true
                Letters.ascii.withUnsafeBufferPointer { table in
                    for b in word.utf8 {
                        guard b < 0x80 else { isPlain = false; return }
                        let letter = table[Int(b)]
                        if letter == 0 { if border == none { border = mark }; continue }
                        bytes.append(letter)
                        borders.append(border)
                        border = none
                    }
                }
                if isPlain { continue }
                bytes.removeLast(bytes.count - start)
                borders.removeLast(borders.count - start)
                border = lead
                for u in word.unicodeScalars {
                    let f = letters.fold(u)
                    if f.separates, border == none { border = mark }
                    for b in f.bytes {
                        bytes.append(b)
                        borders.append(border)
                        border = none
                    }
                }
            }
        }

        /// Index of the word that holds letter `at`. Words without any letter ("—") hold none.
        func word(at: Int) -> Int {
            var lo = 0, hi = starts.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if starts[mid] <= at { lo = mid + 1 } else { hi = mid }
            }
            return max(0, lo - 1)
        }
    }

    /// The words that are looked for, folded like the text.
    private struct Needle {
        var bytes: [UInt8] = []
        /// For each letter, what has to lie before it in the text: nothing or a mark (letters written together), a mark or a gap
        /// (a space in the query), or anything (a mark in the query).
        private var asked: [UInt8] = []
        private var onlyAtWordStart = false
        private static let longest = 240

        init?(_ query: String, _ letters: inout Letters) {
            var border = none, scalars = 0, isAlphabet = true
            // Composed like the text. Accents do not matter here, but the marks of other scripts are letters.
            for u in query.precomposedStringWithCanonicalMapping.unicodeScalars {
                if u.properties.isWhitespace { border = gap; continue }
                let f = letters.fold(u)
                if f.separates, border == none { border = mark }
                guard !f.bytes.isEmpty else { continue }
                if bytes.count + f.bytes.count > Self.longest { break }
                for (i, b) in f.bytes.enumerated() {
                    bytes.append(b)
                    asked.append(i == 0 ? border : none)
                }
                border = none
                scalars += String(decoding: f.bytes, as: UTF8.self).unicodeScalars.count
                if !(u.value < 0x530 || (0x1E00...0x1FFF).contains(u.value)) { isAlphabet = false }
            }
            guard !bytes.isEmpty else { return nil }
            onlyAtWordStart = isAlphabet && scalars <= 3
        }

        func first(in line: Line, from: Int) -> Int? {
            let count = bytes.count
            guard line.bytes.count - from >= count else { return nil }
            return line.bytes.withUnsafeBufferPointer { text in
                line.borders.withUnsafeBufferPointer { borders in
                    bytes.withUnsafeBufferPointer { needle in
                        let head = needle[0]
                        var i = from
                        search: while i <= text.count - count {
                            guard text[i] == head, !(onlyAtWordStart && borders[i] == none) else { i += 1; continue }
                            var k = 1
                            while k < count {
                                guard text[i + k] == needle[k] else { i += 1; continue search }
                                let between = borders[i + k], want = asked[k]
                                if want == none ? between == gap : (want == gap && between == none) { i += 1; continue search }
                                k += 1
                            }
                            return i
                        }
                        return nil
                    }
                }
            }
        }
    }
}
