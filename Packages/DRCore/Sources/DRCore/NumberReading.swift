import Foundation

/// Help with numbers: a pressed number shown in digit groups and written out in words, in the text's language.
/// Everything is on the device (`NumberFormatter`). Only plain numbers, amounts, percentages and clock times are
/// read; anything else (version numbers, dates, phone numbers, IDs) returns nil and the word card stays as it was.
public struct NumberReading: Equatable, Sendable {
    /// The number as the card shows it large: long whole numbers in groups of three with narrow spaces.
    public let grouped: String
    /// The number in words.
    public let words: String

    /// Longest run of whole-number digits that is read. Longer runs are IDs or account numbers.
    static let maxDigits = 12

    public static func read(_ token: String, language: String?) -> NumberReading? {
        let locale = Locale(identifier: language ?? "en")
        // Currency and percent signs stay on screen; they are not spelled.
        let trim = CharacterSet(charactersIn: " \u{00A0}\u{202F}()[]{}\"'“”‘’«»„.,;:!?–—%$€£¥₹-+")
            .union(.whitespacesAndNewlines)
        let core = token.trimmingCharacters(in: trim)
        guard let first = core.first, first.isASCII, first.isNumber else { return nil }

        let speller = NumberFormatter()
        speller.locale = locale
        speller.numberStyle = .spellOut
        func spell(_ n: Int) -> String? { speller.string(from: NSNumber(value: n)) }

        // Clock time, 0:00 to 23:59.
        let clock = core.split(separator: ":", omittingEmptySubsequences: false)
        if clock.count == 2 {
            guard (1...2).contains(clock[0].count), clock[1].count == 2,
                  let h = digits(clock[0]), let m = digits(clock[1]), h < 24, m < 60,
                  let hw = spell(h), let mw = spell(m) else { return nil }
            return NumberReading(grouped: core, words: "\(hw) : \(mw)")
        }

        let decimal: Character = (locale.decimalSeparator ?? ".").first ?? "."
        let groupers: Set<Character> = decimal == "." ? [",", " ", "\u{00A0}", "\u{202F}", "'", "’"]
                                                      : [".", " ", "\u{00A0}", "\u{202F}", "'", "’"]
        let halves = core.split(separator: decimal, omittingEmptySubsequences: false)
        guard halves.count <= 2 else { return nil }

        // Whole part: either plain digits, or groups of exactly three after the first.
        let groups = halves[0].split(omittingEmptySubsequences: false) { groupers.contains($0) }
        if groups.count > 1 {
            guard (1...3).contains(groups[0].count), groups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        }
        let whole = groups.joined()
        guard !whole.isEmpty, whole.count <= maxDigits, let value = digits(Substring(whole)) else { return nil }
        // A leading zero means a code, not a quantity.
        guard whole.count == 1 || whole.first != "0" else { return nil }

        var shown = whole
        // Four digits are often a year, so only five or more are grouped.
        if whole.count >= 5 || groups.count > 1 {
            var parts: [Substring] = []
            var rest = Substring(whole)
            while rest.count > 3 {
                parts.insert(rest.suffix(3), at: 0)
                rest = rest.dropLast(3)
            }
            parts.insert(rest, at: 0)
            shown = parts.joined(separator: "\u{202F}")
        }

        guard var words = spell(value) else { return nil }
        if halves.count == 2 {
            let fraction = halves[1]
            guard (1...4).contains(fraction.count), digits(fraction) != nil else { return nil }
            let spelled = fraction.compactMap { $0.wholeNumberValue.flatMap(spell) }
            guard spelled.count == fraction.count else { return nil }
            words += " \(decimal) " + spelled.joined(separator: " ")
            shown += "\(decimal)\(fraction)"
        }
        return NumberReading(grouped: shown, words: words)
    }

    private static func digits(_ s: Substring) -> Int? {
        guard !s.isEmpty, s.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(s)
    }
}
