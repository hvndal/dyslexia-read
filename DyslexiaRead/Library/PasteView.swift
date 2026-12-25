import SwiftUI
import DRCore

/// Write or paste a text by hand. What is typed stays until it is saved, also after leaving the screen.
struct PasteView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var problem: String?
    @ScaledMetric(relativeTo: .body) private var editorHeight: CGFloat = 240

    var body: some View {
        @Bindable var draft = model
        ScreenScroll {
            if tight { bar }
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
        }
        // It stays in sight, so the keyboard never covers it and a long text never pushes it away.
        .safeAreaInset(edge: .top, spacing: 0) {
            if !tight {
                bar
                    .frame(maxWidth: AppMetrics.readingColumn)
                    .padding(.horizontal, sizeClass == .regular ? AppMetrics.marginPad : AppMetrics.marginPhone)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(theme.bgColor)
            }
        }
        // The reason may no longer be true once something is typed.
        .onChange(of: model.pasteText) { _, _ in problem = nil }
        .environment(\.drArea, .library)
        .tint(theme.accentColor)
    }

    /// With very large words or a phone on its side, a bar that stays would leave no room for the text.
    private var tight: Bool { typeSize.isAccessibilitySize || heightClass == .compact }

    private var bar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    cancelButton
                    Spacer(minLength: 0)
                    listenButton
                    saveButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        cancelButton
                        Spacer(minLength: 0)
                        saveButton
                    }
                    listenButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    cancelButton
                    saveButton
                    listenButton
                }
            }
            if let problem { ProblemWords(message: problem) }
        }
    }

    private var cancelButton: some View {
        AreaButton(Text("Cancel"), kind: .plain, fillsWidth: false, compact: true) { cancel() }
            .keyboardShortcut(.escape, modifiers: [])
            .accessibilityHint(Text("Goes back without saving"))
    }

    private var listenButton: some View {
        AreaButton(Text("Listen now"), symbol: "headphones", area: .listen, fillsWidth: false, compact: true) { listenNow() }
            .accessibilityHint(Text("Saves this text and reads it aloud"))
    }

    private var saveButton: some View {
        AreaButton(Text("Save"), fillsWidth: false, compact: true) { save() }
            .accessibilityHint(Text("Adds this text to your library"))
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
        LibraryVoice.say(message)
        return nil
    }
}
