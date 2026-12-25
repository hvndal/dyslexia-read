import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Optional fetch from a link (docs/CONTRACT-R3.md section 6). This is the ONLY place in the app that touches
// the network, and only after the user taps "Fetch text (online)" or "Fetch from link (online)".
//
// This file holds everything that does not need the article parsers: which links are allowed, how a link is
// tidied, the capped and cookie-free download, how the bytes are decoded, and the plain messages. Foundation
// only, so it is type-checked and tested on Linux. `LinkFetcher.swift` joins it to DRCore's parsers.
//
// What a fetch does, and does not do:
//  - https only. A pasted http link is upgraded to https. A redirect to anything else is refused.
//  - Ephemeral session: no cookies, no cache, no stored credentials, no background transfer.
//  - 15 seconds in total, at most 5 MB, only pages or text (a video or a file is cancelled early).
//  - One generic browser-style user agent, the same for everyone. No other custom headers.
//  - Never started by the app on its own: no fetch on launch, on appearing, or on returning to the app.

// MARK: - Settings

enum LinkFetchSettings {
    /// Seconds for the whole fetch, connection and download together.
    static let timeout: TimeInterval = 15
    /// Largest download in bytes.
    static let maxBytes = 5 * 1024 * 1024
    /// Redirects followed before giving up.
    static let maxRedirects = 5
    /// A common browser-style string, fixed, so it says nothing about the app, the device or the person.
    static let userAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    /// Longest link accepted.
    static let maxURLLength = 2048
}

// MARK: - Failures

/// Why a fetch did not produce text. `message` is plain, already localised and safe to show inline.
enum LinkFetchFailure: Error, Equatable, Sendable {
    case notALink
    case facebook
    case instagram
    case unsupportedLink
    case offline
    case timedOut
    case unreachable
    case tooLarge
    case insecure
    case blocked
    case notFound
    case notReadable
    case noText
    case failed

    var message: String {
        switch self {
        case .notALink:
            return String(localized: "That does not look like a web link. Paste the whole link, starting with https://.")
        case .facebook:
            return String(localized: "Facebook does not let apps read posts. Copy the text or share a screenshot instead.")
        case .instagram:
            return String(localized: "Instagram does not let apps read posts. Copy the text or share a screenshot instead.")
        case .unsupportedLink:
            return String(localized: "That kind of link cannot be read as text.")
        case .offline:
            return String(localized: "You seem to be offline. Try again when you are connected.")
        case .timedOut:
            return String(localized: "That took too long. Try again in a moment.")
        case .unreachable:
            return String(localized: "Could not reach that site. Check the link and try again.")
        case .tooLarge:
            return String(localized: "That page is too big to fetch.")
        case .insecure:
            return String(localized: "That link leads to a page that is not secure, so it was not opened.")
        case .blocked:
            return String(localized: "That site does not let apps read the page. Copy the text or share a screenshot instead.")
        case .notFound:
            return String(localized: "That page was not found. Check the link.")
        case .notReadable:
            return String(localized: "That link is not a web page with text.")
        case .noText:
            return String(localized: "Could not find readable text on that page. Copy the text instead.")
        case .failed:
            return String(localized: "Could not fetch that link. Try again later.")
        }
    }

    /// True when trying again later cannot help, so the screen can offer to remove the link instead.
    var isPermanent: Bool {
        switch self {
        case .notALink, .facebook, .instagram, .unsupportedLink, .insecure, .blocked, .notFound, .notReadable, .noText:
            return true
        case .offline, .timedOut, .unreachable, .tooLarge, .failed:
            return false
        }
    }

    /// The failure for an HTTP status that is not a success. Nil for 200 to 299.
    static func forStatus(_ status: Int) -> LinkFetchFailure? {
        switch status {
        case 200..<300: return nil
        case 401, 402, 403, 407, 429, 451: return .blocked
        case 404, 410: return .notFound
        case 408, 504: return .timedOut
        default: return .failed
        }
    }
}

// MARK: - Link rules

enum LinkPolicy {
    enum MetaPlatform: Equatable, Sendable { case facebook, instagram }

    // MARK: Which links are allowed

    /// Tidies what the user pasted or shared into one https link, or says why it cannot be used.
    /// Accepts a bare link, a link inside other text ("look at this https://..."), and a link typed without
    /// the scheme ("example.com/article"). Drops tracking parameters and the fragment. http becomes https.
    static func prepare(_ raw: String) -> Result<URL, LinkFetchFailure> {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.notALink) }

        let candidate: String
        if let found = firstURL(in: trimmed) {
            candidate = found
        } else if let bare = schemeLess(trimmed) {
            candidate = "https://" + bare
        } else {
            return .failure(.notALink)
        }
        guard candidate.count <= LinkFetchSettings.maxURLLength, var parts = components(candidate) else {
            return .failure(.notALink)
        }

        switch parts.scheme?.lowercased() {
        case "https", "http": parts.scheme = "https"
        default: return .failure(.notALink)
        }
        if parts.user != nil || parts.password != nil { return .failure(.notALink) }
        if let port = parts.port, port != 443 { return .failure(.notALink) }
        parts.port = nil

        guard var host = parts.host?.lowercased(), !host.isEmpty else { return .failure(.notALink) }
        if host.hasSuffix(".") { host.removeLast() }
        guard isAllowedHost(host) else { return .failure(.notALink) }
        parts.host = host

        parts.fragment = nil
        stripTracking(&parts, host: host)

        guard let url = parts.url, url.absoluteString.count <= LinkFetchSettings.maxURLLength else {
            return .failure(.notALink)
        }
        return .success(url)
    }

    /// A public web host name: has a dot, is not an address, not "localhost" and not a private-network suffix.
    /// Keeps a fetch from ever reaching into the user's own network.
    static func isAllowedHost(_ rawHost: String) -> Bool {
        var host = rawHost.lowercased()
        if host.hasSuffix(".") { host.removeLast() }
        guard !host.isEmpty, host.contains("."), !host.contains(":"), !host.contains("[") else { return false }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty }) else { return false }
        // An address like 192.168.0.1 has an all-digit last label.
        guard let last = labels.last, last.contains(where: { !$0.isNumber }) else { return false }
        let blockedSuffixes = [".local", ".localhost", ".localdomain", ".internal", ".lan", ".home.arpa", ".intranet", ".corp"]
        if blockedSuffixes.contains(where: { host.hasSuffix($0) }) { return false }
        return host != "localhost"
    }

    /// Whether a redirect target is acceptable: https, a public host, no credentials, the normal port.
    /// `strict: false` is for tests against a local server only; the app never passes it.
    static func isAllowedRedirect(_ url: URL, strict: Bool = true) -> Bool {
        guard strict else { return url.scheme == "http" || url.scheme == "https" }
        guard url.scheme?.lowercased() == "https",
              let host = url.host, isAllowedHost(host),
              url.user == nil, url.password == nil else { return false }
        if let port = url.port, port != 443 { return false }
        return true
    }

    // MARK: Facebook and Instagram

    /// These two do not let apps read posts (they ask for a login). We do not try; we say so.
    static func metaPlatform(host rawHost: String) -> MetaPlatform? {
        let host = rawHost.lowercased()
        func isOrUnder(_ base: String) -> Bool { host == base || host.hasSuffix("." + base) }
        if ["instagram.com", "instagr.am"].contains(where: isOrUnder) { return .instagram }
        if ["facebook.com", "fb.com", "fb.me", "fb.watch", "facebook.net"].contains(where: isOrUnder) { return .facebook }
        return nil
    }

    /// The matching failure, or nil when the link is on neither site.
    static func metaFailure(for url: URL) -> LinkFetchFailure? {
        guard let host = url.host else { return nil }
        switch metaPlatform(host: host) {
        case .facebook: return .facebook
        case .instagram: return .instagram
        case nil: return nil
        }
    }

    // MARK: Display and comparison

    /// "www.example.com" shows as "example.com".
    static func displayHost(_ url: URL) -> String {
        var host = (url.host ?? "").lowercased()
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    /// Two links with the same key are the same page for the pending list.
    static func comparisonKey(_ link: String) -> String {
        guard var parts = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return link.lowercased()
        }
        parts.scheme = parts.scheme?.lowercased()
        parts.host = parts.host?.lowercased()
        parts.fragment = nil
        if parts.path.count > 1, parts.path.hasSuffix("/") { parts.path.removeLast() }
        return parts.string ?? link.lowercased()
    }

    // MARK: Pieces

    /// The first http or https link inside some text, without the punctuation that followed it in a sentence.
    ///
    /// This is a plain scan on purpose, not DRCore's `ShareText.firstLink(in:)`. That one checks each candidate with
    /// the strict URL parser, which on Apple systems refuses an address with raw accented letters in it
    /// ("/wiki/Été"), skips it, and so could return a *later* link instead of the first. Here the first
    /// candidate is always returned, and `prepare` then reads it with `components(_:)`, which has the forgiving parser
    /// for those addresses. A test keeps the two finders in step for ordinary addresses.
    static func firstURL(in text: String) -> String? {
        for piece in text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }) {
            var token = String(piece)
            while let first = token.first, "([{<\"'\u{201C}\u{2018}\u{00AB}".contains(first) { token.removeFirst() }
            let lower = token.lowercased()
            guard lower.hasPrefix("https://") || lower.hasPrefix("http://") else { continue }
            token = trimTrailingPunctuation(token)
            if token.count > "https://".count { return token }
        }
        return nil
    }

    /// Drops sentence punctuation after a link. A closing bracket stays when the link opened one
    /// (Wikipedia style: .../Foo_(bar)).
    private static func trimTrailingPunctuation(_ link: String) -> String {
        var s = link
        let junk = Set<Character>([".", ",", ";", ":", "!", "?", "\"", "'", "\u{201D}", "\u{2019}", "\u{2026}", ">", "\u{00BB}"])
        while let last = s.last {
            if junk.contains(last) {
                s.removeLast()
            } else if last == ")" || last == "]" || last == "}" {
                let open: Character = last == ")" ? "(" : (last == "]" ? "[" : "{")
                if s.filter({ $0 == last }).count > s.filter({ $0 == open }).count { s.removeLast() } else { break }
            } else {
                break
            }
        }
        return s
    }

    /// "example.com/page" typed without a scheme. Only a plain host name followed by an optional path counts, so
    /// an email address, a "javascript:" string or a sentence is never turned into a link.
    private static func schemeLess(_ text: String) -> String? {
        guard text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil, !text.contains("@"), !text.contains("://") else {
            return nil
        }
        let hostEnd = text.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) ?? text.endIndex
        let host = text[..<hostEnd]
        guard host.contains("."),
              host.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "." }) else { return nil }
        return text
    }

    private static func components(_ string: String) -> URLComponents? {
        if let strict = URLComponents(string: string) { return strict }
        #if canImport(Darwin)
        // Addresses with accents or other non-ASCII letters in the path ("/wiki/Été").
        if #available(iOS 17.0, macOS 14.0, *) {
            return URLComponents(string: string, encodingInvalidCharacters: true)
        }
        #endif
        return nil
    }

    /// Parameters that only identify who shared a link or where from. Removed before anything is sent.
    private static let trackingNames: Set<String> = [
        "fbclid", "gclid", "dclid", "msclkid", "twclid", "igshid", "igsh", "mc_cid", "mc_eid",
        "ref_src", "ref_url", "_hsenc", "_hsmi", "yclid", "wbraid", "gbraid", "spm",
    ]
    private static let xHosts: Set<String> = ["x.com", "twitter.com", "mobile.twitter.com", "mobile.x.com", "www.x.com", "www.twitter.com"]

    static func stripTracking(_ parts: inout URLComponents, host: String) {
        guard let items = parts.queryItems else { return }
        let onX = xHosts.contains(host)
        let kept = items.filter { item in
            let name = item.name.lowercased()
            if name.hasPrefix("utm_") || trackingNames.contains(name) { return false }
            // X adds "s=20" and "t=..." to shared post links.
            if onX && (name == "s" || name == "t") { return false }
            return true
        }
        parts.queryItems = kept.isEmpty ? nil : kept
    }
}

// MARK: - What may be downloaded and how it is read

enum LinkContent {
    enum Expected: Sendable { case page, json }

    /// True for a web page or text (or JSON when `expected` is `.json`). A missing type is allowed: the server
    /// did not say, and the parser will find out. Pictures, video, PDF and downloads are refused.
    static func isAcceptable(contentType: String?, expected: Expected) -> Bool {
        guard let raw = contentType?.lowercased() else { return true }
        let media = raw.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        if media.isEmpty { return true }
        switch expected {
        case .page: return ["text/html", "application/xhtml+xml", "text/plain"].contains(media)
        case .json: return ["application/json", "text/json", "text/javascript", "application/javascript"].contains(media)
        }
    }

    /// The `charset=` value of a Content-Type header.
    static func charset(from contentType: String?) -> String? {
        guard let raw = contentType else { return nil }
        for piece in raw.split(separator: ";").dropFirst() {
            let item = piece.trimmingCharacters(in: .whitespaces)
            if item.lowercased().hasPrefix("charset=") {
                let value = item.dropFirst("charset=".count).trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
                return value.isEmpty ? nil : value.lowercased()
            }
        }
        return nil
    }

    /// A charset named in the first 2 KB of a page (`<meta charset=...>` or the older http-equiv form).
    static func sniffMetaCharset(_ data: Data) -> String? {
        let head = String(decoding: data.prefix(2048), as: UTF8.self)
        guard let regex = try? NSRegularExpression(pattern: "charset\\s*=\\s*[\"']?([A-Za-z0-9_:.\\-]+)", options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(head.startIndex..., in: head)
        guard let match = regex.firstMatch(in: head, options: [], range: range),
              let r = Range(match.range(at: 1), in: head) else { return nil }
        return head[r].lowercased()
    }

    static func encoding(forCharset name: String) -> String.Encoding? {
        switch name.lowercased() {
        case "utf-8", "utf8", "unicode-1-1-utf-8": return .utf8
        case "utf-16", "utf-16le", "utf-16be": return .utf16
        // Browsers read "iso-8859-1" and "ascii" as Windows-1252, and so do we.
        case "iso-8859-1", "latin1", "l1", "us-ascii", "ascii", "windows-1252", "cp1252", "x-cp1252": return .windowsCP1252
        // Latin-9 differs from Windows-1252 in a few symbols only. Close enough for reading.
        case "iso-8859-15", "latin9", "l9": return .windowsCP1252
        case "iso-8859-2", "latin2", "l2": return .isoLatin2
        case "windows-1250", "cp1250": return .windowsCP1250
        case "windows-1251", "cp1251": return .windowsCP1251
        case "shift_jis", "shift-jis", "sjis", "x-sjis", "windows-31j": return .shiftJIS
        case "euc-jp", "x-euc-jp": return .japaneseEUC
        case "iso-2022-jp": return .iso2022JP
        case "koi8-r": return String.Encoding(rawValue: 0x8000_0A02)
        case "windows-1254", "cp1254", "iso-8859-9", "latin5": return .windowsCP1254
        default: return nil
        }
    }

    /// Bytes to text. A byte order mark wins, then the declared charset (header, then meta tag), then UTF-8,
    /// then Windows-1252, which accepts nearly any byte. Nil for no bytes.
    static func decode(_ data: Data, contentType: String?) -> String? {
        if data.isEmpty { return nil }
        let bytes = [UInt8](data.prefix(3))
        if bytes == [0xEF, 0xBB, 0xBF], let s = String(data: data.dropFirst(3), encoding: .utf8) { return s }
        if bytes.count >= 2, (bytes[0] == 0xFF && bytes[1] == 0xFE) || (bytes[0] == 0xFE && bytes[1] == 0xFF),
           let s = String(data: data, encoding: .utf16) { return s }

        let declared = charset(from: contentType) ?? sniffMetaCharset(data)
        if let declared, let encoding = encoding(forCharset: declared), let s = String(data: data, encoding: encoding) {
            return s
        }
        if let s = String(data: data, encoding: .utf8) { return s }
        return String(data: data, encoding: .windowsCP1252) ?? String(data: data, encoding: .isoLatin1)
    }
}

// MARK: - Transport

struct LinkResponse: Sendable, Equatable {
    /// The address the bytes came from, after redirects.
    let finalURL: URL
    let status: Int
    let contentType: String?
    let data: Data
}

/// Why the download itself failed (before any HTTP status is looked at).
enum LinkTransportError: Error, Equatable, Sendable {
    case offline, timedOut, unreachable, tooLarge, insecureRedirect, notReadable, facebook, instagram, failed

    var failure: LinkFetchFailure {
        switch self {
        case .offline: return .offline
        case .timedOut: return .timedOut
        case .unreachable: return .unreachable
        case .tooLarge: return .tooLarge
        case .insecureRedirect: return .insecure
        case .notReadable: return .notReadable
        case .facebook: return .facebook
        case .instagram: return .instagram
        case .failed: return .failed
        }
    }

    /// Set when `url` is on Facebook or Instagram. The transport refuses to connect to them, whether the address
    /// was typed or a short link led there, so those sites never receive a request from the app.
    static func forMeta(_ url: URL) -> LinkTransportError? {
        switch LinkPolicy.metaFailure(for: url) {
        case .facebook: return .facebook
        case .instagram: return .instagram
        default: return nil
        }
    }
}

/// One GET request. The real one is `URLSessionLinkTransport`; tests use a fake.
protocol LinkTransport: Sendable {
    func get(_ url: URL, expecting: LinkContent.Expected) async throws -> LinkResponse
}

/// The real download: an ephemeral URLSession for one request, no cookies, no cache, no stored credentials,
/// 15 s overall, 5 MB cap, https-only redirects, content type checked before the body is read.
struct URLSessionLinkTransport: LinkTransport {
    var timeout: TimeInterval = LinkFetchSettings.timeout
    var maxBytes: Int = LinkFetchSettings.maxBytes
    /// `false` only in tests that talk to a local server. The app always uses `true`.
    var strict = true

    init(timeout: TimeInterval = LinkFetchSettings.timeout, maxBytes: Int = LinkFetchSettings.maxBytes, strict: Bool = true) {
        self.timeout = timeout
        self.maxBytes = maxBytes
        self.strict = strict
    }

    func get(_ url: URL, expecting: LinkContent.Expected) async throws -> LinkResponse {
        if let meta = LinkTransportError.forMeta(url) { throw meta }
        guard LinkPolicy.isAllowedRedirect(url, strict: strict) else { throw LinkTransportError.insecureRedirect }

        let download = LinkDownload(maxBytes: maxBytes, expecting: expecting, strict: strict, startURL: url)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        // `waitsForConnectivity` stays at its default (false): an offline fetch fails at once with a clear message.
        config.httpAdditionalHeaders = ["User-Agent": LinkFetchSettings.userAgent]
        let session = URLSession(configuration: config, delegate: download, delegateQueue: nil)

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: timeout)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<LinkResponse, Error>) in
                download.start(continuation, session: session, request: request)
            }
        } onCancel: {
            download.cancel()
        }
    }
}

/// Collects one response. Callbacks arrive on the session's own serial queue; the lock also covers `cancel()`.
final class LinkDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let maxBytes: Int
    private let expecting: LinkContent.Expected
    private let strict: Bool
    private let startURL: URL

    private var continuation: CheckedContinuation<LinkResponse, Error>?
    private var task: URLSessionDataTask?
    private var buffer = Data()
    private var response: HTTPURLResponse?
    private var failure: LinkTransportError?
    private var stoppedOnStatus = false
    private var cancelled = false
    private var redirects = 0

    init(maxBytes: Int, expecting: LinkContent.Expected, strict: Bool, startURL: URL) {
        self.maxBytes = maxBytes
        self.expecting = expecting
        self.strict = strict
        self.startURL = startURL
    }

    func start(_ continuation: CheckedContinuation<LinkResponse, Error>, session: URLSession, request: URLRequest) {
        lock.lock()
        if cancelled {
            lock.unlock()
            session.invalidateAndCancel()
            continuation.resume(throwing: CancellationError())
            return
        }
        self.continuation = continuation
        let created = session.dataTask(with: request)
        task = created
        lock.unlock()
        created.resume()
        // Lets the session (and this delegate) go once the task has finished.
        session.finishTasksAndInvalidate()
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let current = task
        lock.unlock()
        current?.cancel()
    }

    private func fail(_ error: LinkTransportError) {
        lock.lock()
        if failure == nil { failure = error }
        lock.unlock()
    }

    // MARK: Redirects

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        lock.lock()
        redirects += 1
        let tooMany = redirects > LinkFetchSettings.maxRedirects
        lock.unlock()
        // A short link that leads to Facebook or Instagram stops here, before anything is sent to them.
        if let next = request.url, let meta = LinkTransportError.forMeta(next) {
            fail(meta)
            completionHandler(nil)
            return
        }
        guard !tooMany, let next = request.url, LinkPolicy.isAllowedRedirect(next, strict: strict) else {
            fail(.insecureRedirect)
            completionHandler(nil)
            return
        }
        var followed = request
        followed.httpShouldHandleCookies = false
        completionHandler(followed)
    }

    // MARK: Response and body

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        lock.lock()
        let alreadyFailed = failure != nil
        lock.unlock()
        guard !alreadyFailed, let http = response as? HTTPURLResponse else {
            fail(.failed)
            completionHandler(.cancel)
            return
        }
        lock.lock()
        self.response = http
        lock.unlock()

        if !(200..<300).contains(http.statusCode) {
            // The status alone says what went wrong, so the body is not needed.
            lock.lock(); stoppedOnStatus = true; lock.unlock()
            completionHandler(.cancel)
            return
        }
        if http.expectedContentLength > Int64(maxBytes) {
            fail(.tooLarge)
            completionHandler(.cancel)
            return
        }
        if !LinkContent.isAcceptable(contentType: http.value(forHTTPHeaderField: "Content-Type"), expected: expecting) {
            fail(.notReadable)
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        buffer.append(data)
        let over = buffer.count > maxBytes
        if over, failure == nil { failure = .tooLarge }
        lock.unlock()
        if over { dataTask.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let cont = continuation
        continuation = nil
        let recorded = failure
        let http = response
        let data = buffer
        let byStatus = stoppedOnStatus
        let wasCancelled = cancelled
        lock.unlock()
        guard let cont else { return }

        if wasCancelled { cont.resume(throwing: CancellationError()); return }
        if let recorded { cont.resume(throwing: recorded); return }
        if byStatus, let http {
            cont.resume(returning: LinkResponse(
                finalURL: http.url ?? startURL, status: http.statusCode,
                contentType: http.value(forHTTPHeaderField: "Content-Type"), data: Data()))
            return
        }
        if let error {
            cont.resume(throwing: Self.map(error))
            return
        }
        guard let http else { cont.resume(throwing: LinkTransportError.failed); return }
        cont.resume(returning: LinkResponse(
            finalURL: http.url ?? startURL, status: http.statusCode,
            contentType: http.value(forHTTPHeaderField: "Content-Type"), data: data))
    }

    static func map(_ error: Error) -> LinkTransportError {
        guard let urlError = error as? URLError else { return .failed }
        switch urlError.code {
        case .timedOut:
            return .timedOut
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            return .offline
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .secureConnectionFailed,
             .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
             .serverCertificateNotYetValid, .clientCertificateRejected, .appTransportSecurityRequiresSecureConnection:
            return .unreachable
        case .httpTooManyRedirects, .redirectToNonExistentLocation:
            return .insecureRedirect
        default:
            return .failed
        }
    }
}
