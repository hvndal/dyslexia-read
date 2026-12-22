import SwiftUI
import UIKit
import DRCore

/// One book on the shelf: its own cover, or its title set on paper when it has none, with the title and how far
/// it has been read underneath. Deleting is the same two step inline confirm as before.
@MainActor
struct BookCell: View {
    let doc: Document
    let cover: UIImage?
    let theme: Theme
    let isConfirmingDelete: Bool
    let isEditing: Bool
    var waitingForPlus: Bool = false
    let open: () -> Void
    let askDelete: () -> Void
    let confirmDelete: () -> Void
    let cancelDelete: () -> Void

    private var progress: Double {
        let p = doc.progress
        guard p.isFinite else { return 0 }
        return min(max(p, 0), 1)
    }

    private var percentRead: Int { Int((progress * 100).rounded()) }

    private var spokenSummary: LocalizedStringKey {
        percentRead == 0
            ? "\(doc.wordCount) words, not started"
            : "\(doc.wordCount) words, \(percentRead)% read"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isConfirmingDelete {
                confirmContent
            } else {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 8) {
                        front
                        Text(doc.title)
                            .font(ChromeFont.label(.subheadline, bold: true))
                            .foregroundStyle(theme.textColor)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                        Group {
                            if percentRead == 0 {
                                Text("Not started")
                            } else {
                                Text("\(percentRead)% read")
                            }
                        }
                        .font(ChromeFont.label(.footnote))
                        .foregroundStyle(theme.mutedColor)
                        if waitingForPlus {
                            Text("Saved from Share. Opens with Lagom Plus.")
                                .font(ChromeFont.label(.footnote))
                                .foregroundStyle(theme.mutedColor)
                        }
                        LibraryProgressTick(fraction: progress, theme: theme)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowOpenButtonStyle(theme: theme))
                .accessibilityLabel("Open \(doc.title)")
                .accessibilityValue(spokenSummary)
                // VoiceOver can delete without going through "Edit".
                .accessibilityAction(named: Text("Delete"), askDelete)

                if isEditing {
                    Button("Delete", action: askDelete)
                        .buttonStyle(LibraryRowActionStyle(theme: theme))
                        .accessibilityHint("Asks you to confirm first")
                        .accessibilityLabel("Delete \(doc.title)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Always the same 2 by 3 shape, so the shelf lines up.
    private var front: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(theme.borderColor.opacity(0.18))
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .overlay {
                if let cover {
                    Image(uiImage: cover)
                        .resizable()
                        .scaledToFill()
                } else {
                    Text(doc.title)
                        .font(ChromeFont.serifTitle(.title3))
                        .foregroundStyle(theme.textColor)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.7)
                        .padding(10)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
            .accessibilityHidden(true)
    }

    private var confirmContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Delete \u{201C}\(doc.title)\u{201D}?")
                .font(ChromeFont.serifTitle(.title3))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)
            Text("This cannot be undone.")
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
            // The safe choice is the prominent one.
            Button("Cancel", action: cancelDelete)
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .primary))
                .accessibilityHint("Keeps \(doc.title)")
            Button("Delete", action: confirmDelete)
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .secondary))
                .accessibilityHint("Deletes \(doc.title) for good")
        }
    }
}

/// One link that was shared with the app and not fetched yet, set quietly like a document row: the site's name
/// in serif, the start of its address in muted type, then two plain actions. Nothing is fetched until
/// "Fetch text (online)" is tapped. While it loads the row says so in words (no spinner) and its buttons rest.
/// A failure shows under the name with its reason. A reason that cannot change (Facebook, a page that is gone)
/// takes "Fetch text (online)" away and leaves only "Remove".
@MainActor
struct PendingLinkRow: View {
    let link: PendingLink
    let theme: Theme
    let isFetching: Bool
    let failure: LinkFetchFailure?
    let fetch: () -> Void
    let remove: () -> Void

    private var canFetch: Bool { !(failure?.isPermanent ?? false) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: link.host)
                        .font(ChromeFont.serifTitle(.title3))
                        .foregroundStyle(theme.textColor)
                    if !link.displayPath.isEmpty {
                        Text(verbatim: link.displayPath)
                            .font(ChromeFont.label(.subheadline))
                            .foregroundStyle(theme.mutedColor)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .accessibilityElement(children: .combine)

                if let failure {
                    problem(failure)
                }
                if isFetching {
                    Text("Fetching the text.")
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.mutedColor)
                }
                actions
                    .disabled(isFetching)
            }
            .padding(.vertical, AppMetrics.grid * 2)
            HairlineRule(theme: theme)
        }
    }

    private func problem(_ failure: LinkFetchFailure) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Problem")
                .font(ChromeFont.label(.footnote, bold: true))
                .foregroundStyle(theme.mutedColor)
            Text(failure.message)
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.textColor)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var fetchButton: some View {
        Button("Fetch text (online)", action: fetch)
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .secondary))
            .accessibilityLabel("Fetch text (online) from \(link.host)")
            .accessibilityHint("Uses the internet to get the text of this link")
    }

    private var removeButton: some View {
        Button("Remove", action: remove)
            .buttonStyle(LibraryRowActionStyle(theme: theme))
            .accessibilityLabel("Remove link to \(link.host)")
            .accessibilityHint("Takes this link off the list")
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                if canFetch { fetchButton }
                removeButton
            }
            VStack(alignment: .leading, spacing: 8) {
                if canFetch { fetchButton }
                removeButton
            }
        }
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
