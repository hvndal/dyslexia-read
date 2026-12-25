import XCTest
@testable import DRCore

/// The PDF and EPUB clean-up with texts that have no capitals, no spaces or other letters: no sentence may get lost.
final class ImportOtherScriptsTests: XCTestCase {
    private static let sentences: [String: [String]] = [
        "ja": ["雨は七日のあいだ降りつづいて、川のそばの村では誰もそのことを口にしなかった。", "八日目に日がさして、年老いた橋守は戸をあけ、長いあいだ水を見ていた。", "「もう舟を出してもいいころだ」と彼は小さな声で言った。",
               "子どもたちは岸辺に走っていき、流れてきた木の枝を集めはじめた。", "その夜、町から来た手紙が一通、机の上に置かれていた。"],
        "zh": ["雨一连下了七天，河边的村子里没有人提起这件事。", "第八天太阳出来了，看桥的老人打开门，久久地望着河水。", "“现在可以把船推出去了。”他小声地说。", "孩子们跑到岸边，开始捡起漂来的树枝。", "那天晚上，桌子上放着一封从城里寄来的信。"],
        "th": ["ฝนตกติดต่อกันเจ็ดวัน และไม่มีใครในหมู่บ้านริมแม่น้ำพูดถึงเรื่องนี้เลย", "ในวันที่แปดดวงอาทิตย์ก็ออกมา ชายชราผู้เฝ้าสะพานเปิดประตูและมองดูน้ำอยู่นาน", "เด็กๆ วิ่งไปที่ริมฝั่งและเริ่มเก็บกิ่งไม้ที่ลอยมา"],
        "ru": ["Дождь шёл семь дней, и никто в деревне у реки не сказал об этом ни слова.", "На восьмой день вышло солнце, и старый смотритель моста открыл дверь и долго смотрел на воду.", "Дети побежали к берегу и стали собирать ветки, которые принесла река."],
        "ar": ["استمر المطر سبعة أيام، ولم يقل أحد في القرية قرب النهر كلمة واحدة عنه.", "في اليوم الثامن طلعت الشمس، وفتح حارس الجسر العجوز الباب ونظر إلى الماء طويلا.", "ركض الأطفال إلى الضفة وبدأوا يجمعون الأغصان التي حملها النهر."],
    ]

    private func letters(_ s: String) -> String { String(String.UnicodeScalarView(s.unicodeScalars.filter { $0.properties.isAlphabetic || $0.properties.generalCategory == .nonspacingMark })) }

    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state ^ (state >> 29) }
    }

    /// A sentence that is not in the book twice: its pieces in another order, and its full stop at the end.
    private func varied(_ own: [String], unspaced: Bool, using random: inout Dice) -> String {
        let one = own.randomElement(using: &random)!
        guard let stop = one.last else { return one }
        if unspaced {
            let c = Array((own.randomElement(using: &random)! + one).filter { !$0.isPunctuation })
            let cut = Int.random(in: 5..<c.count - 5, using: &random)
            return String(c[cut...] + c[..<cut]) + (stop.isPunctuation ? "\(stop)" : "")
        }
        return (own.randomElement(using: &random)! + " " + one).filter { !$0.isPunctuation }.split(separator: " ").shuffled(using: &random).joined(separator: " ") + "\(stop)"
    }

    /// Lines as a page shows them: 34 letters without spaces, whole words elsewhere.
    private func lines(_ paragraph: String, unspaced: Bool) -> [String] {
        if unspaced {
            let c = Array(paragraph)
            return stride(from: 0, to: c.count, by: 34).map { String(c[$0..<min(c.count, $0 + 34)]) }
        }
        var out = [""]
        for w in paragraph.split(separator: " ") {
            if out[out.count - 1].count + w.count > 60 { out.append("") }
            out[out.count - 1] += (out[out.count - 1].isEmpty ? "" : " ") + w
        }
        return out
    }

    func testBooksKeepEverySentence() {
        for (code, own) in Self.sentences {
            let unspaced = ["ja", "zh", "th"].contains(code)
            for sized in [true, false] {
                var pages: [PDFPageText] = [], said = "", random = Dice(state: 7)
                for p in 0..<14 {
                    var body: [String] = []
                    for _ in 0..<4 {
                        let paragraph = (0..<4).map { _ in varied(own, unspaced: unspaced, using: &random) }.joined(separator: unspaced ? "" : " ")
                        said += paragraph
                        body += lines(paragraph, unspaced: unspaced)
                    }
                    body.append(String(p + 1))
                    pages.append(PDFPageText(text: body.joined(separator: "\n"), lineSizes: sized ? body.map { _ in 11 } : nil))
                }
                let c = PDFTextCleaner.cleanup(pages: pages, language: code)
                XCTAssertEqual(letters(c.text()), letters(said), "\(code), sizes \(sized): \(c.summary.map { "\($0.reason) \($0.sample)" })")
                if code == "ja" || code == "zh" { XCTAssertFalse(c.text().contains(" "), code) }
            }
        }
    }

    func testEPUBLeavesOutReadingAidsAndGaps() throws {
        let body = "<h1>第一章</h1><p><ruby>雨<rt>あめ</rt></ruby>は<ruby><rb>七日</rb><rp>(</rp><rt>なのか</rt><rp>)</rp></ruby>のあいだ\n降りつづいた。</p><p>村では誰も<br/>口にしなかった。</p>"
        let opf = "<?xml version=\"1.0\"?><package><metadata><dc:title>雨</dc:title></metadata><manifest><item id=\"a\" href=\"a.xhtml\" media-type=\"application/xhtml+xml\"/></manifest><spine><itemref idref=\"a\"/></spine></package>"
        let zip = FakeZip([("mimetype", "application/epub+zip"), ("META-INF/container.xml", EPUBImporterTests.container), ("OEBPS/content.opf", opf), ("OEBPS/a.xhtml", "<html><body>\(body)</body></html>")])
        let text = try EPUBImporter.book(from: zip).cleanup.text()
        XCTAssertTrue(text.contains("雨は七日のあいだ降りつづいた。"), text)
        XCTAssertFalse(text.contains("あめ") || text.contains("なのか"), text)
        XCTAssertTrue(text.contains("口にしなかった。"), text)
    }

    /// Search, chapters and "Put back" in a text whose words are marked.
    func testMarkedTextIsFoundAndNamedWithoutGaps() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../DyslexiaRead/Resources/Phrases").standardizedFileURL
        func cut(_ s: String) -> (text: String, segmentation: Int) {
            Segmentation.prepare(s, markdown: false) { try? Data(contentsOf: folder.appendingPathComponent("phrases-\($0).json")) }
        }
        let own = Self.sentences["ja"]!
        let raw = "# 第一章 雨の村\n\n" + own.joined() + "\n\n# 第二章 町からの手紙\n\n" + own.reversed().joined()
        let made = cut(raw)
        XCTAssertEqual(made.segmentation, Segmentation.marked)
        let blocks = TextModel.blocks(from: made.text, markdown: false, segmentation: made.segmentation)
        XCTAssertGreaterThan(TextModel.wordCount(blocks), 60)
        XCTAssertEqual(Chapters.list(blocks).map(\.title).filter { !$0.isEmpty }, ["第一章 雨の村", "第二章 町からの手紙"])
        for query in ["年老いた橋守は戸をあけ", "川のそば", "手紙"] {
            let hits = TextSearch.find(query, in: blocks)
            XCTAssertGreaterThanOrEqual(hits.count, 2, query)
            for h in hits { XCTAssertEqual(h.match, query); XCTAssertFalse((h.before + h.after).trimmingCharacters(in: .whitespaces).contains(" "), h.before + "|" + h.after) }
        }
        // A place stays at its word when a part comes back.
        let parts = [ImportPart(text: "目次 第一章 雨の村 第二章 町からの手紙", reason: .contents), ImportPart(text: own.joined()), ImportPart(text: own.reversed().joined())]
        let small = ImportCleanup(parts: parts), full = ImportCleanup(parts: parts, putBack: [.contents])
        let count = { (s: String) in let c = cut(s); return TextModel.wordCount(TextModel.blocks(from: c.text, markdown: false, segmentation: c.segmentation)) }
        func words(_ c: ImportCleanup) -> [String] { let t = cut(c.text()); return TextModel.blocks(from: t.text, markdown: false, segmentation: t.segmentation).flatMap(\.words) }
        let a = words(small), b = words(full)
        for w in a.indices { XCTAssertEqual(b[small.place(w, movingTo: full, counting: count)], a[w]) }
    }
}
