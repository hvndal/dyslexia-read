import Foundation

/// Realistic page fixtures for `ArticleExtractor`. All of them are written for these tests (no real site's text).
/// Raw string literals, so quotes and backslashes in the HTML and in its scripts stay as written.
enum ArticleFixtures {
    // MARK: A news article with navigation, a cookie banner, sharing, ads, comments and related links

    static let news = #"""
    <!DOCTYPE html>
    <html lang="en">
    <head>
    <meta charset="utf-8">
    <title>City council approves new bike lanes after two-year debate | The Harbor Courier</title>
    <meta property="og:title" content="City council approves new bike lanes after two-year debate">
    <meta property="og:site_name" content="The Harbor Courier">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <link rel="stylesheet" href="/static/site.css">
    <style>.cookie-banner { position: fixed; bottom: 0 } a > b { color: red } /* <p>not text</p> */</style>
    <script>
      window.dataLayer = window.dataLayer || [];
      function gtag(){ if (a<b && c>d) { dataLayer.push(arguments); } }
      var markup = "</div><p>not content</p><!-- ";
    </script>
    <script type="application/ld+json">{"@context":"https://schema.org","@type":"NewsArticle","headline":"JSON-LD headline must not appear"}</script>
    </head>
    <body class="article-page has-sidebar">
    <a class="skip-link" href="#main">Skip to main content</a>
    <div id="cookie-banner" class="cookie-banner" role="dialog" aria-label="Cookie consent">
      <p>We use cookies to improve your experience. By continuing to browse you agree to our use of cookies and our <a href="/privacy">privacy policy</a>.</p>
      <button>Accept all cookies</button> <button>Manage preferences</button>
    </div>
    <header class="site-header">
      <a class="logo" href="/"><img src="/logo.svg" alt="The Harbor Courier"></a>
      <nav class="main-nav" aria-label="Main">
        <ul><li><a href="/news">News</a></li><li><a href="/sport">Sport</a></li><li><a href="/culture">Culture</a></li><li><a href="/opinion">Opinion</a></li><li><a href="/weather">Weather</a></li></ul>
      </nav>
      <form class="search" action="/search"><input type="search" name="q" placeholder="Search"><button>Go</button></form>
    </header>
    <div class="breadcrumbs"><a href="/">Home</a> &raquo; <a href="/news">News</a> &raquo; <a href="/news/local">Local</a></div>
    <main id="main">
    <article class="story">
      <header class="story-header">
        <p class="kicker"><a href="/news/local">Local government</a></p>
        <h1>City council approves new bike lanes after two-year debate</h1>
        <p class="byline">By <a href="/staff/mira-okafor">Mira Okafor</a> &middot; <time datetime="2026-12-02">December 2, 2026</time></p>
        <ul class="share-buttons"><li><a href="https://facebook.com/share">Share on Facebook</a></li><li><a href="https://x.com/share">Share on X</a></li><li><a href="mailto:?subject=x">Email</a></li></ul>
      </header>
      <figure><img src="/img/lanes.jpg" alt="A cyclist rides along a painted lane"><figcaption>A cyclist on Harbor Street. Photograph: J. Alvarez/Courier</figcaption></figure>
      <p>The city council voted 7&ndash;2 on Tuesday night to approve a network of protected bike lanes across the downtown core, ending a debate that began in the autumn of 2024 and drew hundreds of residents to public hearings.</p>
      <p>Supporters said the plan would make streets safer for everyone. &ldquo;We have lost too many neighbors on these roads,&rdquo; said councilmember Priya Raman, who sponsored the measure. &ldquo;This is not about cars versus bikes. It is about whether a ten-year-old can ride to school without a parent&rsquo;s heart in their throat.&rdquo;</p>
      <h2>What the plan includes</h2>
      <p>The first phase covers eleven miles of lanes along Harbor Street, Mill Road and the waterfront trail. Planters and concrete curbs will separate cyclists from traffic, and signals at six intersections will be retimed to give riders a head start.</p>
      <ul><li>Eleven miles of protected lanes in the first phase</li><li>Six retimed signals along Harbor Street and Mill Road</li><li>New bike parking at the ferry terminal and library</li></ul>
      <aside class="pullquote"><p>Pull quote: this sentence should never show up in the text of the story.</p></aside>
      <p>Opponents, including several business owners on Mill Road, argued that removing parking would hurt sales. The council added a loading-zone study to the plan and promised to review results after one year.</p>
      <div class="ad-slot" id="ad-3"><span>Advertisement</span><div class="adsbygoogle"></div></div>
      <h2>What happens next</h2>
      <p>Construction is expected to begin in March and finish by late summer. The public works department said it would publish a map of detours and hold two open houses before work starts. Residents can sign up for weekly construction updates on the city website.</p>
      <p>The next council meeting is scheduled for December 16.</p>
      <div class="newsletter-signup"><h3>Get the Courier in your inbox</h3><p>Subscribe to our free morning newsletter.</p><form><input type="email" placeholder="Email"><button>Sign up</button></form></div>
      <footer class="story-footer"><p>Tags: <a href="/t/biking">biking</a>, <a href="/t/council">council</a></p></footer>
    </article>
    <section id="comments" class="comments-area">
      <h2>12 comments</h2>
      <ol class="comment-list"><li class="comment"><p>Finally! Now fix the potholes on Mill Road too, they are worse than any missing bike lane could ever be.</p></li><li class="comment"><p>I will believe it when I see paint on the ground. Every year the same promises and then nothing happens at all.</p></li></ol>
    </section>
    <aside class="related"><h2>Related articles</h2><ul><li><a href="/a/1">Parking study delayed again</a></li><li><a href="/a/2">Ferry terminal reopens</a></li></ul></aside>
    </main>
    <footer class="site-footer"><nav><a href="/about">About</a> <a href="/contact">Contact</a> <a href="/privacy">Privacy</a></nav><p>&copy; 2026 The Harbor Courier. All rights reserved.</p></footer>
    <script src="/static/app.js"></script>
    </body>
    </html>
    """#

    static let newsTitle = "City council approves new bike lanes after two-year debate"

    // MARK: A blog built from divs, with a long comment thread and a sidebar (no article or main element)

    static let blog = #"""
    <html>
    <head>
    <title>How I learned to stop worrying and love the sourdough starter - Flour and Time</title>
    <meta name="description" content="A baking diary.">
    </head>
    <body>
    <div id="page">
      <div id="header">
        <h1 class="site-title"><a href="/">Flour and Time</a></h1>
        <div class="tagline">A baking diary</div>
        <ul id="menu"><li><a href="/">Home</a></li><li><a href="/about">About</a></li><li><a href="/archive">Archive</a></li></ul>
      </div>
      <div id="content" class="narrowcolumn">
        <div class="post" id="post-412">
          <h2 class="entry-title">How I learned to stop worrying and love the sourdough starter</h2>
          <div class="postmeta">Posted on March 3 by <a href="/author/dana">Dana</a> in <a href="/c/bread">Bread</a></div>
          <div class="entry-content">
            <p>For the first six months, my starter and I did not get along. It smelled like nail polish remover one week and like nothing at all the next, and every guide I read contradicted the last one.</p>
            <p>What finally helped was a small notebook. Every morning I wrote down the temperature of the kitchen, how much I fed it, and how high it rose by evening. After three weeks a pattern appeared that no guide had mentioned: my starter loved the shelf above the fridge.</p>
            <p>Here is the routine I settled on, in case it helps you.</p>
            <ol><li>Feed at the same time every day, with equal weights of flour and water.</li><li>Keep it somewhere warm, around 24 degrees, and out of drafts.</li><li>Discard most of it before feeding, so the jar never overflows.</li></ol>
            <p>None of this is complicated, but it took me a while to believe that. If your starter smells strange, give it another week before you give up on it.</p>
            <div class="sharedaddy"><h3>Share this:</h3><ul><li><a href="#">Twitter</a></li><li><a href="#">Facebook</a></li></ul></div>
          </div>
        </div>
        <div id="comments">
          <h3 id="comments-title">8 Responses to &ldquo;How I learned to stop worrying&rdquo;</h3>
          <ol class="commentlist">
            <li class="comment" id="comment-1"><div class="comment-author"><cite>Priya</cite> says:</div><div class="comment-body"><p>This is exactly what happened to me! I almost threw mine away in the second month, and I am so glad that I kept going, because now it is the best thing in my kitchen by far, and the bread is wonderful.</p></div></li>
            <li class="comment" id="comment-2"><div class="comment-author"><cite>Tomas</cite> says:</div><div class="comment-body"><p>A notebook, of course. I kept a spreadsheet for a month and my partner thought I had lost my mind, but the data told me that my kitchen was far too cold in the mornings for a good rise.</p></div></li>
            <li class="comment" id="comment-3"><div class="comment-author"><cite>Lee</cite> says:</div><div class="comment-body"><p>Great post. Do you ever use whole wheat flour for feeding, or do you stay with white? I have heard that rye makes a starter much more active, but I am not sure whether it changes the flavor of the loaf.</p></div></li>
            <li class="comment" id="comment-4"><div class="comment-author"><cite>Dana</cite> says:</div><div class="comment-body"><p>Thanks everyone. Lee, I use a spoonful of rye every few feedings and I do think it makes the crumb a little more open, and the flavor slightly deeper, though it is subtle and most guests never notice.</p></div></li>
          </ol>
          <div id="respond"><h3>Leave a Reply</h3><form action="/wp-comments-post.php" method="post"><textarea name="comment"></textarea><input type="submit" value="Post Comment"></form></div>
        </div>
      </div>
      <div id="sidebar">
        <div class="widget"><h3>Categories</h3><ul><li><a href="/c/bread">Bread</a></li><li><a href="/c/cakes">Cakes</a></li></ul></div>
        <div class="widget"><h3>About me</h3><p>Hi, I am Dana. I bake bread on weekends and write about it here, usually with flour on my keyboard and a cat asleep on my lap, which is why the typos.</p></div>
      </div>
      <div id="footer"><p>Powered by Blogware. &copy; 2026 Flour and Time</p></div>
    </div>
    </body>
    </html>
    """#

    // MARK: A recipe page

    static let recipe = #"""
    <html lang="en">
    <head>
    <title>Easy Lemon Olive Oil Cake Recipe - Kitchen Notes</title>
    <meta property="og:title" content="Easy Lemon Olive Oil Cake">
    <script type="application/ld+json">{"@type":"Recipe","name":"Easy Lemon Olive Oil Cake","recipeIngredient":["2 cups schema flour"],"recipeInstructions":[{"@type":"HowToStep","text":"Schema step must not appear."}]}</script>
    </head>
    <body>
    <div class="top-bar"><a href="#recipe">Jump to Recipe</a> <a href="#print">Print Recipe</a></div>
    <article class="recipe">
      <h1 class="entry-title">Easy Lemon Olive Oil Cake</h1>
      <p class="meta">Prep: 15 min | Cook: 40 min | Serves: 8</p>
      <p>This is the cake I make when friends turn up without warning. It uses one bowl, no mixer, and ingredients that most kitchens already have. The olive oil keeps the crumb tender for days, and the lemon makes it taste like spring even in the middle of winter.</p>
      <h2>Ingredients</h2>
      <ul class="ingredients"><li>1 1/2 cups (190 g) all-purpose flour</li><li>3/4 cup (150 g) sugar</li><li>1 1/2 tsp baking powder</li><li>1/2 tsp salt</li><li>3 large eggs</li><li>1/2 cup (120 ml) olive oil</li><li>Zest and juice of 2 lemons</li></ul>
      <h2>Instructions</h2>
      <ol><li>Heat the oven to 350 F (175 C) and grease a 9-inch round pan.</li><li>Whisk the flour, sugar, baking powder and salt in a large bowl.</li><li>In a second bowl, beat the eggs with the olive oil, lemon zest and juice, then fold the wet mixture into the dry until just combined.</li><li>Pour into the pan and bake for 35 to 40 minutes, until a toothpick comes out clean.</li><li>Cool for ten minutes before turning out. Dust with powdered sugar if you like.</li></ol>
      <h2>Notes</h2>
      <p>The cake keeps for four days at room temperature, wrapped well. It also freezes nicely, so you can bake it ahead of a busy week.</p>
      <table class="nutrition"><tr><th>Calories</th><td>280</td></tr><tr><th>Fat</th><td>14 g</td></tr></table>
      <div class="rating"><span>4.8 from 213 votes</span> <button>Rate this recipe</button></div>
    </article>
    <div class="comments" id="comments"><h3>Reviews</h3><p>I made this twice already and my whole family loved it. Will definitely make again for the holidays, thank you for sharing!</p></div>
    <div class="newsletter"><p>Never miss a recipe! Subscribe to our newsletter.</p></div>
    </body>
    </html>
    """#

    // MARK: A page that is mostly links

    static func linkFarm(intro: String = "Welcome to our directory of useful pages.") -> String {
        var items = ""
        for n in 0..<150 {
            items += "<li><a href=\"/pages/\(n)\">Article number \(n) about something quite interesting and worth a look</a></li>\n"
        }
        return """
        <html><head><title>Directory</title></head><body>
        <header><nav><a href="/">Home</a> <a href="/a">A</a> <a href="/b">B</a></nav></header>
        <div id="main"><p>\(intro)</p>
        <ul>
        \(items)</ul>
        <p><a href="/x">First link</a>, <a href="/y">second link</a>, <a href="/z">third link</a>, <a href="/w">fourth link</a>, <a href="/v">fifth link</a>, <a href="/u">sixth link in a long run of links inside one paragraph</a>.</p>
        </div>
        <footer><p>Contact us</p></footer>
        </body></html>
        """
    }

    // MARK: Tiny pages

    static let tiny = "<html><head><title>Hello</title></head><body><h1>Hello</h1><p>Hello world, this is a tiny page.</p></body></html>"

    /// Exactly `words` plain words in one paragraph of an article.
    static func article(words: Int) -> String {
        let text = (0..<words).map { "word\($0 % 9)" }.joined(separator: " ")
        return "<html><head><title>Count</title></head><body><article><p>\(text)</p></article></body></html>"
    }

    // MARK: Malformed HTML

    static let malformed = #"""
    <HTML><BODY BGCOLOR=white>
    <P>First paragraph without a closing tag, mixing <B>bold and <I>italic</B> markup</I> in the wrong order. It has enough words to count as real text for the reader.
    <P>Second paragraph, also unclosed. Here is a less-than sign in text: 3 < 5 and a stray ampersand & more words. Odd tags like <div<p>broken</p> must not swallow the rest of the page.
    <DIV>An unclosed div with <a href=unquoted.html>an unquoted link</a> and <font size=2 color="red">some font markup</font> continuing on for a little while longer.
    <UL><LI>Item one<LI>Item two<LI>Item three without any closing tags</UL>
    <TABLE><TR><TD>cell number one is long enough to count as text<TD>cell number two is also long enough to count</TABLE>
    <!-- an ordinary comment --> text after the comment in the same paragraph.
    <p>Final paragraph with an entity &amp; a numeric reference &#169; and <br><br>a double break for a paragraph split. Done.
    </div></div></span>   stray end tags and trailing words that still belong to the page.
    <script>var x = "<p>script text must not appear</p>"; if (1<2) { document.write("</body>"); }
    """#

    // MARK: Entities

    static let entities = #"""
    <html><head>
    <title>Tom &amp; Jerry&#39;s &quot;Greatest&quot; Hits &ndash; Cartoon Club</title>
    <meta property="og:title" content="Tom &amp; Jerry&#39;s &quot;Greatest&quot; Hits">
    </head><body><article>
    <h1>Fish &amp; chips &mdash; a love story</h1>
    <p>Named: &amp; &lt;tag&gt; &quot;quoted&quot; &apos;single&apos; caf&eacute; na&iuml;ve &Uuml;ber stra&szlig;e &copy; 2026 &euro;5 &pound;3 &hellip; &laquo;bonjour&raquo; &lsquo;a&rsquo; &ldquo;b&rdquo; 5&nbsp;km 3 &times; 4 &frac12; &hearts; &rarr; &alpha;&beta;.</p>
    <p>Numeric: &#65;&#x42;&#X43; &#8217;s &#x2019; &#128512; &#x1F680; and without semicolons: it&#8217s &#039t.</p>
    <p>Windows-1252 style: &#150; and &#146; and &#147;quoted&#148; and &#128;10.</p>
    <p>Not references: AT&T, a&amp;b, R&D, Q&A, fish & chips, &notanentity; &amp, 5 &lt 6, and &#; and &#x; and &;. Double encoded: &amp;amp; &amp;lt; stays as written once decoded.</p>
    <p>Invalid numbers: &#0; &#xD800; &#1114112; &#99999999999; vanish into the replacement character, and a control &#1; disappears. Enough words here to make a real paragraph for the test.</p>
    </article></body></html>
    """#

    // MARK: Latin and CJK text

    static let french = """
    <html lang="fr"><head><title>Une journ\u{E9}e \u{E0} la campagne</title></head><body><article>
    <h1>Une journ\u{E9}e \u{E0} la campagne</h1>
    <p>Bonjour&nbsp;! Comment allez-vous&nbsp;? C\u{2019}est une belle journ\u{E9}e, n\u{2019}est-ce pas&nbsp;: le soleil brille, les oiseaux chantent, et l\u{2019}\u{E9}cole est ferm\u{E9}e jusqu\u{2019}\u{E0} lundi prochain.</p>
    <p>Il a dit &laquo;&nbsp;tr\u{E8}s bien&nbsp;&raquo; puis il est parti&#8239;! Les prix sont de 1&#8239;234&nbsp;\u{20AC} pour la semaine, soit environ 5&nbsp;km de marche chaque jour, avec un pique-nique \u{E0} midi.</p>
    <p>Aujourd\u{2019}hui, qu\u{2019}il pleuve ou non, nous irons au march\u{E9} acheter du pain, du fromage, des fruits de saison et quelques fleurs pour la table du dimanche.</p>
    </article></body></html>
    """

    static let europeanLanguages = """
    <html><head><title>Sprachen</title></head><body><main>
    <p>Gro\u{DF}e \u{C4}nderungen: Die Stra\u{DF}e wurde \u{FC}ber Nacht gesperrt, weil der \u{DC}bergang zu gef\u{E4}hrlich war. M\u{E4}dchen und J\u{FC}ngen gingen zu Fu\u{DF} nach Hause, und niemand beschwerte sich \u{FC}ber die Gr\u{F6}\u{DF}e des Umwegs.</p>
    <p>\u{BF}Qu\u{E9} tal? \u{A1}Muy bien, gracias! El ni\u{F1}o comi\u{F3} pi\u{F1}a, el ping\u{FC}ino dorm\u{ED}a y la se\u{F1}ora le\u{ED}a un libro sobre la historia de Espa\u{F1}a en el jard\u{ED}n de su casa.</p>
    <p>Za\u{17C}\u{F3}\u{142}\u{107} g\u{119}\u{15B}l\u{105} ja\u{17A}\u{144} to znane zdanie, kt\u{F3}re zawiera wszystkie polskie litery z ogonkami i kreskami, a tak\u{17C}e kilka s\u{142}\u{F3}w wi\u{119}cej, by akapit by\u{142} wystarczaj\u{105}co d\u{142}ugi.</p>
    <p>\u{130}stanbul\u{2019}da \u{131}\u{15F}\u{131}k, \u{E7}\u{F6}\u{11F}\u{FC}\u{15F} ve \u{131}smarlama: \u{15E}ehirde ya\u{11F}mur ba\u{15F}lad\u{131}\u{11F}\u{131}nda herkes kafeye ko\u{15F}ar, \u{E7}ay i\u{E7}er ve g\u{FC}n\u{FC}n haberlerini okurdu.</p>
    <p>Ti\u{1EBF}ng Vi\u{1EC7}t: Ph\u{1EDF} b\u{F2} r\u{1EA5}t ngon, v\u{E0} c\u{1EA3} gia \u{111}\u{EC}nh \u{111}\u{1EC1}u th\u{1EDB}ch \u{103}n s\u{E1}ng \u{1EDF} qu\u{E1}n g\u{1EA7}n nh\u{E0}, n\u{1ED9}i \u{111}\u{1ED9}c \u{111}\u{E1}o.</p>
    <p>Emoji and flags stay whole: \u{1F600} \u{1F1E8}\u{1F1E6} \u{1F44D}\u{1F3FD} \u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467} \u{2764}\u{FE0F} together with ordinary words to fill the line out.</p>
    </main></body></html>
    """

    /// Japanese, Chinese and Korean paragraphs: no spaces between words in the first two.
    static let cjk = """
    <html lang="ja"><head><meta charset="utf-8"><title>\u{591A}\u{8A00}\u{8A9E}\u{306E}\u{30C6}\u{30B9}\u{30C8}</title></head><body><article>
    <h1>\u{591A}\u{8A00}\u{8A9E}\u{306E}\u{30C6}\u{30B9}\u{30C8}</h1>
    <p>\u{65E5}\u{672C}\u{8A9E}\u{306E}\u{6587}\u{7AE0}\u{3067}\u{3059}\u{3002}\u{4ECA}\u{65E5}\u{306F}\u{5929}\u{6C17}\u{304C}\u{3088}\u{304F}\u{3001}\u{5BB6}\u{65CF}\u{3068}\u{4E00}\u{7DD2}\u{306B}\u{516C}\u{5712}\u{3078}\u{884C}\u{304D}\u{307E}\u{3057}\u{305F}\u{3002}\u{5B50}\u{4F9B}\u{305F}\u{3061}\u{306F}\u{7802}\u{5834}\u{3067}\u{904A}\u{3073}\u{3001}\u{79C1}\u{305F}\u{3061}\u{306F}\u{30D9}\u{30F3}\u{30C1}\u{3067}\u{304A}\u{8336}\u{3092}\u{98F2}\u{307F}\u{307E}\u{3057}\u{305F}\u{3002}</p>
    <p>\u{8FD9}\u{662F}\u{4E00}\u{4E2A}\u{5173}\u{4E8E}\u{57CE}\u{5E02}\u{81EA}\u{884C}\u{8F66}\u{9053}\u{7684}\u{6D4B}\u{8BD5}\u{6BB5}\u{843D}\u{3002}\u{5E02}\u{8BAE}\u{4F1A}\u{5728}\u{661F}\u{671F}\u{4E8C}\u{665A}\u{4E0A}\u{6295}\u{7968}\u{901A}\u{8FC7}\u{4E86}\u{65B0}\u{7684}\u{81EA}\u{884C}\u{8F66}\u{9053}\u{8BA1}\u{5212}\u{FF0C}\u{8FD9}\u{9879}\u{8BA1}\u{5212}\u{5C06}\u{8986}\u{76D6}\u{5E02}\u{4E2D}\u{5FC3}\u{7684}\u{4E3B}\u{8981}\u{8857}\u{9053}\u{3002}</p>
    <p>\u{D55C}\u{AD6D}\u{C5B4} \u{BB38}\u{C7A5}\u{C785}\u{B2C8}\u{B2E4}. \u{C624}\u{B298}\u{C740} \u{B0A0}\u{C528}\u{AC00} \u{C88B}\u{C544}\u{C11C} \u{AC00}\u{C871}\u{ACFC} \u{D568}\u{AC8C} \u{ACF5}\u{C6D0}\u{C5D0} \u{AC14}\u{C2B5}\u{B2C8}\u{B2E4}. \u{C544}\u{C774}\u{B4E4}\u{C740} \u{BAA8}\u{B798}\u{C0AC}\u{C7A5}\u{C5D0}\u{C11C} \u{B180}\u{C558}\u{C2B5}\u{B2C8}\u{B2E4}.</p>
    <p>\u{1F600} \u{1F1EF}\u{1F1F5} \u{65E5}\u{672C}</p>
    </article></body></html>
    """

    /// Three CJK characters per "word" would make this long page; this one is far too short.
    static let cjkShort = "<html><body><article><p>\u{4ECA}\u{65E5}\u{306F}\u{5929}\u{6C17}\u{304C}\u{3088}\u{3044}\u{3067}\u{3059}\u{3002}</p></article></body></html>"

    // MARK: Wikipedia-like markup

    static let wiki = #"""
    <html lang="en"><head><title>Lagom - Wikipedia</title></head><body>
    <div id="mw-page-base"></div>
    <div id="content" class="mw-body"><a id="top"></a>
    <h1 id="firstHeading" class="firstHeading">Lagom</h1>
    <div id="bodyContent">
    <div id="siteSub">From Wikipedia, the free encyclopedia</div>
    <div id="mw-content-text" class="mw-body-content">
      <div class="hatnote">For other uses, see Lagom (disambiguation).</div>
      <table class="infobox"><tr><th colspan="2">Lagom</th></tr><tr><td>Language</td><td>Swedish</td></tr></table>
      <p><b>Lagom</b> is a Swedish word meaning "just the right amount".<sup id="cite_ref-1" class="reference"><a href="#cite_note-1">[1]</a></sup> It is often described as a cultural idea of balance, neither too much nor too little, and it is used when speaking about food, work, and the size of things.<sup id="cite_ref-2" class="reference"><a href="#cite_note-2">[2]</a></sup></p>
      <div id="toc" class="toc"><div class="toctitle"><h2>Contents</h2></div><ul><li><a href="#Meaning">1 Meaning</a></li><li><a href="#Use">2 Use</a></li></ul></div>
      <h2><span class="mw-headline" id="Meaning">Meaning</span><span class="mw-editsection"><span class="mw-editsection-bracket">[</span><a href="/w/index.php?title=Lagom&amp;action=edit&amp;section=1">edit</a><span class="mw-editsection-bracket">]</span></span></h2>
      <p>In practice the word describes a feeling of enough. A cup of coffee can be lagom, and so can a day of work, a meeting, or a distance from the next house along the road, which people in the countryside often judge by eye.</p>
      <h2><span class="mw-headline" id="Use">Use</span><span class="mw-editsection"><a href="#">edit</a></span></h2>
      <p>Swedes use the word every day, usually as an answer to a question about amounts. It carries no praise and no blame, which is part of why it translates so poorly into other languages that tend to want a verdict.</p>
      <div class="navbox"><table><tr><td>Swedish culture navigation box with many links</td></tr></table></div>
      <div class="reflist"><ol class="references"><li id="cite_note-1">Reference one with enough words to look like a long citation of a long book.</li></ol></div>
      <div class="catlinks"><a href="/c">Categories</a>: <a href="/c/1">Swedish words</a></div>
    </div></div></div>
    <div id="footer"><p>This page was last edited on 3 December 2026. Text is available under a licence.</p></div>
    </body></html>
    """#

    // MARK: Page-wide form (old ASP.NET style): the strict pass drops it, the relaxed pass reads it

    static let aspNet: String = {
        var paragraphs = ""
        for n in 1...6 {
            paragraphs += "<p>Paragraph \(n) of a long page that an old content system wrapped in one big form element, with plenty of words so that it clearly counts as the body of the page and not as a small box of fields.</p>\n"
        }
        return """
        <html><head><title>Annual report</title></head><body>
        <form method="post" action="./Default.aspx" id="aspnetForm">
        <input type="hidden" name="__VIEWSTATE" value="dDwtMTk2NTAyMzMwNDs7Pm1lcmdl">
        <div class="wrapper"><h1>Annual report</h1>
        \(paragraphs)</div>
        </form></body></html>
        """
    }()

    // MARK: Hidden content, breaks, preformatted text, captions

    static let structure = #"""
    <html><head><title>Structure</title></head><body><article>
    <h1>Structure test</h1>
    <p hidden>Hidden attribute text must not appear.</p>
    <p style="color: red; display: none">Inline display none text must not appear.</p>
    <div style="VISIBILITY : hidden">Visibility hidden text must not appear.</div>
    <span aria-hidden="true">Aria hidden text must not appear.</span>
    <div>First old-style paragraph that is long enough to count as a real unit of text.<br><br>Second old-style paragraph after two breaks, also long enough to count as text for the reader.<br>Same paragraph, new line.</div>
    <pre>poem line one
    poem line two

    poem line four</pre>
    <figure><img src="a.jpg" alt=""><figcaption>Short caption.</figcaption></figure>
    <figure><img src="b.jpg" alt=""><figcaption>This long caption explains in some detail what the picture shows, who took it, and why it matters to the story that is being told here.</figcaption></figure>
    <blockquote><p>A quoted passage that is long enough to be kept as its own paragraph in the output of the reader.</p></blockquote>
    <dl><dt>Term</dt><dd>A definition that has enough words in it to stand on its own as a separate paragraph.</dd></dl>
    <h4>A small heading stays plain text</h4>
    <h2><a href="/linked">A linked heading is kept</a></h2>
    <p>Closing paragraph with <a href="/a">an inline link</a>, some <em>emphasis</em>, <strong>strong text</strong>, <code>code</code>, and H<sub>2</sub>O in it, so that inline markup is flattened.</p>
    </article></body></html>
    """#

    // MARK: Boilerplate lines inside an article

    static let boilerplate = #"""
    <html><head><title>Boilerplate</title></head><body><article>
    <h1>Boilerplate lines</h1>
    <p>Advertisement</p>
    <p>The real first paragraph is long enough to be real prose and says nothing about any of the page furniture around it, which is the point of this test.</p>
    <p>Share this</p>
    <p>Read more</p>
    <p>Subscribe to our newsletter</p>
    <p>ADVERTISEMENT</p>
    <p>Sign up for our free weekly newsletter and never miss another story from the team here.</p>
    <p>A second real paragraph that happens to mention how readers can subscribe if they want to, but only after saying many other things first, so it is prose and must stay in the text.</p>
    <p>Related articles</p>
    <p>Leave a reply</p>
    <p>&copy; 2026 Example Media. All rights reserved.</p>
    <p>This website uses cookies to ensure you get the best experience. Accept all cookies or manage your privacy settings.</p>
    <p>Nous utilisons des cookies pour améliorer votre expérience. Accepter les cookies ou gérer vos préférences.</p>
    <p>Lire aussi</p>
    <p>5 min read</p>
    <p>A third real paragraph about cookies, the baked kind: the best cookies are chewy at the center and crisp at the edge, and this paragraph is about the recipe, not about any banner.</p>
    <h2>Related stories</h2>
    <p>Comments</p>
    </article></body></html>
    """#
}
