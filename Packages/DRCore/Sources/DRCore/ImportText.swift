import Foundation

/// Small text tools the importers share. Nothing here depends on a file format.
enum ImportText {
    /// Stands for one picture. The text rules count a paragraph that holds only this character as one word.
    static let picture = "\u{FFFC}"

    // MARK: One line

    /// A line as the reader should get it: single spaces, plain letters instead of ligature glyphs, one kind of bullet, and none
    /// of the invisible characters that only get in the way. No-break spaces stay, French punctuation needs them.
    static func line(_ raw: String) -> String {
        var scalars = Array(raw.unicodeScalars)
        while let l = scalars.last, l.properties.isWhitespace { scalars.removeLast() }
        // Some PDF writers mark a word that goes on in the next line with a control character.
        if let l = scalars.last, l.value == 0x02 || l.value == 0xFFFE { scalars[scalars.count - 1] = "\u{00AD}" }
        if let joined = closingSpacedLetters(scalars) { scalars = joined }

        var out = String.UnicodeScalarView()
        out.reserveCapacity(scalars.count)
        var space = false
        for (i, u) in scalars.enumerated() {
            switch u.value {
            case 0x20, 0x09, 0x2000...0x200A, 0x205F, 0x3000:
                space = true
                continue
            case 0x00..<0x20, 0x7F..<0xA0, 0x200B, 0x2060, 0xFEFF, 0xFFFC, 0xFFFE:
                continue
            default: break
            }
            if space, !out.isEmpty { out.append(" ") }
            space = false
            if out.isEmpty, isBulletGlyph(u.value), i + 1 < scalars.count {
                out.append("\u{2022}")
                space = true
                continue
            }
            if let letters = ligature(u.value) { out.append(contentsOf: letters.unicodeScalars) } else { out.append(u) }
        }
        return String(out)
    }

    private static func ligature(_ v: UInt32) -> String? {
        switch v {
        case 0xFB00: return "ff"
        case 0xFB01: return "fi"
        case 0xFB02: return "fl"
        case 0xFB03: return "ffi"
        case 0xFB04: return "ffl"
        case 0xFB05, 0xFB06: return "st"
        default: return nil
        }
    }

    /// Bullets, among them the private characters of the Symbol and Wingdings fonts.
    private static func isBulletGlyph(_ v: UInt32) -> Bool {
        switch v {
        case 0x2022, 0x2023, 0x2043, 0x25AA, 0x25A0, 0x25CF, 0x25E6, 0x27A2, 0x2756, 0xF0B7, 0xF0A7, 0xF0D8, 0xF076, 0xF0FC, 0xF0A8: return true
        default: return false
        }
    }

    /// "A n   I n t r o d u c t i o n" is a title with wide letter spacing. Only closed up when wider gaps show where words end.
    private static func closingSpacedLetters(_ s: [Unicode.Scalar]) -> [Unicode.Scalar]? {
        guard s.count >= 11, s[1] == " " || s[2] == " " else { return nil }
        var groups: [[[Unicode.Scalar]]] = [[[]]]
        var spaces = 0
        for u in s {
            if u == " " || u == "\t" { spaces += 1; continue }
            if spaces >= 2 { groups.append([[]]) } else if spaces == 1 { groups[groups.count - 1].append([]) }
            spaces = 0
            groups[groups.count - 1][groups[groups.count - 1].count - 1].append(u)
        }
        let tokens = groups.flatMap { $0 }
        guard groups.count >= 2, tokens.count >= 6, !tokens.contains(where: { $0.count > 3 }),
              tokens.filter({ $0.count == 1 }).count * 10 >= tokens.count * 8 else { return nil }
        return Array(groups.map { Array($0.joined()) }.joined(separator: [" "]))
    }

    // MARK: Looking at a line

    /// Pieces between spaces. Quick, for judging a page; places in the text are always counted by `TextModel`.
    static func words(_ s: String) -> Int {
        var n = 0, inside = false
        for b in s.utf8 {
            if b == 0x20 || b == 0x0A || b == 0x09 { inside = false } else if !inside { inside = true; n += 1 }
        }
        return n
    }

    static func letters(_ s: String) -> Int { s.unicodeScalars.reduce(0) { $0 + ($1.properties.isAlphabetic ? 1 : 0) } }

    private static func isCloser(_ v: UInt32) -> Bool {
        switch v {
        case 0x22, 0x27, 0x29, 0x5D, 0x7D, 0xBB, 0xAB, 0x2019, 0x201D, 0x201C, 0x203A, 0x2039, 0x300D, 0x300F, 0xFF09: return true
        default: return false
        }
    }

    static func endsSentence(_ s: String) -> Bool {
        for u in s.unicodeScalars.reversed() {
            if isCloser(u.value) || u.value == 0xA0 || u.value == 0x202F || u == " " { continue }
            switch u.value {
            case 0x2E, 0x3F, 0x21, 0x3A, 0x2026, 0x3002, 0xFF01, 0xFF1F, 0x0964, 0x061F, 0x06D4: return true
            default: return false
            }
        }
        return false
    }

    /// A capital, a figure, an opening quote or a letter of a script without capitals.
    static func startsLikeSentence(_ s: String) -> Bool {
        guard let u = s.unicodeScalars.first else { return false }
        if u.properties.isLowercase { return false }
        if u.properties.isUppercase || u.properties.numericType != nil || u.properties.generalCategory == .otherLetter { return true }
        switch u.value {
        case 0x22, 0x27, 0x28, 0x5B, 0xAB, 0xBB, 0xA1, 0xBF, 0x2013, 0x2014, 0x2018, 0x201C, 0x201E, 0x201A, 0x300C, 0x2022: return true
        default: return false
        }
    }

    static func startsLowercase(_ s: String) -> Bool { s.unicodeScalars.first?.properties.isLowercase ?? false }

    static func startsWithBullet(_ s: String) -> Bool {
        for m in ["\u{2022} ", "- ", "* ", "\u{2013} "] where s.hasPrefix(m) { return true }
        return s == "\u{2022}"
    }

    // MARK: Joining lines

    /// Words that follow a hyphen that belongs there: "Sonder- und Heilpädagogik", "pre- and post-war".
    private static let afterOpenHyphen: Set<String> = [
        "and", "or", "to", "und", "oder", "bzw", "bzw.", "sowie", "bis", "et", "ou", "y", "o", "u", "e", "en", "of", "och", "eller", "og", "ja", "tai",
        "i", "lub", "oraz", "a", "nebo", "alebo", "és", "vagy", "și", "sau", "ili", "ve", "veya", "dan", "atau", "ning", "või", "un", "vai", "ir", "ar"
    ]

    /// Adds the next line of a paragraph. "word-" and "break" become "wordbreak", unless the book writes that word with a hyphen
    /// elsewhere (`compounds`, lower case). Chinese, Japanese and Thai lines join without a space.
    static func join(_ a: inout String, _ b: String, compounds: Set<String> = []) {
        guard let last = a.unicodeScalars.last, let first = b.unicodeScalars.first else { a += b; return }
        if last.value == 0x2D || last.value == 0x2010 || last.value == 0xAD {
            let stem = a.dropLast()
            if let before = stem.unicodeScalars.last, before.properties.isAlphabetic {
                if last.value == 0xAD { a = String(stem) + b; return }
                let next = b.prefix { !$0.isWhitespace }
                if afterOpenHyphen.contains(next.lowercased()) { a += " " + b; return }
                if first.properties.isLowercase {
                    let left = stem.suffix(40).split(separator: " ").last ?? ""
                    let whole = trimmedWord(left.lowercased() + "-" + next.lowercased())
                    a = compounds.contains(whole) ? a + b : String(stem) + b
                    return
                }
                if first.properties.isAlphabetic || first.properties.numericType != nil { a += b; return }
            }
        }
        a += joinsTight(last.value, first.value) ? b : " " + b
    }

    /// A word without the marks around it.
    static func trimmedWord(_ s: String) -> String {
        s.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    }

    private static func joinsTight(_ a: UInt32, _ b: UInt32) -> Bool { withoutSpaces(a) && withoutSpaces(b) }

    private static func withoutSpaces(_ v: UInt32) -> Bool {
        switch v {
        case 0x0E00...0x0EFF, 0x1000...0x109F, 0x1780...0x17FF, 0x2E80...0x9FFF, 0xF900...0xFAFF, 0xFF00...0xFFEF, 0x20000...0x3FFFF: return true
        default: return false
        }
    }

    // MARK: Output

    /// A paragraph that is not a heading must not look like one, or a program's "# comment" would turn up in the list of chapters.
    /// The joiner is invisible and the text rules keep it.
    static func plain(_ paragraph: String) -> String {
        guard paragraph.utf8.first == 0x23 else { return paragraph }
        let hashes = paragraph.prefix { $0 == "#" }
        guard hashes.count <= 6 else { return paragraph }
        let rest = paragraph.dropFirst(hashes.count)
        guard rest.isEmpty || rest.first!.isWhitespace else { return paragraph }
        return hashes + "\u{200D}" + rest
    }

    static func heading(_ text: String, level: Int) -> String { String(repeating: "#", count: min(max(level, 1), 6)) + " " + text }

    /// White space as single spaces, no heading marks, cut at a word with "…".
    static func excerpt(_ s: String, limit: Int = 80) -> String {
        var t = s.prefix(limit * 4).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        while t.hasPrefix("#") { t.removeFirst() }
        t = t.trimmingCharacters(in: .whitespaces)
        guard t.count > limit else { return t }
        var cut = t.prefix(limit - 1)
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) > limit / 2 { cut = cut[..<space] }
        return cut.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.\u{2013}\u{2014}")) + "\u{2026}"
    }
}

/// A piece of one paragraph: text, or a mark that is left out.
struct ImportPiece: Equatable {
    var text: String
    var reason: LeftOutReason?
}

/// Collects the parts of an import in reading order and keeps the list short: kept paragraphs that follow each other are one part.
struct ImportPartsBuilder {
    private(set) var parts: [ImportPart] = []

    mutating func keep(_ paragraph: String) {
        guard !paragraph.isEmpty else { return }
        if let last = parts.indices.last, parts[last].reason == nil, !parts[last].joined {
            parts[last].text += "\n\n"
            parts[last].text += paragraph
        } else {
            parts.append(ImportPart(text: paragraph))
        }
    }

    /// One piece that is left out: a page, a section, a note.
    mutating func leaveOut(_ paragraphs: [String], _ reason: LeftOutReason) {
        let text = paragraphs.filter { !$0.isEmpty }.joined(separator: "\n\n")
        if !text.isEmpty { parts.append(ImportPart(text: text, reason: reason)) }
    }

    /// One paragraph in pieces.
    mutating func add(_ pieces: [ImportPiece]) {
        var open = false
        for piece in pieces where !piece.text.isEmpty {
            if open {
                parts.append(ImportPart(text: piece.text, reason: piece.reason, joined: true))
            } else if let reason = piece.reason {
                parts.append(ImportPart(text: piece.text, reason: reason))
            } else {
                keep(piece.text)
            }
            open = true
        }
    }

    /// The finished import. When next to nothing would be left, the rules were wrong for this file: everything stays but the
    /// page furniture and the licence.
    func finished() -> ImportCleanup {
        var kept = 0, doubtful = 0
        for p in parts {
            switch p.reason {
            case nil: kept += ImportText.words(p.text)
            case .pageFurniture?, .blankPages?, .licence?: break
            default: doubtful += ImportText.words(p.text)
            }
        }
        var result = parts
        if doubtful > 0, kept == 0 || kept * 12 < kept + doubtful {
            for i in result.indices {
                switch result[i].reason {
                case .pageFurniture?, .blankPages?, .licence?: break
                default: result[i].reason = nil
                }
            }
            kept += doubtful
        }
        if kept == 0 { for i in result.indices { result[i].reason = nil } }
        return ImportCleanup(parts: result)
    }
}
