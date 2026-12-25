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
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var picture: UIImage?
    @State private var problem: String?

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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let problem {
                    ProblemWords(message: problem)
                        .padding(.horizontal, sizeClass == .regular ? AppMetrics.marginPad : AppMetrics.marginPhone)
                        .padding(.vertical, 8)
                        .background(theme.bgColor)
                }
                if book != nil && !typeSize.isAccessibilitySize { bar }
            }
        }
        .environment(\.drArea, .library)
        .task(id: bookID) { await loadPicture() }
    }

    /// The picture with Back on it, as a capsule in the page's own colour so it can be read on any picture.
    private func top(_ book: PictureBook) -> some View {
        ZStack(alignment: .topLeading) {
            firstPicture(book)
            back
                .padding(.top, 8)
                .accessibilitySortPriority(1)
        }
        // A group of its own, so that VoiceOver reads Back before the picture under it.
        .accessibilityElement(children: .contain)
    }

    /// A wide picture goes from edge to edge on a phone, right under the status bar. An upright one stands whole inside the
    /// margins. The catalogue knows the size, so the room is there before the picture is and nothing jumps.
    private func firstPicture(_ book: PictureBook) -> some View {
        let first = book.pictures.first
        let shape = first.map { CGFloat($0.width) / CGFloat(max(1, $0.height)) } ?? 1 / 1.317
        let highest: CGFloat = heightClass == .compact ? 220 : (sizeClass == .regular ? 560 : 440)
        let toEdges = sizeClass != .regular && heightClass != .compact && shape >= 0.97
        return theme.surfaceColor
            .aspectRatio(shape, contentMode: .fit)
            // The height follows from the width, so the width carries the limit.
            .frame(maxWidth: highest * shape)
            .overlay {
                if let picture {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFit()
                        .opacity(model.settings.softPictures && theme.dark ? 0.7 : 1)
                        .accessibilityLabel(Text(verbatim: first?.alt ?? book.title))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: toEdges ? 0 : 16, style: .continuous))
            .frame(maxWidth: .infinity)
            .padding(.horizontal, toEdges ? -AppMetrics.marginPhone : 0)
            .padding(.top, toEdges ? -8 : 0)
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
            .background(Capsule().fill(theme.bgColor))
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
        // The bar keeps its words on one line. Very large words need to wrap, so then the two buttons stand here.
        if typeSize.isAccessibilitySize {
            AreaButton(isUnderWay ? Text("Continue reading") : Text("Start reading"), symbol: "book", area: .library) {
                open(listening: false)
            }
            AreaButton(Text("Listen"), symbol: "headphones", area: .listen) { open(listening: true) }
        }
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
        if LibraryWords.hasOldWords(book) {
            SmallPrint(Text("The words and pictures are free for everyone. Their copyright ended long ago."))
        } else {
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

    private var isUnderWay: Bool {
        library.openedBook(bookID).map(LibraryWords.isUnderWay) ?? false
    }

    private var bar: some View {
        ChromeActionBar(
            theme: theme,
            floating: model.settings.glassChrome,
            margin: sizeClass == .regular ? AppMetrics.marginPad : ChromeMetrics.barMarginPhone,
            main: ChromeAction(id: "read",
                               title: isUnderWay ? LocalizedStringKey("Continue reading") : LocalizedStringKey("Start reading"),
                               symbol: "book", run: { open(listening: false) }),
            mainArea: .library,
            others: [ChromeAction(id: "listen", title: LocalizedStringKey("Listen"), symbol: "headphones", area: .listen,
                                  run: { open(listening: true) })])
    }

    private func open(listening: Bool) {
        let before = library.errorMessage
        guard let document = library.openBook(bookID) else {
            // Said here, where the tap was, and not again in the library.
            library.errorMessage = before
            let words = String(localized: "That book could not be opened.")
            problem = words
            LibraryVoice.say(words)
            return
        }
        // A finished book starts again at its first word. It would open on its last page.
        if LibraryWords.isFinished(document) { library.startOver(document.id) }
        model.open(document.id, listening: listening)
    }

    /// The first picture of the book, or its cover. Decoded away from the screen.
    private func loadPicture() async {
        guard let book = library.book(bookID) else { return }
        let first = BookShelf.url(book.pictures.first?.file ?? book.cover, in: book.id)
        let cover = BookShelf.url(book.cover, in: book.id)
        picture = await Task.detached(priority: .userInitiated) {
            CoverImage.load(first, maxSide: 1600) ?? CoverImage.load(cover, maxSide: 1600)
        }.value
    }
}
