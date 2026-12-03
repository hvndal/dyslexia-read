// Dispatch for localised samples and calibration passages. Falls back to English.
import Foundation

public enum LocalizedContent {
    /// Language codes (ISO 639-1) with translated content.
    public static let languages: [String] = ["es", "fr", "de", "it", "pt", "nl", "sv", "pl", "tr"]

    private static func table(_ code: String) -> (samples: [(title: String, text: String, isMarkdown: Bool)], passages: [CalibrationPassage])? {
        switch code {
        case "es": return (Content_es.samples, Content_es.passages)
        case "fr": return (Content_fr.samples, Content_fr.passages)
        case "de": return (Content_de.samples, Content_de.passages)
        case "it": return (Content_it.samples, Content_it.passages)
        case "pt": return (Content_pt.samples, Content_pt.passages)
        case "nl": return (Content_nl.samples, Content_nl.passages)
        case "sv": return (Content_sv.samples, Content_sv.passages)
        case "pl": return (Content_pl.samples, Content_pl.passages)
        case "tr": return (Content_tr.samples, Content_tr.passages)
        default: return nil
        }
    }

    /// "pt-BR", "pt_PT" and "PT" all become "pt".
    public static func normalized(_ languageCode: String) -> String {
        String(languageCode.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first ?? "en")
    }

    /// Welcome guide and "How your eyes move" in the language, plus the English Alice excerpt.
    /// Falls back to the English samples when the language has none.
    public static func samples(for languageCode: String) -> [(title: String, text: String, isMarkdown: Bool)] {
        guard let t = table(normalized(languageCode)), !t.samples.isEmpty else { return Samples.all }
        let alice = Samples.all.filter { $0.title.hasPrefix("Alice") }
        return t.samples + alice
    }

    /// Calibration passages in the language, or the English ones.
    public static func passages(for languageCode: String) -> [CalibrationPassage] {
        guard let t = table(normalized(languageCode)), !t.passages.isEmpty else { return CalibrationContent.passages }
        return t.passages
    }

    public static func hasPassages(for languageCode: String) -> Bool {
        guard let t = table(normalized(languageCode)) else { return normalized(languageCode) == "en" }
        return !t.passages.isEmpty
    }
}
