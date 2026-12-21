// WordCardLogic.swift
// The pure decisions behind "hear a word" (CONTRACT-R3 section 4) and the accent-aware page: which word a press
// landed on, what the Word card shows and says, how a tap on the page is read, the one-time hint, and the line
// height the page is set with. Foundation and DRCore only (no UIKit, no SwiftUI, no CoreFoundation hyphenation),
// so it type-checks and is tested on Linux. TextKit, SwiftUI and the hyphenation call elsewhere in this folder
// only feed numbers in and draw what comes out.

import Foundation
import DRCore

// MARK: - A tap on the page

/// The page area is one big target: a tap on the right 70% turns forward, on the left 30% turns back.
enum PageTapZone: Equatable {
    case previous
    case next

    /// Share of the page area's width that turns back.
    static let previousShare = 0.3

    /// The zone of a tap at `x` in an area `width` wide. A zero width counts as "next".
    static func zone(x: Double, width: Double) -> PageTapZone {
        guard width > 0 else { return .next }
        return x < width * previousShare ? .previous : .next
    }
}

// MARK: - A press on a word

enum WordHit {
    /// How far a press may miss a word's box and still count, in points. A little more sideways than up and down.
    static let slopX = 8.0
    static let slopY = 6.0

    /// A point of the page area (the touch surface) in the text column's own coordinates, where the top left of the
    /// page's first line is (0, 0): the column is centred in the area and the page starts `topInset` from its top.
    static func columnPoint(areaPoint: CGPoint, areaWidth: Double, columnWidth: Double, topInset: Double) -> CGPoint {
        CGPoint(x: Double(areaPoint.x) - (areaWidth - columnWidth) / 2, y: Double(areaPoint.y) - topInset)
    }

    /// The ruler band (a line's slot on the page, `[top, top + height)`) that holds height `y` of the column, or nil
    /// when `y` is above the first line, below the last, or in the gap between paragraphs.
    ///
    /// The bands are what to pick the line with, not TextKit's own line fragments. With a line height multiple TextKit
    /// puts the extra room ABOVE each line's glyphs, so a finger that lands a little under a word is inside the NEXT
    /// line's fragment. The bands are centred on the glyphs of their own line and tile the line pitch, so that same
    /// finger is still on the word's own line.
    static func lineIndex(atY y: Double, lines: [LineBox]) -> Int? {
        guard y.isFinite else { return nil }
        return lines.firstIndex { y >= $0.top && y < $0.top + $0.height }
    }

    /// The middle of a band, which is the middle of its line's glyphs. A press is looked up at this height, so it is
    /// matched to the line the band belongs to however far into the band the finger landed.
    static func bandMiddle(_ line: LineBox) -> Double {
        line.top + line.height / 2
    }

    /// Index (into `ranges`, UTF-16 word ranges in ascending order) of the word a press at character `offset` is on.
    /// Strict: an offset inside a word is that word. An offset on the single space between two words belongs to the
    /// word nearer to the finger (`fraction` is how far through the glyph the point was, 0 = left edge). Any other
    /// character (a line break, text past the last word) is no word.
    static func wordIndex(atOffset offset: Int, fraction: Double, ranges: [Range<Int>], isSpace: (Int) -> Bool) -> Int? {
        guard offset >= 0, let i = PageMath.wordContainingOrAfter(offset: offset, in: ranges) else { return nil }
        if ranges[i].contains(offset) { return i }
        guard isSpace(offset) else { return nil }
        if i > 0, fraction < 0.5 { return i - 1 }
        return i
    }

    /// True when `point` is on `box` or within the slop around it. Both are in the column's coordinates.
    static func isNear(_ point: CGPoint, box: CGRect) -> Bool {
        box.insetBy(dx: -slopX, dy: -slopY).contains(point)
    }
}

// MARK: - What the Word card shows

struct WordCardContent: Equatable {
    /// The word as it is said: no punctuation or quotes around it ("l’école").
    var spoken: String
    /// The word cut for display only: syllable-style pieces, and the parts of an elision or a hyphenated compound.
    var pieces: [String]
    /// A pressed number written out in words. nil for everything else.
    var numberWords: String? = nil

    /// The pieces joined with a middle dot, which is what the card shows large.
    var display: String { pieces.joined(separator: WordCardLogic.separator) }

    /// True when the card shows more than one piece.
    var isSplit: Bool { pieces.count > 1 }
}

enum WordCardLogic {
    /// Between the pieces of a word on the card. Nothing moves and nothing blinks: a plain, still dot.
    static let separator = "\u{00B7}"

    /// What the card shows for the token that was pressed (a token as `TextModel` made it, punctuation and all).
    /// nil when it holds no word (only punctuation).
    ///
    /// The word is first cut into the parts `WordLookup.parts` gives (an elision "l’école" gives "l’" and "école",
    /// a compound "c’est-à-dire" gives four), and each part is then cut at the break points `breaks` reports for it
    /// (UTF-16 offsets inside that part, in any order). The break source is Core Foundation hyphenation on a device;
    /// when it has none (language not supported, short word) the part stays whole.
    static func content(token: String, number: NumberReading? = nil, breaks: (String) -> [Int]) -> WordCardContent? {
        if let number {
            // Currency and percent signs are kept, so the voice says them.
            let spoken = token.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?()[]\"'“”‘’«»„"))
            return WordCardContent(spoken: spoken, pieces: [number.grouped], numberWords: number.words)
        }
        let spoken = WordLookup.core(token)
        guard !spoken.isEmpty else { return nil }
        var pieces: [String] = []
        for part in WordLookup.parts(token) {
            pieces.append(contentsOf: syllables(part, breaks: breaks))
        }
        if pieces.isEmpty { pieces = [spoken] }
        return WordCardContent(spoken: spoken, pieces: pieces)
    }

    /// One part cut at its break points. A part that already holds a middle dot (Catalan "col·legi") stays whole,
    /// so the card's dots always mean the same thing.
    static func syllables(_ part: String, breaks: (String) -> [Int]) -> [String] {
        guard !part.contains(separator) else { return [part] }
        return split(part, atUTF16Offsets: breaks(part))
    }

    /// Cuts `word` at the given UTF-16 offsets. Only an offset that is strictly inside the word and falls between two
    /// whole characters is used (never inside a surrogate pair or between a letter and its accent), in any order and
    /// with repeats ignored. No valid offset gives the word whole.
    static func split(_ word: String, atUTF16Offsets offsets: [Int]) -> [String] {
        var total = 0
        var boundaries = Set<Int>()
        for ch in word {
            total += ch.utf16.count
            boundaries.insert(total)
        }
        let valid = Set(offsets.filter { $0 > 0 && $0 < total && boundaries.contains($0) })
        guard !valid.isEmpty else { return [word] }
        var out: [String] = []
        var current = ""
        var seen = 0
        for ch in word {
            current.append(ch)
            seen += ch.utf16.count
            if valid.contains(seen) {
                out.append(current)
                current = ""
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }
}

// MARK: - The one-time hint

/// "Press and hold a word to hear it" shows once, ever, in the strip above the bottom bar.
enum WordHint {
    static let defaultsKey = "dyslexia-read.wordHintShown.v1"

    static func shouldShow(_ defaults: UserDefaults) -> Bool {
        !defaults.bool(forKey: defaultsKey)
    }

    static func markShown(_ defaults: UserDefaults) {
        defaults.set(true, forKey: defaultsKey)
    }
}

// MARK: - The line height of the page

enum ReaderLineHeight {
    /// The line height multiple the page is set with: the reader's (with the Comfort filter's extra already in it)
    /// raised to the floor the text's language needs so stacked accents never touch the line above
    /// (`AccentSupport.minLineHeight(forLanguage:)`), and never above `Typo.lineHeight`'s upper end.
    /// `language` is the document's language (nil when unknown: the default floor).
    static func drawn(_ lineHeight: Double, language: String?) -> Double {
        let base = lineHeight.isFinite ? lineHeight : Typo.lineHeight.lowerBound
        let floor = AccentSupport.minLineHeight(forLanguage: language)
        return min(Typo.lineHeight.upperBound, max(base, floor))
    }
}
