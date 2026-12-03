import XCTest
@testable import DRCore

/// In-memory zip for tests.
struct FakeZip: ZipEntryReader {
    var files: [String: Data]
    var order: [String]
    var failNames = false
    init(_ entries: [(String, String)]) {
        files = [:]; order = []
        for (k, v) in entries { files[k] = Data(v.utf8); order.append(k) }
    }
    func entryNames() throws -> [String] {
        if failNames { throw NSError(domain: "zip", code: 1) }
        return order
    }
    func data(for name: String) throws -> Data {
        guard let d = files[name] else { throw NSError(domain: "zip", code: 2) }
        return d
    }
}

final class EPUBImporterTests: XCTestCase {
    static let container = """
    <?xml version="1.0"?>
    <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
      <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
    </container>
    """
    static let opf = """
    <?xml version="1.0" encoding="UTF-8"?>
    <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
      <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
        <dc:title>The Small &amp; Quiet Book</dc:title>
        <dc:creator>A. Writer</dc:creator>
      </metadata>
      <manifest>
        <item id="cover" href="cover.xhtml" media-type="application/xhtml+xml"/>
        <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
        <item id="c1" href="text/ch%201.xhtml" media-type="application/xhtml+xml"/>
        <item id="c2" href="text/ch2.xhtml" media-type="application/xhtml+xml"/>
        <item id="c3" href="../OEBPS/text/ch3.xhtml" media-type="application/xhtml+xml"/>
        <item id="img" href="img/pic.png" media-type="image/png"/>
        <item id="css" href="style.css" media-type="text/css"/>
      </manifest>
      <spine>
        <itemref idref="cover"/>
        <itemref idref="nav"/>
        <itemref idref="c2"/>
        <itemref idref="c1"/>
        <itemref idref="c3"/>
        <itemref idref="img"/>
      </spine>
    </package>
    """
    static let cover = """
    <html xmlns="http://www.w3.org/1999/xhtml"><head><title>Cover</title></head><body><div><img src="pic.png" alt="cover"/></div></body></html>
    """
    static let nav = """
    <html><body><nav epub:type="toc"><ol><li><a href="text/ch2.xhtml">Two</a></li></ol></nav></body></html>
    """
    static let ch1 = """
    <?xml version="1.0"?>
    <html xmlns="http://www.w3.org/1999/xhtml"><head><title>ignored title</title><style>p { color: red }</style></head>
    <body>
      <h1>Chapter   One</h1>
      <p>It was <em>a quiet</em> day. <span><b>Nested</b> <i>tags</i></span> everywhere &amp; &lt;safe&gt;.</p>
      <script>var x = "<p>not text</p>";</script>
      <p>Caf&#233; &#x2014; &eacute;t&eacute;&nbsp;done.<br/>Second line.</p>
    </body></html>
    """
    static let ch2 = """
    <html><body><h2>Chapter Two</h2><p>The second chapter &nbsp; starts here.</p>
    <ul><li>First item</li><li>Second item</li></ul></body></html>
    """
    // Bad XML: unclosed tags, unquoted attribute, stray ampersand and bare <, undefined entity.
    static let ch3 = """
    <html><body><h3 class=big>Chapter Three
    <p>Broken <b>markup & more < than expected
    <p>Another &undefinedentity; paragraph with a lone tag <br>
    and text after.
    </body>
    """

    func book(extra: [(String, String)] = []) -> FakeZip {
        FakeZip([
            ("mimetype", "application/epub+zip"),
            ("META-INF/container.xml", Self.container),
            ("OEBPS/content.opf", Self.opf),
            ("OEBPS/cover.xhtml", Self.cover),
            ("OEBPS/nav.xhtml", Self.nav),
            ("OEBPS/text/ch 1.xhtml", Self.ch1),
            ("OEBPS/text/ch2.xhtml", Self.ch2),
            ("OEBPS/text/ch3.xhtml", Self.ch3),
        ] + extra)
    }

    func testTitleAndSpineOrder() throws {
        let r = try EPUBImporter.extract(from: book())
        XCTAssertEqual(r.title, "The Small & Quiet Book")
        let h1 = try XCTUnwrap(r.text.range(of: "## Chapter One"))
        let h2 = try XCTUnwrap(r.text.range(of: "## Chapter Two"))
        let h3 = try XCTUnwrap(r.text.range(of: "## Chapter Three"))
        XCTAssertTrue(h2.lowerBound < h1.lowerBound, "spine lists chapter two before one")
        XCTAssertTrue(h1.lowerBound < h3.lowerBound)
    }

    func testCoverNavAndNonTextItemsAreDropped() throws {
        let r = try EPUBImporter.extract(from: book())
        XCTAssertFalse(r.text.contains("Cover"))
        XCTAssertFalse(r.text.split(separator: "\n").contains("Two"), "nav list is skipped")
        XCTAssertFalse(r.text.contains("pic.png"))
        XCTAssertFalse(r.text.contains("ignored title"))
    }

    func testScriptAndStyleAreSkipped() throws {
        let r = try EPUBImporter.extract(from: book())
        XCTAssertFalse(r.text.contains("not text"))
        XCTAssertFalse(r.text.contains("color: red"))
    }

    func testEntitiesAndNestedTagsAndWhitespace() throws {
        let r = try EPUBImporter.extract(from: book())
        XCTAssertTrue(r.text.contains("## Chapter One\n\nIt was a quiet day. Nested tags everywhere & <safe>."), r.text)
        XCTAssertTrue(r.text.contains("Café — été done. Second line."), r.text)
        XCTAssertTrue(r.text.contains("The second chapter starts here."), r.text)
        XCTAssertFalse(r.text.contains("  "))
    }

    func testListItemsBecomeSeparateParagraphs() throws {
        let r = try EPUBImporter.extract(from: book())
        XCTAssertTrue(r.text.contains("First item\n\nSecond item"), r.text)
    }

    func testBadXMLStillYieldsText() throws {
        let r = try EPUBImporter.extract(from: book())
        XCTAssertTrue(r.text.contains("## Chapter Three"))
        XCTAssertTrue(r.text.contains("Broken markup & more < than expected"), r.text)
        XCTAssertTrue(r.text.contains("Another &undefinedentity; paragraph with a lone tag and text after."), r.text)
    }

    func testOutputRoundTripsThroughTextModel() throws {
        let r = try EPUBImporter.extract(from: book())
        let blocks = TextModel.blocks(from: r.text, markdown: false)
        XCTAssertEqual(blocks.filter { $0.heading }.count, 3)
        XCTAssertGreaterThan(TextModel.wordCount(blocks), 30)
    }

    func testChaptersAreSeparatedByBlankLinesNoTripleNewlines() throws {
        let r = try EPUBImporter.extract(from: book())
        XCTAssertFalse(r.text.contains("\n\n\n"))
        XCTAssertFalse(r.text.hasPrefix("\n"))
        XCTAssertFalse(r.text.hasSuffix("\n"))
    }

    // MARK: Errors

    func testNotEPUBWhenMimetypeIsWrong() {
        let z = FakeZip([("mimetype", "text/plain"), ("a.txt", "hi")])
        XCTAssertThrowsError(try EPUBImporter.extract(from: z)) { XCTAssertEqual($0 as? EPUBError, .notEPUB) }
    }

    func testNotEPUBWhenNothingLooksLikeOne() {
        let z = FakeZip([("readme.txt", "hello")])
        XCTAssertThrowsError(try EPUBImporter.extract(from: z)) { XCTAssertEqual($0 as? EPUBError, .notEPUB) }
        var bad = FakeZip([]); bad.failNames = true
        XCTAssertThrowsError(try EPUBImporter.extract(from: bad)) { XCTAssertEqual($0 as? EPUBError, .notEPUB) }
    }

    func testMissingContainer() {
        let z = FakeZip([("mimetype", "application/epub+zip"), ("OEBPS/content.opf", Self.opf)])
        XCTAssertThrowsError(try EPUBImporter.extract(from: z)) { XCTAssertEqual($0 as? EPUBError, .missingContainer) }
        let empty = FakeZip([("mimetype", "application/epub+zip"), ("META-INF/container.xml", "<container/>")])
        XCTAssertThrowsError(try EPUBImporter.extract(from: empty)) { XCTAssertEqual($0 as? EPUBError, .missingContainer) }
    }

    func testMissingPackage() {
        let z = FakeZip([("META-INF/container.xml", Self.container)])
        XCTAssertThrowsError(try EPUBImporter.extract(from: z)) { XCTAssertEqual($0 as? EPUBError, .missingPackage) }
    }

    func testNoReadableText() {
        let z = FakeZip([
            ("mimetype", "application/epub+zip"),
            ("META-INF/container.xml", Self.container),
            ("OEBPS/content.opf", Self.opf),
            ("OEBPS/cover.xhtml", Self.cover),
            ("OEBPS/nav.xhtml", Self.nav),
        ])
        XCTAssertThrowsError(try EPUBImporter.extract(from: z)) { XCTAssertEqual($0 as? EPUBError, .noReadableText) }
    }

    // MARK: Tolerance

    func testMissingMimetypeIsAccepted() throws {
        var z = book()
        z.files["mimetype"] = nil
        z.order.removeAll { $0 == "mimetype" }
        XCTAssertNoThrow(try EPUBImporter.extract(from: z))
    }

    func testCaseInsensitiveEntryNamesAndLeadingSlash() throws {
        var z = book()
        z.files["oebps/TEXT/CH2.XHTML"] = z.files["OEBPS/text/ch2.xhtml"]
        z.files["OEBPS/text/ch2.xhtml"] = nil
        z.order = z.order.map { $0 == "OEBPS/text/ch2.xhtml" ? "oebps/TEXT/CH2.XHTML" : $0 }
        let r = try EPUBImporter.extract(from: z)
        XCTAssertTrue(r.text.contains("## Chapter Two"))
    }

    func testEmptySpineFallsBackToManifestOrder() throws {
        let noSpine = Self.opf.replacingOccurrences(of: "<spine>", with: "<spine>\n").components(separatedBy: "<spine>")[0] + "<spine></spine></package>"
        var z = book()
        z.files["OEBPS/content.opf"] = Data(noSpine.utf8)
        let r = try EPUBImporter.extract(from: z)
        let h1 = try XCTUnwrap(r.text.range(of: "## Chapter One"))
        let h2 = try XCTUnwrap(r.text.range(of: "## Chapter Two"))
        XCTAssertTrue(h1.lowerBound < h2.lowerBound, "manifest order puts one before two")
    }

    func testTitleFallsBackToFirstHeading() throws {
        let noTitle = Self.opf.replacingOccurrences(of: "<dc:title>The Small &amp; Quiet Book</dc:title>", with: "")
        var z = book()
        z.files["OEBPS/content.opf"] = Data(noTitle.utf8)
        let r = try EPUBImporter.extract(from: z)
        XCTAssertEqual(r.title, "Chapter Two")
    }

    func testUTF16AndLatin1Chapters() throws {
        var z = book()
        z.files["OEBPS/text/ch2.xhtml"] = Data([0xE9, 0x74, 0xE9]) // not valid UTF-8, read as Latin-1
        z.files["OEBPS/text/ch2.xhtml"] = Data("<p>Caf\u{E9}</p>".utf8.map { $0 }) // valid UTF-8 baseline
        XCTAssertNoThrow(try EPUBImporter.extract(from: z))
        var latin = book()
        var bytes = Array("<p>Caf".utf8); bytes.append(0xE9); bytes += Array("</p>".utf8)
        latin.files["OEBPS/text/ch2.xhtml"] = Data(bytes)
        let r = try EPUBImporter.extract(from: latin)
        XCTAssertTrue(r.text.contains("Café"), r.text)
    }

    // MARK: Internals

    func testEntityDecoding() {
        XCTAssertEqual(EPUBImporter.decodeEntities("a &amp; b &#65;&#x42; &bogus; &"), "a & b AB &bogus; &")
        XCTAssertEqual(EPUBImporter.decodeEntities("&#0; &#xD800; &#99999999;"), "&#0; &#xD800; &#99999999;")
        XCTAssertEqual(EPUBImporter.decodeEntities("no entities"), "no entities")
    }

    func testHiddenAndSVGAreSkipped() {
        let t = EPUBImporter.plainText(fromXHTML: "<body><p>Shown</p><div hidden=\"hidden\"><p>Hidden</p></div><svg><text>Art</text></svg><p>Also shown</p></body>")
        XCTAssertEqual(t, "Shown\n\nAlso shown")
    }

    func testAttributeWithGreaterThanInsideQuotes() {
        let t = EPUBImporter.plainText(fromXHTML: "<p title=\"a > b\">Text</p>")
        XCTAssertEqual(t, "Text")
    }
}
