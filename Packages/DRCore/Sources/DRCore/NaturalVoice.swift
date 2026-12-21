import Foundation

/// The optional natural voice: Supertonic 3, run on the device. This file is the part that needs no Apple
/// framework: which files make up the voice, how text is prepared for it, and how words are timed against the
/// audio. The model is under the OpenRAIL-M licence (see docs/NATURAL_VOICE.md).

public struct NaturalVoiceFile: Equatable, Sendable {
    public let path: String
    public let bytes: Int
    public let sha256: String

    public var url: URL { NaturalVoice.baseURL.appendingPathComponent(path) }
}

public enum NaturalVoice {
    /// Pinned to one revision, so the files can never change under the checksums below.
    public static let revision = "724fb5abbf5502583fb520898d45929e62f02c0b"
    public static let baseURL = URL(string: "https://huggingface.co/Supertone/supertonic-3/resolve/\(revision)/")!
    public static let licenseURL = URL(string: "https://huggingface.co/Supertone/supertonic-3/blob/\(revision)/LICENSE")!

    public static let files: [NaturalVoiceFile] = [
        NaturalVoiceFile(path: "onnx/duration_predictor.onnx", bytes: 3700147, sha256: "c3eb91414d5ff8a7a239b7fe9e34e7e2bf8a8140d8375ffb14718b1c639325db"),
        NaturalVoiceFile(path: "onnx/text_encoder.onnx", bytes: 36416150, sha256: "c7befd5ea8c3119769e8a6c1486c4edc6a3bc8365c67621c881bbb774b9902ff"),
        NaturalVoiceFile(path: "onnx/vector_estimator.onnx", bytes: 256534781, sha256: "883ac868ea0275ef0e991524dc64f16b3c0376efd7c320af6b53f5b780d7c61c"),
        NaturalVoiceFile(path: "onnx/vocoder.onnx", bytes: 101424195, sha256: "085de76dd8e8d5836d6ca66826601f615939218f90e519f70ee8a36ed2a4c4ba"),
        NaturalVoiceFile(path: "onnx/tts.json", bytes: 8253, sha256: "42078d3aef1cd43ab43021f3c54f47d2d75ceb4e75f627f118890128b06a0d09"),
        NaturalVoiceFile(path: "onnx/unicode_indexer.json", bytes: 277676, sha256: "9bf7346e43883a81f8645c81224f786d43c5b57f3641f6e7671a7d6c493cb24f"),
        NaturalVoiceFile(path: "voice_styles/F1.json", bytes: 292046, sha256: "bbdec6ee00231c2c742ad05483df5334cab3b52fda3ba38e6a07059c4563dbc2"),
        NaturalVoiceFile(path: "voice_styles/F2.json", bytes: 292423, sha256: "7c722c6a72707b1a77f035d67f0d1351ba187738e06f7683e8c72b1df3477fc6"),
        NaturalVoiceFile(path: "voice_styles/M1.json", bytes: 291748, sha256: "e35604687f5d23694b8e91593a93eec0e4eca6c0b02bb8ed69139ab2ea6b0a5b"),
        NaturalVoiceFile(path: "voice_styles/M2.json", bytes: 292055, sha256: "b76cbf62bac707c710cf0ae5aba5e31eea1a6339a9734bfae33ab98499534a50"),
        NaturalVoiceFile(path: "LICENSE", bytes: 15007, sha256: "0d944a9110fed9a9602d60e0423a272903e7bd21ab060490774efc77c2275e9f"),
    ]

    public static var totalBytes: Int { files.reduce(0) { $0 + $1.bytes } }

    public static let styles = ["F1", "F2", "M1", "M2"]
    static let idPrefix = "natural:"

    /// How a natural voice is stored in `ReaderSettings.voiceId`.
    public static func voiceId(style: String) -> String { idPrefix + style }

    /// The style named by a stored voice id, or nil when it is one of the system voices.
    public static func style(fromVoiceId id: String?) -> String? {
        guard let id, id.hasPrefix(idPrefix) else { return nil }
        let style = String(id.dropFirst(idPrefix.count))
        return styles.contains(style) ? style : nil
    }

    static let languages: Set<String> = [
        "en", "ko", "ja", "ar", "bg", "cs", "da", "de", "el", "es", "et", "fi", "fr", "hi", "hr", "hu", "id", "it",
        "lt", "lv", "nl", "pl", "pt", "ro", "ru", "sk", "sl", "sv", "tr", "uk", "vi",
    ]

    /// The model's code for a text's language, or nil when it cannot speak it (the system voice is used then).
    /// An unknown language is nil too: a guess would read it with the wrong sounds.
    public static func language(for code: String?) -> String? {
        guard let code else { return nil }
        let primary = ReaderFont.primaryLanguage(code)
        return languages.contains(primary) ? primary : nil
    }
}

public enum NaturalVoiceText {
    private static let emoji: [ClosedRange<UInt32>] = [
        0x1F300...0x1F64F, 0x1F680...0x1FAFF, 0x2600...0x27BF, 0x1F1E6...0x1F1FF,
    ]

    /// The same clean-up, in the same order, as the model's own text processor.
    public static func prepare(_ text: String, language: String) -> String {
        var scalars = String.UnicodeScalarView()
        for u in text.decomposedStringWithCompatibilityMapping.unicodeScalars {
            if emoji.contains(where: { $0.contains(u.value) }) { continue }
            switch u {
            case "\u{2013}", "\u{2011}", "\u{2014}": scalars.append("-")
            case "\u{00AF}", "_", "[", "]", "|", "/", "#", "\u{2192}", "\u{2190}": scalars.append(" ")
            case "\u{201C}", "\u{201D}": scalars.append("\"")
            case "\u{2018}", "\u{2019}", "\u{00B4}", "`": scalars.append("'")
            case "\u{2665}", "\u{2606}", "\u{2661}", "\u{00A9}", "\\": continue
            default: scalars.append(u)
            }
        }
        var s = String(scalars)
        for (from, to) in [("@", " at "), ("e.g.,", "for example, "), ("i.e.,", "that is, "),
                           (" ,", ","), (" .", "."), (" !", "!"), (" ?", "?"), (" ;", ";"), (" :", ":"), (" '", "'")] {
            s = s.replacingOccurrences(of: from, with: to, options: .literal)
        }
        var out = String.UnicodeScalarView()
        var pendingSpace = false
        var last: Unicode.Scalar?
        for u in s.unicodeScalars {
            if u.properties.isWhitespace { pendingSpace = !out.isEmpty; continue }
            // Doubled quotes collapse into one.
            if !pendingSpace, u == last, u == "\"" || u == "'" { continue }
            if pendingSpace { out.append(" "); pendingSpace = false }
            out.append(u)
            last = u
        }
        let closers: Set<Unicode.Scalar> = [
            ".", "!", "?", ";", ":", ",", "'", "\"", ")", "]", "}", "…", "。", "」", "』", "】", "〉", "》", "›", "»",
        ]
        if let end = out.last, !closers.contains(end) { out.append(".") } else if out.isEmpty { out.append(".") }
        return "<\(language)>" + String(out) + "</\(language)>"
    }

    /// The model's input numbers for a prepared text. `indexer` is `unicode_indexer.json`; characters it does not
    /// know are left out.
    public static func ids(for prepared: String, indexer: [Int]) -> [Int64] {
        prepared.unicodeScalars.compactMap { u in
            let v = Int(u.value)
            guard v < indexer.count, indexer[v] >= 0 else { return nil }
            return Int64(indexer[v])
        }
    }

    /// The reader's words split into pieces the model says well: whole sentences, at most `limit` characters.
    /// A sentence longer than that is cut between words. Every word is in exactly one piece, in order.
    public static func pieces(of words: [String], limit: Int = 300) -> [Range<Int>] {
        var result: [Range<Int>] = []
        var start = 0
        var length = 0
        var sentenceEnd: Int?
        for (i, word) in words.enumerated() {
            if length + word.count + 1 > limit, i > start {
                let cut = sentenceEnd ?? i
                result.append(start..<cut)
                start = cut
                length = words[cut..<i].reduce(0) { $0 + $1.count + 1 }
                sentenceEnd = nil
            }
            length += word.count + 1
            if let c = SpeechPlan.lastMeaningfulCharacter(word), ".!?…".contains(c) { sentenceEnd = i + 1 }
        }
        if start < words.count { result.append(start..<words.count) }
        return result
    }

    /// When each word of a piece starts, in seconds. The model gives only the length of the whole piece, so this
    /// is an estimate: the usual word durations, stretched to fit the audio.
    public static func wordStarts(words: [String], seconds: Double) -> [Double] {
        let estimate = SpeechPlan.estimatedDurations(words: words, rate: 1)
        let total = estimate.reduce(0, +)
        guard total > 0, seconds > 0 else { return words.map { _ in 0 } }
        var t = 0.0
        return estimate.map { d in
            defer { t += d * seconds / total }
            return t
        }
    }
}
