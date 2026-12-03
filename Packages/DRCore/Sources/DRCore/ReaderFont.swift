import Foundation

/// A font the reader can use. Bundled fonts are all SIL OFL. `regular`/`bold` are PostScript names;
/// nil means "use the system font".
public struct ReaderFont: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let regular: String?
    public let bold: String?

    public init(id: String, name: String, regular: String?, bold: String?) {
        self.id = id; self.name = name; self.regular = regular; self.bold = bold
    }

    public static let atkinson = ReaderFont(
        id: "atkinson", name: "Atkinson Hyperlegible",
        regular: "AtkinsonHyperlegible-Regular", bold: "AtkinsonHyperlegible-Bold")
    public static let lexend = ReaderFont(
        id: "lexend", name: "Lexend", regular: "Lexend-Regular", bold: "Lexend-Bold")
    public static let literata = ReaderFont(
        id: "literata", name: "Literata", regular: "Literata-Regular", bold: "Literata-Bold")
    public static let system = ReaderFont(
        id: "system", name: "Device default", regular: nil, bold: nil)

    /// In display order.
    public static let all: [ReaderFont] = [atkinson, lexend, literata, system]

    /// Unknown ids fall back to Atkinson Hyperlegible.
    public static func byId(_ id: String) -> ReaderFont {
        all.first { $0.id == id } ?? atkinson
    }

    // MARK: Language coverage (docs/font-coverage.json, docs/FONTS.md)

    /// Families that lack glyphs for a required letter of a language (primary language subtag).
    /// Atkinson Hyperlegible has no Vietnamese tonal letters. Lexend, Literata and the system font cover all 27 UI languages.
    static let unsupportedLanguages: [String: Set<String>] = ["atkinson": ["vi"]]

    /// "vi", "vi-VN", "VI_vn" -> "vi". Empty or odd input returns "".
    public static func primaryLanguage(_ language: String) -> String {
        let lower = language.lowercased()
        let end = lower.firstIndex(where: { $0 == "-" || $0 == "_" }) ?? lower.endIndex
        return String(lower[..<end])
    }

    /// False when this font has no glyph for a required letter of `language` (a BCP 47 code such as "vi" or "pt-BR").
    public func supports(language: String) -> Bool {
        !(Self.unsupportedLanguages[id]?.contains(Self.primaryLanguage(language)) ?? false)
    }

    /// Fonts to offer for `language`, in display order. Never empty (the device font covers everything).
    public static func available(for language: String) -> [ReaderFont] {
        all.filter { $0.supports(language: language) }
    }

    /// Atkinson Hyperlegible, or Lexend when Atkinson cannot draw the language.
    public static func defaultId(for language: String) -> String {
        atkinson.supports(language: language) ? atkinson.id : lexend.id
    }

    /// The font to draw with: `id` if it supports `language`, otherwise the default for that language.
    public static func resolved(id: String, for language: String) -> ReaderFont {
        let f = byId(id)
        return f.supports(language: language) ? f : byId(defaultId(for: language))
    }
}
