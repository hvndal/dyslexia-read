import XCTest
@testable import DRCore

final class ImportCleanupTests: XCTestCase {
    private func words(_ s: String) -> [String] { TextModel.blocks(from: s, markdown: false).flatMap(\.words) }

    private let sample = ImportCleanup(parts: [
        ImportPart(text: "The Long Way Home\n\nA. Writer", reason: .titlePage),
        ImportPart(text: "## One\n\nIt began with rain"),
        ImportPart(text: "[1]", reason: .citationMarks, joined: true),
        ImportPart(text: "that did not stop.", joined: true),
        ImportPart(text: "12 The Long Way Home", reason: .pageFurniture),
        ImportPart(text: "Then the sun came out."),
        ImportPart(text: "[2]", reason: .citationMarks, joined: true),
        ImportPart(text: "13 The Long Way Home", reason: .pageFurniture),
        ImportPart(text: "References\n\n[1] Rain, 1999.\n\n[2] Sun, 2001.", reason: .references),
    ])

    // MARK: Text

    func testTextJoinsPiecesOfAParagraph() {
        XCTAssertEqual(sample.text(), "## One\n\nIt began with rain that did not stop.\n\nThen the sun came out.")
        var back = sample
        back.putBack = [.citationMarks]
        XCTAssertEqual(back.text(), "## One\n\nIt began with rain [1] that did not stop.\n\nThen the sun came out. [2]")
        back.putBack = Set(LeftOutReason.allCases)
        XCTAssertTrue(back.text().hasPrefix("The Long Way Home\n\nA. Writer\n\n## One"))
        XCTAssertTrue(back.text().hasSuffix("[2] Sun, 2001."))
    }

    func testParagraphWhoseBeginningIsLeftOutStaysAParagraph() {
        let c = ImportCleanup(parts: [ImportPart(text: "First."), ImportPart(text: "1", reason: .footnotes), ImportPart(text: "Second.", joined: true)])
        XCTAssertEqual(c.text(), "First.\n\nSecond.")
    }

    func testEmptyParts() {
        let empty = ImportCleanup(parts: [])
        XCTAssertEqual(empty.text(), "")
        XCTAssertTrue(empty.summary.isEmpty)
        XCTAssertNil(empty.startsAt)
        XCTAssertEqual(empty.place(7, movingTo: empty), 0)
        XCTAssertEqual(empty.place(7, movingTo: sample), 0)
        XCTAssertEqual(sample.place(7, movingTo: empty), 0)
        let blank = ImportCleanup(parts: [ImportPart(text: " \n\n "), ImportPart(text: "", reason: .index), ImportPart(text: "\n", joined: true)])
        XCTAssertEqual(blank.text(), "")
        XCTAssertTrue(blank.summary.isEmpty)
        XCTAssertNil(blank.startsAt)
        XCTAssertEqual(blank.place(-3, movingTo: sample), 0)
    }

    // MARK: Report

    func testSummary() {
        let s = sample.summary
        XCTAssertEqual(s.map(\.reason), [.pageFurniture, .titlePage, .citationMarks, .references])
        XCTAssertEqual(s.map(\.pieces), [2, 1, 2, 1])
        XCTAssertEqual(s.map(\.words), [10, 6, 2, 7])
        XCTAssertEqual(s[3].sample, "References [1] Rain, 1999. [2] Sun, 2001.")
        var back = sample
        back.putBack = [.references]
        XCTAssertEqual(back.summary, s, "What was put back stays in the list, so it can be left out again")
    }

    func testSampleIsShortAndTakesTheMostCommonFurniture() {
        var parts = [ImportPart(text: "A line that comes once", reason: .pageFurniture)]
        for _ in 0..<3 { parts.append(ImportPart(text: "The Long Way Home", reason: .pageFurniture)) }
        parts.append(ImportPart(text: "## " + String(repeating: "word ", count: 400), reason: .index))
        let s = ImportCleanup(parts: parts).summary
        XCTAssertEqual(s[0].sample, "The Long Way Home")
        XCTAssertLessThanOrEqual(s[1].sample.count, 82)
        XCTAssertTrue(s[1].sample.hasPrefix("word word"))
    }

    func testStartsAt() {
        XCTAssertEqual(sample.startsAt, "One")
        XCTAssertEqual(ImportCleanup(parts: [ImportPart(text: "## CHAPTER I.\n\n## Down the Rabbit-Hole\n\nAlice was beginning.")]).startsAt, "CHAPTER I. Down the Rabbit-Hole")
        XCTAssertEqual(ImportCleanup(parts: [ImportPart(text: "\u{FFFC}\n\nOnce upon a time there were four little Rabbits, and")]).startsAt, "Once upon a time there were four little\u{2026}")
        XCTAssertEqual(ImportCleanup(parts: [ImportPart(text: "Hello.")]).startsAt, "Hello.")
        var back = sample
        back.putBack = [.titlePage]
        XCTAssertEqual(back.startsAt, "The Long Way Home")
    }

    // MARK: Place

    func testPlaceKeepsTheWord() {
        var back = sample
        back.putBack = [.titlePage, .citationMarks, .pageFurniture]
        let short = words(sample.text()), long = words(back.text())
        XCTAssertEqual(short.count, 14)
        XCTAssertEqual(long.count, 32)
        XCTAssertEqual(short[8], "stop.")
        XCTAssertEqual(long[sample.place(8, movingTo: back)], "stop.")
        // From a running head to the next word that is still there.
        let head = long.firstIndex(of: "12")!
        XCTAssertEqual(short[back.place(head, movingTo: sample)], "Then")
        XCTAssertEqual(back.place(0, movingTo: sample), 0)
        XCTAssertEqual(back.place(long.count - 1, movingTo: sample), short.count - 1)
        XCTAssertEqual(sample.place(-5, movingTo: back), 6)
        XCTAssertEqual(sample.place(Int.max, movingTo: back), 25)
        XCTAssertEqual(sample.place(Int.min, movingTo: sample), 0)
    }

    /// Random parts, random choices: the same word when both texts have it, otherwise the next one that is there.
    func testPlaceWithRandomParts() {
        var random = SplitMix64(seed: 20)
        for round in 0..<400 {
            var parts: [ImportPart] = [], next = 0
            for k in 0..<Int.random(in: 1...14, using: &random) {
                let joined = k > 0 && Bool.random(using: &random)
                var paragraphs: [String] = []
                for _ in 0..<(joined ? 1 : Int.random(in: 1...3, using: &random)) {
                    var line: [String] = []
                    for _ in 0..<Int.random(in: 1...6, using: &random) { line.append("w\(next)"); next += 1 }
                    let mark = joined ? "" : ["", "", "", "## ", "- ", "# "].randomElement(using: &random)!
                    paragraphs.append(mark + line.joined(separator: " "))
                }
                parts.append(ImportPart(text: paragraphs.joined(separator: "\n\n"), reason: Bool.random(using: &random) ? LeftOutReason.allCases.randomElement(using: &random) : nil, joined: joined))
            }
            func some() -> Set<LeftOutReason> { Set(LeftOutReason.allCases.filter { _ in Bool.random(using: &random) }) }
            let a = ImportCleanup(parts: parts, putBack: some()), b = ImportCleanup(parts: parts, putBack: some())
            let from = words(a.text()), to = words(b.text())
            for (i, word) in from.enumerated() {
                let place = a.place(i, movingTo: b)
                guard !to.isEmpty else { XCTAssertEqual(place, 0); continue }
                let number = Int(word.dropFirst())!
                let wanted = to.firstIndex { Int($0.dropFirst())! >= number } ?? to.count - 1
                XCTAssertEqual(place, wanted, "round \(round), \(word)")
                if place != wanted { return }
            }
        }
    }

    func testPlaceWithBulletsAndMarksThatAreNoWords() {
        // "-" is a word when it stands alone, and a bullet when text follows.
        let c = ImportCleanup(parts: [ImportPart(text: "Before it."), ImportPart(text: "-"), ImportPart(text: "12", reason: .citationMarks, joined: true), ImportPart(text: "After it.")])
        var back = c
        back.putBack = [.citationMarks]
        for (from, to) in [(c, back), (back, c)] {
            let a = words(from.text()), b = words(to.text())
            for i in a.indices {
                let p = from.place(i, movingTo: to)
                XCTAssertTrue(b.indices.contains(p))
                if a[i] == "After" || a[i] == "it." || a[i] == "Before" { XCTAssertEqual(b[p], a[i]) }
            }
        }
    }

    func testPlaceAfterPicturesWereDropped() {
        let c = ImportCleanup(parts: [ImportPart(text: "\u{FFFC}", reason: .titlePage), ImportPart(text: "One two.\n\n\u{FFFC}\n\nThree four."), ImportPart(text: "five", joined: true)])
        let fewer = c.droppingPictures(at: [1])
        XCTAssertEqual(fewer.text(), "One two.\n\nThree four. five")
        XCTAssertEqual(fewer.parts.count, 3)
        let place = c.place(5, movingTo: fewer)
        XCTAssertTrue((0..<5).contains(place))
    }

    func testPlaceIsFastInALongBook() {
        let paragraph = String(repeating: "A quiet evening by the lake with nothing to do at all. ", count: 12)
        let parts = (0..<4000).flatMap { n in [ImportPart(text: paragraph), ImportPart(text: "\(n) The Lake", reason: .pageFurniture)] }
        let a = ImportCleanup(parts: parts), b = ImportCleanup(parts: parts, putBack: [.pageFurniture])
        let start = Date()
        XCTAssertEqual(a.place(a.parts.count * 40, movingTo: b), a.parts.count * 40 + (a.parts.count * 40 / 144) * 3)
        XCTAssertLessThan(Date().timeIntervalSince(start), 6)
    }

    // MARK: Pictures

    func testDroppingPictures() {
        let p = "\u{FFFC}"
        let c = ImportCleanup(parts: [ImportPart(text: p, reason: .titlePage), ImportPart(text: "One.\n\n\(p)\n\nTwo.\n\n\(p)"), ImportPart(text: "A \(p) inside a line.")], putBack: [.index])
        XCTAssertEqual(c.droppingPictures(at: []), c)
        let some = c.droppingPictures(at: [0, 2, 99, -1])
        XCTAssertEqual(some.parts, [ImportPart(text: "One.\n\n\(p)\n\nTwo."), c.parts[2]])
        XCTAssertEqual(some.putBack, [.index])
        XCTAssertEqual(TextModel.blocks(from: c.droppingPictures(at: [0, 1, 2]).text(), markdown: false).filter(\.isPicture).count, 0)
    }

    // MARK: Storing

    func testRoundTrip() throws {
        var c = sample
        c.putBack = [.references, .contents]
        c.parts.append(ImportPart(text: "Quotes \" and / slashes, \u{1F1F8}\u{1F1EA}, \u{FFFC} and \u{0301}", reason: .licence, joined: true))
        XCTAssertEqual(ImportCleanup(encoded: try c.encoded()), c)
        XCTAssertNil(ImportCleanup(encoded: Data("[]".utf8)))
        XCTAssertNil(ImportCleanup(encoded: Data()))
    }

    func testReasonsOfALaterVersionStayLeftOut() throws {
        let json = #"{"parts":[{"text":"Story."},{"text":"New kind","reason":"somethingNew"},{"reason":"index"}],"putBack":["somethingNew","index"],"more":1}"#
        let c = try XCTUnwrap(ImportCleanup(encoded: Data(json.utf8)))
        XCTAssertEqual(c.text(), "Story.")
        XCTAssertEqual(c.parts.map(\.reason), [nil, .pageFurniture, .index])
        XCTAssertEqual(c.putBack, [.index])
        XCTAssertEqual(try JSONDecoder().decode(ImportCleanup.self, from: Data("{}".utf8)), ImportCleanup(parts: []))
    }

    /// The raw values are in people's files.
    func testStoredNamesNeverChange() {
        XCTAssertEqual(LeftOutReason.allCases.map(\.rawValue), ["pageFurniture", "blankPages", "titlePage", "copyrightPage", "contents", "footnotes", "citationMarks", "references", "index",
                                                                 "publisherPages", "licence"])
    }

    // MARK: Plain text

    // From Project Gutenberg's edition of "Alice's Adventures in Wonderland" (public domain).
    private let gutenberg = """
    The Project Gutenberg eBook of Alice's Adventures in Wonderland

    This eBook is for the use of anyone anywhere in the United States and most
    other parts of the world at no cost.

    *** START OF THE PROJECT GUTENBERG EBOOK ALICE'S ADVENTURES IN WONDERLAND ***

    CHAPTER I.
    Down the Rabbit-Hole

    Alice was beginning to get very tired of sitting by her sister on the
    bank, and of having nothing to do.

    *** END OF THE PROJECT GUTENBERG EBOOK ALICE'S ADVENTURES IN WONDERLAND ***

    Updated editions will replace the previous one.
    """

    func testGutenbergText() {
        let c = ImportCleanup.plainText(gutenberg)
        XCTAssertEqual(c.parts.map(\.reason), [.licence, nil, .licence])
        XCTAssertTrue(c.text().hasPrefix("CHAPTER I.\nDown the Rabbit-Hole\n\nAlice was"))
        XCTAssertTrue(c.text().hasSuffix("nothing to do."))
        XCTAssertEqual(c.summary.map(\.reason), [.licence])
        var back = c
        back.putBack = [.licence]
        XCTAssertEqual(words(back.text()), words(gutenberg))
    }

    /// Files from Project Gutenberg have Windows line ends. "\r\n" is one character, so a text cannot be cut in the middle of it.
    func testGutenbergTextWithWindowsLineEnds() {
        let c = ImportCleanup.plainText(gutenberg.replacingOccurrences(of: "\n", with: "\r\n"))
        XCTAssertEqual(c.parts.map(\.reason), [.licence, nil, .licence])
        XCTAssertEqual(words(c.text()), words(ImportCleanup.plainText(gutenberg).text()))
        XCTAssertTrue(c.text().hasPrefix("CHAPTER I."))
        XCTAssertTrue(c.text().hasSuffix("nothing to do."))
    }

    func testPlainTextStaysWholeWithoutBothMarkers() {
        let start = gutenberg.components(separatedBy: "*** END")[0]
        let end = "Some text.\n\n*** END OF THE PROJECT GUTENBERG EBOOK X ***\n\nLicence"
        let swapped = "*** END OF THE PROJECT GUTENBERG EBOOK X ***\n\nText\n\n*** START OF THE PROJECT GUTENBERG EBOOK X ***"
        let nothing = "*** START OF THE PROJECT GUTENBERG EBOOK X ***\n\n*** END OF THE PROJECT GUTENBERG EBOOK X ***"
        for text in ["", "word", "Contents\n\n1 One\n\nCopyright 2020", start, end, swapped, nothing, "\u{0}\u{FEFF}\u{202E}", " \n "] {
            let c = ImportCleanup.plainText(text)
            XCTAssertTrue(c.summary.isEmpty)
            XCTAssertEqual(c.text(), text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    func testPlainTextIsFast() {
        let long = String(repeating: "A quiet evening by the lake with nothing to do at all.\n", count: 95_000)      // 5 MB
        let start = Date()
        XCTAssertEqual(ImportCleanup.plainText(long).parts.count, 1)
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }
}
