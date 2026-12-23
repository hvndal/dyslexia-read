import SwiftUI
import UIKit
import DRCore

// The resolved look of the bars, decided once in RootView. The default is flat, so a view that is shown without
// RootView (a preview, a separate hosting controller) is always readable.

private struct DRChromeLookKey: EnvironmentKey {
    static let defaultValue: ChromeLook = .solid(.notAvailable)
}

extension EnvironmentValues {
    var drChromeLook: ChromeLook {
        get { self[DRChromeLookKey.self] }
        set { self[DRChromeLookKey.self] = newValue }
    }
}

extension View {
    /// RootView: reads the system's settings, resolves the look and hands it to everything below.
    func resolvesChromeLook(wanted: Bool) -> some View {
        modifier(ChromeLookResolver(wanted: wanted))
    }
}

private struct ChromeLookResolver: ViewModifier {
    /// `settings.glassChrome`
    let wanted: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.environment(\.drChromeLook, ChromeLook.resolve(
            available: ChromeSystem.hasGlass,
            wanted: wanted,
            reduceTransparency: reduceTransparency || UIAccessibility.isReduceTransparencyEnabled,
            increaseContrast: contrast == .increased || UIAccessibility.isDarkerSystemColorsEnabled
        ))
    }
}
