// "Find your place": the chapters of a text, the places the person saved, and a search for a word. Opening any of them
// moves the text there and goes back. The text is read and searched away from the main thread, so that typing never
// waits, even in a very long book.
//
// App-target code: written for the iOS 17 SDK.

import SwiftUI
import DRCore

struct FindPlaceView: View {
    let documentID: UUID

    @Environment(AppModel.self) private var model
    @Environment(LibraryModel.self) private var library
    @Environment(\.drTheme) private var theme

    private enum Tab: Hashable { case chapters, saved, find }

    /// What is worked out from the text once.
    private struct Loaded: Sendable {
        let reading: ReadingText
        let chapters: [Chapter]
    }

    private static let limit = 200

    @State private var tab: Tab = .chapters
    @State private var loaded: Loaded?
    @State private var query = ""
    /// The words the results belong to, and the results.
    @State private var searched = ""
    @State private var results: [FoundWord] = []

    var body: some View {
        ScreenScroll {
            BackButton()
            if let document = library.document(documentID) {
                ScreenTitle(Text(verbatim: document.title))
                saveButton(document)
                tabs
                switch tab {
                case .chapters: chapters(document)
                case .saved: saved(document)
                case .find: find
                }
            }
        }
        .environment(\.drArea, .library)
        .background(theme.bgColor.ignoresSafeArea())
        .task(id: documentID) { await load() }
        .task(id: SearchKey(query: query, ready: loaded != nil)) { await search() }
    }

    // MARK: Reading the text

    private func load() async {
        guard let document = library.document(documentID) else { return }
        let made = await Task.detached(priority: .userInitiated) {
            let blocks = document.blocks
            return Loaded(reading: ReadingText(blocks: blocks, pictures: document.pictures ?? []),
                          chapters: Chapters.list(blocks))
        }.value
        guard !Task.isCancelled else { return }
        loaded = made
        if made.chapters.isEmpty && tab == .chapters { tab = .saved }
    }

    private struct SearchKey: Equatable {
        var query: String
        var ready: Bool
    }

    private func search() async {
        let wanted = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty, let blocks = loaded?.reading.blocks else {
            searched = ""
            results = []
            return
        }
        // A short rest after the last letter, so that a long word is searched for once.
        try? await Task.sleep(nanoseconds: 250_000_000)
        guard !Task.isCancelled else { return }
        let limit = Self.limit
        let found = await Task.detached(priority: .userInitiated) {
            TextSearch.find(wanted, in: blocks, limit: limit)
        }.value
        guard !Task.isCancelled else { return }
        searched = wanted
        results = found
    }

    // MARK: Going there

    private func open(_ word: Int) {
        library.setPosition(documentID, position: word)
        model.back()
    }

    // MARK: Top

    private func saveButton(_ document: Document) -> some View {
        let word = loaded.map { max(0, min(document.position, $0.reading.total - 1)) }
        let isSaved = (document.savedPlaces ?? []).contains { $0.word == word }
        return AreaButton(isSaved ? Text("Place saved") : Text("Save this place"),
                          symbol: isSaved ? "checkmark" : "bookmark", kind: .tint, fillsWidth: false) {
            guard let word, let reading = loaded?.reading else { return }
            library.savePlace(documentID, word: word, snippet: reading.snippet(at: word))
        }
        .disabled(word == nil || isSaved)
    }

    private var tabs: some View {
        WrapRow {
            ChoicePill(title: Text("Chapters"), selected: tab == .chapters) { tab = .chapters }
            ChoicePill(title: Text("Saved"), selected: tab == .saved) { tab = .saved }
            ChoicePill(title: Text("Find a word"), selected: tab == .find) { tab = .find }
        }
    }

    private func note(_ text: Text) -> some View {
        text
            .font(ChromeFont.label(.subheadline))
            .foregroundStyle(theme.mutedColor)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Chapters

    @ViewBuilder
    private func chapters(_ document: Document) -> some View {
        if let loaded {
            if loaded.chapters.isEmpty {
                note(Text("This text has no chapters."))
            } else {
                let position = document.position
                let here = position < loaded.reading.total ? Chapters.current(loaded.chapters, at: position)?.index : nil
                LazyVStack(spacing: 4) {
                    ForEach(loaded.chapters) { chapter in
                        chapterRow(chapter, all: loaded.chapters, position: position, isHere: chapter.index == here)
                    }
                }
                if model.settings.showTimeLeft {
                    note(Text("Times use your own pace. You can hide them."))
                }
            }
        } else {
            note(Text("Getting the text ready."))
        }
    }

    private func chapterRow(_ chapter: Chapter, all: [Chapter], position: Int, isHere: Bool) -> some View {
        let finished = !isHere && chapter.words.upperBound <= position
        let times = model.settings.showTimeLeft
        let detail: Text?
        if isHere {
            let left = max(0, chapter.words.upperBound - position)
            detail = times ? Text(verbatim: ReaderWords.hereAbout(minutesLeft: model.pace.minutes(for: left)))
                           : Text("You are here")
        } else if finished {
            detail = Text("Finished")
        } else if times {
            detail = Text(verbatim: ReaderWords.aboutMinutes(model.pace.minutes(for: chapter.words.count)))
        } else {
            detail = nil
        }
        return Button {
            // The chapter being read goes on where the person stopped.
            open(isHere ? position : chapter.words.lowerBound)
        } label: {
            Painted { paint in
                HStack(spacing: 14) {
                    Text(verbatim: ReaderWords.number(of: chapter, in: all).map { "\($0)" } ?? "")
                        .font(ChromeFont.serifTitle(.title2))
                        .foregroundStyle(isHere ? paint.ink : theme.mutedColor)
                        .frame(minWidth: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        (chapter.title.isEmpty ? Text("Beginning") : Text(verbatim: chapter.title))
                            .font(ChromeFont.label(.body, bold: isHere))
                            .foregroundStyle(theme.textColor)
                        if let detail {
                            detail
                                .font(ChromeFont.label(.footnote, bold: isHere))
                                .foregroundStyle(isHere ? paint.ink : theme.mutedColor)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if finished {
                        Image(systemName: "checkmark")
                            .foregroundStyle(paint.ink)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 56)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isHere ? paint.tint : Color.clear))
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(PressTintStyle(radius: 14))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isHere ? .isSelected : [])
    }

    // MARK: Saved places

    @ViewBuilder
    private func saved(_ document: Document) -> some View {
        let places = document.savedPlaces ?? []
        if places.isEmpty {
            note(Text("No saved places yet."))
        } else {
            LazyVStack(spacing: 0) {
                ForEach(places) { place in
                    savedRow(place, total: document.wordCount)
                }
            }
        }
    }

    private func savedRow(_ place: SavedPlace, total: Int) -> some View {
        VStack(spacing: 0) {
            RowStack {
                Button {
                    open(place.word)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: place.snippet)
                            .font(ChromeFont.label(.body))
                            .foregroundStyle(theme.textColor)
                            .lineLimit(3)
                        Text(verbatim: ReaderWords.percentText(ReaderWords.percent(position: place.word, total: total)))
                            .font(ChromeFont.label(.footnote))
                            .foregroundStyle(theme.mutedColor)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressTintStyle(radius: 8))
                .accessibilityElement(children: .combine)

                AreaButton("Remove", symbol: "trash", kind: .line, fillsWidth: false, compact: true) {
                    library.removePlace(documentID, place: place.id)
                }
            }
            .padding(.vertical, 8)
            HairlineRule(theme: theme)
        }
    }

    // MARK: Find a word

    @ViewBuilder
    private var find: some View {
        field
        let wanted = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !wanted.isEmpty && wanted == searched {
            note(Text(verbatim: ReaderWords.found(results.count, limited: results.count >= Self.limit)))
            LazyVStack(spacing: 0) {
                ForEach(results) { resultRow($0) }
            }
        }
    }

    private var field: some View {
        Painted { paint in
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(paint.ink)
                    .accessibilityHidden(true)
                TextField(text: $query, prompt: Text("Word to find").foregroundColor(theme.mutedColor)) {
                    Text("Find a word")
                }
                .font(ChromeFont.label(.body))
                .foregroundStyle(theme.textColor)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                if !query.isEmpty {
                    AreaButton("Clear", symbol: "xmark", kind: .plain, fillsWidth: false, compact: true) { query = "" }
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(Capsule().fill(theme.surfaceColor))
            .overlay(Capsule().strokeBorder(theme.borderColor, lineWidth: AppMetrics.outline))
        }
    }

    private func resultRow(_ result: FoundWord) -> some View {
        VStack(spacing: 0) {
            Button {
                open(result.word)
            } label: {
                // The words of the book around the match, which is bold and underlined.
                (Text(verbatim: result.before)
                    + Text(verbatim: result.match).font(ChromeFont.label(.body, bold: true)).underline()
                    + Text(verbatim: result.after))
                    .font(ChromeFont.label(.body))
                    .foregroundStyle(theme.textColor)
                    .multilineTextAlignment(.leading)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressTintStyle(radius: 8))
            HairlineRule(theme: theme)
        }
    }
}
