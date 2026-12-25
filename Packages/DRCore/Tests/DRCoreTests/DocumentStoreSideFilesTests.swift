import XCTest
@testable import DRCore

/// Places, pictures and import parts beside the JSON file, and what version 1.1 makes of them.
final class DocumentStoreSideFilesTests: XCTestCase {
    private var dir: URL!
    private var store: DocumentStore!
    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        dir = try makeTempDirectory("SideFiles")
        store = try DocumentStore(directory: dir)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    private func document(_ title: String = "T", words: Int = 100, position: Int = 5, updated: Date? = nil) -> Document {
        var doc = Document(title: title, text: Array(repeating: "word", count: words).joined(separator: " "))
        doc.position = position
        doc.created = day
        doc.updated = updated ?? day
        return doc
    }

    private func names() throws -> Set<String> { Set(try FileManager.default.contentsOfDirectory(atPath: dir.path)) }
    private func path(_ doc: Document, _ kind: String) -> URL { dir.appendingPathComponent("\(doc.id.uuidString).\(kind)") }

    // MARK: Places

    func testAPlaceIsKeptWithoutWritingTheText() throws {
        let doc = document()
        try store.save(doc)
        let json = try Data(contentsOf: path(doc, "json"))
        try store.savePlace(42, for: doc.id, now: day.addingTimeInterval(60.7))
        XCTAssertEqual(try Data(contentsOf: path(doc, "json")), json, "the text is not written again")
        XCTAssertEqual(String(decoding: try Data(contentsOf: path(doc, "place")), as: UTF8.self), #"{"date":"2027-01-15T08:01:00Z","word":42}"#)
        for s in [store!, try DocumentStore(directory: dir)] {
            for found in [try s.load(doc.id), try s.list().first] {
                XCTAssertEqual(found?.position, 42)
                XCTAssertEqual(found?.updated, day.addingTimeInterval(60))
                XCTAssertEqual(found?.text, doc.text)
            }
        }
    }

    func testTheLastPlaceCounts() throws {
        let doc = document()
        try store.save(doc)
        for (i, word) in [10, 90, 3, 0].enumerated() {
            try store.savePlace(word, for: doc.id, now: day.addingTimeInterval(Double(i)))
            XCTAssertEqual(try store.load(doc.id)?.position, word)
        }
    }

    func testAFullSaveHoldsThePlaceAndRemovesTheSmallFile() throws {
        var doc = document()
        try store.save(doc)
        try store.savePlace(42, for: doc.id, now: day.addingTimeInterval(60))
        doc = try XCTUnwrap(store.load(doc.id))
        doc.title = "New"
        try store.save(doc)
        XCTAssertEqual(try names(), ["\(doc.id.uuidString).json"])
        XCTAssertEqual(try store.load(doc.id)?.position, 42)
        XCTAssertEqual(try store.load(doc.id)?.title, "New")
    }

    func testAPlaceOlderThanTheTextIsIgnored() throws {
        let doc = document()
        try store.save(doc)
        try store.savePlace(42, for: doc.id, now: day.addingTimeInterval(60))
        // Another version of the app writes the text later and knows nothing of the small file.
        var later = doc
        later.position = 77
        later.updated = day.addingTimeInterval(3_600)
        let other = try makeTempDirectory("Other")
        defer { try? FileManager.default.removeItem(at: other) }
        try DocumentStore(directory: other).save(later)
        try Data(contentsOf: other.appendingPathComponent("\(doc.id.uuidString).json")).write(to: path(doc, "json"))
        XCTAssertEqual(try store.list().first?.position, 77)
        XCTAssertEqual(try store.list().first?.updated, later.updated)
        try store.savePlace(80, for: doc.id, now: day.addingTimeInterval(3_700))
        XCTAssertEqual(try store.load(doc.id)?.position, 80)
    }

    /// Somebody travels, or sets the clock back. The place they read to today must not lose to yesterday's file.
    func testAClockThatWasSetBackLosesNoPlace() throws {
        let doc = document(updated: day)
        try store.save(doc)
        for s in [store!, try DocumentStore(directory: dir)] {      // the second one has never read the file
            try s.savePlace(42, for: doc.id, now: day.addingTimeInterval(-86_400))
            let found = try XCTUnwrap(DocumentStore(directory: dir).load(doc.id))
            XCTAssertEqual(found.position, 42)
            XCTAssertEqual(found.updated, day)
            try s.savePlace(7, for: doc.id, now: day.addingTimeInterval(-90_000))
            XCTAssertEqual(try s.load(doc.id)?.position, 7)
        }
    }

    func testStrangePlaces() throws {
        let doc = document(words: 20)
        try store.save(doc)
        try store.savePlace(-9, for: doc.id, now: day)
        XCTAssertEqual(try store.load(doc.id)?.position, 0)
        try store.savePlace(.max, for: doc.id, now: day)
        XCTAssertEqual(try store.load(doc.id)?.position, 20, "never behind the end")
        for damaged in ["", "{", "[]", #"{"word":3}"#, #"{"word":"3","date":"2030-01-01T00:00:00Z"}"#, "\u{0}\u{1}"] {
            try Data(damaged.utf8).write(to: path(doc, "place"))
            XCTAssertEqual(try store.load(doc.id)?.position, doc.position, "a damaged place changes nothing: \(damaged)")
            XCTAssertEqual(try store.list().count, 1)
        }
    }

    func testNoPlaceForATextThatIsNotThere() throws {
        let doc = document()
        try store.savePlace(4, for: doc.id, now: day)
        XCTAssertEqual(try names(), [])
        try store.save(doc)
        try store.delete(doc.id)
        try store.savePlace(4, for: doc.id, now: day)
        XCTAssertEqual(try names(), [], "a page turned while the text was being deleted")
    }

    func testAPlaceMovesTheTextUpInTheLibrary() throws {
        let a = document("A"), b = document("B", updated: day.addingTimeInterval(10))
        try store.save(a)
        try store.save(b)
        XCTAssertEqual(try store.list().map(\.title), ["B", "A"])
        try store.savePlace(1, for: a.id, now: day.addingTimeInterval(20))
        XCTAssertEqual(try store.list().map(\.title), ["A", "B"])
    }

    // MARK: Unreadable files

    func testUnreadableFilesAreCountedAndKept() throws {
        XCTAssertEqual(store.unreadableCount, 0)
        let doc = document()
        try store.save(doc)
        let broken = UUID().uuidString, swapped = UUID().uuidString
        try Data("{ not json".utf8).write(to: dir.appendingPathComponent("\(broken).json"))
        try Data(contentsOf: path(doc, "json")).write(to: dir.appendingPathComponent("\(swapped).json"))    // another text's id
        try Data("{}".utf8).write(to: dir.appendingPathComponent("notes.json"))
        try Data([1, 2]).write(to: dir.appendingPathComponent("\(broken).cover"))
        XCTAssertEqual(store.unreadableCount, 0, "counted by list()")
        XCTAssertEqual(try store.list().map(\.id), [doc.id])
        XCTAssertEqual(store.unreadableCount, 2, "a stray file is not a text")
        XCTAssertEqual(try names().count, 5, "nothing is deleted")
        try FileManager.default.removeItem(at: dir.appendingPathComponent("\(swapped).json"))
        _ = try store.list()
        XCTAssertEqual(store.unreadableCount, 1)
        try FileManager.default.removeItem(at: dir)
        XCTAssertEqual(try store.list(), [])
        XCTAssertEqual(store.unreadableCount, 0)
    }

    // MARK: Pictures and parts

    func testPicturesAndPartsComeBeforeTheTextAndGoWithIt() throws {
        let doc = document()
        try store.savePicture(Data([1, 2, 3]), named: "p0001.jpg", for: doc.id)
        try store.savePicture(Data([4]), named: "p0002.png", for: doc.id)
        try store.saveParts(Data("[1]".utf8), for: doc.id)
        try store.saveCover(Data([9]), for: doc.id)
        XCTAssertEqual(try store.list(), [], "not a text yet")
        XCTAssertEqual(store.unreadableCount, 0)
        try store.save(doc)
        try store.savePlace(3, for: doc.id, now: day)
        XCTAssertEqual(try store.list().map(\.id), [doc.id])
        XCTAssertEqual(store.picture(named: "p0001.jpg", for: doc.id), Data([1, 2, 3]))
        XCTAssertEqual(try Data(contentsOf: store.picturesDirectory(doc.id).appendingPathComponent("p0002.png")), Data([4]))
        XCTAssertEqual(store.parts(for: doc.id), Data("[1]".utf8))
        XCTAssertEqual(Set(try names().map { ($0 as NSString).pathExtension }), ["json", "cover", "parts", "pictures", "place"])
        try store.savePicture(Data([5]), named: "p0001.jpg", for: doc.id)
        XCTAssertEqual(store.picture(named: "p0001.jpg", for: doc.id), Data([5]))
        try store.save(doc)
        XCTAssertNotNil(store.picture(named: "p0002.png", for: doc.id), "a save keeps the pictures")
        XCTAssertNotNil(store.parts(for: doc.id))

        let other = document("Other")
        try store.savePicture(Data([7]), named: "p0001.jpg", for: other.id)
        try store.save(other)
        try store.delete(doc.id)
        XCTAssertEqual(try names(), ["\(other.id.uuidString).json", "\(other.id.uuidString).pictures"])
        XCTAssertNil(store.picture(named: "p0001.jpg", for: doc.id))
        XCTAssertNil(store.parts(for: doc.id))
        XCTAssertEqual(store.picture(named: "p0001.jpg", for: other.id), Data([7]))
    }

    func testAnImportThatWasCancelledLeavesNothing() throws {
        let id = UUID()
        try store.savePicture(Data([1]), named: "p0001.jpg", for: id)
        try store.saveParts(Data([1]), for: id)
        try store.saveCover(Data([1]), for: id)
        try store.delete(id)
        XCTAssertEqual(try names(), [])
        XCTAssertNoThrow(try store.delete(id))
    }

    func testOnlyPlainPictureNames() throws {
        let id = UUID()
        for name in ["p0001.jpg", "A-b_c.9.webp", "x", String(repeating: "a", count: 120)] {
            XCTAssertTrue(DocumentStore.isPictureName(name), name)
            XCTAssertNoThrow(try store.savePicture(Data([1]), named: name, for: id))
            XCTAssertEqual(store.picture(named: name, for: id), Data([1]))
            XCTAssertEqual(store.pictureURL(named: name, for: id)?.deletingLastPathComponent().lastPathComponent, "\(id.uuidString).pictures")
        }
        for name in ["", ".", "..", ".hidden", "../x.json", "a/b.jpg", "a\\b.jpg", "/etc/hosts", "a b.jpg", "é.jpg", "a\u{0}b", "a\nb", "a:b", "%2e%2e", "~", String(repeating: "a", count: 121)] {
            XCTAssertFalse(DocumentStore.isPictureName(name), name)
            XCTAssertThrowsError(try store.savePicture(Data([1]), named: name, for: id)) { XCTAssertEqual($0 as? DocumentStoreError, .badPictureName) }
            XCTAssertNil(store.picture(named: name, for: id))
            XCTAssertNil(store.pictureURL(named: name, for: id))
        }
        XCTAssertEqual(try names(), ["\(id.uuidString).pictures"])
        XCTAssertNil(store.picture(named: "missing.jpg", for: id))
    }

    func testTheFolderIsMadeAgainWhenItHasGone() throws {
        let doc = document()
        try FileManager.default.removeItem(at: dir)
        XCTAssertNil(store.parts(for: doc.id))
        XCTAssertNoThrow(try store.savePlace(3, for: doc.id, now: day))
        try store.savePicture(Data([1]), named: "a.jpg", for: doc.id)
        try FileManager.default.removeItem(at: dir)
        try store.saveParts(Data([2]), for: doc.id)
        try store.save(doc)
        XCTAssertEqual(try store.list().count, 1)
    }

    func testManyThreadsAtOnce() throws {
        let docs = (0..<6).map { document("D\($0)", words: 400, position: 0) }
        for d in docs { try store.save(d) }
        let store = store!, day = day
        DispatchQueue.concurrentPerform(iterations: 120) { i in
            let d = docs[i % 6]
            try? store.savePlace(i, for: d.id, now: day.addingTimeInterval(Double(i)))
            if i % 10 == 0 { _ = try? store.list() }
            if i % 15 == 0 { try? store.savePicture(Data([UInt8(i)]), named: "p\(i).jpg", for: d.id) }
        }
        XCTAssertEqual(try store.list().count, 6)
        for (n, d) in docs.enumerated() { XCTAssertEqual((try store.load(d.id)?.position ?? -1) % 6, n) }
    }

    /// Turning a page in a long book must not feel like saving a long book.
    func testAPlaceIsQuickInABookOf5MB() throws {
        var doc = Document(title: "Long", text: "one")
        doc.text = String(repeating: "word and word. ", count: 340_000)
        doc.wordCount = 1_020_000
        try store.save(doc)
        let started = Date()
        for i in 0..<100 { try store.savePlace(i * 9, for: doc.id, now: day.addingTimeInterval(Double(i))) }
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
        XCTAssertLessThan(try Data(contentsOf: path(doc, "place")).count, 80)
    }

    // MARK: Version 1.1 on the same folder

    /// How version 1.1 reads a text and lists the folder, copied from its source.
    private struct OldApp {
        struct Doc: Codable, Equatable {
            var id: UUID, title: String, text: String, isMarkdown: Bool, wordCount: Int, position: Int, created: Date, updated: Date
        }
        let dir: URL

        func list() throws -> [Doc] {
            let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
            return try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
                .filter { $0.pathExtension.lowercased() == "json" }
                .compactMap { url in
                    guard let doc = try? d.decode(Doc.self, from: Data(contentsOf: url)),
                          url.deletingPathExtension().lastPathComponent.lowercased() == doc.id.uuidString.lowercased() else { return nil }
                    return doc
                }
                .sorted { $0.updated > $1.updated }
        }

        func save(_ doc: Doc) throws {
            let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            try e.encode(doc).write(to: dir.appendingPathComponent(doc.id.uuidString + ".json"), options: .atomic)
        }
    }

    func testVersion11StillReadsTheFolder() throws {
        var book = document("Book")
        book.text = "The boat\n\n\u{FFFC}\n\nA boy sees it."
        book.wordCount = 7
        book.position = 2
        book.pictures = [DocumentPicture(file: "p0001.jpg", width: 4, height: 3, alt: "A boat")]
        book.savedPlaces = [SavedPlace(word: 3, created: day, snippet: "A boy")]
        book.finished = true
        book.catalogID = "boat"
        book.segmentation = 1
        try store.savePicture(Data([1]), named: "p0001.jpg", for: book.id)
        try store.saveParts(Data([1]), for: book.id)
        try store.save(book)
        try store.savePlace(6, for: book.id, now: day.addingTimeInterval(60))
        let plain = document("Plain", updated: day.addingTimeInterval(-60))
        try store.save(plain)

        // It shows every text, at the place of the last full save, and does not see the other files.
        let old = OldApp(dir: dir)
        var seen = try old.list()
        XCTAssertEqual(seen.map(\.title), ["Book", "Plain"])
        XCTAssertEqual(seen.map(\.text), [book.text, plain.text])
        XCTAssertEqual(seen.map(\.position), [2, plain.position])

        // It reads on and saves. Its own place is the newer one, and the new fields are gone, but no text and no place is.
        seen[0].position = 5
        seen[0].updated = day.addingTimeInterval(600)
        try old.save(seen[0])
        let back = try XCTUnwrap(DocumentStore(directory: dir).load(book.id))
        XCTAssertEqual(back.position, 5)
        XCTAssertEqual(back.text, book.text)
        XCTAssertNil(back.pictures)
        XCTAssertNotNil(store.picture(named: "p0001.jpg", for: book.id))
    }
}
