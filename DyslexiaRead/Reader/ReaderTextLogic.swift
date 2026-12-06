// ReaderTextLogic.swift
// Pure text helpers for setting accented text (CONTRACT-R3 section 3). Foundation only, so they are tested on Linux;
// ReaderTypesetter.swift feeds the results to TextKit.

import Foundation

enum ReaderText {

    /// UTF-16 ranges of the scalars that must NOT carry the letter spacing.
    ///
    /// A letter with its accent can be one character made of several scalars ("e" + U+0301 when the text was not
    /// composed, or a letter with two marks that has no single-scalar form). If every scalar carried the kerning, the
    /// extra space would be added between the letter and its mark (pushing the accent off the letter) and the next
    /// letter would get it twice. So in a character of several scalars, every scalar but the last is left out and the
    /// spacing goes after the whole character. Text that is composed (the normal case, see `TextModel`) has no such
    /// character and gives no ranges.
    static func kernlessRanges(in string: String) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var offset = 0
        for character in string {
            let scalars = character.unicodeScalars
            let count = scalars.count
            if count > 1 {
                var at = offset
                var index = 0
                for scalar in scalars {
                    index += 1
                    let width = scalar.value > 0xFFFF ? 2 : 1
                    if index < count { ranges.append(at..<(at + width)) }
                    at += width
                }
            }
            offset += character.utf16.count
        }
        return ranges
    }

    /// How many characters (not UTF-16 units) the text of `string` in `range` holds once the spaces at its end are
    /// left out. This is what "characters per line" counts, so an accent made of two scalars is still one character.
    static func characterCount(of string: String, utf16 range: NSRange, trimmingTrailingSpaces: Bool = true) -> Int {
        let ns = string as NSString
        guard range.location >= 0, range.length > 0, range.location + range.length <= ns.length else { return 0 }
        var length = range.length
        if trimmingTrailingSpaces {
            while length > 0, ns.character(at: range.location + length - 1) == 0x20 { length -= 1 }
        }
        guard length > 0 else { return 0 }
        return ns.substring(with: NSRange(location: range.location, length: length)).count
    }
}
