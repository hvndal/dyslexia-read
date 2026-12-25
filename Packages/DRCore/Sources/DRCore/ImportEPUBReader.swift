import Foundation

/// A paragraph, a heading or a picture of an EPUB on its way to the reader.
struct ImportEPUBBlock {
    /// Where a link leads.
    struct Target: Hashable { var path: String; var id: String }
    enum Role: Equatable {
        case text
        /// A link that shows only a mark: "[12]", "*".
        case mark(Target)
        /// The number of a page of the printed book.
        case pageNumber
    }
    struct Segment { var text: String; var role: Role }

    var segments: [Segment]
    /// All of it, tidy.
    var text: String
    /// 1 to 6 for a heading.
    var level = 0
    /// Number of the picture, -1 for text.
    var picture = -1
    var file: Int
    var links: [Target] = []
    /// Letters inside links that lead to another place in the book.
    var linked = 0
    var reason: LeftOutReason?
    var piece = 0
}

/// An element that holds blocks: where it begins and ends, and what it says about itself.
struct ImportEPUBElement {
    var name: String
    /// Words of `epub:type` and `role`.
    var kinds: Set<String>
    var classes: Set<String>
    var first: Int
    var end: Int
    var parent: Int
}

/// Reads the files of a book, one after the other, into blocks. Forgiving: markup that is not closed or not nested well still
/// gives its text.
struct ImportEPUBReader {
    enum Picture { case none, letters(String), picture(EPUBPicture) }

    private(set) var blocks: [ImportEPUBBlock] = []
    private(set) var elements: [ImportEPUBElement] = []
    private(set) var pictures: [EPUBPicture] = []
    /// The block an id stands in or in front of.
    private(set) var places: [ImportEPUBBlock.Target: Int] = [:]
    /// The first block of every file.
    private(set) var files: [Int] = []
    private(set) var paths: [String] = []

    private static let skipped: Set<String> = ["head", "script", "style", "noscript", "template", "audio", "video", "iframe", "object",
                                               "rt", "rp"]      // The small reading aid above Japanese words would be read twice.
    private static let pageKinds: Set<String> = ["pagebreak", "doc-pagebreak", "pagenum", "pageno", "pagenumber", "page-number", "page_number", "pagenumbers"]
    private static let noteKinds: Set<String> = ["footnote", "footnotes", "endnote", "endnotes", "rearnote", "rearnotes", "note", "doc-footnote", "doc-endnote", "doc-endnotes"]

    /// `picture` says what becomes of an `<img>`: its source, its attributes, the element it stands in, and whether the paragraph has
    /// text already.
    mutating func read(_ xhtml: String, path: String, picture: (String, [String: String], Bool) -> Picture) {
        struct Open { var name: String; var element: Int; var isBlock: Bool; var isPage: Bool; var level: Int }
        let file = files.count
        files.append(blocks.count)
        paths.append(path)
        var stack: [Open] = []
        var segments: [ImportEPUBBlock.Segment] = []
        var links: [ImportEPUBBlock.Target] = []
        var linked = 0
        var link: (target: ImportEPUBBlock.Target, from: Int, depth: Int, isNote: Bool)?
        var waiting: [EPUBPicture] = []
        var headingPicture = ""
        var skipping: String?, skipDepth = 0
        var groupLevel = 0          // level of the heading in an <hgroup>
        var hasText = false
        var inDrawing = false        // inside <svg> only a picture counts, not the words of the drawing

        func level() -> Int { stack.last(where: { $0.level > 0 })?.level ?? 0 }
        func resolve(_ href: String) -> ImportEPUBBlock.Target? {
            let raw = href.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty, !raw.contains("://"), !raw.lowercased().hasPrefix("mailto:") else { return nil }
            let parts = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            let id = parts.count > 1 ? EPUBImporter.percentDecoded(String(parts[1])) : ""
            guard !parts[0].isEmpty else { return .init(path: path, id: id) }
            return .init(path: EPUBImporter.normalizePath(EPUBImporter.directory(of: path) + EPUBImporter.percentDecoded(String(parts[0]))), id: id)
        }
        func add(_ s: String) {
            guard !s.isEmpty else { return }
            if !hasText, s.unicodeScalars.contains(where: { !$0.properties.isWhitespace }) { hasText = true }
            let isPage = stack.contains { $0.isPage }
            if let l = segments.last, l.role == (isPage ? .pageNumber : .text), link == nil || segments.count > link!.from { segments[segments.count - 1].text += s } else {
                segments.append(.init(text: s, role: isPage ? .pageNumber : .text))
            }
        }
        func closeLink() {
            guard let l = link else { return }
            link = nil
            guard l.from < segments.count else { return }
            let text = segments[l.from...].map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
            links.append(l.target)
            if Self.isMark(text) || (l.isNote && !text.isEmpty && text.count <= 8), !l.target.id.isEmpty, !segments[l.from...].contains(where: { $0.role == .pageNumber }) {
                segments.removeSubrange(l.from...)
                segments.append(.init(text: text, role: .mark(l.target)))
            } else { linked += ImportText.letters(text) }
        }
        func flush() {
            closeLink()
            defer {
                segments = []; links = []; linked = 0; hasText = false; headingPicture = ""
                for p in waiting {
                    pictures.append(p)
                    blocks.append(ImportEPUBBlock(segments: [.init(text: ImportText.picture, role: .text)], text: ImportText.picture, picture: pictures.count - 1, file: file))
                }
                waiting = []
            }
            // A number marked as a page number, unless it says something else.
            for i in segments.indices where segments[i].role == .pageNumber {
                let t = segments[i].text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty, ImportPageNumbers.whole(t[...]) == nil { segments[i].role = .text }
            }
            var l = level()
            var text = Self.tidy(segments.map(\.text).joined())
            if text.isEmpty, l > 0, !headingPicture.isEmpty {
                text = ImportText.line(headingPicture)
                segments = [.init(text: text, role: .text)]
            }
            guard !text.isEmpty else { return }
            if let group = stack.lastIndex(where: { $0.name == "hgroup" }) {
                if l > 0 { groupLevel = l } else if groupLevel > 0, stack.count > group { l = groupLevel }
            }
            // The lines of a poem or an address.
            let verse = l == 0 ? Self.verse(segments) : []
            if verse.count >= 3 {
                for (n, line) in verse.enumerated() {
                    let t = Self.tidy(line.map(\.text).joined())
                    if !t.isEmpty { blocks.append(ImportEPUBBlock(segments: line, text: t, file: file, links: n == 0 ? links : [], linked: n == 0 ? linked : 0)) }
                }
                return
            }
            blocks.append(ImportEPUBBlock(segments: segments, text: text, level: l, file: file, links: links, linked: linked))
        }
        func close(_ k: Int) {
            for o in stack[k...].reversed() where o.element >= 0 { elements[o.element].end = blocks.count }
            stack.removeSubrange(k...)
        }

        for token in EPUBImporter.tokenize(xhtml) {
            switch token {
            case let .start(name, attrs, selfClosing):
                if let s = skipping {
                    if name == s, !selfClosing { skipDepth += 1 }
                    continue
                }
                let isVoid = selfClosing || EPUBImporter.voidElements.contains(name)
                let kinds = Set(((attrs["type"] ?? "") + " " + (attrs["role"] ?? "")).lowercased().split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init))
                // The text of a note is often hidden until somebody touches its mark.
                let isHidden = attrs["hidden"] != nil && kinds.isDisjoint(with: Self.noteKinds)
                if Self.skipped.contains(name) || isHidden || (name == "nav" && !kinds.isDisjoint(with: ["landmarks", "page-list"])) {
                    if !isVoid { skipping = name; skipDepth = 1; if EPUBImporter.blockElements.contains(name) { flush() } }
                    continue
                }
                if name == "math" {
                    add(" " + (attrs["alttext"] ?? "") + " ")
                    if !isVoid { skipping = name; skipDepth = 1 }
                    continue
                }
                if name == "svg" { inDrawing = !isVoid }
                let isBlock = EPUBImporter.blockElements.contains(name) || name == "nav" || name == "hgroup" || name == "center" || name == "dir" || name == "menu"
                if isBlock {
                    flush()
                    inDrawing = false
                    // Never closed: a paragraph in a paragraph, a list item in a list item, anything in a heading.
                    if let top = stack.last, name == top.name, ["p", "li", "dt", "dd", "tr"].contains(name) { close(stack.count - 1) }
                    if let h = stack.lastIndex(where: { $0.level > 0 }), !EPUBImporter.headingElements.contains(name) || !isVoid { close(h) }
                    if name == "hgroup" { groupLevel = 0 }
                }
                for id in [attrs["id"], name == "a" ? attrs["name"] : nil].compactMap({ $0 }) where places[.init(path: path, id: id)] == nil {
                    places[.init(path: path, id: id)] = blocks.count
                }
                switch name {
                case "br": add("\u{2028}")
                case "td", "th": add(" ")
                case "img", "image":
                    guard let source = attrs["src"] ?? attrs["href"] else { break }
                    switch picture(source, attrs, hasText) {
                    case .none: break
                    case .letters(let s): add(s)
                    case .picture(let p):
                        waiting.append(p)
                        headingPicture += (headingPicture.isEmpty ? "" : " ") + p.alt
                    }
                case "a":
                    closeLink()
                    if !isVoid, let href = attrs["href"], let t = resolve(href) { link = (t, segments.count, stack.count, kinds.contains("noteref") || kinds.contains("doc-noteref")) }
                default: break
                }
                guard !isVoid else { continue }
                let classes = Set((attrs["class"] ?? "").lowercased().split(separator: " ").map(String.init))
                var element = -1
                if isBlock || name == "body" || name == "section" {
                    element = elements.count
                    let id = (attrs["id"] ?? "").lowercased()
                    elements.append(ImportEPUBElement(name: name, kinds: kinds, classes: id.isEmpty ? classes : classes.union(["#" + id]), first: blocks.count, end: blocks.count,
                                                      parent: stack.last(where: { $0.element >= 0 })?.element ?? -1))
                }
                let headingLevel = EPUBImporter.headingElements.contains(name) ? Int(String(name.last!)) ?? 0 : 0
                let isPage = !kinds.union(classes).isDisjoint(with: Self.pageKinds) || (!isBlock && classes.contains("page"))
                stack.append(Open(name: name, element: element, isBlock: isBlock, isPage: isPage && headingLevel == 0 && level() == 0, level: headingLevel))
            case let .end(name):
                if let s = skipping {
                    if name == s { skipDepth -= 1; if skipDepth == 0 { skipping = nil } }
                    continue
                }
                if name == "a" { closeLink() }
                if name == "svg" { inDrawing = false }
                guard let k = stack.lastIndex(where: { $0.name == name }) else { continue }
                // An end that belongs to nothing open here must not close half the page.
                if !stack[k].isBlock, stack[(k + 1)...].contains(where: { $0.isBlock }) { continue }
                if stack[k].isBlock { flush() }
                close(k)
            case let .text(raw):
                if skipping == nil, !inDrawing { add(EPUBImporter.decodeEntities(raw)) }
            }
        }
        flush()
        close(0)
    }

    /// One line. White space of any length is one space in a book of this kind. A line break inside Japanese, Chinese or Thai
    /// text is none.
    static func tidy(_ s: String) -> String {
        var out = String.UnicodeScalarView(), space = false, broken = false
        out.reserveCapacity(s.utf8.count)
        for u in s.unicodeScalars {
            if u == " " || u == "\n" || u == "\t" || u == "\r" || u.value == 0x2028 { space = true; if u != " " && u != "\t" { broken = true }; continue }
            if space {
                if !(broken && out.last.map { Segmentation.joinsTight($0, u) } == true) { out.append(" ") }
                space = false
                broken = false
            }
            out.append(u)
        }
        return ImportText.line(String(out))
    }

    /// Something a note is marked with, and nothing else: "12", "[12]", "(a)", "*", "Note 3".
    static func isMark(_ s: String) -> Bool {
        let bare = bareMark(s)
        guard !bare.isEmpty, bare.count <= 4 else { return false }
        if bare.allSatisfy({ $0.isASCII && $0.isNumber }) { return true }
        if bare.unicodeScalars.allSatisfy({ [0x2A, 0x2020, 0x2021, 0xA7, 0xB6, 0x2016].contains($0.value) }) { return true }
        return bare.count == 1 && bare.first!.isLetter && s.count > 1 || (BookStructure.roman(bare[...]) != nil && s.count > bare.count)
    }

    static func bareMark(_ s: String) -> String {
        s.unicodeScalars.map { u -> String in
            switch u.value {
            case 0xB9: return "1"
            case 0xB2: return "2"
            case 0xB3: return "3"
            case 0x2070, 0x2074...0x2079: return String(u.value - 0x2070)
            default: return String(u)
            }
        }.joined().trimmingCharacters(in: CharacterSet(charactersIn: " []().{}:^\u{00A0}"))
    }

    /// Lines of a paragraph with line breaks in it, when they are short enough to be a poem or an address.
    private static func verse(_ segments: [ImportEPUBBlock.Segment]) -> [[ImportEPUBBlock.Segment]] {
        guard segments.contains(where: { $0.text.contains("\u{2028}") }) else { return [] }
        var lines: [[ImportEPUBBlock.Segment]] = [[]]
        for s in segments {
            for (n, piece) in s.text.split(separator: "\u{2028}", omittingEmptySubsequences: false).enumerated() {
                if n > 0 { lines.append([]) }
                if !piece.isEmpty { lines[lines.count - 1].append(.init(text: String(piece).replacingOccurrences(of: "\n", with: " "), role: s.role)) }
            }
        }
        lines = lines.filter { l in l.contains { $0.text.unicodeScalars.contains { !$0.properties.isWhitespace } } }
        return lines.allSatisfy { $0.reduce(0) { $0 + $1.text.count } <= 90 } ? lines : []
    }
}
