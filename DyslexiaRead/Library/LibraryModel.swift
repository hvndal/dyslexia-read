import Foundation
import Observation
import DRCore

/// The user's documents. Wraps DRCore's `DocumentStore` (one JSON file per document) and keeps an
/// in-memory list, newest first. Messages are already-localised strings that screens show inline. Nothing
/// here shows an alert.
@MainActor
@Observable
final class LibraryModel {
    /// Newest updated first.
    private(set) var documents: [Document] = []

    /// A problem to show inline. Clear it with `clearMessages()`.
    var errorMessage: String?
    /// A short note about something that worked, to show inline.
    var infoMessage: String?
    /// True while a file is being read.
    private(set) var isImporting = false

    @ObservationIgnored private let store: DocumentStore?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var pendingPositionID: UUID?
    @ObservationIgnored private var pendingPositionTask: Task<Void, Never>?

    static let samplesSeededKey = "dyslexia-read.samplesSeeded.v1"

    init(store: DocumentStore? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var opened = store
        var openFailed = false
        if opened == nil {
            do { opened = try DocumentStore.defaultStore() } catch { openFailed = true }
        }
        self.store = opened
        if openFailed {
            errorMessage = String(localized: "Could not open your library storage. Texts will not be saved this time.")
        }
        reload()
        seedSamplesIfNeeded()
    }

    // MARK: Reading

    func document(_ id: UUID) -> Document? {
        documents.first { $0.id == id }
    }

    func document(id: UUID) -> Document? {
        document(id)
    }

    func clearMessages() {
        errorMessage = nil
        infoMessage = nil
    }

    func reload() {
        guard let store else { return }
        do {
            documents = Self.newestFirst(try store.list())
        } catch {
            errorMessage = String(localized: "Could not read your library.")
        }
    }

    // MARK: Writing

    /// Insert or replace a document exactly as given, and write it to disk.
    /// Returns false if the write failed (the document is still kept in memory).
    @discardableResult
    func save(_ doc: Document) -> Bool {
        if let index = documents.firstIndex(where: { $0.id == doc.id }) {
            documents[index] = doc
        } else {
            documents.append(doc)
        }
        documents = Self.newestFirst(documents)
        guard let store else { return true }
        do {
            try store.save(doc)
            return true
        } catch {
            errorMessage = String(localized: "Could not save. Your device may be out of space.")
            return false
        }
    }

    /// Like `save(_:)` but stamps `updated` with now, so the document moves to the top of the list.
    @discardableResult
    func update(_ doc: Document) -> Bool {
        var stamped = doc
        stamped.updated = Self.now()
        return save(stamped)
    }

    /// Remember where the reader is: the global index of the first word of the page on show.
    /// Cheap to call on every page change. Does nothing if the position did not change.
    func setPosition(_ id: UUID, position: Int) {
        guard let index = documents.firstIndex(where: { $0.id == id }) else { return }
        let clamped = max(0, min(position, documents[index].wordCount))
        guard documents[index].position != clamped else { return }
        // A different document was pending: write it now so no position is lost.
        if let pending = pendingPositionID, pending != id { flushPendingPosition() }
        guard let current = documents.firstIndex(where: { $0.id == id }) else { return }
        documents[current].position = clamped
        pendingPositionID = id
        pendingPositionTask?.cancel()
        // Rewriting a large document file on every page turn is heavy, so save once reading settles.
        pendingPositionTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.flushPendingPosition()
        }
    }

    /// Write a remembered position to disk now. Call when the app leaves the foreground.
    func flushPendingPosition() {
        pendingPositionTask?.cancel()
        pendingPositionTask = nil
        guard let id = pendingPositionID else { return }
        pendingPositionID = nil
        guard let doc = documents.first(where: { $0.id == id }) else { return }
        update(doc)
    }

    func setPosition(documentID: UUID, position: Int) {
        setPosition(documentID, position: position)
    }

    func delete(_ id: UUID) {
        if pendingPositionID == id { pendingPositionID = nil }
        documents.removeAll { $0.id == id }
        guard let store else { return }
        do {
            try store.delete(id)
        } catch {
            errorMessage = String(localized: "Could not delete that text.")
            reload()
        }
    }

    /// Add pasted or typed text. An empty title becomes the file name or the first line of the text.
    /// Returns nil, with `errorMessage` set, if there is nothing usable to add.
    @discardableResult
    func addDocument(title: String, text: String, isMarkdown: Bool = false, filename: String? = nil) -> Document? {
        let body = LibraryImport.normalize(text)
        guard !body.isEmpty else {
            errorMessage = String(localized: "There is no text to add.")
            return nil
        }
        guard body.utf8.count <= LibraryImport.maxBytes else {
            errorMessage = ImportFailure.tooLarge.message
            return nil
        }
        let typed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var finalTitle = typed.isEmpty ? TextModel.title(from: body, filename: filename) : typed
        finalTitle = String(finalTitle.prefix(80)).trimmingCharacters(in: .whitespacesAndNewlines)
        if finalTitle.isEmpty { finalTitle = String(localized: "Untitled") }
        let doc = Document(title: finalTitle, text: body, isMarkdown: isMarkdown)
        save(doc)
        return doc
    }

    // MARK: Share inbox

    /// Adds every text the Share extension has left in the shared inbox ("Send to reader") as a new
    /// document, oldest first, and removes each item once handled. Sets a quiet inline `infoMessage`
    /// naming the newest one; it never shows an alert. Does nothing when the App Group is unavailable or
    /// the library could not be opened. Text over the 5 MB limit is refused by `addDocument` like any other.
    /// `inbox` is only passed by tests. Returns how many documents were added.
    @discardableResult
    func importSharedInbox(from inbox: SharedInbox? = SharedInbox.appGroup()) -> Int {
        guard store != nil, let inbox, let items = try? inbox.pending(), !items.isEmpty else { return 0 }
        var added = 0
        var failed = 0
        var newestTitle: String?
        for item in items {
            if let doc = addDocument(title: item.title, text: item.text, isMarkdown: item.isMarkdown) {
                added += 1
                newestTitle = doc.title
            } else {
                failed += 1
            }
            // Handled either way, so an unusable item is not retried on every launch.
            try? inbox.remove(item.id)
        }
        if let newestTitle {
            infoMessage = String(localized: "Added from Share: \(newestTitle)")
            if failed == 0 { errorMessage = nil }
        }
        return added
    }

    // MARK: Samples

    /// Add any sample text that is not in the library (matched by title). Handy after deleting them.
    /// The samples are in the device language when one is available, and in English otherwise.
    @discardableResult
    func addMissingSamples() -> Int {
        let added = insertSamples(onlyMissing: true)
        // No count in the sentence, so no plural forms are needed in any language.
        infoMessage = added == 0
            ? String(localized: "All the sample texts are already in your library.")
            : String(localized: "Sample texts added.")
        errorMessage = nil
        return added
    }

    /// First launch only. Seeds `LocalizedContent.samples(for:)` for the device language (English when the
    /// language has none; the English Alice excerpt is always included). The flag is stored once the samples
    /// are on disk, so they are never added twice and a text the user deletes stays deleted.
    private func seedSamplesIfNeeded() {
        guard !defaults.bool(forKey: Self.samplesSeededKey) else { return }
        insertSamples(onlyMissing: false)
        if store != nil { defaults.set(true, forKey: Self.samplesSeededKey) }
    }

    @discardableResult
    private func insertSamples(onlyMissing: Bool) -> Int {
        let have = Set(documents.map { $0.title })
        let now = Self.now()
        var added = 0
        for (index, sample) in LocalizedContent.samples(for: AppLanguage.code).enumerated() {
            if onlyMissing && have.contains(sample.title) { continue }
            var doc = Document(title: sample.title, text: sample.text, isMarkdown: sample.isMarkdown)
            // Keep the samples in their written order, first one on top.
            doc.created = now
            doc.updated = now.addingTimeInterval(-Double(index))
            if save(doc) { added += 1 }
        }
        return added
    }

    // MARK: Importing

    /// Read a .txt, .md, .epub or .pdf file: one the user picked, or one the system handed over ("Open in"
    /// from another app or Files). Runs off the main thread. Progress and the result are reported through
    /// `isImporting`, `infoMessage` and `errorMessage`. `completion` runs on the main actor with the new
    /// document, or the failure, once the file has been read and saved.
    func importFile(at url: URL, completion: (@MainActor (Result<Document, ImportFailure>) -> Void)? = nil) {
        clearMessages()
        isImporting = true
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                LibraryImport.read(url: url)
            }.value
            Self.removeInboxCopy(url)
            guard let self else { return }
            let outcome = self.finishImport(result)
            completion?(outcome)
        }
    }

    @discardableResult
    private func finishImport(_ result: Result<ImportedText, ImportFailure>) -> Result<Document, ImportFailure> {
        isImporting = false
        switch result {
        case .failure(let failure):
            errorMessage = failure.message
            return .failure(failure)
        case .success(let file):
            guard let doc = addDocument(
                title: file.title ?? "",
                text: file.text,
                isMarkdown: file.isMarkdown,
                filename: file.fileName
            ) else {
                return .failure(.unreadable)
            }
            infoMessage = String(localized: "Added \u{201C}\(doc.title)\u{201D}.")
            return .success(doc)
        }
    }

    /// Files other apps hand over are copied into this app's `Documents/Inbox` folder. Once the text is
    /// in the library the copy is not needed, so it is removed. Anything outside that folder is left alone.
    private static func removeInboxCopy(_ url: URL) {
        guard url.isFileURL else { return }
        let parts = url.standardizedFileURL.pathComponents
        guard parts.contains("Inbox"), url.standardizedFileURL.path.hasPrefix(NSHomeDirectory()) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: Helpers

    /// Same order as `DocumentStore.list()`, so the list looks the same before and after a relaunch:
    /// most recently updated first, then newer created, then title, then id.
    private static func newestFirst(_ docs: [Document]) -> [Document] {
        docs.sorted { a, b in
            if a.updated != b.updated { return a.updated > b.updated }
            if a.created != b.created { return a.created > b.created }
            if a.title != b.title { return a.title < b.title }
            return a.id.uuidString < b.id.uuidString
        }
    }

    /// Whole seconds, like the dates DRCore stamps on new documents, so saved and in-memory values match.
    private static func now() -> Date {
        Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
    }
}
