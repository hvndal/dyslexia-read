import SwiftUI
import UIKit
import DRCore

/// One free book: its big picture, what it is, where it comes from, and "Start reading".
struct BookView: View {
    let bookID: String

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var picture: UIImage?

    var body: some View {
        let book = library.book(bookID)
        ScreenScroll(spacing: 14) {
            if let book {
                top(book)
                about(book)
            } else {
                BackButton()
                ScreenNote(Text("That book could not be opened."))
            }
        }
        .environment(\.drArea, .comfort)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if book != nil { actions }
        }
        .task(id: bookID) { await loadPicture() }
    }

    /// The picture with Back on it, as a capsule in the page's own colours so it can be read on any picture.
    private func top(_ book: PictureBook) -> some View {
        ZStack(alignment: .topLeading) {
            Group {
                if let picture {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFit()
                        .opacity(model.settings.softPictures && theme.dark ? 0.7 : 1)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .accessibilityLabel(Text(verbatim: book.pictures.first?.alt ?? book.title))
                } else {
                    BookCover(image: library.bookCover(book.id), title: book.title, cloth: .library, width: 180)
                        .padding(.top, 60)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: sizeClass == .regular ? 560 : 420)
            back.padding(10)
        }
    }

    private var back: some View {
        Button { model.back() } label: {
            HStack(spacing: 4) {
                Image(systemName: "chevron.backward")
                    .accessibilityHidden(true)
                Text(model.backTitle)
            }
            .font(ChromeFont.label(.body, bold: true))
            .foregroundStyle(theme.textColor)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Capsule().fill(theme.surfaceColor))
            .overlay(Capsule().strokeBorder(theme.borderColor, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressTintStyle(radius: 22))
        .keyboardShortcut(.escape, modifiers: [])
    }

    @ViewBuilder
    private func about(_ book: PictureBook) -> some View {
        ScreenTitle(Text(verbatim: book.title))
        ScreenNote(Text(verbatim: book.byline))
        WrapRow(spacing: 8, lineSpacing: 8) {
            chip("clock", LibraryWords.minutesShort(model.pace.minutes(for: book.words)))
            if !book.pictures.isEmpty { chip("photo", LibraryWords.pictures(book.pictures.count)) }
            chip("textformat", LibraryWords.kind(book.kind))
        }
        Text(verbatim: book.blurb)
            .font(ChromeFont.label(.body))
            .foregroundStyle(theme.textColor)
            .fixedSize(horizontal: false, vertical: true)
        SmallPrint(Text(verbatim: book.credit))
        rights(book)
        LibraryMessagesLine()
    }

    /// The old stories and poems are out of copyright, words and pictures. The other books have new words.
    @ViewBuilder
    private func rights(_ book: PictureBook) -> some View {
        switch book.kind {
        case .story, .poem:
            SmallPrint(Text("The words and pictures are free for everyone. Their copyright ended long ago."))
        case .nature, .space, .places, .art:
            SmallPrint(Text("This book is free for everyone."))
        }
    }

    private func chip(_ symbol: String, _ words: String) -> some View {
        Painted(area: .library) { paint in
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .accessibilityHidden(true)
                Text(verbatim: words)
            }
            .font(ChromeFont.label(.subheadline, bold: true))
            .foregroundStyle(paint.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(paint.tint))
        }
    }

    private var actions: some View {
        let copy = library.openedBook(bookID)
        let underWay = LibraryWords.isUnderWay(position: copy?.position ?? 0, finished: copy?.finished == true)
        return ChromeActionBar(
            theme: theme,
            floating: model.settings.glassChrome,
            margin: ChromeMetrics.barMarginPhone,
            main: ChromeAction(id: "read",
                               title: underWay ? LocalizedStringKey("Continue reading") : LocalizedStringKey("Start reading"),
                               symbol: "book", run: { open(listening: false) }),
            others: [ChromeAction(id: "listen", title: LocalizedStringKey("Listen"), symbol: "headphones", area: .listen,
                                  run: { open(listening: true) })],
            backdrop: .content)
    }

    private func open(listening: Bool) {
        guard let document = library.openBook(bookID) else { return }
        model.open(document.id, listening: listening)
    }

    /// The first picture of the book, or its cover. Decoded away from the screen.
    private func loadPicture() async {
        guard let book = library.book(bookID) else { return }
        let url = BookShelf.url(book.pictures.first?.file ?? book.cover, in: book.id)
        picture = await Task.detached(priority: .userInitiated) { CoverImage.load(url, maxSide: 1600) }.value
    }
}
