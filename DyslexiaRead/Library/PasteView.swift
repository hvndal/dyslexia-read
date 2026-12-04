import SwiftUI
import DRCore

/// Paste or type text, give it a title (optional), save it to the library.
/// A hairline under the title field, one quiet panel around the text area.
@MainActor
struct PasteView: View {
    let model: AppModel
    let library: LibraryModel

    @State private var title = ""
    @State private var text = ""
    @State private var problem: String?

    private var theme: Theme { model.settings.effectiveTheme }

    var body: some View {
        VStack(alignment: .leading, spacing: AppMetrics.grid * 2) {
            topBar

            Text("Paste text")
                .font(ChromeFont.serifTitle(.title))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 0) {
                TextField(
                    "",
                    text: $title,
                    prompt: Text("Title (optional)").foregroundColor(theme.mutedColor)
                )
                .font(ChromeFont.serifTitle(.title3))
                .foregroundStyle(theme.textColor)
                .tint(theme.accentColor)
                .frame(minHeight: AppMetrics.minTarget)
                .accessibilityLabel("Title")
                .accessibilityHint("Optional. Leave empty to use the first line")
                HairlineRule(theme: theme, thickness: AppMetrics.outline)
            }

            TextEditor(text: $text)
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .tint(theme.accentColor)
                .scrollContentBackground(.hidden)
                .padding(AppMetrics.grid)
                .frame(minHeight: 120, maxHeight: .infinity)
                .background(theme.surfaceColor, in: RoundedRectangle(cornerRadius: AppMetrics.panelRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.panelRadius, style: .continuous)
                        .strokeBorder(theme.borderColor, lineWidth: AppMetrics.hairline)
                )
                .accessibilityLabel("Text to read")
                .accessibilityHint("Paste or type here")

            if let problem {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Problem")
                        .font(ChromeFont.label(.footnote, bold: true))
                        .foregroundStyle(theme.mutedColor)
                    Text(problem)
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.textColor)
                }
            }
        }
        .padding(.vertical, AppMetrics.grid * 2)
        .screenMargins()
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private var topBar: some View {
        HStack(spacing: 16) {
            Button("Cancel") { cancel() }
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
                .accessibilityHint("Goes back without saving")
            Spacer(minLength: 0)
            Button("Save") { save() }
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .primary))
                .accessibilityHint("Adds this text to your library")
        }
    }

    private func cancel() {
        library.clearMessages()
        model.go(.library)
    }

    private func save() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            problem = String(localized: "Paste or type some text first.")
            return
        }
        guard trimmed.utf8.count <= LibraryImport.maxBytes else {
            problem = ImportFailure.tooLarge.message
            return
        }
        library.clearMessages()
        if library.addDocument(title: title, text: trimmed, isMarkdown: false) != nil {
            model.go(.library)
        } else {
            problem = library.errorMessage ?? String(localized: "Could not save that text.")
        }
    }
}
