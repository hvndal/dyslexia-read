import SwiftUI
import UIKit
import Observation
import DRCore

// The parts of the library: the text read last, the rows of texts, links that wait, covers of free books, and messages.

// MARK: - Chapters, worked out once

/// The chapters of a text need the whole text read through, so it is done once for each text, away from the screen, and
/// remembered. A text whose word count changes (something was put back) is read again.
@MainActor
@Observable
final class ChapterShelf {
    static let shared = ChapterShelf()

    private struct Key: Hashable {
        let id: UUID
        let words: Int
    }

    private var found: [Key: [Chapter]] = [:]
    @ObservationIgnored private var asked: Set<Key> = []

    /// nil until `load` is done for this text.
    func chapters(of document: Document) -> [Chapter]? {
        found[Key(id: document.id, words: document.wordCount)]
    }

    func load(_ document: Document) async {
        let key = Key(id: document.id, words: document.wordCount)
        guard !asked.contains(key) else { return }
        asked.insert(key)
        let text = document.text
        let markdown = document.isMarkdown
        let chapters = await Task.detached(priority: .utility) {
            Chapters.list(TextModel.blocks(from: text, markdown: markdown))
        }.value
        found[key] = chapters
    }
}

extension LibraryModel {
    /// A free book keeps its cover in the app.
    func coverImage(for document: Document) -> UIImage? {
        cover(document.id) ?? document.catalogID.flatMap { bookCover($0) }
    }
}

// MARK: - The text read last

/// Cover, title, how far, and "Listen". A tap on the card carries on reading.
struct CurrentTextCard: View {
    let document: Document
    let open: (_ listening: Bool) -> Void

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    var body: some View {
        AreaCard(area: .library) {
            Button { open(false) } label: {
                RowStack {
                    BookCover(image: library.coverImage(for: document), cloth: AppArea.cloth(for: document.id), width: 80, radius: 8)
                    words
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressTintStyle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            AreaButton(Text("Listen"), symbol: "headphones", area: .listen, fillsWidth: false, compact: true) { open(true) }
        }
        .task(id: document.wordCount) { await ChapterShelf.shared.load(document) }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            Painted(area: .library) { paint in
                Text("Continue reading")
                    .font(ChromeFont.label(.subheadline, bold: true))
                    .foregroundStyle(paint.ink)
            }
            Text(verbatim: document.title)
                .font(ChromeFont.serifTitle(.title3))
                .foregroundStyle(theme.textColor)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            Text(verbatim: detail)
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            ProgressBar(fraction: document.progress)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var detail: String {
        guard let chapters = ChapterShelf.shared.chapters(of: document) else {
            return LibraryWords.readLine(position: document.position, finished: false, progress: document.progress)
        }
        if let chapter = Chapters.current(chapters, at: document.position) {
            let left = chapter.words.upperBound - document.position
            return LibraryWords.chapterLine(title: chapter.title, minutes: model.pace.minutes(for: left))
        }
        return LibraryWords.timeLeft(minutes: model.pace.minutes(for: document.wordCount - document.position))
    }
}

// MARK: - Your texts

/// Small cover, title, how far. A tap opens it.
struct TextRow: View {
    let document: Document
    let isWaiting: Bool
    let open: () -> Void
    let remove: () -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            Button(action: open) {
                HStack(spacing: 14) {
                    BookCover(image: library.coverImage(for: document), cloth: AppArea.cloth(for: document.id), width: 52, radius: 6)
                    words
                    if isWaiting { PlusTag(area: .library) }
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressTintStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text("Open \(document.title)"))
            .accessibilityValue(spokenValue)
            .accessibilityHint(isWaiting ? Text("Saved from Share. Opens with Lagom Plus.") : Text(verbatim: ""))
            .accessibilityAction(named: Text("Remove"), remove)
            HairlineRule(theme: theme)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: document.title)
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(verbatim: status)
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                .fixedSize(horizontal: false, vertical: true)
            if LibraryWords.isUnderWay(position: document.position, finished: document.finished == true) {
                ProgressBar(fraction: document.progress)
                    .frame(maxWidth: 160)
            }
            if isWaiting {
                Text("Saved from Share. Opens with Lagom Plus.")
                    .font(ChromeFont.label(.footnote))
                    .foregroundStyle(theme.mutedColor)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var status: String {
        LibraryWords.readLine(position: document.position, finished: document.finished == true, progress: document.progress)
    }

    private var spokenValue: Text {
        if document.finished == true { return Text("\(document.wordCount) words, finished") }
        if document.position <= 0 { return Text("\(document.wordCount) words, not started") }
        return Text("\(document.wordCount) words, \(LibraryWords.percent(document.progress))% read")
    }
}

/// The same text while "Edit" is on: rename it, start it over, see what was left out, or remove it.
struct EditTextRow: View {
    let document: Document

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    private enum Step { case buttons, renaming, removing }
    @State private var step: Step
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    init(document: Document, startsRemoving: Bool = false) {
        self.document = document
        _step = State(initialValue: startsRemoving ? .removing : .buttons)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                BookCover(image: library.coverImage(for: document), cloth: AppArea.cloth(for: document.id), width: 52, radius: 6)
                Text(verbatim: document.title)
                    .font(ChromeFont.label(.body, bold: true))
                    .foregroundStyle(theme.textColor)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            switch step {
            case .buttons: buttons
            case .renaming: renaming
            case .removing: removing
            }
            HairlineRule(theme: theme)
        }
        .padding(.top, 10)
    }

    private var buttons: some View {
        WrapRow(spacing: 8, lineSpacing: 8) {
            AreaButton(Text("Rename"), symbol: "pencil", kind: .tint, fillsWidth: false, compact: true) {
                name = document.title
                step = .renaming
                nameFocused = true
            }
            if document.position > 0 || document.finished == true {
                AreaButton(Text("Mark as not started"), symbol: "arrow.uturn.backward", kind: .tint, fillsWidth: false, compact: true) {
                    library.startOver(document.id)
                }
            }
            if library.hasReport(document.id) {
                AreaButton(Text("What was left out"), symbol: "list.bullet", kind: .tint, fillsWidth: false, compact: true) {
                    model.go(.importReport(document.id))
                }
            }
            AreaButton(Text("Remove"), symbol: "trash", kind: .line, fillsWidth: false, compact: true) { step = .removing }
                .accessibilityHint(Text("Asks you to confirm first"))
        }
    }

    private var renaming: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $name)
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.surfaceColor))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
                .focused($nameFocused)
                .submitLabel(.done)
                .onSubmit { saveName() }
                .accessibilityLabel(Text("Title"))
            WrapRow(spacing: 8, lineSpacing: 8) {
                AreaButton(Text("Save"), fillsWidth: false, compact: true) { saveName() }
                AreaButton(Text("Cancel"), kind: .line, fillsWidth: false, compact: true) { step = .buttons }
            }
        }
    }

    private var removing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Remove \u{201C}\(document.title)\u{201D}?")
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
            Text("This cannot be undone.")
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
            WrapRow(spacing: 8, lineSpacing: 8) {
                AreaButton(Text("Remove for good"), symbol: "trash", fillsWidth: false, compact: true) { library.delete(document.id) }
                    .accessibilityHint(Text("Deletes \(document.title) for good"))
                AreaButton(Text("Keep"), kind: .line, fillsWidth: false, compact: true) { step = .buttons }
                    .accessibilityHint(Text("Keeps \(document.title)"))
            }
        }
    }

    private func saveName() {
        library.rename(document.id, to: name)
        step = .buttons
    }
}

// MARK: - Links waiting

/// A link saved by the Share menu. Nothing is fetched until "Fetch text (online)" is tapped.
struct PendingLinkRow: View {
    let link: PendingLink

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    var body: some View {
        let failure = library.linkFailures[link.id]
        let fetching = library.fetchingLinkIDs.contains(link.id)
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
                ProblemWords(message: failure.message)
            }
            if fetching {
                Text("Fetching the text.")
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
            }
            WrapRow(spacing: 8, lineSpacing: 8) {
                if !(failure?.isPermanent ?? false) {
                    AreaButton(Text("Fetch text (online)"), symbol: "arrow.down", kind: .tint, fillsWidth: false, compact: true) { fetch() }
                        .accessibilityLabel(Text("Fetch text (online) from \(link.host)"))
                        .accessibilityHint(Text("Uses the internet to get the text of this link"))
                    if !library.isPlus { PlusTag(area: .library) }
                }
                AreaButton(Text("Remove"), kind: .plain, fillsWidth: false, compact: true) { library.removePendingLink(link.id) }
                    .accessibilityLabel(Text("Remove link to \(link.host)"))
                    .accessibilityHint(Text("Takes this link off the list"))
            }
            .disabled(fetching)
            HairlineRule(theme: theme)
        }
        .padding(.top, 8)
    }

    private func fetch() {
        guard library.isPlus else {
            model.showPlus(.fetchLink) {
                library.isPlus = true
                Task { await library.fetchPendingLink(link.id) }
            }
            return
        }
        Task { await library.fetchPendingLink(link.id) }
    }
}

// MARK: - Covers of free books

/// A grid of equal columns that knows how wide one column is, because a cover is drawn at a set width.
struct CoverGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    let columns: Int
    @ViewBuilder let cell: (Item, CGFloat) -> Cell

    @State private var width: CGFloat = 0
    private let spacing: CGFloat = 14

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: columns),
                  alignment: .leading, spacing: 18) {
            ForEach(items) { item in
                cell(item, coverWidth)
            }
        }
        .background(GeometryReader { space in
            Color.clear
                .onAppear { width = space.size.width }
                .onChange(of: space.size.width) { _, new in width = new }
        })
    }

    private var coverWidth: CGFloat {
        guard width > 0 else { return 100 }
        let each = (width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        // One column at the largest text sizes: a cover as wide as the screen would hide its own title below it.
        return min(220, max(60, each.rounded(.down)))
    }
}

/// A cover with the short title, what it is and how long, and how far it was read. A tap opens the book's page.
struct BookCell: View {
    let book: PictureBook
    let width: CGFloat

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    var body: some View {
        Button { model.go(.book(book.id)) } label: {
            VStack(alignment: .leading, spacing: 4) {
                BookCover(image: library.bookCover(book.id), title: book.shortTitle ?? book.title,
                          cloth: .library, width: width)
                Text(verbatim: book.shortTitle ?? book.title)
                    .font(ChromeFont.serifTitle(.subheadline))
                    .foregroundStyle(theme.textColor)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: LibraryWords.kindAndMinutes(book.kind, minutes: model.pace.minutes(for: book.words)))
                    .font(ChromeFont.label(.footnote))
                    .foregroundStyle(theme.mutedColor)
                    .fixedSize(horizontal: false, vertical: true)
                if let status {
                    Text(verbatim: status)
                        .font(ChromeFont.label(.footnote, bold: true))
                        .foregroundStyle(theme.textColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressTintStyle(radius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// Only for a book that was opened and read.
    private var status: String? {
        guard let copy = library.openedBook(book.id), copy.position > 0 || copy.finished == true else { return nil }
        return LibraryWords.readLine(position: copy.position, finished: copy.finished == true, progress: copy.progress)
    }
}

// MARK: - Messages

/// "Problem" and the reason, in words.
struct ProblemWords: View {
    let message: String
    @Environment(\.drTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Problem")
                .font(ChromeFont.label(.footnote, bold: true))
                .foregroundStyle(theme.mutedColor)
            Text(verbatim: message)
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// What the library has to say: something went wrong, something was added, a file is being read, or some texts could not
/// be read. Each is said aloud when it appears.
struct LibraryMessages: View {
    /// Offered when a PDF turned out to hold only pictures of pages.
    let takePhotos: () -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.drTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let message = library.errorMessage {
                card {
                    ProblemWords(message: message)
                    if message == ImportFailure.scannedPDF.message {
                        AreaButton(Text("Take photos of the pages"), symbol: "camera", action: takePhotos)
                        if !purchases.isPlus { PlusTag(area: .library) }
                    }
                    dismiss
                }
            }
            if let message = library.infoMessage {
                card {
                    Text(verbatim: message)
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.textColor)
                        .fixedSize(horizontal: false, vertical: true)
                    dismiss
                }
            }
            if let progress = library.importProgress {
                card {
                    Text("Reading: \(progress.name)")
                        .font(ChromeFont.label(.subheadline, bold: true))
                        .foregroundStyle(theme.textColor)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: LibraryWords.page(progress.page, of: progress.pages))
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.mutedColor)
                    ProgressBar(fraction: Double(progress.page) / Double(max(1, progress.pages)))
                    AreaButton(Text("Cancel"), kind: .line, fillsWidth: false, compact: true) { library.cancelImport() }
                }
            } else if library.isImporting {
                card {
                    Text("Reading the file.")
                        .font(ChromeFont.label(.subheadline))
                        .foregroundStyle(theme.textColor)
                    AreaButton(Text("Cancel"), kind: .line, fillsWidth: false, compact: true) { library.cancelImport() }
                }
            }
            if library.unreadableCount > 0 {
                SmallPrint(Text(verbatim: LibraryWords.unreadable(library.unreadableCount)))
            }
        }
        .onChange(of: library.errorMessage) { _, message in announce(message) }
        .onChange(of: library.infoMessage) { _, message in announce(message) }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        AreaCard(area: .library, spacing: 8, content: content)
    }

    private var dismiss: some View {
        AreaButton(Text("Dismiss"), kind: .plain, fillsWidth: false, compact: true) { library.clearMessages() }
            .accessibilityLabel(Text("Dismiss message"))
    }

    private func announce(_ message: String?) {
        if let message { UIAccessibility.post(notification: .announcement, argument: message) }
    }
}
