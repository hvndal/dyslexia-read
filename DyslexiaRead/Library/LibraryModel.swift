import Foundation
import Observation
import UIKit
import DRCore

/// The user's documents. Wraps DRCore's `DocumentStore` (one JSON file per document) and keeps an
/// in-memory list, newest first. Messages are already-localised strings that screens show inline. Nothing
/// here shows an alert.
@MainActor
@Observable
final class LibraryModel {
    /// Newest updated first.
    private(set) var documents: [Document] = []

    /// Cover pictures already read from disk, by document id.
    @ObservationIgnored private var covers: [UUID: UIImage?] = [:]

    /// The book's own cover, or nil when it has none and the title is shown instead.
    func cover(_ id: UUID) -> UIImage? {
        if let cached = covers[id] { return cached }
        let image = store?.cover(id).flatMap(UIImage.init(data:))
        covers[id] = image
        return image
    }

    /// A problem to show inline. Clear it with `clearMessages()`.
    var errorMessage: String?
    /// A short note about something that worked, to show inline.
    var infoMessage: String?
    /// True while a file is being read.
    private(set) var isImporting = false

    /// Links shared with the app and not fetched yet ("Links waiting"), newest first. Nothing here is fetched
    /// until the person taps "Fetch text (online)": adding a link only writes it to a small list on this device.
    private(set) var pendingLinks: [PendingLink] = []
    /// Ids of the waiting links being fetched right now.
    private(set) var fetchingLinkIDs: Set<UUID> = []
    /// Why the last fetch of a waiting link failed, to show inline on its row. In memory only.
    private(set) var linkFailures: [UUID: LinkFetchFailure] = [:]

    /// True when Lagom Plus is unlocked. Starts from the cached unlock; RootView keeps it in step with
    /// `PurchaseManager.isPlus`. This model never talks to StoreKit itself.
    var isPlus: Bool

    /// Ids of documents that came in through Share after the free ones and wait for Plus (docs/CONTRACT-R4.md
    /// section 6). They are saved and listed like any other text; opening one shows the Plus screen instead.
    /// Empty once Plus is unlocked.
    var waitingForPlusIDs: Set<UUID> {
        _ = allowanceVersion
        return isPlus ? [] : sharedAllowance.waitingIDs
    }

    @ObservationIgnored private let store: DocumentStore?
    @ObservationIgnored private let linkStore: PendingLinkStore?
    @ObservationIgnored private let fetcher: any LinkFetching
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var pendingPositionID: UUID?
    @ObservationIgnored private var pendingPositionTask: Task<Void, Never>?
    @ObservationIgnored private let sharedAllowance: SharedAllowance
    /// Bumped when the waiting list changes, so views that read `waitingForPlusIDs` redraw.
    private var allowanceVersion = 0

    static let samplesSeededKey = "dyslexia-read.samplesSeeded.v1"

    /// - Parameters:
    ///   - store: the document folder. Only tests pass one.
    ///   - linkStore: where waiting links are kept. By default a file next to the library folder
    ///     (`Application Support/DyslexiaRead/pending-links.json`, never in Documents).
    ///   - fetcher: what fetches a link. By default the real one, which makes no request until it is asked to.
    init(
        store: DocumentStore? = nil,
        defaults: UserDefaults = .standard,
        linkStore: PendingLinkStore? = nil,
        fetcher: (any LinkFetching)? = nil,
        isPlus: Bool? = nil,
        sharedAllowance: SharedAllowance? = nil
    ) {
        self.defaults = defaults
        self.isPlus = isPlus ?? PlusEntitlementCache(defaults: defaults).isPlus
        self.sharedAllowance = sharedAllowance ?? SharedAllowance(defaults: defaults)
        var opened = store
        var openFailed = false
        if opened == nil {
            do { opened = try DocumentStore.defaultStore() } catch { openFailed = true }
        }
        self.store = opened
        self.linkStore = linkStore ?? opened.map { PendingLinkStore.beside(libraryDirectory: $0.directory) }
        self.fetcher = fetcher ?? LinkFetcher()
        if openFailed {
            errorMessage = String(localized: "Could not open your library storage. Texts will not be saved this time.")
        }
        reload()
        seedSamplesIfNeeded()
        pendingLinks = self.linkStore?.load() ?? []
    }

    // MARK: Reading

    /// True when `id` came in through Share after the free ones and Plus is not unlocked. The reader is never
    /// blocked for anything else.
    func isWaitingForPlus(_ id: UUID) -> Bool {
        _ = allowanceVersion
        return sharedAllowance.isWaiting(id, isPlus: isPlus)
    }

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
        if sharedAllowance.waitingIDs.contains(id) {
            sharedAllowance.forget(id)
            allowanceVersion += 1
        }
        documents.removeAll { $0.id == id }
        covers[id] = nil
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

    /// Moves everything the Share extension has left in the shared inbox ("Send to reader") into the library,
    /// oldest first, and removes each item once handled. A shared text becomes a new document. A shared link
    /// (a link with nothing to read yet) becomes a waiting link (`pendingLinks`): it is only written to the small
    /// list on this device, and nothing is fetched until the person taps "Fetch text (online)". This runs every
    /// time the app becomes active, so it must never start a fetch. Sets a quiet inline `infoMessage` naming
    /// the newest item; it never shows an alert. A link that can never be read (Facebook, Instagram) or is not
    /// a web link is refused with the reason in `errorMessage`. Does nothing when the App Group is unavailable or
    /// the library could not be opened. Text over the 5 MB limit is refused by `addDocument` like any other.
    /// `inbox` is only passed by tests. Returns how many documents were added (links are not counted).
    @discardableResult
    func importSharedInbox(from inbox: SharedInbox? = SharedInbox.appGroup()) -> Int {
        guard store != nil, let inbox, let items = try? inbox.pending(), !items.isEmpty else { return 0 }
        var added = 0
        var failed = 0
        var newestTitle: String?
        var newestLinkHost: String?
        var linkProblem: String?
        var waitedForPlus = 0
        for item in items {
            switch item.kind {
            case .link:
                switch addPendingLink(item.url ?? "", created: item.created) {
                case .success(let link):
                    newestLinkHost = link.host
                case .failure(let failure):
                    failed += 1
                    linkProblem = failure.message
                }
            case .text:
                if let doc = addDocument(title: item.title, text: item.text, isMarkdown: item.isMarkdown) {
                    added += 1
                    newestTitle = doc.title
                    // The first few shared texts are free; later ones are kept and wait for Plus.
                    if !sharedAllowance.register(doc.id, isPlus: isPlus) {
                        waitedForPlus += 1
                        allowanceVersion += 1
                    }
                } else {
                    failed += 1
                }
            }
            // Handled either way, so an unusable item is not retried on every launch.
            try? inbox.remove(item.id)
        }
        if waitedForPlus > 0 {
            // Honest and gentle: it is saved, nothing is lost, and Plus opens it.
            infoMessage = String(localized: "Saved from Share. Shared texts after the first 3 open with Lagom Plus.")
        } else if let newestTitle {
            infoMessage = String(localized: "Added from Share: \(newestTitle)")
        } else if let newestLinkHost {
            infoMessage = String(localized: "Link added from Share: \(newestLinkHost)")
        }
        if (newestTitle != nil || newestLinkHost != nil) && failed == 0 { errorMessage = nil }
        if let linkProblem { errorMessage = linkProblem }
        return added
    }

    // MARK: Links waiting and fetching from a link
    //
    // The only network use in the app (docs/CONTRACT-R3.md section 6, docs/PRIVACY.md). It starts in exactly two
    // places, both reached only from a button the person taps: `fetchPendingLink(_:)` ("Fetch text (online)") and
    // `fetchLink(_:)` ("Fetch from link (online)"). Adding, loading, listing and removing links never fetch.

    /// Keeps a link to fetch later. The link is tidied first (`LinkPolicy.prepare`: https only, no tracking
    /// parameters). Facebook and Instagram links are refused with the reason, because they can never be read.
    /// Makes no request. Sharing a link that is already waiting keeps one row, with a fresh chance to fetch.
    @discardableResult
    func addPendingLink(_ raw: String, created: Date = Date()) -> Result<PendingLink, LinkFetchFailure> {
        let url: URL
        switch LinkPolicy.prepare(raw) {
        case .failure(let failure): return .failure(failure)
        case .success(let prepared): url = prepared
        }
        if let blocked = LinkPolicy.metaFailure(for: url) { return .failure(blocked) }

        let key = LinkPolicy.comparisonKey(url.absoluteString)
        let existing = pendingLinks.first { LinkPolicy.comparisonKey($0.url) == key }
        let link = PendingLink(
            id: existing?.id ?? UUID(),
            url: url.absoluteString,
            host: LinkPolicy.displayHost(url),
            // Whole milliseconds, which is what the saved list keeps, so a link is equal before and after a relaunch.
            created: Date(timeIntervalSince1970: (created.timeIntervalSince1970 * 1000).rounded() / 1000)
        )
        linkFailures[link.id] = nil
        pendingLinks = PendingLinkList.adding(link, to: pendingLinks)
        savePendingLinks()
        return .success(link)
    }

    /// "Remove" on a waiting link.
    func removePendingLink(_ id: UUID) {
        guard pendingLinks.contains(where: { $0.id == id }) else { return }
        pendingLinks.removeAll { $0.id == id }
        linkFailures[id] = nil
        savePendingLinks()
    }

    /// The person tapped "Fetch text (online)" on a waiting link. Downloads the page or post, saves its text as a
    /// new document and takes the link off the list. A failure is kept on the row with its reason and the link
    /// stays, so the person can try again or remove it.
    func fetchPendingLink(_ id: UUID) async {
        guard let link = pendingLinks.first(where: { $0.id == id }), !fetchingLinkIDs.contains(id) else { return }
        clearMessages()
        linkFailures[id] = nil
        fetchingLinkIDs.insert(id)
        defer { fetchingLinkIDs.remove(id) }

        let result = await fetcher.fetch(link.url)
        // Removed while it was loading: the person has moved on, so nothing is added.
        guard pendingLinks.contains(where: { $0.id == id }) else { return }
        switch result {
        case .success(let fetched):
            if addFetched(fetched) != nil {
                removePendingLink(id)
            } else {
                linkFailures[id] = .failed
            }
        case .failure(let failure):
            linkFailures[id] = failure
        }
    }

    /// The person tapped "Fetch from link (online)" on the Paste screen. On success the text is saved as a new
    /// document (and `infoMessage` says so). On failure nothing is saved and the reason comes back to show inline.
    /// If the task is cancelled (the person left the screen) nothing is saved either.
    func fetchLink(_ raw: String) async -> Result<Document, LinkFetchFailure> {
        clearMessages()
        let result = await fetcher.fetch(raw)
        guard !Task.isCancelled else { return .failure(.failed) }
        switch result {
        case .failure(let failure):
            return .failure(failure)
        case .success(let fetched):
            guard let doc = addFetched(fetched) else { return .failure(.failed) }
            return .success(doc)
        }
    }

    /// Saves fetched text as a normal document, the same as pasted text, and says so.
    private func addFetched(_ fetched: FetchedText) -> Document? {
        guard let doc = addDocument(title: fetched.title, text: fetched.text, isMarkdown: false) else { return nil }
        infoMessage = String(localized: "Added \u{201C}\(doc.title)\u{201D}.")
        return doc
    }

    private func savePendingLinks() {
        guard let linkStore else { return }
        do {
            try linkStore.save(pendingLinks)
        } catch {
            errorMessage = String(localized: "Could not save. Your device may be out of space.")
        }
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
        // EPUB and PDF are Lagom Plus. Checked before the file is read; the person is shown the Plus screen.
        if LibraryImport.Kind(url: url) != .text && !isPlus {
            Self.removeInboxCopy(url)
            completion?(.failure(.needsPlus))
            return
        }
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
            if let cover = file.cover {
                // A missing cover is harmless: the title is shown.
                try? store?.saveCover(cover, for: doc.id)
                covers[doc.id] = UIImage(data: cover)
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
