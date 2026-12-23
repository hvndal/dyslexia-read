import Foundation

/// Typography limits and the coupling between letter spacing and word spacing.
public enum Typo {
    /// Extra letter spacing, in em. CONTRACT-R4 section 1 caps it at 0.18 (the second brief's useful band starts at
    /// +0.12 em; more than that slows skilled readers). The word gap keeps growing faster (see `wordSpacingEm`).
    public static let letterEm: ClosedRange<Double> = 0.02...0.18
    /// Line height multiple. The upper end leaves room for stacked accents (see `AccentSupport`) and the comfort filter.
    public static let lineHeight: ClosedRange<Double> = 1.5...1.8
    /// Target characters per line.
    public static let cpl: ClosedRange<Int> = 25...60
    /// Reader body size in points (CONTRACT-R4: 16...36, default 21). This is the size of Atkinson Hyperlegible;
    /// other fonts are scaled to the same x-height (see `ReaderFont.matchedPointSize`).
    public static let sizePt: ClosedRange<Int> = 16...36
    /// Gap after a paragraph, in line heights (CONTRACT-R4: 0.5...2.0). 1.0 with line height 1.5-1.6 is about 1.5x text size.
    public static let paragraphSpacing: ClosedRange<Double> = 0.5...2.0

    /// WCAG 1.4.12 word spacing floor, in em.
    public static let wcagWordSpacingEm: Double = 0.16
    /// Typical width of a space glyph, in em.
    public static let spaceGlyphEm: Double = 0.25
    /// Smallest allowed ratio of the visible word gap to the letter gap.
    public static let minWordToLetterRatio: Double = 3.5

    /// Extra word gap in em (CSS `word-spacing` style), coupled to `letterEm`.
    /// Widening letters without widening word gaps slows reading, so the visible word gap stays at
    /// least 3.5 times the letter gap, and never drops below the WCAG floor of 0.16 em.
    /// Works for any positive `letterEm`, inside the slider range or not.
    ///
    /// `spaceGlyphEm` is the width of the font's own space, `ownLetterGapEm` the letter spacing drawn into the font.
    /// A font whose space is already as wide as an ordinary space plus the WCAG gap (OpenDyslexic 0.847,
    /// Courier Prime 0.600) gets no forced extra. The defaults give the version 1.1 result for every value.
    public static func wordSpacingEm(letterEm: Double, spaceGlyphEm: Double = Typo.spaceGlyphEm,
                                     ownLetterGapEm: Double = 0) -> Double {
        let l = safe(letterEm)
        let needGap = minWordToLetterRatio * (ownLetterGapEm + l)   // visible gap between words, in em
        let extra = needGap - spaceGlyphEm - l             // what must be added on top of the space
        let floor = spaceGlyphEm >= Typo.spaceGlyphEm + wcagWordSpacingEm ? 0 : wcagWordSpacingEm
        return max(floor, roundedUp(extra + 0.04))
    }

    /// Visible gap between words divided by the gap between letters.
    /// Model: word gap = space glyph + extra word spacing + letter spacing.
    public static func wordToLetterRatio(letterEm: Double) -> Double {
        let l = safe(letterEm)
        return (spaceGlyphEm + wordSpacingEm(letterEm: l) + l) / l
    }

    // A letter gap of zero or less (or NaN) would divide by zero. Treat it as the smallest slider value.
    private static func safe(_ v: Double) -> Double {
        v.isFinite && v > 0.001 ? v : letterEm.lowerBound
    }

    private static func roundedUp(_ v: Double) -> Double { (v * 1000).rounded(.up) / 1000 }
}
