import Foundation

public enum DocumentStoreError: Error, Equatable {
    case noApplicationSupportDirectory
}

/// One JSON file per document (`<uuid>.json`) in one directory. Writes are atomic.
/// Calls are serialised with a lock, so one store can be shared between threads.
public final class DocumentStore: @unchecked Sendable {
    public let directory: URL
    private let lock = NSLock()
    private let fm = FileManager.default

    /// Creates the directory (and parents) when needed.
    public init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// `Application Support/DyslexiaRead/Library`.
    public static func defaultStore() throws -> DocumentStore {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw DocumentStoreError.noApplicationSupportDirectory
        }
        let dir = base
            .appendingPathComponent("DyslexiaRead", isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
        return try DocumentStore(directory: dir)
    }

    /// All readable documents, most recently updated first (ties: newer created, then title, then id).
    /// A file that cannot be read or decoded is skipped; it never makes the whole list fail.
    /// If the library folder has disappeared since the store was created (cleared data, a restore), the
    /// library is simply empty; the next `save` creates the folder again.
    public func list() throws -> [Document] {
        lock.lock(); defer { lock.unlock() }
        guard fm.fileExists(atPath: directory.path) else { return [] }
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        var docs: [Document] = []
        for url in files where url.pathExtension.lowercased() == "json" {
            guard let doc = readFile(url),
                  url.deletingPathExtension().lastPathComponent.lowercased() == doc.id.uuidString.lowercased() else { continue }
            docs.append(doc)
        }
        docs.sort { a, b in
            if a.updated != b.updated { return a.updated > b.updated }
            if a.created != b.created { return a.created > b.created }
            if a.title != b.title { return a.title < b.title }
            return a.id.uuidString < b.id.uuidString
        }
        return docs
    }

    /// The document, or nil when it does not exist or its file is damaged.
    public func load(_ id: UUID) throws -> Document? {
        lock.lock(); defer { lock.unlock() }
        let url = fileURL(id)
        guard fm.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        return try? Self.decoder().decode(Document.self, from: data)
    }

    /// Writes atomically, and creates the library folder first if it has gone missing.
    public func save(_ doc: Document) throws {
        lock.lock(); defer { lock.unlock() }
        let data = try Self.encoder().encode(doc)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: fileURL(doc.id), options: .atomic)
    }

    // MARK: Covers

    /// The saved cover picture of a document, `<uuid>.cover` beside its JSON file.
    public func cover(_ id: UUID) -> Data? {
        lock.lock(); defer { lock.unlock() }
        return try? Data(contentsOf: coverURL(id))
    }

    public func saveCover(_ data: Data, for id: UUID) throws {
        lock.lock(); defer { lock.unlock() }
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: coverURL(id), options: .atomic)
    }

    /// Deleting a document that is not there is not an error.
    public func delete(_ id: UUID) throws {
        lock.lock(); defer { lock.unlock() }
        try? fm.removeItem(at: coverURL(id))
        let url = fileURL(id)
        guard fm.fileExists(atPath: url.path) else { return }
        try fm.removeItem(at: url)
    }

    // MARK: Private

    private func coverURL(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString + ".cover", isDirectory: false)
    }

    private func fileURL(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString + ".json", isDirectory: false)
    }

    private func readFile(_ url: URL) -> Document? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? Self.decoder().decode(Document.self, from: data)
    }

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return e
    }

    private static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let s = try decoder.singleValueContainer().decode(String.self)
            let plain = ISO8601DateFormatter()
            if let date = plain.date(from: s) { return date }
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad ISO 8601 date: \(s)"))
        }
        return d
    }
}
