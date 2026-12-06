import Foundation

/// Character references (`&amp;`, `&#8217;`, `&#x2014;`) in HTML text. Internal to DRCore: `ArticleExtractor` and
/// `OEmbedParser` share it. Foundation only, no regular expressions, so Linux and Apple platforms behave the same.
///
/// Rules (the same as a browser's, for the cases that matter when reading):
/// - Named references need their closing `;` and are case sensitive. The HTML 4 set is known (Latin-1, symbols,
///   Greek, the typographic marks), plus a few common HTML 5 names. An unknown name is left as written.
/// - Numeric references decode even without the closing `;` (`&#8217` is common in old pages).
/// - Numeric references 128 to 159 mean Windows-1252 characters (`&#150;` is an en dash), as in every browser.
/// - Zero, surrogates and values past U+10FFFF become U+FFFD. Other control characters are dropped.
/// - Only one level is decoded: `&amp;amp;` becomes `&amp;`.
enum HTMLEntities {
    /// Decodes the references in `s`. Text with no `&` is returned as it is.
    static func decode(_ s: String) -> String {
        guard s.utf8.contains(0x26) else { return s }
        var out: [UInt8] = []
        out.reserveCapacity(s.utf8.count)
        decode(Array(s.utf8)[...], into: &out)
        return String(decoding: out, as: UTF8.self)
    }

    /// Decodes the references in UTF-8 `bytes` and appends the result (UTF-8) to `out`.
    static func decode(_ bytes: ArraySlice<UInt8>, into out: inout [UInt8]) {
        var i = bytes.startIndex
        let end = bytes.endIndex
        while i < end {
            guard let amp = bytes[i..<end].firstIndex(of: 0x26) else {
                out.append(contentsOf: bytes[i..<end])
                return
            }
            if amp > i { out.append(contentsOf: bytes[i..<amp]) }
            if let (scalar, next) = reference(at: amp, in: bytes) {
                if let scalar { appendUTF8(scalar, to: &out) }
                i = next
            } else {
                out.append(0x26)
                i = amp + 1
            }
        }
    }

    // MARK: One reference

    /// The reference that starts at `start` (a `&`). Returns its code point (nil means "drop it") and the index after
    /// it, or nil when this `&` does not start a reference.
    private static func reference(at start: Int, in bytes: ArraySlice<UInt8>) -> (UInt32?, Int)? {
        let end = bytes.endIndex
        var j = start + 1
        guard j < end else { return nil }

        if bytes[j] == 0x23 { // "#"
            j += 1
            var hex = false
            if j < end, bytes[j] == 0x78 || bytes[j] == 0x58 { hex = true; j += 1 }
            var value: UInt64 = 0
            var digits = 0
            while j < end, let d = digit(bytes[j], hex: hex) {
                if digits < 10 { value = value &* (hex ? 16 : 10) &+ UInt64(d) }
                digits += 1
                j += 1
            }
            guard digits > 0 else { return nil }
            if j < end, bytes[j] == 0x3B { j += 1 }
            return (numeric(value, tooLong: digits > 10), j)
        }

        var k = j
        while k < end, k - j < 32, isAlphanumeric(bytes[k]) { k += 1 }
        guard k > j, k < end, bytes[k] == 0x3B else { return nil }
        let name = String(decoding: bytes[j..<k], as: UTF8.self)
        guard let code = named[name] else { return nil }
        return (code, k + 1)
    }

    private static func digit(_ b: UInt8, hex: Bool) -> Int? {
        switch b {
        case 0x30...0x39: return Int(b - 0x30)
        case 0x41...0x46 where hex: return Int(b - 0x41) + 10
        case 0x61...0x66 where hex: return Int(b - 0x61) + 10
        default: return nil
        }
    }

    private static func isAlphanumeric(_ b: UInt8) -> Bool {
        (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A)
    }

    /// A numeric reference's value as a code point. Nil means the reference is dropped.
    private static func numeric(_ value: UInt64, tooLong: Bool) -> UInt32? {
        if tooLong || value == 0 || value > 0x10FFFF || (value >= 0xD800 && value <= 0xDFFF) { return 0xFFFD }
        let v = UInt32(value)
        if v >= 0x80 && v <= 0x9F { return windows1252[Int(v - 0x80)] }   // nil: no such character, dropped
        switch v {
        case 0x09, 0x0A, 0x0C, 0x0D: return 0x20
        case 0x01...0x08, 0x0B, 0x0E...0x1F, 0x7F: return nil
        case 0xFDD0...0xFDEF: return nil
        default: break
        }
        if v & 0xFFFE == 0xFFFE { return nil } // noncharacters U+xFFFE and U+xFFFF
        return v
    }

    /// Code points for the numeric references 128 to 159 (Windows-1252). Nil entries have no character.
    private static let windows1252: [UInt32?] = [
        0x20AC, nil, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, nil, 0x017D, nil,
        nil, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, nil, 0x017E, 0x0178,
    ]

    static func appendUTF8(_ cp: UInt32, to out: inout [UInt8]) {
        switch cp {
        case 0..<0x80:
            out.append(UInt8(cp))
        case 0x80..<0x800:
            out.append(UInt8(0xC0 | (cp >> 6)))
            out.append(UInt8(0x80 | (cp & 0x3F)))
        case 0x800..<0x10000:
            out.append(UInt8(0xE0 | (cp >> 12)))
            out.append(UInt8(0x80 | ((cp >> 6) & 0x3F)))
            out.append(UInt8(0x80 | (cp & 0x3F)))
        default:
            out.append(UInt8(0xF0 | (cp >> 18)))
            out.append(UInt8(0x80 | ((cp >> 12) & 0x3F)))
            out.append(UInt8(0x80 | ((cp >> 6) & 0x3F)))
            out.append(UInt8(0x80 | (cp & 0x3F)))
        }
    }

    // MARK: Names

    /// Latin-1 names in code point order, 160 (no-break space) to 255 (y with diaeresis).
    private static let latin1Names =
        "nbsp iexcl cent pound curren yen brvbar sect uml copy ordf laquo not shy reg macr deg plusmn sup2 sup3 acute micro " +
        "para middot cedil sup1 ordm raquo frac14 frac12 frac34 iquest Agrave Aacute Acirc Atilde Auml Aring AElig Ccedil " +
        "Egrave Eacute Ecirc Euml Igrave Iacute Icirc Iuml ETH Ntilde Ograve Oacute Ocirc Otilde Ouml times Oslash Ugrave " +
        "Uacute Ucirc Uuml Yacute THORN szlig agrave aacute acirc atilde auml aring aelig ccedil egrave eacute ecirc euml " +
        "igrave iacute icirc iuml eth ntilde ograve oacute ocirc otilde ouml divide oslash ugrave uacute ucirc uuml yacute " +
        "thorn yuml"

    private static let greekUpperA = "Alpha Beta Gamma Delta Epsilon Zeta Eta Theta Iota Kappa Lambda Mu Nu Xi Omicron Pi Rho"   // 913...929
    private static let greekUpperB = "Sigma Tau Upsilon Phi Chi Psi Omega"                                                         // 931...937
    private static let greekLower =
        "alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigmaf sigma tau upsilon phi chi psi omega"   // 945...969

    private static let specials: [(String, UInt32)] = [
        ("quot", 34), ("amp", 38), ("apos", 39), ("lt", 60), ("gt", 62),
        ("OElig", 338), ("oelig", 339), ("Scaron", 352), ("scaron", 353), ("Yuml", 376), ("fnof", 402),
        ("circ", 710), ("tilde", 732), ("ensp", 8194), ("emsp", 8195), ("thinsp", 8201), ("zwnj", 8204), ("zwj", 8205),
        ("lrm", 8206), ("rlm", 8207), ("ndash", 8211), ("mdash", 8212), ("lsquo", 8216), ("rsquo", 8217), ("sbquo", 8218),
        ("ldquo", 8220), ("rdquo", 8221), ("bdquo", 8222), ("dagger", 8224), ("Dagger", 8225), ("permil", 8240),
        ("lsaquo", 8249), ("rsaquo", 8250), ("euro", 8364),
    ]

    private static let symbols: [(String, UInt32)] = [
        ("thetasym", 977), ("upsih", 978), ("piv", 982), ("bull", 8226), ("hellip", 8230), ("prime", 8242), ("Prime", 8243),
        ("oline", 8254), ("frasl", 8260), ("weierp", 8472), ("image", 8465), ("real", 8476), ("trade", 8482),
        ("alefsym", 8501), ("larr", 8592), ("uarr", 8593), ("rarr", 8594), ("darr", 8595), ("harr", 8596), ("crarr", 8629),
        ("lArr", 8656), ("uArr", 8657), ("rArr", 8658), ("dArr", 8659), ("hArr", 8660), ("forall", 8704), ("part", 8706),
        ("exist", 8707), ("empty", 8709), ("nabla", 8711), ("isin", 8712), ("notin", 8713), ("ni", 8715), ("prod", 8719),
        ("sum", 8721), ("minus", 8722), ("lowast", 8727), ("radic", 8730), ("prop", 8733), ("infin", 8734), ("ang", 8736),
        ("and", 8743), ("or", 8744), ("cap", 8745), ("cup", 8746), ("int", 8747), ("there4", 8756), ("sim", 8764),
        ("cong", 8773), ("asymp", 8776), ("ne", 8800), ("equiv", 8801), ("le", 8804), ("ge", 8805), ("sub", 8834),
        ("sup", 8835), ("nsub", 8836), ("sube", 8838), ("supe", 8839), ("oplus", 8853), ("otimes", 8855), ("perp", 8869),
        ("sdot", 8901), ("lceil", 8968), ("rceil", 8969), ("lfloor", 8970), ("rfloor", 8971), ("lang", 9001),
        ("rang", 9002), ("loz", 9674), ("spades", 9824), ("clubs", 9827), ("hearts", 9829), ("diams", 9830),
    ]

    /// A few HTML 5 names that pages use for typography and punctuation.
    private static let html5: [(String, UInt32)] = [
        ("Tab", 9), ("NewLine", 10), ("excl", 33), ("num", 35), ("dollar", 36), ("percnt", 37), ("lpar", 40), ("rpar", 41),
        ("ast", 42), ("plus", 43), ("comma", 44), ("period", 46), ("sol", 47), ("colon", 58), ("semi", 59), ("equals", 61),
        ("quest", 63), ("commat", 64), ("lsqb", 91), ("lbrack", 91), ("bsol", 92), ("rsqb", 93), ("rbrack", 93),
        ("Hat", 94), ("lowbar", 95), ("grave", 96), ("lcub", 123), ("lbrace", 123), ("verbar", 124), ("vert", 124),
        ("rcub", 125), ("rbrace", 125), ("numsp", 8199), ("puncsp", 8200), ("hairsp", 8202), ("hyphen", 8208),
        ("dash", 8208), ("nldr", 8229), ("mldr", 8230), ("lsquor", 8218), ("rsquor", 8217), ("ldquor", 8222),
        ("rdquor", 8221), ("check", 10003), ("cross", 10007), ("star", 9734), ("starf", 9733), ("phone", 9742),
        ("female", 9792), ("male", 9794),
    ]

    private static let named: [String: UInt32] = {
        var table: [String: UInt32] = [:]
        func add(_ names: String, from first: UInt32) {
            for (k, name) in names.split(separator: " ").enumerated() { table[String(name)] = first + UInt32(k) }
        }
        add(latin1Names, from: 160)
        add(greekUpperA, from: 913)
        add(greekUpperB, from: 931)
        add(greekLower, from: 945)
        for list in [specials, symbols, html5] {
            for (name, code) in list { table[name] = code }
        }
        return table
    }()

    /// For tests: every named reference known.
    static var namedCodePoints: [String: UInt32] { named }
    /// For tests: the number of named references known.
    static var namedCount: Int { named.count }
    /// For tests: the code point of a name.
    static func codePoint(forName name: String) -> UInt32? { named[name] }
}
