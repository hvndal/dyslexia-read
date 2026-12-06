// WordSyllables.swift
// Where a word may be cut into syllable-style pieces for the Word card (CONTRACT-R3 section 4). It asks Core
// Foundation's hyphenation, which knows the break points of each language, and reports them as UTF-16 offsets.
// The card cuts the word there (WordCardLogic.split) and shows the pieces with a middle dot. These are
// hyphenation points, not exact syllables, and they are for looking at only: the word is spoken whole.
//
// No dictionary, no network. If the language has no hyphenation data (CFStringIsHyphenationAvailableForLocale is
// false) or the word is short, nothing is reported and the card shows the word whole.
//
// App-target code (CoreFoundation): written for the iOS 17 SDK, unverified until macOS CI.

import Foundation

enum WordSyllables {
    /// Shortest word (in UTF-16 units) that is looked at. Shorter words are never cut.
    static let minimumLength = 4

    /// UTF-16 offsets inside `word` where it may be cut, ascending, each strictly between the first and the last
    /// character. `language` is the document's language ("en", "fr"), or nil for the device language.
    static func breaks(in word: String, language: String?) -> [Int] {
        let length = word.utf16.count
        guard length >= minimumLength else { return [] }
        let identifier = NSString(string: localeIdentifier(for: language)) as CFString
        guard let locale = CFLocaleCreate(kCFAllocatorDefault, identifier),
              CFStringIsHyphenationAvailableForLocale(locale) else { return [] }

        // The patterns are written for lower case. Only use the lower-cased copy when it has the same length,
        // so the offsets still fit the original word.
        let lowered = word.lowercased()
        let text = lowered.utf16.count == length ? lowered : word
        let cf = NSString(string: text) as CFString
        let whole = CFRange(location: 0, length: length)

        // Walk back from the end, one break at a time. Every break must lie strictly inside the word and strictly
        // before the previous one, so the loop always ends.
        var found: [Int] = []
        var current = length
        while current > 1 {
            var inserted: UTF32Char = 0
            let at = CFStringGetHyphenationLocationBeforeIndex(cf, current, whole, 0, locale, &inserted)
            guard at != kCFNotFound, at > 0, at < current else { break }
            found.append(at)
            current = at
        }
        return found.reversed()
    }

    /// The locale the hyphenation rules are taken from: the document's language, else the device's, else English.
    static func localeIdentifier(for language: String?) -> String {
        if let language, !language.isEmpty { return language }
        return Locale.current.language.languageCode?.identifier ?? "en"
    }
}
