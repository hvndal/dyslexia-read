import XCTest
@testable import DRCore

/// Word numbers are places. If a text that is already stored were cut into other words, everybody's place in it would move.
/// The expected words below were written by version 1.1, before anything here was changed. If a test fails, the new code is
/// wrong, not the list: a new rule belongs into the import, where a text is not stored yet.
final class FrozenWordsTests: XCTestCase {
    private enum Part: Equatable {
        case words([String]), heading([String])
        var list: [String] { switch self { case .words(let w), .heading(let w): return w } }
    }

    private struct Frozen {
        var name: String, markdown: Bool, text: String, parts: [Part]
        init(_ name: String, markdown: Bool = false, _ text: String, _ parts: [Part]) {
            self.name = name; self.markdown = markdown; self.text = text; self.parts = parts
        }
    }

    private struct Row {
        var language: String, title: String, text: String, words: String, count: Int, blocks: Int, headings: Int
        init(_ language: String, _ title: String, text: String, words: String, _ count: Int, _ blocks: Int, _ headings: Int) {
            self.language = language; self.title = title; self.text = text; self.words = words
            self.count = count; self.blocks = blocks; self.headings = headings
        }
    }

    /// Swift calls "é" and "e" with a loose accent equal. A place does not care, but the letters must be kept too.
    private func scalars(_ words: [String]) -> [[UInt32]] { words.map { $0.unicodeScalars.map(\.value) } }

    func testAwkwardTextsKeepTheirWords() {
        XCTAssertGreaterThanOrEqual(Self.strings.count, 45)
        for s in Self.strings {
            let blocks = TextModel.blocks(from: s.text, markdown: s.markdown)
            XCTAssertEqual(blocks.map { $0.heading ? Part.heading($0.words) : .words($0.words) }, s.parts, s.name)
            XCTAssertEqual(blocks.map { scalars($0.words) }, s.parts.map { scalars($0.list) }, "\(s.name): letters")
            var start = 0
            for b in blocks {
                XCTAssertEqual(b.start, start, "\(s.name): word numbers")
                start += b.words.count
            }
        }
    }

    /// Every sample of every language, by fingerprint. A row counts only while the sample text itself is the one of version 1.1:
    /// samples may be rewritten, because the copies people have are stored with their own text (see OldDataTests).
    func testSamplesKeepTheirWords() {
        var checked = 0
        for row in Self.samples {
            let all = row.language == "en" ? Samples.all : LocalizedContent.samples(for: row.language)
            guard let s = all.first(where: { fingerprint([$0.text]) == row.text }) else { continue }
            let blocks = TextModel.blocks(from: s.text, markdown: s.isMarkdown)
            XCTAssertEqual(fingerprint(blocks.flatMap(\.words)), row.words, "\(row.language) \(row.title)")
            XCTAssertEqual([TextModel.wordCount(blocks), blocks.count, blocks.filter(\.heading).count], [row.count, row.blocks, row.headings],
                           "\(row.language) \(row.title)")
            checked += 1
        }
        XCTAssertGreaterThanOrEqual(checked, 10, "Too few samples are still the old ones. Freeze the words of the new ones too.")
    }

    /// FNV-1a over every word, as in OldDataTests.
    private func fingerprint(_ words: [String]) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for w in words { for b in Array(w.utf8) + [0x1F] { h ^= UInt64(b); h = h &* 0x0000_0100_0000_01b3 } }
        let s = String(h, radix: 16)
        return String(repeating: "0", count: 16 - s.count) + s
    }

    // MARK: Written by version 1.1

    private static let strings: [Frozen] = [
        Frozen("empty", "", []),
        Frozen("only white space", "  \n\t \u{3000}\n", []),
        Frozen("one word", "Word", [
            .words(["Word"]),
        ]),
        Frozen("wrapped lines", "The quick brown\nfox jumps\n\nover\n\n\n\nthe  dog. ", [
            .words(["The", "quick", "brown", "fox", "jumps"]),
            .words(["over"]),
            .words(["the", "dog."]),
        ]),
        Frozen("line ends", "one\rtwo\r\nthree\n\nfour\u{2028}five\u{2029}six\u{85}seven\u{B}eight\u{C}nine", [
            .words(["one", "two", "three"]),
            .words(["four", "five", "six", "seven", "eight", "nine"]),
        ]),
        Frozen("blank lines", "a\n \nb\n\u{A0}\nc\n\u{3000}\nd\r\r e\r\n\r\nf\n\u{200B}\ng", [
            .words(["a"]),
            .words(["b"]),
            .words(["c"]),
            .words(["d"]),
            .words(["e"]),
            .words(["f"]),
            .words(["g"]),
        ]),
        Frozen("invisible characters", "\u{FEFF}be\u{200B}gin\u{2060}ning so\u{AD}ft hy\u{AD}phen \u{200B} \u{AD} end", [
            .words(["beginning", "soft", "hyphen", "end"]),
        ]),
        Frozen("joiners", "👨\u{200D}👩\u{200D}👧 \u{645}\u{6CC}\u{200C}\u{62E}\u{648}\u{627}\u{647}\u{645} a\u{200D}b", [
            .words(["👨\u{200D}👩\u{200D}👧", "\u{645}\u{6CC}\u{200C}\u{62E}\u{648}\u{627}\u{647}\u{645}", "a\u{200D}b"]),
        ]),
        Frozen("loose accents", "Cafe\u{301} A\u{30A}ngstro\u{308}m o\u{302}\u{301} 각 Å ; Ω q\u{323}\u{307}", [
            .words(["Café", "Ångström", "ố", "각", "Å", ";", "Ω", "q\u{323}\u{307}"]),
        ]),
        Frozen("French marks", "«\u{A0}Quoi\u{A0}!\u{A0}» dit-il\u{A0}: «\u{202F}non\u{202F}?\u{202F}»\u{A0}; 1\u{202F}234\u{A0}€ « Oui ! »", [
            .words(["«\u{A0}Quoi\u{A0}!\u{A0}»", "dit-il\u{A0}:", "«\u{A0}non\u{A0}?\u{A0}»\u{A0};", "1\u{A0}234", "€", "«", "Oui",
                "!", "»"]),
        ]),
        Frozen("no-break spaces", "10\u{A0}km a\u{A0}\u{A0}b \u{A0}c\u{A0} d\u{A0}\u{202F}! \u{202F}e\u{202F}\nword\u{A0}\n\u{A0}next \u{A0} last", [
            .words(["10", "km", "a", "b", "c", "d\u{A0}\u{A0}!", "e", "word", "next", "last"]),
        ]),
        Frozen("Japanese", "吾輩は猫である。名前はまだ無い。\nどこで生れたか\u{3000}とんと見当がつかぬ。", [
            .words(["吾輩は猫である。名前はまだ無い。", "どこで生れたか", "とんと見当がつかぬ。"]),
        ]),
        Frozen("Chinese", "从前有一座山，山里有座庙。 庙里有个老和尚。", [
            .words(["从前有一座山，山里有座庙。", "庙里有个老和尚。"]),
        ]),
        Frozen("Thai", "ว\u{E31}นหน\u{E36}\u{E48}ง เด\u{E47}กน\u{E49}อย เด\u{E34}นไปโรงเร\u{E35}ยน", [
            .words(["ว\u{E31}นหน\u{E36}\u{E48}ง", "เด\u{E47}กน\u{E49}อย", "เด\u{E34}นไปโรงเร\u{E35}ยน"]),
        ]),
        Frozen("Korean", "옛날 옛적에 호랑이가 살았어요.", [
            .words(["옛날", "옛적에", "호랑이가", "살았어요."]),
        ]),
        Frozen("Arabic", "\u{643}\u{627}\u{646} \u{64A}\u{627} \u{645}\u{627} \u{643}\u{627}\u{646}\u{60C} \u{641}\u{64A} \u{642}\u{62F}\u{64A}\u{645} \u{627}\u{644}\u{632}\u{645}\u{627}\u{646}\u{61F} \u{646}\u{639}\u{645}!", [
            .words(["\u{643}\u{627}\u{646}", "\u{64A}\u{627}", "\u{645}\u{627}", "\u{643}\u{627}\u{646}\u{60C}", "\u{641}\u{64A}",
                "\u{642}\u{62F}\u{64A}\u{645}", "\u{627}\u{644}\u{632}\u{645}\u{627}\u{646}\u{61F}", "\u{646}\u{639}\u{645}!"]),
        ]),
        Frozen("Hebrew", "\u{5D4}\u{5D9}\u{5D4} \u{5D4}\u{5B8}\u{5D9}\u{5B8}\u{5D4} \u{5E4}\u{5E2}\u{5DD} \"\u{5E9}\u{5DC}\u{5D5}\u{5DD}\" .", [
            .words(["\u{5D4}\u{5D9}\u{5D4}", "\u{5D4}\u{5B8}\u{5D9}\u{5B8}\u{5D4}", "\u{5E4}\u{5E2}\u{5DD}",
                "\"\u{5E9}\u{5DC}\u{5D5}\u{5DD}\"", "."]),
        ]),
        Frozen("Hindi", "एक समय क\u{940} ब\u{93E}त ह\u{948}। र\u{93E}ज\u{93E} थ\u{93E}॥", [
            .words(["एक", "समय", "क\u{940}", "ब\u{93E}त", "ह\u{948}।", "र\u{93E}ज\u{93E}", "थ\u{93E}॥"]),
        ]),
        Frozen("dashes", "word\u{2014}word \u{2013} word - word --- word\n\n\u{2014}\n\n- \n-item\n- item", [
            .words(["word\u{2014}word", "\u{2013}", "word", "-", "word", "---", "word"]),
            .words(["\u{2014}"]),
            .words(["-", "-item"]),
            .words(["item"]),
        ]),
        Frozen("links and mail", "See https://example.com/a_b*c?d=e#f, mail me@example.org (or www.example.com).", [
            .words(["See", "https://example.com/a_b*c?d=e#f,", "mail", "me@example.org", "(or", "www.example.com)."]),
        ]),
        Frozen("headings", "# One\n## Two ##\n### Three ###x\n#### \n##### Five\n###### Six #\n####### Seven\n#hashtag\n #Eight\n # Nine\n#\tTen\ntext\n## #", [
            .heading(["One"]),
            .heading(["Two"]),
            .heading(["Three", "###x"]),
            .heading(["Five"]),
            .heading(["Six"]),
            .words(["#######", "Seven", "#hashtag", "#Eight"]),
            .heading(["Nine"]),
            .heading(["Ten"]),
            .words(["text"]),
        ]),
        Frozen("headings in Markdown", markdown: true, "# *One* [two](x)\n\n## `a # b` ##\ntext\n# \\# three\nTitle\n=====\n\nSub\n---\ntext", [
            .heading(["One", "two"]),
            .heading(["a", "#", "b"]),
            .words(["text"]),
            .heading(["#", "three"]),
            .words(["Title", "====="]),
            .words(["Sub"]),
            .words(["text"]),
        ]),
        Frozen("bullets", "- one\n  still one\n* two\n+ three\n• four\n•five\n-six\n\n-\n- ", [
            .words(["one", "still", "one"]),
            .words(["two"]),
            .words(["three"]),
            .words(["four", "•five", "-six"]),
            .words(["-", "-"]),
        ]),
        Frozen("numbers", "1. one\n2) two\n10. ten", [
            .words(["1.", "one", "2)", "two", "10.", "ten"]),
        ]),
        Frozen("numbers in Markdown", markdown: true, "1. one\n   more\n2) two\n1234. no\n3.4 no\n5.", [
            .words(["1.", "one", "more"]),
            .words(["2)", "two", "1234.", "no", "3.4", "no", "5."]),
        ]),
        Frozen("rules", "a\n---\nb\n***\nc\n___\nd", [
            .words(["a", "---", "b", "***", "c", "___", "d"]),
        ]),
        Frozen("rules in Markdown", markdown: true, "a\n---\nb\n* * *\nc\n_ _ _\nd\n--\ne\n-*-", [
            .words(["a"]),
            .words(["b"]),
            .words(["c"]),
            .words(["d", "--", "e", "-*-"]),
        ]),
        Frozen("quotes", "> one\n> > two\n>three\n>\n> four", [
            .words([">", "one", ">", ">", "two", ">three", ">", ">", "four"]),
        ]),
        Frozen("quotes in Markdown", markdown: true, "> one\n> > two\n>three\n>\n> four\n> # five\n> - six", [
            .words(["one", "two", "three"]),
            .words(["four"]),
            .heading(["five"]),
            .words(["six"]),
        ]),
        Frozen("fences", "a\n```swift\nlet x = *1*\n\n# heading\n```\nb", [
            .words(["a", "```swift", "let", "x", "=", "*1*"]),
            .heading(["heading"]),
            .words(["```", "b"]),
        ]),
        Frozen("fences in Markdown", markdown: true, "a\n```swift\nlet x = *1*\n\n# not a heading\n```\nb\n~~~\nc  d\n- e", [
            .words(["a"]),
            .words(["let", "x", "=", "*1*"]),
            .words(["#", "not", "a", "heading"]),
            .words(["b"]),
            .words(["c", "d"]),
            .words(["-", "e"]),
        ]),
        Frozen("a picture alone", "one\n\n\u{FFFC}\n\ntwo\n\n \u{FFFC} \nthree", [
            .words(["one"]),
            .words(["\u{FFFC}"]),
            .words(["two"]),
            .words(["\u{FFFC}", "three"]),
        ]),
        Frozen("pictures among words", "one \u{FFFC} two\u{FFFC}three\n\n\u{FFFC}\u{FFFC}\n\u{FFFC}\n\n# \u{FFFC}\n\n\u{FFFC} end", [
            .words(["one", "\u{FFFC}", "two\u{FFFC}three"]),
            .words(["\u{FFFC}\u{FFFC}", "\u{FFFC}"]),
            .heading(["\u{FFFC}"]),
            .words(["\u{FFFC}", "end"]),
        ]),
        Frozen("pictures in Markdown", markdown: true, "\u{FFFC}\n\n*one*\n\n\u{FFFC}\n![](a.png)\n\n![A cat](b.png \"t\") text\n\n![x][y]", [
            .words(["\u{FFFC}"]),
            .words(["one"]),
            .words(["\u{FFFC}"]),
            .words(["A", "cat", "text"]),
            .words(["!x"]),
        ]),
        Frozen("curly quotes", "“Hello,” she said, ‘don’t’ … “”\n…and\n“quoted\n(1) one\n§ 2\n© 2020", [
            .words(["“Hello,”", "she", "said,", "‘don’t’", "…", "“”", "…and", "“quoted", "(1)", "one", "§", "2", "©", "2020"]),
        ]),
        Frozen("wide and thin spaces", "a\u{2002}b\u{2003}c\u{2009}d\u{200A}e\u{3000}f\u{205F}g\u{1680}h\u{2007}i\u{2000}j", [
            .words(["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"]),
        ]),
        Frozen("flags and skin tones", "\u{1F1F8}\u{1F1EA}\u{1F1F3}\u{1F1F4} 👍\u{1F3FD} 👩\u{1F3FD}\u{200D}🚀 \u{1F3FD} 1\u{FE0F}\u{20E3}", [
            .words(["\u{1F1F8}\u{1F1EA}\u{1F1F3}\u{1F1F4}", "👍\u{1F3FD}", "👩\u{1F3FD}\u{200D}🚀", "\u{1F3FD}", "1\u{FE0F}\u{20E3}"]),
        ]),
        Frozen("lone accents", "\u{301} \u{301}a  \u{20DD}b\n\u{301}\n \u{301}\n \u{301}start end \u{301}\nnext \u{301}", [
            .words(["\u{301}", "\u{301}a", "\u{20DD}b", "\u{301}"]),
            .words(["start", "end", "next"]),
        ]),
        Frozen("control characters", "a\u{1C}b\u{1D}c\u{1E}d\u{1F}e\u{0}f\u{7F}g\u{8}h\ti\u{1F}\n\u{1C}\nj", [
            .words(["a\u{1C}b\u{1D}c\u{1E}d\u{1F}e\u{0}f\u{7F}g\u{8}h", "i\u{1F}", "\u{1C}", "j"]),
        ]),
        Frozen("signs that join the next letter", "\u{600} 5 \u{600}\n\u{600}5 x\u{600} \n#\u{600} six", [
            .words(["\u{600}", "5", "\u{600}", "\u{600}5", "x\u{600}", "#\u{600}", "six"]),
        ]),
        Frozen("tables", markdown: true, "| a | b |\n|---|---|\n| 1 | **2** |", [
            .words(["|", "a", "|", "b", "|", "|---|---|", "|", "1", "|", "2", "|"]),
        ]),
        Frozen("tasks", markdown: true, "- [ ] open\n- [x] done\n- [link](a_b_c)\n* [ref][1]", [
            .words(["[", "]", "open"]),
            .words(["[x]", "done"]),
            .words(["link"]),
            .words(["ref"]),
        ]),
        Frozen("escapes", markdown: true, "\\*not bold\\* \\_ \\\\ 5 \\> 3 \\a\n\n\\# no heading\n\n\\- no bullet", [
            .words(["*not", "bold*", "_", "\\", "5", ">", "3", "\\a"]),
            .words(["#", "no", "heading"]),
            .words(["-", "no", "bullet"]),
        ]),
        Frozen("code spans", markdown: true, "`a  b` ``c ` d`` `*x*` `", [
            .words(["a", "b", "c", "d", "x"]),
        ]),
        Frozen("emphasis", markdown: true, "**bold** __bold__ *it* _it_ ~~no~~ ***both*** a*b*c snake_case 2*3*4 ** x ** é*è* «_un_»", [
            .words(["bold", "bold", "it", "it", "no", "both", "a*b*c", "snake_case", "2*3*4", "**", "x", "**", "é*è*", "«un»"]),
        ]),
        Frozen("tags and brackets", markdown: true, "<b>bold</b> <br> <https://x.org> <mailto:a@b.c> a < b [a] (b) [c](d(e)f)", [
            .words(["<b>bold</b>", "<br>", "https://x.org", "mailto:a@b.c", "a", "<", "b", "[a]", "(b)", "c"]),
        ]),
        Frozen("private use", markdown: true, "\u{E02A}x *y* \u{F8FF}\n\nz *w*", [
            .words(["\u{E02A}x", "*y*", "\u{F8FF}"]),
            .words(["z", "w"]),
        ]),
        Frozen("rare letters", "𠮷野家 𝒜 𐍈 ǅ ﬁn Ａ１", [
            .words(["𠮷野家", "𝒜", "𐍈", "ǅ", "ﬁn", "Ａ１"]),
        ]),
    ]

    private static let samples: [Row] = [
        Row("en", "How your eyes move when you read", text: "d15ec9255e0cb5ca", words: "6646ad393001a842", 505, 7, 0),
        Row("en", "Alice in Wonderland (excerpt)", text: "82d8e633e8ca9957", words: "8882eb9102e9b2cc", 454, 6, 0),
        Row("en", "Welcome", text: "a5510f5f9e091626", words: "58fa62c4d3e32fe4", 285, 14, 7),
        Row("es", "Cómo se mueven tus ojos al leer", text: "dc040c59337e5f8c", words: "1801e2bec2c680c2", 525, 7, 0),
        Row("es", "Bienvenida", text: "be1d7b888ab48ab6", words: "f2c78053e8cdfc3f", 298, 14, 7),
        Row("fr", "Comment vos yeux se déplacent quand vous lisez", text: "781b3cb2b5f6ce8b", words: "52f04a287f888d0a", 556, 7, 0),
        Row("fr", "Bienvenue", text: "b10d7d8a96e17c48", words: "a168026c8adecf52", 309, 14, 7),
        Row("de", "Wie sich deine Augen beim Lesen bewegen", text: "336df18ca6b9e118", words: "6445c7b490f671a7", 474, 7, 0),
        Row("de", "Willkommen", text: "3c76a7791b8a37bf", words: "32f3d71edb4a2ac4", 278, 14, 7),
        Row("it", "Come si muovono gli occhi quando leggi", text: "8ea5213ddb6ce73c", words: "e1d50e70dd041e8e", 507, 7, 0),
        Row("it", "Per iniziare", text: "39393625ad6f227a", words: "fcfa5550f65838db", 288, 14, 7),
        Row("pt", "Como os olhos se movem durante a leitura", text: "ebea8f8b825faf64", words: "6d953c4d4235ec45", 530, 7, 0),
        Row("pt", "Boas-vindas", text: "2958fa81160d13eb", words: "4ada5a37cd79a566", 310, 14, 7),
        Row("nl", "Hoe je ogen bewegen als je leest", text: "674ccb1f0def66b8", words: "e63a2868c18b6f4a", 501, 7, 0),
        Row("nl", "Welkom", text: "c6de9257a7074519", words: "e4e9f3e007975f9e", 284, 14, 7),
        Row("sv", "Så rör sig dina ögon när du läser", text: "256f64ea2f5eb227", words: "7eeb9906feba973c", 470, 7, 0),
        Row("sv", "Välkommen", text: "cb63c29200a3a33f", words: "7317a0067a43b208", 270, 14, 7),
        Row("pl", "Jak poruszają się twoje oczy podczas czytania", text: "7acc83c2294effbe", words: "00dbffba0daed2ba", 449, 7, 0),
        Row("pl", "Witaj", text: "238e4f31c9584eb7", words: "aa24491325cb29b0", 254, 14, 7),
        Row("tr", "Okurken gözleriniz nasıl hareket eder", text: "99eb6df9ef3d9d55", words: "bb892fff6bedd113", 449, 7, 0),
        Row("tr", "Hoş geldiniz", text: "06b21893dc7f0521", words: "db3fb40df2156b0a", 248, 14, 7),
    ]
}
