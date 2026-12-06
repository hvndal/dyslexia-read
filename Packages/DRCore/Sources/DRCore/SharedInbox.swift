import Foundation

/// What an inbox item holds. `text` is something to read now. `link` is a web link with nothing to read yet:
/// the app keeps it as a "link waiting" and fetches it only when the person taps (docs/CONTRACT-R3.md section 6).
public enum InboxItemKind: String, Codable, Sendable {
    case text
    case link
}

/// One text or link handed over by the Share extension, waiting for the app to add it to the library.
///
/// Files written before links existed have no `url` and no `kind`. They still decode, as plain `text` items.
public struct InboxItem: Codable, Equatable, Identifiable, Sendable {
    public typealias Kind = InboxItemKind

    public var id: UUID
    public var title: String
    public var text: String
    public var created: Date
    public var isMarkdown: Bool
    /// An http or https link. Required for a `link` item. A `text` item may carry the link it came from.
    public var url: String?
    public var kind: InboxItemKind

    public init(
        id: UUID = UUID(), title: String, text: String, created: Date = Date(), isMarkdown: Bool = false,
        url: String? = nil, kind: InboxItemKind = .text
    ) {
        self.id = id
        self.title = title
        self.text = text
        self.created = created
        self.isMarkdown = isMarkdown
        self.url = url
        self.kind = kind
    }

    /// A link with no text of its own. The title defaults to the site name (for example "example.com").
    public init(link url: String, title: String? = nil, text: String = "", id: UUID = UUID(), created: Date = Date()) {
        let clean = url.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(
            id: id, title: title ?? ShareText.host(of: clean) ?? "", text: text, created: created,
            isMarkdown: false, url: clean, kind: .link
        )
    }

    // MARK: Codable (tolerant)

    private enum CodingKeys: String, CodingKey {
        case id, title, text, created, isMarkdown, url, kind
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        created = try c.decode(Date.self, forKey: .created)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        isMarkdown = try c.decodeIfPresent(Bool.self, forKey: .isMarkdown) ?? false
        url = try? c.decodeIfPresent(String.self, forKey: .url)
        // A missing, damaged or future kind reads as plain text, which is what every old file is.
        let rawKind = (try? c.decodeIfPresent(String.self, forKey: .kind)) ?? nil
        kind = rawKind.flatMap(InboxItemKind.init(rawValue:)) ?? .text
        if let decodedText = try c.decodeIfPresent(String.self, forKey: .text) {
            text = decodedText
        } else if kind == .link {
            text = ""   // a link has no text of its own
        } else {
            throw DecodingError.keyNotFound(
                CodingKeys.text, DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "A text item needs its text.")
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(text, forKey: .text)
        try c.encode(created, forKey: .created)
        try c.encode(isMarkdown, forKey: .isMarkdown)
        try c.encodeIfPresent(url, forKey: .url)
        try c.encode(kind, forKey: .kind)
    }
}

public enum SharedInboxError: Error, Equatable {
    case emptyText
    case tooLarge
    /// A `link` item without a usable http(s) link, or a link that is too long.
    case invalidLink
}

/// A folder of `<uuid>.json` files that the Share extension writes and the app reads and removes.
/// Both run in different processes, so every write is atomic and a half-written or damaged file is skipped,
/// never fatal. Foundation only.
public final class SharedInbox: @unchecked Sendable {
    /// App Group shared by the app and the Share extension.
    public static let appGroupID = "group.com.lagomreader.app"
    /// Largest text (UTF-8 bytes) one item may hold. Matches the library's own import limit.
    public static let maxTextBytes = 5 * 1024 * 1024
    /// Longest link (characters) an item may hold. Matches the app's own link limit.
    public static let maxURLLength = 2048

    public let directory: URL
    private let lock = NSLock()

    public init(directory: URL) {
        self.directory = directory
    }

    /// `<App Group container>/Inbox`, created when needed. Nil when the App Group is not available
    /// (not signed with the entitlement, or not an Apple platform).
    public static func appGroupDirectory() -> URL? {
        #if canImport(Darwin)
        guard let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            return nil
        }
        let dir = base.appendingPathComponent("Inbox", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        return dir
        #else
        return nil
        #endif
    }

    /// The inbox in the App Group container, or nil when that is not available.
    public static func appGroup() -> SharedInbox? {
        appGroupDirectory().map { SharedInbox(directory: $0) }
    }

    /// Writes the item atomically.
    ///
    /// A `text` item is refused when its text is empty (only white space) or larger than `maxTextBytes`.
    /// A `link` item needs an http or https link of at most `maxURLLength` characters (`invalidLink` otherwise);
    /// its text may be empty. A link on a `text` item is optional but must be valid when present. The link is
    /// stored without surrounding white space.
    public func add(_ item: InboxItem) throws {
        var stored = item
        if let url = item.url {
            let clean = url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard Self.isUsableLink(clean) else { throw SharedInboxError.invalidLink }
            stored.url = clean
        }
        switch item.kind {
        case .text:
            guard !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw SharedInboxError.emptyText }
        case .link:
            guard stored.url != nil else { throw SharedInboxError.invalidLink }
        }
        guard item.text.utf8.count <= Self.maxTextBytes else { throw SharedInboxError.tooLarge }
        lock.lock(); defer { lock.unlock() }
        let data = try Self.encoder().encode(stored)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: fileURL(item.id), options: .atomic)
    }

    /// True for one http or https link with a host that is short enough to keep.
    static func isUsableLink(_ link: String) -> Bool {
        ShareText.isBareURL(link) && link.count <= maxURLLength
    }

    /// Everything waiting, oldest first (ties by id). Files that cannot be read or decoded are skipped, and so is
    /// a `link` item without a usable link (there is nothing to fetch). A missing folder means an empty inbox.
    public func pending() throws -> [InboxItem] {
        lock.lock(); defer { lock.unlock() }
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path) else { return [] }
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        var items: [InboxItem] = []
        for url in files where url.pathExtension.lowercased() == "json" {
            guard let data = try? Data(contentsOf: url),
                  let item = try? Self.decoder().decode(InboxItem.self, from: data),
                  url.deletingPathExtension().lastPathComponent.lowercased() == item.id.uuidString.lowercased()
            else { continue }
            if item.kind == .link, !(item.url.map(Self.isUsableLink) ?? false) { continue }
            items.append(item)
        }
        items.sort { a, b in
            if a.created != b.created { return a.created < b.created }
            return a.id.uuidString < b.id.uuidString
        }
        return items
    }

    /// Removing an item that is not there is not an error.
    public func remove(_ id: UUID) throws {
        lock.lock(); defer { lock.unlock() }
        let url = fileURL(id)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private func fileURL(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString + ".json", isDirectory: false)
    }

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .millisecondsSince1970
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return e
    }

    private static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .millisecondsSince1970
        return d
    }
}

/// Pure text tidy-up for shared text, used by the Share extension before it saves.
public enum ShareText {
    public static let maxTitleCharacters = 60

    /// Trims, normalises line breaks (CRLF, CR, U+2028, U+2029 become "\n"; NUL and BOM are dropped; more than
    /// one blank line in a row becomes one), drops trailing bare-URL lines only while other text remains, and
    /// takes the title from the first line (at most 60 characters).
    public static func clean(_ raw: String) -> (title: String, text: String) {
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars where scalar.value != 0 && scalar.value != 0xFEFF {
            scalars.append(scalar)
        }
        var s = String(scalars)
        s = s.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
            .replacingOccurrences(of: "\u{2029}", with: "\n")

        var lines = s.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        // Drop trailing bare-URL lines while some other (non-URL) text remains.
        while let last = lines.lastIndex(where: { !isBlank($0) }),
              isBareURL(lines[last]),
              lines[..<last].contains(where: { !isBlank($0) && !isBareURL($0) }) {
            lines.removeSubrange(last...)
        }

        var text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        while text.contains("\n\n\n") {
            text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n")
        }

        let firstLine = text.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? ""
        let title = String(firstLine.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxTitleCharacters))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (title, text)
    }

    /// True for one http or https link with nothing else around it.
    public static func isBareURL(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return false }
        let lower = t.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return false }
        guard let host = URLComponents(string: t)?.host else { return false }
        return !host.isEmpty
    }

    private static func isBlank(_ s: String) -> Bool {
        s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: Links

    /// Every http or https link in a text, in order of first appearance, each once.
    ///
    /// A link ends at white space. Wrapping quotes or brackets and the punctuation of the sentence around it are not
    /// part of it: "(see https://a.example/x)." gives "https://a.example/x". A closing bracket stays when the link
    /// opened one (Wikipedia style: .../Foo_(bar)).
    public static func links(in raw: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for piece in pieces(of: raw) {
            if let link = linkToken(piece), seen.insert(link).inserted { result.append(link) }
        }
        return result
    }

    /// The first link in a text (see `links(in:)`), or nil when there is none.
    public static func firstLink(in raw: String) -> String? {
        for piece in pieces(of: raw) {
            if let link = linkToken(piece) { return link }
        }
        return nil
    }

    /// The link a shared text consists of, when the text holds nothing else: one link on its own, or the same link
    /// more than once. Nil for an empty text, for a text with any other word in it, and for two different links.
    /// Wrapping brackets, quotes and trailing punctuation around the link are ignored.
    ///
    /// The Share extension uses this to tell "a link and nothing to read" (saved as a link waiting) from "some
    /// text that happens to end with a link" (saved as text, see `clean`).
    public static func linkOnly(_ raw: String) -> String? {
        let all = pieces(of: raw)
        guard !all.isEmpty else { return nil }
        var found: String?
        for piece in all {
            guard let link = linkToken(piece) else { return nil }
            if let found, found != link { return nil }
            found = link
        }
        return found
    }

    /// True when `linkOnly` finds a link.
    public static func isLinkOnly(_ raw: String) -> Bool {
        linkOnly(raw) != nil
    }

    /// The site name of a link for display: the host in lower case without a leading "www.".
    /// Nil when the text is not a link with a host.
    public static func host(of link: String) -> String? {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let host = URLComponents(string: trimmed)?.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// White-space separated pieces, ignoring NUL and BOM characters.
    private static func pieces(of raw: String) -> [String] {
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars where scalar.value != 0 && scalar.value != 0xFEFF {
            scalars.append(scalar)
        }
        return String(scalars).split(whereSeparator: { $0.isWhitespace || $0.isNewline }).map(String.init)
    }

    /// The link inside one piece of text, or nil when the piece is not a link.
    private static func linkToken(_ piece: String) -> String? {
        var token = piece
        while let first = token.first, "([{<\"'\u{201C}\u{2018}\u{00AB}".contains(first) { token.removeFirst() }
        let lower = token.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return nil }
        token = trimTrailingPunctuation(token)
        return isBareURL(token) ? token : nil
    }

    private static func trimTrailingPunctuation(_ link: String) -> String {
        var s = link
        let junk = Set<Character>([".", ",", ";", ":", "!", "?", "\"", "'", "\u{201D}", "\u{2019}", "\u{2026}", ">", "\u{00BB}"])
        while let last = s.last {
            if junk.contains(last) {
                s.removeLast()
            } else if last == ")" || last == "]" || last == "}" {
                let open: Character = last == ")" ? "(" : (last == "]" ? "[" : "{")
                if s.filter({ $0 == last }).count > s.filter({ $0 == open }).count { s.removeLast() } else { break }
            } else {
                break
            }
        }
        return s
    }
}
