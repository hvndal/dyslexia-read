// DocumentLanguage.swift
// The language of a document (CONTRACT-R3 section 3). The reader asks once when it opens a document and uses the
// answer three ways: the voice that reads it (VoiceCatalog), the line height its accents need
// (AccentSupport.minLineHeight(forLanguage:) through ReaderLineHeight), and the hyphenation rules the Word card uses
// to split a pressed word (WordSyllables).
//
// App-target code (NaturalLanguage): written for the iOS 17 SDK, unverified until macOS CI.

import Foundation
import NaturalLanguage

enum DocumentLanguage {
    /// How many characters of the text are looked at.
    static let sampleLength = 1000

    /// Primary language of a text as a lower-case code ("en", "de", "pt"; a region or script is dropped), or nil when
    /// the sample is too short (under 20 characters) or the recogniser is not at least half sure.
    static func detect(in text: String) -> String? {
        let sample = String(text.prefix(sampleLength)).replacingOccurrences(of: "\u{200B}", with: "")
        guard sample.count >= 20 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        guard let top = recognizer.languageHypotheses(withMaximum: 1).first,
              top.key != .undetermined, top.value >= 0.5 else { return nil }
        let primary = ReaderVoice.primaryLanguage(top.key.rawValue)
        return primary.isEmpty ? nil : primary
    }
}
