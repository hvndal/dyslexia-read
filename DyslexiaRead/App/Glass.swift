import SwiftUI
import UIKit
import DRCore

// Liquid Glass for app chrome (docs/CONTRACT-R2.md section 2).
//
// This file is the only place glass is used. Rules:
// - Controls and bars only: the library add button, the reader's top and bottom bars, the Settings
//   Done button. Never behind reading text, never on the page, never tinted.
// - Static. Only the plain regular glass material: no interactive glass, no glass containers, no morphing
//   identifiers or unions, no animation of any kind.
// - iOS 26 with the Xcode 26 toolchain only. Everywhere else (older iOS, older toolchain, glass switched
//   off in Settings, Reduce Transparency on) the fallback is a flat theme surface with a 1 pt hairline.

extension View {
    /// Puts this control or bar on static Liquid Glass shaped like `shape`, or on the solid fallback.
    ///
    /// - Parameters:
    ///   - theme: supplies the fallback fill and hairline.
    ///   - enabled: pass `model.settings.glassChrome`. `false` always gives the solid fallback.
    ///   - shape: the outline of the control, for example `RoundedRectangle(cornerRadius: 10)`.
    func chromeGlass<S: Shape>(_ theme: Theme, enabled: Bool, in shape: S) -> some View {
        modifier(ChromeGlassModifier(theme: theme, enabled: enabled, shape: shape))
    }
}

struct ChromeGlassModifier<S: Shape>: ViewModifier {
    let theme: Theme
    let enabled: Bool
    let shape: S

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled && !reduceTransparency && !UIAccessibility.isReduceTransparencyEnabled {
            glass(content)
        } else {
            solid(content)
        }
    }

    /// iOS 26 glass, guarded twice: the toolchain (so older Xcode still compiles this file) and the OS.
    @ViewBuilder
    private func glass(_ content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular, in: shape)
                // A fine edge so the control still reads on a flat cream page.
                .overlay(shape.stroke(theme.borderColor, lineWidth: AppMetrics.hairline))
        } else {
            solid(content)
        }
        #else
        solid(content)
        #endif
    }

    /// Flat surface with a 1 pt hairline.
    private func solid(_ content: Content) -> some View {
        content
            .background(shape.fill(theme.surfaceColor))
            .overlay(shape.stroke(theme.borderColor, lineWidth: AppMetrics.outline))
    }
}

/// A labelled button on static glass (or the solid fallback). For the few controls the contract allows
/// on glass. 44 pt minimum, instant pressed tint, ring for keyboard focus.
///
/// `ChromeGlassButtonStyle()` reads the theme and the glass choice from the environment (RootView sets both).
/// `ChromeGlassButtonStyle(theme, enabled: model.settings.glassChrome)` pins them.
struct ChromeGlassButtonStyle: ButtonStyle {
    let theme: Theme?
    let glass: Bool?

    init(theme: Theme? = nil, glass: Bool? = nil) {
        self.theme = theme
        self.glass = glass
    }

    init(_ theme: Theme, enabled: Bool) {
        self.theme = theme
        self.glass = enabled
    }

    func makeBody(configuration: Configuration) -> some View {
        ChromeGlassButtonBody(configuration: configuration, themeOverride: theme, glassOverride: glass)
    }
}

extension ButtonStyle where Self == ChromeGlassButtonStyle {
    /// `.buttonStyle(.chromeGlass)`: theme and glass choice from the environment.
    static var chromeGlass: ChromeGlassButtonStyle { ChromeGlassButtonStyle() }
}

private struct ChromeGlassButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let themeOverride: Theme?
    let glassOverride: Bool?

    @Environment(\.drTheme) private var environmentTheme
    @Environment(\.drGlassChrome) private var environmentGlass
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        let theme = themeOverride ?? environmentTheme
        let glassOn = glassOverride ?? environmentGlass
        let shape = RoundedRectangle(cornerRadius: AppMetrics.controlRadius, style: .continuous)
        configuration.label
            .font(ChromeFont.label(.body, bold: true))
            .foregroundStyle(theme.textColor)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minWidth: AppMetrics.minTarget, minHeight: AppMetrics.minTarget)
            .chromeGlass(theme, enabled: glassOn, in: shape)
            .overlay {
                if isFocused {
                    shape.strokeBorder(theme.textColor, lineWidth: 3)
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
            .contentShape(shape)
            .focusEffectDisabled()
    }
}
