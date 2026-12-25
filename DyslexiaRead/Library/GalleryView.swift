import SwiftUI
import DRCore

/// All the free books under four headings, then the short texts.
struct GalleryView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScreenScroll(maxWidth: 900) {
            BackButton()
            ScreenTitle(Text("Free picture books"))
            if AppLanguage.code != "en" { ScreenNote(languages) }
            // Not a lazy stack: VoiceOver steps from heading to heading, so all of them have to be there. The rows of covers
            // are lazy by themselves.
            ForEach(LibraryWords.Shelf.allCases, id: \.self) { shelf in
                section(shelf)
            }
            shortTexts
        }
        .environment(\.drArea, .library)
    }

    /// The app has short texts of its own in some languages. In the others they are in English too.
    private var languages: Text {
        let own = library.shortTexts.first?.title != LocalizedContent.samples(for: "en").first?.title
        return own ? Text("These books are in English. Most of the short texts are in your language.")
            : Text("These books are in English.")
    }

    @ViewBuilder
    private func section(_ shelf: LibraryWords.Shelf) -> some View {
        let books = library.books.filter { shelf.kinds.contains($0.kind) }
        if !books.isEmpty {
            heading(shelf)
            CoverGrid(items: books, columns: LibraryWords.coverColumns(wide: sizeClass == .regular, letters: typeSize.forCovers)) { book in
                BookCell(book: book, showsTime: true)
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
