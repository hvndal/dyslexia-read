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
        var doc = documents[index]
        doc.position = clamped
        update(doc)
    }

    func setPosition(documentID: UUID, position: Int) {
        setPosition(documentID, position: position)
    }

    func delete(_ id: UUID) {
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

    /// Read a .txt or .md file the user picked. Runs off the main thread. Progress and the result are
    /// reported through `isImporting`, `infoMessage` and `errorMessage`.
    func importFile(at url: URL) {
        clearMessages()
        isImporting = true
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                LibraryImport.read(url: url)
            }.value
            self?.finishImport(result)
        }
    }

    private func finishImport(_ result: Result<ImportedText, ImportFailure>) {
        isImporting = false
        switch result {
        case .failure(let failure):
            errorMessage = failure.message
        case .success(let file):
            if let doc = addDocument(title: "", text: file.text, isMarkdown: file.isMarkdown, filename: file.fileName) {
                infoMessage = String(localized: "Added \u{201C}\(doc.title)\u{201D}.")
            }
        }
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
