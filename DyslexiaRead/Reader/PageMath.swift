// PageMath.swift
// Pure page arithmetic for the reader. Foundation and DRCore only (no UIKit, no SwiftUI), so it can be
// type-checked and run on Linux. TextKit hands it plain numbers (character ranges, baselines) and it returns
// words, line bands, window spans and navigation moves. Nothing in here touches a view.

import Foundation
import DRCore

enum PageMath {

    // MARK: Column width

    struct Column: Equatable {
        /// Width of the text column in points.
        var width: Double
        /// How many average characters fit in `width` (what Settings should show).
        var measuredCpl: Int
        /// True when the available width was smaller than `cpl * averageCharWidth`.
        var clamped: Bool
    }

    /// `width = cpl * averageCharWidth`, clamped to the width that is available.
    static func column(cpl: Int, averageCharWidth: Double, available: Double) -> Column {
        let avg = (averageCharWidth.isFinite && averageCharWidth > 0.5) ? averageCharWidth : 8
        let room = available.isFinite ? max(1, available) : 1
        let wanted = Double(max(1, cpl)) * avg
        let width = min(wanted, room)
        // The epsilon keeps (cpl * avg) / avg from rounding down to cpl - 1.
        let measured = max(1, Int((width / avg + 1e-9).rounded(.down)))
        return Column(width: width, measuredCpl: measured, clamped: wanted > room)
    }

    // MARK: Words and character offsets

    /// Index of the first word that starts at or after `offset` (`ranges.count` when there is none).
    /// `ranges` are UTF-16 word ranges in ascending order.
    static func firstWord(startingAtOrAfter offset: Int, in ranges: [Range<Int>]) -> Int {
        var lo = 0, hi = ranges.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if ranges[mid].lowerBound >= offset { hi = mid } else { lo = mid + 1 }
        }
        return lo
    }

    /// Index of the word that contains `offset`, or the next word when `offset` sits in the gap between words.
    /// nil when `offset` is past the last word.
    static func wordContainingOrAfter(offset: Int, in ranges: [Range<Int>]) -> Int? {
        var lo = 0, hi = ranges.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if ranges[mid].upperBound > offset { hi = mid } else { lo = mid + 1 }
        }
        return lo < ranges.count ? lo : nil
    }

    /// Global word indices whose first character lies inside the page's character range.
    /// Pages that tile the whole string therefore tile the words exactly, with no gaps and no overlaps.
    static func words(onPageChars chars: Range<Int>, wordRanges: [Range<Int>], firstWord: Int) -> Range<Int> {
        let a = Self.firstWord(startingAtOrAfter: chars.lowerBound, in: wordRanges)
        let b = Self.firstWord(startingAtOrAfter: chars.upperBound, in: wordRanges)
        return (firstWord + a)..<(firstWord + max(a, b))
    }

    /// Runs of consecutive global word indices (used to put the bold font on whole headings).
    static func headingRuns(_ words: Set<Int>) -> [ClosedRange<Int>] {
        let sorted = words.sorted()
        var runs: [ClosedRange<Int>] = []
        var i = 0
        while i < sorted.count {
            var j = i
            while j + 1 < sorted.count && sorted[j + 1] == sorted[j] + 1 { j += 1 }
            runs.append(sorted[i]...sorted[j])
            i = j + 1
        }
        return runs
    }

    // MARK: Line bands

    /// A text line as TextKit reports it.
    struct RawLine: Equatable {
        /// y of the text baseline, in page coordinates (y grows downward).
        var baseline: Double
        /// UTF-16 offset of the line's first character inside the window string.
        var firstChar: Int
        /// Where the line's slot begins. The extra room of a tall line lies between this and the letters.
        var top: Double = 0
        /// The line only keeps room for a picture this high. It has no letters, so its baseline says nothing.
        var pictureHeight: Double?
        /// False for a picture that is not shown: no line for the ruler, but its slot is there.
        var isShown = true
    }

    /// Distance between lines. The smallest positive baseline gap is a line inside a paragraph (gaps across
    /// paragraphs also hold the paragraph spacing). It is only trusted when it is close to the expected value,
    /// so a page that holds one line per paragraph cannot widen the ruler band.
    static func measuredPitch(baselines: [Double], fallback: Double) -> Double {
        var best: Double?
        if baselines.count >= 2 {
            for i in 1..<baselines.count {
                let d = baselines[i] - baselines[i - 1]
                if d > 0.5, best == nil || d < best! { best = d }
            }
        }
        guard let measured = best, fallback > 0 else { return best ?? max(fallback, 1) }
        return abs(measured - fallback) <= fallback * 0.2 ? measured : fallback
    }

    /// One band per line, centred on the glyphs: `top = baseline - ascent - pad`, `height = pitch`.
    /// TextKit puts the extra room of a tall line box above the glyphs. Using the measured baseline makes the
    /// ruler centred whichever way it does that, and neighbouring bands touch with no gap and no overlap.
    static func lineBoxes(raw: [RawLine], wordRanges: [Range<Int>], firstWord: Int,
                          ascent: Double, descent: Double, fallbackPitch: Double) -> [LineBox] {
        guard !raw.isEmpty else { return [] }
        let pitch = linePitch(of: raw, fallback: fallbackPitch)
        let pad = max(0, (pitch - ascent - descent) / 2)
        let lastWord = max(0, wordRanges.count - 1)
        return raw.filter { $0.isShown }.map { line in
            let w = wordContainingOrAfter(offset: line.firstChar, in: wordRanges) ?? lastWord
            // A picture is a line of its own for the ruler, exactly as high as the room it keeps.
            if let height = line.pictureHeight { return LineBox(top: line.top, height: height, firstWord: firstWord + w) }
            return LineBox(top: line.baseline - ascent - pad, height: pitch, firstWord: firstWord + w)
        }
    }

    /// The distance between two lines of text. Pictures are left out: their room says nothing about it.
    static func linePitch(of raw: [RawLine], fallback: Double) -> Double {
        measuredPitch(baselines: raw.filter { $0.pictureHeight == nil }.map { $0.baseline }, fallback: fallback)
    }

    /// Where the last line's slot ends, without the gap after a paragraph. The next paragraph's slot begins below it.
    static func bottom(of raw: [RawLine], fallbackPitch: Double) -> Double {
        guard let last = raw.last else { return 0 }
        return last.top + (last.pictureHeight ?? linePitch(of: raw, fallback: fallbackPitch))
    }

    // MARK: Ruler stepping

    enum LineStep: Equatable {
        case line(Int)
        case nextPage
        case previousPage
    }

    /// One ruler step. Past the last line the page turns forward, before the first line it turns back.
    static func step(active: Int, delta: Int, lineCount: Int) -> LineStep {
        guard lineCount > 0 else { return delta >= 0 ? .nextPage : .previousPage }
        let current = min(max(active, 0), lineCount - 1)
        if delta == 0 { return .line(current) }
        let target = current + (delta > 0 ? 1 : -1)
        if target >= lineCount { return .nextPage }
        if target < 0 { return .previousPage }
        return .line(target)
    }

    // MARK: Pages and windows

    /// Last page whose first word is at or before `word` (pages in reading order). 0 for an empty list.
    static func pageIndex(containing word: Int, firstWords: [Int]) -> Int {
        guard !firstWords.isEmpty else { return 0 }
        var lo = 0, hi = firstWords.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if firstWords[mid] <= word { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    /// Words to render when a window starts at `anchor` (the first word of a page).
    static func forwardWindow(startingAt anchor: Int, total: Int, windowSize: Int) -> Range<Int> {
        guard total > 0 else { return 0..<0 }
        let start = min(max(0, anchor), total - 1)
        return start..<min(total, start + max(1, windowSize))
    }

    /// Words to render when stepping back from a window that starts at `start`. It ends exactly at `start`.
    static func precedingWindow(before start: Int, windowSize: Int) -> Range<Int> {
        let end = max(0, start)
        return max(0, end - max(1, windowSize))..<end
    }

    /// How many laid-out pages a window keeps. A window that stops before the end of the document has an
    /// unfinished last page, so that page is dropped and the next window starts with it. A window that must end
    /// exactly (one rendered for stepping back) or that reaches the end of the document keeps every page.
    static func retainedPageCount(pageCount: Int, windowEnd: Int, total: Int, exactEnd: Bool) -> Int {
        guard pageCount > 1 else { return max(0, pageCount) }
        if exactEnd || windowEnd >= total { return pageCount }
        return pageCount - 1
    }

    /// Where the next window starts. Always moves forward, even if a page held no whole word.
    static func nextWindowStart(firstWord: Int, endWord: Int) -> Int {
        max(endWord, firstWord + 1)
    }

    enum PageMove: Equatable {
        /// Document edge, nothing to do.
        case stay
        /// Another page of the window on screen.
        case page(Int)
        /// Typeset a window that starts at this word and show its first page.
        case forwardWindow(start: Int)
        /// Typeset exactly this word range and show its last page.
        case backwardWindow(Range<Int>)
    }

    static func moveForward(pageIndex: Int, pageCount: Int, windowFirstWord: Int, windowEndWord: Int, total: Int) -> PageMove {
        if pageIndex + 1 < pageCount { return .page(pageIndex + 1) }
        if windowEndWord < total { return .forwardWindow(start: nextWindowStart(firstWord: windowFirstWord, endWord: windowEndWord)) }
        return .stay
    }

    static func moveBackward(pageIndex: Int, windowFirstWord: Int, windowSize: Int) -> PageMove {
        if pageIndex > 0 { return .page(pageIndex - 1) }
        if windowFirstWord > 0 { return .backwardWindow(precedingWindow(before: windowFirstWord, windowSize: windowSize)) }
        return .stay
    }

    // MARK: Progress

    /// Share of the text that ends on or before the page, 0...100.
    static func percent(endWord: Int, total: Int) -> Int {
        guard total > 0 else { return 0 }
        return min(100, max(0, Int((Double(endWord) / Double(total) * 100).rounded())))
    }
}
