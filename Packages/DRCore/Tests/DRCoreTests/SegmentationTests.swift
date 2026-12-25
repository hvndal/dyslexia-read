import XCTest
@testable import DRCore

/// Texts written without spaces (CONTRACT-R5, "Other scripts").
final class SegmentationTests: XCTestCase {
    /// The model files ship in the app; the tests read the same ones.
    static let phrases: URL = {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while dir.path != "/" {
            let hit = dir.appendingPathComponent("DyslexiaRead/Resources/Phrases")
            if FileManager.default.fileExists(atPath: hit.path) { return hit }
            dir.deleteLastPathComponent()
        }
        fatalError("Phrases folder not found")
    }()
    static func model(_ name: String) throws -> PhraseModel { try PhraseModel(json: Data(contentsOf: phrases.appendingPathComponent("phrases-" + name + ".json"))) }
    static let set = try! SegmenterSet(models: [.japanese: model("ja"), .chinese: model("zh-hans"), .thai: model("th")])

    private func cut(_ text: String, markdown: Bool = false) -> [[String]] {
        let p = Segmentation.prepare(text, markdown: markdown, using: Self.set)
        return TextModel.blocks(from: p.text, markdown: markdown, segmentation: p.segmentation).map(\.words)
    }

    func testJapaneseIsCutIntoPhrases() {
        XCTAssertEqual(cut("今日は天気がいいです。公園で犬と遊びました。"), [["今日は", "天気が", "いいです。", "公園で", "犬と", "遊びました。"]])
    }

    func testThePageShowsExactlyTheSourceCharacters() {
        for t in ["今日は天気がいいです。公園で犬と遊びました。", "今天天气很好，我们去公园散步。", "วันนี้อากาศดี เราไปเดินเล่นที่สวนสาธารณะ", "2024年にVRの本を読んだ。"] {
            let p = Segmentation.prepare(t, markdown: false, using: Self.set)
            let d = Document(title: "", text: p.text, segmentation: p.segmentation)
            let r = TextModel.render(d.blocks, words: 0..<d.wordCount)
            XCTAssertEqual(r.string, t)
            XCTAssertGreaterThan(d.wordCount, 3)
            // speech and highlight use the same offsets as the page
            XCTAssertEqual(SpeechPlan.offsets(for: d.blocks[0].words, tight: d.blocks[0].tight), r.wordRanges.map(\.lowerBound))
        }
    }

    func testMarksNeverSplitNumbersNamesQuotesOrPunctuation() {
        let words = cut("円周率は３．１４です。会費は１，０００円、「はい」と言った。https://example.com/a-b?c=1を見る。VRの本。")[0]
        XCTAssertTrue(words.contains("３．１４です。"), "\(words)")
        XCTAssertTrue(words.contains("１，０００円、"), "\(words)")
        XCTAssertTrue(words.contains("「はい」"), "\(words)")
        XCTAssertTrue(words.contains { $0.hasPrefix("https://example.com/a-b?c=1") }, "\(words)")
        for w in words {
            XCTAssertFalse(Segmentation.notAtStart.contains(w.unicodeScalars.first!), w)
            XCTAssertFalse(Segmentation.notAtEnd.contains(w.unicodeScalars.last!), w)
        }
    }

    func testThaiMarksStayWithTheirLetter() {
        for w in cut("น้ำท่วมที่กรุงเทพฯ เมื่อปีที่แล้ว เด็กๆ ไม่ได้ไปโรงเรียน")[0] {
            let c = w.unicodeScalars.first!.properties.generalCategory
            XCTAssertFalse(c == .nonspacingMark || w.unicodeScalars.first!.value == 0xE33, w)
        }
    }

    func testLatinTextIsReturnedUntouched() {
        for t in ["The weather is nice.\nWe go\r\nout.", "Zażółć gęślą jaźń", "한국어 문장에는 띄어쓰기가 있습니다.", "الطقس جميل اليوم.", "The sign said 東京 and nothing else.", ""] {
            let p = Segmentation.prepare(t, markdown: false, using: Self.set)
            XCTAssertEqual(p.text, t)
            XCTAssertEqual(p.segmentation, Segmentation.none)
        }
    }

    func testOneStrayKanaDoesNotMakeAChineseBookJapanese() {
        XCTAssertEqual(ScriptProfile.hanScript(in: String(repeating: "我們去公園散步", count: 60) + "あ"), .chinese)
        XCTAssertEqual(ScriptProfile.hanScript(in: "東京都庁は新宿にある"), .japanese)
    }

    func testWrappedLinesAreHealedAndRealLinesStayParagraphs() {
        let wrapped = "此開卷第一回也．作者自云：因曾歷過一番\n夢幻之后，故將真事隱去，而借通靈之說，\n撰此一書也．"
        XCTAssertEqual(cut(wrapped).count, 1)
        XCTAssertEqual(cut(wrapped).joined().joined(), wrapped.replacingOccurrences(of: "\n", with: ""))
        let lines = "第一章\n　吾輩は猫である。名前はまだ無い。\n「はい」\n　どこで生れたかとんと見当がつかぬ。\n　何でも薄暗い所だ。\n　吾輩はここで始めて人間というものを見た。しかもあとで聞くとそれは書生という種族であった。"
        XCTAssertEqual(cut(lines).count, 6)
    }

    func testMarkingTwiceChangesNothing() {
        let once = Segmentation.prepare("吾輩は猫である。\n名前はまだ無い。どこで生れたか。", markdown: false, using: Self.set)
        XCTAssertEqual(Segmentation.prepare(once.text, markdown: false, using: Self.set).text, once.text)
    }

    /// The rule existing readers depend on.
    func testADocumentSavedByVersion11KeepsItsWordNumbers() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00CF4FC964FF","title":"猫","text":"吾輩は猫である。\#u{200B}名前はまだ無い。 どこで生れたか。","isMarkdown":false,"wordCount":2,"position":1,"created":0,"updated":0}"#
        let d = try JSONDecoder().decode(Document.self, from: Data(json.utf8))
        XCTAssertNil(d.segmentation)
        XCTAssertEqual(d.blocks.flatMap(\.words), ["吾輩は猫である。名前はまだ無い。", "どこで生れたか。"])
        XCTAssertEqual(d.position, 1)
        XCTAssertTrue(d.blocks.allSatisfy { $0.tight.isEmpty })
    }

    func testAnOldDocumentCanBeConvertedWithoutLosingThePlace() {
        let text = "吾輩は猫である。名前はまだ無い。\n\nどこで生れたかとんと見当がつかぬ。 何でも薄暗い所だ。\n\n終わり。"
        let old = Document(title: "", text: text)
        let p = Segmentation.prepare(text, markdown: false, using: Self.set)
        let new = Document(title: "", text: p.text, segmentation: p.segmentation)
        let map = Segmentation.WordMap(from: old.blocks, to: new.blocks)
        let ow = old.blocks.flatMap(\.words), nw = new.blocks.flatMap(\.words)
        var last = -1
        for i in ow.indices {
            let j = map.newIndex(forOld: i)
            XCTAssertGreaterThan(j, last)
            XCTAssertTrue(ow[i].hasPrefix(nw[j]), "\(ow[i]) \(nw[j])")
            last = j
        }
    }

    func testSentenceEndsInOtherScripts() {
        let three = ["ar": "الطقس جميل اليوم. هل نذهب إلى الحديقة؟ نعم، هيا بنا!", "ur": "آج موسم اچھا ہے۔ کیا ہم باغ چلیں؟ ہاں چلو!",
                     "hi": "आज मौसम अच्छा है। क्या हम पार्क चलें? हाँ, चलो!", "hy": "Այսօր եղանակը լավն է։ Գնանք այգի։ Այո, գնանք։",
                     "ka": "დღეს კარგი ამინდია. წავიდეთ პარკში? კი, წავიდეთ!", "el": "Ο καιρός είναι καλός. Πάμε στο πάρκο; Ναι, πάμε!"]
        for (k, t) in three {
            let b = TextModel.blocks(from: t, markdown: false)
            XCTAssertEqual(TextModel.sentenceRanges(b, overlapping: 0..<TextModel.wordCount(b)).count, 3, k)
        }
        // ";" is only a question mark after a Greek letter
        XCTAssertEqual(TextModel.sentenceRanges(words: ["one;", "Two", "three."], paragraphStarts: [0]).count, 1)
    }

    func testThaiUnitsFollowTheSpacesAndCoverEveryWord() {
        let p = Segmentation.prepare("วันนี้อากาศดีมากและเราจะไปเดินเล่น ที่สวนสาธารณะใกล้บ้านของคุณยาย แล้วกลับมากินข้าว", markdown: false, using: Self.set)
        let b = TextModel.blocks(from: p.text, markdown: false, segmentation: p.segmentation)
        let n = TextModel.wordCount(b), s = TextModel.sentenceRanges(b, overlapping: 0..<n)
        XCTAssertGreaterThan(s.count, 1)
        XCTAssertEqual(s.first?.lowerBound, 0)
        XCTAssertEqual(s.last?.upperBound, n)
        for (x, y) in zip(s, s.dropFirst()) { XCTAssertEqual(x.upperBound, y.lowerBound) }
    }

    func testImportersJoinBrokenLinesWithoutAGap() {
        XCTAssertEqual(PDFTextCleaner.clean(pages: ["どこで生れたか\nとんと見当がつかぬ。"]), "どこで生れたかとんと見当がつかぬ。")
        XCTAssertEqual(EPUBImporter.plainText(fromXHTML: "<p>今日は天気が\nいいです。</p>"), "今日は天気がいいです。")
        XCTAssertEqual(EPUBImporter.plainText(fromXHTML: "<p><ruby>今日<rp>（</rp><rt>きょう</rt><rp>）</rp></ruby>は</p>"), "今日は")
        XCTAssertEqual(EPUBImporter.plainText(fromXHTML: "<p>きょうは ようちえんで</p>"), "きょうは ようちえんで")   // a gap the author wrote stays
        XCTAssertEqual(EPUBImporter.plainText(fromXHTML: "<p>名前はまだ無い。<br/>\n　どこで生れたか。</p>"), "名前はまだ無い。\n\nどこで生れたか。")
        XCTAssertEqual(EPUBImporter.plainText(fromXHTML: "<p>one<br/>two\nthree</p>"), "one two three")
    }

    func testPageNumbersInOtherDigits() {
        for n in ["第12頁", "第 12 页", "12쪽", "١٢", "۱۲", "१२", "১২", "๑๒", "１２", "Стр. 12", "Σελίδα 12", "עמוד 12", "صفحة ١٢"] { XCTAssertTrue(PDFTextCleaner.isPageNumber(n), n) }
        for n in ["第一章", "صفحة", "12 яблок", "第"] { XCTAssertFalse(PDFTextCleaner.isPageNumber(n), n) }
    }

    func testEveryScriptHasAProfileAndJoinedOnesAreNeverSpaced() {
        for s in Script.allCases { XCTAssertEqual(ScriptProfile.of(s).script, s) }
        for s in [Script.arabic, .devanagari, .bengali, .tamil, .otherIndic, .khmer, .myanmar] {
            XCTAssertTrue(ScriptProfile.of(s).keepsLettersTogether)
            XCTAssertFalse(ScriptProfile.of(s).allowsBoldStarts)
        }
        for s in [Script.latin, .greek, .cyrillic] { XCTAssertFalse(ScriptProfile.of(s).keepsLettersTogether); XCTAssertTrue(ScriptProfile.of(s).allowsBoldStarts) }
        XCTAssertEqual(Script.allCases.filter { ScriptProfile.of($0).isRightToLeft }, [.hebrew, .arabic])
    }

    func testLatinImportsKeepTheSpaceBetweenQuotes() {
        XCTAssertEqual(EPUBImporter.plainText(fromXHTML: "<p>“Yes.”\n“Why?”</p>"), "“Yes.” “Why?”")
        XCTAssertEqual(EPUBImporter.plainText(fromXHTML: "<p>“Yes.”<br/>“Why?”</p>"), "“Yes.” “Why?”")
        XCTAssertEqual(PDFTextCleaner.clean(pages: ["he said “yes”\n“no” and left"]), "he said “yes” “no” and left")
        XCTAssertEqual(Segmentation.spoken(["“Yes.”", "“Why?”", "(she", "asked)"]), "“Yes.” “Why?” (she asked)")
    }

    func testVoiceAndRecapShowNoGaps() {
        XCTAssertEqual(Segmentation.spoken(["今日は", "天気が", "いいです。", "The", "end."]), "今日は天気がいいです。 The end.")
        let p = Segmentation.prepare("今日は天気がいいです。公園で犬と遊びました。", markdown: false, using: Self.set)
        let b = TextModel.blocks(from: p.text, markdown: false, segmentation: p.segmentation)
        XCTAssertEqual(ResumeRecap.recapText(blocks: b, before: 5), "今日は天気がいいです。公園で犬と")
    }

    func testOnlyTheNeededPhraseFileIsRead() {
        var asked: [String] = []
        for t in ["The weather is nice.", "今日は天気がいいです。", "我們去公園散步，你說對嗎？", "我们去公园散步，你说对吗？", "เราไปเดินเล่นที่สวนสาธารณะ"] {
            _ = Segmentation.prepare(t, markdown: false) { asked.append($0); return try? Data(contentsOf: Self.phrases.appendingPathComponent("phrases-\($0).json")) }
        }
        XCTAssertEqual(asked, ["ja", "zh-hant", "zh-hans", "th"])
        let p = Segmentation.prepare("今日は天気がいいです。公園で犬と遊びました。", markdown: false) { _ in nil }
        XCTAssertEqual(TextModel.blocks(from: p.text, markdown: false, segmentation: p.segmentation).map(\.words), [["今日は天気がいいです。", "公園で犬と遊びました。"]])
    }

    func testOldJapaneseAndRussianFilesAreReadAndLatinOnesAreLeftAlone() throws {
        let ja = "吾輩は猫である。名前はまだ無い。どこで生れたかとんと見当がつかぬ。", ru = "Сегодня хорошая погода. ВНИМАНИЕ"
        XCTAssertEqual(LegacyText.decode(try XCTUnwrap(ja.data(using: .shiftJIS))), ja)
        XCTAssertEqual(LegacyText.decode(try XCTUnwrap(ru.data(using: .windowsCP1251))), ru)
        XCTAssertEqual(LegacyText.decode(try XCTUnwrap(ru.data(using: LegacyText.koi8R))), ru)
        let latin: [(String, String.Encoding)] = [("L’été dernier, à la fête de l’école, j’ai mangé une crêpe… Où ça ? Là-bas.", .windowsCP1252),
            ("Zażółć gęślą jaźń, proszę państwa.", .windowsCP1250), ("Æøå", .windowsCP1252), ("ÀÉÈÙÂÊÎÔÛÄËÏÖÜÇ", .windowsCP1252), ("plain", .ascii), ("", .ascii)]
        for (t, e) in latin { XCTAssertNil(LegacyText.decode(try XCTUnwrap(t.data(using: e))), t) }
    }
}
