import Foundation

/// A font the reader can use. Bundled fonts are all SIL OFL. `regular`/`bold` are PostScript names;
/// nil means "use the system font".
public struct ReaderFont: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let regular: String?
    public let bold: String?
    /// x-height divided by the em size of the regular face, measured from the bundled TTF.
    /// nil = not known ahead of time (the system font): the app measures `UIFont.xHeight / pointSize` at runtime.
    public let xHeightRatio: Double?

    public init(id: String, name: String, regular: String?, bold: String?, xHeightRatio: Double? = nil) {
        self.id = id; self.name = name; self.regular = regular; self.bold = bold; self.xHeightRatio = xHeightRatio
    }

    // x-height ratios (CONTRACT-R4 section 1), measured 2026-12-05 from DyslexiaRead/Resources/Fonts/*.ttf with
    // python3 fontTools 4.61.1: OS/2 sxHeight / head.unitsPerEm (all three have unitsPerEm 1000, and the sxHeight
    // values equal the top of the drawn "x" glyph):
    //   AtkinsonHyperlegible-Regular 496 -> 0.496   (Bold 496 -> 0.496)
    //   Lexend-Regular               525 -> 0.525   (Bold 531 -> 0.531)
    //   Literata-Regular             507 -> 0.507   (Bold 512 -> 0.512)
    // The regular faces are used: body text is regular, headings only borrow the bold face at the same size.
    // Note: the bundled Atkinson is the classic Atkinson Hyperlegible (not "Next"); it is the reference font.
    // Re-measure if a font file is replaced (DRCoreTests reads the TTFs and fails if these drift).

    public static let atkinson = ReaderFont(
        id: "atkinson", name: "Atkinson Hyperlegible",
        regular: "AtkinsonHyperlegible-Regular", bold: "AtkinsonHyperlegible-Bold", xHeightRatio: 0.496)
    public static let lexend = ReaderFont(
        id: "lexend", name: "Lexend", regular: "Lexend-Regular", bold: "Lexend-Bold", xHeightRatio: 0.525)
    public static let literata = ReaderFont(
        id: "literata", name: "Literata", regular: "Literata-Regular", bold: "Literata-Bold", xHeightRatio: 0.507)
    public static let system = ReaderFont(
        id: "system", name: "Device default", regular: nil, bold: nil)

    /// In display order.
    public static let all: [ReaderFont] = [atkinson, lexend, literata, system]

    /// Unknown ids fall back to Atkinson Hyperlegible.
    public static func byId(_ id: String) -> ReaderFont {
        all.first { $0.id == id } ?? atkinson
    }

    // MARK: Matched letter heights (CONTRACT-R4 section 1)

    /// The x-height every font is matched to: Atkinson Hyperlegible's, so `sizePt` means "letters as tall as
    /// Atkinson Hyperlegible at this size" whichever font is chosen. Switching fonts never shrinks the letters.
    public static let referenceXHeightRatio: Double = 0.496

    /// Plausible x-height ratios. Anything outside (zero, NaN, a broken runtime measurement) is ignored.
    public static let plausibleXHeightRatio: ClosedRange<Double> = 0.3...0.75

    /// Point size that gives a font with `xHeightRatio` the same rendered x-height Atkinson Hyperlegible has at
    /// `sizePt`: `sizePt * reference / ratio`. A nil, non-finite or implausible ratio returns `sizePt` unchanged.
    /// A non-finite or non-positive `sizePt` returns the smallest reader size. Pure.
    public static func matchedPointSize(sizePt: Double, xHeightRatio: Double?) -> Double {
        let size = sizePt.isFinite && sizePt > 0 ? sizePt : Double(Typo.sizePt.lowerBound)
        guard let r = xHeightRatio, r.isFinite, plausibleXHeightRatio.contains(r) else { return size }
        return size * referenceXHeightRatio / r
    }

    /// The point size to draw this font at for the reader size `sizePt`. Pass `measuredXHeightRatio` for the system
    /// font (`UIFont.xHeight / UIFont.pointSize`); bundled fonts use their measured `xHeightRatio` and ignore it.
    public func matchedPointSize(sizePt: Double, measuredXHeightRatio: Double? = nil) -> Double {
        Self.matchedPointSize(sizePt: sizePt, xHeightRatio: xHeightRatio ?? measuredXHeightRatio)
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
