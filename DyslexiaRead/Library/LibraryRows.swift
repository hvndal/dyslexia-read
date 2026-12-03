import SwiftUI
import UIKit
import DRCore

/// One document in the library, set like a line in a table of contents: serif title, one muted line of
/// facts, a 2 pt progress tick, and a hairline underneath. Deleting is a two step inline confirm: no alert,
/// no popup.
@MainActor
struct DocumentRow: View {
    let doc: Document
    let theme: Theme
    let isConfirmingDelete: Bool
    let open: () -> Void
    let askDelete: () -> Void
    let confirmDelete: () -> Void
    let cancelDelete: () -> Void

    private var progress: Double {
        let p = doc.progress
        guard p.isFinite else { return 0 }
        return min(max(p, 0), 1)
    }

    private var percentRead: Int {
        Int((progress * 100).rounded())
    }

    /// For VoiceOver. One catalog entry per case, so every language can word it naturally.
    private var spokenSummary: LocalizedStringKey {
        percentRead == 0
            ? "\(doc.wordCount) words, not started"
            : "\(doc.wordCount) words, \(percentRead)% read"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if isConfirmingDelete {
                    confirmContent
                } else {
                    normalContent
                }
            }
            .padding(.vertical, AppMetrics.grid * 2)
            HairlineRule(theme: theme)
        }
    }

    // MARK: Normal

    private var openButton: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 8) {
                Text(doc.title)
                    .font(ChromeFont.serifTitle(.title3))
                    .foregroundStyle(theme.textColor)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    Text("\(doc.wordCount) words")
                    Text(verbatim: "\u{00B7}")
                        .accessibilityHidden(true)
                    if percentRead == 0 {
                        Text("Not started")
                    } else {
                        Text("\(percentRead)% read")
                    }
                }
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                LibraryProgressTick(fraction: progress, theme: theme)
            }
            .frame(maxWidth: .infinity, minHeight: AppMetrics.minTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowOpenButtonStyle(theme: theme))
        .accessibilityLabel("Open \(doc.title)")
        .accessibilityValue(spokenSummary)
    }

    private var deleteButton: some View {
        Button("Delete", action: askDelete)
            .buttonStyle(LibraryRowActionStyle(theme: theme))
            .accessibilityHint("Asks you to confirm first")
            .accessibilityLabel("Delete \(doc.title)")
    }

    private var normalContent: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 8) {
                openButton
                deleteButton
            }
            VStack(alignment: .leading, spacing: 4) {
                openButton
                deleteButton
            }
        }
    }

    // MARK: Confirm

    private var confirmContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Delete \u{201C}\(doc.title)\u{201D}?")
                .font(ChromeFont.serifTitle(.title3))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
            Text("This cannot be undone.")
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { cancelButton; confirmButton }
                VStack(alignment: .leading, spacing: 12) { cancelButton; confirmButton }
            }
        }
    }

    // The safe choice is the prominent one.
    private var cancelButton: some View {
        Button("Cancel", action: cancelDelete)
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .primary))
            .accessibilityHint("Keeps \(doc.title)")
    }

    private var confirmButton: some View {
        Button("Delete", action: confirmDelete)
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .secondary))
            .accessibilityHint("Deletes \(doc.title) for good")
    }
}

/// A thin reading-progress line: a faint track with the part read drawn in the accent colour.
/// Static. It only changes when the position changes, and it never animates. The same fact is also in
/// words next to it, so the line is decoration for VoiceOver.
private struct LibraryProgressTick: View {
    let fraction: Double
    let theme: Theme

    var body: some View {
        Rectangle()
            .fill(theme.borderColor.opacity(0.5))
            .frame(height: AppMetrics.progressTick)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(theme.accentColor)
                        .frame(width: proxy.size.width * CGFloat(min(max(fraction, 0), 1)))
                }
            }
            .accessibilityHidden(true)
    }
}

/// The tappable title area of a row. Pressed state is an instant tint. A ring shows keyboard focus.
private struct RowOpenButtonStyle: ButtonStyle {
    let theme: Theme

    func makeBody(configuration: Configuration) -> some View {
        RowOpenBody(configuration: configuration, theme: theme)
    }
}

private struct RowOpenBody: View {
    let configuration: ButtonStyleConfiguration
    let theme: Theme
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(theme.textColor, lineWidth: 3)
                }
            }
            .focusEffectDisabled()
    }
}

/// A small text action at the end of a row ("Delete"). Muted, 44 pt target, instant pressed tint.
private struct LibraryRowActionStyle: ButtonStyle {
    let theme: Theme

    func makeBody(configuration: Configuration) -> some View {
        LibraryRowActionBody(configuration: configuration, theme: theme)
    }
}

private struct LibraryRowActionBody: View {
    let configuration: ButtonStyleConfiguration
    let theme: Theme
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(ChromeFont.label(.subheadline))
            .foregroundStyle(theme.mutedColor)
            .padding(.horizontal, 8)
            .frame(minWidth: AppMetrics.minTarget, minHeight: AppMetrics.minTarget)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(theme.textColor, lineWidth: 3)
                }
            }
            .contentShape(Rectangle())
            .focusEffectDisabled()
    }
}

/// A short note or problem, shown inline above the list. Not an alert. `text` is already localised.
@MainActor
struct MessageBanner: View {
    let text: String
    let isError: Bool
    let theme: Theme
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isError {
                Text("Problem")
                    .font(ChromeFont.label(.footnote, bold: true))
                    .foregroundStyle(theme.mutedColor)
            }
            Text(text)
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Button("Dismiss", action: dismiss)
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
                .accessibilityLabel("Dismiss message")
        }
        .themedPanel(theme)
    }
}
