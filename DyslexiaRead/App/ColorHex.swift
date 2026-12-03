import SwiftUI
import UIKit
import DRCore

// DRCore stores colours as 0xRRGGBB so the package has no UI dependency.
// These helpers are the only place the app turns those numbers into UI colours.

extension Color {
    /// `0xRRGGBB`, fully opaque unless `opacity` is given.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension UIColor {
    /// `0xRRGGBB`, fully opaque unless `alpha` is given.
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Theme {
    // SwiftUI colours
    var bgColor: Color { Color(hex: bg) }
    var textColor: Color { Color(hex: text) }
    var mutedColor: Color { Color(hex: muted) }
    var surfaceColor: Color { Color(hex: surface) }
    var accentColor: Color { Color(hex: accent) }
    var accentTextColor: Color { Color(hex: accentText) }
    var barColor: Color { Color(hex: bar) }
    var speakColor: Color { Color(hex: speak) }
    /// Hairline for rules and outlines: the muted colour softened toward the page colour.
    var borderColor: Color { Color(hex: Contrast.mix(muted, bg, alpha: 0.7)) }

    // UIKit colours (for TextKit and UIKit-backed views)
    var uiBg: UIColor { UIColor(hex: bg) }
    var uiText: UIColor { UIColor(hex: text) }
    var uiMuted: UIColor { UIColor(hex: muted) }
    var uiSurface: UIColor { UIColor(hex: surface) }
    var uiBar: UIColor { UIColor(hex: bar) }
    var uiSpeak: UIColor { UIColor(hex: speak) }
    var uiAccent: UIColor { UIColor(hex: accent) }
    var uiAccentText: UIColor { UIColor(hex: accentText) }

    /// Matches `RootView.preferredColorScheme`.
    var colorScheme: ColorScheme { dark ? .dark : .light }
}
