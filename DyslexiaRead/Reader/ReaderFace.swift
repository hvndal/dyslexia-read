import CoreText
import DRCore
import SwiftUI
import UIKit

/// The one place that turns a `ReaderFont` into a face on this device. The page, the word card, one word at a time, the
/// onboarding sample, Settings and the speed test all ask here, so a font looks the same everywhere.
/// The four fonts of version 1.1 make exactly the same calls as before: same names, same probe, same fallbacks.
enum ReaderFace {

    /// `strokeWidth` for a bundled font without a usable bold (`ReaderFont.bold` nil). Negative = stroke and fill, in
    /// percent of the point size. -4 gives OpenDyslexic stems 0.1435 em wide; its own Bold has 0.1455.
    static let strokedBold: Double = -4

    /// Fonts without a known x-height are measured at a reading size: New York changes its drawing with the size.
    private static let probeSize: CGFloat = 21

    /// x-height / point size of the device's own font, measured once at 100 pt, as in version 1.1.
    private static let systemXHeightRatio: Double = {
        let probe = UIFont.systemFont(ofSize: 100, weight: .regular)
        return Double(probe.xHeight / probe.pointSize)
    }()

    // MARK: TextKit

    /// The face at `size`, or nil when this device does not have it.
    static func named(_ face: ReaderFont, size: CGFloat, bold: Bool = false) -> UIFont? {
        if case let .system(design) = face.source {
            return designed(UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular), design)
        }
        guard let regular = face.regular else { return nil }
        return UIFont(name: bold ? face.bold ?? regular : regular, size: size)
    }

    /// The face at `size`, or the device's own font when it is missing.
    static func uiFont(_ face: ReaderFont, size: CGFloat, bold: Bool = false) -> UIFont {
        named(face, size: size, bold: bold) ?? UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    /// Attributes for whole headings.
    static func boldAttributes(_ face: ReaderFont, size: CGFloat) -> [NSAttributedString.Key: Any] {
        var out: [NSAttributedString.Key: Any] = [.font: uiFont(face, size: size, bold: true)]
        if face.regular != nil, face.bold == nil, named(face, size: size) != nil { out[.strokeWidth] = strokedBold }
        return out
    }

    /// Attributes for Labs bold word starts: the bold face, or semibold for the device's own fonts.
    static func boldStartAttributes(_ face: ReaderFont, size: CGFloat) -> [NSAttributedString.Key: Any] {
        if face.regular != nil, named(face, size: size) != nil { return boldAttributes(face, size: size) }
        let semibold = UIFont.systemFont(ofSize: size, weight: .semibold)
        if case let .system(design) = face.source { return [.font: designed(semibold, design) ?? semibold] }
        return [.font: semibold]
    }

    private static func designed(_ base: UIFont, _ design: FontSource.SystemDesign) -> UIFont? {
        switch design {
        case .standard: return base
        case .serif: return base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: base.pointSize) }
        case .rounded: return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: base.pointSize) }
        }
    }

    /// The point size to draw `face` at for the reader size `sizePt`, so its letters are as tall as Atkinson's
    /// (CONTRACT-R4 section 1).
    static func matchedSize(_ face: ReaderFont, sizePt: Int) -> CGFloat {
        let size = Double(sizePt)
        var ratio = systemXHeightRatio
        if let known = face.xHeightRatio {
            if named(face, size: CGFloat(max(1, sizePt))) != nil { ratio = known }
        } else if face.id != ReaderFont.system.id, let probe = named(face, size: probeSize) {
            ratio = Double(probe.xHeight / probe.pointSize)
        }
        return CGFloat(ReaderFont.matchedPointSize(sizePt: size, xHeightRatio: ratio))
    }

    // MARK: SwiftUI

    /// Reading text at a fixed size (word card, one word at a time).
    static func fixed(_ face: ReaderFont, size: CGFloat) -> Font {
        if let name = face.regular, UIFont(name: name, size: size) != nil { return Font.custom(name, fixedSize: size) }
        switch face.source {
        case .system(.serif): return Font.system(size: size, design: .serif)
        case .system(.rounded): return Font.system(size: size, design: .rounded)
        default: return Font.system(size: size)
        }
    }

    /// Text that grows with Dynamic Type (the names in the font list).
    static func scaled(_ face: ReaderFont, size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        if let name = face.regular, UIFont(name: name, size: size) != nil {
            return Font.custom(name, size: size, relativeTo: style)
        }
        switch face.source {
        case .system(.serif): return Font.system(style, design: .serif)
        case .system(.rounded): return Font.system(style, design: .rounded)
        default: return Font.system(style)
        }
    }

    // MARK: The font list

    struct Section: Identifiable {
        let group: FontGroup
        let fonts: [ReaderFont]
        var id: String { group.id }
    }

    /// The font list, group by group. A font this device does not have, or that cannot draw `language`, is left out, and so
    /// is an empty group. The font in use is always listed, so a choice made before an update never disappears.
    static func sections(language: String, current: String) -> [Section] {
        let own = ReaderFont.byId(current).id
        return FontGroup.allCases.compactMap { group in
            let fonts = ReaderFont.all.filter { $0.group == group && ($0.id == own || isAvailable($0, language: language)) }
            return fonts.isEmpty ? nil : Section(group: group, fonts: fonts)
        }
    }

    /// True when the font is on this device and draws every letter `language` needs.
    static func isAvailable(_ face: ReaderFont, language: String) -> Bool {
        guard face.supports(language: language) else { return false }
        switch face.source {
        case .bundled, .system(.standard): return true
        case .installed, .system:
            guard let probe = named(face, size: probeSize) else { return false }
            return draws(LanguageLetters.required(for: language), with: probe)
        }
    }

    private static func draws(_ letters: String, with font: UIFont) -> Bool {
        let units = Array(letters.utf16)
        guard !units.isEmpty else { return true }
        var glyphs = [CGGlyph](repeating: 0, count: units.count)
        return CTFontGetGlyphsForCharacters(font as CTFont, units, &glyphs, units.count)
    }
}
