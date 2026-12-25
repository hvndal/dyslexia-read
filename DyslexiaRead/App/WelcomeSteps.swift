import SwiftUI
import DRCore

// The five pages of the welcome. `OnboardingView` holds the answers and the buttons at the bottom.

// MARK: - 1. A crowded page made calm

struct WelcomeCalmStep: View {
    let calm: Bool
    let settings: ReaderSettings

    @Environment(\.drTheme) private var theme

    /// The words both pages share.
    private var words: Text {
        Text("Dorothy leaned her chin upon her hand and gazed thoughtfully at the Scarecrow. Its head was a small sack stuffed with straw, with eyes, nose and mouth painted on it.")
    }

    private var more: Text {
        Text("An old, pointed blue hat, that had belonged to some Munchkin, was perched on his head, and the rest of the figure was a blue suit of clothes, worn and faded, which had also been stuffed with straw.")
    }

    var body: some View {
        ScreenTitle(Text("Reading, made calmer"))

        AreaCard {
            Group {
                if calm {
                    WelcomeSample(text: words, settings: settings, barLine: 2)
                        .padding(.vertical, 16)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 360, alignment: .topLeading)
                } else {
                    crowded
                }
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.bgColor))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(calm ? Text("The same words on a calm page") : Text("A crowded page with small letters"))
        }

        if calm {
            words(Text("Same words. More room. Lagom changes the page to suit your eyes, and you choose what helps."))
        } else {
            words(Text("Many pages look like this. Letters are small, lines are long, and there is no room."))
        }
        SmallPrint(Text("A reading-comfort app. Not a medical device."))
    }

    /// Small letters, long lines and no room, cut off at the bottom on purpose. It is a picture of a page: the letters keep
    /// their size at every text size, or they would no longer be small. The words repeat until they fill it on an iPad too.
    private var crowded: some View {
        let once = words + Text(verbatim: " ") + more + Text(verbatim: " ")
        return Color.clear
            .frame(height: 360)
            .overlay(alignment: .top) {
                (0..<8).reduce(Text(verbatim: "")) { page, _ in page + once }
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textColor)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
    }

    private func words(_ text: Text) -> some View {
        text
            .font(ChromeFont.label(.body))
            .foregroundStyle(theme.textColor)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 2. What makes reading hard

struct WelcomeNeedsStep: View {
    @Binding var answers: WelcomeAnswers
    let settings: ReaderSettings
    /// The page with every answer picked.
    let roomiest: ReaderSettings

    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        sample
        Text("What makes reading hard?")
            .font(ChromeFont.serifTitle(.title))
            .foregroundStyle(theme.textColor)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        SmallPrint(Text("Pick any that fit, or none."))
        VStack(spacing: 12) {
            ForEach(WelcomeNeed.allCases) { need in
                row(need)
            }
        }
    }

    // MARK: The sample

    private var barWords: Text { Text("Take your time. The line you are on has a soft bar behind it.") }
    private var plainWords: Text { Text("Take your time. This page changes as you pick.") }

    private var sample: some View {
        let bar = answers.needs.contains(.losingPlace)
        return ZStack(alignment: .topLeading) {
            // Room for the longest words on the roomiest page, so the answers below never move when one is picked.
            WelcomeSample(text: barWords, settings: roomiest).hidden()
            WelcomeSample(text: plainWords, settings: roomiest).hidden()
            WelcomeSample(text: bar ? barWords : plainWords, settings: settings, barLine: bar ? 0 : nil)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(theme.surfaceColor))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(theme.borderColor, lineWidth: 1))
    }

    // MARK: The answers

    private func row(_ need: WelcomeNeed) -> some View {
        let on = answers.needs.contains(need)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            answers.toggle(need)
        } label: {
            Painted { paint in
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                picture(need, on: on, paint)
                                Spacer(minLength: 0)
                                mark(on: on, paint)
                            }
                            words(need, on: on)
                        }
                    } else {
                        HStack(spacing: 14) {
                            picture(need, on: on, paint)
                            words(need, on: on)
                            mark(on: on, paint)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 58)
                .background(shape.fill(on ? paint.tint : theme.surfaceColor))
                .overlay { if on { shape.strokeBorder(paint.ink, lineWidth: 1.5) } }
            }
        }
        .buttonStyle(PressTintStyle(radius: 18))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.label(need))
        .accessibilityHint(Self.note(need) ?? Text(verbatim: ""))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func picture(_ need: WelcomeNeed, on: Bool, _ paint: AreaPaint) -> some View {
        Image(systemName: Self.symbol(need))
            .foregroundStyle(on ? paint.ink : theme.mutedColor)
            .frame(minWidth: 24)
    }

    /// The bold words always take their place, so a row keeps its lines when it is picked.
    private func words(_ need: WelcomeNeed, on: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .leading) {
                Self.label(need)
                    .font(ChromeFont.label(.body, bold: true))
                    .opacity(on ? 1 : 0)
                Self.label(need)
                    .font(ChromeFont.label(.body))
                    .opacity(on ? 0 : 1)
            }
            if on, let note = Self.note(need) {
                note.font(ChromeFont.label(.subheadline))
            }
        }
        .foregroundStyle(theme.textColor)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Yes" with its check mark. Also laid out while the answer is not picked, for the same reason.
    private func mark(on: Bool, _ paint: AreaPaint) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark").imageScale(.small)
            Text("Yes")
        }
        .font(ChromeFont.label(.subheadline, bold: true))
        .foregroundStyle(paint.ink)
        .fixedSize()
        .opacity(on ? 1 : 0)
    }

    /// What an answer does that the page above cannot show.
    private static func note(_ need: WelcomeNeed) -> Text? {
        switch need {
        case .numbers: return Text("Press and hold any number to see it in groups and in words.")
        case .tiredness: return Text("After 20 minutes of reading, a quiet line suggests a short break.")
        case .losingPlace, .glare, .crowded, .longWords: return nil
        }
    }

    private static func label(_ need: WelcomeNeed) -> Text {
        switch need {
        case .losingPlace: return Text("I lose my place")
        case .glare: return Text("Bright pages tire my eyes")
        case .crowded: return Text("Letters feel crowded")
        case .longWords: return Text("Long words are hard")
        case .numbers: return Text("Numbers are hard")
        case .tiredness: return Text("I get tired quickly")
        }
    }

    private static func symbol(_ need: WelcomeNeed) -> String {
        switch need {
        case .losingPlace: return "line.3.horizontal"
        case .glare: return "sun.max"
        case .crowded: return "arrow.up.and.down.text.horizontal"
        case .longWords: return "textformat"
        case .numbers: return "number"
        case .tiredness: return "stopwatch"
        }
    }
}

// MARK: - 3. A font

struct WelcomeFontStep: View {
    @Binding var answers: WelcomeAnswers
    let settings: ReaderSettings

    @Environment(\.drTheme) private var theme

    var body: some View {
        ScreenTitle(Text("Which one is easiest to read?"))
        ScreenNote(Text("Read each line once. Tap the one that feels best."))
        // The names are left out on purpose, so the eyes choose and not the name.
        ForEach(Array(WelcomeAnswers.fontChoices(language: AppLanguage.code).enumerated()), id: \.element) { index, id in
            card(id, number: index + 1)
        }
    }

    private func card(_ id: String, number: Int) -> some View {
        let on = answers.fontID == id
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        var drawn = settings
        drawn.fontId = id
        return Button {
            answers.fontID = id
        } label: {
            Painted { paint in
                VStack(alignment: .leading, spacing: 8) {
                    WelcomeSample(text: Text("The boat came home just before the rain."), settings: drawn)
                    HStack(spacing: 6) {
                        if on {
                            Image(systemName: "checkmark")
                                .imageScale(.small)
                                .accessibilityHidden(true)
                            Text("This one")
                        } else {
                            Text("Line \(Int(number))")
                        }
                    }
                    .font(ChromeFont.label(.subheadline, bold: on))
                    .foregroundStyle(on ? paint.ink : theme.mutedColor)
                    .padding(.horizontal, 12)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(on ? paint.tint : theme.surfaceColor))
                .overlay(shape.strokeBorder(on ? paint.ink : theme.borderColor, lineWidth: on ? 1.5 : 1))
            }
        }
        .buttonStyle(PressTintStyle(radius: 20))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - 4. Pages or Scroll

struct WelcomeLayoutStep: View {
    @Binding var answers: WelcomeAnswers

    @Environment(\.drTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScreenTitle(Text("Pages or scroll?"))
        ScreenNote(Text("Both work with every feature. You can switch any time."))
        if typeSize.isAccessibilitySize {
            VStack(spacing: 12) {
                card(.pages)
                card(.scroll)
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                card(.pages)
                card(.scroll)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func card(_ layout: ReadingLayout) -> some View {
        let on = answers.layout == layout
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button {
            answers.layout = layout
        } label: {
            Painted(area: .library) { paint in
                VStack(alignment: .leading, spacing: 12) {
                    WelcomeLayoutDrawing(layout: layout)
                    HStack(spacing: 6) {
                        if on {
                            Image(systemName: "checkmark")
                                .imageScale(.small)
                                .accessibilityHidden(true)
                        }
                        if layout == .pages {
                            Text("Pages")
                        } else {
                            Text("Scroll")
                        }
                    }
                    .font(ChromeFont.label(.body, bold: true))
                    .foregroundStyle(on ? paint.ink : theme.textColor)
                    Group {
                        if layout == .pages {
                            Text("The page stays still. Tap for the next one.")
                        } else {
                            Text("One long page that you move yourself.")
                        }
                    }
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.textColor)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(shape.fill(on ? paint.tint : theme.surfaceColor))
                .overlay(shape.strokeBorder(on ? paint.ink : theme.borderColor, lineWidth: on ? 1.5 : 1))
            }
        }
        .buttonStyle(PressTintStyle(radius: 22))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - 5. Something to read

struct WelcomeBooksStep: View {
    let needs: Set<WelcomeNeed>
    let open: (String) -> Void
    let addText: () -> Void

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    @State private var width: CGFloat = 0
    /// The narrowest column that still holds the words under a cover. Grows with the text.
    @ScaledMetric(relativeTo: .headline) private var narrowest: CGFloat = 92

    private static let spacing: CGFloat = 16

    /// Three covers side by side while their words fit, then two, then one.
    private var columns: Int {
        guard width > 0 else { return 3 }
        return min(3, max(1, Int((width + Self.spacing) / (narrowest + Self.spacing))))
    }

    private var coverWidth: CGFloat {
        let column = ((width - Self.spacing * CGFloat(columns - 1)) / CGFloat(columns)).rounded(.down)
        // Alone in its row a cover stays small, so the words below it are on the same screen.
        return max(0, columns == 1 ? min(column, 140) : column)
    }

    var body: some View {
        let books = Array(library.books.prefix(6))
        ScreenTitle(Text("Pick something to read"))
        if !books.isEmpty {
            ScreenNote(Text("Tap a book to open it. They are free."))
            if AppLanguage.code != "en" {
                ScreenNote(Text("These books are in English."))
            }
        }
        // What an answer in step 2 cannot set, but the person should know is there.
        if needs.contains(.longWords) {
            ScreenNote(Text("Press and hold a word to hear it or look it up."))
        }
        if !books.isEmpty { covers(books) }
        AreaButton(Text("Add my own text"), symbol: "plus", kind: .tint, area: .library, action: addText)
    }

    private func covers(_ books: [PictureBook]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.spacing, alignment: .top), count: columns),
                  alignment: .leading, spacing: Self.spacing) {
            ForEach(books) { book in
                cell(book)
            }
        }
        .background(GeometryReader { space in
            Color.clear
                .onAppear { width = space.size.width }
                .onChange(of: space.size.width) { _, new in width = new }
        })
    }

    private func cell(_ book: PictureBook) -> some View {
        Button {
            open(book.id)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                if coverWidth > 0 {
                    BookCover(image: library.bookCover(book.id), title: book.shortTitle ?? book.title,
                              cloth: .library, width: coverWidth)
                }
                Text(verbatim: book.shortTitle ?? book.title)
                    .font(ChromeFont.serifTitle(.headline))
                    .foregroundStyle(theme.textColor)
                about(book)
                    .font(ChromeFont.label(.subheadline))
                    .foregroundStyle(theme.mutedColor)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PressTintStyle(radius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// The kind of book, with its reading time when that is under an hour. A long book shows its kind only.
    private func about(_ book: PictureBook) -> Text {
        let minutes = model.pace.minutes(for: book.words)
        let short = minutes < 60
        switch book.kind {
        case .story: return short ? Text("A story, \(minutes) min") : Text("A story")
        case .poem: return short ? Text("A poem, \(minutes) min") : Text("A poem")
        case .nature: return short ? Text("Nature, \(minutes) min") : Text("Nature")
        case .space: return short ? Text("Space, \(minutes) min") : Text("Space")
        case .places: return short ? Text("Places, \(minutes) min") : Text("Places")
        case .art: return short ? Text("Art, \(minutes) min") : Text("Art")
        }
    }
}
