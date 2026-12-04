import Foundation

// Links that were shared with the app but not fetched yet (docs/CONTRACT-R3.md section 6).
// Foundation only: no UI, no network. The list is a small JSON file in Application Support, next to the
// library folder, never in Documents (so it does not show in the Files app) and never read by anything else.

/// A web link waiting for the user to tap "Fetch text (online)". Nothing about it is fetched until then.
struct PendingLink: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    /// The https link, tidied by `LinkPolicy.prepare` (no tracking parameters).
    var url: String
    /// For example "x.com". Shown in the library so the user knows where the link points.
    var host: String
    var created: Date

    init(id: UUID = UUID(), url: String, host: String, created: Date = Date()) {
        self.id = id
        self.url = url
        self.host = host
        self.created = created
    }

    /// The path of the link without the query, shortened, so two links from one site can be told apart.
    /// Empty for a site's front page.
    var displayPath: String {
        guard let path = URLComponents(string: url)?.path, path.count > 1 else { return "" }
        let limit = 44
        return path.count <= limit ? path : String(path.prefix(limit - 1)) + "\u{2026}"
    }
}

enum PendingLinkList {
    /// Most links kept. The oldest are dropped first.
    static let maxLinks = 50

    /// `link` first, then the rest. A link already in the list (same address, ignoring letter case in the
    /// host) is replaced rather than repeated, so sharing the same page twice leaves one entry.
    static func adding(_ link: PendingLink, to list: [PendingLink]) -> [PendingLink] {
        let key = LinkPolicy.comparisonKey(link.url)
        var next = list.filter { LinkPolicy.comparisonKey($0.url) != key }
        next.insert(link, at: 0)
        if next.count > maxLinks { next.removeLast(next.count - maxLinks) }
        return next
    }
}

/// Reads and writes the pending list. Every write is atomic. A missing or damaged file reads as an empty
/// list; it is never fatal.
final class PendingLinkStore: @unchecked Sendable {
    static let fileName = "pending-links.json"

    let fileURL: URL
    private let lock = NSLock()

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `Application Support/DyslexiaRead/pending-links.json`. Nil when the system has no such folder.
    static func defaultStore() -> PendingLinkStore? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return PendingLinkStore(
            fileURL: base.appendingPathComponent("DyslexiaRead", isDirectory: true)
                .appendingPathComponent(fileName, isDirectory: false)
        )
    }

    /// The store that sits next to a library folder. Used so a library opened somewhere else (tests) keeps its
    /// own pending list in its own place.
    static func beside(libraryDirectory: URL) -> PendingLinkStore {
        PendingLinkStore(
            fileURL: libraryDirectory.deletingLastPathComponent().appendingPathComponent(fileName, isDirectory: false)
        )
    }

    func load() -> [PendingLink] {
        lock.lock(); defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL),
              let list = try? Self.decoder().decode([PendingLink].self, from: data) else { return [] }
        // Newest first, and never more than the cap, even if the file was edited.
        var seen = Set<String>()
        var result: [PendingLink] = []
        for link in list.sorted(by: { $0.created > $1.created }) {
            guard seen.insert(LinkPolicy.comparisonKey(link.url)).inserted else { continue }
            result.append(link)
            if result.count == PendingLinkList.maxLinks { break }
        }
        return result
    }

    func save(_ list: [PendingLink]) throws {
        lock.lock(); defer { lock.unlock() }
        if list.isEmpty {
            // Nothing to keep: do not leave an empty file behind.
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.removeItem(at: fileURL)
            }
            return
        }
        let data = try Self.encoder().encode(list)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try data.write(to: fileURL, options: .atomic)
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
