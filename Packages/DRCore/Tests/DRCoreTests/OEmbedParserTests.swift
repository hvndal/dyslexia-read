import XCTest
@testable import DRCore

final class OEmbedParserTests: XCTestCase {
    // MARK: Fixtures

    /// The answer X's endpoint really gave for the first post ever made, kept exactly as received (escaped slashes,
    /// `<` for "<", a `&mdash;` author line after the paragraph).
    private let realAnswer = #"{"url":"https:\/\/x.com\/jack\/status\/20","author_name":"jack","author_url":"https:\/\/x.com\/jack","html":"<blockquote class=\"twitter-tweet\"><p lang=\"en\" dir=\"ltr\">just setting up my twttr<\/p>&mdash; jack (@jack) <a href=\"https:\/\/x.com\/jack\/status\/20?ref_src=twsrc%5Etfw\">March 21, 2006<\/a><\/blockquote>\n\n","width":550,"height":null,"type":"rich","cache_age":"3153600000","provider_name":"X","provider_url":"https:\/\/x.com","version":"1.0"}"#

    /// What the endpoint answers for a profile address: a timeline link, no post.
    private let profileAnswer = #"{"url":"https:\/\/x.com\/jack","title":"","html":"<a class=\"twitter-timeline\" href=\"https:\/\/x.com\/jack?ref_src=twsrc%5Etfw\">Posts by jack<\/a>\n","width":null,"height":null,"type":"rich","cache_age":"3153600000","provider_name":"X","provider_url":"https:\/\/x.com","version":"1.0"}"#

    /// An answer built from an HTML string, so the quoting in the tests stays readable.
    private func answer(html: String, author: Any? = "Alex Rivera") -> Data {
        var object: [String: Any] = ["url": "https://x.com/alex/status/1", "html": html, "type": "rich", "version": "1.0", "width": 550]
        if let author { object["author_name"] = author }
        return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    private func post(_ paragraphHTML: String, tail: String = "&mdash; Alex Rivera (@alex) <a href=\"https://x.com/alex/status/1?ref_src=twsrc%5Etfw\">December 3, 2026</a>") -> String {
        "<blockquote class=\"twitter-tweet\"><p lang=\"en\" dir=\"ltr\">\(paragraphHTML)</p>\(tail)</blockquote>\n<script async src=\"https://platform.twitter.com/widgets.js\" charset=\"utf-8\"></script>\n"
    }

    private func text(_ paragraphHTML: String, file: StaticString = #filePath, line: UInt = #line) -> String? {
        OEmbedParser.postText(json: answer(html: post(paragraphHTML)))?.text
    }

    // MARK: Real shapes

    func testTheRealAnswerForTheFirstPost() throws {
        let result = try XCTUnwrap(OEmbedParser.postText(json: Data(realAnswer.utf8)))
        XCTAssertEqual(result.author, "jack")
        XCTAssertEqual(result.text, "just setting up my twttr")
    }

    func testAProfileAnswerHasNoPost() {
        XCTAssertNil(OEmbedParser.postText(json: Data(profileAnswer.utf8)))
    }

    func testMentionsAndHashtagsStayAndPictureTailGoes() throws {
        let html = "<blockquote class=\"twitter-tweet\"><p lang=\"en\" dir=\"ltr\">Sunsets don&#39;t get much better than this one over "
            + "<a href=\"https://twitter.com/GrandTetonNPS?ref_src=twsrc%5Etfw\">@GrandTetonNPS</a>. "
            + "<a href=\"https://twitter.com/hashtag/nature?src=hash&amp;ref_src=twsrc%5Etfw\">#nature</a> "
            + "<a href=\"https://twitter.com/hashtag/sunset?src=hash&amp;ref_src=twsrc%5Etfw\">#sunset</a> "
            + "<a href=\"http://t.co/YuKy2rcjyU\">pic.twitter.com/YuKy2rcjyU</a></p>&mdash; US Department of the Interior (@Interior) "
            + "<a href=\"https://twitter.com/Interior/status/463440424141459456?ref_src=twsrc%5Etfw\">May 5, 2014</a></blockquote>\n"
            + "<script async src=\"https://platform.twitter.com/widgets.js\" charset=\"utf-8\"></script>\n"
        let result = try XCTUnwrap(OEmbedParser.postText(json: answer(html: html, author: "US Department of the Interior")))
        XCTAssertEqual(result.author, "US Department of the Interior")
        XCTAssertEqual(result.text, "Sunsets don't get much better than this one over @GrandTetonNPS. #nature #sunset")
    }

    func testLineBreaksEntitiesAndShortLink() {
        let t = text("Line one<br>Line two<br><br>Third &amp; last &quot;quoted&quot; &lt;3 &gt; 5 <a href=\"https://t.co/AbC123\">https://t.co/AbC123</a>")
        XCTAssertEqual(t, "Line one\nLine two\n\nThird & last \"quoted\" <3 > 5")
    }

    func testBreakTagsInEveryFormAreNewlines() {
        XCTAssertEqual(text("a<br>b<br/>c<BR />d"), "a\nb\nc\nd")
    }

    func testManyBlankLinesBecomeOne() {
        XCTAssertEqual(text("a<br><br><br><br>b"), "a\n\nb")
        XCTAssertEqual(text("<br>a<br><br>"), "a")
    }

    // MARK: Links

    func testShortLinkInTheMiddleLeavesOneSpace() {
        XCTAssertEqual(text("Read <a href=\"https://t.co/zzz\">https://t.co/zzz</a> now"), "Read now")
    }

    func testAnyTextOnAShortLinkIsDropped() {
        // X only ever shows the address as the link text, but the t.co address is what marks the link.
        XCTAssertEqual(text("Read <a href=\"https://t.co/zzz\">this article</a> now"), "Read now")
        XCTAssertEqual(text("Read <a href=\"http://t.co/zzz\">this article</a> now"), "Read now")
    }

    func testLongAddressesAreDroppedButSiteNamesStay() {
        XCTAssertEqual(text("See <a href=\"https://t.co/q\">nytimes.com/2026/12/03/world/story.html</a> and <a href=\"https://example.com\">bbc.co.uk</a> too"),
                       "See and bbc.co.uk too")
        XCTAssertEqual(text("See https://example.com/a?b=c and pic.twitter.com/abc123 and t.co/xyz."), "See and and")
        XCTAssertEqual(text("go to example.com/some/path now, or bbc.co.uk"), "go to now, or bbc.co.uk")
    }

    func testMentionsHashtagsAndCashtagsAreKept() {
        XCTAssertEqual(text("<a href=\"https://x.com/some_user\">@some_user</a> <a href=\"https://x.com/hashtag/NoSpace\">#NoSpace</a> <a href=\"https://x.com/search?q=%24TSLA\">$TSLA</a>"),
                       "@some_user #NoSpace $TSLA")
    }

    func testAPostThatIsOnlyAPictureOrALinkHasNoText() {
        XCTAssertNil(OEmbedParser.postText(json: answer(html: post("<a href=\"https://t.co/x\">pic.twitter.com/x</a>"))))
        XCTAssertNil(OEmbedParser.postText(json: answer(html: post("<a href=\"https://t.co/x\">https://t.co/x</a>"))))
        XCTAssertNil(OEmbedParser.postText(json: answer(html: post("https://example.com/story"))))
        XCTAssertNil(OEmbedParser.postText(json: answer(html: post("  <br>  &nbsp; "))))
        XCTAssertNil(OEmbedParser.postText(json: answer(html: post(""))))
    }

    func testLooksLikeAddress() {
        for yes in ["https://t.co/abc", "http://example.com", "HTTPS://Example.com/x.", "pic.twitter.com/abc", "pic.x.com/abc", "t.co/abc",
                    "example.com/path", "www.example.co.uk/a/b", "sub.example.org/x?y=1", "https://t.co/abc\u{2026}"] {
            XCTAssertTrue(OEmbedParser.looksLikeAddress(yes), yes)
        }
        for no in ["", "@name", "#tag", "$TSLA", "bbc.co.uk", "example.com", "and/or", "1.5/2", "hello", "https://", "http://",
                   "two words", "e.g./i.e.", "/path", ".com/x"] {
            XCTAssertFalse(OEmbedParser.looksLikeAddress(no), no)
        }
    }

    // MARK: Text

    func testWhitespaceAndNoBreakSpacesCollapse() {
        XCTAssertEqual(text("  lots \t of\u{00A0}\u{00A0}space &nbsp;here  "), "lots of space here")
    }

    func testUnicodeEmojiAndNumericReferences() {
        XCTAssertEqual(text("Caf\u{E9} \u{2615} \u{65E5}\u{672C}\u{8A9E} \u{1F600} &#x1F680; &#8217;"), "Caf\u{E9} \u{2615} \u{65E5}\u{672C}\u{8A9E} \u{1F600} \u{1F680} \u{2019}")
        // A zero-width joiner sequence (family emoji) is kept whole.
        let family = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}"
        XCTAssertEqual(text("My \(family)"), "My \(family)")
    }

    func testOlderEmbedsDrawEmojiAsPicturesWithAltText() {
        XCTAssertEqual(text("Good morning <img src=\"https://example.com/e/1f600.png\" alt=\"\u{1F600}\" class=\"Emoji\"> everyone"), "Good morning \u{1F600} everyone")
    }

    func testSeveralParagraphsAreSeparatedByABlankLine() throws {
        let html = "<blockquote class=\"twitter-tweet\"><p>First part.</p><p>Second<br>part.</p>&mdash; A (@a) <a href=\"https://x.com/a/status/1\">Dec 3</a></blockquote>"
        XCTAssertEqual(OEmbedParser.postText(json: answer(html: html))?.text, "First part.\n\nSecond\npart.")
    }

    func testAQuotedPostInsideTheQuoteIsNotPartOfTheText() {
        let html = "<blockquote class=\"twitter-tweet\"><p>My comment.</p><blockquote><p>The quoted post.</p></blockquote>&mdash; A (@a) <a href=\"https://x.com/a/status/1\">Dec 3</a></blockquote>"
        XCTAssertEqual(OEmbedParser.postText(json: answer(html: html))?.text, "My comment.")
    }

    func testOnlyTheFirstQuoteIsRead() {
        let html = "<blockquote><p>First.</p></blockquote><blockquote><p>Second.</p></blockquote>"
        XCTAssertEqual(OEmbedParser.postText(json: answer(html: html))?.text, "First.")
    }

    func testAFragmentWithoutABlockquoteIsReadWhole() {
        XCTAssertEqual(OEmbedParser.postText(json: answer(html: "<p>Just a paragraph.</p>"))?.text, "Just a paragraph.")
        // But a bare link is not text.
        XCTAssertNil(OEmbedParser.postText(json: answer(html: "<a class=\"twitter-timeline\" href=\"https://x.com/jack\">Posts by jack</a>")))
    }

    func testScriptsStylesAndCommentsAreIgnored() {
        let html = "<script>var a = '<p>no</p>';</script><style>p{}</style><!-- <p>no</p> --><blockquote><p>Yes<!-- hidden --> text.</p></blockquote><script async src=\"w.js\"></script>"
        XCTAssertEqual(OEmbedParser.postText(json: answer(html: html))?.text, "Yes text.")
    }

    func testTheAuthorLineAfterTheParagraphIsNotText() throws {
        let result = try XCTUnwrap(OEmbedParser.postText(json: answer(html: post("Only this."))))
        XCTAssertEqual(result.text, "Only this.")
        XCTAssertFalse(result.text.contains("Alex"))
        XCTAssertFalse(result.text.contains("2026"))
    }

    func testCRLFInsideTheParagraph() {
        XCTAssertEqual(text("one\r\ntwo\r\n\r\nthree"), "one\ntwo\n\nthree")
    }

    func testALongPostIsKeptWhole() throws {
        let sentence = "This is one sentence of a long post. "
        let body = String(repeating: sentence, count: 120).trimmingCharacters(in: .whitespaces)
        let result = try XCTUnwrap(text(body))
        XCTAssertEqual(result, body)
        XCTAssertGreaterThan(result.count, 4000)
    }

    func testAShortPostNeedsNoMinimumLength() {
        XCTAssertEqual(text("Yes."), "Yes.")
        XCTAssertEqual(text("\u{1F44D}"), "\u{1F44D}")
    }

    // MARK: Author

    func testAuthorNameIsTidied() throws {
        let r = try XCTUnwrap(OEmbedParser.postText(json: answer(html: post("Hi."), author: "  Alex \n  Rivera\u{00A0} ")))
        XCTAssertEqual(r.author, "Alex Rivera")
    }

    func testMissingOrUnusableAuthorIsNilButTheTextStays() throws {
        for author: Any? in [nil, "", "   ", 42, ["a": 1], NSNull()] {
            let r = try XCTUnwrap(OEmbedParser.postText(json: answer(html: post("Hi."), author: author)), "\(String(describing: author))")
            XCTAssertNil(r.author, "\(String(describing: author))")
            XCTAssertEqual(r.text, "Hi.")
        }
    }

    func testAuthorWithAccentsAndEmojiIsKeptAsIs() throws {
        let r = try XCTUnwrap(OEmbedParser.postText(json: answer(html: post("Hi."), author: "Jos\u{E9} \u{1F30D} Mu\u{F1}oz")))
        XCTAssertEqual(r.author, "Jos\u{E9} \u{1F30D} Mu\u{F1}oz")
    }

    // MARK: Not usable

    func testNotJSONOrNoHTMLIsNil() {
        let bad: [String] = [
            "", "   ", "not json", "{", "[]", "null", "42", "\"text\"", "{}", #"{"html":null}"#, #"{"html":5}"#, #"{"html":""}"#,
            #"{"html":["<p>x</p>"]}"#, #"{"errors":[{"code":34,"message":"Sorry, that page does not exist"}]}"#,
            #"{"author_name":"A"}"#, "<html><body>404</body></html>",
        ]
        for s in bad {
            XCTAssertNil(OEmbedParser.postText(json: Data(s.utf8)), s)
        }
        XCTAssertNil(OEmbedParser.postText(json: Data()))
        XCTAssertNil(OEmbedParser.postText(json: Data([0xFF, 0xFE, 0x00, 0x7B])))
    }

    func testAWrongTypedAuthorDoesNotLoseTheText() throws {
        let data = Data(#"{"author_name":{"x":1},"html":"<blockquote><p>Still here.</p></blockquote>"}"#.utf8)
        let r = try XCTUnwrap(OEmbedParser.postText(json: data))
        XCTAssertNil(r.author)
        XCTAssertEqual(r.text, "Still here.")
    }

    func testTheRealNotFoundPageIsNil() {
        // The endpoint answers an unknown address with an HTML page, not JSON.
        let page = "<!DOCTYPE html>\n<html lang=\"en\" class=\"dog\">\n<head><meta http-equiv=\"Content-Type\" content=\"text/html; charset=utf-8\"><title>Page not found</title></head><body><p>Sorry, that page does not exist.</p></body></html>"
        XCTAssertNil(OEmbedParser.postText(json: Data(page.utf8)))
    }

    func testSizeCap() throws {
        func padded(_ count: Int) -> Data {
            Data(("{\"html\":\"<blockquote><p>x</p></blockquote>\",\"pad\":\"" + String(repeating: "a", count: count) + "\"}").utf8)
        }
        XCTAssertEqual(OEmbedParser.postText(json: padded(1_000_000))?.text, "x")
        XCTAssertNil(OEmbedParser.postText(json: padded(OEmbedParser.maxJSONBytes)))
    }

    func testMalformedHTMLInsideTheAnswerDoesNotCrash() {
        let samples = [
            "<blockquote><p>unclosed", "<blockquote><p>a<a href=\"https://t.co/x>b</p>", "<<<>>><p>x</p>", "<blockquote><p>a</blockquote>tail",
            "</p></blockquote><p>stray</p>", "<p><p><p>nested", "<blockquote></blockquote>", "<blockquote><p>\u{0}\u{1}\u{2}ctrl</p></blockquote>",
            "<a", "<", "&", "&#", "<!--", "<!DOCTYPE", "<script>", "<p>&#99999999999999;</p>",
        ]
        for html in samples {
            _ = OEmbedParser.postText(json: answer(html: html))
        }
        XCTAssertEqual(OEmbedParser.postText(json: answer(html: "<blockquote><p>unclosed"))?.text, "unclosed")
        XCTAssertEqual(OEmbedParser.postText(json: answer(html: "<blockquote><p>a</blockquote>tail"))?.text, "a")
    }
}
