import XCTest
@testable import DRCore

/// `ArticleExtractor` on realistic pages (see ArticleFixtures). Every page is written for these tests.
final class ArticleExtractorTests: XCTestCase {
    private func extract(_ html: String, url: String? = nil, file: StaticString = #filePath, line: UInt = #line) -> (title: String, text: String) {
        guard let result = ArticleExtractor.extract(html: html, url: url.flatMap(URL.init(string:))) else {
            XCTFail("expected an article", file: file, line: line)
            return ("", "")
        }
        return result
    }

    private func paragraphs(_ text: String) -> [String] {
        text.components(separatedBy: "\n\n")
    }

    private func assertAbsent(_ text: String, _ needles: [String], file: StaticString = #filePath, line: UInt = #line) {
        for needle in needles {
            XCTAssertFalse(text.contains(needle), "should not contain: \(needle)", file: file, line: line)
        }
    }

    // MARK: News article

    func testNewsKeepsTheStoryAndDropsThePageFurniture() {
        let r = extract(ArticleFixtures.news)
        XCTAssertEqual(r.title, ArticleFixtures.newsTitle)
        XCTAssertTrue(r.text.hasPrefix("## City council approves new bike lanes after two-year debate\n\n"))
        XCTAssertTrue(r.text.contains("The city council voted 7\u{2013}2 on Tuesday night"))
        XCTAssertTrue(r.text.contains("## What the plan includes"))
        XCTAssertTrue(r.text.contains("## What happens next"))
        XCTAssertTrue(r.text.contains("The next council meeting is scheduled for December 16."))
        assertAbsent(r.text, [
            "cookies", "Accept all", "Skip to main content", "Share on", "Advertisement", "Pull quote", "Get the Courier",
            "Subscribe", "Sign up", "Related articles", "Parking study", "Finally!", "Mill Road too", "All rights reserved",
            "dataLayer", "gtag", "JSON-LD", "not content", "not text", "Tags:", "Photograph:", "Local government",
        ])
    }

    func testNewsHasNoMarkupLinksOrUrlsInTheText() {
        let r = extract(ArticleFixtures.news)
        assertAbsent(r.text, ["<", ">", "&amp;", "&ndash;", "http", "href", "]("])
    }

    func testNewsListItemsAreOwnParagraphsWithoutBullets() {
        let r = extract(ArticleFixtures.news)
        let ps = paragraphs(r.text)
        XCTAssertTrue(ps.contains("Eleven miles of protected lanes in the first phase"))
        XCTAssertTrue(ps.contains("Six retimed signals along Harbor Street and Mill Road"))
        XCTAssertFalse(r.text.contains("\u{2022}"))
        XCTAssertFalse(r.text.contains("- Eleven"))
    }

    func testOutputFormatIsStable() {
        for html in [ArticleFixtures.news, ArticleFixtures.blog, ArticleFixtures.recipe, ArticleFixtures.wiki] {
            let r = extract(html)
            XCTAssertFalse(r.text.hasPrefix("\n"))
            XCTAssertFalse(r.text.hasSuffix("\n"))
            XCTAssertFalse(r.text.contains("\n\n\n"), "at most one blank line between paragraphs")
            XCTAssertFalse(r.text.contains("  "), "white space is collapsed")
            XCTAssertFalse(r.text.contains("\t"))
            XCTAssertFalse(r.text.contains("\r"))
            XCTAssertFalse(r.text.contains("\u{00A0}"), "no-break spaces become plain spaces")
            for p in paragraphs(r.text) {
                XCTAssertFalse(p.isEmpty)
                XCTAssertEqual(p, p.trimmingCharacters(in: .whitespacesAndNewlines))
                XCTAssertFalse(p.contains("\n"), "a paragraph is one line")
            }
        }
    }

    func testSameInputGivesSameOutput() {
        let a = ArticleExtractor.extract(html: ArticleFixtures.news)
        let b = ArticleExtractor.extract(html: ArticleFixtures.news)
        XCTAssertEqual(a?.title, b?.title)
        XCTAssertEqual(a?.text, b?.text)
    }

    // MARK: Blog, recipe, wiki

    func testBlogWithoutArticleElementUsesTheDensestBlockAndDropsCommentsAndSidebar() {
        let r = extract(ArticleFixtures.blog)
        XCTAssertTrue(r.text.contains("For the first six months, my starter and I did not get along."))
        XCTAssertTrue(r.text.contains("None of this is complicated"))
        XCTAssertTrue(paragraphs(r.text).contains("Keep it somewhere warm, around 24 degrees, and out of drafts."))
        assertAbsent(r.text, [
            "Priya", "Tomas", "says:", "Leave a Reply", "Post Comment", "Categories", "About me", "Powered by", "Share this",
            "Responses to", "Archive", "Home",
        ])
    }

    func testRecipeKeepsIngredientsAndInstructionsAndDropsSchemaAndPromos() {
        let r = extract(ArticleFixtures.recipe)
        XCTAssertEqual(r.title, "Easy Lemon Olive Oil Cake")
        XCTAssertTrue(r.text.contains("## Ingredients"))
        XCTAssertTrue(r.text.contains("## Instructions"))
        XCTAssertTrue(paragraphs(r.text).contains("3 large eggs"))
        XCTAssertTrue(r.text.contains("Heat the oven to 350 F (175 C)"))
        assertAbsent(r.text, ["schema flour", "Schema step", "Jump to Recipe", "Print Recipe", "Never miss a recipe", "Rate this recipe", "made this twice"])
    }

    func testWikiStyleMarkupDropsEditLinksContentsReferencesAndNavboxes() {
        let r = extract(ArticleFixtures.wiki)
        XCTAssertTrue(r.text.hasPrefix("Lagom is a Swedish word meaning"))
        XCTAssertTrue(r.text.contains("## Meaning"))
        XCTAssertTrue(r.text.contains("## Use"))
        assertAbsent(r.text, ["edit", "Contents", "[1]", "Reference one", "navigation box", "Categories", "last edited", "hatnote", "For other uses", "Language"])
    }

    // MARK: Nothing to read

    func testPageThatIsMostlyLinksReturnsNil() {
        XCTAssertNil(ArticleExtractor.extract(html: ArticleFixtures.linkFarm()))
    }

    func testTinyPageReturnsNil() {
        XCTAssertNil(ArticleExtractor.extract(html: ArticleFixtures.tiny))
    }

    func testEmptyAndBlankInputReturnNil() {
        XCTAssertNil(ArticleExtractor.extract(html: ""))
        XCTAssertNil(ArticleExtractor.extract(html: "   \n\t  "))
        XCTAssertNil(ArticleExtractor.extract(html: "<html><head><title>x</title></head><body></body></html>"))
        XCTAssertNil(ArticleExtractor.extract(html: "plain text with no tags at all"))
    }

    func testPageMadeByScriptsReturnsNil() {
        let html = "<html><head><title>App</title><script>document.write('" + String(repeating: "word ", count: 200) + "')</script></head>"
            + "<body><div id=\"root\"></div><noscript>" + String(repeating: "Please enable JavaScript to view this page. ", count: 20) + "</noscript></body></html>"
        XCTAssertNil(ArticleExtractor.extract(html: html))
    }

    func testMinimumWordCountIsFortyWords() {
        XCTAssertEqual(ArticleExtractor.minimumWords, 40)
        XCTAssertNil(ArticleExtractor.extract(html: ArticleFixtures.article(words: 39)))
        XCTAssertNotNil(ArticleExtractor.extract(html: ArticleFixtures.article(words: 40)))
        XCTAssertNotNil(ArticleExtractor.extract(html: ArticleFixtures.article(words: 41)))
    }

    func testShortCJKPageReturnsNil() {
        XCTAssertNil(ArticleExtractor.extract(html: ArticleFixtures.cjkShort))
    }

    // MARK: Malformed HTML

    func testMalformedHTMLStillGivesTheTextAndNeverTheScript() {
        let r = extract(ArticleFixtures.malformed)
        XCTAssertTrue(r.text.contains("First paragraph without a closing tag, mixing bold and italic markup in the wrong order."))
        XCTAssertTrue(r.text.contains("3 < 5 and a stray ampersand & more words"))
        XCTAssertTrue(r.text.contains("an unquoted link"))
        XCTAssertTrue(r.text.contains("some font markup"))
        XCTAssertTrue(r.text.contains("must not swallow the rest of the page."))
        XCTAssertTrue(r.text.contains("text after the comment in the same paragraph."))
        XCTAssertTrue(r.text.contains("stray end tags and trailing words that still belong to the page."))
        let ps = paragraphs(r.text)
        XCTAssertTrue(ps.contains("Item one"))
        XCTAssertTrue(ps.contains("Item two"))
        XCTAssertTrue(ps.contains("Item three without any closing tags"))
        XCTAssertTrue(ps.contains("cell number one is long enough to count as text"))
        assertAbsent(r.text, ["script text", "document.write", "an ordinary comment", "<", "BGCOLOR"].filter { $0 != "<" })
    }

    func testUnclosedCommentScriptAndTagsDoNotCrash() {
        let filler = "<p>" + String(repeating: "A sentence of ordinary words that makes real text. ", count: 6) + "</p>"
        let samples = [
            filler + "<!-- never closed " + filler,
            filler + "<script>var a = 1; " + filler,
            filler + "<style>p { " + filler,
            filler + "<p class=\"x\" id='y " + filler,
            filler + "<div " + filler,
            filler + "</",
            filler + "<",
            filler + "<!DOCTYPE",
            filler + "<![CDATA[ abc ]]> " + filler,
            filler + "<?xml version=\"1.0\"?>" + filler,
            "<article>" + filler + "</article></article></article></body></html>",
            "<<<>>><<//>>" + filler,
            String(repeating: "<", count: 5000) + filler,
            String(repeating: "&", count: 5000) + filler,
            filler.replacingOccurrences(of: "<p>", with: "<p\u{0}>"),
        ]
        for html in samples {
            let r = ArticleExtractor.extract(html: html)
            if let r { XCTAssertFalse(r.text.isEmpty) }
        }
        // The unclosed comment hides what follows it, as in a browser; the part before it is still read.
        XCTAssertNotNil(ArticleExtractor.extract(html: samples[0]))
    }

    func testDeeplyNestedPageFinishes() {
        let text = String(repeating: "Some honest words inside the very deepest element of the page. ", count: 5)
        let html = "<html><body>" + String(repeating: "<div>", count: 100_000) + "<p>" + text + "</p>" + String(repeating: "</div>", count: 100_000) + "</body></html>"
        let r = ArticleExtractor.extract(html: html)
        XCTAssertNotNil(r)
        XCTAssertTrue(r?.text.contains("deepest element") ?? false)
    }

    func testThousandsOfUnclosedParagraphsFinishQuickly() {
        let html = "<html><body><article>" + (0..<20_000).map { "<p>Unclosed paragraph number \($0) with several words in it for the count. " }.joined() + "</article></body></html>"
        let started = Date()
        let r = ArticleExtractor.extract(html: html)
        XCTAssertNotNil(r)
        XCTAssertTrue(r?.text.contains("Unclosed paragraph number 19999 with") ?? false)
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
    }

    func testBinaryGarbageDoesNotCrash() {
        var scalars = String.UnicodeScalarView()
        var seed: UInt64 = 12345
        for _ in 0..<20_000 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let v = UInt32((seed >> 33) & 0x7F)
            if let s = Unicode.Scalar(v) { scalars.append(s) }
        }
        _ = ArticleExtractor.extract(html: String(scalars))
    }

    // MARK: Entities

    func testEntitiesAreDecoded() {
        let r = extract(ArticleFixtures.entities)
        XCTAssertTrue(r.text.contains("Named: & <tag> \"quoted\" 'single' caf\u{E9} na\u{EF}ve \u{DC}ber stra\u{DF}e \u{A9} 2026 \u{20AC}5 \u{A3}3 \u{2026}"))
        XCTAssertTrue(r.text.contains("\u{AB}bonjour\u{BB}"))
        XCTAssertTrue(r.text.contains("Numeric: ABC \u{2019}s \u{2019} \u{1F600} \u{1F680}"))
        XCTAssertTrue(r.text.contains("it\u{2019}s"))
        XCTAssertTrue(r.text.contains("5 km"), "a no-break space is a plain space")
        XCTAssertTrue(r.text.hasPrefix("## Fish & chips \u{2014} a love story"))
    }

    func testWindows1252NumericReferencesMapToTheirCharacters() {
        let r = extract(ArticleFixtures.entities)
        XCTAssertTrue(r.text.contains("Windows-1252 style: \u{2013} and \u{2019} and \u{201C}quoted\u{201D} and \u{20AC}10."))
    }

    func testTextThatLooksLikeAnEntityButIsNotStaysAsWritten() {
        let r = extract(ArticleFixtures.entities)
        XCTAssertTrue(r.text.contains("AT&T, a&b, R&D, Q&A, fish & chips, &notanentity;"))
        XCTAssertTrue(r.text.contains("and &#; and &#x; and &;"))
    }

    func testEntitiesAreDecodedOnlyOnce() {
        let r = extract(ArticleFixtures.entities)
        XCTAssertTrue(r.text.contains("Double encoded: &amp; &lt; stays as written once decoded."))
    }

    func testInvalidNumericReferencesBecomeTheReplacementCharacterOrVanish() {
        let r = extract(ArticleFixtures.entities)
        XCTAssertTrue(r.text.contains("Invalid numbers: \u{FFFD} \u{FFFD} \u{FFFD} \u{FFFD} vanish"))
        XCTAssertTrue(r.text.contains("and a control disappears."))
    }

    // MARK: Titles

    func testTitleFromOpenGraphThenTitleElementThenFirstHeading() {
        XCTAssertEqual(extract(ArticleFixtures.entities).title, "Tom & Jerry's \"Greatest\" Hits")

        let body = "<article><p>" + String(repeating: "Plenty of words in this paragraph of the story. ", count: 8) + "</p></article>"
        XCTAssertEqual(extract("<html><head><title>The Plain Title</title></head><body><h1>Heading</h1>\(body)</body></html>").title, "The Plain Title")
        XCTAssertEqual(extract("<html><body><h1>Only a Heading</h1>\(body)</body></html>").title, "Only a Heading")
        XCTAssertEqual(extract("<html><head><meta content=\"Reversed Attribute Order\" property=\"og:title\"></head><body>\(body)</body></html>").title, "Reversed Attribute Order")
        XCTAssertEqual(extract("<html><head><meta property='og:title' content='Single Quoted'></head><body>\(body)</body></html>").title, "Single Quoted")
    }

    func testTitleWithoutAnyHeadingFallsBackToTheStartOfTheText() {
        let body = "<article><p>Opening sentence of an untitled page. " + String(repeating: "More words follow in the paragraph. ", count: 8) + "</p></article>"
        let r = extract("<html><body>\(body)</body></html>")
        XCTAssertFalse(r.title.isEmpty)
        XCTAssertTrue(r.title.hasPrefix("Opening sentence of an untitled page."))
    }

    func testSiteNameIsTakenOffTheTitle() {
        let blog = extract(ArticleFixtures.blog, url: "https://www.flourandtime.example/2026/03/sourdough")
        XCTAssertEqual(blog.title, "How I learned to stop worrying and love the sourdough starter")

        let body = "<article><p>" + String(repeating: "Plenty of words in this paragraph of the story. ", count: 8) + "</p></article>"
        let leading = "<html><head><title>The Harbor Courier | Council votes</title><meta property=\"og:site_name\" content=\"The Harbor Courier\"></head><body>\(body)</body></html>"
        XCTAssertEqual(extract(leading).title, "Council votes")
        let host = "<html><head><title>Council votes \u{2013} Example News</title></head><body>\(body)</body></html>"
        XCTAssertEqual(extract(host, url: "https://news.example.com/a").title, "Council votes")
        // No site hint at all: the title is left as it is.
        XCTAssertEqual(extract(host).title, "Council votes \u{2013} Example News")
        // A dash inside a headline that is not a site name stays.
        let dash = "<html><head><title>Cats - the long read</title></head><body>\(body)</body></html>"
        XCTAssertEqual(extract(dash, url: "https://news.example.com/a").title, "Cats - the long read")
    }

    func testLongTitleIsShortenedAtAWord() {
        let long = Array(repeating: "wonderfully", count: 20).joined(separator: " ")
        let body = "<article><p>" + String(repeating: "Plenty of words in this paragraph of the story. ", count: 8) + "</p></article>"
        let r = extract("<html><head><title>\(long)</title></head><body>\(body)</body></html>")
        XCTAssertLessThanOrEqual(r.title.count, ArticleExtractor.maxTitleCharacters)
        XCTAssertTrue(r.title.hasSuffix("\u{2026}"))
        XCTAssertFalse(r.title.contains("wonderful\u{2026}"), "cut at a word, not inside one")
    }

    func testTitleHasNoMarkupOrLineBreaks() {
        let body = "<article><p>" + String(repeating: "Plenty of words in this paragraph of the story. ", count: 8) + "</p></article>"
        let r = extract("<html><head><title>\n  A   spaced\n title \t here  </title></head><body>\(body)</body></html>")
        XCTAssertEqual(r.title, "A spaced title here")
    }

    // MARK: Latin and CJK

    func testFrenchKeepsAccentsAndItsTypographicSpaces() {
        let r = extract(ArticleFixtures.french)
        XCTAssertEqual(r.title, "Une journ\u{E9}e \u{E0} la campagne")
        // A lone no-break space before ? ! : ; and » or after « stays, so the mark never starts a line (TextModel keeps it
        // with its word). A narrow no-break space (U+202F) stays too.
        XCTAssertTrue(r.text.contains("Bonjour\u{A0}! Comment allez-vous\u{A0}? C\u{2019}est une belle journ\u{E9}e"))
        XCTAssertTrue(r.text.contains("pas\u{A0}: le soleil brille"))
        XCTAssertTrue(r.text.contains("\u{AB}\u{A0}tr\u{E8}s bien\u{A0}\u{BB}"))
        XCTAssertTrue(r.text.contains("parti\u{202F}!"))
        XCTAssertTrue(r.text.contains("1\u{202F}234 \u{20AC}"), "a no-break space anywhere else becomes an ordinary space")
        XCTAssertTrue(r.text.contains("5 km de marche"))
    }

    func testEuropeanLanguagesAndEmojiSurviveWhole() {
        let r = extract(ArticleFixtures.europeanLanguages)
        XCTAssertTrue(r.text.contains("Gro\u{DF}e \u{C4}nderungen"))
        XCTAssertTrue(r.text.contains("\u{BF}Qu\u{E9} tal? \u{A1}Muy bien"))
        XCTAssertTrue(r.text.contains("Za\u{17C}\u{F3}\u{142}\u{107} g\u{119}\u{15B}l\u{105} ja\u{17A}\u{144}"))
        XCTAssertTrue(r.text.contains("\u{130}stanbul\u{2019}da \u{131}\u{15F}\u{131}k"))
        XCTAssertTrue(r.text.contains("\u{1F1E8}\u{1F1E6}"), "a flag stays whole")
        XCTAssertTrue(r.text.contains("\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}"), "a ZWJ family stays whole")
        XCTAssertTrue(r.text.contains("\u{1F44D}\u{1F3FD}"), "a skin tone stays whole")
        XCTAssertTrue(r.text.contains("\u{2764}\u{FE0F}"))
    }

    func testJapaneseChineseAndKoreanAreKeptAndCounted() {
        let r = extract(ArticleFixtures.cjk)
        XCTAssertEqual(r.title, "\u{591A}\u{8A00}\u{8A9E}\u{306E}\u{30C6}\u{30B9}\u{30C8}")
        XCTAssertTrue(r.text.contains("\u{65E5}\u{672C}\u{8A9E}\u{306E}\u{6587}\u{7AE0}\u{3067}\u{3059}\u{3002}"))
        XCTAssertTrue(r.text.contains("\u{8FD9}\u{662F}\u{4E00}\u{4E2A}"))
        XCTAssertTrue(r.text.contains("\u{D55C}\u{AD6D}\u{C5B4} \u{BB38}\u{C7A5}\u{C785}\u{B2C8}\u{B2E4}."))
        XCTAssertFalse(r.text.contains(" \u{672C}\u{8A9E}"), "no spaces are added inside CJK text")
    }

    func testLongCJKPageWithNoSpacesIsEnoughText() {
        // 100 characters of Chinese is about 50 words by the counting rule, so it is an article.
        let sentence = "\u{5E02}\u{8BAE}\u{4F1A}\u{5728}\u{661F}\u{671F}\u{4E8C}\u{665A}\u{4E0A}\u{6295}\u{7968}\u{901A}\u{8FC7}\u{4E86}\u{65B0}\u{7684}\u{81EA}\u{884C}\u{8F66}\u{9053}\u{8BA1}\u{5212}\u{3002}"
        let html = "<html><body><article><p>" + String(repeating: sentence, count: 6) + "</p></article></body></html>"
        XCTAssertNotNil(ArticleExtractor.extract(html: html))
    }

    // MARK: Structure

    func testHiddenContentIsDroppedAndBreaksSplitParagraphs() {
        let r = extract(ArticleFixtures.structure)
        assertAbsent(r.text, ["Hidden attribute", "Inline display none", "Visibility hidden", "Aria hidden", "Short caption."])
        let ps = paragraphs(r.text)
        XCTAssertTrue(ps.contains("First old-style paragraph that is long enough to count as a real unit of text."))
        XCTAssertTrue(ps.contains("Second old-style paragraph after two breaks, also long enough to count as text for the reader. Same paragraph, new line."))
    }

    func testPreformattedLinesStaySeparateLines() {
        let r = extract(ArticleFixtures.structure)
        let ps = paragraphs(r.text)
        XCTAssertTrue(ps.contains("poem line one"))
        XCTAssertTrue(ps.contains("poem line two"))
        XCTAssertTrue(ps.contains("poem line four"))
    }

    func testHeadingsOneToThreeGetTheMarkerAndOthersStayPlain() {
        let r = extract(ArticleFixtures.structure)
        let ps = paragraphs(r.text)
        XCTAssertEqual(ps.first, "## Structure test")
        XCTAssertTrue(ps.contains("## A linked heading is kept"))
        XCTAssertTrue(ps.contains("A small heading stays plain text"))
        XCTAssertFalse(r.text.contains("#### "))
        XCTAssertFalse(r.text.contains("### "))
    }

    func testInlineMarkupIsFlattened() {
        let r = extract(ArticleFixtures.structure)
        XCTAssertTrue(r.text.contains("Closing paragraph with an inline link, some emphasis, strong text, code, and H2O in it, so that inline markup is flattened."))
    }

    func testLongCaptionsAndQuotesAndDefinitionsAreKeptShortCaptionsDropped() {
        let r = extract(ArticleFixtures.structure)
        XCTAssertTrue(r.text.contains("This long caption explains in some detail"))
        XCTAssertTrue(r.text.contains("A quoted passage that is long enough"))
        XCTAssertTrue(r.text.contains("A definition that has enough words in it"))
    }

    func testPageWideFormIsReadByTheRelaxedPass() {
        let r = extract(ArticleFixtures.aspNet)
        XCTAssertEqual(r.title, "Annual report")
        XCTAssertTrue(r.text.contains("Paragraph 1 of a long page"))
        XCTAssertTrue(r.text.contains("Paragraph 6 of a long page"))
        assertAbsent(r.text, ["__VIEWSTATE", "dDwt"])
    }

    // MARK: Boilerplate lines

    func testBoilerplateLinesAreDroppedButProseThatMentionsThemStays() {
        let r = extract(ArticleFixtures.boilerplate)
        let ps = paragraphs(r.text)
        XCTAssertEqual(ps.count, 4, "heading and three real paragraphs: \(ps)")
        XCTAssertTrue(r.text.contains("The real first paragraph is long enough"))
        XCTAssertTrue(r.text.contains("how readers can subscribe if they want to"))
        XCTAssertTrue(r.text.contains("the best cookies are chewy"))
        assertAbsent(r.text, [
            "Advertisement", "ADVERTISEMENT", "Share this", "Read more", "Subscribe to our newsletter", "Sign up for", "Related articles",
            "Related stories", "Leave a reply", "All rights reserved", "uses cookies", "Accept all cookies", "Nous utilisons", "Lire aussi", "5 min read",
        ])
        XCTAssertFalse(ps.contains("Comments"))
    }

    func testRepeatedIdenticalParagraphsAreKeptOnce() {
        let para = "<p>" + String(repeating: "Honest words in a paragraph that repeats for a very long time. ", count: 4) + "</p>\n"
        let html = "<html><body><article><h1>Repeats</h1>" + String(repeating: para, count: 50) + "<p>A last, different paragraph closes the page.</p></article></body></html>"
        let r = ArticleExtractor.extract(html: html)
        let ps = r.map { paragraphs($0.text) } ?? []
        XCTAssertEqual(ps.count, 3, "\(ps)")
        XCTAssertEqual(ps.last, "A last, different paragraph closes the page.")
    }

    // MARK: Limits

    func testInputOverFiveMegabytesIsCutAndStillReadsTheStart() {
        XCTAssertEqual(ArticleExtractor.maxInputBytes, 5 * 1024 * 1024)
        var html = "<html><head><title>Huge page</title></head><body><article><h1>Huge page</h1>"
        let target = 6 * 1024 * 1024
        var count = 0
        while html.utf8.count < target {
            html += "<p>Paragraph \(count): " + String(repeating: "Honest words in a paragraph that goes on for a while. ", count: 4) + "</p>\n"
            count += 1
        }
        html += "<p>THE-VERY-END marker after six megabytes.</p></article></body></html>"
        XCTAssertGreaterThan(html.utf8.count, 6 * 1024 * 1024)

        let started = Date()
        let r = extract(html)
        XCTAssertLessThan(Date().timeIntervalSince(started), 30)
        XCTAssertEqual(r.title, "Huge page")
        XCTAssertTrue(r.text.hasPrefix("## Huge page\n\nParagraph 0: Honest words"))
        XCTAssertFalse(r.text.contains("THE-VERY-END"), "text past the cap is ignored")
        XCTAssertLessThanOrEqual(r.text.utf8.count, 5 * 1024 * 1024)
        XCTAssertGreaterThan(r.text.utf8.count, 1_000_000)
    }

    func testArticleBeginningAfterTheCapIsNotFound() {
        let junk = String(repeating: "<div class=\"x\"><span>filler</span></div>\n", count: 140_000)
        XCTAssertGreaterThan(junk.utf8.count, 5 * 1024 * 1024)
        let html = "<html><body>" + junk + "<article><p>" + String(repeating: "Real words that arrive far too late in the file. ", count: 10) + "</p></article></body></html>"
        XCTAssertNil(ArticleExtractor.extract(html: html))
    }

    func testCapNeverSplitsAMultiByteCharacter() {
        // Three-byte characters, and the cap (5 MiB) is 2 mod 3: with these prefixes it lands inside a character.
        let unit = "\u{65E5}\u{672C}\u{8A9E}\u{306E}\u{6587}\u{7AE0}\u{3067}\u{3059}\u{3002}"
        for pad in 0..<2 {
            let head = "<html><body><article><p>" + String(repeating: "a", count: pad)
            let bodyBytes = ArticleExtractor.maxInputBytes + 100
            let count = bodyBytes / unit.utf8.count + 1
            let html = head + String(repeating: unit, count: count) + "</p></article></body></html>"
            let r = ArticleExtractor.extract(html: html)
            XCTAssertNotNil(r)
            XCTAssertFalse(r?.text.contains("\u{FFFD}") ?? true)
        }
    }

    func testMaxTitleCharactersIsEighty() {
        XCTAssertEqual(ArticleExtractor.maxTitleCharacters, 80)
    }
}
