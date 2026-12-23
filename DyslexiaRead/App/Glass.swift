import SwiftUI
import UIKit
import DRCore

// Liquid Glass for app chrome.
//
// This file is the only place glass is used. Rules:
// - Controls and bars only. Never the reading page, long text, a card with text on it, or a test.
// - Static. Only the regular material. No interactive glass, no `.glass` button styles, no glass IDs, no unions, no
//   animation. Glass shapes that sit close together share one container with spacing 0, so they never reach for
//   each other.
// - Words on glass always use the theme's text colour. A chosen state or a main action is a solid block on top of the
//   glass, so its contrast is known.
// - The same shape and size as a flat theme surface on older iOS, with the switch off, and with the system's Reduce
//   Transparency or Increase Contrast on.

/// What can be behind a piece of glass.
enum ChromeBackdrop {
    /// Only the flat page. The screen itself makes sure nothing scrolls behind it (the reader).
    case page
    /// A strip in the page colour is painted behind the bar, right to the edge of the screen. For screens whose text
    /// scrolls.
    case strip
    /// Content scrolls behind it (the library's covers). A page-coloured plate goes under the glass, so a dark cover can
    /// never turn the glass dark under dark words. Not for use inside `ChromeGlassGroup`.
    case content
}

enum ChromeSystem {
    /// This build and this iOS version can draw Liquid Glass.
    static var hasGlass: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }
}

extension View {
    /// Puts this control or bar on static Liquid Glass shaped like `shape`, or on the flat fallback.
    ///
    /// - Parameters:
    ///   - theme: supplies the fallback fill and the outline.
    ///   - enabled: `false` always gives the flat fallback. `true` follows `\.drChromeLook`, which RootView keeps in step
    ///     with the app's own switch and the system's accessibility settings.
    ///   - shape: the outline of the control, for example `RoundedRectangle(cornerRadius: 10)`.
    ///   - backdrop: what can be behind it.
    ///   - area: a light wash of that area's colour. At most one tinted piece of glass on a screen.
    func chromeGlass<S: Shape>(_ theme: Theme, enabled: Bool, in shape: S,
                               over backdrop: ChromeBackdrop = .page, area: AppArea? = nil) -> some View {
        modifier(ChromeGlassModifier(theme: theme, enabled: enabled, shape: shape, backdrop: backdrop, area: area))
    }
}

extension View {
    /// Switches off the system's own blur where scrolling content meets a bar or the edge of the screen (iOS 26 and
    /// later). For scroll views whose text already ends at an opaque strip in the page colour (`ChromeBackdrop.strip`):
    /// one calm edge, not two.
    @ViewBuilder
    func plainScrollEdges() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            scrollEdgeEffectHidden(true, for: .all)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

struct ChromeGlassModifier<S: Shape>: ViewModifier {
    let theme: Theme
    let enabled: Bool
    let shape: S
    let backdrop: ChromeBackdrop
    let area: AppArea?

    @Environment(\.drChromeLook) private var look
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.drAreaStrength) private var strength

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled && look == .glass {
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
                // A fine edge so the control still reads on a flat cream page. It goes before the glass, because the
                // effect captures the view as it is here and draws the material behind it.
                .overlay(shape.stroke(theme.borderColor, lineWidth: AppMetrics.hairline))
                .glassEffect(Glass.regular.tint(tint), in: shape)
                .glassEffectTransition(.identity)
                .background {
                    if backdrop == .content {
                        shape.fill(theme.bgColor.opacity(Theme.chromePlateAlpha))
                    }
                }
        } else {
            solid(content)
        }
        #else
        solid(content)
        #endif
    }

    /// Flat surface with a 1 pt outline, stronger when Increase Contrast is on.
    private func solid(_ content: Content) -> some View {
        content
            .background(shape.fill(fill))
            .overlay(shape.stroke(contrast == .increased ? theme.mutedColor : theme.borderColor,
                                  lineWidth: AppMetrics.outline))
    }

    /// nil is plain glass. The strength leaves the theme's text far above 7:1 on the tinted page.
    private var tint: Color? {
        area.map { theme.inkColor($0, strength).opacity(theme.dark ? 0.12 : 0.16) }
    }

    private var fill: Color {
        area.map { theme.washColor($0, strength) } ?? theme.surfaceColor
    }
}

/// Glass shapes that sit close together. One container, so they all sample the same backdrop, with spacing 0 so their
/// outlines never flow into each other. Keep at least 8 pt between the shapes. It draws nothing itself.
struct ChromeGlassGroup<Content: View>: View {
    private let content: Content

    @Environment(\.drChromeLook) private var look

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), look == .glass {
            GlassEffectContainer(spacing: 0) { content }
                .glassEffectTransition(.identity)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension Theme {
    /// The area's colour for words, symbols and outlines.
    func inkColor(_ area: AppArea, _ strength: AreaColorStrength = .full) -> Color { Color(hex: areaInk(area, strength)) }
    /// The soft, opaque block behind a chosen tab or an area's card.
    func washColor(_ area: AppArea, _ strength: AreaColorStrength = .full) -> Color { Color(hex: areaTint(area, strength)) }
}

/// A labelled button on static glass (or the flat fallback), for the few controls that are allowed on glass.
/// 44 pt minimum, instant pressed tint, ring for keyboard focus.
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
            // The words fade when pressed or disabled, never the glass: a see-through material looks wrong.
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minWidth: AppMetrics.minTarget, minHeight: AppMetrics.minTarget)
            .chromeGlass(theme, enabled: glassOn, in: shape)
            .overlay {
                if isFocused {
                    shape.strokeBorder(theme.textColor, lineWidth: 3)
                }
            }
            .contentShape(shape)
            .focusEffectDisabled()
    }
}
