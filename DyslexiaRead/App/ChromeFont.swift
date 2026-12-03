import SwiftUI
import UIKit
import DRCore

/// Fonts for app chrome (docs/CONTRACT-R2.md section 4).
///
/// - `serifTitle(...)`: Literata, for screen titles, document titles and the onboarding headline.
/// - `label(...)`: Atkinson Hyperlegible, for labels, buttons, hints and body chrome text.
///
/// Both scale with Dynamic Type through `Font.custom(_:size:relativeTo:)`. If a bundled font is not
/// installed they fall back to the system font (the serif design for titles), so nothing breaks.
/// Reader body text does not use these: it uses `ReaderSettings.sizePt`.
enum ChromeFont {
    /// Literata Regular (or Bold). Quiet and book-like. Regular is the default.
    static func serifTitle(_ style: Font.TextStyle = .title2, bold: Bool = false) -> Font {
        if let name = installedName(ReaderFont.literata, bold: bold) {
            return Font.custom(name, size: baseSize(style), relativeTo: style)
        }
        return Font.system(style, design: .serif).weight(bold ? .bold : .regular)
    }

    /// Atkinson Hyperlegible Regular (or Bold). Use bold sparingly, for emphasis and the selected state.
    static func label(_ style: Font.TextStyle = .body, bold: Bool = false) -> Font {
        if let name = installedName(ReaderFont.atkinson, bold: bold) {
            return Font.custom(name, size: baseSize(style), relativeTo: style)
        }
        return Font.system(style).weight(bold ? .bold : .regular)
    }

    /// Earlier name for a screen or card title. Titles are now serif, so this is `serifTitle`.
    static func title(_ style: Font.TextStyle = .title2, bold: Bool = false) -> Font {
        serifTitle(style, bold: bold)
    }

    // MARK: Lookup

    /// PostScript names that `UIFont` can really load. Checked once.
    private static let installed: Set<String> = {
        var names = Set<String>()
        for face in [ReaderFont.atkinson, ReaderFont.literata] {
            for name in [face.regular, face.bold].compactMap({ $0 }) where UIFont(name: name, size: 12) != nil {
                names.insert(name)
            }
        }
        return names
    }()

    private static func installedName(_ face: ReaderFont, bold: Bool) -> String? {
        guard let name = bold ? face.bold : face.regular else { return nil }
        return installed.contains(name) ? name : nil
    }

    /// Point sizes at the standard Dynamic Type setting.
    private static func baseSize(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline: return 17
        case .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        default: return 17
        }
    }
}
