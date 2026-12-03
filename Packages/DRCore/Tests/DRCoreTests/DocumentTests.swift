import XCTest
@testable import DRCore

final class DocumentTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws { dir = try makeTempDirectory("DRDocs") }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    // MARK: Document

    func testDocumentBasics() {
        let d = Document(title: "T", text: "a b c\n\nd e")
        XCTAssertEqual(d.wordCount, 5)
        XCTAssertEqual(d.blocks.count, 2)
        XCTAssertEqual(d.position, 0)
        XCTAssertEqual(d.progress, 0)
        XCTAssertFalse(d.isMarkdown)
        XCTAssertEqual(d.created, d.updated)
        XCTAssertNotEqual(Document(title: "T", text: "x").id, d.id)
    }

    func testMarkdownFlagChangesWordCount() {
        let md = Document(title: "M", text: "## Head\n\n**bold** text", isMarkdown: true)
        XCTAssertEqual(md.wordCount, 3)
        XCTAssertTrue(md.isMarkdown)
        let plain = Document(title: "P", text: "## Head\n\n**bold** text")
        XCTAssertEqual(plain.wordCount, 3)
    }

    func testProgressIsClamped() {
        var d = Document(title: "T", text: "a b c d e")
        d.position = 2
        XCTAssertEqual(d.progress, 0.4, accuracy: 1e-12)
        d.position = 99
        XCTAssertEqual(d.progress, 1)
        d.position = -4
        XCTAssertEqual(d.progress, 0)
        let empty = Document(title: "E", text: "")
        XCTAssertEqual(empty.wordCount, 0)
        XCTAssertEqual(empty.progress, 0)
    }

    func testDocumentRoundTripAndISO8601Dates() throws {
        var d = Document(title: "Round", text: "one two", isMarkdown: true)
        d.position = 1
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let data = try enc.encode(d)
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertNotNil(json.range(of: #"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z"#, options: .regularExpression))
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try dec.decode(Document.self, from: data), d)
    }

    func testDecodingOldOrMinimalFilesUsesDefaults() throws {
        let id = UUID()
        let json = #"{"id":"\#(id.uuidString)","text":"alpha beta gamma"}"#
        let d = try JSONDecoder().decode(Document.self, from: Data(json.utf8))
        XCTAssertEqual(d.id, id)
        XCTAssertEqual(d.title, "Untitled")
        XCTAssertEqual(d.wordCount, 3)
        XCTAssertEqual(d.position, 0)
        XCTAssertFalse(d.isMarkdown)
        XCTAssertThrowsError(try JSONDecoder().decode(Document.self, from: Data(#"{"text":"no id"}"#.utf8)))
    }

    // MARK: Store

    func testInitCreatesTheDirectory() throws {
        let nested = dir.appendingPathComponent("a/b/c", isDirectory: true)
        _ = try DocumentStore(directory: nested)
        var isDir: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: nested.path, isDirectory: &isDir))
        XCTAssertTrue(isDir.boolValue)
    }

    func testSaveLoadDelete() throws {
        let store = try DocumentStore(directory: dir)
        let d = Document(title: "Hello", text: "Hello wörld 😀 日本語")
        try store.save(d)
        XCTAssertEqual(try store.load(d.id), d)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("\(d.id.uuidString).json").path))
        try store.delete(d.id)
        XCTAssertNil(try store.load(d.id))
        XCTAssertNoThrow(try store.delete(d.id), "deleting twice is fine")
        XCTAssertNil(try store.load(UUID()))
    }

    func testSaveOverwritesInPlace() throws {
        let store = try DocumentStore(directory: dir)
        var d = Document(title: "V1", text: "one")
        try store.save(d)
        d.title = "V2"; d.position = 0; d.text = "one two"
        try store.save(d)
        XCTAssertEqual(try store.load(d.id)?.title, "V2")
        XCTAssertEqual(try store.list().count, 1)
    }

    func testListIsNewestUpdatedFirst() throws {
        let store = try DocumentStore(directory: dir)
        var a = Document(title: "A", text: "a"), b = Document(title: "B", text: "b"), c = Document(title: "C", text: "c")
        a.updated = Date(timeIntervalSince1970: 1_000)
        b.updated = Date(timeIntervalSince1970: 3_000)
        c.updated = Date(timeIntervalSince1970: 2_000)
        for d in [a, b, c] { try store.save(d) }
        XCTAssertEqual(try store.list().map(\.title), ["B", "C", "A"])
    }

    func testListTieBreakIsStable() throws {
        let store = try DocumentStore(directory: dir)
        var x = Document(title: "Beta", text: "x"), y = Document(title: "Alpha", text: "y")
        let t = Date(timeIntervalSince1970: 5_000)
        x.created = t; x.updated = t; y.created = t; y.updated = t
        try store.save(x); try store.save(y)
        XCTAssertEqual(try store.list().map(\.title), ["Alpha", "Beta"])
    }

    func testCorruptFilesAreSkippedNotFatal() throws {
        let store = try DocumentStore(directory: dir)
        let good = Document(title: "Good", text: "fine text")
        try store.save(good)
        try Data("{ not json".utf8).write(to: dir.appendingPathComponent("\(UUID().uuidString).json"))
        try Data().write(to: dir.appendingPathComponent("\(UUID().uuidString).json"))
        try Data(#"{"hello":"world"}"#.utf8).write(to: dir.appendingPathComponent("\(UUID().uuidString).json"))
        try Data("not a doc".utf8).write(to: dir.appendingPathComponent("notes.txt"))
        try Data(#"{"id":"\#(UUID().uuidString)","text":"misnamed"}"#.utf8).write(to: dir.appendingPathComponent("wrongname.json"))
        let listed = try store.list()
        XCTAssertEqual(listed.map(\.title), ["Good"])
    }

    func testLoadOfACorruptFileIsNilNotAThrow() throws {
        let store = try DocumentStore(directory: dir)
        let id = UUID()
        try Data("garbage".utf8).write(to: dir.appendingPathComponent("\(id.uuidString).json"))
        XCTAssertNil(try store.load(id))
    }

    func testFractionalSecondDatesInFilesAreAccepted() throws {
        let store = try DocumentStore(directory: dir)
        let id = UUID()
        let json = #"{"id":"\#(id.uuidString)","text":"a b","title":"F","created":"2026-01-02T03:04:05.678Z","updated":"2026-01-02T03:04:06Z"}"#
        try Data(json.utf8).write(to: dir.appendingPathComponent("\(id.uuidString).json"))
        let d = try XCTUnwrap(try store.load(id))
        XCTAssertEqual(d.created.timeIntervalSince1970, 1_767_323_045.678, accuracy: 0.001)
        XCTAssertEqual(d.updated.timeIntervalSince1970, 1_767_323_046, accuracy: 0.001)
    }

    func testEmptyDirectoryListsNothing() throws {
        XCTAssertEqual(try DocumentStore(directory: dir).list(), [])
    }

    func testConcurrentSavesDoNotCorruptAnything() throws {
        let store = try DocumentStore(directory: dir)
        let docs = (0..<40).map { Document(title: "Doc \($0)", text: String(repeating: "word ", count: 200 + $0)) }
        DispatchQueue.concurrentPerform(iterations: docs.count) { i in
            try? store.save(docs[i])
            try? store.save(docs[i])
        }
        let listed = try store.list()
        XCTAssertEqual(listed.count, docs.count)
        XCTAssertEqual(Set(listed.map(\.id)), Set(docs.map(\.id)))
    }

    func testDefaultStoreLivesUnderApplicationSupport() throws {
        #if os(Linux)
        let data = try makeTempDirectory("DRXDG")
        defer { try? FileManager.default.removeItem(at: data) }
        let old = ProcessInfo.processInfo.environment["XDG_DATA_HOME"]
        setenv("XDG_DATA_HOME", data.path, 1)
        defer { if let old { setenv("XDG_DATA_HOME", old, 1) } else { unsetenv("XDG_DATA_HOME") } }
        #endif
        let store = try DocumentStore.defaultStore()
        XCTAssertTrue(store.directory.path.hasSuffix("DyslexiaRead/Library"), store.directory.path)
        var isDir: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.directory.path, isDirectory: &isDir))
        XCTAssertTrue(isDir.boolValue)
        #if os(Linux)
        XCTAssertTrue(store.directory.path.hasPrefix(data.path), "Linux honours XDG_DATA_HOME: \(store.directory.path)")
        #endif
    }
}
