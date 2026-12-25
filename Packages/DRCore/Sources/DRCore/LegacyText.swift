import Foundation

/// Text files from before Unicode, in the encodings Japanese and Russian files still come in. Ask it after UTF-8 has
/// failed and before Windows-1252, which accepts nearly anything.
public enum LegacyText {
    /// KOI8-R (CFStringEncodings.KOI8_R, 0x0A02).
    public static let koi8R = String.Encoding(rawValue: 0x8000_0A02)

    /// The text, or nil when it is not clearly Japanese or Russian.
    public static func decode(_ data: Data) -> String? {
        if let s = String(data: data, encoding: .shiftJIS), isJapanese(s) { return s }
        let best = [String.Encoding.windowsCP1251, koi8R].compactMap { String(data: data, encoding: $0) }
            .map { (text: $0, share: commonShare($0)) }.max { $0.share < $1.share }
        guard let best, best.share >= 1.0 / 3 else { return nil }
        return best.text
    }

    /// Hiragana does not appear by accident: its first byte is a rare quotation mark in the Windows code pages.
    private static func isJapanese(_ s: String) -> Bool {
        var hiragana = 0, other = 0
        for u in s.unicodeScalars where u.value >= 0x80 {
            if (0x3041...0x3096).contains(u.value) { hiragana += 1 } else { other += 1 }
        }
        return hiragana >= 5 && hiragana * 10 >= hiragana + other
    }

    /// Share of the six commonest letters among the Cyrillic ones; the wrong one of the two encodings turns them into
    /// rare letters. 0 when there are fewer than 8 Cyrillic letters or under 80 % of the letters are Cyrillic.
    static func commonShare(_ s: String) -> Double {
        let commonest: Set<Unicode.Scalar> = ["о", "е", "а", "и", "н", "т", "О", "Е", "А", "И", "Н", "Т"]
        var cyrillic = 0, letters = 0, common = 0
        for u in s.unicodeScalars where u.properties.isAlphabetic {
            letters += 1
            guard ScriptProfile.script(of: u) == .cyrillic else { continue }
            cyrillic += 1
            if commonest.contains(u) { common += 1 }
        }
        guard cyrillic >= 8, cyrillic * 5 >= letters * 4 else { return 0 }
        return Double(common) / Double(cyrillic)
    }
}
