import Foundation

public enum DocumentStoreError: Error, Equatable {
    case noApplicationSupportDirectory
    /// A picture name may hold letters, digits, "-", "_" and ".", so it can never reach another folder.
    case badPictureName
}

/// One JSON file per document (`<uuid>.json`) in one directory. Writes are atomic.
/// Calls are serialised with a lock, so one store can be shared between threads.
///
/// Beside it may lie `<uuid>.cover`, `<uuid>.parts` (what an import left out), `<uuid>.pictures/` and `<uuid>.place`. Covers,
/// parts and pictures are written before the document and removed with it, so a document never names a file that is not
/// there yet. Version 1.1 looks only at `*.json` and leaves the others alone.
public final class DocumentStore: @unchecked Sendable {
    public let directory: URL
    private let lock = NSLock()
    private let fm = FileManager.default
    /// When each document was last written, as far as this store knows. See `savePlace`.
    private var written: [UUID: Date] = [:]
    private var unreadable = 0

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
    /// A file that cannot be read or decoded is skipped, counted (`unreadableCount`) and never deleted; it never makes the
    /// whole list fail.
    /// If the library folder has disappeared since the store was created (cleared data, a restore), the
    /// library is simply empty; the next `save` creates the folder again.
    public func list() throws -> [Document] {
        lock.lock(); defer { lock.unlock() }
        unreadable = 0
        guard fm.fileExists(atPath: directory.path) else { return [] }
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        var docs: [Document] = []
        for url in files where url.pathExtension.lowercased() == "json" {
            let name = url.deletingPathExtension().lastPathComponent
            guard let doc = readFile(url), name.lowercased() == doc.id.uuidString.lowercased() else {
                if UUID(uuidString: name) != nil { unreadable += 1 }
                continue
            }
            docs.append(withPlace(doc))
        }
        docs.sort { a, b in
            if a.updated != b.updated { return a.updated > b.updated }
            if a.created != b.created { return a.created > b.created }
            if a.title != b.title { return a.title < b.title }
            return a.id.uuidString < b.id.uuidString
        }
        return docs
    }

    /// Files the last `list()` found that are documents by their name but cannot be read. They stay where they are, so a
    /// person can be told and nothing is lost for good.
    public var unreadableCount: Int {
        lock.lock(); defer { lock.unlock() }
        return unreadable
    }

    /// The document, or nil when it does not exist or its file is damaged.
    public func load(_ id: UUID) throws -> Document? {
        lock.lock(); defer { lock.unlock() }
        let url = fileURL(id)
        guard fm.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        return (try? Self.decoder().decode(Document.self, from: data)).map(withPlace)
    }

    /// Writes atomically, and creates the library folder first if it has gone missing. The document holds the place too, so
    /// a place that was written on its own is not needed any more.
    public func save(_ doc: Document) throws {
        lock.lock(); defer { lock.unlock() }
        let data = try Self.encoder().encode(doc)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: fileURL(doc.id), options: .atomic)
        written[doc.id] = doc.updated
        try? fm.removeItem(at: sideURL(doc.id, "place"))
    }

    // MARK: Places

    /// Where a person stopped reading, in a file of its own.
    private struct Place: Codable {
        var word: Int
        var date: Date
    }

    /// Keeps the place without writing the whole text again: turning a page must not write a book of 5 MB. `list()` and `load(_:)`
    /// put it over `Document.position` and `Document.updated` unless the document was written later (by version 1.1, say).
    /// Nothing is written for a document that is not there.
    public func savePlace(_ word: Int, for id: UUID, now: Date) throws {
        lock.lock(); defer { lock.unlock() }
        guard fm.fileExists(atPath: fileURL(id).path) else { return }
        // A clock that was set back must not make the new place look older than the text.
        let known = written[id] ?? readFile(fileURL(id))?.updated
        if let known { written[id] = known }
        let place = Place(word: max(0, word), date: max(Document.wholeSeconds(now), known ?? now))
        try Self.encoder().encode(place).write(to: sideURL(id, "place"), options: .atomic)
    }

    /// The document with the place that was saved after it, if there is one. A damaged place file changes nothing.
    private func withPlace(_ doc: Document) -> Document {
        written[doc.id] = doc.updated
        guard let data = try? Data(contentsOf: sideURL(doc.id, "place")),
              let place = try? Self.decoder().decode(Place.self, from: data), place.date >= doc.updated else { return doc }
        var doc = doc
        doc.position = min(max(0, place.word), doc.wordCount)
        doc.updated = place.date
        return doc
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

    // MARK: What an import left out

    /// What was left out of an imported text, so it can be put back. The bytes are kept as they are (`<uuid>.parts`).
    public func parts(for id: UUID) -> Data? {
        lock.lock(); defer { lock.unlock() }
        return try? Data(contentsOf: sideURL(id, "parts"))
    }

    public func saveParts(_ data: Data, for id: UUID) throws {
        lock.lock(); defer { lock.unlock() }
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: sideURL(id, "parts"), options: .atomic)
    }

    // MARK: Pictures

    /// The folder with the pictures of a document. It exists only when a picture was saved.
    public func picturesDirectory(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString + ".pictures", isDirectory: true)
    }

    /// Where a picture lies, nil when the name could not be the name of a picture. The file may be missing.
    public func pictureURL(named name: String, for id: UUID) -> URL? {
        Self.isPictureName(name) ? picturesDirectory(id).appendingPathComponent(name, isDirectory: false) : nil
    }

    public func picture(named name: String, for id: UUID) -> Data? {
        lock.lock(); defer { lock.unlock() }
        return pictureURL(named: name, for: id).flatMap { try? Data(contentsOf: $0) }
    }

    public func savePicture(_ data: Data, named name: String, for id: UUID) throws {
        guard let url = pictureURL(named: name, for: id) else { throw DocumentStoreError.badPictureName }
        lock.lock(); defer { lock.unlock() }
        try fm.createDirectory(at: picturesDirectory(id), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    /// Names come from files other people made, so only plain names pass: ASCII letters, digits, "-", "_" and ".", not hidden,
    /// no path.
    public static func isPictureName(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf8.count <= 120, !name.hasPrefix(".") else { return false }
        return name.utf8.allSatisfy { b in
            (0x30...0x39).contains(b) || (0x41...0x5A).contains(b) || (0x61...0x7A).contains(b) || b == 0x2D || b == 0x5F || b == 0x2E
        }
    }

    // MARK: Removing

    /// Removes the document first: if anything goes wrong after that, files without a document are left, never a document
    /// without its files. Deleting a document that is not there is not an error; its other files are removed all the same,
    /// so this also cleans up after an import that was cancelled.
    public func delete(_ id: UUID) throws {
        lock.lock(); defer { lock.unlock() }
        let url = fileURL(id)
        if fm.fileExists(atPath: url.path) { try fm.removeItem(at: url) }
        written[id] = nil
        for side in [coverURL(id), sideURL(id, "place"), sideURL(id, "parts"), picturesDirectory(id)] { try? fm.removeItem(at: side) }
    }

    // MARK: Private

    private func coverURL(_ id: UUID) -> URL { sideURL(id, "cover") }

    private func sideURL(_ id: UUID, _ kind: String) -> URL {
        directory.appendingPathComponent(id.uuidString + "." + kind, isDirectory: false)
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
