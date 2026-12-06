import SwiftUI
import UIKit
import DRCore

/// Paste or type text, give it a title (optional), then save it or listen to it straight away.
/// A hairline under the title field, one quiet panel around the text area.
///
/// Under the text sits a second way in: fetch the text of a web link or a public X post. That is the only place
/// besides a waiting link in the library where the app uses the internet, and it does so only when its button is
/// tapped (docs/CONTRACT-R3.md section 6). Errors show inline. There are no alerts and no spinners.
@MainActor
struct PasteView: View {
    let model: AppModel
    let library: LibraryModel

    @State private var title = ""
    @State private var text = ""
    @State private var problem: String?

    @State private var link = ""
    @State private var linkProblem: String?
    @State private var isFetching = false
    @State private var fetchTask: Task<Void, Never>?

    /// The text area keeps a comfortable height at every text size. The screen scrolls when it needs to.
    @ScaledMetric(relativeTo: .body) private var editorHeight: CGFloat = 240

    private var theme: Theme { model.settings.effectiveTheme }

    var body: some View {
        ScrollView {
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
                    .frame(minHeight: editorHeight)
                    .background(theme.surfaceColor, in: RoundedRectangle(cornerRadius: AppMetrics.panelRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppMetrics.panelRadius, style: .continuous)
                            .strokeBorder(theme.borderColor, lineWidth: AppMetrics.hairline)
                    )
                    .accessibilityLabel("Text to read")
                    .accessibilityHint("Paste or type here")

                if let problem {
                    problemBlock(problem)
                }

                fetchSection
                    .padding(.top, AppMetrics.grid * 2)
            }
            .padding(.vertical, AppMetrics.grid * 2)
            .screenMargins()
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.immediately)
        // Leaving the screen with a fetch under way stops it, and nothing is saved.
        .onDisappear { fetchTask?.cancel() }
    }

    // MARK: Top bar

    /// Cancel on the left. "Save" is the one prominent action; "Listen now" sits beside it.
    private var topBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                cancelButton
                Spacer(minLength: 0)
                listenButton
                saveButton
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 16) {
                    cancelButton
                    Spacer(minLength: 0)
                    saveButton
                }
                listenButton
            }
        }
    }

    private var cancelButton: some View {
        Button("Cancel") { cancel() }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
            .accessibilityHint("Goes back without saving")
    }

    private var listenButton: some View {
        Button("Listen now") { listenNow() }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .secondary))
            .accessibilityHint("Saves this text and reads it aloud")
    }

    private var saveButton: some View {
        Button("Save") { save() }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .primary))
            .accessibilityHint("Adds this text to your library")
    }

    // MARK: Fetch from a link

    /// A field for the address, one button, and the plain note that it is the only time the internet is used.
    private var fetchSection: some View {
        VStack(alignment: .leading, spacing: AppMetrics.grid * 2) {
            HairlineRule(theme: theme)

            VStack(alignment: .leading, spacing: 0) {
                TextField(
                    "",
                    text: $link,
                    prompt: Text("Web link").foregroundColor(theme.mutedColor)
                )
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .tint(theme.accentColor)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .frame(minHeight: AppMetrics.minTarget)
                .accessibilityLabel("Web link")
                .accessibilityHint("Paste the address of a web page or a public post")
                HairlineRule(theme: theme, thickness: AppMetrics.outline)
            }

            Button("Fetch from link (online)") { startFetch() }
                .buttonStyle(ThemedButtonStyle(theme: theme, kind: .secondary))
                .disabled(isFetching)
                .accessibilityHint("Uses the internet to get the text of this link and adds it to your library")

            Text("Uses the internet only when you tap this.")
                .font(ChromeFont.label(.footnote))
                .foregroundStyle(theme.mutedColor)
                .lineSpacing(3)

            if !library.isPlus {
                Text("Fetching from a link is part of Lagom Plus.")
                    .font(ChromeFont.label(.footnote))
                    .foregroundStyle(theme.mutedColor)
                    .lineSpacing(3)
            }

            if isFetching {
                Text("Fetching the text.")
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
            }
            if let linkProblem {
                problemBlock(linkProblem)
            }
        }
    }

    private func problemBlock(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Problem")
                .font(ChromeFont.label(.footnote, bold: true))
                .foregroundStyle(theme.mutedColor)
            Text(message)
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.textColor)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// The tap on "Fetch from link (online)". The only line on this screen that reaches the network, and only
    /// because the person asked. On success the text becomes a normal document and the library shows it.
    private func startFetch() {
        guard !isFetching else { return }
        // Fetching from a link is Lagom Plus. Without it nothing is fetched and the Plus screen says why.
        guard library.isPlus else {
            model.showPlus(.fetchLink) {
                library.isPlus = true
                startFetch()
            }
            return
        }
        library.clearMessages()
        linkProblem = nil
        isFetching = true
        let raw = link
        fetchTask = Task {
            let result = await library.fetchLink(raw)
            // The screen was closed while it loaded: nothing was saved, and there is nothing to update.
            if Task.isCancelled { return }
            isFetching = false
            switch result {
            case .success:
                model.go(.library)
            case .failure(let failure):
                linkProblem = failure.message
                UIAccessibility.post(notification: .announcement, argument: failure.message)
            }
        }
    }

    // MARK: Actions

    private func cancel() {
        fetchTask?.cancel()
        library.clearMessages()
        model.go(.library)
    }

    private func save() {
        guard saveText() != nil else { return }
        model.go(.library)
    }

    /// "Listen now": save the text, then open it in the reader already reading aloud.
    private func listenNow() {
        guard let doc = saveText() else { return }
        model.open(doc.id, listening: true)
    }

    /// Adds the text to the library. When there is nothing usable it sets `problem` and returns nil.
    private func saveText() -> Document? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            problem = String(localized: "Paste or type some text first.")
            return nil
        }
        guard trimmed.utf8.count <= LibraryImport.maxBytes else {
            problem = ImportFailure.tooLarge.message
            return nil
        }
        library.clearMessages()
        if let doc = library.addDocument(title: title, text: trimmed, isMarkdown: false) {
            problem = nil
            return doc
        }
        problem = library.errorMessage ?? String(localized: "Could not save that text.")
        return nil
    }
}
