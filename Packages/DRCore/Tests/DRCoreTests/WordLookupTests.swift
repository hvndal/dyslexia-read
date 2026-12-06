import XCTest
@testable import DRCore

/// `WordLookup.core` and `WordLookup.parts` (CONTRACT-R3 sections 3 and 4). Strings are compared by Unicode scalars,
/// because Swift's `==` treats a decomposed accent and its precomposed letter as equal and would hide a change.
final class WordLookupTests: XCTestCase {
    private let nbsp = "\u{00A0}", nnbsp = "\u{202F}"

    private func scalars(_ s: String) -> [UInt32] { s.unicodeScalars.map(\.value) }

    private func assertCore(_ token: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        let got = WordLookup.core(token)
        XCTAssertEqual(scalars(got), scalars(expected),
                       "core(\(token.debugDescription)) is \(got.debugDescription), expected \(expected.debugDescription)",
                       file: file, line: line)
    }

    private func assertParts(_ token: String, _ expected: [String], file: StaticString = #filePath, line: UInt = #line) {
        let got = WordLookup.parts(token)
        XCTAssertEqual(got.map(scalars), expected.map(scalars),
                       "parts(\(token.debugDescription)) is \(got), expected \(expected)", file: file, line: line)
    }

    // MARK: core: what gets stripped

    func testCoreOfAPlainWordIsTheWord() {
        for w in ["word", "Word", "école", "naïve", "Ünal", "ß", "x", "A", "iPhone", "McDonald", "42", "a1b2"] {
            assertCore(w, w)
        }
    }

    func testCoreStripsEveryMarkTheContractListsFromBothEnds() {
        // « » " ' ‘ ’ “ ” ( ) [ ] . , ; : ! ? … ¿ ¡ and the no-break spaces
        let marks = ["\u{00AB}", "\u{00BB}", "\"", "'", "\u{2018}", "\u{2019}", "\u{201C}", "\u{201D}", "(", ")", "[", "]",
                     ".", ",", ";", ":", "!", "?", "\u{2026}", "\u{00BF}", "\u{00A1}", nbsp, nnbsp]
        XCTAssertEqual(marks.count, 23)
        for m in marks {
            assertCore("\(m)word\(m)", "word")
            assertCore("\(m)\(m)\(m)word\(m)\(m)", "word")
            assertCore("\(m)word", "word")
            assertCore("word\(m)", "word")
            assertCore(m, "")
            assertCore("\(m)\(m)", "")
        }
    }

    func testCoreStripsMixedRunsOfMarks() {
        assertCore("(hello),", "hello")
        assertCore("\u{201C}quoted.\u{201D}", "quoted")
        assertCore("\u{2018}single\u{2019},", "single")
        assertCore("\"dq\"", "dq")
        assertCore("'sq'", "sq")
        assertCore("[x]", "x")
        assertCore("\u{2026}dit-il.", "dit-il")
        assertCore("\u{00BF}Qu\u{00E9}?", "Qu\u{00E9}")
        assertCore("\u{00A1}Hola!", "Hola")
        assertCore("((nested (words)))!?", "nested (words")
        assertCore("---word---", "word")
        assertCore("\u{2014}word\u{2014}", "word")
        assertCore("*bold*", "bold")
        assertCore("#tag", "tag")
        assertCore("@user", "user")
        assertCore("word\u{2122}", "word")
    }

    func testCoreKeepsMarksInsideTheWord() {
        for w in ["l\u{2019}\u{00E9}cole", "aujourd\u{2019}hui", "don't", "rock\u{2019}n\u{2019}roll", "c\u{2019}est-\u{00E0}-dire",
                  "e-mail", "e.g", "U.S.A", "3.14", "1,000", "O\u{2019}Brien", "well-known", "snake_case", "50/50", "x\u{00B2}"] {
            assertCore(w, w)
        }
    }

    func testCoreOfFrenchTokensAsTheTextModelProducesThem() {
        assertCore("L\u{2019}\u{00E9}cole", "L\u{2019}\u{00E9}cole")
        assertCore("d\u{2019}aujourd\u{2019}hui,", "d\u{2019}aujourd\u{2019}hui")
        assertCore("c\u{2019}est-\u{00E0}-dire\u{2026}", "c\u{2019}est-\u{00E0}-dire")
        assertCore("\u{00AB}\(nbsp)Quoi\(nbsp)?\(nbsp)\u{00BB}", "Quoi")
        assertCore("\u{00AB}\(nnbsp)Quoi\(nnbsp)?\(nnbsp)\u{00BB}", "Quoi")
        assertCore("\u{00AB} Quoi ? \u{00BB}", "Quoi")
        assertCore("dit-il\(nbsp):", "dit-il")
        assertCore("oui\(nnbsp);", "oui")
        assertCore("non\(nbsp)!", "non")
        assertCore("\u{00AB}\(nbsp)Bonjour", "Bonjour")
        assertCore("monde\(nbsp)\u{00BB}", "monde")
    }

    // MARK: core: edge cases

    func testCoreOfEmptyAndWhitespaceOnlyTokens() {
        assertCore("", "")
        assertCore(" ", "")
        assertCore("   ", "")
        assertCore("\t\n", "")
        assertCore(nbsp, "")
        assertCore(nnbsp, "")
        assertCore("\(nbsp)\(nnbsp) \(nbsp)", "")
        assertCore("\u{200B}", "")
        assertCore("\u{FEFF}", "")
    }

    func testCoreOfPunctuationOnlyTokens() {
        for t in ["...", "\u{2026}", "\u{00AB}\u{00BB}", "?!", "!!!", "\u{00BF}?", "\u{00A1}!", "()", "[]", "\"\"", "'", "\u{2019}", "\u{201C}\u{201D}",
                  "-", "--", "\u{2014}", "\u{2013}", "&", "*", "#", "@", "/", "\\", "|", "~", "+", "=", "<>", "_", "%", "$",
                  "\u{00A9}", "\u{2122}", "\u{2192}", "\u{2022}", "\u{00B7}", ":;", ",.", "\u{00AB}\(nbsp)\u{00BB}", "(\u{2026})"] {
            assertCore(t, "")
        }
    }

    func testCoreOfEmoji() {
        for t in ["\u{1F600}", "\u{1F600}\u{1F600}", "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}", "\u{1F44D}\u{1F3FD}",
                  "\u{1F1EB}\u{1F1F7}", "\u{2764}\u{FE0F}", "\u{263A}\u{FE0F}", "\u{1F389}!"] {
            assertCore(t, "")
        }
        assertCore("hello\u{1F600}", "hello")
        assertCore("\u{1F600}hello", "hello")
        assertCore("\u{1F600}hello\u{1F44D}\u{1F3FD}", "hello")
        assertCore("\u{1F389}Party!\u{1F389}", "Party")
        assertCore("caf\u{00E9}\u{2615}", "caf\u{00E9}")
        assertCore("good-bye\u{1F44B}", "good-bye")
        assertCore("\u{201C}\u{1F600}ok\u{1F600}\u{201D}", "ok")
    }

    func testCoreOfCJK() {
        assertCore("\u{4F60}\u{597D}\u{3002}", "\u{4F60}\u{597D}")                        // 你好。
        assertCore("\u{300C}\u{3053}\u{3093}\u{306B}\u{3061}\u{306F}\u{300D}", "\u{3053}\u{3093}\u{306B}\u{3061}\u{306F}")   // 「こんにちは」
        assertCore("\u{C548}\u{B155}\u{D558}\u{C138}\u{C694}!", "\u{C548}\u{B155}\u{D558}\u{C138}\u{C694}")             // 안녕하세요!
        assertCore("\u{65E5}\u{672C}\u{8A9E}\u{3001}", "\u{65E5}\u{672C}\u{8A9E}")        // 日本語、
        assertCore("\u{FF08}\u{4F60}\u{597D}\u{FF09}", "\u{4F60}\u{597D}")                  // （你好）
        assertCore("\u{4F60}\u{597D}\u{FF0C}", "\u{4F60}\u{597D}")                          // 你好，
        assertCore("\u{4F60}\u{597D}\u{FF01}", "\u{4F60}\u{597D}")                          // 你好！
        assertCore("\u{30B3}\u{30FC}\u{30D2}\u{30FC}\u{FF01}", "\u{30B3}\u{30FC}\u{30D2}\u{30FC}")   // コーヒー！ (the long vowel mark is a letter)
        assertCore("\u{4E2D}\u{6587}", "\u{4E2D}\u{6587}")
        assertCore("iPhone15\u{3002}", "iPhone15")
        assertCore("123\u{3002}", "123")
        assertCore("\u{3002}", "")
        assertCore("\u{3001}\u{3002}", "")
        assertCore("\u{FF01}", "")
        assertCore("\u{300C}\u{300D}", "")
        assertCore("\u{FF11}\u{FF12}\u{FF13}", "\u{FF11}\u{FF12}\u{FF13}")                 // fullwidth digits are numbers
    }

    func testCoreOfOtherScripts() {
        assertCore("\u{043F}\u{0440}\u{0438}\u{0432}\u{0435}\u{0442}!", "\u{043F}\u{0440}\u{0438}\u{0432}\u{0435}\u{0442}")   // привет!
        assertCore("\u{03B3}\u{03B5}\u{03B9}\u{03B1}\u{FF0C}", "\u{03B3}\u{03B5}\u{03B9}\u{03B1}")                          // γεια，
        assertCore("\u{05E9}\u{05DC}\u{05D5}\u{05DD}.", "\u{05E9}\u{05DC}\u{05D5}\u{05DD}")                                   // שלום.
        assertCore("\u{0645}\u{0631}\u{062D}\u{0628}\u{0627}\u{060C}", "\u{0645}\u{0631}\u{062D}\u{0628}\u{0627}")           // مرحبا،
        assertCore("\u{0E2A}\u{0E27}\u{0E31}\u{0E2A}\u{0E14}\u{0E35}!", "\u{0E2A}\u{0E27}\u{0E31}\u{0E2A}\u{0E14}\u{0E35}")   // สวัสดี!
        assertCore("\u{0928}\u{092E}\u{0938}\u{094D}\u{0924}\u{0947}\u{0964}", "\u{0928}\u{092E}\u{0938}\u{094D}\u{0924}\u{0947}")   // नमस्ते।
    }

    func testCoreKeepsNumbers() {
        assertCore("3.14", "3.14")
        assertCore("1,000.", "1,000")
        assertCore("(2024)", "2024")
        assertCore("50%", "50")
        assertCore("$5.99", "5.99")
        assertCore("-5", "5")
        assertCore("12:30", "12:30")
        assertCore("1\(nbsp)234", "1\(nbsp)234")
    }

    // MARK: core: Vietnamese and Polish, composed and decomposed

    func testCoreOfVietnameseKeepsTheLettersExactlyAsGiven() {
        let composed = "Vi\u{1EC7}t", decomposed = "Vie\u{0323}\u{0302}t"
        assertCore("\(composed),", composed)
        assertCore("\(decomposed),", decomposed)
        assertCore("\u{201C}\(decomposed)\u{201D}", decomposed)
        assertCore("\u{0111}\u{00E0}.", "\u{0111}\u{00E0}")
        assertCore("Nguye\u{0302}\u{0303}n?", "Nguye\u{0302}\u{0303}n")
        assertCore("\u{1EDF}!", "\u{1EDF}")
        assertCore("o\u{031B}\u{0309}!", "o\u{031B}\u{0309}")
        // A word that ends in a stacked-mark letter keeps every mark.
        XCTAssertEqual(scalars(WordLookup.core("Vie\u{0323}\u{0302}")), scalars("Vie\u{0323}\u{0302}"))
    }

    func testCoreOfPolishKeepsTheLettersExactlyAsGiven() {
        assertCore("Za\u{017C}\u{00F3}\u{0142}\u{0107}.", "Za\u{017C}\u{00F3}\u{0142}\u{0107}")
        assertCore("g\u{0119}\u{015B}l\u{0105},", "g\u{0119}\u{015B}l\u{0105}")
        assertCore("ja\u{017A}\u{0144}!", "ja\u{017A}\u{0144}")
        assertCore("\u{201E}cytat\u{201D}", "cytat")                              // „cytat”
        assertCore("\u{201E}Za\u{017C}o\u{0301}\u{0142}c\u{0301}\u{201D},", "Za\u{017C}o\u{0301}\u{0142}c\u{0301}")   // decomposed ó and ć
        assertCore("\u{0141}\u{00F3}d\u{017A}?", "\u{0141}\u{00F3}d\u{017A}")
    }

    func testCoreDoesNotNormaliseTheLetters() {
        // The word card shows what the page shows, so core only trims: a decomposed word stays decomposed.
        let d = "cafe\u{0301}"
        XCTAssertEqual(scalars(WordLookup.core(d)), [0x63, 0x61, 0x66, 0x65, 0x301])
        XCTAssertEqual(scalars(WordLookup.core("\(d)!")), [0x63, 0x61, 0x66, 0x65, 0x301])
    }

    // MARK: core: properties

    private let corpus: [String] = [
        "", " ", "word", "Word.", "(hello),", "\u{00AB}\u{00A0}Quoi\u{00A0}?\u{00A0}\u{00BB}", "l\u{2019}\u{00E9}cole", "c\u{2019}est-\u{00E0}-dire\u{2026}",
        "\u{1F600}", "hello\u{1F600}", "\u{4F60}\u{597D}\u{3002}", "...", "-5", "3.14", "Vie\u{0323}\u{0302}t,", "Za\u{017C}\u{00F3}\u{0142}\u{0107}.",
        "\u{201C}quoted\u{201D}", "\u{00BF}Qu\u{00E9}?", "dogs\u{2019}", "\u{2019}tis", "a", "?", "x\u{00B2}", "\u{0645}\u{0631}\u{062D}\u{0628}\u{0627}\u{060C}",
    ]

    func testCoreIsIdempotent() {
        for t in corpus {
            let once = WordLookup.core(t)
            XCTAssertEqual(scalars(WordLookup.core(once)), scalars(once), t.debugDescription)
        }
    }

    func testCoreIsAlwaysATrimmedPieceOfTheToken() {
        for t in corpus {
            let c = WordLookup.core(t)
            XCTAssertTrue(c.isEmpty || t.contains(c), "\(t.debugDescription) -> \(c.debugDescription)")
            XCTAssertLessThanOrEqual(c.unicodeScalars.count, t.unicodeScalars.count)
            if let f = c.first, let l = c.last {
                XCTAssertTrue(f.isLetter || f.isNumber, "\(t.debugDescription) starts with a word character")
                XCTAssertTrue(l.isLetter || l.isNumber, "\(t.debugDescription) ends with a word character")
            }
        }
    }

    func testCoreOfAVeryLongTokenIsFastAndExact() {
        let long = String(repeating: "(", count: 50_000) + "word" + String(repeating: ")", count: 50_000)
        assertCore(long, "word")
        let allMarks = String(repeating: "?", count: 100_000)
        assertCore(allMarks, "")
    }

    // MARK: parts: elisions

    func testPartsSplitFrenchElisionsAtTheApostrophe() {
        let a = "\u{2019}"
        assertParts("l\(a)\u{00E9}cole", ["l\(a)", "\u{00E9}cole"])
        assertParts("L\(a)\u{00E9}cole", ["L\(a)", "\u{00E9}cole"])
        assertParts("l'\u{00E9}cole", ["l'", "\u{00E9}cole"])
        assertParts("l\(a)\u{00C9}cole", ["l\(a)", "\u{00C9}cole"])
        assertParts("L\(a)\u{00C9}COLE", ["L\(a)", "\u{00C9}COLE"])
        assertParts("l\(a)homme", ["l\(a)", "homme"])
        assertParts("l\(a)h\u{00F4}tel", ["l\(a)", "h\u{00F4}tel"])
        assertParts("l\(a)y", ["l\(a)", "y"])
        assertParts("l\(a)\u{0153}uf", ["l\(a)", "\u{0153}uf"])
        assertParts("l\(a)\u{0152}uvre", ["l\(a)", "\u{0152}uvre"])
        assertParts("l\(a)\u{00EE}le", ["l\(a)", "\u{00EE}le"])
        assertParts("l\(a)un", ["l\(a)", "un"])
        assertParts("qu\(a)il", ["qu\(a)", "il"])
        assertParts("qu\(a)elle", ["qu\(a)", "elle"])
        assertParts("qu\(a)on", ["qu\(a)", "on"])
        assertParts("jusqu\(a)\u{00E0}", ["jusqu\(a)", "\u{00E0}"])
        assertParts("lorsqu\(a)il", ["lorsqu\(a)", "il"])
        assertParts("puisqu\(a)elle", ["puisqu\(a)", "elle"])
        assertParts("quoiqu\(a)il", ["quoiqu\(a)", "il"])
        assertParts("presqu\(a)\u{00EE}le", ["presqu\(a)", "\u{00EE}le"])
        for (small, rest) in [("d", "abord"), ("j", "ai"), ("m", "a"), ("t", "aime"), ("s", "il"), ("n", "est"),
                              ("c", "est"), ("n", "importe"), ("s", "y"), ("n", "y"), ("j", "y")] {
            assertParts("\(small)\(a)\(rest)", ["\(small)\(a)", rest])
        }
    }

    func testPartsKeepWordsThatOnlyHoldAnApostropheWhole() {
        let a = "\u{2019}"
        for w in ["aujourd\(a)hui", "aujourd'hui", "prud\(a)homme", "quelqu\(a)un", "don\(a)t", "don't", "I\(a)m", "it\(a)s", "we\(a)ll",
                  "I\(a)d", "can\(a)t", "o\(a)clock", "ma\(a)am", "rock\(a)n\(a)roll", "O\(a)Brien", "y\(a)all", "dona\(a)m", "po\(a)",
                  "c\(a)mon", "s\(a)mores", "t\(a)was", "N\(a)Sync", "l\(a)1er", "d\(a)\u{00E7}a"] {
            let core = WordLookup.core(w)
            assertParts(w, [core])
        }
    }

    func testPartsSplitItalianAndCatalanElisions() {
        let a = "\u{2019}"
        for (head, rest) in [("dell", "arte"), ("all", "inizio"), ("nell", "aria"), ("sull", "onda"), ("dall", "altro"),
                             ("un", "amica"), ("quest", "anno"), ("quell", "uomo"), ("anch", "io"), ("nient", "altro"),
                             ("tutt", "altro"), ("bell", "uomo"), ("coll", "amico"), ("l", "uomo"), ("c", "\u{00E8}"),
                             // Catalan
                             ("l", "aigua"), ("d", "en"), ("s", "ha"), ("n", "hi"), ("m", "agrada"), ("t", "estimo")] {
            assertParts("\(head)\(a)\(rest)", ["\(head)\(a)", rest])
        }
    }

    func testPartsKeepTheArticleFromEatingAConsonantWord() {
        let a = "\u{2019}"
        // Elision only happens before a vowel, a mute h or y. Before a consonant the apostrophe is something else.
        for w in ["l\(a)bruxelles", "d\(a)croire", "j\(a)ctuel", "s\(a)mores", "c\(a)mon", "n\(a)cht", "qu\(a)plus", "l\(a)2024", "l\(a)\u{00E7}a"] {
            assertParts(w, [w])
        }
    }

    func testPartsSplitDecomposedLettersWithoutChangingThem() {
        let a = "\u{2019}"
        assertParts("l\(a)e\u{0301}cole", ["l\(a)", "e\u{0301}cole"])
        assertParts("l\(a)E\u{0301}COLE", ["l\(a)", "E\u{0301}COLE"])
        assertParts("l\(a)i\u{0302}le", ["l\(a)", "i\u{0302}le"])
        assertParts("qu\(a)e\u{0301}tait", ["qu\(a)", "e\u{0301}tait"])
    }

    func testPartsIgnoreThePunctuationAroundTheToken() {
        let a = "\u{2019}"
        assertParts("l\(a)\u{00E9}cole,", ["l\(a)", "\u{00E9}cole"])
        assertParts("\u{00AB}l\(a)\u{00E9}cole\u{00BB}", ["l\(a)", "\u{00E9}cole"])
        assertParts("(qu\(a)il)", ["qu\(a)", "il"])
        assertParts("\u{00AB}\(nbsp)l\(a)\u{00E9}cole", ["l\(a)", "\u{00E9}cole"])
        assertParts("\u{00AB}\(nbsp)Quoi\(nbsp)?\(nbsp)\u{00BB}", ["Quoi"])
        assertParts("dit-il\(nbsp):", ["dit", "il"])
        assertParts("oui\(nnbsp);", ["oui"])
        assertParts("\u{201C}don\(a)t.\u{201D}", ["don\(a)t"])
        assertParts("dogs\(a)", ["dogs"])
        assertParts("\(a)tis", ["tis"])
    }

    // MARK: parts: compounds

    func testPartsSplitHyphenatedCompoundsAndDropTheHyphens() {
        let a = "\u{2019}"
        assertParts("c\(a)est-\u{00E0}-dire", ["c\(a)", "est", "\u{00E0}", "dire"])
        assertParts("c\(a)est-\u{00E0}-dire\u{2026}", ["c\(a)", "est", "\u{00E0}", "dire"])
        assertParts("qu\(a)est-ce", ["qu\(a)", "est", "ce"])
        assertParts("l\(a)apr\u{00E8}s-midi", ["l\(a)", "apr\u{00E8}s", "midi"])
        assertParts("dit-il", ["dit", "il"])
        assertParts("peut-\u{00EA}tre", ["peut", "\u{00EA}tre"])
        assertParts("vis-\u{00E0}-vis", ["vis", "\u{00E0}", "vis"])
        assertParts("est-ce", ["est", "ce"])
        assertParts("well-known", ["well", "known"])
        assertParts("state-of-the-art", ["state", "of", "the", "art"])
        assertParts("2024-12-03", ["2024", "12", "03"])
        assertParts("a--b", ["a", "b"])
        assertParts("dit\u{2010}il", ["dit", "il"])        // hyphen
        assertParts("dit\u{2011}il", ["dit", "il"])        // non-breaking hyphen
        assertParts("x-", ["x"])
        assertParts("-x", ["x"])
    }

    // MARK: parts: whole words and edge cases

    func testPartsOfPlainWordsAreTheWord() {
        for w in ["word", "\u{00E9}cole", "123", "Vi\u{1EC7}t", "Za\u{017C}\u{00F3}\u{0142}\u{0107}", "\u{4F60}\u{597D}", "\u{043F}\u{0440}\u{0438}\u{0432}\u{0435}\u{0442}"] {
            assertParts(w, [w])
        }
        assertParts("\u{4F60}\u{597D}\u{3002}", ["\u{4F60}\u{597D}"])
        assertParts("hello\u{1F600}", ["hello"])
    }

    func testPartsOfNothingAreNothing() {
        for t in ["", " ", "\u{2026}", "?", "...", "\u{00AB}\u{00BB}", "\u{1F600}", "-", "--", "\u{2010}", nbsp, nnbsp, "\u{00AB}\(nbsp)\u{00BB}", "(-)"] {
            XCTAssertEqual(WordLookup.parts(t), [], t.debugDescription)
        }
    }

    func testPartsAreNeverEmptyAndNeverHoldASeparator() {
        for t in corpus + ["l\u{2019}\u{00E9}cole-\u{00E0}-dire", "a--b", "-x-", "qu\u{2019}il-y-a", "\u{2019}\u{2019}", "l\u{2019}"] {
            for p in WordLookup.parts(t) {
                XCTAssertFalse(p.isEmpty, t.debugDescription)
                XCTAssertFalse(p.contains("-"), "\(t.debugDescription) -> \(p)")
                XCTAssertFalse(p.unicodeScalars.contains { $0.properties.isWhitespace }, t.debugDescription)
            }
        }
    }

    func testPartsPutTheWordBackTogether() {
        func hyphenless(_ s: String) -> [UInt32] {
            scalars(s).filter { $0 != 0x2D && $0 != 0x2010 && $0 != 0x2011 }
        }
        for t in corpus + ["l\u{2019}\u{00E9}cole-\u{00E0}-dire", "qu\u{2019}il-y-a", "c\u{2019}est-\u{00E0}-dire\u{2026}", "a--b", "well-known"] {
            let core = WordLookup.core(t)
            XCTAssertEqual(WordLookup.parts(t).flatMap(scalars), hyphenless(core), t.debugDescription)
        }
    }

    func testPartsOfAVeryLongTokenFinishes() {
        let long = (0..<5000).map { _ in "l\u{2019}a" }.joined(separator: "-")
        XCTAssertEqual(WordLookup.parts(long).count, 10_000)
        let deep = "a" + String(repeating: "\u{2019}a", count: 10_000)
        XCTAssertEqual(WordLookup.parts(deep), [deep], "no elision prefix, so the word stays whole")
        let chain = "l\u{2019}" + String(repeating: "a\u{2019}", count: 5_000) + "a"
        XCTAssertEqual(WordLookup.parts(chain).count, 2, "only the first apostrophe is an elision")
        // Every piece is itself an elision prefix: the old recursive splitter went one level deeper per piece.
        let stacked = String(repeating: "un\u{2019}", count: 100_000) + "un"
        let pieces = WordLookup.parts(stacked)
        XCTAssertEqual(pieces.count, 100_001)
        XCTAssertEqual(pieces.first, "un\u{2019}")
        XCTAssertEqual(pieces.last, "un")
    }

    // MARK: Tokens straight from TextModel

    func testEveryTokenOfAFrenchParagraphHasAWordToShow() {
        let text = "L\u{2019}\u{00E9}cole d\u{2019}aujourd\u{2019}hui, c\u{2019}est-\u{00E0}-dire\u{2026} \u{00AB}\(nbsp)Quoi\(nbsp)?\(nbsp)\u{00BB} dit-il\(nbsp): oui\(nbsp); non\(nbsp)!"
        let words = TextModel.blocks(from: text, markdown: false).flatMap(\.words)
        XCTAssertEqual(words.count, 7)
        for w in words {
            XCTAssertFalse(WordLookup.core(w).isEmpty, w.debugDescription)
            XCTAssertFalse(WordLookup.parts(w).isEmpty, w.debugDescription)
        }
        XCTAssertEqual(words.map(WordLookup.core).map(scalars),
                       ["L\u{2019}\u{00E9}cole", "d\u{2019}aujourd\u{2019}hui", "c\u{2019}est-\u{00E0}-dire", "Quoi", "dit-il", "oui", "non"].map(scalars))
        XCTAssertEqual(words.map(WordLookup.parts).map { $0.map(scalars) },
                       [["L\u{2019}", "\u{00E9}cole"], ["d\u{2019}", "aujourd\u{2019}hui"], ["c\u{2019}", "est", "\u{00E0}", "dire"],
                        ["Quoi"], ["dit", "il"], ["oui"], ["non"]].map { $0.map(scalars) })
    }
}
