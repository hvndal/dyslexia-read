import SwiftUI
import DRCore

/// All the free books under four headings, then the short texts.
struct GalleryView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScreenScroll(maxWidth: 900) {
            BackButton()
            ScreenTitle(Text("Free picture books"))
            if AppLanguage.code != "en" {
                ScreenNote(Text("These books are in English. The short texts are in your language."))
            }
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(LibraryWords.Shelf.allCases, id: \.self) { shelf in
                    section(shelf)
                }
            }
            shortTexts
            LibraryMessagesLine()
        }
        .environment(\.drArea, .comfort)
    }

    @ViewBuilder
    private func section(_ shelf: LibraryWords.Shelf) -> some View {
        let books = library.books.filter { shelf.kinds.contains($0.kind) }
        if !books.isEmpty {
            heading(shelf)
            CoverGrid(items: books, columns: columns) { book, width in
                BookCell(book: book, width: width)
            }
        }
    }

    @ViewBuilder
    private func heading(_ shelf: LibraryWords.Shelf) -> some View {
        switch shelf {
        case .stories: SectionTitle(LocalizedStringKey("Stories and poems"))
        case .nature: SectionTitle(LocalizedStringKey("Nature and space"))
        case .places: SectionTitle(LocalizedStringKey("Places"))
        case .art: SectionTitle(LocalizedStringKey("Art"))
        }
    }

    private var columns: Int {
        LibraryWords.coverColumns(wide: sizeClass == .regular, largeText: typeSize.isAccessibilitySize,
                                  largestText: typeSize >= .accessibility3)
    }

    @ViewBuilder
    private var shortTexts: some View {
        let texts = library.shortTexts
        SectionTitle(LocalizedStringKey("Short texts"))
        VStack(spacing: 0) {
            ForEach(Array(texts.enumerated()), id: \.offset) { index, sample in
                LinkRow(title: Text(verbatim: sample.title),
                        detail: Text(verbatim: LibraryWords.aboutMinutes(minutes(sample.text)))) {
                    if let document = library.openShortText(index) { model.open(document.id) }
                }
            }
        }
    }

    private func minutes(_ text: String) -> Int {
        model.pace.minutes(for: text.split(whereSeparator: \.isWhitespace).count)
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
