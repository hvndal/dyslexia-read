import SwiftUI
import DRCore

// The current theme and the "Liquid Glass bars" choice, injected once by RootView so any view
// (and `ThemedButtonStyle()` / `ChromeGlassButtonStyle()`) can read them without passing them down by hand.
// The theme is `settings.effectiveTheme`: the page as drawn, including the Comfort filter's tint and dimming.

private struct DRThemeKey: EnvironmentKey {
    static let defaultValue: Theme = Theme.creamWhite
}

private struct DRGlassChromeKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

extension EnvironmentValues {
    var drTheme: Theme {
        get { self[DRThemeKey.self] }
        set { self[DRThemeKey.self] = newValue }
    }

    /// Mirrors `ReaderSettings.glassChrome`. RootView keeps it in step with the setting.
    var drGlassChrome: Bool {
        get { self[DRGlassChromeKey.self] }
        set { self[DRGlassChromeKey.self] = newValue }
    }
}
