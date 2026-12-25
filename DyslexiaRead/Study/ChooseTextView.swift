import SwiftUI
import UIKit
import DRCore

/// Which text a study session opens: the person's own texts and the free books. A tap chooses and goes back.
struct ChooseTextView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(StudyModel.self) private var study

    /// A free book could not be opened. Only then the library's message belongs on this screen.
    @State private var bookFailed = false

    var body: some View {
        let chosen = StudyWords.text(lastID: study.settings.lastDocumentID, newestFirst: library.documents,
                                     waiting: library.waitingForPlusIDs)?.id
        // A book that was opened before is already among the texts.
        let books = library.books.filter { library.openedBook($0.id) == nil }
        ScreenScroll {
            BackButton()
            ScreenTitle("Choose a text")
            if !library.documents.isEmpty {
                SectionTitle("Your texts")
                LazyVStack(spacing: 0) {
                    ForEach(library.documents) { document in
                        if library.isWaitingForPlus(document.id) {
                            waitingRow(document)
                        } else {
                            row(document, selected: document.id == chosen)
                        }
                    }
                }
            }
            if !books.isEmpty {
                SectionTitle("Free books")
                if bookFailed { LibraryMessagesLine() }
                LazyVStack(spacing: 0) {
                    ForEach(books) { book in
                        ChoiceRow(
                            title: Text(verbatim: book.title),
                            detail: Text(verbatim: book.byline),
                            selected: false,
                            action: { chooseBook(book.id) },
                            lead: {
                                BookCover(image: library.bookCover(book.id), cloth: .library, width: 44, radius: 6)
                            }
                        )
                    }
                }
            }
        }
        .environment(\.drArea, .study)
        .onDisappear {
            if bookFailed { library.clearMessages() }
        }
    }

    private func row(_ document: Document, selected: Bool) -> some View {
        ChoiceRow(
            title: Text(verbatim: document.title),
            detail: Text(verbatim: LibraryWords.readLine(position: document.position, finished: document.finished == true,
                                                         progress: document.progress)),
            selected: selected,
            action: { choose(document.id) },
            lead: { cover(document) }
        )
    }

    /// Came in through Share after the free ones. A tap makes the same offer as in the library, and then chooses it.
    private func waitingRow(_ document: Document) -> some View {
        ChoiceRow(
            title: Text(verbatim: document.title),
            detail: Text("Saved from Share. Opens with Lagom Plus."),
            selected: false,
            action: { model.showPlus(.shareSaves) { choose(document.id) } },
            lead: {
                cover(document)
                PlusTag()
            }
        )
    }

    private func cover(_ document: Document) -> some View {
        BookCover(image: library.coverImage(for: document), cloth: AppArea.cloth(for: document.id), width: 44, radius: 6)
    }

    private func choose(_ id: UUID) {
        study.settings.lastDocumentID = id
        model.back()
    }

    private func chooseBook(_ id: String) {
        if let document = library.openBook(id) {
            choose(document.id)
        } else {
            bookFailed = true
            if let message = library.errorMessage {
                UIAccessibility.post(notification: .announcement, argument: message)
            }
        }
    }
}
