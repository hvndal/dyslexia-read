import Foundation

/// A reading theme. Colors are `0xRRGGBB`.
///
/// Rules (docs/RESEARCH.md): never pure white or black; body text at least 4.5:1; the light themes
/// sit well above 7:1; dark themes sit in a capped 9...12:1 band so bright text does not glare.
public struct Theme: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let blurb: String
    public let dark: Bool
    public let bg: UInt32
    public let text: UInt32
    /// Secondary text (labels, hints). Still clears 4.5:1.
    public let muted: UInt32
    /// Cards and panels.
    public let surface: UInt32
    /// Bar behind the active line (Gray bar ruler).
    public let bar: UInt32
    /// Steady soft tint behind the word being spoken.
    public let speak: UInt32
    /// Buttons and links.
    public let accent: UInt32
    /// Text on `accent`.
    public let accentText: UInt32

    public init(id: String, name: String, blurb: String, dark: Bool,
                bg: UInt32, text: UInt32, muted: UInt32, surface: UInt32,
                bar: UInt32, speak: UInt32, accent: UInt32, accentText: UInt32) {
        self.id = id; self.name = name; self.blurb = blurb; self.dark = dark
        self.bg = bg; self.text = text; self.muted = muted; self.surface = surface
        self.bar = bar; self.speak = speak; self.accent = accent; self.accentText = accentText
    }

    /// Default (CONTRACT-R3 section 1). As close to white as we go: about 15:1 against the ink, where pure white
    /// would be 21:1 and glare. Still never `0xFFFFFF`.
    public static let creamWhite = Theme(
        id: "creamWhite", name: "Cream white", blurb: "Default. Near-white warm paper, soft on the eyes.", dark: false,
        bg: 0xFBF8F0, text: 0x1F1F1F, muted: 0x4F4A41, surface: 0xF3EEE2,
        bar: 0xE9DFC6, speak: 0xEEDDB0, accent: 0x6B4423, accentText: 0xFBF8F0)

    /// The softer cream (CONTRACT-R2 section 3), one step down from `creamWhite`.
    public static let cream = Theme(
        id: "cream", name: "Soft cream", blurb: "A softer cream paper, a little less bright.", dark: false,
        bg: 0xF8F4EA, text: 0x1F1F1F, muted: 0x4F4A41, surface: 0xF0EADD,
        bar: 0xE6DCC2, speak: 0xEBD9A8, accent: 0x6B4423, accentText: 0xF8F4EA)

    /// A deeper paper for lower glare in a bright room.
    public static let oat = Theme(
        id: "oat", name: "Oat", blurb: "Lower glare. A deeper oat paper.", dark: false,
        bg: 0xEFE8D8, text: 0x1F1F1F, muted: 0x4A453D, surface: 0xE6DECB,
        bar: 0xDACDAE, speak: 0xE1CD98, accent: 0x5B3A1E, accentText: 0xEFE8D8)

    /// A warm peach paper (CONTRACT-R4 section 2). About 13:1 text on page, every labelled pair at least 6:1.
    public static let peach = Theme(
        id: "peach", name: "Peach", blurb: "A warm peach paper, calm and low glare.", dark: false,
        bg: 0xF2DCC2, text: 0x1C1B18, muted: 0x4A3F33, surface: 0xEAD2B5,
        bar: 0xE2C4A0, speak: 0xE7C79A, accent: 0x6B3A1C, accentText: 0xF2DCC2)

    public static let softDark = Theme(
        id: "softDark", name: "Soft dark", blurb: "For light sensitivity. Charcoal, not black.", dark: true,
        bg: 0x222222, text: 0xD4D4D4, muted: 0xB3B3B3, surface: 0x2C2C2C,
        bar: 0x3A3A3A, speak: 0x4B4B52, accent: 0xD9C7A0, accentText: 0x222222)

    public static let warmDark = Theme(
        id: "warmDark", name: "Warm dark", blurb: "Dark with a warm tone, easy at night.", dark: true,
        bg: 0x2A2622, text: 0xD8D0C4, muted: 0xB5ADA1, surface: 0x34302B,
        bar: 0x443E37, speak: 0x574B3B, accent: 0xD9C7A0, accentText: 0x2A2622)

    public static let all: [Theme] = [creamWhite, cream, oat, peach, softDark, warmDark]

    /// Unknown ids fall back to `creamWhite`, the default page.
    public static func byId(_ id: String) -> Theme {
        all.first { $0.id == id } ?? creamWhite
    }

    /// Lightbox dimming may never push dimmed text below this ratio against the page.
    public static let minDimmedContrast: Double = 4.5

    /// Largest overlay opacity (page colour painted over the text) that keeps dimmed text at
    /// `minDimmedContrast` or better against the page. Rounded down to 0.01. This stops the
    /// active band turning into a bright slit on an unreadable page.
    public var maxDimAlpha: Double {
        // Continuous search with a little headroom, then confirm with the real 8 bit blend.
        func dimmedRatio(_ alpha: Double) -> Double {
            Contrast.ratio(Contrast.mix(bg, text, alpha: alpha), bg)
        }
        var lo = 0.0, hi = 1.0
        for _ in 0..<30 {
            let mid = (lo + hi) / 2
            if dimmedRatio(mid) >= Theme.minDimmedContrast + 0.05 { lo = mid } else { hi = mid }
        }
        var steps = Int((lo * 100).rounded(.down))
        while steps > 0 && dimmedRatio(Double(steps) / 100) < Theme.minDimmedContrast { steps -= 1 }
        return Double(steps) / 100
    }

    /// Strength of the sentence band (CONTRACT-R4 section 3): `speak` at about 40% over the page.
    public static let sentenceBandAlpha: Double = 0.4

    /// The soft tint under the whole sentence being spoken. A steady colour, never animated. Text stays well above
    /// 4.5:1 on it because it sits between the page and the spoken-word tint, which both keep that contrast.
    public var sentenceBand: UInt32 { Contrast.mix(speak, bg, alpha: Theme.sentenceBandAlpha) }
}
