import XCTest
@testable import DRCore

final class HTMLEntitiesTests: XCTestCase {
    private func d(_ s: String) -> String { HTMLEntities.decode(s) }

    func testTextWithoutAmpersandIsUntouched() {
        XCTAssertEqual(d(""), "")
        XCTAssertEqual(d("plain text"), "plain text")
        XCTAssertEqual(d("caf\u{E9} \u{65E5}\u{672C} \u{1F600}"), "caf\u{E9} \u{65E5}\u{672C} \u{1F600}")
    }

    func testCommonNamedReferences() {
        XCTAssertEqual(d("&amp; &lt; &gt; &quot; &apos;"), "& < > \" '")
        XCTAssertEqual(d("a&nbsp;b"), "a\u{A0}b")
        XCTAssertEqual(d("&copy; &reg; &trade; &deg; &euro; &pound; &yen; &cent;"), "\u{A9} \u{AE} \u{2122} \u{B0} \u{20AC} \u{A3} \u{A5} \u{A2}")
        XCTAssertEqual(d("&mdash; &ndash; &hellip; &bull; &middot;"), "\u{2014} \u{2013} \u{2026} \u{2022} \u{B7}")
        XCTAssertEqual(d("&lsquo;x&rsquo; &ldquo;y&rdquo; &laquo;z&raquo; &sbquo; &bdquo;"), "\u{2018}x\u{2019} \u{201C}y\u{201D} \u{AB}z\u{BB} \u{201A} \u{201E}")
        XCTAssertEqual(d("&shy;&zwj;&zwnj;"), "\u{AD}\u{200D}\u{200C}")
    }

    func testLatinLetters() {
        XCTAssertEqual(d("&eacute;&egrave;&ecirc;&euml; &aacute;&agrave;&acirc;&auml;&aring;&atilde; &ccedil; &ntilde; &ouml;&oslash; &uuml; &szlig; &aelig;"),
                       "\u{E9}\u{E8}\u{EA}\u{EB} \u{E1}\u{E0}\u{E2}\u{E4}\u{E5}\u{E3} \u{E7} \u{F1} \u{F6}\u{F8} \u{FC} \u{DF} \u{E6}")
        XCTAssertEqual(d("&Eacute;&Agrave;&Ouml;&Uuml;&Ccedil;&Ntilde;&AElig;&THORN;&eth;&yuml;&Yacute;"),
                       "\u{C9}\u{C0}\u{D6}\u{DC}\u{C7}\u{D1}\u{C6}\u{DE}\u{F0}\u{FF}\u{DD}")
        XCTAssertEqual(d("&OElig;&oelig;&Scaron;&scaron;&Yuml;"), "\u{152}\u{153}\u{160}\u{161}\u{178}")
    }

    func testLatin1TableRunsInCodePointOrder() {
        XCTAssertEqual(HTMLEntities.codePoint(forName: "nbsp"), 160)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "copy"), 169)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "laquo"), 171)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "shy"), 173)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "reg"), 174)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "raquo"), 187)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "iquest"), 191)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "Agrave"), 192)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "times"), 215)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "szlig"), 223)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "divide"), 247)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "yuml"), 255)
        // Every name of the block is there exactly once.
        let block = (160...255).compactMap { code in HTMLEntities.namedCodePoints.filter { $0.value == UInt32(code) } }
        XCTAssertEqual(block.count, 96)
        XCTAssertTrue(block.allSatisfy { !$0.isEmpty })
    }

    func testGreekAndSymbols() {
        XCTAssertEqual(HTMLEntities.codePoint(forName: "Alpha"), 913)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "Rho"), 929)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "Sigma"), 931)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "Omega"), 937)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "alpha"), 945)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "sigmaf"), 962)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "sigma"), 963)
        XCTAssertEqual(HTMLEntities.codePoint(forName: "omega"), 969)
        XCTAssertEqual(d("&pi; &sum; &infin; &ne; &le; &ge; &rarr; &larr; &hearts; &minus; &times; &frac12;"),
                       "\u{3C0} \u{2211} \u{221E} \u{2260} \u{2264} \u{2265} \u{2192} \u{2190} \u{2665} \u{2212} \u{D7} \u{BD}")
    }

    func testTableSize() {
        XCTAssertGreaterThanOrEqual(HTMLEntities.namedCount, 250)
    }

    func testNumericReferences() {
        XCTAssertEqual(d("&#65;&#x41;&#X41;&#97;"), "AAAa")
        XCTAssertEqual(d("&#8217; &#x2019; &#x1F600; &#128512;"), "\u{2019} \u{2019} \u{1F600} \u{1F600}")
        XCTAssertEqual(d("&#233;&#xE9;&#xe9;"), "\u{E9}\u{E9}\u{E9}")
        XCTAssertEqual(d("&#0000000065;"), "A")
    }

    func testNumericReferencesWithoutTheClosingSemicolon() {
        XCTAssertEqual(d("it&#8217s &#039t &#x41 end"), "it\u{2019}s 't A end")
        XCTAssertEqual(d("&#65b"), "Ab")
    }

    func testNumericReferencesInTheWindows1252Range() {
        XCTAssertEqual(d("&#128; &#130; &#133; &#145;&#146; &#147;&#148; &#149; &#150;&#151; &#153; &#159;"),
                       "\u{20AC} \u{201A} \u{2026} \u{2018}\u{2019} \u{201C}\u{201D} \u{2022} \u{2013}\u{2014} \u{2122} \u{178}")
        // Positions with no character are dropped.
        XCTAssertEqual(d("a&#129;b&#141;c&#143;d&#144;e&#157;f"), "abcdef")
    }

    func testInvalidNumericReferences() {
        XCTAssertEqual(d("&#0;"), "\u{FFFD}")
        XCTAssertEqual(d("&#xD800;&#xDFFF;"), "\u{FFFD}\u{FFFD}")
        XCTAssertEqual(d("&#1114112;"), "\u{FFFD}")
        XCTAssertEqual(d("&#x110000;"), "\u{FFFD}")
        XCTAssertEqual(d("&#99999999999999999999;"), "\u{FFFD}")
        XCTAssertEqual(d("&#xFFFFFFFFFFFFFFFFFFFF;"), "\u{FFFD}")
    }

    func testControlCharactersAreDroppedOrBecomeSpaces() {
        XCTAssertEqual(d("a&#1;b&#8;c&#11;d&#127;e"), "abcde")
        XCTAssertEqual(d("a&#9;b&#10;c&#12;d&#13;e"), "a b c d e")
        XCTAssertEqual(d("a&#xFFFE;b&#xFDD0;c"), "abc")
    }

    func testThingsThatAreNotReferencesStayAsWritten() {
        XCTAssertEqual(d("fish & chips"), "fish & chips")
        XCTAssertEqual(d("&"), "&")
        XCTAssertEqual(d("&;"), "&;")
        XCTAssertEqual(d("&#;"), "&#;")
        XCTAssertEqual(d("&#x;"), "&#x;")
        XCTAssertEqual(d("&unknown;"), "&unknown;")
        XCTAssertEqual(d("&amp"), "&amp")          // named references need their semicolon
        XCTAssertEqual(d("&nbsp x"), "&nbsp x")
        XCTAssertEqual(d("a=1&b=2&copy=3"), "a=1&b=2&copy=3")
        XCTAssertEqual(d("&AMP; &Amp; &LT;"), "&AMP; &Amp; &LT;")   // names are case sensitive
        XCTAssertEqual(d("&averyveryveryveryveryveryveryveryverylongname;"), "&averyveryveryveryveryveryveryveryverylongname;")
        XCTAssertEqual(d("&&amp;&"), "&&&")
    }

    func testOnlyOneLevelIsDecoded() {
        XCTAssertEqual(d("&amp;amp;"), "&amp;")
        XCTAssertEqual(d("&amp;#65;"), "&#65;")
        XCTAssertEqual(d("&amp;lt;"), "&lt;")
    }

    func testReferencesBesideMultibyteText() {
        XCTAssertEqual(d("\u{65E5}&amp;\u{672C}&#x1F600;\u{1F600}&eacute;"), "\u{65E5}&\u{672C}\u{1F600}\u{1F600}\u{E9}")
    }

    func testSlicesWorkAtAnyOffset() {
        let bytes = Array("xx&amp;yy&lt;zz".utf8)
        var out: [UInt8] = []
        HTMLEntities.decode(bytes[2..<10], into: &out)
        XCTAssertEqual(String(decoding: out, as: UTF8.self), "&yy&")   // the last "&" is cut off from its name: not a reference
        out = []
        HTMLEntities.decode(bytes[7..<13], into: &out)
        XCTAssertEqual(String(decoding: out, as: UTF8.self), "yy<")
    }

    func testHTML5Extras() {
        XCTAssertEqual(d("a&NewLine;b&Tab;c"), "a\nb\tc")
        XCTAssertEqual(d("&lpar;x&rpar; &lbrace;&rbrace; &mldr; &hairsp;"), "(x) {} \u{2026} \u{200A}")
        XCTAssertEqual(d("&check; &star;"), "\u{2713} \u{2606}")
    }
}
