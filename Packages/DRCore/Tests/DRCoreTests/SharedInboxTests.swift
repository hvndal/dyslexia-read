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
        XCTAssertEqual(SharedInbox.appGroupID, "group.com.lagomreader.app")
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

    // MARK: Links in the inbox

    private func writeRaw(_ json: String, id: UUID) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: dir.appendingPathComponent("\(id.uuidString).json"))
    }

    func testFileWrittenBeforeLinksExistedStillDecodesAsText() throws {
        let id = UUID()
        try writeRaw(#"{"id":"\#(id.uuidString)","title":"Old","text":"Body text.","created":1700000000250,"isMarkdown":true}"#, id: id)
        let got = try SharedInbox(directory: dir).pending()
        XCTAssertEqual(got.count, 1)
        XCTAssertEqual(got[0].title, "Old")
        XCTAssertEqual(got[0].text, "Body text.")
        XCTAssertTrue(got[0].isMarkdown)
        XCTAssertEqual(got[0].kind, .text)
        XCTAssertNil(got[0].url)
        XCTAssertEqual(got[0].created, Date(timeIntervalSince1970: 1_700_000_000.25))
    }

    func testTolerantDecodingOfMissingAndFutureFields() throws {
        let a = UUID(), b = UUID(), c = UUID()
        // No isMarkdown, no title: defaults. Future kind and a url of the wrong type: read as text with no url.
        try writeRaw(#"{"id":"\#(a.uuidString)","text":"x","created":1000}"#, id: a)
        try writeRaw(#"{"id":"\#(b.uuidString)","title":"t","text":"y","created":2000,"kind":"image","url":7}"#, id: b)
        // A kind of the wrong type reads as text too.
        try writeRaw(#"{"id":"\#(c.uuidString)","title":"t","text":"z","created":3000,"kind":5}"#, id: c)
        let got = try SharedInbox(directory: dir).pending()
        XCTAssertEqual(got.map(\.text), ["x", "y", "z"])
        XCTAssertEqual(got.map(\.kind), [.text, .text, .text])
        XCTAssertEqual(got.map(\.isMarkdown), [false, false, false])
        XCTAssertEqual(got.map(\.title), ["", "t", "t"])
        XCTAssertEqual(got.compactMap(\.url), [])
    }

    func testDamagedFilesStaySkipped() throws {
        let noText = UUID(), noID = UUID(), noDate = UUID(), linkNoURL = UUID(), linkBadURL = UUID()
        try writeRaw(#"{"id":"\#(noText.uuidString)","title":"t","created":1}"#, id: noText)            // text item without text
        try writeRaw(#"{"title":"t","text":"x","created":1}"#, id: noID)
        try writeRaw(#"{"id":"\#(noDate.uuidString)","title":"t","text":"x"}"#, id: noDate)
        try writeRaw(#"{"id":"\#(linkNoURL.uuidString)","title":"t","created":1,"kind":"link"}"#, id: linkNoURL)
        try writeRaw(#"{"id":"\#(linkBadURL.uuidString)","title":"t","created":1,"kind":"link","url":"javascript:alert(1)"}"#, id: linkBadURL)
        XCTAssertEqual(try SharedInbox(directory: dir).pending(), [])
    }

    func testLinkItemRoundTripsWithEmptyText() throws {
        let inbox = SharedInbox(directory: dir)
        let item = InboxItem(link: "https://x.com/jack/status/20", created: Date(timeIntervalSince1970: 1_700_000_000.5))
        XCTAssertEqual(item.kind, .link)
        XCTAssertEqual(item.text, "")
        XCTAssertEqual(item.title, "x.com")
        try inbox.add(item)
        XCTAssertEqual(try inbox.pending(), [item])
    }

    func testLinkItemMayCarryTheSharedWords() throws {
        let inbox = SharedInbox(directory: dir)
        // A date with whole milliseconds: the file stores milliseconds, so a finer date would not round-trip exactly.
        let item = InboxItem(link: "https://example.com/p/1", title: "A post", text: "Look at this one", created: Date(timeIntervalSince1970: 1_700_000_001.5))
        try inbox.add(item)
        let got = try inbox.pending()
        XCTAssertEqual(got, [item])
        XCTAssertEqual(got[0].title, "A post")
        XCTAssertEqual(got[0].text, "Look at this one")
    }

    func testLinkItemNeedsAUsableLink() throws {
        let inbox = SharedInbox(directory: dir)
        func link(_ url: String?) -> InboxItem { InboxItem(title: "t", text: "", url: url, kind: .link) }
        for bad: String? in [nil, "", "  ", "example.com/a", "ftp://example.com/a", "javascript:alert(1)", "https://", "https://a.example/with space"] {
            XCTAssertThrowsError(try inbox.add(link(bad)), "\(bad ?? "nil")") {
                XCTAssertEqual($0 as? SharedInboxError, .invalidLink)
            }
        }
        let tooLong = "https://example.com/" + String(repeating: "a", count: SharedInbox.maxURLLength)
        XCTAssertThrowsError(try inbox.add(link(tooLong))) { XCTAssertEqual($0 as? SharedInboxError, .invalidLink) }
        let atLimit = "https://example.com/" + String(repeating: "a", count: SharedInbox.maxURLLength - "https://example.com/".count)
        XCTAssertEqual(atLimit.count, SharedInbox.maxURLLength)
        XCTAssertNoThrow(try inbox.add(link(atLimit)))
        XCTAssertEqual(try inbox.pending().count, 1)
    }

    func testTextItemMayCarryItsSourceLink() throws {
        let inbox = SharedInbox(directory: dir)
        try inbox.add(InboxItem(title: "t", text: "Some words.", url: "  https://example.com/a?b=c \n"))
        let got = try inbox.pending()
        XCTAssertEqual(got.first?.url, "https://example.com/a?b=c")   // stored without the white space
        XCTAssertEqual(got.first?.kind, .text)
        XCTAssertThrowsError(try inbox.add(InboxItem(title: "t", text: "More.", url: "not a link"))) {
            XCTAssertEqual($0 as? SharedInboxError, .invalidLink)
        }
        XCTAssertEqual(try inbox.pending().count, 1)
    }

    func testTextItemStillNeedsTextAndLinkItemTextIsStillCapped() throws {
        let inbox = SharedInbox(directory: dir)
        XCTAssertThrowsError(try inbox.add(InboxItem(title: "t", text: " \n", url: "https://example.com/a"))) {
            XCTAssertEqual($0 as? SharedInboxError, .emptyText)   // a link does not make empty text acceptable
        }
        let over = String(repeating: "a", count: SharedInbox.maxTextBytes + 1)
        XCTAssertThrowsError(try inbox.add(InboxItem(link: "https://example.com/a", text: over))) {
            XCTAssertEqual($0 as? SharedInboxError, .tooLarge)
        }
        XCTAssertEqual(try inbox.pending(), [])
    }

    func testEncodedFileShape() throws {
        let inbox = SharedInbox(directory: dir)
        let plain = InboxItem(title: "t", text: "x")
        let link = InboxItem(link: "https://example.com/a")
        try inbox.add(plain); try inbox.add(link)
        func object(_ id: UUID) throws -> [String: Any] {
            let data = try Data(contentsOf: dir.appendingPathComponent("\(id.uuidString).json"))
            return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        let p = try object(plain.id), l = try object(link.id)
        XCTAssertEqual(p["kind"] as? String, "text")
        XCTAssertNil(p["url"])
        XCTAssertEqual(l["kind"] as? String, "link")
        XCTAssertEqual(l["url"] as? String, "https://example.com/a")
        // The keys older code reads are all still written.
        for key in ["id", "title", "text", "created", "isMarkdown"] { XCTAssertNotNil(p[key], key); XCTAssertNotNil(l[key], key) }
    }

    func testExistingInitializerStillWorks() {
        let item = InboxItem(id: UUID(), title: "t", text: "x", created: Date(timeIntervalSince1970: 5), isMarkdown: true)
        XCTAssertEqual(item.kind, .text)
        XCTAssertNil(item.url)
        XCTAssertTrue(item.isMarkdown)
        XCTAssertEqual(InboxItem.Kind.link, InboxItemKind.link)
    }

    func testLinkItemsSortWithTextItemsByDate() throws {
        let inbox = SharedInbox(directory: dir)
        let t = InboxItem(title: "text", text: "x", created: Date(timeIntervalSince1970: 200))
        let l = InboxItem(link: "https://example.com/a", created: Date(timeIntervalSince1970: 100))
        try inbox.add(t); try inbox.add(l)
        XCTAssertEqual(try inbox.pending().map(\.kind), [.link, .text])
    }

    // MARK: ShareText links

    func testLinksInText() {
        XCTAssertEqual(ShareText.links(in: "no links here"), [])
        XCTAssertEqual(ShareText.links(in: ""), [])
        XCTAssertEqual(ShareText.links(in: "See https://a.example/x, then (https://b.example/y). Also <http://c.example/z>!"),
                       ["https://a.example/x", "https://b.example/y", "http://c.example/z"])
        XCTAssertEqual(ShareText.links(in: "https://a.example/x\nhttps://a.example/x\nhttps://a.example/y"),
                       ["https://a.example/x", "https://a.example/y"])
        XCTAssertEqual(ShareText.links(in: "\u{201C}https://a.example/q?x=1&y=2\u{201D} \u{2026}"), ["https://a.example/q?x=1&y=2"])
        // Not links: other schemes, bare host names, a scheme with no host.
        XCTAssertEqual(ShareText.links(in: "ftp://a.example mailto:a@b.example example.com https://"), [])
    }

    func testClosingBracketStaysWhenTheLinkOpenedOne() {
        XCTAssertEqual(ShareText.firstLink(in: "Read https://en.wikipedia.org/wiki/Foo_(bar)."), "https://en.wikipedia.org/wiki/Foo_(bar)")
        XCTAssertEqual(ShareText.firstLink(in: "(https://en.wikipedia.org/wiki/Foo_(bar))"), "https://en.wikipedia.org/wiki/Foo_(bar)")
        XCTAssertEqual(ShareText.firstLink(in: "(https://a.example/x)"), "https://a.example/x")
    }

    func testFirstLink() {
        XCTAssertEqual(ShareText.firstLink(in: "Words then HTTPS://A.example/x and https://b.example"), "HTTPS://A.example/x")
        XCTAssertNil(ShareText.firstLink(in: "words only"))
        XCTAssertEqual(ShareText.firstLink(in: "\u{FEFF}\u{0}https://a.example/\u{0}x"), "https://a.example/x")
    }

    func testLinkOnly() {
        XCTAssertEqual(ShareText.linkOnly("https://x.com/jack/status/20"), "https://x.com/jack/status/20")
        XCTAssertEqual(ShareText.linkOnly("  \r\nhttps://x.com/jack/status/20?s=20\r\n "), "https://x.com/jack/status/20?s=20")
        XCTAssertEqual(ShareText.linkOnly("<https://a.example/x>"), "https://a.example/x")
        XCTAssertEqual(ShareText.linkOnly("https://a.example/x.") , "https://a.example/x")
        // The same link twice is still just that link.
        XCTAssertEqual(ShareText.linkOnly("https://a.example/x\nhttps://a.example/x"), "https://a.example/x")
        XCTAssertTrue(ShareText.isLinkOnly("https://a.example/x"))
    }

    func testLinkOnlyIsNilWhenThereIsAnythingElse() {
        XCTAssertNil(ShareText.linkOnly(""))
        XCTAssertNil(ShareText.linkOnly(" \n\t "))
        XCTAssertNil(ShareText.linkOnly("Great read https://a.example/x"))
        XCTAssertNil(ShareText.linkOnly("https://a.example/x thanks"))
        XCTAssertNil(ShareText.linkOnly("https://a.example/x\nhttps://a.example/y"))
        XCTAssertNil(ShareText.linkOnly("just words"))
        XCTAssertNil(ShareText.linkOnly("example.com/a"))
        XCTAssertNil(ShareText.linkOnly("ftp://a.example/x"))
        XCTAssertFalse(ShareText.isLinkOnly("Great read https://a.example/x"))
    }

    func testLinkOnlyAgreesWithClean() {
        // `clean` keeps a lone link as the text, so a link-only share can be recognised after it as well.
        let cleaned = ShareText.clean("https://a.example/x\n").text
        XCTAssertEqual(ShareText.linkOnly(cleaned), "https://a.example/x")
        // A caption with a trailing link is text, not a link.
        XCTAssertNil(ShareText.linkOnly("Great read on sleep habits.\nhttps://a.example/x"))
        XCTAssertEqual(ShareText.clean("Great read on sleep habits.\nhttps://a.example/x").text, "Great read on sleep habits.")
    }

    func testHostOf() {
        XCTAssertEqual(ShareText.host(of: "https://www.Example.com/a?b=c"), "example.com")
        XCTAssertEqual(ShareText.host(of: " https://x.com/jack/status/20 "), "x.com")
        XCTAssertEqual(ShareText.host(of: "https://sub.example.co.uk"), "sub.example.co.uk")
        XCTAssertNil(ShareText.host(of: "not a link"))
        XCTAssertNil(ShareText.host(of: ""))
    }
}
