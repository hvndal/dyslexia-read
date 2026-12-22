import SwiftUI
import UIKit
import UniformTypeIdentifiers
import DRCore

/// The home screen: your texts, newest first, set as a plain typographic list. Add, open and delete all
/// happen in place. Hairlines separate rows. The add button is the one control here that may sit on glass.
@MainActor
struct LibraryView: View {
    let model: AppModel
    let library: LibraryModel

    @State private var addOpen = false
    @State private var pickingFile = false
    @State private var pendingDelete: UUID?
    /// "Edit" shows a Delete button under each book; otherwise the shelf is just covers.
    @State private var editing = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var theme: Theme { model.settings.effectiveTheme }
    private var isEmpty: Bool { library.documents.isEmpty }

    /// Plain text, Markdown, EPUB and PDF. System picker only; the app never reads anything else.
    private static let importTypes: [UTType] = {
        var types: [UTType] = [.plainText, .epub, .pdf]
        if let md = UTType(filenameExtension: "md") { types.append(md) }
        if let md2 = UTType("net.daringfireball.markdown") { types.append(md2) }
        return types
    }()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header

                // Links shared with the app come first: they are waiting for a tap, and they show even when
                // there are no documents yet.
                if !library.pendingLinks.isEmpty {
                    linksWaiting
                        .padding(.top, AppMetrics.sectionGap)
                }

                if isEmpty {
                    emptyState
                        .padding(.top, AppMetrics.sectionGap)
                } else {
                    addControl
                        .padding(.top, AppMetrics.sectionGap)
                }

                messages

                if library.isImporting {
                    Text("Reading the file.")
                        .font(ChromeFont.label(.body))
                        .foregroundStyle(theme.mutedColor)
                        .padding(.top, AppMetrics.grid * 2)
                }

                if !isEmpty {
                    HStack {
                        Spacer(minLength: 0)
                        Button {
                            editing.toggle()
                            pendingDelete = nil
                        } label: {
                            if editing {
                                Text("Done")
                            } else {
                                Text("Edit")
                            }
                        }
                        .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
                    }
                    .padding(.top, AppMetrics.sectionGap)
                    documentList
                        .padding(.top, AppMetrics.grid)
                }

                fontFinder
                    .padding(.top, AppMetrics.sectionGap)

                Text("Your texts stay on this device. There are no accounts and no tracking.")
                    .font(ChromeFont.label(.footnote))
                    .foregroundStyle(theme.mutedColor)
                    .lineSpacing(3)
                    .padding(.top, AppMetrics.sectionGap)
            }
            .padding(.vertical, AppMetrics.sectionGap)
            .screenMargins()
        }
        .scrollBounceBehavior(.basedOnSize)
        #if DEBUG
        .onAppear {
            if ShotMode.scene == "library" { addOpen = true }
        }
        #endif
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: Self.importTypes) { result in
            handlePicked(result)
        }
        .onChange(of: library.errorMessage) { _, message in
            if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        }
        .onChange(of: library.infoMessage) { _, message in
            if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        }
        // A fetch has started, or a fetch failed: say so, because the row changes without anything moving.
        .onChange(of: library.fetchingLinkIDs) { old, new in
            if !new.subtracting(old).isEmpty {
                UIAccessibility.post(notification: .announcement, argument: String(localized: "Fetching the text."))
            }
        }
        .onChange(of: library.linkFailures) { old, new in
            for (id, failure) in new where old[id] != failure {
                UIAccessibility.post(notification: .announcement, argument: failure.message)
            }
        }
    }

    // MARK: Header

    private var title: some View {
        Text("Library")
            .font(ChromeFont.serifTitle(.largeTitle))
            .foregroundStyle(theme.textColor)
            .accessibilityAddTraits(.isHeader)
    }

    private var settingsButton: some View {
        Button("Settings") { model.go(.settings) }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .quiet))
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                title
                Spacer(minLength: 8)
                settingsButton
            }
            VStack(alignment: .leading, spacing: 8) {
                title
                settingsButton
            }
        }
    }

    // MARK: Add

    /// The add button (static glass, or the solid fallback) and, when open, the three ways to add a text.
    private var addControl: some View {
        let hint: LocalizedStringKey = addOpen ? "Choices shown" : "Choices hidden"
        return VStack(alignment: .leading, spacing: AppMetrics.grid * 2) {
            Button {
                addOpen.toggle()
            } label: {
                Label("Add a text", systemImage: addOpen ? "minus" : "plus")
            }
            .buttonStyle(ChromeGlassButtonStyle(theme, enabled: model.settings.glassChrome))
            .accessibilityValue(hint)

            if addOpen {
                addChoices
            }
        }
    }

    /// Three plain rows. An inline list, not a popup.
    private var addChoices: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairlineRule(theme: theme)

            Button {
                addOpen = false
                library.clearMessages()
                model.go(.paste)
            } label: {
                Text("Paste text")
            }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .row))
            .accessibilityHint("Opens a page where you paste or type text")

            Button {
                addOpen = false
                library.clearMessages()
                pickingFile = true
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Import file (txt, md, epub, pdf)")
                    if !library.isPlus {
                        Text("EPUB and PDF come with Lagom Plus.")
                            .font(ChromeFont.label(.subheadline))
                            .foregroundStyle(theme.mutedColor)
                    }
                }
            }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .row))
            .accessibilityHint("Opens the Files picker for a text, Markdown, EPUB or PDF file")

            Button {
                addOpen = false
                library.addMissingSamples()
            } label: {
                Text("Samples")
            }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .row))
            .accessibilityHint("Adds short example texts you can read right away")
        }
    }

    // MARK: Links waiting

    /// Links shared with the app (Share > "Send to reader") that have not been fetched. Quiet: a small heading, one
    /// plain note, hairline rows. Nothing is fetched until a row's "Fetch text (online)" is tapped.
    private var linksWaiting: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Links waiting")
                .font(ChromeFont.label(.subheadline, bold: true))
                .foregroundStyle(theme.mutedColor)
                .accessibilityAddTraits(.isHeader)
            Text("Uses the internet only when you tap Fetch text (online).")
                .font(ChromeFont.label(.footnote))
                .foregroundStyle(theme.mutedColor)
                .lineSpacing(3)
                .padding(.top, 4)
            HairlineRule(theme: theme)
                .padding(.top, AppMetrics.grid * 2)
            ForEach(library.pendingLinks) { link in
                PendingLinkRow(
                    link: link,
                    theme: theme,
                    isFetching: library.fetchingLinkIDs.contains(link.id),
                    failure: library.linkFailures[link.id],
                    fetch: {
                        // Fetching from a link is Lagom Plus. Without it the link stays waiting, untouched.
                        guard library.isPlus else {
                            model.showPlus(.fetchLink) {
                                library.isPlus = true
                                Task { await library.fetchPendingLink(link.id) }
                            }
                            return
                        }
                        Task { await library.fetchPendingLink(link.id) }
                    },
                    remove: { library.removePendingLink(link.id) }
                )
            }
        }
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 0) {
            LineIllustration(name: "IllustrationEmptyLibrary", theme: theme)
                .padding(.bottom, AppMetrics.sectionGap)

            Text("Your library is empty")
                .font(ChromeFont.serifTitle(.title2))
                .foregroundStyle(theme.textColor)
                .accessibilityAddTraits(.isHeader)

            Text("Add a text to start reading.")
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.mutedColor)
                .lineSpacing(4)
                .padding(.top, AppMetrics.grid)

            addChoices
                .padding(.top, AppMetrics.sectionGap)
        }
    }

    // MARK: List

    /// Two or three books across on a phone, more on iPad; one when the text is very large.
    private var shelfColumns: [GridItem] {
        let minimum: CGFloat = dynamicTypeSize.isAccessibilitySize ? 260 : 140
        return [GridItem(.adaptive(minimum: minimum, maximum: 260), spacing: AppMetrics.grid * 2, alignment: .top)]
    }

    private var documentList: some View {
        LazyVGrid(columns: shelfColumns, alignment: .leading, spacing: AppMetrics.sectionGap) {
            ForEach(library.documents) { doc in
                BookCell(
                    doc: doc,
                    cover: library.cover(doc.id),
                    theme: theme,
                    isConfirmingDelete: pendingDelete == doc.id,
                    isEditing: editing,
                    waitingForPlus: library.isWaitingForPlus(doc.id),
                    open: {
                        // Only shared texts past the free ones wait for Plus. Everything else always opens.
                        if library.isWaitingForPlus(doc.id) {
                            model.showPlus(.shareSaves) { model.go(.reader(doc.id)) }
                        } else {
                            model.go(.reader(doc.id))
                        }
                    },
                    askDelete: { pendingDelete = doc.id },
                    confirmDelete: {
                        library.delete(doc.id)
                        pendingDelete = nil
                    },
                    cancelDelete: { pendingDelete = nil }
                )
            }
        }
    }

    // MARK: Find my fastest font

    private var fontFinder: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairlineRule(theme: theme)
            Button {
                model.go(.calibration)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Find my fastest font")
                        .font(ChromeFont.serifTitle(.title3))
                        .foregroundStyle(theme.textColor)
                    Text("A short test of which font you read fastest in.")
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.mutedColor)
                        .lineSpacing(3)
                }
            }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .row))
            .accessibilityLabel("Find my fastest font")

            Button {
                model.showPlus()
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Lagom Plus")
                        .font(ChromeFont.serifTitle(.title3))
                        .foregroundStyle(theme.textColor)
                    if library.isPlus {
                        Text("Unlocked. Thank you.")
                            .font(ChromeFont.label(.subheadline))
                            .foregroundStyle(theme.mutedColor)
                    } else {
                        Text("Books, links and more, for one payment. Reading stays free.")
                            .font(ChromeFont.label(.subheadline))
                            .foregroundStyle(theme.mutedColor)
                            .lineSpacing(3)
                    }
                }
            }
            .buttonStyle(ThemedButtonStyle(theme: theme, kind: .row))
            .accessibilityLabel("Lagom Plus")
        }
    }

    // MARK: Messages

    @ViewBuilder
    private var messages: some View {
        if let error = library.errorMessage {
            MessageBanner(text: error, isError: true, theme: theme) { library.clearMessages() }
                .padding(.top, AppMetrics.grid * 2)
        } else if let info = library.infoMessage {
            MessageBanner(text: info, isError: false, theme: theme) { library.clearMessages() }
                .padding(.top, AppMetrics.grid * 2)
        }
    }

    // MARK: File picker result

    private func handlePicked(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            library.importFile(at: url) { outcome in
                if case .failure(.needsPlus) = outcome {
                    // Once unlocked, offer the file picker again so the book comes straight in.
                    model.showPlus(.books) {
                        library.isPlus = true
                        pickingFile = true
                    }
                }
            }
        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled { return }
            library.errorMessage = String(localized: "Could not open that file. Try another one.")
        }
    }
}
