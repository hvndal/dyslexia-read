import SwiftUI
import UIKit
import DRCore

/// Write or paste a text by hand. What is typed stays until it is saved, also after leaving the screen.
struct PasteView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    @State private var problem: String?
    @ScaledMetric(relativeTo: .body) private var editorHeight: CGFloat = 240

    var body: some View {
        @Bindable var draft = model
        ScreenScroll {
            ScreenTitle(Text("Paste text"))
            field {
                TextField("", text: $draft.pasteTitle, prompt: Text("Title (optional)").foregroundColor(theme.mutedColor))
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
                    .frame(minHeight: 48)
                    .accessibilityLabel(Text("Title"))
                    .accessibilityHint(Text("Optional. Leave empty to use the first line"))
            }
            field {
                TextEditor(text: $draft.pasteText)
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: editorHeight)
                    .accessibilityLabel(Text("Text to read"))
                    .accessibilityHint(Text("Paste or type here"))
            }
            if let problem { ProblemWords(message: problem) }
            WrapRow(spacing: 10, lineSpacing: 10) {
                AreaButton(Text("Save"), fillsWidth: false) { save() }
                    .accessibilityHint(Text("Adds this text to your library"))
                AreaButton(Text("Listen now"), symbol: "headphones", area: .listen, fillsWidth: false) { listenNow() }
                    .accessibilityHint(Text("Saves this text and reads it aloud"))
                AreaButton(Text("Cancel"), kind: .line, fillsWidth: false) { cancel() }
                    .accessibilityHint(Text("Goes back without saving"))
            }
        }
        .environment(\.drArea, .library)
        .tint(theme.accentColor)
    }

    private func field<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.surfaceColor))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
    }

    /// The typed words are kept for next time.
    private func cancel() {
        library.clearMessages()
        model.back()
    }

    private func save() {
        guard saveText() != nil else { return }
        model.go(.library)
    }

    /// "Listen now": save the text, then open it in the reader already reading aloud.
    private func listenNow() {
        guard let document = saveText() else { return }
        model.open(document.id, listening: true)
    }

    /// Adds the text to the library. When there is nothing usable it says why and returns nil.
    private func saveText() -> Document? {
        let trimmed = model.pasteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return fail(String(localized: "Paste or type some text first."))
        }
        guard trimmed.utf8.count <= LibraryImport.maxBytes else {
            return fail(ImportFailure.tooLarge.message)
        }
        library.clearMessages()
        guard let document = library.addDocument(title: model.pasteTitle, text: trimmed, isMarkdown: false) else {
            return fail(library.errorMessage ?? String(localized: "Could not save that text."))
        }
        problem = nil
        model.pasteTitle = ""
        model.pasteText = ""
        return document
    }

    private func fail(_ message: String) -> Document? {
        problem = message
        UIAccessibility.post(notification: .announcement, argument: message)
        return nil
    }
}
