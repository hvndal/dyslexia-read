import XCTest
@testable import DRCore

final class SharedInboxTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("DRInbox-\(UUID().uuidString)", isDirectory: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    // MARK: SharedInbox

    func testMissingFolderIsEmpty() throws {
        XCTAssertEqual(try SharedInbox(directory: dir).pending(), [])
    }

    func testAddCreatesFolderAndRoundTrips() throws {
        let inbox = SharedInbox(directory: dir)
        let item = InboxItem(title: "Hello", text: "Some shared text.\n\nSecond paragraph.", created: Date(timeIntervalSince1970: 1_700_000_000.25))
        try inbox.add(item)
        let got = try inbox.pending()
        XCTAssertEqual(got, [item])
        XCTAssertFalse(got[0].isMarkdown)
    }

    func testPendingIsOldestFirst() throws {
        let inbox = SharedInbox(directory: dir)
        let b = InboxItem(title: "b", text: "two", created: Date(timeIntervalSince1970: 200))
        let a = InboxItem(title: "a", text: "one", created: Date(timeIntervalSince1970: 100))
        let c = InboxItem(title: "c", text: "three", created: Date(timeIntervalSince1970: 300))
        for item in [b, c, a] { try inbox.add(item) }
        XCTAssertEqual(try inbox.pending().map(\.title), ["a", "b", "c"])
    }

    func testRemoveAndRemoveMissing() throws {
        let inbox = SharedInbox(directory: dir)
        let one = InboxItem(title: "1", text: "x")
        let two = InboxItem(title: "2", text: "y", created: Date(timeIntervalSinceNow: 5))
        try inbox.add(one); try inbox.add(two)
        try inbox.remove(one.id)
        XCTAssertEqual(try inbox.pending().map(\.id), [two.id])
        XCTAssertNoThrow(try inbox.remove(one.id))
    }

    func testRefusesEmptyText() throws {
        let inbox = SharedInbox(directory: dir)
        XCTAssertThrowsError(try inbox.add(InboxItem(title: "t", text: "  \n\t "))) {
            XCTAssertEqual($0 as? SharedInboxError, .emptyText)
        }
        XCTAssertEqual(try inbox.pending(), [])
    }

    func testCapsTextAtFiveMegabytes() throws {
        let inbox = SharedInbox(directory: dir)
        let atCap = String(repeating: "a", count: SharedInbox.maxTextBytes)
        XCTAssertNoThrow(try inbox.add(InboxItem(title: "ok", text: atCap)))
        let over = String(repeating: "a", count: SharedInbox.maxTextBytes + 1)
        XCTAssertThrowsError(try inbox.add(InboxItem(title: "big", text: over))) {
            XCTAssertEqual($0 as? SharedInboxError, .tooLarge)
        }
        XCTAssertEqual(try inbox.pending().count, 1)
        // The cap counts bytes, not characters: 3-byte characters hit it sooner.
        let wide = String(repeating: "\u{20AC}", count: SharedInbox.maxTextBytes / 3 + 1)
        XCTAssertThrowsError(try inbox.add(InboxItem(title: "wide", text: wide)))
    }

    func testCorruptAndForeignFilesAreSkipped() throws {
        let inbox = SharedInbox(directory: dir)
        let good = InboxItem(title: "good", text: "fine", created: Date(timeIntervalSince1970: 1_700_000_000))
        try inbox.add(good)
        try Data("{ not json".utf8).write(to: dir.appendingPathComponent("\(UUID().uuidString).json"))
        try Data("hello".utf8).write(to: dir.appendingPathComponent("notes.txt"))
        try Data("{}".utf8).write(to: dir.appendingPathComponent("\(UUID().uuidString).json"))
        // Valid JSON whose id does not match its file name is not trusted either.
        let other = InboxItem(title: "renamed", text: "x")
        let data = try JSONEncoder().encode(other)
        try data.write(to: dir.appendingPathComponent("\(UUID().uuidString).json"))
        XCTAssertEqual(try inbox.pending(), [good])
    }

    func testAppGroupDirectoryIsNilWithoutEntitlement() {
        #if !canImport(Darwin)
        XCTAssertNil(SharedInbox.appGroupDirectory())
        XCTAssertNil(SharedInbox.appGroup())
        #endif
        XCTAssertEqual(SharedInbox.appGroupID, "group.com.dyslexiaread.app")
    }

    // MARK: ShareText.clean

    func testTrimAndLineBreaks() {
        let r = ShareText.clean("\u{FEFF}  \r\nFirst line\r\nSecond\rThird\u{2028}Fourth  \n\n")
        XCTAssertEqual(r.text, "First line\nSecond\nThird\nFourth")
        XCTAssertEqual(r.title, "First line")
    }

    func testBlankRunsCollapse() {
        XCTAssertEqual(ShareText.clean("a\n\n\n\n\nb").text, "a\n\nb")
        XCTAssertEqual(ShareText.clean("a\n\nb").text, "a\n\nb")
    }

    func testDropsTrailingURLLineWhenOtherTextExists() {
        let r = ShareText.clean("Great read on sleep habits.\nhttps://example.com/p/123?x=1\n")
        XCTAssertEqual(r.text, "Great read on sleep habits.")
        XCTAssertEqual(r.title, "Great read on sleep habits.")
    }

    func testDropsSeveralTrailingURLLines() {
        let r = ShareText.clean("Post text\n\nhttps://a.example/x\nhttp://b.example/y")
        XCTAssertEqual(r.text, "Post text")
    }

    func testKeepsURLWhenItIsTheOnlyText() {
        let r = ShareText.clean("https://example.com/only")
        XCTAssertEqual(r.text, "https://example.com/only")
        XCTAssertEqual(ShareText.clean("https://a.example/1\nhttps://a.example/2").text, "https://a.example/1\nhttps://a.example/2")
    }

    func testKeepsURLInsideALineAndLeadingURLLine() {
        XCTAssertEqual(ShareText.clean("See https://example.com for more").text, "See https://example.com for more")
        XCTAssertEqual(ShareText.clean("Words here https://example.com").text, "Words here https://example.com")
        // A URL line that is not last stays.
        XCTAssertEqual(ShareText.clean("https://example.com\nThen text").text, "https://example.com\nThen text")
    }

    func testTitleIsFirstNonEmptyLineAndCapped() {
        XCTAssertEqual(ShareText.clean("\n\n  Heading  \nbody").title, "Heading")
        let long = String(repeating: "word ", count: 40)
        let t = ShareText.clean(long).title
        XCTAssertLessThanOrEqual(t.count, 60)
        XCTAssertTrue(long.hasPrefix(t))
        XCTAssertFalse(t.hasSuffix(" "))
        XCTAssertEqual(ShareText.clean(String(repeating: "\u{1F600}", count: 100)).title.count, 60)
    }

    func testEmptyInput() {
        let r = ShareText.clean(" \r\n\t \u{0}")
        XCTAssertEqual(r.text, "")
        XCTAssertEqual(r.title, "")
    }

    func testIsBareURL() {
        XCTAssertTrue(ShareText.isBareURL("https://example.com/a?b=c"))
        XCTAssertTrue(ShareText.isBareURL("  HTTP://Example.com \n"))
        XCTAssertFalse(ShareText.isBareURL("https://example.com and words"))
        XCTAssertFalse(ShareText.isBareURL("example.com"))
        XCTAssertFalse(ShareText.isBareURL("ftp://example.com"))
        XCTAssertFalse(ShareText.isBareURL("https://"))
        XCTAssertFalse(ShareText.isBareURL(""))
    }
}
