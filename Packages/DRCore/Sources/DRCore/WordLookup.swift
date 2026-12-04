import Foundation

/// Turns the word the reader pressed (a token as `TextModel` produced it, with its punctuation) into what the word
/// card shows and speaks. Foundation only, no dictionary, no network (CONTRACT-R3 sections 3 and 4).
public enum WordLookup {
    /// The word without the punctuation and quotes around it: `"« Quoi ? »"` becomes `"Quoi"`, `"(hello),"` becomes
    /// `"hello"`, `"…dit-il."` becomes `"dit-il"`. Everything that is not a letter or a number is removed from both
    /// ends, which covers « » " ' ‘ ’ “ ” ( ) [ ] . , ; : ! ? … ¿ ¡ and the no-break spaces (U+00A0, U+202F). Marks inside the
    /// word (apostrophes, hyphens, accents) stay, so `"l’école"` is unchanged. Empty, punctuation-only and emoji-only
    /// tokens return `""`. Letters of any script count, so `"你好。"` becomes `"你好"`.
    public static func core(_ token: String) -> String {
        var s = Substring(token)
        while let f = s.first, !isWordCharacter(f) { s.removeFirst() }
        while let l = s.last, !isWordCharacter(l) { s.removeLast() }
        return String(s)
    }

    /// The word cut for display only. Elisions split at the apostrophe when the part before it is a small word that
    /// French, Italian and Catalan elide (`l’`, `d’`, `qu’`, `dell’` ...): `"l’école"` gives `["l’", "école"]` and
    /// `"qu’il"` gives `["qu’", "il"]`, while words that merely hold an apostrophe stay whole (`"aujourd’hui"`,
    /// `"don’t"`, `"O’Brien"`). Hyphenated compounds split at the hyphens, which are dropped: `"c’est-à-dire"` gives
    /// `["c’", "est", "à", "dire"]`. The punctuation around the token is removed first (see `core`). Empty and
    /// punctuation-only tokens give `[]`; a plain word gives `[word]`.
    public static func parts(_ token: String) -> [String] {
        let word = core(token)
        guard !word.isEmpty else { return [] }
        var out: [String] = []
        for segment in word.split(whereSeparator: { isHyphen($0) }) {
            let c = core(String(segment))
            if !c.isEmpty { out.append(contentsOf: splitElisions(c)) }
        }
        return out
    }

    // MARK: Private

    private static func isWordCharacter(_ c: Character) -> Bool { c.isLetter || c.isNumber }

    private static func isHyphen(_ c: Character) -> Bool {
        c == "-" || c == "\u{2010}" || c == "\u{2011}"
    }

    private static func isApostrophe(_ c: Character) -> Bool {
        c == "'" || c == "\u{2019}" || c == "\u{02BC}"
    }

    /// Words that lose their last vowel before a word starting with a vowel or h, in French, Italian and Catalan.
    /// Lower case, without the apostrophe.
    private static let elisionPrefixes: Set<String> = [
        // French and Catalan
        "l", "d", "j", "m", "t", "s", "n", "c", "qu", "jusqu", "lorsqu", "puisqu", "quoiqu", "presqu",
        // Italian
        "un", "dell", "all", "nell", "sull", "dall", "coll", "quell", "quest", "anch", "nient", "tutt", "bell",
    ]

    private static func splitElisions(_ word: String) -> [String] {
        guard let i = word.firstIndex(where: { isApostrophe($0) }) else { return [word] }
        let prefix = word[..<i]
        let rest = word[word.index(after: i)...]
        guard !prefix.isEmpty, let first = rest.first, isWordCharacter(first),
              elisionPrefixes.contains(prefix.lowercased()) else { return [word] }
        return [String(word[...i])] + splitElisions(String(rest))
    }
}
