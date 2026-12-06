import XCTest
@testable import DRCore

/// `TextModel.blocks` for accented and non-English text (CONTRACT-R3 section 3): NFC, invisible characters, and French
/// punctuation spacing.
///
/// Swift's `String ==` treats `"e\u{301}"` and `"\u{E9}"` as equal, so every comparison here is by Unicode scalars,
/// or it would pass even if normalisation never ran.
final class TextNormalisationTests: XCTestCase {
    private let nbsp = "\u{00A0}", nnbsp = "\u{202F}"

    private func tokens(_ raw: String, markdown: Bool = false) -> [String] {
        TextModel.blocks(from: raw, markdown: markdown).flatMap(\.words)
    }
    private func scalars(_ s: String) -> [UInt32] { s.unicodeScalars.map(\.value) }
    private func scalarTokens(_ raw: String, markdown: Bool = false) -> [[UInt32]] { tokens(raw, markdown: markdown).map(scalars) }
    private func hasCombiningMarks(_ s: String) -> Bool { s.unicodeScalars.contains { (0x0300...0x036F).contains($0.value) } }
    private func decomposed(_ s: String) -> String { s.decomposedStringWithCanonicalMapping }

    // MARK: NFC

    func testDecomposedAccentsBecomeSingleCharacters() {
        let cases: [(String, [UInt32])] = [
            ("e\u{0301}", [0xE9]),                                   // é
            ("cafe\u{0301}", [0x63, 0x61, 0x66, 0xE9]),
            ("Noe\u{0308}l", [0x4E, 0x6F, 0xEB, 0x6C]),              // ë
            ("n\u{0303}", [0xF1]),                                   // ñ
            ("a\u{0303}o", [0xE3, 0x6F]),                            // ão
            ("c\u{0327}", [0xE7]),                                   // ç
            ("A\u{030A}", [0xC5]),                                   // Å
            ("\u{212B}", [0xC5]),                                    // Angstrom sign -> Å
            ("\u{2126}", [0x3A9]),                                   // Ohm sign -> Ω
            ("u\u{0308}ber", [0xFC, 0x62, 0x65, 0x72]),
            ("\u{30AB}\u{3099}", [0x30AC]),                          // カ + dakuten -> ガ
        ]
        for (input, expected) in cases {
            XCTAssertEqual(scalarTokens(input), [expected], input.debugDescription)
        }
    }

    func testVietnameseToneMarksComposeIntoOneLetter() {
        let cases: [(String, [UInt32])] = [
            ("Vie\u{0323}\u{0302}t", [0x56, 0x69, 0x1EC7, 0x74]),              // Việt
            ("Nguye\u{0302}\u{0303}n", [0x4E, 0x67, 0x75, 0x79, 0x1EC5, 0x6E]),   // Nguyễn
            ("o\u{031B}\u{0309}", [0x1EDF]),                                    // ở (horn + hook above)
            ("a\u{0302}\u{0301}", [0x1EA5]),                                    // ấ
            ("u\u{031B}\u{0303}", [0x1EEF]),                                    // ữ
            ("\u{0111}a\u{0300}", [0x111, 0xE0]),                               // đà (đ has no decomposition)
        ]
        for (input, expected) in cases {
            XCTAssertEqual(scalarTokens(input), [expected], input.debugDescription)
        }
    }

    func testPolishLettersComposeAndTheStrokedLKeepsItsCodePoint() {
        let cases: [(String, [UInt32])] = [
            ("o\u{0301}", [0xF3]), ("z\u{0307}", [0x17C]), ("a\u{0328}", [0x105]), ("e\u{0328}", [0x119]),
            ("c\u{0301}", [0x107]), ("s\u{0301}", [0x15B]), ("n\u{0301}", [0x144]), ("z\u{0301}", [0x17A]),
            ("\u{0142}", [0x142]),                                    // ł: no decomposition, must not change
            ("\u{0141}o\u{0301}dz\u{0301}", [0x141, 0xF3, 0x64, 0x17A]),   // Łódź
        ]
        for (input, expected) in cases {
            XCTAssertEqual(scalarTokens(input), [expected], input.debugDescription)
        }
    }

    func testPrecomposedTextIsLeftAsItIs() {
        let text = "caf\u{E9} \u{FC}ber \u{F1} Vi\u{1EC7}t Za\u{17C}\u{F3}\u{142}\u{107} \u{C5}ngstr\u{F6}m \u{130}stanbul"
        XCTAssertEqual(scalarTokens(text), text.split(separator: " ").map { scalars(String($0)) })
    }

    func testNormalisationActuallyRunsOnADecomposedSentence() {
        // The guard against a vacuous test: the input really holds combining marks and the words really do not.
        let sentence = "Le caf\u{E9} de l\u{2019}\u{E9}t\u{E9} \u{E0} No\u{EB}l"
        let input = decomposed(sentence)
        XCTAssertTrue(hasCombiningMarks(input), "the test input must be decomposed")
        XCTAssertGreaterThan(input.unicodeScalars.count, sentence.unicodeScalars.count)
        let out = tokens(input)
        XCTAssertEqual(out.count, 6)
        for w in out { XCTAssertFalse(hasCombiningMarks(w), w) }
        XCTAssertEqual(out.map(scalars), tokens(sentence).map(scalars))
    }

    func testDecomposedAndComposedTextGiveTheSameWordsInEveryLanguageSample() {
        let samples: [(String, String)] = [
            ("fr", "L\u{2019}\u{E9}cole d\u{2019}aujourd\u{2019}hui, c\u{2019}est-\u{E0}-dire\u{2026} \u{AB}\(nbsp)Quoi\(nbsp)?\(nbsp)\u{BB} dit-il\(nbsp): oui\(nbsp); non\(nbsp)!"),
            ("vi", "Ti\u{1EBF}ng Vi\u{1EC7}t c\u{F3} s\u{E1}u thanh \u{111}i\u{1EC7}u: ngang, s\u{1EAF}c, huy\u{1EC1}n, h\u{1ECF}i, ng\u{E3}, n\u{1EB7}ng. Xin ch\u{E0}o, th\u{1EBF} gi\u{1EDB}i!"),
            ("pl", "Za\u{17C}\u{F3}\u{142}\u{107} g\u{119}\u{15B}l\u{105} ja\u{17A}\u{144}. W Szczebrzeszynie chrz\u{105}szcz brzmi w trzcinie."),
            ("de", "\u{DC}ber die Br\u{FC}cke ging M\u{FC}ller, gro\u{DF}er \u{C4}rger \u{F6}fter."),
            ("es", "El ni\u{F1}o comi\u{F3} pi\u{F1}a y dijo: \u{BF}qu\u{E9} tal? \u{A1}Qu\u{E9} d\u{ED}a!"),
            ("pt", "Cora\u{E7}\u{E3}o e informa\u{E7}\u{E3}o: n\u{E3}o h\u{E1} a\u{E7}\u{FA}car."),
            ("tr", "\u{C7}i\u{11F} k\u{F6}fte ve \u{15F}eker, \u{130}stanbul\u{2019}da \u{131}\u{15F}\u{131}k."),
            ("cs", "P\u{159}\u{ED}li\u{161} \u{17E}lu\u{165}ou\u{10D}k\u{FD} k\u{16F}\u{148} \u{FA}p\u{11B}l \u{101}\u{161}."),
            ("hu", "\u{C1}rv\u{ED}zt\u{171}r\u{151} t\u{FC}k\u{F6}rf\u{FA}r\u{F3}g\u{E9}p, k\u{ED}v\u{E1}ncsi \u{F6}szv\u{E9}r \u{151}rk\u{F6}dik \u{E9}jjel."),
            ("ro", "\u{21A}\u{103}r\u{103}n\u{103}, \u{219}i \u{E2}n \u{EE}ntreaga \u{15F}coal\u{103}."),
        ]
        for (lang, composed) in samples {
            let input = decomposed(composed)
            XCTAssertTrue(hasCombiningMarks(input), "\(lang): the input must be decomposed")
            let fromDecomposed = tokens(input)
            let fromComposed = tokens(composed)
            XCTAssertEqual(fromDecomposed.map(scalars), fromComposed.map(scalars), lang)
            XCTAssertEqual(fromDecomposed.count, fromComposed.count, lang)
            XCTAssertGreaterThan(fromDecomposed.count, 4, lang)
            for w in fromDecomposed { XCTAssertFalse(hasCombiningMarks(w), "\(lang): \(w.debugDescription)") }
            // Markdown goes through the same normalisation.
            XCTAssertEqual(scalarTokens(input, markdown: true), fromComposed.map(scalars), "\(lang) (markdown)")
        }
    }

    func testWordCountsAndDocumentsDoNotDependOnTheNormalisationForm() {
        let composed = "Ti\u{1EBF}ng Vi\u{1EC7}t c\u{F3} nhi\u{1EC1}u d\u{1EA5}u.\n\nZa\u{17C}\u{F3}\u{142}\u{107} g\u{119}\u{15B}l\u{105}."
        let input = decomposed(composed)
        XCTAssertTrue(hasCombiningMarks(input))
        XCTAssertEqual(TextModel.wordCount(TextModel.blocks(from: input, markdown: false)), 7)
        XCTAssertEqual(TextModel.wordCount(TextModel.blocks(from: composed, markdown: false)), 7)
        XCTAssertEqual(Document(title: "t", text: input).wordCount, Document(title: "t", text: composed).wordCount)
        XCTAssertEqual(Document(title: "t", text: input).blocks.map { $0.words.map(scalars) },
                       Document(title: "t", text: composed).blocks.map { $0.words.map(scalars) })
    }

    func testRenderedRangesCountPrecomposedUTF16Units() {
        // After NFC an accented letter is one UTF-16 unit, so highlight ranges and speech offsets line up with what
        // the page and the synthesiser see.
        let input = "cafe\u{0301} noe\u{0308}l Vie\u{0323}\u{0302}t"
        let blocks = TextModel.blocks(from: input, markdown: false)
        let r = TextModel.render(blocks, words: 0..<3)
        XCTAssertEqual(r.wordRanges.map(\.count), [4, 4, 4])
        XCTAssertEqual(r.string.utf16.count, 4 + 1 + 4 + 1 + 4)
        XCTAssertEqual(r.string.unicodeScalars.count, 14, "no combining marks left in the rendered string")
        for (i, w) in tokens(input).enumerated() {
            XCTAssertEqual(scalars(utf16Slice(r.string, r.wordRanges[i])), scalars(w), "word \(i)")
            XCTAssertEqual(r.wordRanges[i].count, w.utf16.count)
        }
        XCTAssertEqual(SpeechPlan.offsets(for: tokens(input)), [0, 5, 10], "speech offsets agree with the rendered string")
    }

    func testNormalisingTwiceChangesNothing() {
        let input = decomposed("Ti\u{1EBF}ng Vi\u{1EC7}t, l\u{2019}\u{E9}cole, Za\u{17C}\u{F3}\u{142}\u{107}.")
        let once = tokens(input)
        let twice = tokens(once.joined(separator: " "))
        XCTAssertEqual(twice.map(scalars), once.map(scalars))
    }

    func testHeadingsAndMarkdownAreNormalisedToo() {
        let raw = "## Cafe\u{0301}\u{200B} Noe\u{0308}l\n\nTexte avec e\u{0301}\u{00AD}te\u{0301} et **Vie\u{0323}\u{0302}t**."
        for markdown in [true, false] {
            let blocks = TextModel.blocks(from: raw, markdown: markdown)
            XCTAssertEqual(blocks.count, 2, "markdown \(markdown)")
            XCTAssertTrue(blocks[0].heading)
            XCTAssertEqual(blocks[0].words.map(scalars), [[0x43, 0x61, 0x66, 0xE9], [0x4E, 0x6F, 0xEB, 0x6C]], "markdown \(markdown)")
            XCTAssertEqual(blocks[1].words.prefix(3).map(scalars), [[0x54, 0x65, 0x78, 0x74, 0x65], [0x61, 0x76, 0x65, 0x63], [0xE9, 0x74, 0xE9]])
        }
        // The stripped bold marks leave a composed word in markdown mode.
        let md = tokens(raw, markdown: true)
        XCTAssertEqual(scalars(md.last!), [0x56, 0x69, 0x1EC7, 0x74, 0x2E])
    }

    func testTitlesAreNormalisedAndLoseInvisibleCharacters() {
        XCTAssertEqual(scalars(TextModel.title(from: "", filename: "cafe\u{0301}-notes.txt")), [0x63, 0x61, 0x66, 0xE9, 0x20, 0x6E, 0x6F, 0x74, 0x65, 0x73])
        XCTAssertEqual(scalars(TextModel.title(from: "\u{FEFF}Hello\u{200B} world\nmore", filename: nil)), scalars("Hello world"))
        XCTAssertEqual(scalars(TextModel.title(from: "Vie\u{0323}\u{0302}t Nam", filename: nil)), [0x56, 0x69, 0x1EC7, 0x74, 0x20, 0x4E, 0x61, 0x6D])
        XCTAssertEqual(scalars(TextModel.title(from: "# Cafe\u{0301}\u{00AD}", filename: nil)), [0x43, 0x61, 0x66, 0xE9])
    }

    // MARK: Invisible characters

    func testInvisibleCharactersThatOnlyBreakWordsAreRemoved() {
        // zero-width space, BOM / zero-width no-break space, word joiner, soft hyphen
        for scalar in ["\u{200B}", "\u{FEFF}", "\u{2060}", "\u{00AD}"] {
            let label = scalars(scalar).first.map { String($0, radix: 16) } ?? "?"
            XCTAssertEqual(scalarTokens("foo\(scalar)bar"), [scalars("foobar")], "inside a word: U+\(label)")
            XCTAssertEqual(scalarTokens("\(scalar)foo\(scalar)"), [scalars("foo")], "at the edges: U+\(label)")
            XCTAssertEqual(scalarTokens("foo \(scalar) bar"), [scalars("foo"), scalars("bar")], "alone between words: U+\(label)")
            XCTAssertEqual(scalarTokens("foo\(scalar)\n\nbar"), [scalars("foo"), scalars("bar")], "before a paragraph break: U+\(label)")
            XCTAssertEqual(TextModel.blocks(from: scalar, markdown: false).count, 0, "only that character: U+\(label)")
            XCTAssertEqual(scalarTokens("foo\(scalar)bar", markdown: true), [scalars("foobar")], "markdown: U+\(label)")
            let heading = TextModel.blocks(from: "# \(scalar)Title", markdown: false)
            XCTAssertEqual(heading.first?.words.map(scalars), [scalars("Title")], "heading: U+\(label)")
            XCTAssertTrue(heading.first?.heading ?? false)
        }
    }

    func testInvisibleCharactersInsideAccentedWords() {
        XCTAssertEqual(scalarTokens("Fran\u{200B}\u{E7}ais"), [scalars("Fran\u{E7}ais")])
        XCTAssertEqual(scalarTokens("Fran\u{200B}c\u{0327}ais"), [scalars("Fran\u{E7}ais")], "removed before composing, so c + cedilla still joins")
        XCTAssertEqual(scalarTokens("c\u{00AD}\u{0327}"), [[0xE7]], "a soft hyphen between a letter and its mark is gone before composing")
        XCTAssertEqual(scalarTokens("\u{FEFF}Bonjour\u{FEFF} le\u{200B} monde"), [scalars("Bonjour"), scalars("le"), scalars("monde")])
    }

    func testZeroWidthJoinerAndNonJoinerAreKept() {
        let family = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}"
        XCTAssertEqual(scalarTokens("see \(family) now"), [scalars("see"), scalars(family), scalars("now")])
        XCTAssertEqual(scalars(tokens(family)[0]).filter { $0 == 0x200D }.count, 2, "both joiners survive")
        let persian = "\u{0645}\u{06CC}\u{200C}\u{062E}\u{0648}\u{0627}\u{0647}\u{0645}"
        XCTAssertEqual(scalarTokens(persian), [scalars(persian)], "ZWNJ is part of the spelling")
        let devanagari = "\u{0915}\u{094D}\u{200D}\u{0937}"
        XCTAssertEqual(scalarTokens(devanagari), [scalars(devanagari)])
    }

    func testPlainAsciiIsUntouched() {
        let text = "The quick brown fox\njumps over the lazy dog.\n\n# Heading\n\nSecond paragraph, with punctuation: yes; no!"
        XCTAssertEqual(TextModel.blocks(from: text, markdown: false).map { $0.words },
                       [["The", "quick", "brown", "fox", "jumps", "over", "the", "lazy", "dog."], ["Heading"],
                        ["Second", "paragraph,", "with", "punctuation:", "yes;", "no!"]])
    }

    // MARK: French punctuation spacing

    private func french(_ space: String) -> String {
        "L\u{2019}\u{E9}cole d\u{2019}aujourd\u{2019}hui, c\u{2019}est-\u{E0}-dire\u{2026} \u{AB}\(space)Quoi\(space)?\(space)\u{BB} dit-il\(space): oui\(space); non\(space)!"
    }

    private let glued = [
        "L\u{2019}\u{E9}cole", "d\u{2019}aujourd\u{2019}hui,", "c\u{2019}est-\u{E0}-dire\u{2026}",
        "\u{AB}\u{A0}Quoi\u{A0}?\u{A0}\u{BB}", "dit-il\u{A0}:", "oui\u{A0};", "non\u{A0}!",
    ]

    func testFrenchSentenceWithNoBreakSpacesGluesEveryMarkToItsWord() {
        let t = tokens(french(nbsp))
        XCTAssertEqual(t.count, 7)
        XCTAssertEqual(t.map(scalars), glued.map(scalars))
        XCTAssertTrue(t.allSatisfy { $0.unicodeScalars.count > 1 }, "no one-character word is left to highlight")
    }

    func testFrenchSentenceWithNarrowNoBreakSpacesGivesTheSameWords() {
        let t = tokens(french(nnbsp))
        XCTAssertEqual(t.count, 7)
        XCTAssertEqual(t.map(scalars), glued.map(scalars), "U+202F is turned into U+00A0 inside the word")
        for w in t { XCTAssertFalse(scalars(w).contains(0x202F), w.debugDescription) }
        XCTAssertEqual(scalarTokens(french(nnbsp)), scalarTokens(french(nbsp)), "both spellings give identical scalar sequences")
    }

    func testMixingNoBreakAndNarrowNoBreakSpacesChangesNothing() {
        let mixed = "L\u{2019}\u{E9}cole d\u{2019}aujourd\u{2019}hui, c\u{2019}est-\u{E0}-dire\u{2026} \u{AB}\(nnbsp)Quoi\(nbsp)?\(nnbsp)\u{BB} dit-il\(nbsp): oui\(nnbsp); non\(nbsp)!"
        XCTAssertEqual(scalarTokens(mixed), glued.map(scalars))
    }

    func testFrenchSentenceWithOrdinarySpacesKeepsItsMarksAsSeparateWords() {
        // Only no-break spaces glue. An ordinary space before ":" still separates (and saved word positions with it).
        let t = tokens(french(" "))
        XCTAssertEqual(t.count, 13)
        XCTAssertEqual(t.map(scalars), ["L\u{2019}\u{E9}cole", "d\u{2019}aujourd\u{2019}hui,", "c\u{2019}est-\u{E0}-dire\u{2026}", "\u{AB}", "Quoi", "?", "\u{BB}",
                                        "dit-il", ":", "oui", ";", "non", "!"].map(scalars))
    }

    func testFrenchSentenceInDecomposedFormAndInMarkdownGivesTheSameWords() {
        for space in [nbsp, nnbsp] {
            let composed = french(space)
            let input = decomposed(composed)
            XCTAssertTrue(hasCombiningMarks(input))
            XCTAssertEqual(scalarTokens(input), glued.map(scalars))
            XCTAssertEqual(scalarTokens(input, markdown: true), glued.map(scalars))
            XCTAssertEqual(scalarTokens("\u{FEFF}" + input + "\u{200B}"), glued.map(scalars), "with a BOM and a zero-width space around it")
        }
    }

    func testTheGluedFrenchWordsAllHaveACoreWordToShow() {
        for space in [nbsp, nnbsp] {
            let t = tokens(french(space))
            XCTAssertEqual(t.map(WordLookup.core).map(scalars),
                           ["L\u{2019}\u{E9}cole", "d\u{2019}aujourd\u{2019}hui", "c\u{2019}est-\u{E0}-dire", "Quoi", "dit-il", "oui", "non"].map(scalars))
            for w in t { XCTAssertFalse(WordLookup.core(w).isEmpty, w.debugDescription) }
        }
        // With ordinary spaces the stray marks have no word to show: that is exactly what gluing prevents.
        let strays = tokens(french(" ")).filter { WordLookup.core($0).isEmpty }
        XCTAssertEqual(strays.map(scalars), ["\u{AB}", "?", "\u{BB}", ":", ";", "!"].map(scalars))
    }

    func testGlueWorksAtEveryPositionAndForEveryMark() {
        // Before each of ? ! : ; » and after «, with both spaces.
        for space in [nbsp, nnbsp] {
            for mark in ["?", "!", ":", ";", "\u{BB}"] {
                XCTAssertEqual(scalarTokens("mot\(space)\(mark) suite"), [scalars("mot\u{A0}\(mark)"), scalars("suite")], "mark \(mark)")
                XCTAssertEqual(scalarTokens("mot\(space)\(mark)"), [scalars("mot\u{A0}\(mark)")], "at the end: \(mark)")
            }
            XCTAssertEqual(scalarTokens("dit \u{AB}\(space)Oui"), [scalars("dit"), scalars("\u{AB}\u{A0}Oui")])
            XCTAssertEqual(scalarTokens("\u{AB}\(space)Oui\(space)\u{BB}"), [scalars("\u{AB}\u{A0}Oui\u{A0}\u{BB}")], "a one-word quotation is one word")
            XCTAssertEqual(scalarTokens("\u{AB}\(space)Je ne sais pas\(space)\u{BB}."),
                           [scalars("\u{AB}\u{A0}Je"), scalars("ne"), scalars("sais"), scalars("pas\u{A0}\u{BB}.")], "only the two edge words take the marks")
            XCTAssertEqual(scalarTokens("Quoi\(space)?\(space)!"), [scalars("Quoi\u{A0}?\u{A0}!")], "chained marks")
            XCTAssertEqual(scalarTokens("\u{AB}\(space)12\(space)\u{BB}"), [scalars("\u{AB}\u{A0}12\u{A0}\u{BB}")])
        }
    }

    func testANoBreakSpaceNextToAnythingElseStillSeparatesWords() {
        XCTAssertEqual(scalarTokens("5\(nbsp)km"), [scalars("5"), scalars("km")])
        XCTAssertEqual(scalarTokens("Mme\(nbsp)Dupont"), [scalars("Mme"), scalars("Dupont")])
        XCTAssertEqual(scalarTokens("mot\(nbsp)\u{2026}"), [scalars("mot"), scalars("\u{2026}")], "an ellipsis is not one of the glued marks")
        XCTAssertEqual(scalarTokens("a\(nbsp)\u{AB} b"), [scalars("a"), scalars("\u{AB}"), scalars("b")], "the space before an opening mark is not glued")
        XCTAssertEqual(scalarTokens("a\(nbsp)b\(nbsp)c"), [scalars("a"), scalars("b"), scalars("c")])
        XCTAssertEqual(scalarTokens("\u{BB}\(nbsp)mot"), [scalars("\u{BB}"), scalars("mot")], "after a closing mark the space separates")
    }

    func testNoBreakSpacesAtTheEdgesAreTrimmed() {
        XCTAssertEqual(scalarTokens("\(nbsp)mot\(nbsp)"), [scalars("mot")])
        XCTAssertEqual(scalarTokens("\(nnbsp)mot\(nnbsp) autre"), [scalars("mot"), scalars("autre")])
        XCTAssertEqual(TextModel.blocks(from: "\(nbsp)\(nnbsp)\(nbsp)", markdown: false).count, 0)
    }

    func testGluedWordsKeepTheirPositionsConsistent() {
        let blocks = TextModel.blocks(from: french(nbsp), markdown: false)
        XCTAssertEqual(TextModel.wordCount(blocks), 7)
        let r = TextModel.render(blocks, words: 0..<7)
        XCTAssertEqual(r.wordRanges.count, 7)
        for i in 0..<7 {
            XCTAssertEqual(scalars(utf16Slice(r.string, r.wordRanges[i])), scalars(glued[i]), "word \(i)")
        }
        // Spoken and highlighted together: speech offsets match the rendered string.
        XCTAssertEqual(SpeechPlan.offsets(for: blocks[0].words), r.wordRanges.map(\.lowerBound))
        // A page may start in the middle of the quotation.
        let tail = TextModel.render(blocks, words: 3..<7)
        XCTAssertEqual(scalars(utf16Slice(tail.string, tail.wordRanges[0])), scalars(glued[3]))
    }

    func testFrenchParagraphsAcrossLinesAndHeadings() {
        let raw = "# Chapitre premier\n\n\u{AB}\(nbsp)Bonjour\(nbsp)!\(nbsp)\u{BB} dit-elle\(nbsp):\n\u{AB}\(nbsp)Comment\n\(nbsp)allez-vous\(nbsp)?\(nbsp)\u{BB}"
        let blocks = TextModel.blocks(from: raw, markdown: false)
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks[0].words, ["Chapitre", "premier"])
        XCTAssertEqual(blocks[1].words.map(scalars),
                       ["\u{AB}\u{A0}Bonjour\u{A0}!\u{A0}\u{BB}", "dit-elle\u{A0}:", "\u{AB}\u{A0}Comment", "allez-vous\u{A0}?\u{A0}\u{BB}"].map(scalars))
    }

    func testAVeryLargeDecomposedDocumentIsNormalisedExactly() {
        let paragraph = decomposed("Ti\u{1EBF}ng Vi\u{1EC7}t c\u{F3} s\u{E1}u thanh \u{111}i\u{1EC7}u, l\u{2019}\u{E9}cole d\u{2019}aujourd\u{2019}hui\(nbsp)!")
        let raw = Array(repeating: paragraph, count: 2_000).joined(separator: "\n\n")
        let blocks = TextModel.blocks(from: raw, markdown: false)
        XCTAssertEqual(blocks.count, 2_000)
        XCTAssertEqual(TextModel.wordCount(blocks), 2_000 * 8)
        XCTAssertFalse(blocks.contains { $0.words.contains(where: hasCombiningMarks) })
    }
}
