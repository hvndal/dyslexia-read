import Foundation
import DRCore

// The sentences of the library, the free books and the import report, and the few decisions behind them. Foundation only,
// so they can be tested without a screen. Every case is written out whole: a sentence put together from pieces cannot be
// translated.

enum LibraryWords {

    // MARK: A text

    /// The line under a title in "Your texts".
    static func readLine(position: Int, finished: Bool, progress: Double) -> String {
        if finished { return String(localized: "Finished") }
        if position <= 0 { return String(localized: "Not started") }
        return String(localized: "\(Int(percent(progress)))% read")
    }

    /// Whole percent, never 100 before the text is finished.
    static func percent(_ progress: Double) -> Int {
        min(99, max(0, Int(progress * 100)))
    }

    static func isUnderWay(position: Int, finished: Bool) -> Bool {
        position > 0 && !finished
    }

    /// The text for the card at the top: of those started and not finished, the one read last. `newestFirst` is the order
    /// the library keeps.
    static func current(_ newestFirst: [Document]) -> Document? {
        newestFirst.first { isUnderWay(position: $0.position, finished: $0.finished == true) }
    }

    /// "Chapter 3, about 6 minutes left". An empty chapter title is what stands before the first heading.
    static func chapterLine(title: String, minutes: Int) -> String {
        if title.isEmpty { return String(localized: "Beginning, about \(Int(minutes)) minutes left") }
        return String(localized: "\(title), about \(Int(minutes)) minutes left")
    }

    static func timeLeft(minutes: Int) -> String {
        String(localized: "About \(Int(minutes)) minutes left")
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

    /// Under a cover: what it is and how long it takes.
    static func kindAndMinutes(_ kind: PictureBook.Kind, minutes: Int) -> String {
        switch kind {
        case .story: return String(localized: "A story, \(Int(minutes)) min")
        case .poem: return String(localized: "A poem, \(Int(minutes)) min")
        case .nature: return String(localized: "Nature, \(Int(minutes)) min")
        case .space: return String(localized: "Space, \(Int(minutes)) min")
        case .places: return String(localized: "Places, \(Int(minutes)) min")
        case .art: return String(localized: "Art, \(Int(minutes)) min")
        }
    }

    static func minutesShort(_ minutes: Int) -> String { String(localized: "\(Int(minutes)) min") }

    static func pictures(_ count: Int) -> String { String(localized: "\(Int(count)) pictures") }

    static func aboutMinutes(_ minutes: Int) -> String { String(localized: "About \(Int(minutes)) minutes") }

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

    /// Covers side by side: three on a phone and five on an iPad, two at large text, then one.
    static func coverColumns(wide: Bool, largeText: Bool, largestText: Bool) -> Int {
        if largestText { return 1 }
        if largeText { return 2 }
        return wide ? 5 : 3
    }

    // MARK: Reading a file or a photo

    static func page(_ page: Int, of pages: Int) -> String {
        String(localized: "Page \(Int(page)) of \(Int(pages))")
    }

    static func readingPage(_ page: Int, of pages: Int) -> String {
        String(localized: "Reading page \(Int(page)) of \(Int(pages))")
    }

    static func unreadable(_ count: Int) -> String {
        String(localized: "\(Int(count)) texts could not be read. They are still on this phone.")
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

    static func startsAt(_ place: String) -> String {
        String(localized: "Starts at: \(place)")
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
    /// `landscape`: the photo is wider than high, so it may show two facing pages. The left one is read first.
    static func text(_ lines: [RecognizedLine], landscape: Bool) -> String {
        columns(lines, landscape: landscape)
            .map(paragraphs)
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    /// Two columns only when there is a clear gap down the middle and each side holds a real page.
    static func columns(_ lines: [RecognizedLine], landscape: Bool) -> [[RecognizedLine]] {
        guard landscape, lines.count >= 8 else { return [lines] }
        let left = lines.filter { $0.box.maxX <= 0.55 && $0.box.midX < 0.5 }
        let right = lines.filter { $0.box.minX >= 0.45 && $0.box.midX >= 0.5 }
        let across = lines.count - left.count - right.count
        guard left.count >= 4, right.count >= 4, across * 10 <= lines.count else { return [lines] }
        // A heading or a page number that crosses the middle stays with the side where its middle is.
        return [lines.filter { $0.box.midX < 0.5 }, lines.filter { $0.box.midX >= 0.5 }]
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
