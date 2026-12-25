import XCTest
@testable import DRCore

final class TextSearchTests: XCTestCase {
    private func blocks(_ s: String) -> [Block] { TextModel.blocks(from: s, markdown: false) }
    private func find(_ q: String, _ s: String, limit: Int = 200) -> [FoundWord] { TextSearch.find(q, in: blocks(s), limit: limit) }
    /// The parts that matched, as they stand in the text.
    private func matches(_ q: String, _ s: String) -> [String] { find(q, s).map(\.match) }

    // MARK: What counts as the same

    func testCaseAccentsAndApostrophes() {
        XCTAssertEqual(matches("dont", "I don't. I don’t. DONT! I do not."), ["don't", "don’t", "DONT"])
        XCTAssertEqual(matches("don't", "I don't. I don’t. DONT!"), ["don't", "don’t", "DONT"])
        XCTAssertEqual(matches("cafe", "Café CAFÉ cafe\u{301} cafe"), ["Café", "CAFÉ", "café", "cafe"])
        XCTAssertEqual(matches("CAFÉ", "a café"), ["café"])
        XCTAssertEqual(matches("lete", "l’été"), ["l’été"], "letters written together, with or without the mark")
        XCTAssertEqual(matches("strasse", "Die Straße."), ["Straße"])
        XCTAssertEqual(matches("Straße", "Die Strasse."), ["Strasse"])
        XCTAssertEqual(matches("istanbul", "İstanbul ISTANBUL ıstanbul"), ["İstanbul", "ISTANBUL", "ıstanbul"])
        XCTAssertEqual(matches("lodz", "Łódź"), ["Łódź"])
        XCTAssertEqual(matches("smorgasbord", "Smörgåsbord"), ["Smörgåsbord"])
        XCTAssertEqual(matches("oeuvre", "Œuvre"), ["Œuvre"])
        XCTAssertEqual(matches("viet", "Việt Nam"), ["Việt"])
        XCTAssertEqual(matches("ёлка", "Ёлка елка"), ["Ёлка", "елка"])
        XCTAssertEqual(matches("ΟΔΟΣ", "οδός"), ["οδός"], "the last letter has a form of its own")
        XCTAssertEqual(matches("fine", "ﬁne"), ["ﬁne"])
        XCTAssertEqual(matches("a1", "Ａ１"), ["Ａ１"])
        XCTAssertEqual(matches("كتاب", "كِتَاب"), ["كِتَاب"])
        XCTAssertEqual(matches("か\u{3099}", "かが"), ["が"], "a mark that is a letter of its own, typed loose")
    }

    func testAPhraseGoesAcrossWordsAndPunctuation() {
        XCTAssertEqual(matches("the wolf", "The wolf. The, “wolf”! the big wolf"), ["The wolf", "The, “wolf"])
        XCTAssertEqual(matches("well known", "well-known, well known, wellknown"), ["well-known", "well known"])
        XCTAssertEqual(matches("well-known", "well-known, well known, wellknown"), ["well-known", "well known", "wellknown"])
        XCTAssertEqual(matches("wellknown", "well-known, well known, wellknown"), ["well-known", "wellknown"], "a word does not run into the next one")
        XCTAssertEqual(matches("  she   said ", "“Oh,” she said."), ["she said"])
        XCTAssertEqual(matches("oh she", "“Oh,” she said."), ["Oh,” she"])
        XCTAssertEqual(matches("one\ntwo", "one two"), ["one two"], "a query with a line end")
        XCTAssertEqual(matches("end start", "The end\n\nStart here"), [], "not across paragraphs")
        XCTAssertEqual(matches("a — b", "a — b a b"), ["a — b", "a b"])
    }

    func testShortQueriesOnlyAtTheStartOfAWord() {
        XCTAssertEqual(matches("cat", "cats education cat’s scatter Cat"), ["cat", "cat", "Cat"])
        XCTAssertEqual(matches("a", "alpha beta a"), ["a", "a"])
        XCTAssertEqual(matches("art", "state-of-the-art party"), ["art"])
        XCTAssertEqual(matches("20", "In 2010 and 1920."), ["20"])
        XCTAssertEqual(matches("haus", "Krankenhaus Haus"), ["haus", "Haus"], "four letters are found inside words")
        XCTAssertEqual(matches("猫", "吾輩は猫である。"), ["猫"], "scripts without spaces have no word starts")
    }

    func testSignsThatCarryAMeaning() {
        XCTAssertEqual(matches("100%", "100% and 100"), ["100%"])
        XCTAssertEqual(matches("100", "100% and 100"), ["100", "100"])
        XCTAssertEqual(matches("c#", "C# or C"), ["C#"])
        XCTAssertEqual(matches("me@example.org", "Write to me@example.org."), ["me@example.org"])
        XCTAssertEqual(matches("😀", "Hello 😀 there"), ["😀"])
        XCTAssertEqual(matches("5 €", "5 € 5"), ["5 €"])
    }

    // MARK: Results

    func testResultsCarryTheWordNumberAndTheWordsAround() {
        let text = "# The wolf\n\nOne two three four five six seven the wolf, one two three four five six seven.\n\nWolf"
        let got = find("wolf", text)
        XCTAssertEqual(got.map(\.word), [1, 10, 18])
        XCTAssertEqual(got.map(\.id), [1, 10, 18])
        let all = blocks(text).flatMap(\.words)
        XCTAssertEqual(got.map { all[$0.word] }, ["wolf", "wolf,", "Wolf"])
        XCTAssertEqual(got[0], FoundWord(word: 1, before: "The ", match: "wolf", after: ""))
        XCTAssertEqual(got[1], FoundWord(word: 10, before: "…three four five six seven the ", match: "wolf", after: ", one two three four five six…"))
        XCTAssertEqual(got[2], FoundWord(word: 18, before: "", match: "Wolf", after: ""))
    }

    func testAMatchInsideAWordKeepsTheRestOfTheWord() {
        XCTAssertEqual(find("wolf", "A “werewolves” wolfish"), [
            FoundWord(word: 2, before: "A “werewolves” ", match: "wolf", after: "ish"),
        ])
        XCTAssertEqual(find("wolv", "A “werewolves” ran"), [FoundWord(word: 1, before: "A “were", match: "wolv", after: "es” ran")])
    }

    func testSnippetsReadAsTheTextDoes() {
        let text = "Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do."
        for q in ["Alice", "tired of", "sister on the bank", "do", "having nothing to do", "very"] {
            for f in find(q, text) {
                let whole = (f.before + f.match + f.after).replacingOccurrences(of: "…", with: "")
                XCTAssertTrue(text.contains(whole), "\(q): \(whole)")
                XCTAssertLessThanOrEqual(f.before.split(separator: " ").count, 7)
                XCTAssertLessThanOrEqual(f.after.split(separator: " ").count, 7)
            }
        }
    }

    func testLongWordsAndScriptsWithoutSpacesAreCut() {
        let line = String(repeating: "山", count: 300) + "猫" + String(repeating: "川", count: 300)
        let f = find("猫", line)[0]
        XCTAssertEqual(f.match, "猫")
        XCTAssertEqual(f.before, "…" + String(repeating: "山", count: 60))
        XCTAssertEqual(f.after, String(repeating: "川", count: 60) + "…")
        let link = find("wolf", "See https://example.com/" + String(repeating: "path/", count: 60) + "wolf now")[0]
        XCTAssertLessThanOrEqual(link.before.count, 61)
        XCTAssertEqual(link.after, " now")
    }

    func testPicturesAreNeitherFoundNorShown() {
        let p = TextModel.pictureWord
        XCTAssertEqual(find(p, "a\n\n\(p)\n\nb"), [])
        XCTAssertEqual(find("boat", "The red \(p) boat")[0].before, "The red ")
        XCTAssertEqual(find("boat", "one\n\n\(p)\n\nThe boat").map(\.word), [3], "a picture counts as a word")
    }

    func testAWordIsListedOnceAndOrderAndLimitHold() {
        XCTAssertEqual(find("toto", "totototo toto").map(\.word), [0, 1])
        let text = (0..<900).map { $0 % 3 == 0 ? "wolf" : "word" }.joined(separator: " ")
        XCTAssertEqual(find("wolf", text).count, 200)
        XCTAssertEqual(find("wolf", text, limit: 1_000).map(\.word), Array(stride(from: 0, to: 900, by: 3)))
        XCTAssertEqual(find("wolf", text, limit: 1).map(\.word), [0])
        XCTAssertEqual(find("wolf", text, limit: 0), [])
        XCTAssertEqual(find("wolf", text, limit: -4), [])
    }

    func testEmptyAndStrangeQueries() {
        for q in ["", " ", "\n\t", "—", "?!", "'", "\u{301}", "\u{200B}", TextModel.pictureWord] { XCTAssertEqual(find(q, "one — two ? 'three'"), [], q) }
        XCTAssertEqual(TextSearch.find("a", in: []), [])
        XCTAssertEqual(find("nothing", "one two"), [])
        XCTAssertEqual(find(String(repeating: "long query ", count: 5_000), "long query"), [])
        XCTAssertEqual(matches("\u{FEFF}one", "one"), ["one"], "an invisible character that came along when copying")
    }

    /// Every result against the plain definition: small letters without accents, words kept apart.
    func testAgainstThePlainDefinition() {
        var seed: UInt64 = 5
        func random(_ n: Int) -> Int { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return Int(seed % UInt64(n)) }
        let written = ["ab", "ba", "Äb", "a", "B", "“ab”", "—", "aab", "bß", "Åb,"], plain = ["ab", "ba", "ab", "a", "b", "ab", "", "aab", "bss", "ab"]
        for _ in 0..<2_000 {
            let picks = (0..<(1 + random(14))).map { _ in random(written.count) }
            let query = ["abab", "aabb", "ab ab", "b a", "abb", "bss", "a", "ab", "aab ab"][random(9)]
            let isShort = query.count <= 3 && !query.contains(" ")
            // Letters of all words in a row, a space where the next word with letters begins, and the word each letter is in.
            var row: [Character] = [], owner: [Int] = []
            for (i, p) in picks.enumerated() where !plain[p].isEmpty {
                if !row.isEmpty { row.append(" "); owner.append(i) }
                for c in plain[p] { row.append(c); owner.append(i) }
            }
            var expected: [Int] = [], at = 0
            let needle = Array(query)
            while at + needle.count <= row.count {
                let begins = at == 0 || row[at - 1] == " "
                if Array(row[at..<(at + needle.count)]) == needle, begins || !(isShort || query == "b a") {
                    expected.append(owner[at])
                    at += needle.count
                    while at < row.count, owner[at] == expected.last! { at += 1 }
                } else { at += 1 }
            }
            let text = picks.map { written[$0] }.joined(separator: " ")
            XCTAssertEqual(find(query, text).map(\.word), expected, "\(query) in \(text)")
        }
    }

    func testABookOf5MBIsSearchedInOnePass() {
        let page = blocks(Samples.all[1].text)
        var all: [Block] = [], start = 0
        while start < 900_000 {
            for b in page { all.append(Block(heading: false, start: start, words: b.words)); start += b.words.count }
        }
        all.append(Block(heading: false, start: start, words: ["Zébra-fish!"]))
        let started = Date()
        XCTAssertEqual(TextSearch.find("zebrafish", in: all).map(\.word), [start])
        // About 0.06 s in the app. This limit is for the slow test build on a busy machine.
        XCTAssertLessThan(Date().timeIntervalSince(started), 15)
    }
}
