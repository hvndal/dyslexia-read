import Foundation

/// Why a piece of an imported file is left out of the text. The raw values are stored with the text, so they never change.
public enum LeftOutReason: String, Codable, CaseIterable, Sendable {
    /// Running heads and feet, page numbers, download stamps.
    case pageFurniture
    /// "This page intentionally left blank."
    case blankPages
    case titlePage
    /// Year, publisher, ISBN, edition, printing numbers.
    case copyrightPage
    /// The list of contents. The headings of the text make the chapter list.
    case contents
    case footnotes
    /// "[12]", only when a numbered list of references was found.
    case citationMarks
    case references
    case index
    /// "Also by", about the author, adverts, order forms.
    case publisherPages
    /// Project Gutenberg's header and licence.
    case licence
}

/// A stretch of an imported file, in reading order.
public struct ImportPart: Codable, Equatable, Sendable {
    /// Whole paragraphs separated by blank lines, or a piece of one when `joined`.
    public var text: String
    /// nil: part of the text.
    public var reason: LeftOutReason?
    /// Continues the paragraph before it.
    public var joined: Bool

    public init(text: String, reason: LeftOutReason? = nil, joined: Bool = false) {
        self.text = text
        self.reason = reason
        self.joined = joined
    }

    private enum CodingKeys: String, CodingKey { case text, reason, joined }

    /// A reason this version does not know still means "left out": the piece must not slip into the text and move the place.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        reason = try c.decodeIfPresent(String.self, forKey: .reason).map { LeftOutReason(rawValue: $0) ?? .pageFurniture }
        joined = try c.decodeIfPresent(Bool.self, forKey: .joined) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(text, forKey: .text)
        try c.encodeIfPresent(reason?.rawValue, forKey: .reason)
        if joined { try c.encode(true, forKey: .joined) }
    }
}

/// One line of the "Ready to read" report.
public struct LeftOutSummary: Equatable, Sendable, Identifiable {
    public var reason: LeftOutReason
    /// How many places: pages, sections, notes or marks.
    public var pieces: Int
    public var words: Int
    /// The beginning of the first piece, at most about 80 characters. For page furniture the text that comes back most often.
    public var sample: String
    public var id: LeftOutReason { reason }

    public init(reason: LeftOutReason, pieces: Int, words: Int, sample: String) {
        self.reason = reason
        self.pieces = pieces
        self.words = words
        self.sample = sample
    }
}

/// An imported PDF, EPUB or text with everything that was left out still in it, so any of it can come back.
/// The app stores `text()` as the document and this next to it.
public struct ImportCleanup: Codable, Equatable, Sendable {
    public var parts: [ImportPart]
    public var putBack: Set<LeftOutReason>

    public init(parts: [ImportPart], putBack: Set<LeftOutReason> = []) {
        self.parts = parts
        self.putBack = putBack
    }

    // MARK: Storing

    private enum CodingKeys: String, CodingKey { case parts, putBack }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        parts = try c.decodeIfPresent([ImportPart].self, forKey: .parts) ?? []
        putBack = Set(try c.decodeIfPresent([String].self, forKey: .putBack)?.compactMap(LeftOutReason.init(rawValue:)) ?? [])
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(parts, forKey: .parts)
        if !putBack.isEmpty { try c.encode(putBack.map(\.rawValue).sorted(), forKey: .putBack) }
    }

    /// For the file next to the document (`DocumentStore.saveParts`).
    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// From the file next to the document (`DocumentStore.parts(for:)`). nil when the file cannot be read.
    public init?(encoded data: Data) {
        guard let cleanup = try? JSONDecoder().decode(ImportCleanup.self, from: data) else { return nil }
        self = cleanup
    }

    // MARK: Text

    private func isShown(_ part: ImportPart) -> Bool {
        guard let reason = part.reason else { return true }
        return putBack.contains(reason)
    }

    /// The text to read: the kept parts and those put back, paragraphs separated by one blank line. When the beginning of a
    /// paragraph is left out, the rest of it does not run into the paragraph before.
    public func text() -> String {
        var out = ""
        var newParagraph = false
        for part in parts {
            if !part.joined { newParagraph = true }
            guard isShown(part) else { continue }
            let piece = part.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !piece.isEmpty else { continue }
            if !out.isEmpty { out += newParagraph ? "\n\n" : " " }
            out += piece
            newParagraph = false
        }
        return out
    }

    /// What was left out, in the order of the enum, without empty ones. Reasons that were put back stay in the list.
    public var summary: [LeftOutSummary] {
        var found: [LeftOutReason: LeftOutSummary] = [:]
        var furniture: [String: Int] = [:]
        for part in parts {
            guard let reason = part.reason else { continue }
            let words = part.joined ? max(0, Self.words(in: "x " + part.text) - 1) : Self.words(in: part.text)
            guard words > 0 else { continue }
            if reason == .pageFurniture {
                for line in part.text.split(separator: "\n") where ImportText.letters(String(line)) >= 3 { furniture[String(line), default: 0] += 1 }
            }
            if found[reason] == nil {
                found[reason] = LeftOutSummary(reason: reason, pieces: 1, words: words, sample: ImportText.excerpt(Self.withoutHashes(part.text)))
            } else {
                found[reason]!.pieces += 1
                found[reason]!.words += words
            }
        }
        if let top = furniture.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }) {
            found[.pageFurniture]?.sample = ImportText.excerpt(top.key)
        }
        return LeftOutReason.allCases.compactMap { found[$0] }
    }

    /// The marks that make a line a heading are not for people to read.
    private static func withoutHashes(_ text: String) -> String {
        text.prefix(2000).split(separator: "\n", omittingEmptySubsequences: true)
            .map { line in line.hasPrefix("#") ? String(line.drop { $0 == "#" }.drop { $0 == " " }) : String(line) }
            .joined(separator: "\n")
    }

    /// The first heading, or the first words when the text starts without one. nil for an empty text.
    public var startsAt: String? {
        var titles: [String] = []
        var newParagraph = true
        search: for part in parts {
            if !part.joined { newParagraph = true }
            guard isShown(part) else { continue }
            guard newParagraph else { if titles.isEmpty { continue } else { break } }
            newParagraph = false
            for block in TextModel.blocks(from: String(part.text.prefix(4000)), markdown: false) {
                let words = block.words
                if words.isEmpty || words == [ImportText.picture] { continue }
                if block.heading {
                    titles.append(words.joined(separator: " "))
                    if titles.count == 2 { break search }
                    continue
                }
                if !titles.isEmpty { break search }
                return words.prefix(8).joined(separator: " ") + (words.count > 8 ? "\u{2026}" : "")
            }
        }
        guard let first = titles.first else { return nil }
        guard titles.count > 1 else { return ImportText.excerpt(first) }
        // "CHAPTER I." and "Down the Rabbit-Hole" are one title on two lines.
        let gap = first.last.map { $0.isPunctuation } == true ? " " : ". "
        return ImportText.excerpt(first + gap + titles[1])
    }

    // MARK: The place

    /// Words as the text rules of a document count them.
    public static func words(in text: String) -> Int { TextModel.wordCount(TextModel.blocks(from: text, markdown: false)) }

    private struct Slot { var part: Int; var start: Int; var count: Int }

    /// Where the words of every shown part begin. `known` holds the counts taken so far, by part and by whether it opens a paragraph.
    private func slots(_ count: (String) -> Int, _ known: inout [Int: Int]) -> [Slot] {
        var out: [Slot] = []
        var total = 0
        var newParagraph = true
        var openLine = ""       // the paragraph so far, only while it could still turn into a bullet or a heading
        for (i, part) in parts.enumerated() {
            if !part.joined { newParagraph = true }
            guard isShown(part) else { continue }
            let piece = part.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !piece.isEmpty else { continue }
            let key = i * 2 + (newParagraph ? 0 : 1)
            var n: Int
            if !newParagraph, Self.isOnlyMark(openLine), let last = out.last {
                // "-" alone is a word. With text after it, it is a bullet, and bullets are not words.
                n = count(openLine + " " + piece)
                if n <= last.count + max(0, count("x " + piece) - 1) - 1 { total -= last.count; out[out.count - 1].count = 0 } else { n -= last.count }
            } else if let seen = known[key] {
                n = seen
            } else {
                n = newParagraph ? count(piece) : max(0, count("x " + piece) - 1)
                known[key] = n
            }
            openLine = newParagraph && piece.utf8.count <= 6 ? piece : ""
            newParagraph = false
            out.append(Slot(part: i, start: total, count: n))
            total += n
        }
        return out.filter { $0.count > 0 }
    }

    private static func isOnlyMark(_ s: String) -> Bool {
        ["-", "*", "+", "\u{2022}"].contains(s) || (!s.isEmpty && s.allSatisfy { $0 == "#" })
    }

    /// The same place after a change of `putBack`: the same word when it is in both texts, otherwise the next word that is, otherwise
    /// the last one. Never outside the text; 0 for an empty one. `counting` is only needed for a text whose words are not counted
    /// by the plain rules (scripts without spaces).
    public func place(_ word: Int, movingTo other: ImportCleanup, counting: (String) -> Int = ImportCleanup.words(in:)) -> Int {
        var known: [Int: Int] = [:]
        let here = slots(counting, &known)
        let same = parts == other.parts
        let front = same ? parts.count : zip(parts, other.parts).prefix { $0 == $1 }.count
        if !same { known = known.filter { $0.key / 2 < front } }
        let there = other.slots(counting, &known)
        guard let end = there.last else { return 0 }
        let total = end.start + end.count
        guard let last = here.last else { return 0 }
        let w = min(max(word, 0), last.start + last.count - 1)

        var low = 0, high = here.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if here[mid].start <= w { low = mid } else { high = mid - 1 }
        }
        let slot = here[low]
        var target = slot.part
        if slot.part >= front {
            let back = zip(parts.reversed(), other.parts.reversed()).prefix { $0 == $1 }.count
            guard slot.part >= parts.count - back else {
                // Two different imports: the best there is, is the same distance into the text.
                return min(total - 1, Int(Double(w) / Double(last.start + last.count) * Double(total)))
            }
            target = slot.part + other.parts.count - parts.count
        }
        guard let k = there.firstIndex(where: { $0.part >= target }) else { return total - 1 }
        guard there[k].part == target else { return there[k].start }
        // Counted from the end of the part: a piece that opens a paragraph in one text may lose its bullet there.
        return there[k].start + max(0, there[k].count - (slot.start + slot.count - w))
    }

    // MARK: Pictures

    /// Takes out pictures the app could not use, by their number in reading order. Pictures in parts that are left out count too, as
    /// in `EPUBBook.pictures`. The app drops the same ones from its own list.
    public func droppingPictures(at dropped: Set<Int>) -> ImportCleanup {
        guard !dropped.isEmpty else { return self }
        var number = 0
        var copy = self
        copy.parts = parts.compactMap { part in
            guard part.text.contains(ImportText.picture) else { return part }
            let kept = part.text.components(separatedBy: "\n\n").filter { paragraph in
                guard paragraph.trimmingCharacters(in: .whitespacesAndNewlines) == ImportText.picture else { return true }
                defer { number += 1 }
                return !dropped.contains(number)
            }
            guard !kept.isEmpty else { return nil }
            var changed = part
            changed.text = kept.joined(separator: "\n\n")
            return changed
        }
        return copy
    }

    // MARK: Plain text

    /// Plain or pasted text. Only Project Gutenberg's header and licence are recognised, and only when both of their marker lines
    /// are there. Any other text comes back whole, with an empty `summary`.
    public static func plainText(_ text: String) -> ImportCleanup {
        let whole = ImportCleanup(parts: [ImportPart(text: text)])
        guard let body = BookStructure.gutenbergBody(of: text) else { return whole }
        let kept = String(text[body])
        guard ImportText.words(kept) > 0 else { return whole }
        var parts: [ImportPart] = []
        for part in [ImportPart(text: String(text[..<body.lowerBound]), reason: .licence), ImportPart(text: kept),
                     ImportPart(text: String(text[body.upperBound...]), reason: .licence)] {
            let t = part.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { parts.append(ImportPart(text: t, reason: part.reason)) }
        }
        return ImportCleanup(parts: parts)
    }
}
