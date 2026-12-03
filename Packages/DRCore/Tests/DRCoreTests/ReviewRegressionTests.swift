import XCTest
@testable import DRCore

/// Regression tests for defects found in the core2 review (2026-12-03). One group per fix.
final class ReviewRegressionTests: XCTestCase {
    private func words(_ raw: String, markdown: Bool = true) -> [String] {
        TextModel.blocks(from: raw, markdown: markdown).flatMap(\.words)
    }

    // MARK: Markdown: backslash escapes were applied after emphasis, so `\*x\*` became `\x\`

    func testEscapedEmphasisMarkersStayLiteralAndLoseTheirBackslash() {
        XCTAssertEqual(words(#"Hello\*world\*"#), ["Hello*world*"])
        XCTAssertEqual(words(#"Use \_this\_ and \*that\*"#), ["Use", "_this_", "and", "*that*"])
        XCTAssertEqual(words(#"\*\*not bold\*\*"#), ["**not", "bold**"])
        XCTAssertEqual(words(#"snake\_case_name"#), ["snake_case_name"])
        XCTAssertEqual(words(#"\[not a link\](x)"#), ["[not", "a", "link](x)"])
    }

    func testEscapeEdgeCases() {
        XCTAssertEqual(words(#"a\\b"#), [#"a\b"#], "an escaped backslash is one backslash")
        XCTAssertEqual(words(#"C:\Users\me"#), [#"C:\Users\me"#], "a backslash before a letter is not an escape")
        XCTAssertEqual(words(#"Price \* 2"#), ["Price", "*", "2"])
        XCTAssertEqual(words(#"plain \*text\* here"#, markdown: false), [#"plain"#, #"\*text\*"#, "here"], "plain text is never touched")
    }

    // MARK: Markdown: code span contents were re-processed by the emphasis rules (`__init__` became `init`)

    func testCodeSpanContentsAreNotRestyled() {
        XCTAssertEqual(words("call `__init__` first"), ["call", "__init__", "first"])
        XCTAssertEqual(words("`**bold**` stays"), ["**bold**", "stays"])
        XCTAssertEqual(words("`*args` and `**kwargs`"), ["*args", "and", "**kwargs"])
        XCTAssertEqual(words("`[not a link](x)` ok"), ["[not", "a", "link](x)", "ok"])
        XCTAssertEqual(words("use `a_b_c` and _d_"), ["use", "a_b_c", "and", "d"])
        XCTAssertEqual(words("**bold with `code`**"), ["bold", "with", "code"])
    }

    func testBackslashInsideACodeSpanIsLiteralAndAnEscapedBacktickOpensNoSpan() {
        XCTAssertEqual(words(#"`a\*b` end"#), [#"a\*b"#, "end"])
        XCTAssertEqual(words(#"\`not code\` and *em*"#), ["`not", "code`", "and", "em"])
    }

    // MARK: Markdown: a link target with parentheses left a stray ")"

    func testLinkAndImageTargetsMayContainBalancedParentheses() {
        XCTAssertEqual(words("see [Wiki](https://en.wikipedia.org/wiki/Foo_(bar)) now"), ["see", "Wiki", "now"])
        XCTAssertEqual(words("![alt text](a(b).png) end"), ["alt", "text", "end"])
        XCTAssertEqual(words("[a](b) (c)"), ["a", "(c)"], "a parenthetical after a link survives")
        XCTAssertEqual(words("[a](https://x.com/y) and [b](https://x.com/z_(w))."), ["a", "and", "b."])
    }

    // MARK: Markdown: intraword double underscores were treated as bold

    func testDoubleUnderscoreInsideAWordIsNotBold() {
        XCTAssertEqual(words("my__var__name stays"), ["my__var__name", "stays"])
        XCTAssertEqual(words("__bold__ works"), ["bold", "works"])
        XCTAssertEqual(words("(__bold__) too"), ["(bold)", "too"])
        XCTAssertEqual(words("**bold**inside is still bold"), ["boldinside", "is", "still", "bold"])
    }

    // MARK: Word counts and offsets must not move (Document.position is a persisted word index)

    func testTheInlineFixesNeverChangeWordCounts() {
        let inputs = [
            #"Hello\*world\* a"#, "`__init__` x y", "see [Wiki](https://en.wikipedia.org/wiki/Foo_(bar)) now",
            "my__var__name x", "`a_b_c` and _d_ end", #"\_this\_ one"#, "![alt](img(1).png) after",
        ]
        for raw in inputs {
            let expected = raw.split(whereSeparator: { $0.isWhitespace }).count
            XCTAssertEqual(TextModel.wordCount(TextModel.blocks(from: raw, markdown: true)), expected, raw)
        }
    }

    func testStripperNeverLeaksItsStandInCharactersAndNeverBreaksWords() {
        let atoms = ["\\", "*", "_", "`", "[", "]", "(", ")", "~", "<", ">", "!", "#", "a", "b", " ", " ", "x_y", "**", "__", "$1", "\\$"]
        var rng = SplitMix64(seed: 2026)
        for _ in 0..<3000 {
            var raw = ""
            for _ in 0..<(1 + rng.bounded(30)) { raw += atoms[rng.bounded(atoms.count)] }
            for w in words(raw) {
                XCTAssertFalse(w.isEmpty, raw)
                XCTAssertFalse(w.contains(where: { $0.isWhitespace }), raw)
                XCTAssertFalse(w.unicodeScalars.contains(where: { (0xE000...0xE07F).contains($0.value) }), "stand-in leaked: \(raw.debugDescription)")
            }
        }
    }

    func testTextThatAlreadyHoldsPrivateUseCharactersIsLeftAloneNotMangled() {
        // U+E02A is exactly the stand-in for "*". It must come back as itself, never as "*".
        let raw = "a\u{E02A}b *c*"
        XCTAssertEqual(words(raw), ["a\u{E02A}b", "*c*"])
        XCTAssertEqual(words("x\u{E05F}y"), ["x\u{E05F}y"])
    }

    func testRenderedRangesStayExactAfterTheMarkdownFixes() {
        let blocks = TextModel.blocks(from: "Café `__init__` \\*star\\* 😀 [Wiki](https://x/Foo_(bar)) end", markdown: true)
        let r = TextModel.render(blocks, words: 0..<TextModel.wordCount(blocks))
        let flat = blocks.flatMap(\.words)
        XCTAssertEqual(r.wordRanges.count, flat.count)
        for (i, range) in r.wordRanges.enumerated() { XCTAssertEqual(utf16Slice(r.string, range), flat[i]) }
    }

    // MARK: DocumentStore: a vanished library folder made list() and save() throw for the rest of the run

    func testListIsEmptyWhenTheLibraryFolderHasVanished() throws {
        let dir = try makeTempDirectory("core2-gone")
        let store = try DocumentStore(directory: dir)
        try store.save(Document(title: "a", text: "one two"))
        try FileManager.default.removeItem(at: dir)
        XCTAssertEqual(try store.list(), [])
        XCTAssertNil(try store.load(UUID()))
        XCTAssertNoThrow(try store.delete(UUID()))
    }

    func testSaveRecreatesAVanishedLibraryFolder() throws {
        let dir = try makeTempDirectory("core2-gone")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try DocumentStore(directory: dir)
        let first = Document(title: "first", text: "one two")
        try store.save(first)
        try FileManager.default.removeItem(at: dir)

        let second = Document(title: "second", text: "three four five")
        try store.save(second)
        XCTAssertEqual(try store.load(second.id), second)
        XCTAssertEqual(try store.list().map(\.id), [second.id], "the lost document stays lost, the new one is safe")
    }

    func testSaveStillWorksWhenTheFolderIsThere() throws {
        let dir = try makeTempDirectory("core2-here")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try DocumentStore(directory: dir)
        var d = Document(title: "x", text: "a b c")
        try store.save(d)
        d.position = 2
        try store.save(d)
        XCTAssertEqual(try store.load(d.id)?.position, 2)
        XCTAssertEqual(try store.list().count, 1)
    }

    // MARK: Ruler: dim (and shade) were painted at whatever strength the caller passed

    func testPaintedDimNeverExceedsTheThemeCapWhateverTheCallerPasses() {
        let lines = [LineBox(top: 0, height: 30, firstWord: 0), LineBox(top: 30, height: 30, firstWord: 6), LineBox(top: 60, height: 30, firstWord: 12)]
        let dims: [Double] = [-1, 0, 0.1, 0.35, 0.4, 0.5, 0.9, 1, 7, .nan, .infinity, -.infinity]
        for t in Theme.all {
            for mode in [RulerMode.lightbox, .shade] {
                for dim in dims {
                    for box in Ruler.boxes(mode: mode, theme: t, lines: lines, active: 1, pageHeight: 120, dim: dim) {
                        XCTAssertLessThanOrEqual(box.alpha, t.maxDimAlpha, "\(t.id) \(mode) \(dim)")
                        XCTAssertGreaterThanOrEqual(box.alpha, 0, "\(t.id) \(mode) \(dim)")
                        let dimmed = Ruler.dimmedTextColor(theme: t, alpha: box.alpha)
                        XCTAssertGreaterThanOrEqual(Contrast.ratio(dimmed, t.bg), 4.5, "\(t.id) \(mode) \(dim)")
                    }
                }
            }
        }
    }

    func testLightboxPaintsExactlyTheRequestedDimWhenItIsWithinTheCap() {
        let lines = [LineBox(top: 0, height: 30, firstWord: 0), LineBox(top: 30, height: 30, firstWord: 6)]
        for t in Theme.all {
            for dim in [0.1, 0.2, 0.3] {
                let b = Ruler.boxes(mode: .lightbox, theme: t, lines: lines, active: 0, pageHeight: 100, dim: dim)
                XCTAssertTrue(b.allSatisfy { abs($0.alpha - dim) < 1e-12 }, "\(t.id) \(dim)")
            }
        }
    }

    func testGreyBarAndUnderlineIgnoreTheDimSetting() {
        let lines = [LineBox(top: 0, height: 30, firstWord: 0)]
        for mode in [RulerMode.grey, .underline] {
            let a = Ruler.boxes(mode: mode, theme: .cream, lines: lines, active: 0, pageHeight: 100, dim: 0)
            let b = Ruler.boxes(mode: mode, theme: .cream, lines: lines, active: 0, pageHeight: 100, dim: 0.9)
            XCTAssertEqual(a, b, "\(mode)")
        }
    }

    // MARK: Calibration: a golden plan pins the seeded shuffle, so a plan can be reproduced from its seed anywhere

    func testPlanForAFixedSeedIsPinned() {
        let passages = (0..<6).map { CalibrationPassage(id: "p\($0)", text: "a b c", question: "q", options: ["x", "y"], answerIndex: 0) }
        let fonts = ["atkinson", "lexend", "literata", "system"]
        let first = Calibration.plan(fontIds: fonts, passages: passages, seed: 12345)
        let again = Calibration.plan(fontIds: fonts, passages: passages, seed: 12345)
        XCTAssertEqual(first, again)
        XCTAssertEqual(first.map { "\($0.fontId):\($0.passageId)" }, GoldenPlan.seed12345)
    }
}

/// Characterisation pin: captured from this implementation on Linux. SplitMix64 and Fisher-Yates are fully
/// specified (the SplitMix64 reference sequence is tested separately), so macOS CI must produce the same list.
private enum GoldenPlan {
    static let seed12345: [String] = ["lexend:p3", "atkinson:p4", "system:p1", "literata:p0"]
}
