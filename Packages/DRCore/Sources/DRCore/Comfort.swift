import Foundation

// Comfort filter (CONTRACT-R3 section 2): one saved bundle of calming measures that can be switched on and off.
// Neutral wording everywhere: this is reading comfort, not a medical treatment, and no condition is named.
// Evidence label for the bundle: Experimental (see docs/RESEARCH.md and docs/COMFORT.md).

/// The tint laid over the page by the comfort filter.
public enum ComfortTint: String, Codable, CaseIterable, Sendable {
    case none, rose, amber

    /// `0xRRGGBB` of the tint. `none` has no colour and returns 0.
    public var color: UInt32 {
        switch self {
        case .none: return 0
        case .rose: return 0xE9B8B0     // pale salmon
        case .amber: return 0xEFD29C
        }
    }
}

/// The saved bundle behind the "Comfort filter" switch. It never changes the stored reading settings:
/// `ReaderSettings.effective()` and `ReaderSettings.effectiveTheme` derive what the reader draws.
public struct ComfortFilter: Codable, Equatable, Sendable {
    /// Default `.rose`.
    public var tint: ComfortTint
    /// 0...0.35, default 0.16. How far the page colours move toward the tint.
    public var tintStrength: Double
    /// 0...0.25, default 0.06. Page dimming. Light themes only; dark themes ignore it.
    public var dim: Double
    /// Default true. Fine static grain (never animated).
    public var grain: Bool
    /// 0.02...0.05, default 0.03.
    public var grainOpacity: Double
    /// Default true. The reading guide becomes the gentle focus band (`RulerMode.lightbox`).
    public var gentleFocus: Bool
    /// 0...0.15, default 0.05. Added to the line height multiple (never beyond `Typo.lineHeight`).
    public var extraLineHeight: Double

    public static let tintStrengthRange: ClosedRange<Double> = 0...0.35
    public static let dimRange: ClosedRange<Double> = 0...0.25
    public static let grainOpacityRange: ClosedRange<Double> = 0.02...0.05
    public static let extraLineHeightRange: ClosedRange<Double> = 0...0.15

    /// Dark pages move toward the tint at this multiple of `tintStrength` (capped at 1). A dark page can only
    /// change colour at the same lightness (its contrast band is narrow), so the shift needs a little more push to show.
    static let darkTintGain: Double = 2.0

    public init() {
        tint = .rose
        tintStrength = 0.16
        dim = 0.06
        grain = true
        grainOpacity = 0.03
        gentleFocus = true
        extraLineHeight = 0.05
    }

    /// Clamps every number into its range (non-finite numbers fall back to the defaults), then reduces `dim` (light
    /// themes) and, if that is not enough, `tintStrength`, until the tinted page keeps its contrast:
    /// text:page at least 7:1 on light themes, inside 9...12:1 on dark themes, and every labelled pair at least 4.5:1.
    /// Idempotent. Values that already pass are left exactly as they are.
    public mutating func sanitize(for theme: Theme) {
        let d = ComfortFilter()
        tintStrength = Self.clamp(tintStrength, Self.tintStrengthRange, fallback: d.tintStrength)
        dim = Self.clamp(dim, Self.dimRange, fallback: d.dim)
        grainOpacity = Self.clamp(grainOpacity, Self.grainOpacityRange, fallback: d.grainOpacity)
        extraLineHeight = Self.clamp(extraLineHeight, Self.extraLineHeightRange, fallback: d.extraLineHeight)
        let limited = ComfortMath.limit(theme: theme, tint: tint, strength: tintStrength, dim: dim)
        tintStrength = limited.strength
        dim = limited.dim
    }

    /// Largest dim (in 0.01 steps, never above `dimRange.upperBound`) this theme allows with the current tint.
    /// 0 for dark themes, which ignore dim.
    public func maxDim(for theme: Theme) -> Double {
        guard !theme.dark else { return 0 }
        var steps = Int((Self.dimRange.upperBound * 100).rounded())
        while steps > 0 {
            let candidate = Double(steps) / 100
            if ComfortMath.accepts(theme: theme, tint: tint, strength: Self.clamp(tintStrength, Self.tintStrengthRange, fallback: 0.16), dim: candidate) {
                return candidate
            }
            steps -= 1
        }
        return 0
    }

    private static func clamp(_ v: Double, _ r: ClosedRange<Double>, fallback: Double) -> Double {
        guard v.isFinite else { return fallback }
        return min(max(v, r.lowerBound), r.upperBound)
    }

    // MARK: Codable (tolerant: a missing or damaged key keeps its default)

    private enum CodingKeys: String, CodingKey {
        case tint, tintStrength, dim, grain, grainOpacity, gentleFocus, extraLineHeight
    }

    public init(from decoder: Decoder) throws {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        func get<T: Decodable>(_ key: CodingKeys, _ current: T) -> T {
            ((try? c.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? current
        }
        tint = get(.tint, tint)
        tintStrength = get(.tintStrength, tintStrength)
        dim = get(.dim, dim)
        grain = get(.grain, grain)
        grainOpacity = get(.grainOpacity, grainOpacity)
        gentleFocus = get(.gentleFocus, gentleFocus)
        extraLineHeight = get(.extraLineHeight, extraLineHeight)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(tint, forKey: .tint)
        try c.encode(tintStrength, forKey: .tintStrength)
        try c.encode(dim, forKey: .dim)
        try c.encode(grain, forKey: .grain)
        try c.encode(grainOpacity, forKey: .grainOpacity)
        try c.encode(gentleFocus, forKey: .gentleFocus)
        try c.encode(extraLineHeight, forKey: .extraLineHeight)
    }
}

extension Theme {
    /// This theme under a comfort filter. Page colours (`bg`, `surface`, `bar`, `speak`) move toward the tint and are
    /// then dimmed (light themes only); `text`, `muted`, `accent` and `accentText` never change. The filter is
    /// sanitised against this theme first, so the result always keeps text:page at 7:1 or better (light) or inside
    /// 9...12:1 (dark), every labelled pair at 4.5:1 or better, and never uses pure white or black. `id`, `name`,
    /// `blurb` and `dark` stay those of the base theme. With tint `.none` and dim 0 (or tint strength 0 and dim 0)
    /// the same colours come back.
    public func applying(_ f: ComfortFilter) -> Theme {
        var g = f
        g.sanitize(for: self)
        return ComfortMath.build(theme: self, tint: g.tint, strength: g.tintStrength, dim: g.dim)
    }
}

extension ReaderSettings {
    /// The theme the reader should paint: the chosen theme, tinted and dimmed when the comfort filter is on.
    /// Always read colours from here, not from `effective().theme` (that one still names the base theme).
    public var effectiveTheme: Theme {
        comfortOn ? theme.applying(comfort) : theme
    }

    /// Settings as the reader should draw them. Pure: it never changes the stored settings, so turning the filter
    /// off restores the exact original setup. With the filter off this returns `self` unchanged.
    ///
    /// With the filter on:
    /// - `ruler` becomes `.lightbox` when `comfort.gentleFocus` is set;
    /// - `grain` and `grainOpacity` come from the filter;
    /// - the Labs switches (`labOneWord`, `labBoldStarts`) are off;
    /// - `lineHeight` becomes `min(Typo.lineHeight.upperBound, lineHeight + comfort.extraLineHeight)`;
    /// - `lightboxDim` is capped again against the tinted page (`effectiveTheme.maxDimAlpha`), so dimmed text stays
    ///   at 4.5:1 or better on the page actually drawn.
    /// The extra line height is folded into `lineHeight` and `comfort.extraLineHeight` is set to 0 in the returned
    /// value, so calling `effective()` again on the result changes nothing.
    public func effective() -> ReaderSettings {
        guard comfortOn else { return self }
        var r = self
        var f = comfort
        f.sanitize(for: theme)
        let drawn = theme.applying(f)
        if f.gentleFocus { r.ruler = .lightbox }
        // Labs experiments are disabled while the comfort filter is on (CONTRACT-R4 section 5).
        r.labOneWord = false
        r.labBoldStarts = false
        r.grain = f.grain
        r.grainOpacity = f.grainOpacity
        r.lineHeight = min(Typo.lineHeight.upperBound, lineHeight + f.extraLineHeight)
        let cap = drawn.maxDimAlpha
        r.lightboxDim = max(min(lightboxDim, cap), min(ReaderSettings.lightboxDimMin, cap))
        f.extraLineHeight = 0
        r.comfort = f
        return r
    }
}

/// The colour maths behind the filter. Internal: the public face is `Theme.applying` and `ComfortFilter.sanitize`.
enum ComfortMath {
    /// A copy of `theme` with the filter's page colours. Dark themes ignore `dim`.
    static func build(theme: Theme, tint: ComfortTint, strength: Double, dim: Double) -> Theme {
        let useTint = tint != .none && strength > 0
        let useDim = !theme.dark && dim > 0
        guard useTint || useDim else { return theme }
        func page(_ c: UInt32) -> UInt32 {
            var v = c
            if useTint {
                if theme.dark {
                    v = Contrast.mix(sameLightness(tint.color, as: v), v, alpha: min(1, strength * ComfortFilter.darkTintGain))
                } else {
                    v = Contrast.mix(tint.color, v, alpha: strength)
                }
            }
            if useDim { v = Contrast.mix(0x000000, v, alpha: dim) }
            return v
        }
        return Theme(id: theme.id, name: theme.name, blurb: theme.blurb, dark: theme.dark,
                     bg: page(theme.bg), text: theme.text, muted: theme.muted, surface: page(theme.surface),
                     bar: page(theme.bar), speak: page(theme.speak), accent: theme.accent, accentText: theme.accentText)
    }

    static func accepts(theme: Theme, tint: ComfortTint, strength: Double, dim: Double) -> Bool {
        acceptable(build(theme: theme, tint: tint, strength: strength, dim: dim), base: theme)
    }

    /// Largest `(strength, dim)` not above the requested pair that keeps the page acceptable. Reduces `dim` first
    /// (0.01 steps, light themes only), then `tintStrength` (0.01 steps). Strength 0 and dim 0 is the base theme itself.
    static func limit(theme: Theme, tint: ComfortTint, strength: Double, dim: Double) -> (strength: Double, dim: Double) {
        if accepts(theme: theme, tint: tint, strength: strength, dim: dim) { return (strength, dim) }
        var d = dim
        if !theme.dark {
            var steps = Int((dim * 100).rounded(.down))
            while steps > 0 {
                let candidate = Double(steps) / 100
                if candidate < dim - 1e-12, accepts(theme: theme, tint: tint, strength: strength, dim: candidate) {
                    return (strength, candidate)
                }
                steps -= 1
            }
            d = 0
            if accepts(theme: theme, tint: tint, strength: strength, dim: 0) { return (strength, 0) }
        }
        var steps = Int((strength * 100).rounded(.down))
        while steps > 0 {
            let candidate = Double(steps) / 100
            if candidate < strength - 1e-12, accepts(theme: theme, tint: tint, strength: candidate, dim: d) {
                return (candidate, d)
            }
            steps -= 1
        }
        return (0, d)
    }

    /// Pairs every theme must keep at 4.5:1 or better (text:page is checked separately, against its own band).
    private static func corePairs(_ t: Theme) -> [(UInt32, UInt32)] {
        [(t.text, t.surface), (t.text, t.bar), (t.text, t.speak),
         (t.muted, t.bg), (t.muted, t.surface),
         (t.accentText, t.accent), (t.accent, t.bg), (t.accent, t.surface)]
    }

    /// Pairs kept at 4.5:1 whenever the unfiltered theme already has them there (all light themes do; the dark
    /// themes' muted text on the spoken-word tint never did, and is never drawn there).
    private static func extraPairs(_ t: Theme) -> [(UInt32, UInt32)] {
        [(t.muted, t.bar), (t.muted, t.speak)]
    }

    static func acceptable(_ t: Theme, base: Theme) -> Bool {
        for c in [t.bg, t.text, t.muted, t.surface, t.bar, t.speak, t.accent, t.accentText] {
            if c == 0xFFFFFF || c == 0x000000 || c > 0xFFFFFF { return false }
        }
        let main = Contrast.ratio(t.text, t.bg)
        if t.dark {
            if main < 9 || main > 12 { return false }
        } else if main < 7 {
            return false
        }
        for (fg, bg) in corePairs(t) where Contrast.ratio(fg, bg) < 4.5 { return false }
        let before = extraPairs(base), after = extraPairs(t)
        for i in before.indices where Contrast.ratio(before[i].0, before[i].1) >= 4.5 && Contrast.ratio(after[i].0, after[i].1) < 4.5 {
            return false
        }
        return true
    }

    /// The tint colour scaled (in linear light) to the lightness of `c`, so a dark page can take on a hue without
    /// getting lighter and leaving its contrast band.
    static func sameLightness(_ tint: UInt32, as c: UInt32) -> UInt32 {
        let lt = Contrast.luminance(tint), lc = Contrast.luminance(c)
        guard lt > 0 else { return c }
        let f = lc / lt
        let (r, g, b) = Contrast.rgb(tint)
        func scaled(_ v: Int) -> Int { encode(min(1, linear(v) * f)) }
        return Contrast.hex(r: scaled(r), g: scaled(g), b: scaled(b))
    }

    private static func linear(_ v: Int) -> Double {
        let c = Double(v) / 255.0
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func encode(_ l: Double) -> Int {
        let v = l <= 0.0031308 ? 12.92 * l : 1.055 * pow(l, 1 / 2.4) - 0.055
        return Int((v * 255).rounded())
    }
}
