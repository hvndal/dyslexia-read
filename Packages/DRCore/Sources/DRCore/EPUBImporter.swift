import Foundation

/// Read access to the files inside a zip archive. The app implements this over its own zip reader; tests use a
/// dictionary. Names use forward slashes and no leading slash, like `META-INF/container.xml`.
public protocol ZipEntryReader {
    func entryNames() throws -> [String]
    func data(for name: String) throws -> Data
}

public enum EPUBError: Error, Equatable, Sendable {
    /// The archive does not look like an EPUB (no valid `mimetype` and no container file).
    case notEPUB
    /// `META-INF/container.xml` is missing, unreadable or names no package file.
    case missingContainer
    /// The package (OPF) file named by the container is missing or unreadable.
    case missingPackage
    /// The book opened but no chapter had any text (for example a scanned or image-only book).
    case noReadableText
}

/// Turns an EPUB into plain text for the reader: `## ` headings, blank lines between paragraphs. `book(from:)` (in
/// ImportEPUBBook.swift) also tells apart what is not part of the text, and finds the pictures.
/// Foundation only. Uses a small forgiving tag scanner instead of `XMLParser`, so sloppy XHTML (undefined entities
/// such as `&nbsp;`, unclosed tags) still yields text.
public enum EPUBImporter {
    public static func extract(from zip: ZipEntryReader) throws -> (title: String, text: String) {
        let (index, package, opfPath) = try open(zip)
        let baseDir = directory(of: opfPath)

        // Spine order, falling back to the manifest order when the spine is empty or unusable.
        var hrefs: [String] = []
        for ref in package.spine {
            guard let item = package.manifest[ref], !item.isNav, item.looksLikeDocument else { continue }
            hrefs.append(item.href)
        }
        if hrefs.isEmpty {
            hrefs = package.manifestOrder.compactMap { id in
                guard let item = package.manifest[id], !item.isNav, item.looksLikeDocument else { return nil }
                return item.href
            }
        }

        var chapters: [String] = []
        for href in hrefs {
            let path = normalizePath(baseDir + percentDecoded(stripFragment(href)))
            guard let name = index.find(path), let data = try? zip.data(for: name) else { continue }
            let text = plainText(fromXHTML: decode(data))
            if !text.isEmpty { chapters.append(text) }
        }
        guard !chapters.isEmpty else { throw EPUBError.noReadableText }
        let text = chapters.joined(separator: "\n\n")

        var title = collapse(package.title)
        if title.isEmpty {
            for line in text.split(separator: "\n") where line.hasPrefix("## ") {
                title = String(line.dropFirst(3)); break
            }
        }
        if title.isEmpty { title = "Untitled" }
        return (title, text)
    }

    /// Finds the package file, which names the parts of the book and their order.
    static func open(_ zip: ZipEntryReader) throws -> (index: EntryIndex, package: Package, path: String) {
        let names: [String]
        do { names = try zip.entryNames() } catch { throw EPUBError.notEPUB }
        let index = EntryIndex(names)

        var mimeOK = false
        if let m = index.find("mimetype"), let d = try? zip.data(for: m) {
            let s = (String(data: d, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if s != "application/epub+zip" { throw EPUBError.notEPUB }
            mimeOK = true
        }

        guard let containerName = index.find("META-INF/container.xml") else {
            throw mimeOK ? EPUBError.missingContainer : EPUBError.notEPUB
        }
        guard let containerData = try? zip.data(for: containerName) else { throw EPUBError.missingContainer }
        guard let opfPathRaw = rootFilePath(in: decode(containerData)) else { throw EPUBError.missingContainer }
        let opfPath = normalizePath(percentDecoded(opfPathRaw))
        guard let opfName = index.find(opfPath), let opfData = try? zip.data(for: opfName) else {
            throw EPUBError.missingPackage
        }
        let package = parsePackage(decode(opfData))
        return (index, package, opfPath)
    }

    // MARK: Cover

    /// The book's own cover picture, as stored in the archive (JPEG, PNG, GIF or WebP), or nil when the book
    /// names none. Looks for the EPUB 3 `cover-image` property, then the EPUB 2 `<meta name="cover">`, then an
    /// image whose id or file name says it is the cover.
    public static func coverImage(from zip: ZipEntryReader) -> Data? {
        guard let names = try? zip.entryNames() else { return nil }
        let index = EntryIndex(names)
        guard let containerName = index.find("META-INF/container.xml"),
              let containerData = try? zip.data(for: containerName),
              let opfRaw = rootFilePath(in: decode(containerData)) else { return nil }
        let opfPath = normalizePath(percentDecoded(opfRaw))
        guard let opfName = index.find(opfPath), let opfData = try? zip.data(for: opfName) else { return nil }
        let package = parsePackage(decode(opfData))

        func isImage(_ item: ManifestItem) -> Bool {
            let type = item.mediaType.lowercased()
            return ["image/jpeg", "image/jpg", "image/png", "image/gif", "image/webp"].contains(type)
        }
        let items = package.manifestOrder.compactMap { package.manifest[$0] }
        let chosen = items.first { isImage($0) && $0.properties.split(separator: " ").contains("cover-image") }
            ?? package.coverId.flatMap { package.manifest[$0] }.flatMap { isImage($0) ? $0 : nil }
            ?? package.manifestOrder.first {
                guard let item = package.manifest[$0], isImage(item) else { return false }
                let file = item.href.split(separator: "/").last.map(String.init) ?? item.href
                return $0.lowercased().contains("cover") || file.lowercased().contains("cover")
            }.flatMap { package.manifest[$0] }
        guard let item = chosen else { return nil }
        let path = normalizePath(directory(of: opfPath) + percentDecoded(stripFragment(item.href)))
        guard let name = index.find(path), let data = try? zip.data(for: name), !data.isEmpty else { return nil }
        return data
    }

    // MARK: Entry lookup

    struct EntryIndex {
        let exact: Set<String>
        let lower: [String: String]
        init(_ names: [String]) {
            var e = Set<String>(), l: [String: String] = [:]
            for n in names {
                let clean = n.hasPrefix("/") ? String(n.dropFirst()) : n
                e.insert(clean)
                if l[clean.lowercased()] == nil { l[clean.lowercased()] = clean }
            }
            exact = e; lower = l
        }
        func find(_ path: String) -> String? {
            if exact.contains(path) { return path }
            return lower[path.lowercased()]
        }
    }

    // MARK: Package (OPF)

    struct ManifestItem {
        var href: String
        var mediaType: String
        var properties: String
        var isNav: Bool { properties.split(separator: " ").contains("nav") }
        var looksLikeDocument: Bool {
            let t = mediaType.lowercased()
            if t == "application/xhtml+xml" || t == "text/html" || t == "application/x-dtbook+xml" { return true }
            if !t.isEmpty { return false }
            let h = href.lowercased()
            return h.hasSuffix(".xhtml") || h.hasSuffix(".html") || h.hasSuffix(".htm") || h.hasSuffix(".xml")
        }
    }

    struct Package {
        var title = ""
        var manifest: [String: ManifestItem] = [:]
        var manifestOrder: [String] = []
        var spine: [String] = []
        /// EPUB 2: the manifest id named by `<meta name="cover" content="...">`.
        var coverId: String?
        var creators: [String] = []
        /// EPUB 2: what the book says about its pages, `("copyright-page", "copyright.html")`.
        var guide: [(type: String, href: String)] = []
    }

    private static func rootFilePath(in xml: String) -> String? {
        for t in tokenize(xml) {
            if case let .start(name, attrs, _) = t, name == "rootfile", let p = attrs["full-path"], !p.isEmpty { return p }
        }
        return nil
    }

    private static func parsePackage(_ xml: String) -> Package {
        var pkg = Package()
        var inTitle = false
        var titleText = ""
        var gotTitle = false
        var creator: String?
        for t in tokenize(xml) {
            switch t {
            case let .start(name, attrs, selfClosing):
                switch name {
                case "title":
                    if !gotTitle && !selfClosing { inTitle = true; titleText = "" }
                case "item":
                    if let id = attrs["id"], let href = attrs["href"], pkg.manifest[id] == nil {
                        pkg.manifest[id] = ManifestItem(href: href, mediaType: attrs["media-type"] ?? "",
                                                        properties: attrs["properties"] ?? "")
                        pkg.manifestOrder.append(id)
                    }
                case "meta":
                    if attrs["name"]?.lowercased() == "cover", let id = attrs["content"], !id.isEmpty { pkg.coverId = id }
                case "itemref":
                    if let ref = attrs["idref"] { pkg.spine.append(ref) }
                case "creator":
                    if !selfClosing { creator = "" }
                case "reference":
                    if let type = attrs["type"], let href = attrs["href"] { pkg.guide.append((type.lowercased(), href)) }
                default: break
                }
            case let .end(name):
                if name == "title", inTitle {
                    inTitle = false
                    if !collapse(titleText).isEmpty { pkg.title = titleText; gotTitle = true }
                }
                if name == "creator", let c = creator {
                    if !collapse(c).isEmpty { pkg.creators.append(collapse(c)) }
                    creator = nil
                }
            case let .text(raw):
                if inTitle { titleText += decodeEntities(raw) }
                if creator != nil { creator! += decodeEntities(raw) }
            }
        }
        return pkg
    }

    // MARK: XHTML to text

    private static let skipElements: Set<String> = ["head", "script", "style", "nav", "svg", "math", "noscript", "template", "rt", "rp"]
    static let blockElements: Set<String> = [
        "p", "div", "section", "article", "aside", "header", "footer", "main", "blockquote", "pre", "ul", "ol", "li",
        "dl", "dt", "dd", "table", "tr", "caption", "figure", "figcaption", "hr", "address", "fieldset", "details",
        "summary", "body", "html", "h1", "h2", "h3", "h4", "h5", "h6", "title"
    ]
    static let headingElements: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6"]
    static let voidElements: Set<String> = ["br", "hr", "img", "meta", "link", "input", "col", "area", "base", "wbr"]

    static func plainText(fromXHTML xhtml: String) -> String {
        var out: [String] = []
        var current = ""
        var skipStack: [String] = []   // names of the skipped elements we are inside
        var inHeading = false
        var hiddenDepth = 0

        func flush() {
            let pieces = Text.paragraphs(current).map(collapse)
            current = ""
            for t in pieces where !t.isEmpty { out.append(inHeading ? "## " + t : t) }
        }

        for token in tokenize(xhtml) {
            switch token {
            case let .start(name, attrs, selfClosing):
                if !skipStack.isEmpty {
                    if !selfClosing && !voidElements.contains(name) && name == skipStack.last! { skipStack.append(name) }
                    continue
                }
                if skipElements.contains(name) {
                    if !selfClosing { skipStack.append(name) }
                    continue
                }
                if hiddenDepth > 0, !selfClosing, !voidElements.contains(name) { hiddenDepth += 1; continue }
                if attrs["hidden"] != nil, !selfClosing, !voidElements.contains(name) { hiddenDepth = 1; flush(); continue }
                if name == "br" { current += "\u{0B}"; continue }
                if blockElements.contains(name) {
                    flush()
                    // Sloppy markup may never close a heading, so any other block element ends it.
                    inHeading = headingElements.contains(name) && !selfClosing
                }
            case let .end(name):
                if !skipStack.isEmpty {
                    if name == skipStack.last! { skipStack.removeLast() }
                    continue
                }
                if hiddenDepth > 0 { hiddenDepth -= 1; continue }
                if blockElements.contains(name) {
                    flush()
                    inHeading = false
                }
            case let .text(raw):
                if skipStack.isEmpty && hiddenDepth == 0 { current += decodeEntities(raw) }
            }
        }
        flush()
        return out.joined(separator: "\n\n")
    }

    // MARK: Tag scanner

    enum Token {
        case start(name: String, attrs: [String: String], selfClosing: Bool)
        case end(name: String)
        case text(String)
    }

    /// Splits markup into tags and text. Never fails: a stray `<` that does not start a tag is plain text.
    /// Element names are lower case without a namespace prefix; attribute names too.
    static func tokenize(_ s: String) -> [Token] {
        let chars = Array(s.unicodeScalars)
        var tokens: [Token] = []
        var text = String.UnicodeScalarView()
        var i = 0
        let n = chars.count

        func flushText() {
            if !text.isEmpty { tokens.append(.text(String(text))); text = String.UnicodeScalarView() }
        }
        func hasPrefix(_ p: String, at k: Int) -> Bool {
            let ps = Array(p.unicodeScalars)
            guard k + ps.count <= n else { return false }
            for j in 0..<ps.count where chars[k + j] != ps[j] { return false }
            return true
        }
        func find(_ p: String, from k: Int) -> Int? {
            var j = k
            while j < n { if hasPrefix(p, at: j) { return j }; j += 1 }
            return nil
        }
        func isNameStart(_ u: Unicode.Scalar) -> Bool {
            (u.value >= 65 && u.value <= 90) || (u.value >= 97 && u.value <= 122) || u == "_" || u == ":"
        }
        func isSpace(_ u: Unicode.Scalar) -> Bool { u == " " || u == "\t" || u == "\n" || u == "\r" || u == "\u{0C}" }

        while i < n {
            let c = chars[i]
            guard c == "<" else { text.append(c); i += 1; continue }

            if hasPrefix("<!--", at: i) {
                flushText()
                i = (find("-->", from: i + 4) ?? (n - 3)) + 3
                continue
            }
            if hasPrefix("<![CDATA[", at: i) {
                let end = find("]]>", from: i + 9) ?? n
                for u in chars[(i + 9)..<min(end, n)] { text.append(u) }
                i = min(end + 3, n)
                continue
            }
            if hasPrefix("<?", at: i) || hasPrefix("<!", at: i) {
                flushText()
                var j = i + 2, quote: Unicode.Scalar? = nil, depth = 0
                while j < n {
                    let d = chars[j]
                    if let q = quote { if d == q { quote = nil } }
                    else if d == "\"" || d == "'" { quote = d }
                    else if d == "[" { depth += 1 }
                    else if d == "]" { depth = max(0, depth - 1) }
                    else if d == ">" && depth == 0 { break }
                    j += 1
                }
                i = min(j + 1, n)
                continue
            }
            // End tag
            if i + 1 < n, chars[i + 1] == "/" {
                guard i + 2 < n, isNameStart(chars[i + 2]) else { text.append(c); i += 1; continue }
                flushText()
                var j = i + 2
                var name = String.UnicodeScalarView()
                while j < n, !isSpace(chars[j]), chars[j] != ">" { name.append(chars[j]); j += 1 }
                while j < n, chars[j] != ">" { j += 1 }
                tokens.append(.end(name: localName(String(name))))
                i = min(j + 1, n)
                continue
            }
            // Start tag
            guard i + 1 < n, isNameStart(chars[i + 1]) else { text.append(c); i += 1; continue }
            flushText()
            var j = i + 1
            var name = String.UnicodeScalarView()
            while j < n, !isSpace(chars[j]), chars[j] != ">", chars[j] != "/" { name.append(chars[j]); j += 1 }
            var attrs: [String: String] = [:]
            var selfClosing = false
            while j < n {
                while j < n, isSpace(chars[j]) { j += 1 }
                guard j < n else { break }
                if chars[j] == ">" { j += 1; break }
                if chars[j] == "/" {
                    if j + 1 < n, chars[j + 1] == ">" { selfClosing = true; j += 2; break }
                    j += 1; continue
                }
                var an = String.UnicodeScalarView()
                while j < n, !isSpace(chars[j]), chars[j] != "=", chars[j] != ">", chars[j] != "/" { an.append(chars[j]); j += 1 }
                while j < n, isSpace(chars[j]) { j += 1 }
                var value = String.UnicodeScalarView()
                if j < n, chars[j] == "=" {
                    j += 1
                    while j < n, isSpace(chars[j]) { j += 1 }
                    if j < n, chars[j] == "\"" || chars[j] == "'" {
                        let q = chars[j]; j += 1
                        while j < n, chars[j] != q { value.append(chars[j]); j += 1 }
                        j += 1
                    } else {
                        while j < n, !isSpace(chars[j]), chars[j] != ">" { value.append(chars[j]); j += 1 }
                    }
                }
                let key = localName(String(an))
                if !key.isEmpty, attrs[key] == nil { attrs[key] = decodeEntities(String(value)) }
            }
            tokens.append(.start(name: localName(String(name)), attrs: attrs, selfClosing: selfClosing))
            i = j
        }
        flushText()
        return tokens
    }

    private static func localName(_ s: String) -> String {
        let l = s.lowercased()
        if let c = l.lastIndex(of: ":") { return String(l[l.index(after: c)...]) }
        return l
    }

    // MARK: Entities

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}", "shy": "",
        "ndash": "\u{2013}", "mdash": "\u{2014}", "hellip": "\u{2026}", "lsquo": "\u{2018}", "rsquo": "\u{2019}",
        "ldquo": "\u{201C}", "rdquo": "\u{201D}", "sbquo": "\u{201A}", "bdquo": "\u{201E}", "laquo": "\u{00AB}",
        "raquo": "\u{00BB}", "copy": "\u{00A9}", "reg": "\u{00AE}", "trade": "\u{2122}", "deg": "\u{00B0}",
        "middot": "\u{00B7}", "bull": "\u{2022}", "times": "\u{00D7}", "divide": "\u{00F7}", "euro": "\u{20AC}",
        "pound": "\u{00A3}", "cent": "\u{00A2}", "yen": "\u{00A5}", "sect": "\u{00A7}", "para": "\u{00B6}",
        "frac12": "\u{00BD}", "frac14": "\u{00BC}", "frac34": "\u{00BE}", "thinsp": "\u{2009}", "ensp": "\u{2002}",
        "emsp": "\u{2003}", "zwnj": "\u{200C}", "zwj": "\u{200D}",
        "eacute": "\u{00E9}", "egrave": "\u{00E8}", "ecirc": "\u{00EA}", "euml": "\u{00EB}", "aacute": "\u{00E1}",
        "agrave": "\u{00E0}", "acirc": "\u{00E2}", "auml": "\u{00E4}", "aring": "\u{00E5}", "atilde": "\u{00E3}",
        "ccedil": "\u{00E7}", "iacute": "\u{00ED}", "icirc": "\u{00EE}", "iuml": "\u{00EF}", "ntilde": "\u{00F1}",
        "oacute": "\u{00F3}", "ocirc": "\u{00F4}", "ouml": "\u{00F6}", "oslash": "\u{00F8}", "uacute": "\u{00FA}",
        "ugrave": "\u{00F9}", "ucirc": "\u{00FB}", "uuml": "\u{00FC}", "szlig": "\u{00DF}", "aelig": "\u{00E6}",
        "Eacute": "\u{00C9}", "Agrave": "\u{00C0}", "Auml": "\u{00C4}", "Ouml": "\u{00D6}", "Uuml": "\u{00DC}",
        "Ccedil": "\u{00C7}", "Ntilde": "\u{00D1}"
    ]

    /// Decodes `&amp;`-style and numeric entities. Unknown or malformed ones are left as they are.
    static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = String.UnicodeScalarView()
        let chars = Array(s.unicodeScalars)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "&", let semi = chars[(i + 1)...].prefix(12).firstIndex(of: ";") {
                let body = String(String.UnicodeScalarView(chars[(i + 1)..<semi]))
                var replacement: String?
                if body.hasPrefix("#") {
                    let num = body.dropFirst()
                    let v: UInt32? = (num.hasPrefix("x") || num.hasPrefix("X")) ? UInt32(num.dropFirst(), radix: 16) : UInt32(num, radix: 10)
                    if let v, let u = Unicode.Scalar(v), v != 0 { replacement = String(Character(u)) }
                } else {
                    replacement = namedEntities[body]
                }
                if let r = replacement {
                    out.append(contentsOf: r.unicodeScalars)
                    i = semi + 1
                    continue
                }
            }
            out.append(c)
            i += 1
        }
        return String(out)
    }

    // MARK: Small helpers

    /// Whitespace (including no-break and zero-width spaces) collapsed to single spaces, trimmed.
    static func collapse(_ s: String) -> String {
        let cleaned = String(String.UnicodeScalarView(s.unicodeScalars.filter { $0.value != 0x200B && $0.value != 0xFEFF && $0.value != 0x00AD }))
        var out = ""
        var rest = cleaned[...]
        while true {
            let gap = rest.prefix { $0.isWhitespace }
            rest = rest[gap.endIndex...]
            let word = rest.prefix { !$0.isWhitespace }
            if word.isEmpty { return out }
            if let a = out.unicodeScalars.last, let b = word.unicodeScalars.first {
                let broken = gap.contains { $0 == "\n" || $0 == "\r" || $0 == "\r\n" }
                if !(broken && Segmentation.joinsTight(a, b)) { out.append(" ") }
            }
            out.append(contentsOf: word)
            rest = rest[word.endIndex...]
        }
    }

    static func decode(_ data: Data) -> String {
        var d = data
        if d.starts(with: [0xEF, 0xBB, 0xBF]) { d = d.dropFirst(3) }
        if d.starts(with: [0xFF, 0xFE]) || d.starts(with: [0xFE, 0xFF]), let s = String(data: d, encoding: .utf16) { return s }
        if let s = String(data: d, encoding: .utf8) { return s }
        return String(data: d, encoding: .isoLatin1) ?? ""
    }

    static func percentDecoded(_ s: String) -> String { s.removingPercentEncoding ?? s }

    static func stripFragment(_ s: String) -> String {
        if let h = s.firstIndex(of: "#") { return String(s[..<h]) }
        return s
    }

    static func directory(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else { return "" }
        return String(path[...slash])
    }

    /// Resolves `.` and `..` segments and drops a leading slash.
    static func normalizePath(_ p: String) -> String {
        var parts: [Substring] = []
        for seg in p.split(separator: "/", omittingEmptySubsequences: true) {
            if seg == "." { continue }
            if seg == ".." { if !parts.isEmpty { parts.removeLast() }; continue }
            parts.append(seg)
        }
        return parts.joined(separator: "/")
    }
}
