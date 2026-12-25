import Foundation
import DRCore

// The sentences of the library, the free books and the import report, and the few decisions behind them. Foundation only,
// so they can be tested without a screen. Every case is written out whole: a sentence put together from pieces cannot be
// translated.

enum LibraryWords {

    // MARK: A text

    /// The line under a title in "Your texts". A text that was read to its last word is finished, also when an earlier
    /// version of the app read it: that one kept no mark for it.
    static func readLine(position: Int, finished: Bool, progress: Double) -> String {
        if finished || progress >= 1 { return String(localized: "Finished") }
        if position <= 0 { return String(localized: "Not started") }
        return String(localized: "\(Int(percent(progress)))% read")
    }

    static func readLine(_ document: Document) -> String {
        readLine(position: document.position, finished: document.finished == true, progress: document.progress)
    }

    /// Whole percent of a text that is being read: never 0 after its first page, never 100 before its end.
    static func percent(_ progress: Double) -> Int {
        min(99, max(1, Int((progress * 100).rounded())))
    }

    static func isFinished(_ document: Document) -> Bool {
        document.progress >= 1
    }

    static func isUnderWay(_ document: Document) -> Bool {
        document.position > 0 && !isFinished(document)
    }

    /// The text for the card at the top: of those started and not finished, the one read last. `newestFirst` is the order
    /// the library keeps.
    static func current(_ newestFirst: [Document]) -> Document? {
        newestFirst.first(where: isUnderWay)
    }

    /// False until something of the person's own is there. The copy of a free book does not count.
    static func hasOwnTexts(_ documents: [Document]) -> Bool {
        documents.contains { $0.catalogID == nil }
    }

    // MARK: Times

    /// From an hour on, a cover shows no time.
    private static let longForACover = 60
    /// From an hour and a half on, a time is said in whole hours: nobody can picture "about 667 minutes".
    private static let longInMinutes = 90

    /// Whole hours for a long time. Never 1, because an hour and a half already rounds to 2.
    private static func hours(_ minutes: Int) -> Int {
        Int((Double(minutes) / 60).rounded())
    }

    /// "Chapter 3, about 6 minutes left". An empty chapter title is what stands before the first heading.
    static func chapterLine(title: String, minutes: Int) -> String {
        if minutes >= longInMinutes {
            if title.isEmpty { return String(localized: "Beginning, about \(Int(hours(minutes))) hours left") }
            return String(localized: "\(title), about \(Int(hours(minutes))) hours left")
        }
        if title.isEmpty { return String(localized: "Beginning, about \(Int(minutes)) minutes left") }
        return String(localized: "\(title), about \(Int(minutes)) minutes left")
    }

    static func timeLeft(minutes: Int) -> String {
        if minutes >= longInMinutes { return String(localized: "About \(Int(hours(minutes))) hours left") }
        return String(localized: "About \(Int(minutes)) minutes left")
    }

    static func aboutMinutes(_ minutes: Int) -> String {
        if minutes >= longInMinutes { return String(localized: "About \(Int(hours(minutes))) hours") }
        return String(localized: "About \(Int(minutes)) minutes")
    }

    /// "14 min" where there is little room. A long time has the same words as everywhere else.
    static func minutesShort(_ minutes: Int) -> String {
        if minutes >= longInMinutes { return String(localized: "About \(Int(hours(minutes))) hours") }
        return String(localized: "\(Int(minutes)) min")
    }

    // MARK: Free books

    static func kind(_ kind: PictureBook.Kind) -> String {
        switch kind {
        case .story: return String(localized: "Story")
        case .poem: return String(localized: "Poem")
        case .nature: return String(localized: "Nature")
        case .space: return String(localized: "Space")
        case .places: return String(localized: "Places")
        case .art: return String(localized: "Art")
        }
    }

    /// Under a cover: what it is. The welcome says it in the same words.
    static func kindLine(_ kind: PictureBook.Kind) -> String {
        switch kind {
        case .story: return String(localized: "A story")
        case .poem: return String(localized: "A poem")
        case .nature: return String(localized: "Nature")
        case .space: return String(localized: "Space")
        case .places: return String(localized: "Places")
        case .art: return String(localized: "Art")
        }
    }

    /// Under a cover: what it is and how long it takes. A long book says only what it is.
    static func kindAndMinutes(_ kind: PictureBook.Kind, minutes: Int) -> String {
        if minutes >= longForACover { return kindLine(kind) }
        switch kind {
        case .story: return String(localized: "A story, \(Int(minutes)) min")
        case .poem: return String(localized: "A poem, \(Int(minutes)) min")
        case .nature: return String(localized: "Nature, \(Int(minutes)) min")
        case .space: return String(localized: "Space, \(Int(minutes)) min")
        case .places: return String(localized: "Places, \(Int(minutes)) min")
        case .art: return String(localized: "Art, \(Int(minutes)) min")
        }
    }

    static func pictures(_ count: Int) -> String { String(localized: "\(Int(count)) pictures") }

    /// Stories and poems whose words are as old as their pictures. Some old stories are told in new words here, and their
    /// credit says so.
    static func hasOldWords(_ book: PictureBook) -> Bool {
        switch book.kind {
        case .story, .poem: return !book.credit.contains("Words: Lagom")
        case .nature, .space, .places, .art: return false
        }
    }

    /// The four headings of the free books, in their order.
    enum Shelf: CaseIterable {
        case stories, nature, places, art

        var kinds: [PictureBook.Kind] {
            switch self {
            case .stories: return [.story, .poem]
            case .nature: return [.nature, .space]
            case .places: return [.places]
            case .art: return [.art]
            }
        }
    }

    /// How large the letters are, as far as covers side by side are concerned.
    enum LetterSize { case usual, large, larger, largest }

    /// Covers side by side: three on a phone and five on an iPad. Fewer when the letters are large, because a word that is
    /// wider than its cover would be broken in the middle. The steps fit the longest words in the titles.
    static func coverColumns(wide: Bool, letters: LetterSize) -> Int {
        switch letters {
        case .usual: return wide ? 5 : 3
        case .large: return wide ? 4 : 2
        case .larger: return 2
        case .largest: return wide ? 2 : 1
        }
    }

    /// A word of thirteen letters is wider than a third of a small phone. Its title is set a little smaller.
    static func hasVeryLongWord(_ title: String) -> Bool {
        title.split(separator: " ").contains { $0.count > 12 }
    }

    // MARK: Reading a file or a photo

    static func page(_ page: Int, of pages: Int) -> String {
        String(localized: "Page \(Int(page)) of \(Int(pages))")
    }

    static func readingPage(_ page: Int, of pages: Int) -> String {
        String(localized: "Reading page \(Int(page)) of \(Int(pages))")
    }

    static func unreadable(_ count: Int) -> String {
        String(localized: "\(Int(count)) texts could not be read. Nothing was removed from this device.")
    }

    // MARK: What was left out

    static func reasonName(_ reason: LeftOutReason) -> String {
        switch reason {
        case .pageFurniture: return String(localized: "Page headers and numbers")
        case .blankPages: return String(localized: "Blank pages")
        case .titlePage: return String(localized: "Title page")
        case .copyrightPage: return String(localized: "Copyright page")
        case .contents: return String(localized: "Contents pages")
        case .footnotes: return String(localized: "Footnotes")
        case .citationMarks: return String(localized: "Reference numbers")
        case .references: return String(localized: "List of references")
        case .index: return String(localized: "Index")
        case .publisherPages: return String(localized: "Publisher pages")
        case .licence: return String(localized: "License text")
        }
    }

    /// One example or one count under the name. `sample` is a short piece of the text itself.
    static func reasonDetail(_ reason: LeftOutReason, words: Int, sample: String) -> String {
        switch reason {
        case .pageFurniture: return String(localized: "On every page")
        case .blankPages: return String(localized: "Nothing on them")
        case .copyrightPage: return String(localized: "Year, publisher, ISBN")
        case .contents: return String(localized: "The list of chapters")
        case .citationMarks: return String(localized: "Numbers in brackets, like [12]")
        case .titlePage, .publisherPages:
            let example = sample.trimmingCharacters(in: .whitespacesAndNewlines)
            return example.isEmpty ? String(localized: "\(Int(words)) words") : example
        case .footnotes, .references, .index, .licence:
            return String(localized: "\(Int(words)) words")
        }
    }

    static func startsAt(_ title: String) -> String {
        String(localized: "Starts at: \(title)")
    }
}

// MARK: - A photographed page

/// One line of words that was found on a photo. `box` is in parts of the picture, 0 to 1, with 0 at the bottom, as the
/// text recognition on the device gives it.
struct RecognizedLine: Equatable, Sendable {
    var text: String
    var box: CGRect
}

/// Puts the lines of a photo into reading order, with a blank line between paragraphs.
enum ScanLayout {
    /// The words of each page on the photo. `landscape`: it is wider than high, so it may show two facing pages. The left
    /// one is read first, and each is a page of its own, so its page number is found and left out like any other.
    static func pages(_ lines: [RecognizedLine], landscape: Bool) -> [String] {
        let pages = landscape ? facingPages(lines) : [lines]
        return pages.map(text).filter { !$0.isEmpty }
    }

    /// Two pages only when there is a clear gap down the middle and each side holds a real page.
    private static func facingPages(_ lines: [RecognizedLine]) -> [[RecognizedLine]] {
        guard lines.count >= 8 else { return [lines] }
        let left = lines.filter { $0.box.maxX <= 0.55 && $0.box.midX < 0.5 }
        let right = lines.filter { $0.box.minX >= 0.45 && $0.box.midX >= 0.5 }
        let across = lines.count - left.count - right.count
        guard left.count >= 4, right.count >= 4, across * 10 <= lines.count else { return [lines] }
        // A heading or a page number that crosses the middle stays with the side where its middle is.
        return [lines.filter { $0.box.midX < 0.5 }, lines.filter { $0.box.midX >= 0.5 }]
    }

    private static func text(_ page: [RecognizedLine]) -> String {
        parts(page).map { columns in
            columns.map(paragraphs).reduce("") { before, column in
                before.isEmpty ? column : before + (goesOn(before, in: column) ? "\n" : "\n\n") + column
            }
        }
        .filter { !$0.isEmpty }
        .joined(separator: "\n\n")
    }

    /// The parts of a page from top to bottom, each with its columns: one, or two that are read one after the other. A line
    /// across both columns, such as a heading, stands before what is below it.
    private static func parts(_ page: [RecognizedLine]) -> [[[RecognizedLine]]] {
        var parts: [[[RecognizedLine]]] = []
        var plain: [RecognizedLine] = []
        var halves: [RecognizedLine] = []
        func closeHalves() {
            let left = halves.filter { $0.box.midX < 0.5 }
            let right = halves.filter { $0.box.midX >= 0.5 }
            if isColumn(left) && isColumn(right) {
                parts += [[plain], [left, right]]
                plain = []
            } else {
                plain += halves
            }
            halves = []
        }
        for line in page.sorted(by: { $0.box.midY > $1.box.midY }) {
            if line.box.maxX <= 0.55 || line.box.minX >= 0.45 {
                halves.append(line)
            } else {
                closeHalves()
                plain.append(line)
            }
        }
        closeHalves()
        return parts + [[plain]]
    }

    /// Enough lines, and most of them wide. A list of words with their translations has two narrow columns, and there each
    /// row belongs together.
    private static func isColumn(_ lines: [RecognizedLine]) -> Bool {
        guard lines.count >= 4 else { return false }
        let widths = lines.map { $0.box.width }.sorted()
        return widths[widths.count / 3] >= 0.25
    }

    /// True when a sentence runs on from one column to the next. A blank line there would cut it in two.
    private static func goesOn(_ before: String, in next: String) -> Bool {
        guard let last = before.last, let first = next.first else { return false }
        return first.isLowercase && !".!?:".contains(last)
    }

    private static func paragraphs(_ lines: [RecognizedLine]) -> String {
        let rows = rows(lines)
        guard !rows.isEmpty else { return "" }
        let heights = rows.map { $0.box.height }.sorted()
        let usual = heights[heights.count / 2]
        let edges = rows.map { $0.box.minX }.sorted()
        let edge = edges[edges.count / 4]
        var out = rows[0].text
        for (before, row) in zip(rows, rows.dropFirst()) {
            let gap = before.box.minY - row.box.maxY
            let indented = row.box.minX - edge > usual * 1.2 && before.box.minX - edge <= usual * 1.2
            out += (gap > usual * 0.9 || indented) ? "\n\n" : "\n"
            out += row.text
        }
        return out
    }

    /// Top to bottom; pieces that stand at the same height become one line, left to right.
    private static func rows(_ lines: [RecognizedLine]) -> [RecognizedLine] {
        var rows: [[RecognizedLine]] = []
        for line in lines.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let first = rows.last?.first, abs(first.box.midY - line.box.midY) < min(first.box.height, line.box.height) * 0.6 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { row in
            let ordered = row.sorted { $0.box.minX < $1.box.minX }
            return RecognizedLine(
                text: ordered.map(\.text).joined(separator: " "),
                box: ordered.dropFirst().reduce(ordered[0].box) { $0.union($1.box) })
        }
    }
}
