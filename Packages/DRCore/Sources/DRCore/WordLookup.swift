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
    /// French, Italian and Catalan elide (`l’`, `d’`, `qu’`, `dell’` ...) and the part after it starts with a vowel,
    /// a mute h or y: `"l’école"` gives `["l’", "école"]` and `"qu’il"` gives `["qu’", "il"]`, while words that merely
    /// hold an apostrophe stay whole (`"aujourd’hui"`, `"don’t"`, `"O’Brien"`, `"c’mon"`). Hyphenated compounds split
    /// at the hyphens, which are dropped: `"c’est-à-dire"` gives `["c’", "est", "à", "dire"]`. The punctuation around
    /// the token is removed first (see `core`). Empty and punctuation-only tokens give `[]`; a plain word gives `[word]`.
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

    /// French, Italian and Catalan drop the vowel of the small word only before a word that starts with a vowel, a mute
    /// h or y (`l’école`, `l’homme`, `n’y`, `c’è`), so only then is the apostrophe an elision. Before a consonant it is
    /// something else (`c’mon`, `s’mores`, `t’challa`) and the word stays whole. Accents and case do not matter, and
    /// decomposed accents count (`e` + U+0301 is `é`).
    private static func startsElisionTrigger(_ c: Character) -> Bool {
        if let ascii = c.asciiValue { return "aeiouyhAEIOUYH".utf8.contains(ascii) }
        let folded = String(c).lowercased().decomposedStringWithCanonicalMapping
        guard let base = folded.unicodeScalars.first else { return false }
        switch base {
        case "a", "e", "i", "o", "u", "y", "h", "\u{0153}", "\u{00E6}": return true   // ... and the ligatures oe, ae
        default: return false
        }
    }

    private static let longestElisionPrefix: Int = elisionPrefixes.map(\.count).max() ?? 0

    /// One left-to-right pass, so a token with thousands of apostrophes costs no more than its length. An apostrophe
    /// splits when everything since the last split is an elision prefix and a vowel, mute h or y follows it; the
    /// apostrophe stays with the part before it (`l’`). Nothing splits after a word that is not an elision prefix, so
    /// `aujourd’hui` stays whole.
    private static func splitElisions(_ word: String) -> [String] {
        var out: [String] = []
        var start = word.startIndex
        var length = 0                      // characters since `start`
        var i = word.startIndex
        while i < word.endIndex {
            let next = word.index(after: i)
            if isApostrophe(word[i]), length > 0, length <= longestElisionPrefix, next < word.endIndex,
               startsElisionTrigger(word[next]), elisionPrefixes.contains(word[start..<i].lowercased()) {
                out.append(String(word[start..<next]))
                start = next
                length = 0
            } else {
                length += 1
            }
            i = next
        }
        if start < word.endIndex { out.append(String(word[start...])) }
        return out.isEmpty ? [word] : out
    }
}
