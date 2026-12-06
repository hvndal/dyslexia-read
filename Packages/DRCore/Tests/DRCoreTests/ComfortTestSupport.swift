import XCTest
@testable import DRCore

/// Page rules written from CONTRACT-R3 section 2 and docs/RESEARCH.md. They never call the production colour maths
/// (`ComfortMath`), only the public `Contrast` helpers, so a test cannot pass just because the code agrees with itself.
enum PageRules {
    typealias Pair = (name: String, fg: UInt32, bg: UInt32)

    static func colours(_ t: Theme) -> [(name: String, value: UInt32)] {
        [("bg", t.bg), ("text", t.text), ("muted", t.muted), ("surface", t.surface),
         ("bar", t.bar), ("speak", t.speak), ("accent", t.accent), ("accentText", t.accentText)]
    }

    /// The eleven labelled text pairs of a theme.
    static func labelledPairs(_ t: Theme) -> [Pair] {
        [("text/bg", t.text, t.bg), ("muted/bg", t.muted, t.bg),
         ("text/surface", t.text, t.surface), ("muted/surface", t.muted, t.surface),
         ("text/bar", t.text, t.bar), ("muted/bar", t.muted, t.bar),
         ("text/speak", t.text, t.speak), ("muted/speak", t.muted, t.speak),
         ("accentText/accent", t.accentText, t.accent),
         ("accent/bg", t.accent, t.bg), ("accent/surface", t.accent, t.surface)]
    }

    /// Pairs that clear 4.5:1 on every theme under every filter. `text/bg` is checked separately against its own band
    /// (7:1 or more on light pages, 9...12:1 on dark pages).
    static let required: Set<String> = ["text/surface", "text/bar", "text/speak", "muted/bg", "muted/surface",
                                        "accentText/accent", "accent/bg", "accent/surface"]

    /// Muted text on the bar and on the spoken-word tint stays at 4.5:1 wherever the plain theme already clears it. All
    /// three light themes do. The two dark themes never did for muted text on the spoken-word tint (it is not drawn there).
    static let keptWhereThePlainThemeClearsIt: Set<String> = ["muted/bar", "muted/speak"]

    /// Everything wrong with `drawn` as a page derived from `base`. Empty means the page is fine.
    static func violations(_ drawn: Theme, base: Theme) -> [String] {
        var out: [String] = []
        for c in colours(drawn) {
            if c.value == 0xFFFFFF { out.append("\(c.name) is pure white") }
            if c.value == 0x000000 { out.append("\(c.name) is pure black") }
            if c.value > 0xFFFFFF { out.append("\(c.name) does not fit in 24 bits") }
        }
        let main = Contrast.ratio(drawn.text, drawn.bg)
        if drawn.dark {
            if main < 9 || main > 12 { out.append("text:bg \(main) is outside 9...12") }
        } else if main < 7 {
            out.append("text:bg \(main) is under 7")
        }
        var plain: [String: Double] = [:]
        for p in labelledPairs(base) { plain[p.name] = Contrast.ratio(p.fg, p.bg) }
        for p in labelledPairs(drawn) {
            let r = Contrast.ratio(p.fg, p.bg)
            if required.contains(p.name), r < 4.5 { out.append("\(p.name) \(r) is under 4.5") }
            if keptWhereThePlainThemeClearsIt.contains(p.name), (plain[p.name] ?? 0) >= 4.5, r < 4.5 {
                out.append("\(p.name) \(r) fell under 4.5 (plain theme \(plain[p.name] ?? 0))")
            }
        }
        return out
    }

    /// The ink, the accent and the identity of a theme never change under the filter.
    static func unchangedParts(_ drawn: Theme, base: Theme) -> [String] {
        var out: [String] = []
        if drawn.text != base.text { out.append("text changed") }
        if drawn.muted != base.muted { out.append("muted changed") }
        if drawn.accent != base.accent { out.append("accent changed") }
        if drawn.accentText != base.accentText { out.append("accentText changed") }
        if drawn.id != base.id { out.append("id changed") }
        if drawn.name != base.name { out.append("name changed") }
        if drawn.blurb != base.blurb { out.append("blurb changed") }
        if drawn.dark != base.dark { out.append("dark changed") }
        return out
    }

    static func assertFine(_ drawn: Theme, base: Theme, _ context: @autoclosure () -> String,
                           file: StaticString = #filePath, line: UInt = #line) {
        let problems = violations(drawn, base: base) + unchangedParts(drawn, base: base)
        XCTAssertTrue(problems.isEmpty, "\(context()): \(problems.joined(separator: "; "))", file: file, line: line)
    }

    /// The page a light theme gets for a filter, worked out here from the contract: the page colours move toward the
    /// tint by `strength`, then are dimmed toward black by `dim`. (Dark pages are not rebuilt here: their tint keeps
    /// the lightness, which only the production code knows how to do.)
    static func lightPage(_ t: Theme, tint: ComfortTint, strength: Double, dim: Double) -> Theme {
        precondition(!t.dark)
        func page(_ c: UInt32) -> UInt32 {
            var v = c
            if tint != .none, strength > 0 { v = Contrast.mix(tint.color, v, alpha: strength) }
            if dim > 0 { v = Contrast.mix(0x000000, v, alpha: dim) }
            return v
        }
        return Theme(id: t.id, name: t.name, blurb: t.blurb, dark: false, bg: page(t.bg), text: t.text, muted: t.muted,
                     surface: page(t.surface), bar: page(t.bar), speak: page(t.speak), accent: t.accent, accentText: t.accentText)
    }
}

/// Filters across the whole range of what a person (or a damaged file) could ask for.
enum ComfortGrid {
    static let strengths: [Double] = [0, 0.05, 0.1, 0.16, 0.2, 0.25, 0.3, 0.35]
    static let wildStrengths: [Double] = [-1, 0.5, 1, 1000, .nan, .infinity, -.infinity]
    static let dims: [Double] = [0, 0.03, 0.06, 0.1, 0.15, 0.2, 0.25]
    static let wildDims: [Double] = [-1, 0.3, 0.4, 1, .nan, .infinity, -.infinity]

    static func filter(_ tint: ComfortTint, _ strength: Double, _ dim: Double) -> ComfortFilter {
        var f = ComfortFilter()
        f.tint = tint
        f.tintStrength = strength
        f.dim = dim
        return f
    }

    /// Every tint x strength x dim, in range and out of range.
    static func everyFilter() -> [ComfortFilter] {
        var out: [ComfortFilter] = []
        for tint in ComfortTint.allCases {
            for s in strengths + wildStrengths {
                for d in dims + wildDims { out.append(filter(tint, s, d)) }
            }
        }
        return out
    }

    /// Only the values the settings screen can reach.
    static func inRangeFilters() -> [ComfortFilter] {
        var out: [ComfortFilter] = []
        for tint in ComfortTint.allCases {
            for s in strengths {
                for d in dims { out.append(filter(tint, s, d)) }
            }
        }
        return out
    }
}

/// Light pages built so that exactly ONE labelled pair is the tightest (just over 4.5:1) and every other pair has room.
/// The shipped pages never need most of the filter's rules (their muted text on the bar always runs out first), so
/// these pages are what proves that each rule really is enforced.
enum TightPages {
    struct Page {
        let pair: String          // the labelled pair that is tight, as named in `PageRules.labelledPairs`
        let minimum: Double       // the floor that pair has to keep: 4.5, or 7 for the body text on the page
        let theme: Theme
        init(pair: String, minimum: Double = 4.5, theme: Theme) {
            self.pair = pair; self.minimum = minimum; self.theme = theme
        }
    }

    private static func grey(_ v: Int) -> UInt32 { UInt32(v) << 16 | UInt32(v) << 8 | UInt32(v) }

    /// The darkest grey that still puts `fg` (a dark colour) at `minimum`:1 or better against it.
    static func darkestGrey(clearing fg: UInt32, minimum: Double = 4.5) -> UInt32 {
        var best = grey(0xF4)
        for v in stride(from: 0xF4, through: 0x30, by: -1) {
            if Contrast.ratio(fg, grey(v)) >= minimum { best = grey(v) } else { break }
        }
        return best
    }

    /// The lightest grey that still sits at `minimum`:1 or better against `page` (a light colour).
    static func lightestGrey(against page: UInt32, minimum: Double = 4.5) -> UInt32 {
        var best = grey(0x24)
        for v in 0x24...0xC0 {
            if Contrast.ratio(grey(v), page) >= minimum { best = grey(v) } else { break }
        }
        return best
    }

    static let text: UInt32 = 0x141414
    static let muted: UInt32 = 0x3C3C3C
    static let page: UInt32 = 0xF4F4F4

    private static func theme(_ id: String, bg: UInt32 = page, surface: UInt32 = page, bar: UInt32 = page, speak: UInt32 = page,
                              accent: UInt32 = 0x242424, text: UInt32 = TightPages.text, muted: UInt32 = TightPages.muted) -> Theme {
        Theme(id: id, name: id, blurb: "Test page.", dark: false, bg: bg, text: text, muted: muted, surface: surface,
              bar: bar, speak: speak, accent: accent, accentText: page)
    }

    static func all() -> [Page] {
        let lightAccent = lightestGrey(against: page)
        return [
            // The body text is the tight one: as light as it may be while still at 7:1 on the page. The muted ink is darker
            // here, so the 4.5:1 rules have room.
            Page(pair: "text/bg", minimum: 7, theme: theme("tightTextBg", text: lightestGrey(against: page, minimum: 7), muted: 0x141414)),
            Page(pair: "muted/bg", theme: theme("tightMutedBg", bg: darkestGrey(clearing: muted))),
            Page(pair: "muted/surface", theme: theme("tightMutedSurface", surface: darkestGrey(clearing: muted))),
            // Body text is normally darker than muted text, which makes muted/surface bind before text/surface can. Here the
            // muted ink is the darker one, so text/surface is the tight pair.
            Page(pair: "text/surface", theme: theme("tightTextSurface", surface: darkestGrey(clearing: 0x3C3C3C), text: 0x3C3C3C, muted: 0x141414)),
            Page(pair: "text/bar", theme: theme("tightTextBar", bar: darkestGrey(clearing: text))),
            Page(pair: "text/speak", theme: theme("tightTextSpeak", speak: darkestGrey(clearing: text))),
            Page(pair: "muted/bar", theme: theme("tightMutedBar", bar: darkestGrey(clearing: muted))),
            Page(pair: "muted/speak", theme: theme("tightMutedSpeak", speak: darkestGrey(clearing: muted))),
            // The accent is the tight one; the page it is checked against is the slightly darker of the two.
            Page(pair: "accent/bg", theme: theme("tightAccentBg", bg: page, surface: 0xF8F8F8, accent: lightAccent)),
            Page(pair: "accent/surface", theme: theme("tightAccentSurface", bg: 0xF8F8F8, surface: page, accent: lightAccent)),
        ]
    }
}

extension Theme {
    /// A light page whose muted text only just clears 4.5:1 (4.54), so almost any tint or dimming breaks it. Used to
    /// exercise the back-off paths that the shipped palettes never need.
    static let edgeLight = Theme(
        id: "edgeLight", name: "Edge light", blurb: "Test page.", dark: false,
        bg: 0xF0F0F0, text: 0x1F1F1F, muted: 0x6D6D6D, surface: 0xF0F0F0,
        bar: 0xEBEBEB, speak: 0xEDEDED, accent: 0x5B3A1E, accentText: 0xF0F0F0)

    /// A dark page whose text:page ratio (11.98) sits right under the 12:1 ceiling, so a tint can push it over.
    static let edgeDark = Theme(
        id: "edgeDark", name: "Edge dark", blurb: "Test page.", dark: true,
        bg: 0x181818, text: 0xD4D4D4, muted: 0xB3B3B3, surface: 0x1E1E1E,
        bar: 0x2E2E2E, speak: 0x3E3E46, accent: 0xD9C7A0, accentText: 0x181818)
}
