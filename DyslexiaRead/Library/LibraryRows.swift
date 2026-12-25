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

    struct Key: Hashable {
        let id: UUID
        let words: Int

        init(_ document: Document) {
            id = document.id
            words = document.wordCount
        }
    }

    private var found: [Key: [Chapter]] = [:]
    @ObservationIgnored private var asked: Set<Key> = []

    /// nil until `load` is done for this text.
    func chapters(of document: Document) -> [Chapter]? {
        found[Key(document)]
    }

    func load(_ document: Document) async {
        let key = Key(document)
        guard !asked.contains(key) else { return }
        asked.insert(key)
        let text = document.text
        let markdown = document.isMarkdown
        let segmentation = document.segmentation
        let chapters = await Task.detached(priority: .utility) {
            Chapters.list(TextModel.blocks(from: text, markdown: markdown, segmentation: segmentation))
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

/// Cover, title, how far, and "Listen". A tap on the cover or on the words carries on reading.
struct CurrentTextCard: View {
    let document: Document
    let open: (_ listening: Bool) -> Void

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        AreaCard(area: .library) {
            RowStack {
                Button { open(false) } label: {
                    BookCover(image: library.coverImage(for: document), cloth: AppArea.cloth(for: document.id), width: 88, radius: 8)
                }
                .buttonStyle(PressTintStyle(radius: 8))
                // The words beside it are the same button.
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10) {
                    Button { open(false) } label: { words.contentShape(Rectangle()) }
                        .buttonStyle(PressTintStyle(radius: 8))
                    AreaButton(Text("Listen"), symbol: "headphones", kind: .tint, area: .listen, fillsWidth: false, compact: true) {
                        open(true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        // Another text can take this place while the card stays, so the text is part of the key.
        .task(id: ChapterShelf.Key(document)) { await ChapterShelf.shared.load(document) }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            Painted(area: .library) { paint in
                Text("Continue reading")
                    .font(ChromeFont.label(.subheadline, bold: true))
                    .foregroundStyle(paint.ink)
            }
            Text(verbatim: document.title)
                .font(ChromeFont.serifTitle(.title2))
                .foregroundStyle(theme.textColor)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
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
            return LibraryWords.readLine(document)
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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let cover = library.coverImage(for: document)
        let cloth = AppArea.cloth(for: document.id)
        VStack(spacing: 0) {
            Button(action: open) {
                RowStack {
                    BookCover(image: cover, cloth: cloth, width: 52, radius: 6)
                    // The bar has the colour of the cloth. A cover with a picture has no cloth.
                    words(bar: cover == nil ? cloth : .library)
                    if isWaiting { PlusTag(area: .library) }
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressTintStyle())
            .accessibilityLabel(Text("Open \(document.title)"))
            .accessibilityValue(spokenValue)
            .accessibilityHint(isWaiting ? Text("Saved from Share. Opens with Lagom Plus.") : Text(verbatim: ""))
            .accessibilityAction(named: Text("Remove"), remove)
            HairlineRule(theme: theme)
        }
    }

    private func words(bar: AppArea) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: document.title)
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                .multilineTextAlignment(.leading)
            RowStack(spacing: 12) {
                Text(verbatim: LibraryWords.readLine(document))
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                if document.progress > 0 {
                    ProgressBar(fraction: document.progress)
                        .environment(\.drArea, bar)
                }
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

    private var spokenValue: Text {
        if LibraryWords.isFinished(document) { return Text("\(Int(document.readableWordCount)) words, finished") }
        if document.position <= 0 { return Text("\(Int(document.readableWordCount)) words, not started") }
        return Text("\(Int(document.readableWordCount)) words, \(Int(document.percentRead))% read")
    }
}

/// What is open for one text while the list is edited. The screen keeps it, not the row, so a name that was typed is not lost
/// when the row goes away.
struct TextEdit: Equatable {
    enum Step { case renaming, removing }

    let id: UUID
    let step: Step
    var name = ""
}

/// Where a text stood before "Mark as not started".
struct TextPlace: Equatable {
    let position: Int
    let finished: Bool?
}

/// The same text while "Edit" is on: rename it, start it over, see what was left out, or remove it.
struct EditTextRow: View {
    let document: Document
    @Binding var edit: TextEdit?
    /// "Mark as not started" was tapped, and can be taken back.
    let isStartedOver: Bool
    let begin: (TextEdit.Step) -> Void
    let saveName: () -> Void
    let startOver: () -> Void
    let putBack: () -> Void

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var nameFocused: Bool
    @AccessibilityFocusState private var questionFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RowStack {
                BookCover(image: library.coverImage(for: document), cloth: AppArea.cloth(for: document.id), width: 52, radius: 6)
                Text(verbatim: document.title)
                    .font(ChromeFont.label(.body, bold: true))
                    .foregroundStyle(theme.textColor)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            switch edit?.id == document.id ? edit?.step : nil {
            case nil: buttons
            case .renaming: renaming
            case .removing: removing
            }
            HairlineRule(theme: theme)
        }
        .padding(.top, 10)
    }

    private var buttons: some View {
        WrapRow(spacing: 8, lineSpacing: 8) {
            AreaButton(Text("Rename"), symbol: "pencil", kind: .tint, fillsWidth: false, compact: true) { begin(.renaming) }
            if isStartedOver || document.position > 0 || document.finished == true {
                // One button with two names, so the VoiceOver cursor stays on it and hears the way back.
                AreaButton(isStartedOver ? Text("Put it back") : Text("Mark as not started"), symbol: "arrow.uturn.backward",
                           kind: .tint, fillsWidth: false, compact: true) {
                    if isStartedOver { putBack() } else { startOver() }
                }
            }
            if library.hasReport(document.id) {
                AreaButton(Text("What was left out"), symbol: "list.bullet", kind: .tint, fillsWidth: false, compact: true) {
                    model.go(.importReport(document.id))
                }
            }
            AreaButton(Text("Remove"), symbol: "trash", kind: .line, fillsWidth: false, compact: true) { begin(.removing) }
                .accessibilityHint(Text("Asks you to confirm first"))
        }
    }

    private var renaming: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: name)
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.surfaceColor))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
                .focused($nameFocused)
                // Only now is there a field that can take the focus.
                .onAppear { nameFocused = true }
                .submitLabel(.done)
                .onSubmit(saveName)
                .accessibilityLabel(Text("Title"))
            WrapRow(spacing: 8, lineSpacing: 8) {
                AreaButton(Text("Save"), fillsWidth: false, compact: true, action: saveName)
                AreaButton(Text("Cancel"), kind: .line, fillsWidth: false, compact: true) { edit = nil }
            }
        }
    }

    /// Only for this text. A field that goes away may still send its last word, when the name of another text is open already.
    private var name: Binding<String> {
        Binding(get: { edit?.name ?? "" }, set: { typed in
            if edit?.id == document.id { edit?.name = typed }
        })
    }

    private var removing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Remove \u{201C}\(document.title)\u{201D}?")
                .font(ChromeFont.label(.body, bold: true))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($questionFocused)
                .task {
                    // The question took the place of the button that was tapped. Once it is laid out, VoiceOver goes to it.
                    try? await Task.sleep(nanoseconds: 200_000_000)
                    questionFocused = true
                }
            Text("This cannot be undone.")
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.mutedColor)
                .fixedSize(horizontal: false, vertical: true)
            WrapRow(spacing: 8, lineSpacing: 8) {
                AreaButton(Text("Remove for good"), symbol: "trash", fillsWidth: false, compact: true) {
                    edit = nil
                    library.delete(document.id)
                }
                .accessibilityHint(Text("Deletes \(document.title) for good"))
                AreaButton(Text("Keep"), kind: .line, fillsWidth: false, compact: true) { edit = nil }
                    .accessibilityHint(Text("Keeps \(document.title)"))
            }
        }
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
        model.showPlus(.fetchLink) { [library, link] in
            Task { await library.fetchPendingLink(link.id) }
        }
    }
}

// MARK: - Covers of free books

extension DynamicTypeSize {
    /// The steps at which covers get fewer beside each other.
    var forCovers: LibraryWords.LetterSize {
        if self >= .accessibility2 { return .largest }
        if isAccessibilitySize { return .larger }
        return self >= .xxLarge ? .large : .usual
    }
}

struct CoverGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    let columns: Int
    @ViewBuilder let cell: (Item) -> Cell

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: columns),
                  alignment: .leading, spacing: 20) {
            ForEach(items) { cell($0) }
        }
    }
}

/// A cover with the short title, what it is and how long, and how far it was read. A tap opens the book's page.
struct BookCell: View {
    let book: PictureBook
    /// The shelf in the library says only what a book is, the page with all of them also how long it takes.
    let showsTime: Bool

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    private var title: String { book.shortTitle ?? book.title }

    var body: some View {
        Button { model.go(.book(book.id)) } label: {
            VStack(alignment: .leading, spacing: 4) {
                cover
                Text(verbatim: title)
                    .font(ChromeFont.serifTitle(LibraryWords.hasVeryLongWord(title) ? .footnote : .subheadline))
                    .foregroundStyle(theme.textColor)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: about)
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
    }

    /// As wide as its column. Not wider than 220 points: with one column at the largest text sizes, a cover as wide as the
    /// screen would push its own title out of sight.
    private var cover: some View {
        Color.clear
            .aspectRatio(1 / 1.317, contentMode: .fit)
            .frame(maxWidth: 220)
            .overlay {
                GeometryReader { space in
                    BookCover(image: library.bookCover(book.id), title: title, cloth: .library, width: space.size.width)
                }
            }
    }

    private var about: String {
        showsTime ? LibraryWords.kindAndMinutes(book.kind, minutes: model.pace.minutes(for: book.words))
            : LibraryWords.kindLine(book.kind)
    }

    /// Only for a book that was opened and read.
    private var status: String? {
        guard let copy = library.openedBook(book.id), copy.position > 0 || copy.finished == true else { return nil }
        return LibraryWords.readLine(copy)
    }
}

// MARK: - Messages

/// Says things aloud with VoiceOver.
@MainActor
final class LibraryVoice {
    static let problems = LibraryVoice()
    static let news = LibraryVoice()

    private var said: String?

    /// In line behind what VoiceOver is saying: the screen has often just changed, and its own words come first.
    static func say(_ words: String) {
        let waiting = NSAttributedString(string: words, attributes: [.accessibilitySpeechQueueAnnouncement: true])
        UIAccessibility.post(notification: .announcement, argument: waiting)
    }

    /// A message that stays on the screen is said once, not again each time the screen opens.
    func say(once message: String?) {
        guard message != said else { return }
        said = message
        if let message { Self.say(message) }
    }
}

/// Small words on a tinted card, where the quiet tone of the page can be too pale.
struct CardPrint: View {
    let text: Text

    init(_ text: Text) { self.text = text }

    var body: some View {
        Painted { paint in
            text
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(paint.small)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// "Problem" and the reason, in words.
struct ProblemWords: View {
    let message: String
    /// On a tinted card the small word needs a darker tone.
    var onTint = false
    @Environment(\.drTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Painted { paint in
                Text("Problem")
                    .font(ChromeFont.label(.footnote, bold: true))
                    .foregroundStyle(onTint ? paint.small : theme.mutedColor)
            }
            Text(verbatim: message)
                .font(ChromeFont.label(.subheadline))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The reason when a book or a text could not be opened.
struct LibraryMessagesLine: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        if let message = library.errorMessage {
            ProblemWords(message: message)
        }
    }
}

/// What the library has to say: something went wrong, something was added, a file is being read, or some texts could not
/// be read. `saysLibraryMessages` on the screen reads it aloud.
struct LibraryMessages: View {
    /// Offered when a PDF turned out to hold only pictures of pages.
    let takePhotos: () -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    var body: some View {
        if let message = library.errorMessage {
            card {
                ProblemWords(message: message, onTint: true)
                if message == ImportFailure.scannedPDF.message {
                    WrapRow(spacing: 8, lineSpacing: 8) {
                        AreaButton(Text("Take photos of the pages"), symbol: "camera", fillsWidth: false, action: takePhotos)
                            .disabled(PageScan.shared.reading != nil)
                        if !library.isPlus { PlusTag(area: .library) }
                    }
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
                CardPrint(Text(verbatim: LibraryWords.page(progress.page, of: progress.pages)))
                ProgressBar(fraction: Double(progress.page) / Double(max(1, progress.pages)))
                cancel
            }
        } else if library.isImporting {
            card {
                Text("Reading the file.")
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.textColor)
                cancel
            }
        }
        if library.unreadableCount > 0 {
            SmallPrint(Text(verbatim: LibraryWords.unreadable(library.unreadableCount)))
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        AreaCard(area: .library, spacing: 8, content: content)
    }

    private var cancel: some View {
        AreaButton(Text("Cancel"), kind: .line, fillsWidth: false, compact: true) { library.cancelImport() }
    }

    private var dismiss: some View {
        AreaButton(Text("Dismiss"), kind: .plain, fillsWidth: false, compact: true) { library.clearMessages() }
            .accessibilityLabel(Text("Dismiss message"))
    }
}

extension View {
    /// Reads aloud what `LibraryMessages` shows, also what was already there when the screen opened: a file that could not be
    /// read leads back to the library, and its message is there before the screen is.
    func saysLibraryMessages() -> some View {
        modifier(SaysLibraryMessages())
    }
}

private struct SaysLibraryMessages: ViewModifier {
    @Environment(LibraryModel.self) private var library

    func body(content: Content) -> some View {
        content
            .onChange(of: library.errorMessage, initial: true) { _, message in LibraryVoice.problems.say(once: message) }
            .onChange(of: library.infoMessage, initial: true) { _, message in LibraryVoice.news.say(once: message) }
            .onChange(of: library.isImporting) { _, reading in
                if reading { LibraryVoice.say(String(localized: "Reading the file.")) }
            }
    }
}
