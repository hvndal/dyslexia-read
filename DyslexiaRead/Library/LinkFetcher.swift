import Foundation
import DRCore

// Turns a link into text (docs/CONTRACT-R3.md section 6). This is the ONLY code in the app that starts a
// network request, and it only runs after the user taps "Fetch text (online)" or "Fetch from link (online)".
// Nothing calls it on launch, on appearing, on returning to the app, or in the background.
//
// The pieces:
//  - `LinkFetchCore.swift`  which links are allowed, the capped cookie-free download, decoding, plain messages.
//  - DRCore                 `LinkKind` (what kind of link), `ArticleExtractor` (a web page to text) and
//                           `OEmbedParser` (an X post's embed data to text).
//  - this file              puts them together, and never reaches the network for Facebook or Instagram.
//
// Foundation only, so it is type-checked and tested on Linux with a fake transport.

/// Text taken from a link, ready to become a Document.
struct FetchedText: Equatable, Sendable {
    /// The page title, or "Post by ..." for a post. May be empty: the library then names the text from its first line.
    var title: String
    var text: String
    /// Where the text came from after any redirects.
    var source: URL
}

/// Anything that can turn a link into text. `LinkFetcher` is the real one. Tests pass a fake, and use it to prove
/// that nothing fetches unless the person asked.
protocol LinkFetching: Sendable {
    /// `raw` is what the person pasted or what was shared: a bare link, or a link inside other words.
    func fetch(_ raw: String) async -> Result<FetchedText, LinkFetchFailure>
}

struct LinkFetcher: LinkFetching {
    let transport: any LinkTransport

    init(transport: any LinkTransport = URLSessionLinkTransport()) {
        self.transport = transport
    }

    // MARK: Entry points

    func fetch(_ raw: String) async -> Result<FetchedText, LinkFetchFailure> {
        switch LinkPolicy.prepare(raw) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let url):
            return await fetch(prepared: url)
        }
    }

    /// For a link that has already been through `LinkPolicy.prepare`.
    func fetch(prepared url: URL) async -> Result<FetchedText, LinkFetchFailure> {
        switch Self.route(for: url) {
        case .refuse(let failure): return .failure(failure)
        case .post: return await fetchPost(url)
        case .article: return await fetchArticle(url)
        }
    }

    // MARK: Which way a link is read

    enum Route: Equatable, Sendable {
        /// A public web page: download it and pull the article text out.
        case article
        /// An X post: ask X's public embed address for the post text. The post page itself is never loaded.
        case post
        /// Not read at all, and no request is made.
        case refuse(LinkFetchFailure)
    }

    /// Facebook and Instagram are checked here by name first (`LinkPolicy`), then DRCore's `LinkKind` decides the
    /// rest. The two checks overlap on purpose: whichever knows a site, no request is made to it.
    static func route(for url: URL) -> Route {
        if let meta = LinkPolicy.metaFailure(for: url) { return .refuse(meta) }
        switch LinkKind.classify(url) {
        case .facebook: return .refuse(.facebook)
        case .unsupported: return .refuse(.unsupportedLink)
        case .xPost: return .post
        case .article: return .article
        }
    }

    // MARK: A web page

    private func fetchArticle(_ url: URL) async -> Result<FetchedText, LinkFetchFailure> {
        let response: LinkResponse
        do {
            response = try await transport.get(url, expecting: .page)
        } catch {
            return .failure(Self.failure(from: error))
        }
        if let failure = LinkFetchFailure.forStatus(response.status) { return .failure(failure) }

        // A short link can end up somewhere that is read another way (an X post) or not at all (Facebook).
        // Look again at where it really led.
        if response.finalURL != url {
            switch Self.route(for: response.finalURL) {
            case .refuse(let failure): return .failure(failure)
            case .post: return await fetchPost(response.finalURL)
            case .article: break
            }
        }

        let data = response.data
        let contentType = response.contentType
        let finalURL = response.finalURL
        // Decoding and extracting a large page is real work: keep it off the main thread.
        let article = await Task.detached(priority: .userInitiated) { () -> (title: String, text: String)? in
            guard let html = LinkContent.decode(data, contentType: contentType) else { return nil }
            return ArticleExtractor.extract(html: html, url: finalURL)
        }.value
        guard let article else { return .failure(.noText) }
        return Self.result(title: article.title, text: article.text, source: finalURL)
    }

    // MARK: An X post

    private func fetchPost(_ url: URL) async -> Result<FetchedText, LinkFetchFailure> {
        guard let embed = LinkKind.oEmbedURL(for: url) else { return .failure(.unsupportedLink) }
        let response: LinkResponse
        do {
            response = try await transport.get(embed, expecting: .json)
        } catch {
            return .failure(Self.failure(from: error))
        }
        if let failure = LinkFetchFailure.forStatus(response.status) { return .failure(failure) }
        guard let post = OEmbedParser.postText(json: response.data) else { return .failure(.noText) }

        let author = post.author?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = author.isEmpty ? "" : String(localized: "Post by \(author)")
        return Self.result(title: title, text: post.text, source: url)
    }

    // MARK: Results and errors

    /// Tidies a title and text and checks the text is worth keeping and fits.
    static func result(title: String, text: String, source: URL) -> Result<FetchedText, LinkFetchFailure> {
        let body = LibraryImport.normalize(text)
        guard !body.isEmpty else { return .failure(.noText) }
        guard body.utf8.count <= LibraryImport.maxBytes else { return .failure(.tooLarge) }
        let cleanTitle = String(
            title.split(whereSeparator: { $0.isNewline || $0.isWhitespace }).joined(separator: " ").prefix(80)
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        return .success(FetchedText(title: cleanTitle, text: body, source: source))
    }

    /// A download that threw. Cancelling is not an error to show: the caller checks `Task.isCancelled` first.
    static func failure(from error: Error) -> LinkFetchFailure {
        if let transport = error as? LinkTransportError { return transport.failure }
        if let urlError = error as? URLError { return LinkDownload.map(urlError).failure }
        return .failed
    }
}
