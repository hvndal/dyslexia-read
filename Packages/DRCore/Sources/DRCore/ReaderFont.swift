import Foundation

/// Where the letters of a reader font come from.
public enum FontSource: Equatable, Sendable {
    /// Files inside the app, by PostScript name. `bold` nil = the font has no usable bold: draw its bold as the regular
    /// face with a stroke (`strokeWidth` -4).
    case bundled(regular: String, bold: String?)
    /// Fonts iOS already has, by PostScript name. Offered only when `UIFont(name:size:)` finds them.
    case installed(regular: String, bold: String)
    /// A design of the device's own font.
    case system(SystemDesign)

    public enum SystemDesign: String, Equatable, Sendable { case standard, serif, rounded }
}

/// The groups of the font list, in the order they are shown.
public enum FontGroup: String, CaseIterable, Identifiable, Sendable {
    case plain, wide, bookish, heavyBottom, friendly, typewriter
    public var id: String { rawValue }
}

/// A font the reader can use. Ids are saved in the settings of real readers: never rename or remove one.
public struct ReaderFont: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let source: FontSource
    public let group: FontGroup
    /// x-height divided by the em size of the regular face. nil = measured at runtime (`UIFont.xHeight / pointSize`).
    public let xHeightRatio: Double?
    /// True: lines sit exactly as far apart as Atkinson's at the same setting (`linePitch`). False for the four fonts of
    /// version 1.1, so that nobody's pages move when they update.
    public let evensLines: Bool
    /// Letter spacing already drawn into the font, in em, beyond Atkinson's. 0 for ordinary fonts.
    public let ownLetterGapEm: Double
    /// Width of the font's own space, in em.
    public let spaceEm: Double

    public init(id: String, name: String, source: FontSource, group: FontGroup, xHeightRatio: Double? = nil,
                evensLines: Bool = true, ownLetterGapEm: Double = 0,
                spaceEm: Double = Typo.spaceGlyphEm) {
        self.id = id; self.name = name; self.source = source; self.group = group
        self.xHeightRatio = xHeightRatio; self.evensLines = evensLines
        self.ownLetterGapEm = ownLetterGapEm; self.spaceEm = spaceEm
    }

    /// PostScript name of the regular face; nil for a design of the device's own font.
    public var regular: String? {
        switch source {
        case let .bundled(name, _), let .installed(name, _): return name
        case .system: return nil
        }
    }
    /// PostScript name of the bold face; nil for a design of the device's own font and for a font without a usable bold.
    public var bold: String? {
        switch source {
        case let .bundled(_, name): return name
        case let .installed(_, name): return name
        case .system: return nil
        }
    }

    // MARK: The fonts

    // Plain
    public static let atkinson = ReaderFont(
        id: "atkinson", name: "Atkinson Hyperlegible",
        source: .bundled(regular: "AtkinsonHyperlegible-Regular", bold: "AtkinsonHyperlegible-Bold"),
        group: .plain, xHeightRatio: 0.496, evensLines: false)
    public static let inclusiveSans = ReaderFont(
        id: "inclusivesans", name: "Inclusive Sans",
        source: .bundled(regular: "InclusiveSans-Regular", bold: "InclusiveSans-Bold"),
        group: .plain, xHeightRatio: 0.500)
    public static let luciole = ReaderFont(
        id: "luciole", name: "Luciole",
        source: .bundled(regular: "Luciole-Regular", bold: "Luciole-Bold"),
        group: .plain, xHeightRatio: 0.545)
    public static let system = ReaderFont(
        id: "system", name: "Device default", source: .system(.standard),
        group: .plain, evensLines: false)

    // Wide and open
    public static let lexend = ReaderFont(
        id: "lexend", name: "Lexend", source: .bundled(regular: "Lexend-Regular", bold: "Lexend-Bold"),
        group: .wide, xHeightRatio: 0.525, evensLines: false)
    public static let verdana = ReaderFont(
        id: "verdana", name: "Verdana", source: .installed(regular: "Verdana", bold: "Verdana-Bold"), group: .wide)

    // Bookish
    public static let literata = ReaderFont(
        id: "literata", name: "Literata", source: .bundled(regular: "Literata-Regular", bold: "Literata-Bold"),
        group: .bookish, xHeightRatio: 0.507, evensLines: false)
    public static let newYork = ReaderFont(
        id: "newyork", name: "New York", source: .system(.serif), group: .bookish)
    public static let georgia = ReaderFont(
        id: "georgia", name: "Georgia", source: .installed(regular: "Georgia", bold: "Georgia-Bold"), group: .bookish)
    public static let aleo = ReaderFont(
        id: "aleo", name: "Aleo", source: .bundled(regular: "Aleo-Regular", bold: "Aleo-Bold"),
        group: .bookish, xHeightRatio: 0.507)

    // Heavy bottom
    public static let openDyslexic = ReaderFont(
        id: "opendyslexic", name: "OpenDyslexic",
        // No bold: the published Bold draws the comma of Romanian and Latvian letters above them (docs/FONTS.md).
        source: .bundled(regular: "OpenDyslexic-Regular", bold: nil),
        group: .heavyBottom, xHeightRatio: 0.560, ownLetterGapEm: 0.20, spaceEm: 0.847)

    // Friendly
    public static let rounded = ReaderFont(
        id: "rounded", name: "Rounded", source: .system(.rounded), group: .friendly)
    public static let comicRelief = ReaderFont(
        id: "comicrelief", name: "Comic Relief",
        source: .bundled(regular: "ComicRelief-Regular", bold: "ComicRelief-Bold"),
        // The file says 0.5396 in OS/2 sxHeight, but its "x" is drawn 0.5125 em tall. The drawn height counts.
        group: .friendly, xHeightRatio: 0.5125)

    // Typewriter
    public static let courierPrime = ReaderFont(
        id: "courierprime", name: "Courier Prime",
        source: .bundled(regular: "CourierPrime-Regular", bold: "CourierPrime-Bold"),
        group: .typewriter, xHeightRatio: 0.451171875, spaceEm: 0.600)

    /// In display order: group by group.
    public static let all: [ReaderFont] = [
        atkinson, inclusiveSans, luciole, system,
        lexend, verdana,
        literata, newYork, georgia, aleo,
        openDyslexic,
        rounded, comicRelief,
        courierPrime,
    ]

    /// Unknown ids fall back to Atkinson Hyperlegible.
    public static func byId(_ id: String) -> ReaderFont {
        all.first { $0.id == id } ?? atkinson
    }

    /// The fonts of one group that can draw `language`, in display order. May be empty: hide the group then.
    public static func inGroup(_ group: FontGroup, language: String) -> [ReaderFont] {
        all.filter { $0.group == group && $0.supports(language: language) }
    }

    /// Fonts for "Find my fastest font": the four of version 1.1, plus the reader's own font when it is another one.
    /// Never more than five, so the seven passages are never used twice.
    public static func speedTestIds(current: String, language: String) -> [String] {
        let four = [atkinson, lexend, literata, system], own = byId(current)
        return (four.contains(own) ? four : four + [own]).filter { $0.supports(language: language) }.map(\.id)
    }

    // MARK: Matched letter heights (CONTRACT-R4 section 1)

    public static let referenceXHeightRatio: Double = 0.496
    public static let plausibleXHeightRatio: ClosedRange<Double> = 0.3...0.75

    public static func matchedPointSize(sizePt: Double, xHeightRatio: Double?) -> Double {
        let size = sizePt.isFinite && sizePt > 0 ? sizePt : Double(Typo.sizePt.lowerBound)
        guard let r = xHeightRatio, r.isFinite, plausibleXHeightRatio.contains(r) else { return size }
        return size * referenceXHeightRatio / r
    }

    public func matchedPointSize(sizePt: Double, measuredXHeightRatio: Double? = nil) -> Double {
        Self.matchedPointSize(sizePt: sizePt, xHeightRatio: xHeightRatio ?? measuredXHeightRatio)
    }

    // MARK: Matched line spacing and gaps (new fonts only)

    /// Atkinson Hyperlegible's own line height in em: ascent 0.984 + descent 0.316, no line gap.
    public static let referenceAscentEm: Double = 0.984
    public static let referenceDescentEm: Double = 0.316
    public static var referenceLineEm: Double { referenceAscentEm + referenceDescentEm }

    /// Distance between baselines in points, equal to Atkinson's at the same settings. Use it as both the minimum and the
    /// maximum line height. nil for the four fonts of version 1.1: they keep `lineHeightMultiple`, so no page moves.
    public func linePitch(sizePt: Double, lineHeight: Double) -> Double? {
        evensLines ? Self.referenceLineEm * sizePt * lineHeight : nil
    }

    /// Letter spacing to add for the setting `requested`, in em of the drawn size. A font that is already wide starts from
    /// its own drawing: the first-run setting adds nothing, and every step above it widens the letters.
    public func addedLetterEm(_ requested: Double) -> Double {
        guard ownLetterGapEm > 0 else { return requested }
        return max(0, requested - min(ownLetterGapEm, SpacingDensity.firstRunDefault.letterEm))
    }

    /// Word spacing to add on top of the space glyph and `addedLetterEm`, in em of the drawn size.
    public func addedWordEm(_ requested: Double) -> Double {
        Typo.wordSpacingEm(letterEm: addedLetterEm(requested), spaceGlyphEm: spaceEm, ownLetterGapEm: ownLetterGapEm)
    }

    // MARK: Language coverage (docs/font-coverage.json, docs/FONTS.md)

    /// Fonts that lack a required letter of a language (primary language subtag). Installed and system fonts are also
    /// checked on the device, letter by letter, with `LanguageLetters.required(for:)`.
    static let unsupportedLanguages: [String: Set<String>] = [
        "atkinson": ["vi"], "luciole": ["vi"], "georgia": ["vi"], "comicrelief": ["vi"], "courierprime": ["vi"],
    ]

    public static func primaryLanguage(_ language: String) -> String {
        let lower = language.lowercased()
        let end = lower.firstIndex(where: { $0 == "-" || $0 == "_" }) ?? lower.endIndex
        return String(lower[..<end])
    }

    public func supports(language: String) -> Bool {
        !(Self.unsupportedLanguages[id]?.contains(Self.primaryLanguage(language)) ?? false)
    }

    public static func available(for language: String) -> [ReaderFont] {
        all.filter { $0.supports(language: language) }
    }

    public static func defaultId(for language: String) -> String {
        atkinson.supports(language: language) ? atkinson.id : lexend.id
    }

    public static func resolved(id: String, for language: String) -> ReaderFont {
        let f = byId(id)
        return f.supports(language: language) ? f : byId(defaultId(for: language))
    }
}
