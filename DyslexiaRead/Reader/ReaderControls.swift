// What the parts of the reader share: the actions of its controls, their pressed look, the keys of a hardware keyboard and
// the dimmer. The bars and cards themselves are in ReaderParts.swift.
//
// Keys: Right / Space / Page Down = next page, Left / Page Up = previous page, Down / J = line down, Up / K = line up,
// T = listen or pause, C = Comfort filter on or off, Command-comma = settings.

import SwiftUI
import DRCore

/// What the controls can do. ReaderView builds one from the view model and the app model.
struct ReaderActions {
    var back: () -> Void
    var previousPage: () -> Void
    var nextPage: () -> Void
    var lineUp: () -> Void
    var lineDown: () -> Void
    var toggleListening: () -> Void
    var openSettings: () -> Void
    /// Switches the Comfort filter on or off (or asks for Lagom Plus).
    var toggleComfort: () -> Void
    /// Labs: One word at a time. Only offered when the experiment is allowed.
    var openOneWord: () -> Void = {}
}

// MARK: - Button style

/// A plain labelled control: 44 pt minimum, instant pressed tint, a ring for keyboard focus.
struct ReaderControlStyle: ButtonStyle {
    let theme: Theme
    /// Label colour. The theme's text colour when nil.
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        ReaderControlBody(configuration: configuration, theme: theme, tint: tint)
    }
}

private struct ReaderControlBody: View {
    let configuration: ButtonStyleConfiguration
    let theme: Theme
    let tint: Color?

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.controlRadius, style: .continuous)
        configuration.label
            .foregroundStyle(tint ?? theme.textColor)
            .frame(minWidth: Metrics.minTarget, minHeight: Metrics.minTarget)
            .overlay {
                if isFocused {
                    shape.strokeBorder(theme.textColor, lineWidth: 2)
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.55 : 1) : 0.4)
            .contentShape(Rectangle())
            .focusEffectDisabled()
    }
}

// MARK: - Extra keys

/// Keys that have no visible button: Space and Page Down turn the page, Page Up turns it back, J and K move
/// the ruler. The buttons of the bottom bar carry the arrow keys and T.
struct ReaderKeyAliases: View {
    let actions: ReaderActions
    let rulerOn: Bool
    /// True with `ReaderStrip`, whose line buttons have no keys of their own because they are not always on show.
    var lineArrows = false
    /// Labs, one word at a time. nil when it is not available.
    var onOneWord: (() -> Void)?

    var body: some View {
        ZStack {
            alias(.space) { actions.nextPage() }
            alias(.pageDown) { actions.nextPage() }
            alias(.pageUp) { actions.previousPage() }
            if rulerOn {
                alias("j") { actions.lineDown() }
                alias("k") { actions.lineUp() }
                if lineArrows {
                    alias(.downArrow) { actions.lineDown() }
                    alias(.upArrow) { actions.lineUp() }
                }
            }
            if let onOneWord {
                alias("o", onOneWord)
            }
        }
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    private func alias(_ key: KeyEquivalent, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Color.clear }
            .keyboardShortcut(key, modifiers: [])
            .frame(width: 0, height: 0)
            .opacity(0)
    }
}

// MARK: - On-screen dimmer

/// The on-screen dimmer (CONTRACT-R4 section 2): one static scrim of `opacity` (0...0.6) over everything the app draws,
/// so the screen can be dimmer than the hardware brightness allows while the backlight stays higher. It takes no
/// touches, is hidden from VoiceOver and never animates. Its colour is the darker of the theme's ink and page (the ink on
/// light pages, the charcoal page on dark ones), so it comes from the theme and is never pure black.
/// RootView draws it over every screen.
struct DimmerScrim: View {
    let theme: Theme
    let opacity: Double

    static func color(for theme: Theme) -> UInt32 {
        Contrast.luminance(theme.text) < Contrast.luminance(theme.bg) ? theme.text : theme.bg
    }

    var body: some View {
        if opacity > 0.001 {
            Rectangle()
                .fill(Color(hex: Self.color(for: theme)))
                .opacity(min(opacity, ReaderSettings.dimmerRange.upperBound))
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
