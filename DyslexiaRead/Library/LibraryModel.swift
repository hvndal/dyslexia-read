import Foundation
import Observation
import UIKit
import DRCore

/// A book or PDF that has been read and waits for Lagom Plus. Buying adds and opens it; "Not now" forgets it.
struct ReadyFile: Equatable {
    var title: String
    var cover: UIImage?
    var pages: Int?
    var words: Int
    /// The first words as they will be read, so a person sees what they get before paying for it.
    var preview: String
}

/// How far a large file has been read.
struct ImportProgress: Equatable {
    var name: String
    var page: Int
    var pages: Int
}

/// The person's texts and the free books. Wraps DRCore's `DocumentStore` (one JSON file per text) and keeps an
/// in-memory list, newest first. Messages are already-localised strings that screens show inline. Nothing
/// here shows an alert.
///
/// Free books are a read-only catalogue inside the app. Nothing is added to a person's texts until they open one.
@MainActor
@Observable
final class LibraryModel {
    /// Newest updated first.
    private(set) var documents: [Document] = []

    /// Cover pictures already read from disk, by document id.
    @ObservationIgnored private var covers: [UUID: UIImage?] = [:]

    /// The book's own cover, or nil when it has none and a cloth cover with the title is shown instead.
    func cover(_ id: UUID) -> UIImage? {
        if let cached = covers[id] { return cached }
        let image: UIImage?
        if let catalogID = document(id)?.catalogID, let cover = bookCover(catalogID) {
            image = cover
        } else {
            image = store?.cover(id).flatMap(UIImage.init(data:))
        }
        covers[id] = image
        return image
    }

    /// A problem to show inline. Clear it with `clearMessages()`.
    var errorMessage: String?
    /// A short note about something that worked, to show inline.
    var infoMessage: String?
    /// True while a file is being read.
    private(set) var isImporting = false
    /// Set only while a file with many pages is read, for "Page 40 of 214".
    private(set) var importProgress: ImportProgress?
    /// A book or PDF that was read and waits for Lagom Plus.
    private(set) var readyFile: ReadyFile?
    /// Files in the library folder that look like texts but cannot be read. They are never deleted.
    private(set) var unreadableCount = 0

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
    /// Texts whose place has moved and is not on disk yet.
    @ObservationIgnored private var pendingPlaces: Set<UUID> = []
    @ObservationIgnored private var pendingPlaceTask: Task<Void, Never>?
    /// Texts that could not be written. They stay in memory and are tried again.
    @ObservationIgnored private var unsaved: Set<UUID> = []
    @ObservationIgnored private var readTask: Task<Result<ImportedText, ImportFailure>, Never>?
    @ObservationIgnored private var readyImport: ImportedText?
    /// The copy the system handed over, kept until the offer for `readyFile` is answered.
    @ObservationIgnored private var readyCopy: URL?
    @ObservationIgnored private var reports: [UUID: StoredCleanup?] = [:]
    @ObservationIgnored private var bookCovers: [String: UIImage] = [:]
    @ObservationIgnored private lazy var catalog: [PictureBook] = BookShelf.load()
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
        // Version 1.1 put sample texts into every new library. Now they are offered with the free books, so an empty
        // library stays empty. Whoever has them keeps them.
        if opened != nil { defaults.set(true, forKey: Self.samplesSeededKey) }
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
            unreadableCount = store.unreadableCount
        } catch {
            errorMessage = String(localized: "Could not read your library.")
        }
    }

    // MARK: Writing

    /// Insert or replace a document exactly as given, and write it to disk.
    /// Returns false if the write failed. The document is still kept in memory then, and written at the next chance.
    @discardableResult
    func save(_ doc: Document) -> Bool {
        if let index = documents.firstIndex(where: { $0.id == doc.id }) {
            documents[index] = doc
        } else {
            documents.append(doc)
        }
        documents = Self.newestFirst(documents)
        return write(doc)
    }

    private func write(_ doc: Document) -> Bool {
        guard let store else { return true }
        do {
            try store.save(doc)
            unsaved.remove(doc.id)
            // The whole text carries its place, so nothing waits for this one any more.
            pendingPlaces.remove(doc.id)
            return true
        } catch {
            unsaved.insert(doc.id)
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

    /// Changes one text and writes it.
    private func edit(_ id: UUID, _ change: (inout Document) -> Void) {
        guard var doc = document(id) else { return }
        change(&doc)
        guard doc != document(id) else { return }
        save(doc)
    }

    // MARK: Places

    /// Remember where the reader is: the global index of the first word on show. Cheap to call on every page change: the
    /// text itself is not written again, only a small file beside it, once reading settles.
    func setPosition(_ id: UUID, position: Int) {
        guard let index = documents.firstIndex(where: { $0.id == id }) else { return }
        let clamped = max(0, min(position, documents[index].wordCount))
        guard documents[index].position != clamped else { return }
        documents[index].position = clamped
        pendingPlaces.insert(id)
        pendingPlaceTask?.cancel()
        pendingPlaceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.flushPendingPosition()
        }
    }

    /// Write remembered places to disk now, and texts that could not be written before. Call when the app leaves the
    /// foreground. What fails stays remembered and is tried again.
    func flushPendingPosition() {
        pendingPlaceTask?.cancel()
        pendingPlaceTask = nil
        for id in unsaved {
            if let doc = document(id) { _ = write(doc) } else { unsaved.remove(id) }
        }
        guard !pendingPlaces.isEmpty else { return }
        let now = Self.now()
        for id in pendingPlaces {
            guard let index = documents.firstIndex(where: { $0.id == id }) else {
                pendingPlaces.remove(id)
                continue
            }
            documents[index].updated = now
            do {
                try store?.savePlace(documents[index].position, for: id, now: now)
                pendingPlaces.remove(id)
            } catch {
                errorMessage = String(localized: "Could not save. Your device may be out of space.")
            }
        }
        documents = Self.newestFirst(documents)
    }

    func setPosition(documentID: UUID, position: Int) {
        setPosition(documentID, position: position)
    }

    /// The end was reached, or the person says so.
    func markFinished(_ id: UUID, _ finished: Bool) {
        edit(id) { $0.finished = finished ? true : nil }
    }

    /// "Mark as not started": back to the first word. Saved places stay.
    func startOver(_ id: UUID) {
        edit(id) {
            $0.position = 0
            $0.finished = nil
        }
    }

    /// Keeps a place of the person's own. The same place twice is one place.
    func savePlace(_ id: UUID, word: Int, snippet: String) {
        edit(id) { doc in
            var places = doc.savedPlaces ?? []
            guard !places.contains(where: { $0.word == word }) else { return }
            places.append(SavedPlace(id: UUID(), word: word, created: Self.now(), snippet: snippet))
            doc.savedPlaces = places.sorted { $0.word < $1.word }
        }
    }

    func removePlace(_ id: UUID, place: UUID) {
        edit(id) { doc in
            let places = (doc.savedPlaces ?? []).filter { $0.id != place }
            doc.savedPlaces = places.isEmpty ? nil : places
        }
    }

    /// An empty name changes nothing.
    func rename(_ id: UUID, to title: String) {
        let name = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard !name.isEmpty else { return }
        edit(id) { $0.title = name }
    }

    func delete(_ id: UUID) {
        pendingPlaces.remove(id)
        unsaved.remove(id)
        reports[id] = nil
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

    // MARK: Free books

    /// The books that come with the app, in shelf order.
    var books: [PictureBook] { catalog }

    func book(_ id: String) -> PictureBook? {
        catalog.first { $0.id == id }
    }

    /// A free book's cover, small enough for a shelf.
    func bookCover(_ id: String) -> UIImage? {
        if let cached = bookCovers[id] { return cached }
        guard let book = book(id), let image = CoverImage.load(BookShelf.url(book.cover, in: id), maxSide: 560) else { return nil }
        bookCovers[id] = image
        return image
    }

    /// The copy a person already has, if the book was opened before.
    func openedBook(_ id: String) -> Document? {
        documents.first { $0.catalogID == id }
    }

    /// The person's copy of a free book. It is made the first time; later it opens where they left it.
    func openBook(_ id: String) -> Document? {
        if let opened = openedBook(id) { return opened }
        guard let book = book(id), let text = BookShelf.text(of: book) else {
            errorMessage = String(localized: "That book could not be opened.")
            return nil
        }
        var doc = Document(title: book.title, text: text, isMarkdown: false)
        doc.catalogID = id
        doc.pictures = book.pictures.isEmpty ? nil : book.pictures
        save(doc)
        return doc
    }

    /// Short texts in the person's language: the samples of version 1.1, now opened only when somebody wants one.
    var shortTexts: [(title: String, text: String, isMarkdown: Bool)] {
        LocalizedContent.samples(for: AppLanguage.code).map { ($0.title, $0.text, $0.isMarkdown) }
    }

    /// Opens a short text, or the copy that is in the library already.
    func openShortText(_ index: Int) -> Document? {
        let texts = shortTexts
        guard texts.indices.contains(index) else { return nil }
        let sample = texts[index]
        // The welcome text has new words since 1.1, so a copy from then is known by its title and by being Markdown, which
        // pasted text never is. It opens where the person left it, and nobody gets a second one.
        if let have = documents.first(where: {
            $0.title == sample.title && $0.isMarkdown == sample.isMarkdown && (sample.isMarkdown || $0.text == sample.text)
        }) { return have }
        let doc = Document(title: sample.title, text: sample.text, isMarkdown: sample.isMarkdown)
        save(doc)
        return doc
    }

    /// Where the picture lies: in the app for a free book, beside the text for the person's own.
    func pictureURL(_ picture: DocumentPicture, of document: Document) -> URL? {
        if let catalogID = document.catalogID, book(catalogID) != nil {
            return BookShelf.url(picture.file, in: catalogID)
        }
        return store?.picturesDirectory(document.id).appendingPathComponent(picture.file)
    }

    // MARK: What was left out

    /// What was left out of this text when it came in, nil when nothing was.
    func report(_ id: UUID) -> ImportCleanup? {
        stored(id)?.cleanup
    }

    /// How many pages the file had, when it was a PDF and something was left out.
    func pageCount(_ id: UUID) -> Int? {
        stored(id)?.pages
    }

    /// True when more than page numbers, running titles and empty pages was left out, so it is worth showing.
    func hasReport(_ id: UUID) -> Bool {
        report(id)?.summary.contains { $0.reason != .pageFurniture && $0.reason != .blankPages } ?? false
    }

    /// Puts parts back or leaves them out again. The place, and the person's own places, move with the text.
    func setPutBack(_ reasons: Set<LeftOutReason>, for id: UUID) {
        guard let old = stored(id), old.cleanup.putBack != reasons, var doc = document(id) else { return }
        var new = old
        new.cleanup.putBack = reasons
        let text = new.cleanup.text()
        // Leaving everything out again can never empty a text.
        guard !LibraryImport.normalize(text).isEmpty else { return }
        // Words are counted the way this text counts them, so a place stays at its word.
        let isMarked = (doc.segmentation ?? Segmentation.none) >= Segmentation.marked
        let isMarkdown = doc.isMarkdown
        let cut = isMarked ? Self.wordStarts(text, markdown: isMarkdown) : (text: text, segmentation: Segmentation.none)
        let count: (String) -> Int = { piece in
            guard isMarked else { return ImportCleanup.words(in: piece) }
            let own = Self.wordStarts(piece, markdown: isMarkdown)
            return TextModel.wordCount(TextModel.blocks(from: own.text, markdown: isMarkdown, segmentation: own.segmentation))
        }
        doc.text = cut.text
        doc.segmentation = cut.segmentation == Segmentation.none ? nil : cut.segmentation
        let blocks = doc.blocks
        doc.wordCount = TextModel.wordCount(blocks)
        doc.position = min(old.cleanup.place(doc.position, movingTo: new.cleanup, counting: count), doc.wordCount)
        doc.savedPlaces = doc.savedPlaces.map { places in
            places.map { place in
                var moved = place
                moved.word = min(old.cleanup.place(place.word, movingTo: new.cleanup, counting: count), max(0, doc.wordCount - 1))
                return moved
            }
        }
        doc.pictures = new.keptPictures
        do {
            try store?.saveParts(try new.encoded(), for: id)
        } catch {
            errorMessage = String(localized: "Could not save. Your device may be out of space.")
            return
        }
        reports[id] = .some(new)
        save(doc)
    }

    private func stored(_ id: UUID) -> StoredCleanup? {
        // Read so that a view showing the report is drawn again after "Put back".
        _ = documents
        if let cached = reports[id] { return cached }
        let found = store?.parts(for: id).flatMap(StoredCleanup.init(data:))
        reports[id] = .some(found)
        return found
    }

    // MARK: Adding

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
        let cut = Self.wordStarts(body, markdown: isMarkdown)
        let doc = Document(title: finalTitle, text: cut.text, isMarkdown: isMarkdown, segmentation: cut.segmentation)
        save(doc)
        return doc
    }

    /// Pages photographed with the camera, already turned into words on this device. The pictures are not kept.
    func addScan(_ pages: [String], title: String) -> Document? {
        let cleanup = PDFTextCleaner.cleanup(
            pages: pages.map { PDFPageText(text: $0, lineSizes: nil) }, outline: [], language: nil)
        let text = LibraryImport.normalize(cleanup.text())
        guard !text.isEmpty else {
            errorMessage = String(localized: "No words were found on that page. Try again with more light.")
            return nil
        }
        let typed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return add(ImportedText(text: text, fileName: "", isMarkdown: false,
                                title: typed.isEmpty ? TextModel.title(from: text, filename: nil) : typed, cleanup: cleanup))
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
            var isHandled = true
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
                    if unsaved.contains(doc.id) {
                        // No room on the device: the item stays in the inbox and comes in next time.
                        documents.removeAll { $0.id == doc.id }
                        unsaved.remove(doc.id)
                        failed += 1
                        isHandled = false
                        break
                    }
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
            // An unusable item is handled too, so it is not tried again on every launch.
            if isHandled { try? inbox.remove(item.id) }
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

    // MARK: Importing

    /// Read a .txt, .md, .epub or .pdf file: one the user picked, or one the system handed over ("Open in"
    /// from another app or Files). Runs off the main thread. Progress and the result are reported through
    /// `isImporting`, `importProgress`, `infoMessage` and `errorMessage`. `completion` runs on the main actor with the new
    /// document, or the failure.
    ///
    /// Books and PDFs are Lagom Plus. Without it the file is still read first, so a file that cannot be read never leads to
    /// an offer. What was read waits in `readyFile`, and `completion` gets `.needsPlus`.
    func importFile(at url: URL, completion: (@MainActor (Result<Document, ImportFailure>) -> Void)? = nil) {
        clearMessages()
        dropReadyFile()
        readTask?.cancel()
        isImporting = true
        let name = url.lastPathComponent
        let read = Task.detached(priority: .userInitiated) { [weak self] in
            LibraryImport.read(url: url) { page, pages in
                Task { @MainActor [weak self] in
                    guard let self, self.isImporting else { return }
                    self.importProgress = ImportProgress(name: name, page: page, pages: pages)
                }
            }
        }
        readTask = read
        Task { [weak self] in
            let result = await read.value
            guard let self else { return }
            // Another file was chosen, or "Cancel" was tapped, in the meantime.
            guard self.readTask == read else { return Self.removeInboxCopy(url) }
            self.readTask = nil
            self.isImporting = false
            self.importProgress = nil
            completion?(self.finishImport(result, from: url))
        }
    }

    /// "Cancel" while a file is read. Nothing is added.
    func cancelImport() {
        readTask?.cancel()
        readTask = nil
        isImporting = false
        importProgress = nil
    }

    private func finishImport(_ result: Result<ImportedText, ImportFailure>, from url: URL) -> Result<Document, ImportFailure> {
        switch result {
        case .failure(let failure):
            Self.removeInboxCopy(url)
            errorMessage = failure.message
            return .failure(failure)
        case .success(let file):
            if LibraryImport.Kind(url: url) != .text && !isPlus {
                let blocks = TextModel.blocks(from: file.text, markdown: file.isMarkdown)
                let opening = blocks.first { !$0.heading && !$0.isPicture && $0.words.count > 5 } ?? blocks.first { !$0.isPicture }
                readyImport = file
                readyCopy = url
                readyFile = ReadyFile(
                    title: Self.title(of: file),
                    cover: file.cover.flatMap(UIImage.init(data:)),
                    pages: file.pages,
                    words: TextModel.readableWordCount(blocks),
                    preview: (opening?.words.prefix(30) ?? []).joined(separator: " ")
                )
                return .failure(.needsPlus)
            }
            Self.removeInboxCopy(url)
            guard let doc = add(file) else { return .failure(.unreadable) }
            infoMessage = String(localized: "Added \u{201C}\(doc.title)\u{201D}.")
            return .success(doc)
        }
    }

    /// Lagom Plus was bought for the file that waits: add it.
    func addReadyFile() -> Document? {
        guard let file = readyImport else { return nil }
        let doc = add(file)
        dropReadyFile()
        return doc
    }

    /// "Not now": forget the file that waits.
    func dropReadyFile() {
        if let readyCopy { Self.removeInboxCopy(readyCopy) }
        readyCopy = nil
        readyImport = nil
        readyFile = nil
    }

    /// Marks where words start in Japanese, Chinese and Thai, which are written without spaces. Any other text comes back as it is.
    private static func wordStarts(_ text: String, markdown: Bool) -> (text: String, segmentation: Int) {
        Segmentation.prepare(text, markdown: markdown) { name in
            Bundle.main.url(forResource: "phrases-\(name)", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
        }
    }

    private static func title(of file: ImportedText) -> String {
        let own = (file.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let title = own.isEmpty ? TextModel.title(from: file.text, filename: file.fileName) : own
        let short = String(title.prefix(80)).trimmingCharacters(in: .whitespacesAndNewlines)
        return short.isEmpty ? String(localized: "Untitled") : short
    }

    /// Adds a file that was read: first its pictures, cover and what was left out, then the text that names them.
    private func add(_ file: ImportedText) -> Document? {
        let body = LibraryImport.normalize(file.text)
        guard !body.isEmpty else {
            errorMessage = String(localized: "There is no text to add.")
            return nil
        }
        let cut = Self.wordStarts(body, markdown: file.isMarkdown)
        var doc = Document(title: Self.title(of: file), text: cut.text, isMarkdown: file.isMarkdown, segmentation: cut.segmentation)
        var pictures: [DocumentPicture] = []
        for (number, picture) in file.pictures.enumerated() {
            let name = String(format: "p%04d.jpg", number + 1)
            // A picture that cannot be written leaves an empty place, never a wrong picture.
            try? store?.savePicture(picture.data, named: name, for: doc.id)
            pictures.append(DocumentPicture(file: name, width: picture.width, height: picture.height,
                                            alt: picture.alt, caption: picture.caption))
        }
        if let cleanup = file.cleanup {
            let kept = StoredCleanup(cleanup: cleanup, pictures: pictures, pages: file.pages)
            doc.pictures = kept.keptPictures
            if !cleanup.summary.isEmpty, let data = try? kept.encoded() {
                try? store?.saveParts(data, for: doc.id)
                reports[doc.id] = .some(kept)
            }
        } else {
            doc.pictures = pictures.isEmpty ? nil : pictures
        }
        if let cover = file.cover {
            // A missing cover is harmless: the title is shown.
            try? store?.saveCover(cover, for: doc.id)
            covers[doc.id] = UIImage(data: cover)
        }
        save(doc)
        return doc
    }

    #if DEBUG
    /// For ShotMode: the same way in as a file that was read.
    func addForShot(_ file: ImportedText) -> Document? { add(file) }
    #endif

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
