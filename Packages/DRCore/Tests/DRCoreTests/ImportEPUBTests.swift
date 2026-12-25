import XCTest
@testable import DRCore

final class ImportEPUBTests: XCTestCase {
    private func words(_ s: String) -> [String] { TextModel.blocks(from: s, markdown: false).flatMap(\.words) }

    /// An EPUB with the given files in reading order. `files` are names under OEBPS and what is in their body.
    private func zip(_ files: [(name: String, body: String)], title: String = "The Long Way Home", creator: String = "Ada Writer", nav: String? = nil, guide: String = "", manifest: String = "",
                     others: [(String, String)] = []) -> FakeZip {
        let items = files.enumerated().map { "<item id=\"f\($0)\" href=\"\($1.name)\" media-type=\"application/xhtml+xml\"/>" }.joined()
        let opf = """
        <?xml version="1.0"?><package version="3.0"><metadata><dc:title>\(title)</dc:title><dc:creator>\(creator)</dc:creator></metadata>
        <manifest>\(items)\(nav == nil ? "" : "<item id=\"nav\" href=\"nav.xhtml\" media-type=\"application/xhtml+xml\" properties=\"nav\"/>")\(manifest)</manifest>
        <spine>\(files.indices.map { "<itemref idref=\"f\($0)\"/>" }.joined())</spine>\(guide)</package>
        """
        var entries = [("mimetype", "application/epub+zip"), ("META-INF/container.xml", EPUBImporterTests.container), ("OEBPS/content.opf", opf)]
        for f in files { entries.append(("OEBPS/" + f.name, "<?xml version=\"1.0\"?><html><head><title>Not text</title><style>p { x }</style></head><body>\(f.body)</body></html>")) }
        if let nav { entries.append(("OEBPS/nav.xhtml", "<html><body>\(nav)</body></html>")) }
        return FakeZip(entries + others)
    }

    private func book(_ files: [(name: String, body: String)]) throws -> EPUBBook { try EPUBImporter.book(from: zip(files)) }
    private func reasons(_ b: EPUBBook) -> [LeftOutReason] { b.cleanup.summary.map(\.reason) }
    private func left(_ b: EPUBBook, _ r: LeftOutReason) -> [String] { b.cleanup.parts.filter { $0.reason == r }.map(\.text) }

    private let story = "It began with rain that did not stop for seven days, and nobody in the village by the river said a word about it to the others."
    private let more = "On the eighth day the sun came out, and the old keeper of the bridge opened the door and looked at the water for a long time."

    // MARK: Chapters

    func testStoryOnly() throws {
        let b = try book([("one.xhtml", "<h1>One</h1><p>\(story)</p>"), ("two.xhtml", "<h2>Two</h2><p>\(more)</p><h3>By night</h3><p>It was dark.</p><h5>Later</h5><p>It was late.</p>")])
        XCTAssertEqual(b.title, "The Long Way Home")
        XCTAssertEqual(b.cleanup.text(), "# One\n\n\(story)\n\n## Two\n\n\(more)\n\n### By night\n\nIt was dark.\n\n### Later\n\nIt was late.")
        XCTAssertTrue(b.cleanup.summary.isEmpty)
        XCTAssertTrue(b.pictures.isEmpty)
    }

    func testFirstPageIsAlreadyTheStory() throws {
        let b = try book([("a.xhtml", "<p>\(story)</p><p>\(more)</p>"), ("b.xhtml", "<p>\(story)</p>")])
        XCTAssertEqual(b.cleanup.text(), [story, more, story].joined(separator: "\n\n"))
        XCTAssertTrue(b.cleanup.summary.isEmpty)
    }

    func testBookWithTypedPages() throws {
        let b = try book([
            ("title.xhtml", "<section epub:type=\"titlepage\"><h1>The Long Way Home</h1><p>Ada Writer</p><p>Quiet House</p></section>"),
            ("copy.xhtml", "<section epub:type=\"copyright-page\"><p>Copyright \u{A9} 2019 Ada Writer</p><p>ISBN 978-0-00-000000-2</p></section>"),
            ("ded.xhtml", "<section epub:type=\"dedication\"><p>For my mother</p></section>"),
            ("toc.xhtml", "<nav epub:type=\"toc\"><h2>Contents</h2><ol><li><a href=\"one.xhtml\">One</a></li><li><a href=\"two.xhtml\">Two</a></li></ol></nav>"),
            ("one.xhtml", "<section epub:type=\"chapter\"><h2>One</h2><p>\(story)</p></section>"),
            ("two.xhtml", "<section epub:type=\"chapter\"><h2>Two</h2><p>\(more)</p></section>"),
            ("about.xhtml", "<section><h2>About the Author</h2><p>Ada Writer lives by a river in the north with two cats and a very old boat.</p></section>"),
            ("also.xhtml", "<section><h2>Also by Ada Writer</h2><p>Rain</p><p>A House of Stone</p></section>"),
        ])
        XCTAssertEqual(b.cleanup.text(), "For my mother\n\n## One\n\n\(story)\n\n## Two\n\n\(more)")
        XCTAssertEqual(reasons(b), [.titlePage, .copyrightPage, .contents, .publisherPages])
        XCTAssertEqual(left(b, .publisherPages).count, 2)
        XCTAssertEqual(b.cleanup.startsAt, "For my mother")
    }

    /// Old files say nothing about their pages.
    func testBookWithoutTypes() throws {
        let entries = ["One", "Two", "Three", "Four"]
        let b = try book([
            ("book.html", "<h1>The Long Way Home</h1><h2>by Ada Writer</h2><p>LONDON<br/>George Allen, Publisher</p><p>For my mother</p><h2>CONTENTS</h2><table>"
                + entries.map { "<tr><td><a href=\"#c\($0)\">\($0)</a></td></tr>" }.joined() + "</table>"
                + entries.map { "<h2><a id=\"c\($0)\"></a>\($0)</h2><p>\(story)</p><p>\(more)</p>" }.joined()),
        ])
        XCTAssertEqual(b.cleanup.text(), "For my mother\n\n" + entries.map { "## \($0)\n\n\(story)\n\n\(more)" }.joined(separator: "\n\n"))
        XCTAssertEqual(reasons(b), [.titlePage, .contents])
    }

    func testGuideAndLandmarks() throws {
        let files = [("a.xhtml", "<p>The Long Way Home</p><p>Ada Writer</p><p>Quiet House</p>"), ("b.xhtml", "<h2>One</h2><p>\(story)</p>")]
        let guide = try EPUBImporter.book(from: zip(files, guide: "<guide><reference type=\"title-page\" title=\"x\" href=\"a.xhtml\"/></guide>"))
        XCTAssertEqual(guide.cleanup.text(), "## One\n\n\(story)")
        let marks = try EPUBImporter.book(from: zip(files, nav: "<nav epub:type=\"toc\"><ol><li><a href=\"b.xhtml\">One</a></li></ol></nav><nav epub:type=\"landmarks\"><ol><li><a epub:type=\"titlepage\" href=\"a.xhtml\">T</a></li></ol></nav>"))
        XCTAssertEqual(marks.cleanup.text(), "## One\n\n\(story)")
        XCTAssertEqual(reasons(marks), [.titlePage])
    }

    /// The list of contents ends with its last entry. A story that follows without a heading stays.
    func testStoryRightBehindTheContents() throws {
        let b = try book([("a.html", "<p>Contents</p><p><a href=\"#x\">The Letter</a></p><p><a href=\"#y\">The River</a></p><p><a href=\"#z\">The Lamp</a></p><p id=\"x\">\(story)</p><p id=\"y\">\(more)</p><p id=\"z\">It was dark.</p>")])
        XCTAssertEqual(b.cleanup.text(), "\(story)\n\n\(more)\n\nIt was dark.")
        XCTAssertEqual(left(b, .contents), ["Contents\n\nThe Letter\n\nThe River\n\nThe Lamp"])
    }

    func testChaptersWithoutHeadingTags() throws {
        let nav = "<nav epub:type=\"toc\"><ol><li><a href=\"a.xhtml\">1. The Letter</a></li><li><a href=\"b.xhtml#two\">2. The River</a></li></ol></nav>"
        let b = try EPUBImporter.book(from: zip([("a.xhtml", "<p class=\"t\">1. The Letter</p><p>\(story)</p>"), ("b.xhtml", "<p id=\"two\" class=\"t\">2. The River</p><p>\(more)</p>")], nav: nav))
        XCTAssertEqual(b.cleanup.text(), "## 1. The Letter\n\n\(story)\n\n## 2. The River\n\n\(more)")
    }

    func testWordsAboutBooksInsideTheStoryStay() throws {
        let b = try book([("a.xhtml", "<h2>One</h2><p>\(story)</p><p>\(more)</p><p>\(story)</p>"), ("b.xhtml", "<h2>Contents</h2><p>of the box: a lamp, a letter and bread.</p><p>Copyright 1984, all rights reserved, he read.</p><p>\(more)</p>"),
                          ("c.xhtml", "<h2>Acknowledgements</h2><p>I thank everybody by the river.</p>"), ("d.xhtml", "<h2>Three</h2><p>\(story)</p>")])
        XCTAssertTrue(b.cleanup.summary.isEmpty, "\(b.cleanup.summary)")
    }

    // MARK: Notes and page numbers

    func testNotes() throws {
        let b = try book([
            ("one.xhtml", "<h2>One</h2><p>It rained<a epub:type=\"noteref\" href=\"notes.xhtml#n1\">1</a> for a week, said<a href=\"notes.xhtml#n2\"><sup>2</sup></a>.</p><p>\(more)</p>"),
            ("notes.xhtml", "<section epub:type=\"endnotes\"><h2>Notes</h2><ol><li id=\"n1\" epub:type=\"endnote\"><p>In 1912.</p><p>And again later. <a href=\"one.xhtml#r1\">\u{21A9}</a></p></li><li id=\"n2\" epub:type=\"endnote\"><p>By the keeper.</p></li></ol></section>"),
        ])
        XCTAssertEqual(b.cleanup.text(), "## One\n\nIt rained for a week, said.\n\n\(more)")
        XCTAssertEqual(reasons(b), [.footnotes])
        var back = b.cleanup
        back.putBack = [.footnotes]
        XCTAssertTrue(back.text().contains("And again later."))
        XCTAssertTrue(back.text().contains("rained 1 for a week"))
    }

    func testNotesBetweenParagraphsAndHiddenNotes() throws {
        let b = try book([("one.xhtml", "<h2>One</h2><p>It rained <a href=\"#f1\">[1]</a> for a week.</p><p class=\"fn\"><a id=\"f1\"></a>[1] In 1912.</p><p>\(more)</p><p>Then<a epub:type=\"noteref\" href=\"#h\">*</a> it stopped.</p><aside id=\"h\" epub:type=\"footnote\" hidden=\"hidden\"><p>* In May.</p></aside><p>\(story)</p>")])
        XCTAssertEqual(b.cleanup.text(), "## One\n\nIt rained for a week.\n\n\(more)\n\nThen it stopped.\n\n\(story)")
        XCTAssertEqual(left(b, .footnotes), ["[1]", "[1] In 1912.", "*", "* In May."])
    }

    /// Notes that stand in front of the text point back at it. The text must never be taken for the note.
    func testStoryIsNeverANote() throws {
        let b = try book([("notes.xhtml", "<h2>Notes</h2><p id=\"n1\"><a href=\"one.xhtml#r1\">1</a> A note about the rain in the north.</p>"),
                          ("one.xhtml", "<h2>One</h2><p id=\"p1\">\(story)<a id=\"r1\" href=\"notes.xhtml#n1\">1</a></p><p>\(more)</p>")])
        XCTAssertTrue(b.cleanup.text().contains(story))
        XCTAssertTrue(b.cleanup.text().contains(more))
        // Numbers that lead to chapters are no marks of notes.
        let list = try book([("a.html", "<p>1 <a href=\"#c1\">1</a> <a href=\"#c2\">2</a> <a href=\"#c3\">3</a></p><p id=\"c1\">1 \(story)</p><p id=\"c2\">2 \(more)</p><p id=\"c3\">3 It was dark.</p>")])
        for s in [story, more, "It was dark."] { XCTAssertTrue(list.cleanup.text().contains(s), s) }
    }

    func testMarksWithoutANoteStay() throws {
        let b = try book([("a.html", "<h2>One</h2><p>It rained <a href=\"#nowhere\">[1]</a> for a <a href=\"https://example.org\">2</a> week. \(story)</p>")])
        XCTAssertTrue(b.cleanup.text().contains("It rained [1] for a 2 week."))
        XCTAssertTrue(b.cleanup.summary.isEmpty)
    }

    func testPageNumbersOfThePrintedBook() throws {
        let b = try book([("a.html", "<h2><span class=\"pagenum\">12</span>One</h2><p>The light<span epub:type=\"pagebreak\" title=\"13\">13</span>house was <span class=\"pagenum\">[Pg 14]</span> dark.</p><div class=\"pagenum\">15</div><p>\(story)</p>"
            + "<p>He was <span class=\"page\">a page</span> of the king.</p><div class=\"page\"><p>12</p></div>")])
        XCTAssertEqual(b.cleanup.text(), "## 12One\n\nThe lighthouse was dark.\n\n\(story)\n\nHe was a page of the king.\n\n12")
        XCTAssertEqual(left(b, .pageFurniture), ["13", "[Pg 14]", "15"])
    }

    // MARK: Pictures

    func testPictures() throws {
        let files = [
            ("text/title.xhtml", "<div epub:type=\"titlepage\"><img src=\"../img/house.png\" alt=\"A house by a river\"/><h1>The Long Way Home</h1></div>"),
            ("text/one.xhtml", "<h2>One</h2><p>\(story)</p><img src=\"../img/the%20bridge.jpg\" alt=\"The bridge\"/><p>Before <img src=\"../img/map.jpg\" alt=\"[Illustration]\"/> after.</p>"
                + "<svg viewBox=\"0 0 1 1\"><text>drawn words</text><image xlink:href=\"../img/lake.JPG\"/></svg><p>\(more)</p>"),
        ]
        let images = ["house.png", "the bridge.jpg", "map.jpg", "Lake.jpg"].map { ("OEBPS/img/" + $0, "x") }
        let b = try EPUBImporter.book(from: zip(files, others: images))
        XCTAssertEqual(b.pictures, [EPUBPicture(href: "OEBPS/img/house.png", alt: "A house by a river"), EPUBPicture(href: "OEBPS/img/the bridge.jpg", alt: "The bridge"),
                                    EPUBPicture(href: "OEBPS/img/map.jpg", alt: ""), EPUBPicture(href: "OEBPS/img/Lake.jpg", alt: "")])
        XCTAssertEqual(b.cleanup.text(), "## One\n\n\(story)\n\n\u{FFFC}\n\nBefore after.\n\n\u{FFFC}\n\n\u{FFFC}\n\n\(more)", "A picture never cuts a sentence")
        XCTAssertEqual(b.cleanup.parts.reduce(0) { $0 + TextModel.blocks(from: $1.text, markdown: false).filter(\.isPicture).count }, 4, "Pictures of parts that are left out count too")
        XCTAssertEqual(b.cleanup.droppingPictures(at: [1, 2]).text(), "## One\n\n\(story)\n\nBefore after.\n\n\u{FFFC}\n\n\(more)")
    }

    func testDecorationIsNoPicture() throws {
        let body = """
        <p>\(story)</p><img src="rule.png" alt="" role="presentation"/><img src="scene-break.png" alt=""/><img src="tiny.png" alt="" width="12" height="12"/><img src="line.png" height="4"/>
        <img src="cover.jpg" alt="Cover"/><img src="logo.svg" alt="The Quiet House logo"/><img src="missing.png" alt="Gone"/><img src="https://example.org/a.png"/><img src="data:image/png;base64,AAAA"/><img alt="no source"/>
        <img src="star.png"/><img src="star.png"/><img src="star.png"/><p>\(more)</p>
        """
        let names = ["rule.png", "scene-break.png", "tiny.png", "line.png", "cover.jpg", "logo.svg", "star.png"].map { ("OEBPS/" + $0, "x") }
        let b = try EPUBImporter.book(from: zip([("a.xhtml", body)], manifest: "<item id=\"c\" href=\"cover.jpg\" media-type=\"image/jpeg\" properties=\"cover-image\"/>", others: names))
        XCTAssertEqual(b.pictures, [])
        XCTAssertEqual(b.cleanup.text(), "\(story)\n\n\(more)")
        for (name, isOne) in [("img/blanket.jpg", false), ("img/prologo.png", false), ("img/geology.png", false), ("img/ornament1.png", true), ("img/scene_break.gif", true), ("img/titlepage.svg", true), ("img/bridge.jpg", false)] {
            XCTAssertEqual(EPUBImporter.isOrnament(name, [:], alt: "", uses: 1), isOne, name)
        }
    }

    func testPaintedLettersAndWordsAsPictures() throws {
        let files = [("a.html", "<h2><img src=\"h.png\" alt=\"Chapter One\"/></h2><p><img src=\"i.png\" alt=\"I\"/>t began with rain and a <img src=\"heart.png\" alt=\"heart\" width=\"16\" height=\"16\"/> on the wall.</p><p>\(story)</p>")]
        let b = try EPUBImporter.book(from: zip(files, others: ["h.png", "i.png", "heart.png"].map { ("OEBPS/" + $0, "x") }))
        XCTAssertEqual(b.cleanup.text(), "## Chapter One\n\n\u{FFFC}\n\nIt began with rain and a heart on the wall.\n\n\(story)")
        XCTAssertEqual(b.pictures.map(\.href), ["OEBPS/h.png"])
    }

    // MARK: Broken files

    func testOneBadFileNeverLosesTheBook() throws {
        var z = zip([("one.xhtml", "<h2>One</h2><p>\(story)</p>"), ("gone.xhtml", "x"), ("noise.xhtml", "x"), ("locked.xhtml", "<p>secret</p>"), ("open.xhtml", "<h2>Two<p>\(more)<p>It was dark.<ul><li>a lamp<li>bread</ul></div></section><p>The end."), ("empty.xhtml", "")],
                    others: [("META-INF/encryption.xml", "<encryption><EncryptedData><CipherData><CipherReference URI=\"OEBPS/locked.xhtml\"/></CipherData></EncryptedData></encryption>")])
        z.files["OEBPS/gone.xhtml"] = nil
        z.files["OEBPS/noise.xhtml"] = Data((0..<4000).map { UInt8(truncatingIfNeeded: $0 &* 73 ^ 0x91) }.filter { $0 != 0x3C })
        z.files["OEBPS/open.xhtml"] = Data("<h2>Two<p>\(more)<p>It was dark.<ul><li>a lamp<li>bread</ul></div></section><p>The end.".utf8)
        let b = try EPUBImporter.book(from: z)
        XCTAssertEqual(b.cleanup.text(), "## One\n\n\(story)\n\n## Two\n\n\(more)\n\nIt was dark.\n\na lamp\n\nbread\n\nThe end.")
    }

    func testErrors() {
        func error(_ z: FakeZip) -> EPUBError? { do { _ = try EPUBImporter.book(from: z); return nil } catch { return error as? EPUBError } }
        func old(_ z: FakeZip) -> EPUBError? { do { _ = try EPUBImporter.extract(from: z); return nil } catch { return error as? EPUBError } }
        var broken = zip([("a.html", "<p>x</p>")])
        broken.failNames = true
        let cases = [broken, FakeZip([]), FakeZip([("mimetype", "application/zip"), ("a.txt", "x")]), FakeZip([("mimetype", "application/epub+zip")]),
                     FakeZip([("mimetype", "application/epub+zip"), ("META-INF/container.xml", EPUBImporterTests.container)]), zip([]), zip([("a.html", "<p> </p><img src=\"x\"/>")])]
        for (n, z) in cases.enumerated() {
            XCTAssertNotNil(error(z), "\(n)")
            XCTAssertEqual(error(z).map { "\($0)" }, old(z).map { "\($0)" }, "The same error as before, case \(n)")
        }
        let comic = zip([("a.html", "<img src=\"p1.jpg\" alt=\"\"/><img src=\"p2.jpg\" alt=\"\"/>")], others: [("OEBPS/p1.jpg", "x"), ("OEBPS/p2.jpg", "x")])
        XCTAssertNotNil(error(comic))
    }

    func testOddMarkup() throws {
        let b = try book([("a.html", "<p>One &amp; two &lt;three&gt; &nbsp;&hellip; &#x1F600; caf&eacute; co&shy;operate</p><p>\u{0}\u{FEFF}</p><p># no heading</p><p>12</p><p>- a dash</p><ruby>\u{6F22}<rt>kan</rt></ruby><p>a<br/>b</p>"),
                          ("b.html", "<div>loose text <p>inside</p> tail</div>" + String(repeating: "<div>", count: 3000) + "deep" + String(repeating: "</div>", count: 10))])
        let text = b.cleanup.text()
        XCTAssertTrue(text.hasPrefix("One & two <three>"))
        XCTAssertTrue(text.contains("caf\u{E9} cooperate"))
        XCTAssertTrue(text.contains("loose text\n\ninside\n\ntail\n\ndeep"))
        XCTAssertTrue(TextModel.blocks(from: text, markdown: false).allSatisfy { !$0.heading })
        XCTAssertFalse(text.contains("\u{0}"))
        XCTAssertEqual(text, text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func testPoemsKeepTheirLines() throws {
        let b = try book([("a.html", "<h2>The Tyger</h2><p>Tyger Tyger, burning bright,<br/>In the forests of the night;<br/>What immortal hand or eye,<br/>Could frame thy fearful symmetry?</p>")])
        XCTAssertEqual(b.cleanup.text().components(separatedBy: "\n\n").count, 5)
    }

    // MARK: Project Gutenberg

    // Shape and words of Project Gutenberg's edition of "Alice's Adventures in Wonderland" (public domain).
    func testGutenbergBook() throws {
        let files = [
            ("a.xhtml", "<header id=\"pg-header\"><h2>The Project Gutenberg eBook of Alice's Adventures in Wonderland</h2><p>This eBook is for the use of anyone anywhere in the United States.</p><div id=\"pg-start-separator\"><span>*** START OF THE PROJECT GUTENBERG EBOOK ALICE'S ADVENTURES IN WONDERLAND ***</span></div></header>"
                + "<p>Produced by Arthur DiBianca and David Widger</p><h1>Alice\u{2019}s Adventures in Wonderland</h1><h2>by Lewis Carroll</h2><h4>THE MILLENNIUM FULCRUM EDITION 3.0</h4><h2>Contents</h2><table><tr><td><a href=\"b.xhtml#c1\">CHAPTER I.</a></td><td>Down the Rabbit-Hole</td></tr><tr><td><a href=\"b.xhtml#c2\">CHAPTER II.</a></td><td>The Pool of Tears</td></tr></table>"),
            ("b.xhtml", "<h2><a id=\"c1\"></a>CHAPTER I.<br/>Down the Rabbit-Hole</h2><p>Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do.</p><h2><a id=\"c2\"></a>CHAPTER II.<br/>The Pool of Tears</h2><p>\u{201C}Curiouser and curiouser!\u{201D} cried Alice.</p><p>THE END</p>"),
            ("c.xhtml", "<footer id=\"pg-footer\"><div>*** END OF THE PROJECT GUTENBERG EBOOK ALICE'S ADVENTURES IN WONDERLAND ***</div><p>Updated editions will replace the previous one.</p></footer>"),
        ]
        let b = try EPUBImporter.book(from: zip(files, title: "Alice's Adventures in Wonderland", creator: "Lewis Carroll"))
        XCTAssertEqual(b.cleanup.text(), "## CHAPTER I. Down the Rabbit-Hole\n\nAlice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do.\n\n## CHAPTER II. The Pool of Tears\n\n\u{201C}Curiouser and curiouser!\u{201D} cried Alice.\n\nTHE END")
        XCTAssertEqual(reasons(b), [.titlePage, .contents, .licence])
        XCTAssertEqual(b.cleanup.startsAt, "CHAPTER I. Down the Rabbit-Hole")
        XCTAssertEqual(Chapters.list(TextModel.blocks(from: b.cleanup.text(), markdown: false)).count, 2)
        // Without the second marker nothing is a licence.
        let half = try EPUBImporter.book(from: zip([files[1], ("d.xhtml", "<p>*** START OF THE PROJECT GUTENBERG EBOOK X ***</p><p>\(story)</p>")]))
        XCTAssertFalse(reasons(half).contains(.licence))
    }

    // MARK: Whole and fast

    /// With everything put back, no word of the files is missing, whatever stands in them.
    func testRandomBooks() throws {
        var random = SplitMix64(seed: 9)
        let pieces = ["<h1>The Long Way Home</h1>", "<p>Ada Writer</p>", "<h2>Contents</h2>", "<p><a href=\"f1.xhtml\">One</a></p>", "<h2>Notes</h2>", "<p id=\"n1\">1 A note.</p>", "<p>It rained<a href=\"#n1\">1</a> again.</p>", "<h3>References</h3>",
                      "<p>Copyright \u{A9} 2001 Ada Writer</p>", "<p>ISBN 978-0-00-000000-2</p>", "<section epub:type=\"titlepage\">", "</section>", "<div class=\"footnote\">", "</div>", "<ul><li>a lamp</li><li>bread</li></ul>", "<h2>About the Author</h2>", "<p>\(story)</p>", "<p>\(more)</p>",
                      "<img src=\"p.png\"/>", "<span class=\"pagenum\">7</span>", "<h2>Index</h2>", "<p>river, 3, 17</p>", "loose", "<table><tr><td>a</td><td>b</td></tr></table>", "<h2>One</h2>", "<em>", "</em>", "</p>"]
        for round in 0..<250 {
            let files = (0..<Int.random(in: 1...6, using: &random)).map { n in (name: "f\(n).xhtml", body: (0..<Int.random(in: 0...12, using: &random)).map { _ in pieces.randomElement(using: &random)! }.joined()) }
            guard let b = try? EPUBImporter.book(from: zip(files, others: [("OEBPS/p.png", "x")])) else { continue }
            var back = b.cleanup
            back.putBack = Set(LeftOutReason.allCases)
            let wanted = files.map { EPUBImporter.plainText(fromXHTML: $0.body) }.joined(separator: " ")
            func letters(_ s: String) -> [Character: Int] { s.reduce(into: [:]) { if $1.isLetter || $1.isNumber { $0[$1, default: 0] += 1 } } }
            if letters(back.text()) != letters(wanted) { XCTFail("round \(round): \(back.text().debugDescription) instead of \(wanted.debugDescription) from \(files.map(\.body))") }
            XCTAssertEqual(b.cleanup.parts.reduce(0) { $0 + TextModel.blocks(from: $1.text, markdown: false).filter(\.isPicture).count }, b.pictures.count)
        }
    }

    func testSpeed() throws {
        let paragraph = "<p>" + String(repeating: "A quiet evening by the <i>lake</i> with nothing to do at all. ", count: 10) + "</p>"
        let files = (0..<40).map { n in (name: "c\(n).xhtml", body: "<h2>Chapter \(n + 1)</h2>" + String(repeating: paragraph, count: 60)) }
        let z = zip(files)
        let start = Date()
        let b = try EPUBImporter.book(from: z)
        let seconds = Date().timeIntervalSince(start)
        print("EPUB, \(z.files.values.reduce(0) { $0 + $1.count }) bytes: \(String(format: "%.2f", seconds)) s")
        XCTAssertEqual(words(b.cleanup.text()).count, 40 * 2 + 40 * 60 * 120)
        XCTAssertLessThan(seconds, 20)
    }
}
