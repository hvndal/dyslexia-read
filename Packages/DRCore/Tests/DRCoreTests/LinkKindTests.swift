import XCTest
@testable import DRCore

final class LinkKindTests: XCTestCase {
    private func kind(_ s: String, file: StaticString = #filePath, line: UInt = #line) -> LinkKind? {
        guard let url = URL(string: s) else { XCTFail("not a URL: \(s)", file: file, line: line); return nil }
        return LinkKind.classify(url)
    }

    private func assertKind(_ expected: LinkKind, _ links: [String], file: StaticString = #filePath, line: UInt = #line) {
        for link in links {
            XCTAssertEqual(kind(link), expected, link, file: file, line: line)
        }
    }

    // MARK: X

    func testXPostLinksInEveryForm() {
        assertKind(.xPost, [
            "https://x.com/jack/status/20",
            "https://twitter.com/jack/status/20",
            "https://mobile.twitter.com/jack/status/20",
            "https://mobile.x.com/jack/status/20",
            "https://www.x.com/jack/status/20",
            "https://www.twitter.com/jack/status/20",
            "https://m.twitter.com/jack/status/20",
            "https://x.com/jack/status/20?s=20&t=abc123",
            "https://x.com/jack/status/20/",
            "https://x.com/jack/status/20/photo/1",
            "https://x.com/jack/status/20/video/1",
            "https://x.com/jack/status/1234567890123456789",
            "https://x.com/i/status/20",
            "https://x.com/i/web/status/20",
            "https://twitter.com/jack/statuses/20",
            "https://twitter.com/jack/web/status/20",
            "https://twitter.com/#!/jack/status/20",
            "HTTPS://X.COM/Jack_99/status/20",
            "https://x.com./jack/status/20",
        ])
    }

    func testOtherPagesOnXAreNotPosts() {
        assertKind(.unsupported, [
            "https://x.com", "https://x.com/", "https://x.com/jack", "https://x.com/home", "https://x.com/explore",
            "https://x.com/search?q=lagom", "https://x.com/hashtag/lagom", "https://x.com/i/lists/123", "https://x.com/i/spaces/1abc",
            "https://x.com/i/article/20", "https://x.com/jack/status/", "https://x.com/jack/status/abc",
            "https://x.com/jack/status/20x", "https://x.com/jack/status", "https://x.com/jack/likes", "https://x.com/jack/with_replies",
            "https://x.com/status/20", "https://x.com/jack/status/123456789012345678901",
            "https://twitter.com/jack", "https://mobile.twitter.com/", "https://twitter.com/#!/jack",
            "https://x.com/ja%20ck/status/20", "https://x.com/jack-1/status/20",
        ])
    }

    func testOtherSubdomainsOfXAreOrdinaryPages() {
        assertKind(.article, [
            "https://help.x.com/en/using-x/post", "https://developer.twitter.com/en/docs", "https://blog.twitter.com/en_us",
            "https://publish.twitter.com/oembed?url=x", "https://t.co/AbC123", "https://about.x.com/en",
        ])
    }

    func testThirdPartyMirrorsOfXPostsAreUnsupported() {
        assertKind(.unsupported, [
            "https://fxtwitter.com/jack/status/20", "https://vxtwitter.com/jack/status/20", "https://fixupx.com/jack/status/20",
            "https://fixvx.com/jack/status/20", "https://twittpl.com/jack/status/20", "https://api.fxtwitter.com/jack/status/20",
            "https://www.vxtwitter.com/jack/status/20", "https://nitter.net/jack/status/20", "https://nitter.privacydev.net/jack/status/20",
            "https://xcancel.com/jack/status/20", "https://fixuptwitter.com/jack/status/20",
        ])
    }

    func testXStatusID() throws {
        XCTAssertEqual(LinkKind.xStatusID(of: try XCTUnwrap(URL(string: "https://x.com/jack/status/20?s=1"))), "20")
        XCTAssertEqual(LinkKind.xStatusID(of: try XCTUnwrap(URL(string: "https://x.com/i/web/status/1234567890123456789/photo/2"))), "1234567890123456789")
        XCTAssertNil(LinkKind.xStatusID(of: try XCTUnwrap(URL(string: "https://x.com/jack"))))
        XCTAssertNil(LinkKind.xStatusID(of: try XCTUnwrap(URL(string: "https://example.com/jack/status/20"))))
        XCTAssertNil(LinkKind.xStatusID(of: try XCTUnwrap(URL(string: "http://x.com/jack/status/20"))))
    }

    // MARK: Facebook, Instagram, articles

    func testFacebookHosts() {
        assertKind(.facebook, [
            "https://facebook.com/jane/posts/123", "https://www.facebook.com/jane/posts/123", "https://m.facebook.com/story.php?story_fbid=1&id=2",
            "https://mobile.facebook.com/jane", "https://web.facebook.com/jane", "https://l.facebook.com/l.php?u=https%3A%2F%2Fexample.com",
            "https://business.facebook.com/x", "https://fb.com/jane", "https://www.fb.com/jane", "https://fb.watch/abc123/",
            "https://fb.me/abc", "https://www.facebook.com/share/p/1AbCdEf/", "https://www.facebook.com/",
        ])
    }

    func testLookalikesAreNotFacebook() {
        assertKind(.article, [
            "https://notfacebook.com/x", "https://facebook.com.example.org/x", "https://myfb.com/x", "https://facebook.example/x",
            "https://fbi.gov/news",
        ])
    }

    func testInstagramIsUnsupported() {
        assertKind(.unsupported, [
            "https://instagram.com/p/abc", "https://www.instagram.com/reel/abc/", "https://instagr.am/p/abc", "https://help.instagram.com/x",
        ])
    }

    func testOrdinaryHttpsPagesAreArticles() {
        assertKind(.article, [
            "https://example.com/post", "https://www.bbc.co.uk/news/world-123", "https://en.wikipedia.org/wiki/Foo_(bar)",
            "https://example.com", "https://example.com/?a=1&b=2#frag", "https://sub.domain.example.org/a/b/c.html",
            "https://example.com:443/x", "https://medium.com/@someone/a-post-1a2b3c", "https://m.example.com/x",
        ])
        // Accents and other letters in an address.
        XCTAssertEqual(URL(string: "https://example.com/wiki/%C3%89t%C3%A9").map(LinkKind.classify), .article)
    }

    // MARK: Not readable at all

    func testOnlyHttpsIsReadable() {
        assertKind(.unsupported, [
            "http://example.com/post", "http://x.com/jack/status/20", "http://www.facebook.com/jane", "ftp://example.com/file",
            "file:///etc/passwd", "mailto:a@example.com", "javascript:alert(1)", "data:text/html,hello", "tel:+15555550100",
            "sms:+15555550100", "x-callback-url://open", "itms-apps://apps.apple.com/app/id1",
        ])
    }

    func testNonPublicHostsAreUnsupported() {
        assertKind(.unsupported, [
            "https://localhost/x", "https://127.0.0.1/x", "https://192.168.0.10/admin", "https://10.0.0.1/", "https://[::1]/x",
            "https://printer.local/status", "https://nas.home.arpa/", "https://intranet/wiki", "https://router.lan/", "https://app.internal/x",
            "https://8.8.8.8/",
        ])
    }

    func testCredentialsAndOddPortsAreUnsupported() {
        assertKind(.unsupported, [
            "https://user:pass@example.com/x", "https://user@example.com/x", "https://example.com:8443/x", "https://example.com:80/x",
        ])
    }

    func testRawValuesAndCases() {
        XCTAssertEqual(Set(LinkKind.allCases), [.xPost, .facebook, .article, .unsupported])
        XCTAssertEqual(LinkKind.xPost.rawValue, "xPost")
        XCTAssertEqual(LinkKind(rawValue: "article"), .article)
    }

    // MARK: oEmbed address

    private func embed(_ s: String) -> String? {
        URL(string: s).flatMap(LinkKind.oEmbedURL(for:))?.absoluteString
    }

    func testOEmbedURLIsPercentEncoded() {
        XCTAssertEqual(
            embed("https://twitter.com/jack/status/20"),
            "https://publish.twitter.com/oembed?omit_script=1&url=https%3A%2F%2Ftwitter.com%2Fjack%2Fstatus%2F20")
        XCTAssertEqual(
            embed("https://x.com/jack/status/20"),
            "https://publish.twitter.com/oembed?omit_script=1&url=https%3A%2F%2Fx.com%2Fjack%2Fstatus%2F20")
    }

    func testOEmbedURLDropsWhatTheEndpointRejects() {
        let plain = "https://publish.twitter.com/oembed?omit_script=1&url=https%3A%2F%2Fx.com%2Fjack%2Fstatus%2F20"
        // Tracking query, fragment and media suffixes (the endpoint answers "not found" to the last).
        XCTAssertEqual(embed("https://x.com/jack/status/20?s=20&t=abc"), plain)
        XCTAssertEqual(embed("https://x.com/jack/status/20#top"), plain)
        XCTAssertEqual(embed("https://x.com/jack/status/20/photo/1"), plain)
        XCTAssertEqual(embed("https://x.com/jack/status/20/"), plain)
        // The host keeps its brand but loses www., mobile. and m.
        XCTAssertEqual(embed("https://mobile.x.com/jack/status/20"), plain)
        XCTAssertEqual(embed("https://www.x.com/jack/status/20"), plain)
        XCTAssertEqual(
            embed("https://mobile.twitter.com/jack/status/20"),
            "https://publish.twitter.com/oembed?omit_script=1&url=https%3A%2F%2Ftwitter.com%2Fjack%2Fstatus%2F20")
        // "statuses", "web" and the old fragment form all become /status/.
        XCTAssertEqual(embed("https://twitter.com/jack/statuses/20"),
                       "https://publish.twitter.com/oembed?omit_script=1&url=https%3A%2F%2Ftwitter.com%2Fjack%2Fstatus%2F20")
        XCTAssertEqual(embed("https://twitter.com/#!/jack/status/20"),
                       "https://publish.twitter.com/oembed?omit_script=1&url=https%3A%2F%2Ftwitter.com%2Fjack%2Fstatus%2F20")
        // i/web/status is not accepted by the endpoint; i/status is.
        XCTAssertEqual(embed("https://x.com/i/web/status/20"),
                       "https://publish.twitter.com/oembed?omit_script=1&url=https%3A%2F%2Fx.com%2Fi%2Fstatus%2F20")
    }

    func testOEmbedURLRoundTripsThroughURLComponents() throws {
        let url = try XCTUnwrap(URL(string: "https://x.com/Some_User1/status/1234567890123456789?s=46"))
        let embedURL = try XCTUnwrap(LinkKind.oEmbedURL(for: url))
        let parts = try XCTUnwrap(URLComponents(url: embedURL, resolvingAgainstBaseURL: false))
        XCTAssertEqual(parts.scheme, "https")
        XCTAssertEqual(parts.host, "publish.twitter.com")
        XCTAssertEqual(parts.path, "/oembed")
        XCTAssertEqual(parts.queryItems?.map(\.name), ["omit_script", "url"])
        XCTAssertEqual(parts.queryItems?.first?.value, "1")
        XCTAssertEqual(parts.queryItems?.last?.value, "https://x.com/Some_User1/status/1234567890123456789")
        // The string carries no raw "/" or ":" after the "=" of url, so nothing can be misread as part of the endpoint.
        let tail = try XCTUnwrap(embedURL.absoluteString.components(separatedBy: "&url=").last)
        XCTAssertFalse(tail.contains("/"))
        XCTAssertFalse(tail.contains(":"))
        XCTAssertFalse(tail.contains("?"))
    }

    func testOEmbedURLIsOnlyForXPosts() {
        for link in [
            "https://x.com/jack", "https://x.com/", "https://example.com/jack/status/20", "https://www.facebook.com/jane/posts/1",
            "https://instagram.com/p/abc", "https://fxtwitter.com/jack/status/20", "http://x.com/jack/status/20",
            "https://example.com/post", "ftp://x.com/jack/status/20",
        ] {
            XCTAssertNil(embed(link), link)
        }
    }
}
