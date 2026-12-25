import Foundation

/// "[12]" and "[3, 5–7]" in a text with a numbered list of references.
enum ImportCitations {
    struct Citation { var values: Set<Int>; var range: Range<Int>; var glued: Bool }

    /// Words a citation belongs to: "as shown in [12]" cannot do without it.
    private static let needing: Set<String> = Set("""
    in see by from of to ref refs reference references with than and or as eq equation table figure section chapter e.g i.e cf via are is were was
    siehe nach von bei laut aus und vgl voir dans par selon de et en según ver y por véase da di vedi per e em por segundo zie uit se i av fra af katso viz patrz lásd
    vezi vidi veure bkz lihat xem vaata skat žr
    """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init))

    /// All of them, with offsets in Unicode scalars.
    static func find(_ text: String, upTo highest: Int) -> [Citation] {
        guard highest > 0, text.utf8.contains(0x5B) else { return [] }
        let s = Array(text.unicodeScalars)
        var out: [Citation] = []
        var i = 0
        while i < s.count {
            guard s[i] == "[" else { i += 1; continue }
            var k = i + 1, number = 0, digits = 0, from: Int?
            var values: Set<Int> = [], fine = true
            func close() {
                guard digits > 0 else { return }
                if number < 1 || number > highest || digits > 4 { fine = false; return }
                if let f = from, f < number, number - f <= 60 { values.formUnion(f...number) } else { values.insert(number) }
                from = nil
            }
            scan: while k < s.count, k - i <= 48 {
                switch s[k].value {
                case 0x30...0x39: number = min(99_999, number * 10 + Int(s[k].value - 0x30)); digits += 1
                case 0x2D, 0x2013: close(); from = digits > 0 ? number : from; number = 0; digits = 0
                case 0x20, 0x2C, 0x3B, 0xA0: close(); if s[k] != " " { from = nil }; if digits > 0 { number = 0; digits = 0 }
                case 0x5D: close(); break scan
                default: fine = false; break scan
                }
                k += 1
            }
            guard fine, k < s.count, s[k] == "]", !values.isEmpty else { i += 1; continue }
            let glued = i > 0 && s[i - 1] != " " && s[i - 1] != "]" && s[i - 1].value != 0xA0
            out.append(Citation(values: values, range: i..<(k + 1), glued: glued))
            i = k + 1
        }
        return out
    }

    /// The text in pieces, citations as pieces of their own. Those a sentence needs stay in it.
    static func split(_ text: String, upTo highest: Int, glued: Bool) -> [ImportPiece] {
        let found = find(text, upTo: highest)
        guard !found.isEmpty else { return [ImportPiece(text: text, reason: nil)] }
        let s = Array(text.unicodeScalars)
        func string(_ r: Range<Int>) -> String { String(String.UnicodeScalarView(s[r])).trimmingCharacters(in: .whitespaces) }
        var out: [ImportPiece] = []
        var from = 0
        for (_, c) in found.enumerated() where c.range.lowerBound >= from {
            if c.glued, !glued { continue }
            // The word before it, unless a citation that is left out stands there.
            var k = c.range.lowerBound
            while k > from, s[k - 1] == " " { k -= 1 }
            var w = k
            while w > from, s[w - 1] != " " { w -= 1 }
            let word = string(w..<k)
            let bare = word.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "(.\u{201C}\""))
            if !c.glued, needing.contains(bare), !(word.hasSuffix(".") && bare != "ref" && bare != "refs" && bare != "cf" && bare != "eq") { continue }
            let next = c.range.upperBound
            var after = next
            while after < s.count, s[after] == " " { after += 1 }
            // At the beginning of a sentence it is the subject.
            if word.isEmpty && out.isEmpty || (ImportText.endsSentence(word) && !c.glued && after < s.count && s[after].properties.isLowercase && bare != "al") { continue }
            var kept = string(from..<k)
            // Punctuation behind it closes the words before it.
            var stop = next
            while stop < s.count, [0x2E, 0x2C, 0x3B, 0x3A, 0x21, 0x3F, 0x29, 0x201D, 0x22, 0x2019].contains(s[stop].value) { stop += 1 }
            if stop > next, stop == s.count || s[stop] == " " || s[stop] == "[" {
                let marks = string(next..<stop)
                if !kept.isEmpty { kept += marks } else if let l = out.lastIndex(where: { $0.reason == nil }) { out[l].text += marks } else { stop = next }
            } else { stop = next }
            if !kept.isEmpty { out.append(ImportPiece(text: kept, reason: nil)) }
            out.append(ImportPiece(text: string(c.range), reason: .citationMarks))
            from = stop
        }
        let rest = string(from..<s.count)
        if !rest.isEmpty { out.append(ImportPiece(text: rest, reason: nil)) }
        return out
    }
}
