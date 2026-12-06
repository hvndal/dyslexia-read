import Foundation

/// What a shared web link points to, and so how the app may read it (docs/CONTRACT-R3.md section 6).
/// Pure: it looks at the link only and never touches the network. Foundation only.
public enum LinkKind: String, Codable, CaseIterable, Sendable {
    /// One post on X (formerly Twitter). Its text can be read through X's public embed service (oEmbed).
    case xPost
    /// Facebook, including its short-link hosts. Facebook does not let apps read posts, so the app says so.
    case facebook
    /// Any other public https page. Read as an article.
    case article
    /// Cannot be read as text: not https, not a public web address, a page on X that is not one post (a profile,
    /// a search), Instagram, or a third-party mirror of X posts (fxtwitter and the like).
    case unsupported

    // MARK: Classify

    /// The kind of a link.
    ///
    /// - Not https: `unsupported`. So are links with a user name or password, a port other than 443, and
    ///   addresses that are not public web hosts (an IP address, "localhost", a name with no dot, `.local`).
    /// - `x.com`, `twitter.com` and their `www.`, `mobile.` and `m.` forms: `xPost` for a status link
    ///   (`/<user>/status/<id>`, `/i/status/<id>`, `/i/web/status/<id>`, and the old `#!/<user>/status/<id>`),
    ///   `unsupported` for anything else on those hosts. Other subdomains (`help.x.com`) are ordinary pages.
    /// - Mirrors that re-serve X posts (`fxtwitter.com`, `vxtwitter.com`, `fixupx.com`, `nitter.*` and so on):
    ///   `unsupported`.
    /// - `facebook.com`, `fb.com`, `fb.me`, `fb.watch` and any subdomain (`m.facebook.com`): `facebook`.
    /// - `instagram.com`, `instagr.am` and subdomains: `unsupported`.
    /// - Every other https link: `article`.
    public static func classify(_ url: URL) -> LinkKind {
        guard url.scheme?.lowercased() == "https" else { return .unsupported }
        guard url.user == nil, url.password == nil else { return .unsupported }
        if let port = url.port, port != 443 { return .unsupported }
        guard let host = hostName(of: url), isPublicHostName(host) else { return .unsupported }

        if isXHost(host) { return xStatus(in: url) != nil ? .xPost : .unsupported }
        if isXMirror(host) { return .unsupported }
        if isOrUnder(host, ["facebook.com", "fb.com", "fb.me", "fb.watch"]) { return .facebook }
        if isOrUnder(host, ["instagram.com", "instagr.am"]) { return .unsupported }
        return .article
    }

    // MARK: X posts

    /// The numeric id of the post, for a link `classify` calls `xPost`. Nil for any other link.
    public static func xStatusID(of url: URL) -> String? {
        guard classify(url) == .xPost else { return nil }
        return xStatus(in: url)?.id
    }

    /// X's public embed endpoint for one post: `https://publish.twitter.com/oembed?omit_script=1&url=<link>`, the
    /// link percent-encoded. Nil unless `classify` says `xPost`.
    ///
    /// The embedded link is the post's own address with everything the endpoint does not want removed. The query
    /// (`?s=20&t=...`), the fragment and anything after the id (`/photo/1`) are dropped, because the endpoint answers
    /// "not found" to links that carry them. `/i/web/status/<id>` becomes `/i/status/<id>`, and `www.`, `mobile.` and
    /// `m.` hosts become plain `x.com` or `twitter.com`, whichever the link used. The endpoint itself may answer with a
    /// redirect to `publish.x.com`; a client has to follow it.
    public static func oEmbedURL(for url: URL) -> URL? {
        guard classify(url) == .xPost, let status = xStatus(in: url), let host = hostName(of: url) else { return nil }
        let base = host.hasSuffix("twitter.com") ? "twitter.com" : "x.com"
        let post = "https://\(base)/\(status.user)/status/\(status.id)"
        return URL(string: "https://publish.twitter.com/oembed?omit_script=1&url=" + percentEncoded(post))
    }

    // MARK: Parsing

    private static let xBaseHosts = ["x.com", "twitter.com"]
    private static let xHostPrefixes = ["www.", "mobile.", "m."]

    private static func isXHost(_ host: String) -> Bool {
        for base in xBaseHosts {
            if host == base { return true }
            for prefix in xHostPrefixes where host == prefix + base { return true }
        }
        return false
    }

    /// Third-party sites that copy X posts under another name ("fxtwitter style"). Not read.
    private static let mirrorNames: Set<String> = [
        "fxtwitter", "vxtwitter", "fixupx", "fixvx", "twittpl", "xcancel", "nitter", "fxtwi", "twxtter",
    ]

    private static func isXMirror(_ host: String) -> Bool {
        let labels = host.split(separator: ".").map(String.init)
        guard labels.count >= 2 else { return false }
        if labels.contains(where: { $0.hasPrefix("nitter") }) { return true }
        let name = labels[labels.count - 2]
        if mirrorNames.contains(name) { return true }
        return name.hasSuffix("twitter") && name != "twitter"
    }

    private static func isOrUnder(_ host: String, _ bases: [String]) -> Bool {
        bases.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// The host in lower case without a trailing dot.
    private static func hostName(of url: URL) -> String? {
        guard var host = url.host?.lowercased(), !host.isEmpty else { return nil }
        if host.hasSuffix(".") { host.removeLast() }
        return host.isEmpty ? nil : host
    }

    /// A public web host name: has a dot, is not an address, not "localhost" and not a private-network suffix.
    private static func isPublicHostName(_ host: String) -> Bool {
        guard host.contains("."), !host.contains(":"), !host.contains("[") else { return false }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty }) else { return false }
        // An address like 192.168.0.1 has an all-digit last label.
        guard let last = labels.last, last.contains(where: { !$0.isNumber }) else { return false }
        let privateSuffixes = [".local", ".localhost", ".localdomain", ".internal", ".lan", ".home.arpa", ".intranet", ".corp"]
        if privateSuffixes.contains(where: { host.hasSuffix($0) }) { return false }
        return host != "localhost"
    }

    /// The account part and the post id of an X status link, in any of its forms.
    private static func xStatus(in url: URL) -> (user: String, id: String)? {
        if let found = statusParts(of: url.path) { return found }
        // Old links keep the path in the fragment: https://twitter.com/#!/user/status/123
        if let fragment = url.fragment, fragment.hasPrefix("!/") { return statusParts(of: String(fragment.dropFirst(1))) }
        return nil
    }

    /// `/<user>/status/<id>[/...]`, `/<user>/statuses/<id>`, `/i/status/<id>`, `/<user>/web/status/<id>`.
    private static func statusParts(of path: String) -> (user: String, id: String)? {
        var parts = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard parts.count >= 3 else { return nil }
        let user = parts[0]
        guard !user.isEmpty, user.count <= 50, user.unicodeScalars.allSatisfy({ isUserCharacter($0) }) else { return nil }
        if parts[1] == "web" { parts.remove(at: 1) }
        guard parts.count >= 3, parts[1] == "status" || parts[1] == "statuses" else { return nil }
        let id = parts[2]
        guard (1...20).contains(id.count), id.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else { return nil }
        return (user, id)
    }

    private static func isUserCharacter(_ u: Unicode.Scalar) -> Bool {
        (u.value >= 0x30 && u.value <= 0x39) || (u.value >= 0x41 && u.value <= 0x5A) || (u.value >= 0x61 && u.value <= 0x7A) || u == "_"
    }

    /// Percent-encodes everything except the unreserved characters (letters, digits, `-` `.` `_` `~`).
    private static func percentEncoded(_ s: String) -> String {
        let hex = Array("0123456789ABCDEF")
        var out = ""
        for byte in s.utf8 {
            let unreserved = (byte >= 0x30 && byte <= 0x39) || (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A)
                || byte == 0x2D || byte == 0x2E || byte == 0x5F || byte == 0x7E
            if unreserved {
                out.unicodeScalars.append(Unicode.Scalar(byte))
            } else {
                out.append("%")
                out.append(hex[Int(byte >> 4)])
                out.append(hex[Int(byte & 0x0F)])
            }
        }
        return out
    }
}
