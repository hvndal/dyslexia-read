import Foundation

// A colour for each area of the app (docs/CONTRACT-R5.md sections 2.6 and 5). The colours are worked out from the finished
// theme, so they follow every page colour and the Comfort filter, and nothing about them is stored except the strength.

/// The places in the app that have a colour of their own.
public enum AppArea: String, CaseIterable, Sendable {
    case read, library, listen, study, comfort
    /// The "Try" section.
    case tryout
}

/// How strong the area colours are. `off` gives the single accent and plain cards of version 1.1.
public enum AreaColorStrength: String, Codable, CaseIterable, Sendable {
    case full, soft, off
}

extension Theme {
    /// Smallest contrast an area colour may have against anything it is drawn on.
    public static let minAreaContrast: Double = 4.5
    /// Smallest contrast of the text colour on a tinted card.
    public static let minTextOnTint: Double = 6

    /// Ink, tint and solid fill as designed, on Cream white (light) and Soft dark (dark). Teal and plum are far enough apart to
    /// be told from each other with red-green colour blindness.
    private struct AreaPalette {
        var ink: UInt32, tint: UInt32
        var darkInk: UInt32, darkTint: UInt32, darkFill: UInt32, darkCover: UInt32
    }

    private static func palette(_ area: AppArea) -> AreaPalette {
        switch area {
        case .read:
            return AreaPalette(ink: 0x6B4423, tint: 0xF3E2C9,
                               darkInk: 0xD9C7A0, darkTint: 0x453B2E, darkFill: 0x655336, darkCover: 0x5A4C3A)
        case .library:
            return AreaPalette(ink: 0x045D69, tint: 0xD3EAE9,
                               darkInk: 0x8ACFD6, darkTint: 0x173533, darkFill: 0x206065, darkCover: 0x2C5552)
        case .listen:
            return AreaPalette(ink: 0x425198, tint: 0xDDE1F5,
                               darkInk: 0x879FE1, darkTint: 0x2D3650, darkFill: 0x4C5676, darkCover: 0x3A4668)
        case .study:
            return AreaPalette(ink: 0x652152, tint: 0xE5C3CF,
                               darkInk: 0xC992AB, darkTint: 0x4C3843, darkFill: 0x734C5E, darkCover: 0x5A3D4E)
        case .comfort:
            return AreaPalette(ink: 0x315E39, tint: 0xDCEBD6,
                               darkInk: 0x93B97D, darkTint: 0x2D3C29, darkFill: 0x435D3A, darkCover: 0x3B5035)
        case .tryout:
            return AreaPalette(ink: 0x8C3B2A, tint: 0xF8DED3,
                               darkInk: 0xE3AA96, darkTint: 0x46312B, darkFill: 0x744A3E, darkCover: 0x5E4036)
        }
    }

    /// The area's colour for words, symbols and outlines. It is mixed toward the text colour in small steps until it
    /// reads at 4.5:1 or better on the page, on panels, on its own tint, and under the words of a solid button.
    public func areaInk(_ area: AppArea, _ strength: AreaColorStrength = .full) -> UInt32 {
        if strength == .off { return accent }
        let colors = Self.palette(area)
        // Reading keeps the theme's own accent, so each page colour stays as it was designed.
        let base = area == .read ? accent : (dark ? colors.darkInk : colors.ink)
        let places = [bg, surface, areaTint(area, strength), accentText]
        for step in 0...20 {
            let ink = Contrast.mix(text, base, alpha: Double(step) / 20)
            if places.allSatisfy({ Contrast.ratio(ink, $0) >= Self.minAreaContrast }) { return ink }
        }
        return text
    }

    /// The soft, opaque colour of a card or a chosen tab in this area. It moves with the page: a darker or warmer page gives
    /// a darker or warmer tint.
    public func areaTint(_ area: AppArea, _ strength: AreaColorStrength = .full) -> UInt32 {
        if strength == .off { return surface }
        let colors = Self.palette(area)
        let reference: UInt32 = dark ? Theme.softDark.bg : Theme.creamWhite.bg
        let full = Self.scaled(dark ? colors.darkTint : colors.tint, by: bg, over: reference)
        let wanted = strength == .soft ? Contrast.mix(full, bg, alpha: 0.5) : full
        // Cards hold text that people read, so a tint gives way before the text gets hard to see.
        for step in 0..<20 {
            let tint = Contrast.mix(bg, wanted, alpha: Double(step) / 20)
            if Contrast.ratio(text, tint) >= Self.minTextOnTint { return tint }
        }
        return bg
    }

    /// The secondary text colour for small words on `background` (a tinted card, for example). The theme's own muted colour
    /// where it reads at 4.5:1 or better, otherwise a little closer to the text colour.
    public func muted(on background: UInt32) -> UInt32 {
        for step in 0...20 {
            let tone = Contrast.mix(text, muted, alpha: Double(step) / 20)
            if Contrast.ratio(tone, background) >= Self.minAreaContrast { return tone }
        }
        return text
    }

    /// A solid button in this area. On light pages it is the ink itself. On dark pages it is a deep tone, because a large pale
    /// button is the brightest thing on the screen; draw a 1.5 pt outline in `areaInk` around it there.
    public func areaFill(_ area: AppArea, _ strength: AreaColorStrength = .full) -> UInt32 {
        if strength == .off { return accent }
        return dark ? Self.palette(area).darkFill : areaInk(area, strength)
    }

    /// Words on `areaFill`.
    public func onArea(_ area: AppArea, _ strength: AreaColorStrength = .full) -> UInt32 {
        dark && strength != .off ? text : accentText
    }

    /// The cloth of a book cover without a picture. An object with its own colour, so it does not follow the strength.
    public func areaCover(_ area: AppArea) -> UInt32 {
        let colors = Self.palette(area)
        return dark ? colors.darkCover : colors.ink
    }

    /// The title and the frame on a cloth cover.
    public var coverText: UInt32 { dark ? 0xD8D4CC : 0xFBF8F0 }

    /// Each channel of `color` times page / reference, never above 255.
    private static func scaled(_ color: UInt32, by page: UInt32, over reference: UInt32) -> UInt32 {
        var out: UInt32 = 0
        for shift in [UInt32(16), 8, 0] {
            let c = Double((color >> shift) & 0xFF)
            let p = Double((page >> shift) & 0xFF)
            let r = Double(max(1, (reference >> shift) & 0xFF))
            out |= UInt32(min(255, max(0, (c * p / r).rounded()))) << shift
        }
        return out
    }

    /// Page colour painted under glass that content can pass behind (the tab bar over the library). At 0.80 the text colour
    /// keeps at least 5:1 whatever is behind it, on every page and with every Comfort setting. Only the text colour may be
    /// used on glass: the muted colour can fall below 4.5:1 there.
    public static let chromePlateAlpha: Double = 0.80

    /// What that layer looks like over `content`, before the glass itself.
    public func chromePlate(over content: UInt32) -> UInt32 {
        Contrast.mix(bg, content, alpha: Theme.chromePlateAlpha)
    }
}
