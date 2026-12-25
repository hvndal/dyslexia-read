import Foundation

/// Writing systems the reader treats differently. Stored nowhere: worked out from the text each time it is opened.
public enum Script: String, CaseIterable, Sendable {
    case latin, greek, cyrillic, armenian, georgian
    case hebrew, arabic
    case devanagari, bengali, tamil, otherIndic
    case thai, lao, khmer, myanmar
    case chinese, japanese, korean
    case other
}

/// What one script allows on the page.
public struct ScriptProfile: Equatable, Sendable {
    public let script: Script
    public let isRightToLeft: Bool
    /// Words are not separated by spaces, so new documents need `Segmentation.prepare`.
    public let needsSegmenter: Bool
    /// Letters join, or carry marks that must not be pulled apart: no extra letter spacing.
    public let keepsLettersTogether: Bool
    /// Capital letters exist, so "a sentence starts with a capital" means something.
    public let hasLetterCase: Bool
    /// Two weights inside one word break joined letters and mean nothing in a phrase.
    public var allowsBoldStarts: Bool { !keepsLettersTogether && !needsSegmenter }

    private static let unspaced: Set<Script> = [.chinese, .japanese, .thai, .lao, .khmer, .myanmar]
    private static let together: Set<Script> = [.arabic, .devanagari, .bengali, .tamil, .otherIndic, .khmer, .myanmar, .other]
    private static let cased: Set<Script> = [.latin, .greek, .cyrillic, .armenian]

    public static func of(_ script: Script) -> ScriptProfile {
        ScriptProfile(script: script, isRightToLeft: script == .hebrew || script == .arabic, needsSegmenter: unspaced.contains(script),
                      keepsLettersTogether: together.contains(script), hasLetterCase: cased.contains(script))
    }

    // MARK: Finding the script

    /// Script of one letter; nil for digits, marks, punctuation and spaces.
    public static func script(of u: Unicode.Scalar) -> Script? {
        switch u.value {
        case 0x41...0x5A, 0x61...0x7A, 0xAA, 0xBA, 0xC0...0xD6, 0xD8...0xF6, 0xF8...0x24F, 0x1E00...0x1EFF, 0xFF21...0xFF3A, 0xFF41...0xFF5A: return .latin
        case 0x370...0x37D, 0x37F...0x3FF, 0x1F00...0x1FFF: return .greek
        case 0x400...0x52F, 0x1C80...0x1C8F, 0x2DE0...0x2DFF, 0xA640...0xA69F: return .cyrillic
        case 0x531...0x556, 0x561...0x587: return .armenian
        case 0x10A0...0x10FF, 0x1C90...0x1CBF, 0x2D00...0x2D2F: return .georgian
        case 0x5D0...0x5F2, 0xFB1D...0xFB4F: return .hebrew
        case 0x620...0x64A, 0x66E...0x6D3, 0x6D5, 0x6EE...0x6EF, 0x6FA...0x6FF, 0x750...0x77F, 0x8A0...0x8FF, 0xFB50...0xFDFF, 0xFE70...0xFEFC: return .arabic
        case 0x904...0x963, 0x970...0x97F: return .devanagari
        case 0x985...0x9E3, 0x9F0...0x9FE: return .bengali
        case 0xB82...0xBE5: return .tamil
        case 0xA00...0xA65, 0xA70...0xAE5, 0xB00...0xB65, 0xC00...0xC65, 0xC80...0xCE5, 0xD00...0xD65, 0xD80...0xDFF: return .otherIndic
        case 0xE01...0xE4E: return .thai
        case 0xE81...0xECD, 0xEDC...0xEDF: return .lao
        case 0x1780...0x17D3, 0x17DC: return .khmer
        case 0x1000...0x103F, 0x1050...0x109F, 0xAA60...0xAA7F: return .myanmar
        case 0x3041...0x309F, 0x30A1...0x30FA, 0x30FC...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F: return .japanese
        case 0x1100...0x11FF, 0x3131...0x318E, 0xAC00...0xD7A3: return .korean
        case 0x3005, 0x3007, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x323AF: return .chinese
        default: return u.properties.isAlphabetic ? .other : nil
        }
    }

    /// The script most letters of `text` belong to, from the first `limit` letters. Kana make Han letters Japanese,
    /// Hangul make them Korean. Text without letters is Latin.
    public static func dominant(in text: String, limit: Int = 2000) -> Script {
        var n: [Script: Int] = [:]
        var seen = 0
        for u in text.unicodeScalars {
            guard let s = script(of: u) else { continue }
            n[s, default: 0] += 1
            seen += 1
            if seen >= limit { break }
        }
        let han = n[.chinese] ?? 0, kana = n[.japanese] ?? 0, hangul = n[.korean] ?? 0
        if han > 0, isJapanese(kana: kana, han: han), kana >= hangul { n[.japanese] = kana + han; n[.chinese] = 0 }
        else if han > 0, hangul > 0, hangul * 2 >= han { n[.korean] = hangul + han; n[.chinese] = 0 }
        // Same count: the order of `Script.allCases` decides, so the answer never depends on dictionary order.
        var best = Script.latin, most = 0
        for s in Script.allCases where (n[s] ?? 0) > most { best = s; most = n[s]! }
        return best
    }

    /// What the Han letters of `text` are written in: Japanese when at least one letter in 21 is kana (a stray kana in a
    /// long Chinese book must not change its language), otherwise Chinese.
    public static func hanScript(in text: String, limit: Int = 5000) -> Script {
        var kana = 0, han = 0
        for u in text.unicodeScalars {
            switch script(of: u) {
            case .japanese?: kana += 1
            case .chinese?: han += 1
            default: continue
            }
            if kana + han >= limit { break }
        }
        return kana > 0 && isJapanese(kana: kana, han: han) ? .japanese : .chinese
    }

    private static func isJapanese(kana: Int, han: Int) -> Bool { kana * 20 >= han }
}

extension ScriptProfile {
    private static let traditionalForms = Set("們這個來說對時為會國學經還過從開麼點樣".unicodeScalars)
    private static let simplifiedForms = Set("们这个来说对时为会国学经还过从开么点样".unicodeScalars)

    /// True when Chinese text uses traditional characters: counts common characters that differ between the two.
    public static func isTraditional(_ text: String, limit: Int = 5000) -> Bool {
        var traditional = 0, simplified = 0, seen = 0
        for u in text.unicodeScalars where script(of: u) == .chinese {
            if traditionalForms.contains(u) { traditional += 1 } else if simplifiedForms.contains(u) { simplified += 1 }
            seen += 1
            if seen >= limit { break }
        }
        return traditional > simplified
    }
}
