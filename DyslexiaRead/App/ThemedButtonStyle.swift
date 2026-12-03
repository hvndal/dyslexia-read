import SwiftUI
import DRCore

/// The one button look for the whole app, in the "Nordic reader" style.
/// - At least 44 x 44 pt.
/// - Atkinson Hyperlegible labels. Colours come from the theme only.
/// - Quiet by default: outlines and rules, not heavy fills. No shadow, no gradient.
/// - The pressed state is an instant tint. Nothing moves, fades or scales.
/// - A clear ring shows keyboard focus (iPad hardware keyboard, Full Keyboard Access).
///
/// `ThemedButtonStyle()` reads the theme from the environment (RootView sets it).
/// `ThemedButtonStyle(theme: theme, kind: .secondary)` pins one.
/// For the few controls that may sit on Liquid Glass, use `ChromeGlassButtonStyle` (Glass.swift).
struct ThemedButtonStyle: ButtonStyle {
    enum Kind: Equatable {
        /// Oak accent fill, bold label. The main action on a screen. Use once per screen.
        case primary
        /// Hairline outline, no fill.
        case secondary
        /// Plain underlined text in the accent colour. Low emphasis.
        case quiet
        /// Full width, left aligned, quiet panel (surface fill, 10 pt radius). For a choice with a title and a description.
        case card
        /// Full width, left aligned, no fill, with a hairline under it. For list rows and choices that carry
        /// a title and a description.
        case row
    }

    let theme: Theme?
    let kind: Kind

    init(theme: Theme? = nil, kind: Kind = .primary) {
        self.theme = theme
        self.kind = kind
    }

    init(_ theme: Theme, kind: Kind = .primary) {
        self.theme = theme
        self.kind = kind
    }

    func makeBody(configuration: Configuration) -> some View {
        ThemedButtonBody(configuration: configuration, themeOverride: theme, kind: kind)
    }
}

extension ButtonStyle where Self == ThemedButtonStyle {
    /// `.buttonStyle(.themed)`: primary look, theme from the environment.
    static var themed: ThemedButtonStyle { ThemedButtonStyle() }
    /// `.buttonStyle(.themedSecondary)`: outlined look, theme from the environment.
    static var themedSecondary: ThemedButtonStyle { ThemedButtonStyle(kind: .secondary) }
    /// `.buttonStyle(.themedRow)`: a hairline-separated list row, theme from the environment.
    static var themedRow: ThemedButtonStyle { ThemedButtonStyle(kind: .row) }
}

private struct ThemedButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let themeOverride: Theme?
    let kind: ThemedButtonStyle.Kind

    @Environment(\.drTheme) private var environmentTheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    private var theme: Theme { themeOverride ?? environmentTheme }

    private var fill: Color {
        switch kind {
        case .primary: return theme.accentColor
        case .card: return theme.surfaceColor
        case .secondary, .quiet, .row: return Color.clear
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary: return theme.accentTextColor
        case .quiet: return theme.accentColor
        case .secondary, .card, .row: return theme.textColor
        }
    }

    private var outline: Color {
        switch kind {
        case .secondary, .card: return theme.borderColor
        case .primary, .quiet, .row: return Color.clear
        }
    }

    private var fillsWidth: Bool { kind == .card || kind == .row }

    private var horizontalPadding: CGFloat {
        switch kind {
        case .quiet: return 8
        case .row: return 0
        case .primary, .secondary, .card: return 16
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AppMetrics.controlRadius, style: .continuous)
        configuration.label
            .font(ChromeFont.label(.body, bold: kind == .primary))
            .foregroundStyle(foreground)
            .underline(kind == .quiet)
            .multilineTextAlignment(fillsWidth ? .leading : .center)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, kind == .row ? 12 : 10)
            .frame(
                minWidth: AppMetrics.minTarget,
                maxWidth: fillsWidth ? CGFloat.infinity : nil,
                minHeight: AppMetrics.minTarget,
                alignment: fillsWidth ? .leading : .center
            )
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(outline, lineWidth: AppMetrics.outline))
            .overlay(alignment: .bottom) {
                if kind == .row {
                    Rectangle()
                        .fill(theme.borderColor)
                        .frame(height: AppMetrics.hairline)
                }
            }
            .overlay {
                if isFocused {
                    shape.strokeBorder(theme.textColor, lineWidth: 3)
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
            .contentShape(Rectangle())
            .focusEffectDisabled()
    }
}
