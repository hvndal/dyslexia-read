import Foundation

/// One text handed over by the Share extension, waiting for the app to add it to the library.
public struct InboxItem: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var text: String
    public var created: Date
    public var isMarkdown: Bool

    public init(id: UUID = UUID(), title: String, text: String, created: Date = Date(), isMarkdown: Bool = false) {
        self.id = id
        self.title = title
        self.text = text
        self.created = created
        self.isMarkdown = isMarkdown
    }
}

public enum SharedInboxError: Error, Equatable {
    case emptyText
    case tooLarge
}

/// A folder of `<uuid>.json` files that the Share extension writes and the app reads and removes.
/// Both run in different processes, so every write is atomic and a half-written or damaged file is skipped,
/// never fatal. Foundation only.
public final class SharedInbox: @unchecked Sendable {
    /// App Group shared by the app and the Share extension.
    public static let appGroupID = "group.com.dyslexiaread.app"
    /// Largest text (UTF-8 bytes) one item may hold. Matches the library's own import limit.
    public static let maxTextBytes = 5 * 1024 * 1024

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

    /// Writes the item atomically. Refuses text that is empty (only white space) or larger than `maxTextBytes`.
    public func add(_ item: InboxItem) throws {
        guard !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw SharedInboxError.emptyText }
        guard item.text.utf8.count <= Self.maxTextBytes else { throw SharedInboxError.tooLarge }
        lock.lock(); defer { lock.unlock() }
        let data = try Self.encoder().encode(item)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: fileURL(item.id), options: .atomic)
    }

    /// Everything waiting, oldest first (ties by id). Files that cannot be read or decoded are skipped.
    /// A missing folder means an empty inbox.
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
}
