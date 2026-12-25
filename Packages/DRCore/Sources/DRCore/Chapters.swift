import Foundation

/// One chapter of a text, for "Find your place" and "One chapter" in Study.
public struct Chapter: Equatable, Sendable, Identifiable {
    /// Place in the list, counted from 0.
    public var index: Int
    /// "" for what stands before the first heading; the app shows "Beginning".
    public var title: String
    /// From its heading to the next chapter, or to the end of the text.
    public var words: Range<Int>
    public var id: Int { index }

    public init(index: Int, title: String, words: Range<Int>) {
        self.index = index
        self.title = title
        self.words = words
    }
}

/// Finds the chapters of a text in its headings. Real books are untidy: the title of the book and "Notes" are main headings
/// too, a chapter has its number and its name in two headings, a list of contents repeats them all. So headings with no text
/// between them are read together, and the level is the highest one that really divides the text.
public enum Chapters {
    /// Fewer words than this before the first chapter are a title page, not a beginning.
    static let titlePage = 50
    /// As many words as this between a number and a name are a line under a picture.
    static let oneLine = 12
    /// Chapters longer than this on average (about two hours) are parts of a book; the chapters are one level below.
    static let longChapter = 20_000

    private struct Heading {
        var level: Int, start: Int, title: String
        /// "Chapter 1", "IV.", or "Adventure 2" in a book that has an "Adventure 3" too.
        var isNumbered: Bool
        /// "Part One".
        var isPart: Bool
        var name: String { title.lowercased() }
    }

    /// Headings with no text between them, and the words of text that follow.
    private struct Group {
        var headings: [Heading]
        var textWords = 0
        var start: Int { headings[0].start }
        var highest: Int { headings.reduce(7) { min($0, $1.level) } }
        var isPart: Bool { headings.contains(where: \.isPart) }
        var isNumbered: Bool { headings.contains(where: \.isNumbered) }
        /// What it is called apart from its number.
        var names: [String] { headings.filter { !$0.isNumbered && !$0.isPart }.map(\.name) }

        /// True when `next` still belongs to this title. A line of text may stand between "Chapter 1" and its name, or
        /// between "Part One" and "Chapter 1", for example under a picture.
        func goesOn(with next: Heading) -> Bool {
            guard textWords > 0, let last = headings.last else { return true }
            guard textWords <= Chapters.oneLine, !next.isPart else { return false }
            return last.isNumbered ? !next.isNumbered && last.title.split(separator: " ").count <= 3 : isPart
        }
    }

    /// Empty when there are fewer than two usable headings. Uses the highest level that appears at least twice, or a lower
    /// one when that level only separates the title or the notes from the rest, or whole parts. Headings that follow each
    /// other with no text between become one title ("Chapter 1. The Cyclone"). More than 50 words before the first heading
    /// become a chapter titled "".
    public static func list(_ blocks: [Block]) -> [Chapter] {
        guard let last = blocks.last else { return [] }
        let end = last.start + last.words.count
        let numberWords = numberWords(of: blocks)
        var before = 0
        var groups: [Group] = []
        for block in blocks where !block.isPicture {       // a picture between a number and a name separates nothing
            if block.heading {
                guard let heading = heading(of: block, numberWords) else { continue }
                if groups.last?.goesOn(with: heading) ?? false {
                    groups[groups.count - 1].headings.append(heading)
                } else {
                    groups.append(Group(headings: [heading]))
                }
            } else if groups.isEmpty {
                before += block.words.count
            } else {
                groups[groups.count - 1].textWords += block.words.count
            }
        }
        guard groups.count >= 2 else { return [] }

        let level = level(of: groups)
        var chosen = withoutRepeats(chapters(of: groups, level: level))
        var bookTitles = Set<String>()
        while let first = chosen.first, isTitlePage(first, among: chosen) {
            if first.headings.count <= 4 { bookTitles.formUnion(first.headings.map(\.name)) }
            chosen.removeFirst()
        }
        guard chosen.count >= 2 else { return [] }

        let firstNumber = chosen.firstIndex(where: \.isNumbered) ?? 0
        let starts = chosen.enumerated().map { start(of: $1, level: level, isFirst: $0 <= firstNumber, bookTitles) }
        var out: [Chapter] = []
        // Text words only: a title page or a list of contents made of headings is no beginning worth a line.
        let lead = before + groups.prefix { $0.start < chosen[0].start }.reduce(0) { $0 + $1.textWords }
        if lead > titlePage {
            out.append(Chapter(index: 0, title: "", words: blocks[0].start..<starts[0].word))
        }
        for (i, start) in starts.enumerated() {
            let next = i + 1 < starts.count ? starts[i + 1].word : end
            out.append(Chapter(index: out.count, title: start.title, words: start.word..<next))
        }
        return out
    }

    /// The chapter that holds `word`. Words before the first chapter (a title page) belong to the first one and numbers past
    /// the end to the last one, so a person who is reading always has a chapter. nil only for an empty list.
    public static func current(_ chapters: [Chapter], at word: Int) -> Chapter? {
        var lo = 0, hi = chapters.count - 1
        guard hi >= 0 else { return nil }
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if chapters[mid].words.lowerBound <= word { lo = mid } else { hi = mid - 1 }
        }
        return chapters[lo]
    }

    // MARK: Which level

    private static func level(of groups: [Group]) -> Int {
        let levels = Set(groups.flatMap { $0.headings.map(\.level) }).sorted()
        // The level that divides the text at least twice. When every level comes only once, all of them count.
        var best = levels.first { l in groups.reduce(0) { $0 + ($1.headings.contains { $0.level == l } ? 1 : 0) } >= 2 } ?? levels.last ?? 1
        for lower in levels where lower > best {
            let now = chapters(of: groups, level: best), deeper = chapters(of: groups, level: lower)
            guard deeper.count > now.count, isTooCoarse(now, deeper: deeper) else { continue }
            best = lower
        }
        return best
    }

    /// The groups that start a chapter, with the text of the headings below that level added to them.
    private static func chapters(of groups: [Group], level: Int) -> [Group] {
        var out: [Group] = []
        for group in groups {
            if group.highest <= level {
                out.append(group)
            } else if !out.isEmpty {
                out[out.count - 1].textWords += group.textWords
            }
        }
        return out
    }

    /// A name that comes again later and has hardly any text here stands in the contents, or on a page of its own before
    /// the chapter: then the chapter begins there.
    private static func withoutRepeats(_ chapters: [Group]) -> [Group] {
        var out: [Group] = []
        var later = Set<String>()
        for group in chapters.reversed() {
            let names = group.names, next = out.last
            if let name = names.first, later.contains(name), group.textWords <= titlePage {
                if let next, next.names == names {
                    out[out.count - 1] = Group(headings: group.headings, textWords: group.textWords + next.textWords)
                } else if next?.names.first == name {
                    out.append(group)                      // the title of the book, again above its first chapter
                }
            } else {
                out.append(group)
            }
            later.formUnion(names)
        }
        return out.reversed()
    }

    private static func isTooCoarse(_ chapters: [Group], deeper: [Group]) -> Bool {
        let total = max(1, chapters.reduce(0) { $0 + $1.textWords })
        // A title and "Notes" on the level above the chapters: one of them holds nearly the whole book.
        if let longest = chapters.max(by: { $0.textWords < $1.textWords }), longest.textWords * 4 > total * 3 {
            let next = chapters.first { $0.start > longest.start }?.start ?? .max
            return deeper.filter { $0.start >= longest.start && $0.start < next }.count > 2
        }
        // Parts of a book with chapters inside, as long as those are chapters and not short sections.
        let average = total / max(1, deeper.count)
        if average < 300 { return false }
        return total / max(1, chapters.count) > longChapter || chapters.filter(\.isPart).count * 2 > chapters.count
    }

    /// The first group is the title of the book, not a chapter: hardly any text, and either on a higher level than the
    /// chapters or much shorter than they are.
    private static func isTitlePage(_ first: Group, among chapters: [Group]) -> Bool {
        guard chapters.count > 1, first.textWords <= titlePage, !first.isPart, !first.isNumbered else { return false }
        let others = chapters.dropFirst()
        if others.allSatisfy({ $0.highest > first.highest }) { return true }
        let lengths = others.map(\.textWords).sorted()
        return first.textWords * 4 <= lengths[lengths.count / 2]
    }

    // MARK: Titles

    /// Where a chapter begins and what it is called. A few headings in a row are number and name; many in a row are a list of
    /// contents, and only the last ones belong to the chapter.
    private static func start(of group: Group, level: Int, isFirst: Bool, _ bookTitles: Set<String>) -> (word: Int, title: String) {
        var headings = group.headings[...]
        if headings.count > 4 {
            let tail = headings.suffix(3)
            let from = tail.firstIndex(where: \.isNumbered) ?? tail.lastIndex { $0.level <= level } ?? headings.endIndex - 1
            headings = headings[from...]
        } else if isFirst, let number = headings.firstIndex(where: { $0.isNumbered && $0.level <= level }),
                  !headings[..<number].contains(where: \.isPart),
                  number < headings.endIndex - 1 || headings[number].title.contains(" ") {
            headings = headings[number...]                 // the title of the book stands above "Chapter 1"
        }
        while headings.count > 1, let first = headings.first, bookTitles.contains(first.name) { headings.removeFirst() }

        var title = ""
        var parts: [String] = []
        for h in headings where !parts.contains(h.title) {
            if !title.isEmpty, h.isNumbered, h.level > level { continue }      // "I" only counts the sections inside
            parts.append(h.title)
            title += title.last.map { needsStop($0) ? ". " : " " } ?? ""
            title += h.title
        }
        return (headings.first?.start ?? 0, TextModel.shorten(title, limit: 100))
    }

    /// "Chapter 1" and "The Cyclone" are joined by a full stop, "Chapter 1:" and "Where am I?" have their own mark.
    private static func needsStop(_ last: Character) -> Bool {
        (last.isLetter || last.isNumber || SentenceRules.closers.contains(last)) && !isWide(last)
    }

    /// nil when a heading has no letter and no digit ("* * *") and names nothing.
    private static func heading(of block: Block, _ numberWords: Set<String>) -> Heading? {
        let words = block.words.filter { $0 != TextModel.pictureWord }
        guard words.contains(where: { $0.contains { $0.isLetter || $0.isNumber } }) else { return nil }
        let title = words.prefix(60).joined(separator: " "), isPart = startsWith(title, partWords)
        let isNumbered = !isPart && (isNumbered(title) || numberWord(words).map(numberWords.contains) ?? false)
        return Heading(level: block.level, start: block.start, title: title, isNumbered: isNumbered, isPart: isPart)
    }

    /// The words this book counts with, in any language: "adventure" when it has "Adventure I" and "Adventure II".
    private static func numberWords(of blocks: [Block]) -> Set<String> {
        var numbers: [String: Set<String>] = [:]
        for block in blocks where block.heading {
            if let word = numberWord(block.words) { numbers[word, default: []].insert(block.words[1]) }
        }
        return Set(numbers.filter { $0.value.count > 1 }.keys)
    }

    /// "adventure" for "Adventure II The Red-Headed League", nil when no number follows the first word.
    private static func numberWord(_ words: [String]) -> String? {
        guard words.count > 1, words[0].allSatisfy(\.isLetter), isNumber(words[1]) else { return nil }
        return words[0].lowercased()
    }

    /// Chinese and Japanese put a space, not a full stop, between "第一章" and the name.
    private static func isWide(_ c: Character) -> Bool {
        guard let v = c.unicodeScalars.first?.value else { return false }
        return (0x3000...0x30FF).contains(v) || (0x3400...0x9FFF).contains(v) || (0xFF00...0xFFEF).contains(v)
    }

    /// "Chapter 3", "Kapitel III", "IV.", "12" and "第三章".
    static func isNumbered(_ title: String) -> Bool {
        if startsWith(title, chapterWords) { return true }
        if title.hasPrefix("第") { return title.prefix(8).contains { "章回話话節节篇部".contains($0) } }
        guard let first = title.split(separator: " ").first.map(String.init), isNumber(first) else { return false }
        // "I" is a word too, so one letter stands alone or has a mark after it.
        return first.count > 1 || title.count == 1 || first.allSatisfy(\.isNumber)
    }

    /// "12", "IV." and "3:". Roman numbers in capitals only, because "vi" and "mix" are words.
    private static func isNumber(_ word: String) -> Bool {
        let bare = word.trimmingCharacters(in: CharacterSet(charactersIn: ".:,)-\u{2013}\u{2014}"))
        if !bare.isEmpty, bare.allSatisfy({ $0.isASCII && $0.isNumber }) { return bare.count <= 3 }
        return bare == bare.uppercased() && isRoman(bare.lowercased())
    }

    /// 1 to 399 in Roman numbers, written the usual way ("civil" has the letters but is none).
    private static func isRoman(_ word: String) -> Bool {
        let values: [Character: Int] = ["i": 1, "v": 5, "x": 10, "l": 50, "c": 100]
        let digits = word.compactMap { values[$0] }
        guard digits.count == word.count, (1...12).contains(digits.count) else { return false }
        var rest = 0
        for (i, d) in digits.enumerated() { rest += i + 1 < digits.count && digits[i + 1] > d ? -d : d }
        guard (1...399).contains(rest) else { return false }
        var usual = ""
        for (value, letters) in [(100, "c"), (90, "xc"), (50, "l"), (40, "xl"), (10, "x"), (9, "ix"), (5, "v"), (4, "iv"), (1, "i")] {
            while rest >= value { usual += letters; rest -= value }
        }
        return usual == word
    }

    /// True when one of `words` leads the title ("Part One", "PART I: THE OLD BUCCANEER") or ends a short one ("Zweites Buch",
    /// "2. Teil"). "Book of dreams" and "Tom plays" are names, not numbers.
    private static func startsWith(_ title: String, _ words: Set<String>) -> Bool {
        let tokens = title.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).prefix(3).map(String.init)
        guard let first = tokens.first else { return false }
        guard tokens.count > 1 else { return words.contains(first) }
        let next = tokens[1]
        if words.contains(first) {
            if namesToo.contains(first) { return next.allSatisfy(\.isNumber) || isRoman(next) }
            return !["of", "de", "der", "des", "du", "d"].contains(next)
        }
        return words.contains(next) && !namesToo.contains(next) && (tokens.count == 2 || first.allSatisfy(\.isNumber))
    }

    /// Words that number the chapters of a book, in the languages books come in most.
    private static let chapterWords: Set<String> = [
        "chapter", "kapitel", "chapitre", "capítulo", "capitulo", "capitolo", "hoofdstuk", "rozdział", "bölüm", "kapitola",
        "luku", "fejezet", "capitol", "capitolul", "poglavlje", "peatükk", "nodaļa", "skyrius", "bab", "chương",
        "глава", "розділ", "κεφάλαιο", "canto", "stave", "scene", "szene", "scène", "escena", "scena", "scen",
    ]

    /// Words for something that holds chapters.
    private static let partWords: Set<String> = [
        "part", "book", "volume", "act", "teil", "buch", "band", "akt", "partie", "livre", "tome", "acte", "parte", "libro",
        "tomo", "acto", "atto", "livro", "ato", "deel", "boek", "bedrijf", "del", "bok", "część", "księga", "tom", "kısım",
        "kitap", "часть", "книга",
    ]

    /// Words of the lists above that are also a name or an everyday word: only a number after them makes them count.
    private static let namesToo: Set<String> = ["tom", "del", "band", "act", "ato", "bab", "scene", "scen"]
}
