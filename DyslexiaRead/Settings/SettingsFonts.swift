import SwiftUI
import UIKit
import DRCore

/// Shows a reader font in its own face, so a font list looks like what you would get.
/// Titles and labels on these screens use `ChromeFont.serifTitle` and `ChromeFont.label` from the shell;
/// only the specimen face is local, because ChromeFont knows nothing about Lexend or the system font.
///
/// Scales with Dynamic Type relative to `style`. A face that is not installed (or "system") gives the
/// system font, so a missing file never leaves the row blank.
enum SettingsFont {
    static func specimen(fontId: String, size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        let face = ReaderFont.byId(fontId)
        if let name = face.regular, UIFont(name: name, size: size) != nil {
            return Font.custom(name, size: size, relativeTo: style)
        }
        return Font.system(style)
    }
}
