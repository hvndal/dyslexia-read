import Foundation

/// A picture of a book.
public struct EPUBPicture: Equatable, Sendable {
    /// The name of its file in the archive, ready for `ZipEntryReader.data(for:)`.
    public var href: String
    /// What the book says is on it, "" when it says nothing.
    public var alt: String

    public init(href: String, alt: String) {
        self.href = href
        self.alt = alt
    }
}

/// A book as it was read from an EPUB.
public struct EPUBBook: Equatable, Sendable {
    /// From the book's own metadata, otherwise its first heading, otherwise "".
    public var title: String
    public var cleanup: ImportCleanup
    /// One for each picture paragraph in `cleanup`, in reading order, also in the parts that are left out.
    public var pictures: [EPUBPicture]

    public init(title: String, cleanup: ImportCleanup, pictures: [EPUBPicture]) {
        self.title = title
        self.cleanup = cleanup
        self.pictures = pictures
    }
}

extension EPUBImporter {
    /// Reads a book in its reading order. What is not part of the text (title and copyright pages, contents, notes, publisher pages,
    /// Project Gutenberg's licence) is marked as left out and stays in `cleanup`, so it can be put back. A file of the book that
    /// cannot be read is passed over; only a book without any text is an error.
    public static func book(from zip: ZipEntryReader) throws -> EPUBBook {
        let (index, package, opfPath) = try open(zip)
        let base = directory(of: opfPath)
        func path(_ href: String) -> String { normalizePath(base + percentDecoded(stripFragment(href))) }

        var items = package.spine.compactMap { package.manifest[$0] }.filter(\.looksLikeDocument)
        if items.allSatisfy(\.isNav) { items = package.manifestOrder.compactMap { package.manifest[$0] }.filter { $0.looksLikeDocument && !$0.isNav } }
        let locked = lockedFiles(zip, index)
        let cover = coverPath(package, path)
        var texts: [(path: String, text: String)] = []
        var uses: [String: Int] = [:]
        for item in items {
            let p = path(item.href)
            guard !locked.contains(p.lowercased()), let name = index.find(p), let data = try? zip.data(for: name) else { continue }
            let text = decode(data)
            // Protected or damaged files are noise, not markup.
            guard text.utf8.contains(0x3C) || !text.unicodeScalars.prefix(2000).contains(where: { $0.value < 9 || $0.value == 0xFFFD }) else { continue }
            texts.append((p, text))
            for source in pictureSources(text) { uses[normalizePath(directory(of: p) + percentDecoded(stripFragment(source))).lowercased(), default: 0] += 1 }
        }

        var reader = ImportEPUBReader()
        for (n, file) in texts.enumerated() {
            reader.read(file.text, path: file.path) { source, attrs, hasText in
                let alt = description(attrs["alt"] ?? "")
                func instead() -> ImportEPUBReader.Picture { alt.count == 1 || (hasText && !alt.isEmpty && ImportText.words(alt) <= 2) ? .letters(alt.count == 1 ? alt : " " + alt + " ") : .none }
                let raw = source.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !raw.contains("://"), !raw.hasPrefix("data:"), !raw.hasPrefix("//") else { return instead() }
                let wanted = normalizePath(directory(of: file.path) + percentDecoded(stripFragment(raw)))
                guard let name = index.find(wanted) else { return instead() }
                // A single letter is the painted initial of a chapter: the word needs it.
                if alt.count == 1, alt.first!.isLetter { return .letters(alt) }
                if name.lowercased() == cover?.lowercased(), n < 3 { return .none }
                if isOrnament(name, attrs, alt: alt, uses: uses[wanted.lowercased()] ?? 1) { return instead() }
                return .picture(EPUBPicture(href: name, alt: alt))
            }
        }
        var book = ImportEPUBBook(reader: reader, title: collapse(package.title), creators: package.creators)
        for g in package.guide { book.declare(g.type, path(g.href), g.href.split(separator: "#", maxSplits: 1).dropFirst().first.map(String.init) ?? "") }
        for l in landmarks(package, zip, index, path) { book.declare(l.type, l.path, l.id) }
        book.toc = tableOfContents(package, zip, index, path)
        let cleanup = book.cleaned()
        guard ImportText.words(cleanup.text().replacingOccurrences(of: ImportText.picture, with: "")) > 0 else { throw EPUBError.noReadableText }

        var title = collapse(package.title)
        if title.isEmpty { title = reader.blocks.first { $0.level > 0 }?.text ?? "" }
        return EPUBBook(title: title, cleanup: cleanup, pictures: reader.pictures)
    }

    // MARK: Pictures

    private static func coverPath(_ package: Package, _ path: (String) -> String) -> String? {
        let items = package.manifestOrder.compactMap { package.manifest[$0] }
        if let i = items.first(where: { $0.properties.split(separator: " ").contains("cover-image") }) { return path(i.href) }
        return package.coverId.flatMap { package.manifest[$0] }.map { path($0.href) }
    }

    /// Sources of all pictures of a file, to count how often each is used.
    private static func pictureSources(_ xhtml: String) -> [String] {
        guard xhtml.range(of: "<im", options: .caseInsensitive) != nil || xhtml.contains(":image") else { return [] }
        return tokenize(xhtml).compactMap { t in
            guard case let .start(name, attrs, _) = t, name == "img" || name == "image" else { return nil }
            return attrs["src"] ?? attrs["href"]
        }
    }

    private static let ornamentWords: Set<String> = ["ornament", "ornaments", "decoration", "divider", "separator", "spacer", "flourish", "fleuron", "dinkus", "scenebreak", "swash",
                                                     "bullet", "blank", "filet"]
    private static let emptyWords: Set<String> = ["illustration", "image", "picture", "figure", "photo", "img", "abbildung", "bild", "imagen", "ilustracion", "immagine", "imagem", "afbeelding"]

    /// The description of a picture, "" for one that says nothing: "[Illustration]", "image12.jpg".
    static func description(_ alt: String) -> String {
        let text = ImportText.line(alt.replacingOccurrences(of: "\n", with: " "))
        let bare = BookStructure.fold(text).split(separator: " ")
        if bare.count == 1, emptyWords.contains(String(bare[0].prefix { !$0.isNumber })) { return "" }
        let lower = text.lowercased()
        return !text.contains(" ") && [".jpg", ".jpeg", ".png", ".gif", ".svg", ".webp"].contains(where: lower.hasSuffix) ? "" : text
    }

    /// Decoration a reader can do without: marked as such by the book, tiny, the same picture again and again, or a rule or a logo by name.
    static func isOrnament(_ name: String, _ attrs: [String: String], alt: String, uses: Int) -> Bool {
        let role = (attrs["role"] ?? "").lowercased()
        if role == "presentation" || role == "none" || role == "doc-pagebreak" || attrs["aria-hidden"]?.lowercased() == "true" { return true }
        func size(_ s: String?) -> Double? {
            guard let s = s?.lowercased().trimmingCharacters(in: .whitespaces), !s.contains("%") else { return nil }
            guard let v = Double(s.prefix { $0.isNumber || $0 == "." }) else { return nil }
            return s.hasSuffix("em") ? v * 16 : v
        }
        if let w = size(attrs["width"]), let h = size(attrs["height"]), w < 48, h < 48 { return true }
        if let h = size(attrs["height"]), h < 16 { return true }
        let words = ImportText.words(alt)
        if uses >= 3, words <= 3 { return true }
        // Whole words of the file name: "blanket.jpg" and "prologo.png" are pictures.
        let file = (name.split(separator: "/").last.map(String.init) ?? name).lowercased()
        let parts = file.split(whereSeparator: { !$0.isLetter }).map(String.init)
        if words <= 5, parts.contains("logo") || parts.contains("titlepage") || file.hasPrefix("title-page") || file.hasPrefix("title_page") { return true }
        return words <= 2 && (parts.contains(where: ornamentWords.contains) || zip(parts, parts.dropFirst()).contains { $0 == "scene" && $1 == "break" })
    }

    // MARK: What the book says about itself

    /// Files a copy protection has locked. Fonts are often on this list too and do not matter here.
    private static func lockedFiles(_ zip: ZipEntryReader, _ index: EntryIndex) -> Set<String> {
        guard let name = index.find("META-INF/encryption.xml"), let data = try? zip.data(for: name) else { return [] }
        return Set(tokenize(decode(data)).compactMap { t in
            guard case let .start(name, attrs, _) = t, name == "cipherreference", let uri = attrs["uri"] else { return nil }
            return normalizePath(percentDecoded(uri)).lowercased()
        })
    }

    private static func navigation(_ package: Package, _ zip: ZipEntryReader, _ index: EntryIndex, _ path: (String) -> String) -> (path: String, tokens: [Token])? {
        guard let nav = package.manifestOrder.compactMap({ package.manifest[$0] }).first(where: \.isNav) else { return nil }
        let p = path(nav.href)
        guard let name = index.find(p), let data = try? zip.data(for: name) else { return nil }
        return (p, tokenize(decode(data)))
    }

    /// EPUB 3: the `landmarks` list of the navigation file.
    private static func landmarks(_ package: Package, _ zip: ZipEntryReader, _ index: EntryIndex, _ path: (String) -> String) -> [(type: String, path: String, id: String)] {
        guard let nav = navigation(package, zip, index, path) else { return [] }
        var out: [(type: String, path: String, id: String)] = []
        var inside = false
        for t in nav.tokens {
            switch t {
            case let .start(name, attrs, _):
                if name == "nav" { inside = (attrs["type"] ?? "").lowercased().contains("landmarks") }
                if inside, name == "a", let type = attrs["type"], let href = attrs["href"] {
                    out.append((type.lowercased(), normalizePath(directory(of: nav.path) + percentDecoded(stripFragment(href))), href.split(separator: "#", maxSplits: 1).dropFirst().first.map(String.init) ?? ""))
                }
            case let .end(name): if name == "nav" { inside = false }
            case .text: break
            }
        }
        return out
    }

    /// The list of chapters: `nav` in EPUB 3, the NCX file in EPUB 2.
    private static func tableOfContents(_ package: Package, _ zip: ZipEntryReader, _ index: EntryIndex, _ path: (String) -> String) -> [ImportEPUBBook.Entry] {
        var out: [ImportEPUBBook.Entry] = []
        func add(_ label: String, _ href: String, _ from: String) {
            let l = collapse(label)
            guard !l.isEmpty, out.count < 5000 else { return }
            let file = stripFragment(href)
            out.append(.init(label: l, path: file.isEmpty ? from : normalizePath(directory(of: from) + percentDecoded(file)), id: href.split(separator: "#", maxSplits: 1).dropFirst().first.map(String.init) ?? ""))
        }
        if let nav = navigation(package, zip, index, path) {
            var inside = false, href: String?, label = ""
            for t in nav.tokens {
                switch t {
                case let .start(name, attrs, _):
                    if name == "nav" { inside = (attrs["type"] ?? "toc").lowercased().contains("toc") }
                    if inside, name == "a" { href = attrs["href"]; label = "" }
                case let .end(name):
                    if name == "a", let h = href { add(label, h, nav.path); href = nil }
                    if name == "nav" { inside = false }
                case let .text(raw): if href != nil { label += decodeEntities(raw) }
                }
            }
            if !out.isEmpty { return out }
        }
        guard let ncx = package.manifestOrder.compactMap({ package.manifest[$0] }).first(where: { $0.mediaType.lowercased() == "application/x-dtbncx+xml" || $0.href.lowercased().hasSuffix(".ncx") }),
              let name = index.find(path(ncx.href)), let data = try? zip.data(for: name) else { return [] }
        var label = "", inText = false
        for t in tokenize(decode(data)) {
            switch t {
            case let .start(name, attrs, _):
                if name == "navpoint" { label = "" }
                if name == "text" { inText = true }
                if name == "content", let source = attrs["src"] { add(label, source, path(ncx.href)); label = "" }
            case let .end(name): if name == "text" { inText = false }
            case let .text(raw): if inText { label += decodeEntities(raw) }
            }
        }
        return out
    }
}

/// A book while it is being cleaned: every block keeps its place, and one that is left out only gets a reason.
struct ImportEPUBBook {
    struct Entry { var label: String; var path: String; var id: String }

    private var blocks: [ImportEPUBBlock]
    private let elements: [ImportEPUBElement]
    private let reader: ImportEPUBReader
    private let titles: Set<String>
    private let authors: [String]
    /// What the guide or the landmarks say begins at a block.
    private var declared: [Int: Set<String>] = [:]
    var toc: [Entry] = []
    private var lastPiece = 0
    /// Where a heading stands for the last time, and the names in the list of chapters.
    private var lastHeading: [String: Int] = [:]
    private var labels: Set<String> = []

    init(reader: ImportEPUBReader, title: String, creators: [String]) {
        self.reader = reader
        blocks = reader.blocks
        elements = reader.elements
        // "Moby Dick; Or, The Whale" may stand on its page as "MOBY DICK".
        var names: Set<String> = [BookStructure.squeeze(title)]
        for mark in [":", ";", " (", " \u{2014} ", " - ", " \u{2013} ", ", or"] { if let r = title.range(of: mark) { names.insert(BookStructure.squeeze(String(title[..<r.lowerBound]))) } }
        titles = names.filter { $0.utf8.count >= 3 }
        authors = creators.map { BookStructure.squeeze($0) }.filter { $0.utf8.count >= 4 }
    }

    mutating func declare(_ type: String, _ path: String, _ id: String) {
        guard let file = reader.paths.firstIndex(where: { $0.lowercased() == path.lowercased() }) else { return }
        let at = (id.isEmpty ? nil : reader.places[.init(path: reader.paths[file], id: id)]) ?? reader.files[file]
        declared[at, default: []].formUnion(type.split(separator: " ").map(String.init))
    }

    // MARK: Steps

    mutating func cleaned() -> ImportCleanup {
        guard !blocks.isEmpty else { return ImportCleanup(parts: []) }
        markLicence()
        nameChapters()
        for i in blocks.indices where blocks[i].level > 0 { lastHeading[BookStructure.squeeze(blocks[i].text)] = i }
        labels = Set(toc.map { BookStructure.squeeze($0.label) })
        markNotes()
        let units = units()
        markFront(units)
        markBack(units)
        return finished()
    }

    private func words(_ i: Int) -> Int { blocks[i].picture >= 0 ? 0 : ImportText.words(blocks[i].text) }

    /// Running text: a paragraph with a sentence in it.
    private func isProse(_ i: Int) -> Bool {
        let n = words(i)
        return blocks[i].level == 0 && !isListOfLinks(i) && (n >= 25 || (n >= 12 && ImportText.endsSentence(blocks[i].text)))
    }

    /// "Chapter: I., II., III.": a whole list of contents in one paragraph.
    private func isListOfLinks(_ i: Int) -> Bool { blocks[i].links.count >= 5 && (blocks[i].linked * 2 >= ImportText.letters(blocks[i].text) || blocks[i].links.count * 2 >= words(i)) }

    private mutating func leaveOut<S: Sequence>(_ which: S, _ reason: LeftOutReason) where S.Element == Int {
        lastPiece += 1
        for i in which where blocks[i].reason == nil { blocks[i].reason = reason; blocks[i].piece = lastPiece }
    }

    // MARK: Project Gutenberg

    private mutating func markLicence() {
        var start: Int?, end: Int?
        func range(_ id: String) -> Range<Int>? { elements.first { $0.classes.contains(id) && $0.end > $0.first }.map { $0.first..<$0.end } }
        for i in blocks.indices where blocks[i].text.utf8.first == 0x2A {
            switch BookStructure.gutenbergMarker(blocks[i].text) {
            case .start?: if start == nil { start = i }
            case .end?: end = i
            case nil: break
            }
        }
        if start == nil, let r = range("#pg-header") { start = r.upperBound - 1 }
        if end == nil, let r = range("#pg-footer") { end = r.lowerBound }
        guard var s = start, var e = end, s < e else { return }
        if let r = range("#pg-header"), r.contains(s) { s = r.upperBound - 1 }
        if let r = range("#pg-footer"), r.contains(e) { e = r.lowerBound }
        if s + 1 < e, BookStructure.isGutenbergCredit(blocks[s + 1].text) { s += 1 }
        if e > s + 1, BookStructure.isGutenbergFarewell(blocks[e - 1].text) { e -= 1 }
        guard (s + 1..<max(s + 1, e)).contains(where: { words($0) > 0 }) else { return }
        leaveOut(0...s, .licence)
        leaveOut(e..<blocks.count, .licence)
        // What the people who typed the book say about their work.
        func note(_ i: Int) -> Range<Int>? {
            guard words(i) <= 200, BookStructure.isTranscriberNote(blocks[i].text) else { return nil }
            return i..<(words(i) <= 8 && i + 1 < e && blocks[i + 1].level == 0 && words(i + 1) <= 150 ? i + 2 : i + 1)
        }
        // From both sides, as far as the first running text.
        var i = s + 1
        while i < e { if let r = note(i) { leaveOut(r, .licence); i = r.upperBound } else if isProse(i) { break } else { i += 1 } }
        i = e - 1
        while i > s {
            if i > s + 1, let r = note(i - 1), r.contains(i) { leaveOut(r, .licence); i -= 2; continue }
            if let r = note(i) { leaveOut(r, .licence) } else if isProse(i) { break }
            i -= 1
        }
    }

    /// In a book without heading tags the list of chapters says which short lines are headings.
    private mutating func nameChapters() {
        guard toc.count >= 2, blocks.filter({ $0.level > 0 && $0.reason == nil }).count < 2 else { return }
        for entry in toc {
            guard let file = reader.paths.firstIndex(where: { $0.lowercased() == entry.path.lowercased() }) else { continue }
            let at = (entry.id.isEmpty ? nil : reader.places[.init(path: reader.paths[file], id: entry.id)]) ?? reader.files[file]
            let label = BookStructure.squeeze(entry.label)
            guard label.utf8.count >= 1 else { continue }
            for i in at..<min(at + 4, blocks.count) where blocks[i].reason == nil && blocks[i].picture < 0 && words(i) <= 20 {
                let t = BookStructure.squeeze(blocks[i].text)
                if t == label || (t.utf8.count >= 4 && (label.hasSuffix(t) || label.hasPrefix(t))) || (label.utf8.count >= 4 && t.hasSuffix(label)) { blocks[i].level = 2; break }
            }
        }
    }

    // MARK: Notes

    private static let noteKinds: Set<String> = ["footnote", "endnote", "rearnote", "note", "doc-footnote", "doc-endnote", "fn", "footnotetext", "footnote-text", "footnote_text", "notetext"]
    private static let notesKinds: Set<String> = ["footnotes", "endnotes", "rearnotes", "doc-endnotes", "doc-footnotes", "#footnotes", "#endnotes", "#notes"]

    /// A note is only left out when a mark in the text leads to it.
    private mutating func markNotes() {
        var notes: [Range<Int>] = []
        var isNote = Array(repeating: false, count: blocks.count)
        // Elements by the block they begin at, outermost first.
        var beginning: [Int: [Int]] = [:]
        for (n, e) in elements.enumerated() where e.end > e.first { beginning[e.first, default: []].append(n) }
        for b in blocks.indices where blocks[b].reason == nil {
            // A mark stands in or behind words. A row of numbers that lead to chapters has none, and what begins with its mark is a note itself.
            let marks = blocks[b].segments.reduce(0) { if case .mark = $1.role { return $0 + 1 } else { return $0 } }
            guard marks > 0 else { continue }
            let around = blocks[b].segments.reduce(0) { $1.role == .text ? $0 + ImportText.words($1.text) : $0 }
            guard around >= max(2, marks) else { continue }
            var hasWords = false
            for s in blocks[b].segments {
                if s.role == .text, ImportText.words(s.text) > 0 { hasWords = true }
                guard case let .mark(target) = s.role, hasWords, let t = place(target), t != b, t < blocks.count, blocks[t].level == 0, blocks[t].picture < 0, !isNote[b], !isNote[t] else { continue }
                let mark = ImportEPUBReader.bareMark(s.text)
                let around = (beginning[t] ?? []).map { elements[$0] }
                let typed = around.contains { !$0.kinds.union($0.classes).isDisjoint(with: Self.noteKinds) }
                let begins = ImportEPUBReader.bareMark(String(blocks[t].text.prefix(mark.count + 6)).split(separator: " ").first.map(String.init) ?? "").hasPrefix(mark)
                let back = blocks[t].links.contains { $0.path.lowercased() == reader.paths[blocks[b].file].lowercased() && $0.id != "" }
                guard typed || begins || back else { continue }
                // Its paragraphs: the list item or the box they are in, when it begins with the note.
                var range = t..<(t + 1)
                for e in around where e.end - t <= 40 && (["li", "aside", "dd"].contains(e.name) || !e.kinds.union(e.classes).isDisjoint(with: Self.noteKinds)) {
                    if (t..<e.end).allSatisfy({ blocks[$0].level == 0 }) { range = t..<max(range.upperBound, e.end) }
                }
                guard range.reduce(0, { $0 + words($1) }) <= 1500 else { continue }
                notes.append(range)
                for i in range { isNote[i] = true }
            }
        }
        guard !notes.isEmpty else { return }

        // The page they stand on together goes as a whole, with its heading.
        var whole: [Range<Int>] = []
        for e in elements where e.end > e.first && !e.kinds.union(e.classes).isDisjoint(with: Self.notesKinds) { whole.append(e.first..<e.end) }
        for i in blocks.indices where blocks[i].reason == nil && !isNote[i] && words(i) <= 6 && BookStructure.section(of: blocks[i].text) == .notes {
            var e = i + 1
            while e < blocks.count, blocks[e].file == blocks[i].file, blocks[e].level == 0 || (blocks[i].level > 0 && blocks[e].level > blocks[i].level) { e += 1 }
            whole.append(i..<e)
        }
        for r in whole {
            let all = r.reduce(0) { $0 + words($1) }, noted = r.reduce(0) { $0 + (isNote[$1] ? words($1) : 0) }
            guard noted > 0, noted * 10 >= all * 6 else { continue }
            var last = r.lowerBound
            var starts = notes.filter { r.contains($0.lowerBound) }.map(\.lowerBound).sorted()
            starts.append(r.upperBound)
            // One piece for each note. The heading goes with the first.
            for s in starts.dropFirst() { leaveOut(last..<s, .footnotes); last = s }
        }
        for r in notes where blocks[r.lowerBound].reason == nil { leaveOut(r, .footnotes) }
        // "FOOTNOTES:" with nothing left under it.
        for i in blocks.indices.dropLast() where blocks[i].reason == nil && blocks[i + 1].reason == .footnotes && words(i) <= 6 && BookStructure.section(of: blocks[i].text) == .notes {
            blocks[i].reason = .footnotes
            blocks[i].piece = blocks[i + 1].piece
        }
    }

    private func place(_ t: ImportEPUBBlock.Target) -> Int? { reader.places[t] }

    // MARK: Units

    /// A stretch of one file from a heading to the next one.
    private struct Unit { var range: Range<Int>; var kinds: Set<String> }

    private func units() -> [Unit] {
        var starts: [Int] = []
        for i in blocks.indices {
            let newFile = i == 0 || blocks[i].file != blocks[i - 1].file
            // The number and the name of a chapter are two headings of one unit.
            let isStart = blocks[i].level > 0 && !(i > 0 && blocks[i - 1].level > 0) || isContentsName(i)
            if newFile || isStart || declared[i] != nil || (i > 0 && (blocks[i].reason == .licence) != (blocks[i - 1].reason == .licence)) { starts.append(i) }
        }
        starts.append(blocks.count)
        // What covers a unit as a whole says what it is.
        var typed = elements.filter { !$0.kinds.isEmpty && $0.end > $0.first }
        typed.sort { $0.first < $1.first }
        return zip(starts, starts.dropFirst()).map { a, b in
            var kinds: Set<String> = []
            for e in typed { if e.first > a { break }; if e.end >= b { kinds.formUnion(e.kinds.map { $0.hasPrefix("doc-") ? String($0.dropFirst(4)) : $0 }) } }
            // The guide points at the beginning of a page.
            for i in a..<b { if let d = declared[i], i == a || blocks[i].file == blocks[a].file { kinds.formUnion(d) } }
            return Unit(range: a..<b, kinds: kinds)
        }
    }

    /// The line over a list of contents, which often follows the title without being a heading.
    private func isContentsName(_ i: Int) -> Bool {
        guard blocks[i].picture < 0, blocks[i].links.isEmpty, blocks[i].text.utf8.count <= 80, let s = BookStructure.section(of: blocks[i].text) else { return false }
        return s == .contents || s == .contentsOrIndex
    }

    private func isOpen(_ u: Unit) -> Bool { u.range.contains { blocks[$0].reason == nil } }
    private func list(_ u: Unit) -> [Int] { u.range.filter { blocks[$0].reason == nil } }
    private func text(_ l: [Int]) -> String { l.filter { blocks[$0].picture < 0 }.map { blocks[$0].text }.joined(separator: "\n") }
    private func heading(_ l: [Int]) -> String? { l.first(where: { blocks[$0].picture < 0 }).flatMap { blocks[$0].level > 0 || words($0) <= 8 ? blocks[$0].text : nil } }
    private func proseWords(_ l: [Int]) -> Int { l.reduce(0) { $0 + (isProse($1) ? words($1) : 0) } }

    /// Lines that lead to other places of the book, or repeat its headings. The list ends with the last of them: what stands behind it
    /// may be the text already.
    private func contentsShare(_ l: [Int]) -> (entries: Int, lines: Int, prose: Int, last: Int) {
        var n = 0, lines = 0, prose = 0, last = -1
        var others = 0, otherProse = 0
        func entry(_ i: Int, _ count: Int) {
            n += count
            lines += others + count
            prose += otherProse
            (others, otherProse, last) = (0, 0, i)
        }
        for i in l where blocks[i].picture < 0 && words(i) > 0 {
            if isListOfLinks(i) { entry(i, blocks[i].links.count); continue }
            let t = BookStructure.squeeze(blocks[i].text)
            let leads = words(i) <= 40 && blocks[i].links.contains { place($0) != nil || reader.paths.contains($0.path) }
                && (blocks[i].linked * 2 >= ImportText.letters(blocks[i].text) || words(i) <= 16)
            if leads || (t.utf8.count >= 2 && words(i) <= 40 && ((lastHeading[t] ?? 0) > (l.last ?? 0) || labels.contains(t))) || BookStructure.entryEnd(blocks[i].text)?.leader == true {
                entry(i, 1)
            } else {
                others += 1
                if isProse(i) { otherProse += words(i) }
            }
        }
        return (n, lines, prose, last)
    }

    private mutating func leaveOutContents(_ l: [Int]) {
        let last = contentsShare(l).last
        leaveOut(l.filter { $0 <= last }, .contents)
    }

    /// Why a unit in front of or behind the text can be left out. Two signs each: what the page says it is, and what is on it.
    private func reason(_ u: Unit, front: Bool) -> LeftOutReason? {
        let l = list(u)
        guard !l.isEmpty else { return nil }
        let t = text(l), n = ImportText.words(t)
        let name = heading(l).flatMap { BookStructure.section(of: $0) }
        let signs = BookStructure.copyrightSigns(t)
        func has(_ kinds: String...) -> Bool { !u.kinds.isDisjoint(with: kinds) }
        if n == 0 { return has("cover", "titlepage", "title-page", "halftitlepage") ? .titlePage : nil }

        if has("titlepage", "title-page", "halftitlepage", "halftitle"), n <= 160, proseWords(l) <= 60 { return .titlePage }
        if n <= 1100 {
            if has("copyright-page", "imprint", "colophon", "imprimatur", "copyright"), signs.strong + signs.weak > 0 || name == .copyright || n <= 260 { return .copyrightPage }
            var plain = 0
            for i in l where isProse(i) { let s = BookStructure.copyrightSigns(blocks[i].text); if s.strong + s.weak == 0 { plain += words(i) } }
            if signs.isCopyrightPage, plain <= 80 { return .copyrightPage }
            if name == .copyright, signs.strong > 0, plain <= 260 { return .copyrightPage }
        }
        let share = contentsShare(l)
        if has("toc", "loi", "lot", "lov") || name == .contents || name == .contentsOrIndex {
            // The heading is one of the lines.
            if share.entries >= (has("toc") ? 1 : 2), share.entries * 10 >= (share.lines - 1) * 6, share.prose <= 60 { return .contents }
        }
        if front, share.entries >= 5, share.entries * 10 >= share.lines * 8, share.prose == 0 { return .contents }
        if name == .alsoBy, n <= 700, proseWords(l) <= 60 || signs.strong + signs.weak > 0 { return .publisherPages }
        if front { return nil }
        if name == .aboutAuthor, n <= 900 { return .publisherPages }
        let paragraphs = l.filter { blocks[$0].level == 0 && blocks[$0].picture < 0 && words($0) >= 2 }
        if has("index") || name == .index || name == .contentsOrIndex, paragraphs.count >= 8 {
            let hits = paragraphs.filter { BookStructure.isIndexLine(blocks[$0].text) || blocks[$0].linked > 0 || !blocks[$0].links.isEmpty }.count
            if hits * 100 >= paragraphs.count * 45 { return .index }
        }
        if has("bibliography") || name == .references, paragraphs.count >= 2 {
            let hits = paragraphs.filter { BookStructure.referenceSigns(blocks[$0].text) >= 2 || BookStructure.hasEntryYear(blocks[$0].text) }.count
            if hits * 10 >= paragraphs.count * 5 { return .references }
        }
        if has("footnotes", "endnotes", "rearnotes"), name == .notes, n > 0 { return .footnotes }
        return nil
    }

    private mutating func markFront(_ units: [Unit]) {
        var k = 0, prose = 0
        while k < units.count {
            let u = units[k]
            defer { k += 1 }
            guard isOpen(u) else { continue }
            if let r = reason(u, front: true) {
                if r == .contents { leaveOutContents(list(u)) } else { leaveOut(list(u), r) }
                continue
            }
            // The half title: a page with nothing but the name of the book.
            let l = list(u), file = blocks[u.range.lowerBound].file
            if !(u.range.upperBound < blocks.count && blocks[u.range.upperBound].file == file) && !(u.range.lowerBound > 0 && blocks[u.range.lowerBound - 1].file == file),
               l.contains(where: { words($0) > 0 }), l.allSatisfy({ words($0) == 0 ? blocks[$0].picture < 0 : isTitle($0) || isAuthor($0) }), l.contains(where: isTitle) {
                leaveOut(l, .titlePage)
                continue
            }
            prose += proseWords(l)
            if prose >= 90 || proseWords(l) >= 60 || list(u).contains(where: { blocks[$0].level > 0 && BookStructure.isChapterHeading(blocks[$0].text) && isFollowedByText($0) }) { break }
        }
        let limit = units[..<min(k, units.count)].last?.range.upperBound ?? 0
        markTitle(limit)
        // A few lines in front of the title page are no text either.
        if let title = blocks[..<limit].firstIndex(where: { $0.reason == .titlePage || $0.reason == .copyrightPage }) {
            let before = (0..<title).filter { blocks[$0].reason == nil }
            if before.reduce(0, { $0 + words($1) }) <= 60, before.allSatisfy({ blocks[$0].picture < 0 && !isProse($0) && !BookStructure.isDedication([blocks[$0].text]) }) { leaveOut(before, .titlePage) }
        }
        // The list of contents may stand behind a preface.
        while k < min(units.count, 40) {
            let u = units[k], l = list(u)
            k += 1
            if l.contains(where: { blocks[$0].level > 0 && BookStructure.isChapterHeading(blocks[$0].text) && isFollowedByText($0) }) { break }
            if !l.isEmpty, isContentsName(u.range.lowerBound), reason(u, front: true) == .contents { leaveOutContents(l) }
        }
    }

    private func isTitle(_ i: Int) -> Bool {
        let flat = BookStructure.squeeze(blocks[i].text)
        return titles.contains(flat) || titles.contains { $0.utf8.count >= 6 && flat.hasPrefix($0) && flat.utf8.count <= $0.utf8.count + 60 }
    }

    private func isAuthor(_ i: Int) -> Bool {
        let flat = BookStructure.squeeze(blocks[i].text)
        return words(i) <= 16 && authors.contains { flat.contains($0) || ($0.utf8.count >= 8 && flat.utf8.count >= 6 && $0.contains(flat)) }
    }

    private func isFollowedByText(_ i: Int) -> Bool {
        var k = i + 1
        while k < blocks.count, k < i + 6 { if isProse(k) { return true }; if blocks[k].level > 0, words(k) > 0, k > i + 2 { return false }; k += 1 }
        return false
    }

    /// Title, author, publisher and edition in front of the text, in a book that does not say where its title page is.
    private mutating func markTitle(_ limit: Int) {
        var i = 0
        while i < limit {
            guard blocks[i].reason == nil else { i += 1; continue }
            // Lines up to the first one that is something else.
            var e = i, n = 0
            var hasTitle = false, hasAuthor = false, other: [String] = [], last = i - 1
            while e < min(limit, i + 30), blocks[e].reason == nil {
                let b = blocks[e]
                if b.picture >= 0 { e += 1; continue }
                let t = b.text, w = words(e)
                if isProse(e) || w > 30 || BookStructure.isChapterHeading(t) { break }
                if let s = BookStructure.section(of: t), s != .contentsOrIndex { break }
                let isTitle = isTitle(e), isAuthor = isAuthor(e)
                let sign = BookStructure.titlePageSigns(["", t]) > 0 || BookStructure.copyrightSigns(t).strong > 0 || (hasTitle && BookStructure.isTitlePageCredit(t))
                // A dedication, or the first short sentences of a story.
                if !isTitle, !isAuthor, !sign, BookStructure.isDedication([t]) || (w >= 3 && ImportText.endsSentence(t) && t.split(separator: " ").contains { $0.count > 3 && $0.first!.isLowercase }) { break }
                n += w
                if n > 140 { break }
                if isTitle { hasTitle = true } else if isAuthor { hasAuthor = true } else if sign { other.append(t) }
                if isTitle || isAuthor || sign { last = e }
                e += 1
            }
            if last >= i, hasTitle && (hasAuthor || !other.isEmpty) || (hasAuthor && BookStructure.titlePageSigns([""] + other) >= 2) {
                // A picture under the title belongs to the page, one in front of the text does not.
                leaveOut(i...last, .titlePage)
            }
            i = max(e, i + 1)
        }
    }

    private mutating func markBack(_ units: [Unit]) {
        var last: LeftOutReason?, thanks: Unit?
        for u in units.reversed() {
            guard isOpen(u) else { continue }
            let l = list(u)
            // Never the only text of the book, and never in front of it.
            guard blocks[..<u.range.lowerBound].contains(where: { $0.reason == nil && $0.level == 0 && $0.picture < 0 }) else { break }
            if let r = reason(u, front: false) {
                if r == .contents { leaveOutContents(l) } else { leaveOut(l, r) }
                last = r
                if let t = thanks { leaveOut(list(t), .publisherPages); thanks = nil }
                continue
            }
            if heading(l).flatMap({ BookStructure.section(of: $0) }) == .acknowledgements, proseWords(l) <= 600 {
                // Thanks are read, unless they stand among the publisher's pages at the very end.
                if last != nil, last != .footnotes, last != .licence { leaveOut(l, .publisherPages) } else if thanks == nil { thanks = u }
                continue
            }
            if proseWords(l) >= 40 || l.contains(where: { blocks[$0].level > 0 }) || l.reduce(0, { $0 + words($1) }) >= 60 { break }
        }
    }

    // MARK: Output

    /// One paragraph as pieces of text, marks and page numbers. The rest of a word behind a mark goes to the piece in front of it.
    private func pieces(_ i: Int) -> [ImportPiece] {
        let b = blocks[i]
        func dressed(_ s: String) -> String { b.level > 0 ? ImportText.heading(s, level: min(b.level, 3)) : ImportText.plain(s) }
        let cuts = b.segments.map { s -> LeftOutReason? in
            switch s.role {
            case .text: return nil
            case .pageNumber: return .pageFurniture
            case let .mark(t): return place(t).flatMap { $0 < blocks.count ? blocks[$0].reason : nil } == .footnotes ? .footnotes : nil
            }
        }
        guard cuts.contains(where: { $0 != nil }) else { return [ImportPiece(text: dressed(b.text), reason: nil)] }
        var out: [ImportPiece] = []
        var open = ""
        func close() {
            let t = ImportEPUBReader.tidy(open)
            if !t.isEmpty { out.append(ImportPiece(text: t, reason: nil)) }
            open = ""
        }
        var held: [ImportPiece] = []       // marks inside a word, until the word ends
        func release() { if !held.isEmpty { close(); out += held; held = [] } }
        for (s, cut) in zip(b.segments, cuts) {
            let isGlued = open.unicodeScalars.last.map { !$0.properties.isWhitespace } ?? false
            if let cut {
                let t = ImportEPUBReader.tidy(s.text)
                guard !t.isEmpty else { continue }
                if isGlued || !held.isEmpty { held.append(ImportPiece(text: t, reason: cut)) } else { close(); out.append(ImportPiece(text: t, reason: cut)) }
                continue
            }
            var rest = Substring(s.text)
            if !held.isEmpty {
                let head = rest.prefix { !$0.isWhitespace }
                open += head
                rest = rest.dropFirst(head.count)
                if !rest.isEmpty { release() }
            }
            open += rest
        }
        release()
        close()
        if let k = out.firstIndex(where: { $0.reason == nil }) { out[k].text = dressed(out[k].text) }
        return out
    }

    private func finished() -> ImportCleanup {
        var builder = ImportPartsBuilder()
        var i = 0
        while i < blocks.count {
            guard let reason = blocks[i].reason else { builder.add(pieces(i)); i += 1; continue }
            var e = i, paragraphs: [String] = []
            while e < blocks.count, blocks[e].reason == reason, blocks[e].piece == blocks[i].piece {
                paragraphs.append(blocks[e].picture >= 0 ? ImportText.picture : blocks[e].level > 0 ? ImportText.heading(blocks[e].text, level: min(blocks[e].level, 3)) : ImportText.plain(blocks[e].text))
                e += 1
            }
            builder.leaveOut(paragraphs, reason)
            i = e
        }
        return builder.finished()
    }
}
