import Foundation

/// Line spacing floor for languages whose letters carry tall or stacked marks, so an accent never touches the
/// line above (CONTRACT-R3 section 3). The reader draws `lineHeight(_:forLanguage:)`.
public enum AccentSupport {
    /// The smallest comfortable line height multiple for the language (a BCP 47 or ISO 639 code such as `"fr"`,
    /// `"pt-BR"`, `"vi_VN"`; case and region do not matter). `nil`, empty and unknown codes give the 1.5 default.
    ///
    /// - 1.55: fr es pt it ca ro (accents above capitals and lower case)
    /// - 1.60: pl cs sk hu hr tr lv lt et (carons, ogoneks, cedillas, double acutes)
    /// - 1.65: vi (a base letter can carry two marks stacked above and one below)
    public static func minLineHeight(forLanguage language: String?) -> Double {
        switch primaryTag(language) {
        case "vi": return 1.65
        case "pl", "cs", "sk", "hu", "hr", "tr", "lv", "lt", "et": return 1.6
        case "fr", "es", "pt", "it", "ca", "ro": return 1.55
        default: return 1.5
        }
    }

    /// `requested` raised to the language floor, but never above `Typo.lineHeight` and never below it.
    /// This is the line height the reader should use: `max(settings.lineHeight, minLineHeight)` kept in range.
    public static func lineHeight(_ requested: Double, forLanguage language: String?) -> Double {
        let r = requested.isFinite ? requested : Typo.lineHeight.lowerBound
        let raised = max(r, minLineHeight(forLanguage: language))
        return min(max(raised, Typo.lineHeight.lowerBound), Typo.lineHeight.upperBound)
    }

    /// Lower-case language part of a tag: `"fr-CA"` and `"FR_ca"` give `"fr"`.
    private static func primaryTag(_ language: String?) -> String {
        guard let language else { return "" }
        let trimmed = language.trimmingCharacters(in: .whitespacesAndNewlines)
        let end = trimmed.firstIndex(where: { $0 == "-" || $0 == "_" }) ?? trimmed.endIndex
        return String(trimmed[..<end]).lowercased()
    }
}
