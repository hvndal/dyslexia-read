import Foundation

/// Turns the answer of X's public embed service (oEmbed) into the text of one post. Pure: it only reads the JSON
/// it is given. Foundation only. See `LinkKind.oEmbedURL(for:)` for the address that returns this JSON.
///
/// The answer looks like this (shortened):
/// ```
/// {"url":"https://x.com/jack/status/20","author_name":"jack",
///  "html":"<blockquote class=\"twitter-tweet\"><p lang=\"en\" dir=\"ltr\">just setting up my twttr</p>&mdash; jack (@jack)
///          <a href=\"https://x.com/jack/status/20?ref_src=twsrc%5Etfw\">March 21, 2006</a></blockquote>\n"}
/// ```
/// The post text is the `<p>` inside the `<blockquote>`. The line after it (author and date) is not part of the post.
public enum OEmbedParser {
    /// Largest answer looked at. A real answer is a few kilobytes.
    public static let maxJSONBytes = 2 * 1024 * 1024

    /// The author's display name (`author_name`) and the text of the post, or nil when there is no text to read
    /// (not JSON, no `html`, a profile instead of a post, a post that is only a picture or a link).
    ///
    /// The text keeps the post's own line breaks (`<br>` becomes a newline, paragraphs are separated by a blank
    /// line), decodes entities, and keeps `@mentions`, `#hashtags` and `$cashtags`. Links that only stand for an
    /// address are dropped: the `t.co` short links, `https://...` text, `pic.twitter.com/...` picture tails and
    /// paths such as `example.com/2026/12/story`. A bare site name such as `bbc.co.uk` stays.
    public static func postText(json: Data) -> (author: String?, text: String)? {
        guard !json.isEmpty, json.count <= maxJSONBytes else { return nil }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: json),
              let html = payload.html, !html.isEmpty else { return nil }
        guard let text = text(fromEmbedHTML: html) else { return nil }
        return (author: cleanName(payload.authorName), text: text)
    }

    // MARK: JSON

    private struct Payload: Decodable {
        var html: String?
        var authorName: String?

        private enum CodingKeys: String, CodingKey {
            case html
            case authorName = "author_name"
        }

        // Each field is read on its own, so a field of an unexpected type does not lose the others.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            html = (try? c.decodeIfPresent(String.self, forKey: .html)) ?? nil
            authorName = (try? c.decodeIfPresent(String.self, forKey: .authorName)) ?? nil
        }
    }

    private static func cleanName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let name = raw.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
        return name.isEmpty ? nil : name
    }

    // MARK: HTML

    private enum Token {
        case text(String)
        case start(name: String, attributes: [String: String], selfClosing: Bool)
        case end(name: String)
    }

    /// The post text inside the first `<blockquote>` (or the whole fragment when there is none). A blockquote inside
    /// that one (a quoted post) is not part of the text.
    static func text(fromEmbedHTML html: String) -> String? {
        var paragraphs: [String] = []
        var current: String?          // the paragraph being read, nil outside any <p>
        var anchor: String?           // text of the link being read, nil outside any <a>
        var anchorIsShortLink = false
        var quoteDepth = 0            // blockquote nesting; 0 before the first one
        var skip: String?             // name of a script/style element being skipped

        let tokens = tokenize(html)
        let hasQuote = tokens.contains { if case let .start(name, _, _) = $0 { return name == "blockquote" } else { return false } }

        func append(_ s: String) {
            if anchor != nil { anchor! += s } else if current != nil { current! += s }
        }
        func finishAnchor() {
            guard let text = anchor else { return }
            anchor = nil
            // A short link and an address read as text mean nothing to a reader. Mentions and hashtags stay.
            if anchorIsShortLink || looksLikeAddress(text) { return }
            if current != nil { current! += text }
        }
        func finishParagraph() {
            finishAnchor()
            if let p = current { paragraphs.append(p) }
            current = nil
        }

        tokenLoop: for token in tokens {
            if let name = skip {
                if case let .end(n) = token, n == name { skip = nil }
                continue
            }
            // Only the first quote level is read. Without any blockquote the whole fragment is.
            let reading = !hasQuote || quoteDepth == 1
            switch token {
            case let .start(name, attributes, selfClosing):
                if name == "script" || name == "style" { if !selfClosing { skip = name }; continue }
                if name == "blockquote" {
                    if !selfClosing { quoteDepth += 1 }
                    if quoteDepth > 1 { finishParagraph() }
                    continue
                }
                guard reading else { continue }
                switch name {
                case "p":
                    finishParagraph()
                    current = ""
                case "br":
                    if current != nil { append("\n") }
                case "a":
                    finishAnchor()
                    if current != nil, !selfClosing {
                        anchor = ""
                        let href = (attributes["href"] ?? "").lowercased()
                        anchorIsShortLink = href.hasPrefix("https://t.co/") || href.hasPrefix("http://t.co/")
                    }
                case "img":
                    // Older embeds draw emoji as pictures whose alt text is the emoji.
                    if current != nil, let alt = attributes["alt"], !alt.isEmpty { append(alt) }
                default:
                    break
                }
            case let .end(name):
                if name == "blockquote" {
                    if quoteDepth == 1 { finishParagraph(); break tokenLoop }   // the first quote is all there is to read
                    if quoteDepth > 1 { quoteDepth -= 1 }
                    continue
                }
                guard reading else { continue }
                if name == "p" { finishParagraph() } else if name == "a" { finishAnchor() }
            case let .text(raw):
                guard reading else { continue }
                append(HTMLEntities.decode(raw))
            }
        }
        finishParagraph()

        let cleaned = paragraphs.map(tidy(paragraph:)).filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return nil }
        return cleaned.joined(separator: "\n\n")
    }

    // MARK: Tidying

    /// Lines of one paragraph: white space collapsed, address-like words removed, empty lines at the edges dropped and
    /// runs of empty lines reduced to one.
    private static func tidy(paragraph: String) -> String {
        var lines: [String] = []
        for rawLine in paragraph.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n") {
            let words = collapseSpaces(rawLine).split(separator: " ").map(String.init).filter { !looksLikeAddress($0) }
            lines.append(words.joined(separator: " "))
        }
        while let first = lines.first, first.isEmpty { lines.removeFirst() }
        while let last = lines.last, last.isEmpty { lines.removeLast() }
        var out: [String] = []
        for line in lines {
            if line.isEmpty, out.last?.isEmpty == true { continue }
            out.append(line)
        }
        return out.joined(separator: "\n")
    }

    /// True for text that is an address and nothing a person would say: `https://t.co/abc`, `pic.twitter.com/abc`,
    /// `t.co/abc`, `example.com/some/path`. Not for `@name`, `#tag`, `$TICK` or a bare `example.com`.
    static func looksLikeAddress(_ raw: String) -> Bool {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Trailing marks next to a link ("see t.co/x." or a truncated address ending in an ellipsis).
        while let last = s.last, ".,;:!?)\"'\u{2019}\u{201D}\u{2026}".contains(last) { s.removeLast() }
        guard !s.isEmpty, s.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return false }
        let lower = s.lowercased()
        if lower.hasPrefix("https://") { return lower.count > 8 }
        if lower.hasPrefix("http://") { return lower.count > 7 }
        if let first = lower.first, first == "@" || first == "#" || first == "$" { return false }
        for prefix in ["pic.twitter.com/", "pic.x.com/", "t.co/"] where lower.hasPrefix(prefix) { return true }
        // A host name followed by a path.
        guard let slash = lower.firstIndex(of: "/"), slash != lower.startIndex else { return false }
        let host = lower[..<slash]
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty }),
              host.allSatisfy({ ($0 >= "a" && $0 <= "z") || ($0 >= "0" && $0 <= "9") || $0 == "-" || $0 == "." }),
              let tld = labels.last, tld.count >= 2, tld.allSatisfy({ $0 >= "a" && $0 <= "z" }) else { return false }
        return true
    }

    /// Runs of spaces, tabs and no-break spaces become one space; the ends are trimmed. Newlines are not touched.
    private static func collapseSpaces(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        var pendingSpace = false
        for u in s.unicodeScalars {
            if u == "\n" || u == "\r" {
                pendingSpace = false
                out.append("\n")
                continue
            }
            if u.properties.isWhitespace || u.value == 0x200B || u.value == 0xFEFF {
                pendingSpace = !out.isEmpty && out.last != "\n"
                continue
            }
            if pendingSpace { out.append(" "); pendingSpace = false }
            out.append(u)
        }
        return String(out)
    }

    // MARK: Tokenizer (a small, forgiving one for a short fragment)

    private static func tokenize(_ html: String) -> [Token] {
        let chars = Array(html.unicodeScalars)
        let n = chars.count
        var tokens: [Token] = []
        var text = String.UnicodeScalarView()
        var i = 0

        func flushText() {
            if !text.isEmpty { tokens.append(.text(String(text))); text = String.UnicodeScalarView() }
        }
        func isLetter(_ u: Unicode.Scalar) -> Bool { (u.value >= 65 && u.value <= 90) || (u.value >= 97 && u.value <= 122) }
        func isSpace(_ u: Unicode.Scalar) -> Bool { u == " " || u == "\t" || u == "\n" || u == "\r" || u == "\u{0C}" }

        while i < n {
            let c = chars[i]
            guard c == "<" else { text.append(c); i += 1; continue }
            // Comment
            if i + 3 < n, chars[i + 1] == "!", chars[i + 2] == "-", chars[i + 3] == "-" {
                flushText()
                var j = i + 4
                while j + 2 < n, !(chars[j] == "-" && chars[j + 1] == "-" && chars[j + 2] == ">") { j += 1 }
                i = min(j + 3, n)
                continue
            }
            // Doctype and processing instructions
            if i + 1 < n, chars[i + 1] == "!" || chars[i + 1] == "?" {
                flushText()
                var j = i + 2
                while j < n, chars[j] != ">" { j += 1 }
                i = min(j + 1, n)
                continue
            }
            // End tag
            if i + 2 < n, chars[i + 1] == "/", isLetter(chars[i + 2]) {
                flushText()
                var j = i + 2
                var name = String.UnicodeScalarView()
                while j < n, !isSpace(chars[j]), chars[j] != ">" { name.append(chars[j]); j += 1 }
                while j < n, chars[j] != ">" { j += 1 }
                tokens.append(.end(name: String(name).lowercased()))
                i = min(j + 1, n)
                continue
            }
            // Start tag
            guard i + 1 < n, isLetter(chars[i + 1]) else { text.append(c); i += 1; continue }
            flushText()
            var j = i + 1
            var name = String.UnicodeScalarView()
            while j < n, !isSpace(chars[j]), chars[j] != ">", chars[j] != "/" { name.append(chars[j]); j += 1 }
            var attributes: [String: String] = [:]
            var selfClosing = false
            while j < n {
                while j < n, isSpace(chars[j]) { j += 1 }
                guard j < n else { break }
                if chars[j] == ">" { j += 1; break }
                if chars[j] == "/" {
                    if j + 1 < n, chars[j + 1] == ">" { selfClosing = true; j += 2; break }
                    j += 1
                    continue
                }
                var key = String.UnicodeScalarView()
                while j < n, !isSpace(chars[j]), chars[j] != "=", chars[j] != ">", chars[j] != "/" { key.append(chars[j]); j += 1 }
                while j < n, isSpace(chars[j]) { j += 1 }
                var value = String.UnicodeScalarView()
                if j < n, chars[j] == "=" {
                    j += 1
                    while j < n, isSpace(chars[j]) { j += 1 }
                    if j < n, chars[j] == "\"" || chars[j] == "'" {
                        let quote = chars[j]
                        j += 1
                        while j < n, chars[j] != quote { value.append(chars[j]); j += 1 }
                        j += 1
                    } else {
                        while j < n, !isSpace(chars[j]), chars[j] != ">" { value.append(chars[j]); j += 1 }
                    }
                }
                let k = String(key).lowercased()
                if !k.isEmpty, attributes[k] == nil { attributes[k] = HTMLEntities.decode(String(value)) }
            }
            tokens.append(.start(name: String(name).lowercased(), attributes: attributes, selfClosing: selfClosing))
            i = j
        }
        flushText()
        return tokens
    }
}
