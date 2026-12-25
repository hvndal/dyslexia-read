import Foundation

/// Turns the HTML of a web page into the text of its article, for the reader (docs/CONTRACT-R3.md section 6).
/// Pure: it only reads the string it is given and never touches the network. Foundation only, no regular
/// expressions, so Linux and Apple platforms give the same answer.
///
/// What comes out is plain text in the reader's own format: `## ` before a heading (h1 to h3), one blank line between
/// paragraphs, every list item and table cell as its own paragraph, no bullets, no links, entities decoded, white
/// space collapsed.
///
/// How it works, in short:
/// 1. A forgiving byte-level scanner reads the page into a flat tree. Script, style, noscript, textarea, iframe and
///    title are raw text (their contents are never read as tags), comments are dropped, unclosed and stray tags are
///    repaired the way a browser would, and nesting is capped, so no input can crash or stall it.
/// 2. Strict pass: script, style, nav, header, footer, aside, form, iframe, svg and the like are dropped, with hidden
///    elements, dialog/banner-like roles and class or id names such as "comments", "cookie", "sidebar" or "share".
///    The content root is an `article`, `main` or `role="main"` element (the most specific one that holds most of the
///    text), else the densest block of paragraph text, scored by paragraph length and link density.
/// 3. Inside the root, link-heavy blocks, cookie and subscribe lines, "read more" and "share this" lines and similar
///    boilerplate (English and the main European languages) are dropped.
/// 4. When the strict pass leaves fewer than 40 words, a relaxed pass (no class names, roles, nav or form stripping)
///    is tried, and used only when it finds a clearly larger body of paragraph text.
public enum ArticleExtractor {
    /// Most HTML read, in UTF-8 bytes. Longer input is cut here (at a character boundary); the rest is ignored.
    public static let maxInputBytes = 5 * 1024 * 1024
    /// Fewest words an article must have. Words are counted by spaces, and every two Chinese, Japanese or Thai
    /// characters count as one word (those scripts do not use spaces).
    public static let minimumWords = 40
    /// Longest title returned. A longer one is cut at a word and ends with an ellipsis.
    public static let maxTitleCharacters = 80

    /// The article of a page: its title and its text, or nil when fewer than `minimumWords` words of article remain
    /// (a page that is only links, a login wall, a page made by scripts, a very short page).
    ///
    /// - `html`: the decoded page. The app decodes the bytes by the declared charset first.
    /// - `url`: where the page came from. Only used as a hint to take the site name out of the title; nil is fine.
    ///
    /// The title is the page's `og:title`, else its `<title>`, else the first `h1`, else the start of the text, with a
    /// trailing or leading site name ("Title | Site") taken off. At most `maxTitleCharacters` characters.
    public static func extract(html: String, url: URL? = nil) -> (title: String, text: String)? {
        guard !html.isEmpty else { return nil }
        var bytes = Array(html.utf8)
        if bytes.count > maxInputBytes { bytes = cut(bytes) }

        let page = Page(bytes: bytes)
        page.parse()

        let strict = page.extract(.strict)
        var chosen: Extraction?
        if let strict, strict.words >= minimumWords {
            chosen = strict
        } else if let relaxed = page.extract(.relaxed), relaxed.words >= minimumWords,
                  relaxed.goodChars >= relaxedMinimumChars, relaxed.words >= 2 * (strict?.words ?? 0) {
            chosen = relaxed
        }
        guard let result = chosen else { return nil }
        return (page.title(for: result, url: url), result.text)
    }

    /// Paragraph characters the relaxed pass needs before it may replace a failed strict pass (about 100 words).
    private static let relaxedMinimumChars = 600

    /// The first `maxInputBytes` bytes, ending before an unfinished UTF-8 sequence.
    private static func cut(_ bytes: [UInt8]) -> [UInt8] {
        var end = maxInputBytes
        while end > 0, bytes[end] & 0xC0 == 0x80 { end -= 1 }
        return Array(bytes[..<end])
    }
}

// MARK: - Constants

private let LT: UInt8 = 0x3C
private let GT: UInt8 = 0x3E
private let SLASH: UInt8 = 0x2F
private let BANG: UInt8 = 0x21
private let QUESTION: UInt8 = 0x3F
private let EQUALS: UInt8 = 0x3D
private let DQUOTE: UInt8 = 0x22
private let SQUOTE: UInt8 = 0x27

@inline(__always) private func isSpaceByte(_ b: UInt8) -> Bool {
    b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D || b == 0x0C
}

@inline(__always) private func isAlphaByte(_ b: UInt8) -> Bool {
    (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A)
}

private enum Limits {
    /// Open elements kept. Deeper start tags are still read, but their contents join the element at the limit.
    static let maxDepth = 400
    /// How far down the open elements an implied end tag looks. Real pages never need more.
    static let impliedScan = 32
    /// A block of paragraph text needs this many characters to count (a short line is a label, not prose).
    static let minUnitChars = 25
    /// A container needs this many characters of paragraph text to be an article at all.
    static let minContainerChars = 100
}

// MARK: - Tags

private enum Tag: UInt8, CaseIterable {
    case other = 0
    // Read for what they say about the page, never part of it.
    case html, head, body, title, meta, link, base
    // Contents are never text for the reader.
    case script, style, noscript, template, svg, math, iframe, object, embed, canvas, audio, video, select, option, optgroup
    case button, textarea, input, datalist, map, frameset, frame, noframes, applet, param, source, track, rt, rp
    // Contents are boilerplate in the strict pass.
    case nav, header, footer, aside, form, dialog
    // Blocks.
    case address, article, blockquote, caption, center, dd, details, dir, div, dl, dt, fieldset, figcaption, figure, hgroup, hr
    case li, main, menu, ol, p, pre, section, summary, table, tbody, td, tfoot, th, thead, tr, ul, legend, search, listing
    case h1, h2, h3, h4, h5, h6
    // Inline elements that need handling.
    case br, img, wbr, area, col, a, sup

    static let byName: [String: Tag] = {
        var map: [String: Tag] = [:]
        for tag in Tag.allCases where tag != .other { map[String(describing: tag)] = tag }
        return map
    }()

    var isVoid: Bool {
        switch self {
        case .br, .img, .wbr, .area, .col, .hr, .input, .meta, .link, .base, .param, .source, .track, .embed, .frame: return true
        default: return false
        }
    }

    /// Starts a new paragraph. Everything else (spans, links, emphasis, unknown elements) is part of the text around it.
    var isBlock: Bool {
        switch self {
        case .nav, .header, .footer, .aside, .form, .dialog,
             .address, .article, .blockquote, .caption, .center, .dd, .details, .dir, .div, .dl, .dt, .fieldset, .figcaption,
             .figure, .hgroup, .hr, .li, .main, .menu, .ol, .p, .pre, .section, .summary, .table, .tbody, .td, .tfoot, .th,
             .thead, .tr, .ul, .legend, .search, .listing, .h1, .h2, .h3, .h4, .h5, .h6, .body, .html:
            return true
        default:
            return false
        }
    }

    /// Dropped with everything inside, in both passes.
    var alwaysStripped: Bool {
        switch self {
        case .script, .style, .noscript, .template, .svg, .math, .iframe, .object, .embed, .canvas, .audio, .video, .select,
             .option, .optgroup, .button, .textarea, .input, .datalist, .map, .frameset, .frame, .noframes, .applet, .param,
             .source, .track, .rt, .rp, .head, .title, .meta, .link, .base:
            return true
        default:
            return false
        }
    }

    /// Dropped with everything inside, in the strict pass.
    var strictStripped: Bool {
        switch self {
        case .nav, .header, .footer, .aside, .form, .dialog: return true
        default: return false
        }
    }

    var headingLevel: Int {
        switch self {
        case .h1: return 1
        case .h2: return 2
        case .h3: return 3
        case .h4: return 4
        case .h5: return 5
        case .h6: return 6
        default: return 0
        }
    }

    /// Elements that can be the container of an article when no semantic element is found.
    var canContainArticle: Bool {
        switch self {
        case .div, .section, .article, .main, .td, .blockquote, .center, .body, .html, .other: return true
        default: return false
        }
    }

    /// A start tag of these closes an open paragraph, as in a browser.
    static let closesParagraph: Set<Tag> = [
        .address, .article, .aside, .blockquote, .center, .details, .dialog, .dir, .div, .dl, .fieldset, .figcaption, .figure,
        .footer, .header, .hgroup, .main, .menu, .nav, .ol, .p, .section, .summary, .ul, .h1, .h2, .h3, .h4, .h5, .h6, .pre,
        .form, .li, .dd, .dt, .table, .hr, .listing, .search,
    ]
}

/// Elements whose contents are never read as markup.
private let rawTextNames: Set<String> = ["script", "style", "noscript", "textarea", "title", "iframe", "noembed", "noframes", "xmp"]

// MARK: - Node table

private enum Flag {
    static let hidden: UInt16 = 1 << 0
    static let main: UInt16 = 1 << 1          // <main> or role="main"
    static let article: UInt16 = 1 << 2       // <article> or an Article item type
    static let articleBody: UInt16 = 1 << 3   // itemprop="articleBody"
    static let unlikelyRole: UInt16 = 1 << 4  // role: navigation, banner, dialog ...
    static let unlikelyName: UInt16 = 1 << 5  // class or id names a comment box, cookie banner, share bar ...
    static let layoutName: UInt16 = 1 << 6    // class or id names a sidebar-like block (only boilerplate when small)
    static let contentName: UInt16 = 1 << 7   // class or id names the content ("entry-content", "post", "story")
    static let fragmentLink: UInt16 = 1 << 8  // <a href="#...">
}

private struct Node {
    var tag: Tag
    var isText: Bool
    var parent: Int32
    var flags: UInt16 = 0
    /// Text node: the byte range of its raw text (entities not yet decoded).
    var start: Int32 = 0
    var end: Int32 = 0
    /// Text node: visible characters, and commas (a hint that it is prose).
    var chars: Int32 = 0
    var commas: Int32 = 0
}

private struct StackEntry {
    var node: Int
    var tag: Tag
    var name: String   // only for unknown elements, to match their end tags
}

/// The attributes the extractor cares about, as byte ranges into the page.
private struct Attrs {
    var cls: Range<Int>?
    var id: Range<Int>?
    var role: Range<Int>?
    var style: Range<Int>?
    var itemtype: Range<Int>?
    var itemprop: Range<Int>?
    var ariaHidden: Range<Int>?
    var property: Range<Int>?
    var name: Range<Int>?
    var content: Range<Int>?
    var hrefFirst: UInt8?
    var hasHidden = false
}

private enum Mode { case strict, relaxed }

private struct Extraction {
    var text: String
    var words: Int
    /// Characters of paragraph text in the chosen container (how substantial it is).
    var goodChars: Int
    var root: Int
    var firstHeading: String?
}

// MARK: - Page

private final class Page {
    let bytes: [UInt8]
    var nodes: [Node] = []
    var subtreeEnd: [Int32] = []

    var docTitle: String?
    var ogTitle: String?
    var siteName: String?

    private var stack: [StackEntry] = []
    private var openCount = [Int](repeating: 0, count: 256)

    init(bytes: [UInt8]) {
        self.bytes = bytes
        nodes.reserveCapacity(min(bytes.count / 12 + 16, 500_000))
    }

    // MARK: Scanner

    func parse() {
        nodes.append(Node(tag: .other, isText: false, parent: -1))   // node 0 is the whole page
        let n = bytes.count
        var i = 0
        while i < n {
            if bytes[i] != LT {
                var j = i + 1
                while j < n, bytes[j] != LT { j += 1 }
                addText(i, j)
                i = j
            } else {
                i = parseMarkup(at: i)
            }
        }
        // A node's subtree is the run of nodes after it (they were added while it was open).
        subtreeEnd = (0..<nodes.count).map { Int32($0) }
        var k = nodes.count - 1
        while k > 0 {
            let p = Int(nodes[k].parent)
            if subtreeEnd[k] > subtreeEnd[p] { subtreeEnd[p] = subtreeEnd[k] }
            k -= 1
        }
    }

    private func startsWith(_ s: StaticString, at i: Int) -> Bool {
        let count = s.utf8CodeUnitCount
        guard i + count <= bytes.count else { return false }
        let p = s.utf8Start
        for k in 0..<count where bytes[i + k] != p[k] { return false }
        return true
    }

    private func find(_ s: StaticString, from i: Int) -> Int? {
        var j = i
        let n = bytes.count
        let first = s.utf8Start[0]
        while j < n {
            guard let k = bytes[j..<n].firstIndex(of: first) else { return nil }
            if startsWith(s, at: k) { return k }
            j = k + 1
        }
        return nil
    }

    /// The index after the next ">" at or after `i` (or the end).
    private func skipPastGT(from i: Int) -> Int {
        guard i < bytes.count, let k = bytes[i...].firstIndex(of: GT) else { return bytes.count }
        return k + 1
    }

    private func lowerName(_ s: Int, _ e: Int) -> String {
        String(decoding: bytes[s..<min(e, s + 64)], as: UTF8.self).lowercased()
    }

    /// Reads whatever starts with "<" at `i` and returns where reading goes on.
    private func parseMarkup(at i: Int) -> Int {
        let n = bytes.count
        guard i + 1 < n else { addText(i, i + 1); return i + 1 }
        let c = bytes[i + 1]

        if c == BANG {
            if startsWith("--", at: i + 2) {
                if startsWith(">", at: i + 4) { return i + 5 }       // "<!-->"
                if startsWith("->", at: i + 4) { return i + 6 }      // "<!--->"
                if let e = find("-->", from: i + 4) { return e + 3 }
                return n                                              // an unfinished comment hides the rest, as in a browser
            }
            if startsWith("[CDATA[", at: i + 2) {
                if let e = find("]]>", from: i + 9) { addText(i + 9, e); return e + 3 }
            }
            return skipPastGT(from: i + 2)                            // doctype or odd comment
        }
        if c == QUESTION { return skipPastGT(from: i + 2) }

        if c == SLASH {
            guard i + 2 < n, isAlphaByte(bytes[i + 2]) else { addText(i, i + 1); return i + 1 }
            var j = i + 2
            while j < n, !isSpaceByte(bytes[j]), bytes[j] != GT, bytes[j] != SLASH { j += 1 }
            let name = lowerName(i + 2, j)
            handleEnd(name)
            return skipPastGT(from: j)
        }

        guard isAlphaByte(c) else { addText(i, i + 1); return i + 1 }
        return parseStartTag(at: i)
    }

    private func parseStartTag(at i: Int) -> Int {
        let n = bytes.count
        var j = i + 1
        while j < n, !isSpaceByte(bytes[j]), bytes[j] != GT, bytes[j] != SLASH { j += 1 }
        let name = lowerName(i + 1, j)
        var attrs = Attrs()
        var selfClosing = false

        while j < n {
            while j < n, isSpaceByte(bytes[j]) { j += 1 }
            guard j < n else { break }
            let b = bytes[j]
            if b == GT { j += 1; break }
            if b == SLASH {
                if j + 1 < n, bytes[j + 1] == GT { selfClosing = true; j += 2; break }
                j += 1
                continue
            }
            let nameStart = j
            while j < n, !isSpaceByte(bytes[j]), bytes[j] != EQUALS, bytes[j] != GT, bytes[j] != SLASH { j += 1 }
            if j == nameStart { j += 1; continue }
            let attrName = lowerName(nameStart, j)
            while j < n, isSpaceByte(bytes[j]) { j += 1 }
            var value = j..<j
            if j < n, bytes[j] == EQUALS {
                j += 1
                while j < n, isSpaceByte(bytes[j]) { j += 1 }
                if j < n, bytes[j] == DQUOTE || bytes[j] == SQUOTE {
                    let quote = bytes[j]
                    j += 1
                    let s = j
                    while j < n, bytes[j] != quote { j += 1 }
                    value = s..<j
                    if j < n { j += 1 }
                } else {
                    let s = j
                    while j < n, !isSpaceByte(bytes[j]), bytes[j] != GT { j += 1 }
                    value = s..<j
                }
            }
            record(&attrs, attrName, value)
        }

        if rawTextNames.contains(name), !selfClosing { return consumeRawText(name, from: j) }
        handleStart(Tag.byName[name] ?? .other, name, attrs, selfClosing: selfClosing)
        return j
    }

    private func record(_ a: inout Attrs, _ name: String, _ value: Range<Int>) {
        switch name {
        case "class": if a.cls == nil { a.cls = value }
        case "id": if a.id == nil { a.id = value }
        case "role": if a.role == nil { a.role = value }
        case "style": if a.style == nil { a.style = value }
        case "itemtype": if a.itemtype == nil { a.itemtype = value }
        case "itemprop": if a.itemprop == nil { a.itemprop = value }
        case "aria-hidden": if a.ariaHidden == nil { a.ariaHidden = value }
        case "property": if a.property == nil { a.property = value }
        case "name": if a.name == nil { a.name = value }
        case "content": if a.content == nil { a.content = value }
        case "href": if a.hrefFirst == nil { a.hrefFirst = value.isEmpty ? 0 : bytes[value.lowerBound] }
        case "hidden": a.hasHidden = true
        default: break
        }
    }

    /// Skips the contents of script, style and the like up to their end tag. A page's `<title>` is read on the way.
    private func consumeRawText(_ name: String, from start: Int) -> Int {
        let n = bytes.count
        let nameBytes = Array(name.utf8)
        var k = start
        while k < n {
            guard let lt = bytes[k..<n].firstIndex(of: LT) else { break }
            if lt + 1 < n, bytes[lt + 1] == SLASH, lt + 2 + nameBytes.count <= n {
                var same = true
                for (m, b) in nameBytes.enumerated() where bytes[lt + 2 + m] | 0x20 != b { same = false; break }
                let after = lt + 2 + nameBytes.count
                if same, after >= n || isSpaceByte(bytes[after]) || bytes[after] == GT || bytes[after] == SLASH {
                    if name == "title" { captureTitle(start, lt) }
                    return skipPastGT(from: after)
                }
            }
            k = lt + 1
        }
        if name == "title" { captureTitle(start, n) }
        return n
    }

    private func captureTitle(_ s: Int, _ e: Int) {
        // A title inside an inline picture is a tooltip, not the page's.
        guard docTitle == nil, openCount[Int(Tag.svg.rawValue)] == 0 else { return }
        docTitle = Text.clean(decoded(s, min(e, s + 2000)))
    }

    func decoded(_ s: Int, _ e: Int) -> String {
        var out: [UInt8] = []
        HTMLEntities.decode(bytes[s..<e], into: &out)
        return String(decoding: out, as: UTF8.self)
    }

    private func decoded(_ r: Range<Int>) -> String { decoded(r.lowerBound, r.upperBound) }

    // MARK: Tree building

    private func addText(_ s: Int, _ e: Int) {
        guard e > s else { return }
        let parent = stack.last?.node ?? 0
        var chars: Int32 = 0
        var commas: Int32 = 0
        for k in s..<e {
            let b = bytes[k]
            if isSpaceByte(b) { continue }
            if b & 0xC0 != 0x80 { chars += 1 }
            if b == 0x2C { commas += 1 }
        }
        if let last = nodes.last, last.isText, Int(last.end) == s, Int(last.parent) == parent {
            nodes[nodes.count - 1].end = Int32(e)
            nodes[nodes.count - 1].chars += chars
            nodes[nodes.count - 1].commas += commas
            return
        }
        nodes.append(Node(tag: .other, isText: true, parent: Int32(parent), start: Int32(s), end: Int32(e), chars: chars, commas: commas))
    }

    private func handleMeta(_ a: Attrs) {
        guard let content = a.content else { return }
        let key = (a.property ?? a.name).map { decoded($0).lowercased() } ?? ""
        switch key {
        case "og:title": if ogTitle == nil { ogTitle = Text.clean(decoded(content)) }
        case "og:site_name": if siteName == nil { siteName = Text.clean(decoded(content)) }
        default: break
        }
    }

    private func handleStart(_ tag: Tag, _ name: String, _ a: Attrs, selfClosing: Bool) {
        switch tag {
        case .html, .head, .body, .link, .base, .title: return
        case .meta: handleMeta(a); return
        default: break
        }
        impliedEnds(before: tag)
        let parent = stack.last?.node ?? 0
        let index = nodes.count
        nodes.append(Node(tag: tag, isText: false, parent: Int32(parent), flags: flags(for: tag, a)))
        if tag.isVoid || selfClosing || stack.count >= Limits.maxDepth { return }
        stack.append(StackEntry(node: index, tag: tag, name: tag == .other ? name : ""))
        openCount[Int(tag.rawValue)] += 1
    }

    private func handleEnd(_ name: String) {
        let tag = Tag.byName[name] ?? .other
        switch tag {
        case .html, .head, .body, .title, .meta, .link, .base: return
        case .br:
            handleStart(.br, name, Attrs(), selfClosing: false)   // "</br>" means "<br>"
            return
        default: break
        }
        if tag.isVoid { return }
        if tag != .other, openCount[Int(tag.rawValue)] == 0 { return }
        var i = stack.count - 1
        let floor = tag == .other ? max(0, stack.count - Limits.impliedScan) : 0
        while i >= floor {
            if stack[i].tag == tag, tag != .other || stack[i].name == name { popTo(i); return }
            i -= 1
        }
    }

    private func popTo(_ index: Int) {
        while stack.count > index {
            let entry = stack.removeLast()
            openCount[Int(entry.tag.rawValue)] -= 1
        }
    }

    /// The closing of elements a browser does by itself when a new start tag arrives.
    private func impliedEnds(before tag: Tag) {
        if Tag.closesParagraph.contains(tag) {
            closeNearest([.p], stopAt: [.td, .th, .caption, .table, .button, .object, .template, .svg, .math])
        }
        switch tag {
        case .li: closeNearest([.li], stopAt: [.ul, .ol, .menu, .dir, .table, .td, .th, .caption])
        case .dd, .dt: closeNearest([.dd, .dt], stopAt: [.dl, .table, .td, .th])
        case .tr: closeNearest([.tr], stopAt: [.table, .tbody, .thead, .tfoot])
        case .td, .th: closeNearest([.td, .th], stopAt: [.tr, .table])
        case .thead, .tbody, .tfoot: closeNearest([.thead, .tbody, .tfoot], stopAt: [.table])
        case .h1, .h2, .h3, .h4, .h5, .h6:
            if let top = stack.last, top.tag.headingLevel > 0 { popTo(stack.count - 1) }
        case .a: closeNearest([.a], stopAt: [.p, .div, .li, .td, .th, .tr, .table, .ul, .ol, .section, .article, .blockquote], limit: 8)
        default: break
        }
    }

    private func closeNearest(_ match: Set<Tag>, stopAt: Set<Tag>, limit: Int = Limits.impliedScan) {
        var i = stack.count - 1
        let floor = max(0, stack.count - limit)
        while i >= floor {
            let tag = stack[i].tag
            if match.contains(tag) { popTo(i); return }
            if stopAt.contains(tag) { return }
            i -= 1
        }
    }

    // MARK: Attributes to flags

    private func flags(for tag: Tag, _ a: Attrs) -> UInt16 {
        var f: UInt16 = 0
        if a.hasHidden { f |= Flag.hidden }
        if let r = a.ariaHidden, String(decoding: bytes[r], as: UTF8.self).lowercased() == "true" { f |= Flag.hidden }
        if let r = a.style, Names.styleHides(String(decoding: bytes[r], as: UTF8.self)) { f |= Flag.hidden }
        if tag == .main { f |= Flag.main }
        if tag == .article { f |= Flag.article }
        if tag == .a, a.hrefFirst == 0x23 { f |= Flag.fragmentLink }
        if let r = a.role {
            let role = String(decoding: bytes[r], as: UTF8.self).lowercased().split(separator: " ").first.map(String.init) ?? ""
            if role == "main" { f |= Flag.main } else if Names.unlikelyRoles.contains(role) { f |= Flag.unlikelyRole }
        }
        if let r = a.itemtype, Names.isArticleType(String(decoding: bytes[r], as: UTF8.self)) { f |= Flag.article }
        if let r = a.itemprop, String(decoding: bytes[r], as: UTF8.self).lowercased().contains("articlebody") { f |= Flag.articleBody }
        if a.cls != nil || a.id != nil {
            var text = ""
            if let r = a.cls { text += String(decoding: bytes[r], as: UTF8.self) }
            text += " "
            if let r = a.id { text += String(decoding: bytes[r], as: UTF8.self) }
            f |= Names.nameFlags(text)
        }
        return f
    }

    // MARK: Analysis

    /// Everything the selection needs about one pass, for every node.
    private struct Analysis {
        var rawTotal: [Int]
        var hasMain: [Bool]
        var dead: [Bool]
        var inAnchor: [Bool]
        var good: [Int]
        var score: [Double]
        var total: [Int]
        var totalLink: [Int]
    }

    /// True when the element itself (not its parents) is dropped with everything inside it.
    private func selfStripped(_ i: Int, _ mode: Mode, _ rawTotal: [Int], _ hasMain: [Bool], forWalker: Bool) -> Bool {
        let node = nodes[i]
        let tag = node.tag
        if tag.alwaysStripped || node.flags & Flag.hidden != 0 { return true }
        guard mode == .strict else { return false }
        if tag.strictStripped {
            // The walker still reads the headings of a header (the headline of an article is often in one).
            return !(forWalker && tag == .header)
        }
        if hasMain[i] { return false }
        if node.flags & (Flag.unlikelyRole | Flag.unlikelyName) != 0 { return true }
        if node.flags & Flag.layoutName != 0 {
            // A sidebar-like name on something that holds most of the page is a page layout, not a sidebar.
            return rawTotal[i] * 100 < 40 * max(1, rawTotal[0])
        }
        return false
    }

    private func analyze(_ mode: Mode) -> Analysis {
        let n = nodes.count
        var rawTotal = [Int](repeating: 0, count: n)
        var hasMain = [Bool](repeating: false, count: n)
        for i in 0..<n {
            let node = nodes[i]
            if node.isText { rawTotal[i] = Int(node.chars) }
            else if node.flags & (Flag.main | Flag.articleBody) != 0 || node.tag == .main { hasMain[i] = true }
        }
        var k = n - 1
        while k > 0 {
            let p = Int(nodes[k].parent)
            rawTotal[p] += rawTotal[k]
            if hasMain[k] { hasMain[p] = true }
            k -= 1
        }

        var dead = [Bool](repeating: false, count: n)
        var inAnchor = [Bool](repeating: false, count: n)
        if n > 1 {
            for i in 1..<n {
                let p = Int(nodes[i].parent)
                var d = dead[p]
                var a = inAnchor[p]
                if !nodes[i].isText {
                    if !d, selfStripped(i, mode, rawTotal, hasMain, forWalker: false) { d = true }
                    if nodes[i].tag == .a { a = true }
                }
                dead[i] = d
                inAnchor[i] = a
            }
        }

        // Paragraph statistics. Children come after their parent, so a reverse pass sees every child first.
        var accChars = [Int](repeating: 0, count: n)     // text of the element's own lines (not of nested blocks)
        var accLink = [Int](repeating: 0, count: n)
        var accCommas = [Int](repeating: 0, count: n)
        var total = [Int](repeating: 0, count: n)
        var totalLink = [Int](repeating: 0, count: n)
        var good = [Int](repeating: 0, count: n)
        var score = [Double](repeating: 0, count: n)

        k = n - 1
        while k >= 0 {
            defer { k -= 1 }
            if dead[k] { continue }
            let node = nodes[k]
            if node.isText {
                let p = Int(node.parent)
                let c = Int(node.chars)
                accChars[p] += c
                accCommas[p] += Int(node.commas)
                total[p] += c
                if inAnchor[k] { accLink[p] += c; totalLink[p] += c }
                continue
            }
            guard k > 0 else { break }
            let p = Int(node.parent)
            if node.tag.isBlock {
                let c = accChars[k]
                if c >= Limits.minUnitChars, accLink[k] * 2 <= c {
                    good[k] += c
                    let unit = 1.0 + Double(accCommas[k]) + Double(min(c / 100, 3))
                    score[p] += unit
                    let gp = Int(nodes[p].parent)
                    if gp >= 0 { score[gp] += unit / 2 }
                }
            } else {
                accChars[p] += accChars[k]
                accLink[p] += accLink[k]
                accCommas[p] += accCommas[k]
            }
            total[p] += total[k]
            totalLink[p] += totalLink[k]
            good[p] += good[k]
        }
        // The page itself, when its text sits directly in it.
        if !dead[0], accChars[0] >= Limits.minUnitChars, accLink[0] * 2 <= accChars[0] { good[0] += accChars[0] }

        return Analysis(rawTotal: rawTotal, hasMain: hasMain, dead: dead, inAnchor: inAnchor, good: good, score: score,
                        total: total, totalLink: totalLink)
    }

    // MARK: Choosing the container

    private func chooseRoot(_ an: Analysis) -> Int? {
        let n = nodes.count

        // Semantic containers.
        var semantic: [Int] = []
        for i in 1..<max(n, 1) where !an.dead[i] && !nodes[i].isText {
            let node = nodes[i]
            if node.tag == .article || node.tag == .main || node.flags & (Flag.main | Flag.article | Flag.articleBody) != 0 {
                if an.good[i] >= Limits.minContainerChars { semantic.append(i) }
            }
        }
        var bestSemantic: Int?
        if var best = semantic.max(by: { (an.good[$0], $0) < (an.good[$1], $1) }) {
            // Prefer the most specific container that still holds most of the text: a main that wraps one article
            // becomes that article. A container that is only an articleBody keeps its parent (the headline is there).
            while true {
                var next: Int?
                for s in semantic where s > best && Int(subtreeEnd[best]) >= s && isDescendableContainer(s) {
                    if an.good[s] * 10 >= an.good[best] * 7, next == nil || an.good[s] > an.good[next!] { next = s }
                }
                guard let step = next else { break }
                best = step
            }
            bestSemantic = best
        }

        // Densest block of paragraph text.
        var bestGeneric: Int?
        var bestScore = 0.0
        for i in 0..<n where !an.dead[i] && !nodes[i].isText && nodes[i].tag.canContainArticle {
            guard an.good[i] >= Limits.minContainerChars else { continue }
            let linkDensity = an.total[i] > 0 ? Double(an.totalLink[i]) / Double(an.total[i]) : 0
            let bonus = nodes[i].flags & Flag.contentName != 0 ? 25.0 : 0.0
            let s = (an.score[i] + bonus) * (1 - linkDensity)
            if s >= bestScore, s > 0 { bestScore = s; bestGeneric = i }
        }

        guard let sem = bestSemantic else { return bestGeneric.map { widened($0, an) } }
        guard let gen = bestGeneric else { return sem }
        // A semantic container that is only a small part of a much bigger body of text elsewhere is not the article
        // (a teaser in a sidebar). One that holds the generic block's text, or sits inside it, is kept.
        let insideGeneric = gen <= sem && Int(subtreeEnd[gen]) >= sem
        if !insideGeneric, sem != gen, Double(an.good[gen]) > 2.5 * Double(an.good[sem]) { return widened(gen, an) }
        return sem
    }

    /// The densest block is often only the body of a post ("entry-content"). When the wrapper around it ("post",
    /// "entry", "story") adds no more than a little text, the wrapper is the container, so the headline comes with it.
    private func widened(_ root: Int, _ an: Analysis) -> Int {
        var current = root
        for _ in 0..<3 {
            let p = Int(nodes[current].parent)
            guard p > 0, !an.dead[p], nodes[p].tag.canContainArticle, nodes[p].flags & Flag.contentName != 0 else { break }
            guard an.good[p] * 100 <= an.good[current] * 115 else { break }
            current = p
        }
        return current
    }

    private func isDescendableContainer(_ i: Int) -> Bool {
        let node = nodes[i]
        return node.tag == .article || node.tag == .main || node.flags & (Flag.main | Flag.article) != 0
    }

    // MARK: Extraction

    func extract(_ mode: Mode) -> Extraction? {
        let an = analyze(mode)
        guard let root = chooseRoot(an) else { return nil }
        var writer = Writer(page: self, mode: mode, rawTotal: an.rawTotal, hasMain: an.hasMain)
        writer.run(root: root)
        let blocks = writer.finish()
        guard !blocks.isEmpty else { return nil }
        let text = blocks.map { $0.heading > 0 ? "## " + $0.text : $0.text }.joined(separator: "\n\n")
        return Extraction(text: text, words: Text.wordCount(text), goodChars: an.good[root], root: root,
                          firstHeading: blocks.first(where: { $0.heading > 0 })?.text)
    }

    // MARK: Writer

    private struct OutBlock {
        var text: String
        /// 0 for a paragraph, 1 to 3 for a heading.
        var heading: Int
    }

    private struct Writer {
        let page: Page
        let mode: Mode
        let rawTotal: [Int]
        let hasMain: [Bool]

        var blocks: [OutBlock] = []
        var line: [UInt8] = []          // the paragraph being read, UTF-8, ASCII white space already collapsed
        var scratch: [UInt8] = []
        var visible = 0                 // visible characters in the paragraph
        var linkVisible = 0
        var linkDepth = 0
        var headingLevel = 0
        var headerDepth = 0
        var captionDepth = 0
        var preDepth = 0
        var cellDepth = 0
        var lastWasBreak = false

        init(page: Page, mode: Mode, rawTotal: [Int], hasMain: [Bool]) {
            self.page = page
            self.mode = mode
            self.rawTotal = rawTotal
            self.hasMain = hasMain
        }

        mutating func run(root: Int) {
            let last = Int(page.subtreeEnd[root])
            var open: [Int] = []
            var i = root + 1
            while i <= last {
                while let top = open.last, Int(page.subtreeEnd[top]) < i { exit(top); open.removeLast() }
                let node = page.nodes[i]
                if node.isText {
                    appendText(node)
                    i += 1
                    continue
                }
                if page.selfStripped(i, mode, rawTotal, hasMain, forWalker: true) {
                    i = Int(page.subtreeEnd[i]) + 1
                    continue
                }
                if node.tag == .sup, isFootnoteMark(i) {
                    i = Int(page.subtreeEnd[i]) + 1
                    continue
                }
                enter(i)
                open.append(i)
                i += 1
            }
            while let top = open.popLast() { exit(top) }
            flush()
        }

        /// A superscript that holds only a link to a note on the same page ("[1]", "a"): a reference mark, not text.
        private func isFootnoteMark(_ i: Int) -> Bool {
            let end = Int(page.subtreeEnd[i])
            guard i + 1 <= end else { return false }
            let child = page.nodes[i + 1]
            return !child.isText && child.tag == .a && child.flags & Flag.fragmentLink != 0 && Int(page.subtreeEnd[i + 1]) == end
        }

        private mutating func enter(_ i: Int) {
            let tag = page.nodes[i].tag
            switch tag {
            case .br:
                if preDepth > 0 { flush() }
                else if lastWasBreak { flush() }
                else { appendBreak(); lastWasBreak = true }
            case .a:
                linkDepth += 1
            case .header:
                flush()
                headerDepth += 1
            case .figcaption:
                flush()
                captionDepth += 1
            case .pre:
                flush()
                preDepth += 1
            case .td, .th:
                flush()
                cellDepth += 1
            case .h1, .h2, .h3, .h4, .h5, .h6:
                flush()
                headingLevel = tag.headingLevel
            default:
                if tag.isBlock { flush() }
            }
        }

        private mutating func exit(_ i: Int) {
            let tag = page.nodes[i].tag
            switch tag {
            case .a:
                linkDepth -= 1
            case .header:
                flush()
                headerDepth -= 1
            case .figcaption:
                flush()
                captionDepth -= 1
            case .pre:
                flush()
                preDepth -= 1
            case .td, .th:
                flush()
                cellDepth -= 1
            case .h1, .h2, .h3, .h4, .h5, .h6:
                flush()
                headingLevel = 0
            default:
                if tag.isBlock { flush() }
            }
        }

        private mutating func appendSpace() {
            if let last = line.last, last != 0x20 { if last == 0x0A { line[line.count - 1] = 0x20 } else { line.append(0x20) } }
        }

        /// A `<br>`: a vertical tab until `flush`, which knows the letters on both sides.
        private mutating func appendBreak() {
            guard let last = line.last else { return }
            if last == 0x20 || last == 0x0A { line[line.count - 1] = 0x0B } else { line.append(0x0B) }
        }

        private mutating func appendText(_ node: Node) {
            // In a header only headings are kept.
            if headerDepth > 0, headingLevel == 0 { return }
            scratch.removeAll(keepingCapacity: true)
            HTMLEntities.decode(page.bytes[Int(node.start)..<Int(node.end)], into: &scratch)
            for b in scratch {
                if isSpaceByte(b) {
                    if preDepth > 0, b == 0x0A { flush(); continue }
                    // A line break in the page source stays a line feed here, so `Text.normalize` can drop it between
                    // two letters of a script written without spaces.
                    let isBreak = b == 0x0A || b == 0x0D
                    if let last = line.last, last != 0x20, last != 0x0A, last != 0x0B { line.append(isBreak ? 0x0A : 0x20) }
                    else if isBreak, line.last == 0x20, !lastWasBreak { line[line.count - 1] = 0x0A }
                    continue
                }
                line.append(b)
                if b & 0xC0 != 0x80 {
                    visible += 1
                    if linkDepth > 0 { linkVisible += 1 }
                    lastWasBreak = false
                }
            }
        }

        private mutating func flush() {
            defer {
                line.removeAll(keepingCapacity: true)
                visible = 0
                linkVisible = 0
                lastWasBreak = false
            }
            guard visible > 0 else { return }
            let pieces = Text.paragraphs(String(decoding: line, as: UTF8.self))
            for piece in pieces {
                let text = Text.normalize(piece)
                guard !text.isEmpty else { continue }
                // A paragraph cut at line breaks shares its links evenly: the "mostly links" test needs one ratio.
                emit(text, link: linkVisible / pieces.count, chars: visible / pieces.count)
            }
        }

        private mutating func emit(_ text: String, link: Int, chars: Int) {
            let isHeading = (1...3).contains(headingLevel)
            let words = Text.wordCount(text)
            if !isHeading {
                let ratio = link * 100 / max(chars, 1)
                // Lines that are links and little else: menus, "related" lists, share bars.
                if ratio >= 90, words <= 40 { return }
                if ratio > 50, words <= 12 { return }
                // A caption is kept only when it says something.
                if captionDepth > 0, words < 15 { return }
                // A table cell of a word or two is data ("Calories", "280"), not something to read.
                if cellDepth > 0, words < 4 { return }
            }
            if Boilerplate.matches(text) { return }
            let level = isHeading ? headingLevel : 0
            if let last = blocks.last, last.text == text, last.heading == level { return }
            blocks.append(OutBlock(text: text, heading: level))
        }

        /// Drops headings that lead nowhere: the last block, or one followed by a heading of the same or higher rank.
        mutating func finish() -> [OutBlock] {
            var i = blocks.count - 1
            while i >= 0 {
                let b = blocks[i]
                if b.heading > 0 {
                    let next: OutBlock? = i + 1 < blocks.count ? blocks[i + 1] : nil
                    if next == nil || (next!.heading > 0 && next!.heading <= b.heading) { blocks.remove(at: i) }
                }
                i -= 1
            }
            return blocks
        }
    }

    // MARK: Title

    func title(for result: Extraction, url: URL?) -> String {
        let site = siteName ?? ""
        let inside = headline(in: result.root)
        var chosen: String?

        if let og = ogTitle, !og.isEmpty {
            chosen = Titles.withoutSite(og, site: site, url: url)
        } else if let t = docTitle, !t.isEmpty {
            var title = Titles.withoutSite(t, site: site, url: url)
            if let h1 = inside {
                // "Headline | Site Name": the headline of the article is the better title. Only the article's own h1
                // counts: an h1 elsewhere on the page is often the name of the site.
                let parts = Titles.segments(t)
                let want = Titles.fold(h1)
                if parts.count > 1, !want.isEmpty, parts.contains(where: { Titles.fold($0) == want }) { title = h1 }
            }
            chosen = title
        } else if let h1 = inside ?? headline(in: 0) {
            chosen = h1
        }
        var title = chosen ?? ""
        if title.isEmpty { title = result.firstHeading ?? "" }
        if title.isEmpty, let first = result.text.split(separator: "\n", omittingEmptySubsequences: true).first {
            title = first.hasPrefix("## ") ? String(first.dropFirst(3)) : String(first)
        }
        return Titles.shorten(Text.clean(title), limit: ArticleExtractor.maxTitleCharacters)
    }

    /// The first `h1` inside `root` (the whole page for node 0).
    private func headline(in root: Int) -> String? {
        let first = root + 1
        let end = min(Int(subtreeEnd[root]) + 1, nodes.count)
        guard first < end else { return nil }
        for i in first..<end where nodes[i].tag == .h1 && nodes[i].flags & Flag.hidden == 0 {
            let text = plainText(of: i)
            if text.count >= 3, text.count <= 200 { return text }
        }
        return nil
    }

    private func plainText(of i: Int) -> String {
        var out: [UInt8] = []
        let end = Int(subtreeEnd[i])
        var k = i + 1
        while k <= end {
            let node = nodes[k]
            if node.isText {
                HTMLEntities.decode(bytes[Int(node.start)..<Int(node.end)], into: &out)
                out.append(0x20)
            } else if node.tag.alwaysStripped || node.flags & Flag.hidden != 0 {
                k = Int(subtreeEnd[k])
            }
            k += 1
        }
        return Text.clean(String(decoding: out, as: UTF8.self))
    }
}

// MARK: - Text helpers

enum Text {
    /// One line: white space collapsed, invisible characters removed, ends trimmed.
    static func clean(_ s: String) -> String {
        normalize(s.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " "))
    }

    /// Splits at the `<br>` marks that end a paragraph (`Segmentation.breakEndsParagraph`); the others become spaces.
    static func paragraphs(_ s: String) -> [String] {
        guard s.utf8.contains(0x0B) else { return [s] }
        var out = [""]
        var previous: Unicode.Scalar?
        let v = s.unicodeScalars
        var i = v.startIndex
        while i != v.endIndex {
            let u = v[i]
            i = v.index(after: i)
            if u.value != 0x0B { out[out.count - 1].unicodeScalars.append(u); if !u.properties.isWhitespace { previous = u }; continue }
            var j = i
            while j != v.endIndex, v[j].value == 0x20 || v[j].value == 0x0A { j = v.index(after: j) }
            if j != v.endIndex, let a = previous, Segmentation.breakEndsParagraph(a, v[j]) { out.append("") } else { out[out.count - 1].append(" ") }
        }
        return out
    }

    /// Paragraph text from the page, ready for the reader.
    ///
    /// - Zero-width space, byte order mark, word joiner and soft hyphen are removed (the same ones `TextModel` removes);
    ///   zero-width joiners stay.
    /// - Other control characters are dropped.
    /// - A run of white space becomes one space. French typography is kept: a lone no-break space before `?` `!` `:`
    ///   `;` `»` or after `«` stays, and a narrow no-break space (U+202F) stays, because `TextModel` keeps those
    ///   marks in the word they belong to. Any other no-break space becomes an ordinary space.
    static func normalize(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        var run: [Unicode.Scalar] = []
        var previous: Unicode.Scalar?

        func flushRun(before next: Unicode.Scalar) {
            defer { run.removeAll(keepingCapacity: true) }
            guard !run.isEmpty, previous != nil else { return }
            if run.count == 1 {
                let only = run[0]
                if only.value == 0x202F { out.append(only); previous = only; return }
                if only.value == 0x00A0 {
                    let gluedAfter = previous?.value == 0xAB
                    let gluedBefore = [0x3F, 0x21, 0x3A, 0x3B, 0xBB].contains(next.value)
                    if gluedAfter || gluedBefore { out.append(only); previous = only; return }
                }
            }
            if run.contains("\n"), let p = previous, Segmentation.joinsTight(p, next) { return }
            out.append(" ")
            previous = " "
        }

        for u in s.unicodeScalars {
            switch u.value {
            case 0x200B, 0xFEFF, 0x2060, 0x00AD: continue
            default: break
            }
            if u.properties.isWhitespace { run.append(u); continue }
            if u.value < 0x20 || (u.value >= 0x7F && u.value <= 0x9F) { continue }
            flushRun(before: u)
            out.append(u)
            previous = u
        }
        return String(out)
    }

    /// Words by spaces, with every two characters of a script written without spaces counted as one word.
    static func wordCount(_ s: String) -> Int {
        var words = 0
        for token in s.split(whereSeparator: { $0.isWhitespace }) {
            var cjk = 0
            var other = false
            for u in token.unicodeScalars {
                if isUnspaced(u.value) { cjk += 1 } else if u.properties.isAlphabetic || u.properties.numericType != nil { other = true }
            }
            if cjk > 0 { words += (cjk + 1) / 2 } else if other { words += 1 }
        }
        return words
    }

    /// Han, kana and Thai: scripts that run words together.
    private static func isUnspaced(_ v: UInt32) -> Bool {
        (v >= 0x4E00 && v <= 0x9FFF) || (v >= 0x3400 && v <= 0x4DBF) || (v >= 0xF900 && v <= 0xFAFF) || (v >= 0x20000 && v <= 0x2FA1F)
            || (v >= 0x3040 && v <= 0x30FF) || (v >= 0x31F0 && v <= 0x31FF) || (v >= 0x0E00 && v <= 0x0EFF)
            || (v >= 0x1000 && v <= 0x109F) || (v >= 0x1780 && v <= 0x17FF)
    }
}

// MARK: - Class, id and role names

private enum Names {
    static let unlikelyRoles: Set<String> = [
        "navigation", "banner", "contentinfo", "complementary", "search", "dialog", "alertdialog", "alert", "menu", "menubar",
        "toolbar", "tablist",
    ]

    /// Boilerplate whatever else the name says.
    private static let hard: Set<String> = [
        "comment", "comments", "commentlist", "commentform", "commentbox", "disqus", "respond", "cookie", "cookies",
        "cookiebanner", "cookienotice", "cookieconsent", "cookiebar", "cookiepolicy", "gdpr", "consent", "newsletter", "popup",
        "modal", "adsbygoogle", "advert", "advertisement", "adslot", "outbrain", "taboola", "editsection", "reflist", "navbox",
        "catlinks", "printfooter", "skiplink", "sronly", "hatnote",
    ]

    /// Boilerplate unless the name also says it is the content ("share-article" is still an article).
    private static let soft: Set<String> = [
        "social", "socialshare", "share", "sharing", "sharebar", "sharebuttons", "sharetools", "subscribe", "subscription",
        "signup", "sponsor", "sponsored", "breadcrumb", "breadcrumbs", "pagination", "pager", "related", "relatedposts",
        "recommended", "masthead", "navbar", "navigation", "menu", "toolbar", "reply", "replies", "footer", "header", "toc",
        "tableofcontents", "infobox", "references", "ad", "ads", "advertising", "promoted", "readmore", "skip",
    ]

    /// Boilerplate only when small: a page layout is often called "with-sidebar".
    private static let layout: Set<String> = ["sidebar", "widget", "widgets", "promo", "trending", "popular", "banner"]

    /// Names that say "this is the content".
    private static let content: Set<String> = [
        "article", "articlebody", "story", "storybody", "content", "main", "entry", "post", "hentry", "prose", "mainbody",
        "postbody", "entrycontent", "articlecontent", "postcontent",
    ]

    static func nameFlags(_ classAndId: String) -> UInt16 {
        var tokens: [String] = []
        var current = ""
        for ch in classAndId.lowercased() {
            if ch.isLetter || ch.isNumber { current.append(ch) } else if !current.isEmpty { tokens.append(current); current = "" }
        }
        if !current.isEmpty { tokens.append(current) }
        guard !tokens.isEmpty else { return 0 }

        let isContent = tokens.contains { content.contains($0) }
        var f: UInt16 = isContent ? Flag.contentName : 0
        if tokens.contains(where: { hard.contains($0) }) { return f | Flag.unlikelyName }
        if !isContent, tokens.contains(where: { soft.contains($0) }) { return f | Flag.unlikelyName }
        if !isContent, tokens.contains(where: { layout.contains($0) }) { f |= Flag.layoutName }
        return f
    }

    static func styleHides(_ style: String) -> Bool {
        let compact = style.lowercased().filter { !$0.isWhitespace }
        return compact.contains("display:none") || compact.contains("visibility:hidden")
    }

    static func isArticleType(_ itemtype: String) -> Bool {
        let t = itemtype.lowercased()
        for name in ["/article", "/newsarticle", "/blogposting", "/techarticle", "/scholarlyarticle", "/report"] where t.hasSuffix(name) {
            return true
        }
        return false
    }
}

// MARK: - Boilerplate lines

private enum Boilerplate {
    /// True for a line that is page furniture: a cookie notice, a "subscribe" or "share this" line, "read more",
    /// "related articles", a comment prompt, a copyright line. Only short lines are judged; a long paragraph that
    /// happens to mention a newsletter is prose.
    static func matches(_ text: String) -> Bool {
        let key = fold(text)
        guard !key.isEmpty else { return false }
        let words = key.split(separator: " ").map(String.init)
        guard words.count <= 60 else { return false }
        if exact.contains(key) { return true }
        if isReadingTime(words) { return true }
        if words.count <= 30, key.hasPrefix("\u{00A9}") || key.hasPrefix("copyright") || key.hasPrefix("(c) ") { return true }

        let padded = " " + key + " "
        var seen = Set<String>()
        for w in words {
            guard seen.insert(w).inserted, let list = byTrigger[w] else { continue }
            for rule in list where words.count <= rule.maxWords && padded.contains(" " + rule.phrase + " ") { return true }
        }
        // Cookie and tracking notices, in any of the main languages.
        if words.count <= 60, words.contains(where: { cookieWords.contains($0) }), words.contains(where: { consentWords.contains($0) }) {
            return true
        }
        return false
    }

    /// Lower case, curly quotes straightened, everything but letters, numbers and apostrophes turned into spaces.
    static func fold(_ s: String) -> String {
        var out = ""
        var pendingSpace = false
        for ch in s.lowercased() {
            if ch == "\u{2019}" || ch == "\u{2018}" || ch == "'" {
                if pendingSpace, !out.isEmpty { out.append(" ") }
                pendingSpace = false
                out.append("'")
            } else if ch.isLetter || ch.isNumber || ch == "\u{00A9}" {
                if pendingSpace, !out.isEmpty { out.append(" ") }
                pendingSpace = false
                out.append(ch)
            } else {
                pendingSpace = true
            }
        }
        return out
    }

    private static func isReadingTime(_ words: [String]) -> Bool {
        guard words.count >= 2, words.count <= 4, let first = words.first, first.allSatisfy({ $0.isNumber }) else { return false }
        return words.contains("read") && words.contains(where: { $0 == "min" || $0 == "mins" || $0 == "minute" || $0 == "minutes" })
    }

    private static let cookieWords: Set<String> = ["cookie", "cookies", "cookie's", "ciasteczka", "\u{00E7}erez", "\u{00E7}erezler", "cookies'"]
    private static let consentWords: Set<String> = [
        "accept", "consent", "privacy", "policy", "agree", "preferences", "settings", "tracking", "manage", "enable",
        "accepter", "consentement", "confidentialit\u{00E9}", "param\u{00E8}tres", "pr\u{00E9}f\u{00E9}rences", "refuser",
        "akzeptieren", "zustimmen", "datenschutz", "einstellungen", "ablehnen", "einwilligung",
        "aceptar", "consentimiento", "privacidad", "configuraci\u{00F3}n", "rechazar",
        "accetta", "accetto", "consenso", "impostazioni", "rifiuta",
        "aceitar", "consentimento", "privacidade", "configura\u{00E7}\u{00F5}es", "recusar",
        "accepteren", "toestemming", "privacybeleid", "instellingen", "weigeren",
        "acceptera", "samtycke", "integritet", "inst\u{00E4}llningar", "avvisa",
        "akceptuj", "zgoda", "prywatno\u{015B}\u{0107}", "ustawienia",
        "kabul", "gizlilik", "ayarlar",
    ]

    /// Whole lines that say nothing but furniture.
    private static let exact: Set<String> = [
        "advertisement", "advertising", "ad", "ads", "sponsored", "sponsored content", "paid content", "promoted",
        "share", "share this", "share this article", "share this post", "share this story", "tweet", "email", "print",
        "comments", "comment", "leave a comment", "leave a reply", "reply", "read more", "continue reading", "read next",
        "related", "related articles", "related posts", "related stories", "related content", "recommended",
        "you may also like", "you might also like", "more stories", "trending", "most popular", "popular", "up next",
        "subscribe", "subscribe now", "sign up", "sign in", "log in", "login", "register", "newsletter", "follow us",
        "skip to content", "skip to main content", "back to top", "menu", "search", "close", "home", "next", "previous",
        "loading", "see also", "tags", "categories", "filed under", "share on facebook", "share on twitter", "share on x",
        "partager", "partagez", "lire la suite", "lire aussi", "publicit\u{00E9}", "commentaires", "s'abonner", "abonnez vous",
        "teilen", "weiterlesen", "mehr lesen", "anzeige", "werbung", "kommentare", "abonnieren",
        "compartir", "comparte", "leer m\u{00E1}s", "lee tambi\u{00E9}n", "publicidad", "comentarios", "suscr\u{00ED}bete", "suscribirse",
        "condividi", "leggi anche", "leggi di pi\u{00F9}", "pubblicit\u{00E0}", "commenti", "iscriviti",
        "compartilhar", "compartilhe", "leia mais", "leia tamb\u{00E9}m", "publicidade", "coment\u{00E1}rios", "assine",
        "delen", "lees meer", "lees ook", "advertentie", "reacties",
        "dela", "l\u{00E4}s mer", "l\u{00E4}s ocks\u{00E5}", "annons", "kommentarer", "prenumerera",
        "udost\u{0119}pnij", "czytaj wi\u{0119}cej", "czytaj tak\u{017C}e", "reklama", "komentarze",
        "payla\u{015F}", "devam\u{0131}n\u{0131} oku", "reklam", "yorumlar",
    ]

    private struct Rule {
        var phrase: String
        var maxWords: Int
    }

    /// "phrase|most words in the line". A line with the phrase and no more words than that is dropped.
    private static let ruleSource: [String] = [
        "advertisement|6", "story continues below|8", "sponsored|6", "paid for by|10",
        "share this|10", "share on|8", "share via|6", "copy link|4", "pin it|3", "follow us|10", "like us on|10",
        "subscribe|20", "newsletter|20", "sign up|16", "sign in|8", "log in|8", "create an account|12", "already a subscriber|12",
        "related articles|10", "related posts|10", "related stories|10", "related content|8", "you may also like|12",
        "you might also like|12", "recommended for you|8", "read more|8", "read next|8", "read also|8", "also read|8",
        "continue reading|10", "more stories|8", "most popular|8", "popular posts|6",
        "leave a comment|10", "leave a reply|10", "post a comment|10", "add a comment|10", "comments are closed|8",
        "join the conversation|10", "view comments|6", "show comments|6", "no comments|6", "log in to reply|8",
        "skip to content|8", "skip to main content|8", "back to top|6", "scroll to top|6", "jump to navigation|6", "jump to search|6",
        "privacy policy|14", "terms of use|14", "terms of service|14", "terms and conditions|14", "all rights reserved|25",
        "enable javascript|20", "javascript is disabled|20", "javascript is required|20", "your browser does not support|20",
        "click here to|10", "tap here to|10", "download our app|12", "get the app|8",
        // French
        "lire aussi|8", "lire la suite|8", "en savoir plus|8", "articles li\u{00E9}s|8", "articles similaires|8", "inscrivez vous|12",
        "abonnez vous|12", "se connecter|8", "laisser un commentaire|10", "tous droits r\u{00E9}serv\u{00E9}s|25",
        "politique de confidentialit\u{00E9}|14", "mentions l\u{00E9}gales|8",
        // German
        "weiterlesen|8", "mehr dazu|8", "verwandte artikel|8", "alle rechte vorbehalten|25", "datenschutzerkl\u{00E4}rung|10",
        "newsletter abonnieren|12", "einen kommentar hinterlassen|10", "anmelden|6",
        // Spanish
        "le\u{00E9} m\u{00E1}s|8", "lee tambi\u{00E9}n|8", "art\u{00ED}culos relacionados|8", "todos los derechos reservados|25", "deja un comentario|10",
        "iniciar sesi\u{00F3}n|8", "pol\u{00ED}tica de privacidad|14",
        // Italian
        "leggi anche|8", "leggi di pi\u{00F9}|8", "articoli correlati|8", "tutti i diritti riservati|25", "lascia un commento|10",
        "informativa sulla privacy|14",
        // Portuguese
        "leia mais|8", "leia tamb\u{00E9}m|8", "not\u{00ED}cias relacionadas|8", "todos os direitos reservados|25", "deixe um coment\u{00E1}rio|10",
        "pol\u{00ED}tica de privacidade|14",
        // Dutch
        "lees meer|8", "lees ook|8", "gerelateerde artikelen|8", "alle rechten voorbehouden|25", "laat een reactie achter|10",
        // Swedish
        "l\u{00E4}s mer|8", "l\u{00E4}s ocks\u{00E5}|8", "relaterade artiklar|8", "alla r\u{00E4}ttigheter f\u{00F6}rbeh\u{00E5}llna|25", "l\u{00E4}mna en kommentar|10",
        // Polish
        "czytaj wi\u{0119}cej|8", "czytaj tak\u{017C}e|8", "powi\u{0105}zane artyku\u{0142}y|8", "wszelkie prawa zastrze\u{017C}one|25", "zostaw komentarz|10",
        // Turkish
        "devam\u{0131}n\u{0131} oku|8", "ilgili haberler|8", "t\u{00FC}m haklar\u{0131} sakl\u{0131}d\u{0131}r|25", "abone ol|8",
    ]

    /// Rules grouped by their longest word, so a line only meets the few rules that could match it.
    private static let byTrigger: [String: [Rule]] = {
        var map: [String: [Rule]] = [:]
        for entry in ruleSource {
            let parts = entry.split(separator: "|")
            guard parts.count == 2, let limit = Int(parts[1]) else { continue }
            let phrase = fold(String(parts[0]))
            guard let trigger = phrase.split(separator: " ").max(by: { $0.count < $1.count }) else { continue }
            map[String(trigger), default: []].append(Rule(phrase: phrase, maxWords: limit))
        }
        return map
    }()
}

// MARK: - Titles

private enum Titles {
    private static let separators = [" | ", " - ", " \u{2013} ", " \u{2014} ", " \u{00B7} ", " \u{2022} ", " :: ", " \u{00BB} ", " \u{00AB} ", " / "]

    /// The parts of a title around separators such as "|" and " - ".
    static func segments(_ title: String) -> [String] {
        var marked = title
        for sep in separators { marked = marked.replacingOccurrences(of: sep, with: "\u{1}") }
        return marked.split(separator: "\u{1}", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Lower case letters and digits only, for comparing names.
    static func fold(_ s: String) -> String {
        String(s.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// "Headline | Site" and "Site - Headline" without the site. The site is known from `og:site_name`, or guessed from
    /// the link's host name. A title with no recognisable site name is returned as it is.
    static func withoutSite(_ title: String, site: String, url: URL?) -> String {
        let parts = segments(title)
        guard parts.count >= 2 else { return title }
        var names: [String] = []
        if !site.isEmpty { names.append(fold(site)) }
        if let host = url?.host?.lowercased() {
            var labels = host.split(separator: ".").map(String.init)
            if labels.first == "www" { labels.removeFirst() }
            if labels.count >= 2 {
                // "bbc.co.uk" and "example.com": the label before the public suffix.
                let suffixLike: Set<String> = ["co", "com", "org", "net", "ac", "gov", "edu"]
                let name = labels.count >= 3 && suffixLike.contains(labels[labels.count - 2]) ? labels[labels.count - 3] : labels[labels.count - 2]
                names.append(fold(name))
            }
        }
        names = names.filter { $0.count >= 3 }
        guard !names.isEmpty else { return title }

        func isSite(_ s: String) -> Bool {
            let f = fold(s)
            guard f.count >= 3 else { return false }
            return names.contains { $0 == f || (f.count >= 4 && ($0.contains(f) || f.contains($0))) }
        }
        if isSite(parts[parts.count - 1]) { return parts.dropLast().joined(separator: " - ") }
        if isSite(parts[0]) { return parts.dropFirst().joined(separator: " - ") }
        return title
    }

    /// At most `limit` characters, cut at a word and ended with an ellipsis (like `TextModel.title`).
    static func shorten(_ s: String, limit: Int) -> String {
        guard s.count > limit else { return s }
        var cut = String(s.prefix(limit - 1))
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) >= limit / 2 {
            cut = String(cut[..<space])
        }
        while let last = cut.last, last == " " || last == "," || last == ";" || last == ":" || last == "-" { cut.removeLast() }
        return cut + "\u{2026}"
    }
}
