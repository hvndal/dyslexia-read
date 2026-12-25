// ScrollStrip.swift
// Reading by scrolling, without the scroll view: which tiles are laid out, where their lines lie, where the text comes to
// rest, what the next screen is. Foundation and DRCore only.
//
// The text is cut into tiles (`ReadingTiles`) and only those near the screen are laid out. They lie one below the other in
// the middle of a very high sheet. A tile that is added above gets its place above the others, so nothing on the screen ever
// moves because of it, not even while a finger is on the text. The heights of tiles that are not laid out are not needed.

import Foundation
import DRCore

final class ScrollStrip {
    /// One laid-out tile, in its own coordinates.
    struct Laid {
        /// Down to the top of the next tile.
        var height: Double
        var lines: [LineBox]
    }

    struct Tile {
        let index: Int
        let words: Range<Int>
        /// In the sheet.
        fileprivate(set) var top: Double
        let height: Double
        let lines: [LineBox]
        var bottom: Double { top + height }
    }

    struct Line: Equatable {
        /// Index of the tile and of the line in it.
        let tile: Int
        let index: Int
        let words: Range<Int>
        /// In the sheet.
        let top: Double
        let bottom: Double
        let isPicture: Bool
    }

    /// Where the first tile is put, and half the height of the sheet. Small enough that no renderer has to round.
    static let middle: Double = 100_000
    /// Rounding of half a point does not cut a line.
    private static let slack = 0.5

    let text: ReadingText
    let viewport: Double
    private let cuts: [Range<Int>]
    private let layOut: (Int, Range<Int>) -> Laid

    private(set) var tiles: [Tile] = []
    /// Top edge of the screen in the sheet.
    private(set) var offset = ScrollStrip.middle
    /// A word that somebody asked for. While it is on show and nobody moved the text it is the place, not the first word of its
    /// line: otherwise the place would slip back a little with every new text size, or by a screen at the end of the text.
    private var kept: Int?
    /// The line of the reading guide.
    private(set) var guide: Line?

    init(text: ReadingText, viewport: Double, cuts: [Range<Int>], layOut: @escaping (Int, Range<Int>) -> Laid) {
        self.text = text
        self.viewport = max(1, viewport)
        self.cuts = cuts
        self.layOut = layOut
    }

    // MARK: Tiles

    private func made(_ index: Int, top: Double) -> Tile {
        let laid = layOut(index, cuts[index])
        return Tile(index: index, words: cuts[index], top: top, height: laid.height, lines: laid.lines)
    }

    private func addAbove() -> Bool {
        guard let first = tiles.first, first.index > 0 else { return false }
        var tile = made(first.index - 1, top: 0)
        tile.top = first.top - tile.height
        tiles.insert(tile, at: 0)
        return true
    }

    private func addBelow() -> Bool {
        guard let last = tiles.last, last.index + 1 < cuts.count else { return false }
        tiles.append(made(last.index + 1, top: last.bottom))
        return true
    }

    /// Lays out what is missing between two heights of the sheet.
    func cover(_ from: Double, _ to: Double) {
        guard !tiles.isEmpty else { return }
        while tiles[0].top > from, addAbove() {}
        while tiles[tiles.count - 1].bottom < to, addBelow() {}
    }

    /// One screen more on both sides, so that a slow finger never meets a gap.
    func coverScreen() {
        cover(offset - viewport, offset + 2 * viewport)
    }

    /// Forgets tiles far away from the screen.
    func trim() {
        let far = 3 * viewport
        while tiles.count > 1, tiles[0].bottom < offset - far { tiles.removeFirst() }
        while tiles.count > 1, tiles[tiles.count - 1].top > offset + viewport + far { tiles.removeLast() }
    }

    /// Moves everything back to the middle of the sheet and returns by how much. Only while the text rests: the scroll view has
    /// to move by the same amount in the same step.
    func recentre() -> Double {
        guard abs(offset - Self.middle) > 0.6 * Self.middle else { return 0 }
        let by = (Self.middle - offset).rounded()
        for i in tiles.indices { tiles[i].top += by }
        offset += by
        guide = guide.flatMap { line($0.tile, $0.index) }
        return by
    }

    // MARK: Lines

    private func line(_ tile: Int, _ index: Int) -> Line? {
        guard let first = tiles.first, tiles.indices.contains(tile - first.index) else { return nil }
        let t = tiles[tile - first.index]
        guard t.lines.indices.contains(index) else { return nil }
        let box = t.lines[index]
        let from = index == 0 ? t.words.lowerBound : box.firstWord
        let to = index + 1 < t.lines.count ? t.lines[index + 1].firstWord : t.words.upperBound
        return Line(tile: tile, index: index, words: from..<max(from, to), top: t.top + box.top,
                    bottom: t.top + box.top + box.height, isPicture: text.isPicture(box.firstWord))
    }

    /// All lines that are laid out, from top to bottom.
    var lines: [Line] {
        tiles.flatMap { t in t.lines.indices.compactMap { line(t.index, $0) } }
    }

    /// The line that holds `word`, if it is laid out.
    func line(of word: Int) -> Line? {
        guard let t = tiles.first(where: { $0.words.contains(word) }), !t.lines.isEmpty else { return nil }
        return line(t.index, Ruler.lineIndex(containingWord: word, lines: t.lines))
    }

    private func line(before l: Line) -> Line? {
        if l.index > 0 { return line(l.tile, l.index - 1) }
        return lines.last { $0.tile < l.tile }
    }

    private func line(after l: Line) -> Line? {
        line(l.tile, l.index + 1) ?? lines.first { $0.tile > l.tile }
    }

    private func isWhole(_ l: Line, at offset: Double) -> Bool {
        l.top >= offset - Self.slack && l.bottom <= offset + viewport + Self.slack
    }

    /// The lines on show from edge to edge. When none fits, as with a picture higher than the screen, the ones that show most.
    var linesOnShow: [Line] {
        let near = lines.filter { $0.bottom > offset + Self.slack && $0.top < offset + viewport - Self.slack }
        let whole = near.filter { isWhole($0, at: offset) }
        if !whole.isEmpty { return whole }
        let share = { (l: Line) in min(l.bottom, self.offset + self.viewport) - max(l.top, self.offset) }
        return near.max { share($0) < share($1) }.map { [$0] } ?? []
    }

    /// Heights of the sheet to hide while the text rests: text lines that are cut by an edge of the screen. Pictures are not
    /// hidden.
    var cutLines: (top: ClosedRange<Double>?, bottom: ClosedRange<Double>?) {
        let end = offset + viewport
        var top: ClosedRange<Double>?, bottom: ClosedRange<Double>?
        for l in lines where !l.isPicture {
            if l.top < offset - Self.slack, l.bottom > offset + Self.slack { top = offset...min(l.bottom, end) }
            if l.bottom > end + Self.slack, l.top < end - Self.slack, l.top > offset - Self.slack { bottom = l.top...end }
        }
        return (top, bottom)
    }

    var place: ReadingPlace? {
        let shown = linesOnShow
        guard let first = shown.first, let last = shown.last else { return nil }
        let visible = first.words.lowerBound..<last.words.upperBound
        return ReadingPlace(firstWord: kept.flatMap { visible.contains($0) ? $0 : nil } ?? visible.lowerBound, visible: visible,
                            line: guide?.words ?? first.words,
                            percent: PageMath.percent(endWord: last.words.upperBound, total: text.total))
    }

    // MARK: Limits and rest

    /// The first line cannot go below the top edge. nil while the beginning is not laid out.
    var lowest: Double? {
        guard let first = tiles.first, first.index == 0 else { return nil }
        return lines.first?.top ?? first.top
    }

    /// The end of the text is on show, and a whole line is at the top. nil while the end is not laid out.
    var highest: Double? {
        guard let last = tiles.last, last.index == cuts.count - 1, let end = lines.last?.bottom else { return nil }
        let wanted = end - viewport
        cover(wanted, wanted)
        let all = lines
        guard let first = all.first else { return lowest }
        if tiles[0].index == 0, wanted <= first.top { return first.top }
        if let l = all.first(where: { $0.bottom > wanted + Self.slack }), l.isPicture, l.top < wanted { return wanted }
        return all.first { $0.top >= wanted - Self.slack }?.top ?? all.last?.top
    }

    private func limited(_ y: Double) -> Double {
        var y = y
        if let highest { y = min(y, highest) }
        if let lowest { y = max(y, lowest) }
        return y
    }

    /// Where a text that would come to rest at `target` rests instead: with a whole line at the top, the nearest one that does
    /// not lie back against the way the finger moved it. Inside a picture it may rest anywhere, or a picture higher than the
    /// screen could not be seen in full.
    func rest(near target: Double, from start: Double) -> Double {
        cover(min(target, start) - viewport, max(target, start) + 2 * viewport)
        let target = limited(target)
        let all = lines
        if let l = all.first(where: { $0.top < target - Self.slack && $0.bottom > target + Self.slack }), l.isPicture,
           l.bottom - target > min(120, 0.25 * viewport) { return target }
        let tops = all.map(\.top)
        let forward = target > start + 1, back = target < start - 1
        let allowed = tops.filter { forward ? $0 >= start - Self.slack : back ? $0 <= start + Self.slack : true }
        let nearest = allowed.min { abs($0 - target) < abs($1 - target) }
        return limited(nearest ?? target)
    }

    // MARK: Moving

    /// The scroll view is at `y`: a finger moves it, or it rolls.
    func scrolled(to y: Double) {
        // A scroll view rounds to whole pixels. That is no movement.
        guard abs(y - offset) > 0.6 else { return }
        offset = y
        kept = nil
    }

    /// The text rests after a finger moved it. A guide that is out of sight goes to the first line.
    func settleGuide() {
        let shown = linesOnShow
        if let guide, shown.contains(guide) { return }
        guide = shown.first
    }

    private func go(to y: Double) {
        offset = limited(y)
        coverScreen()
        trim()
    }

    /// Starts again with `word` in the top line.
    func begin(at word: Int) {
        guard !cuts.isEmpty, text.total > 0 else { return }
        let word = min(max(0, word), text.total - 1)
        kept = nil
        offset = Self.middle
        tiles = [made(ReadingTiles.index(of: word, in: cuts), top: Self.middle)]
        // A tile may hold only a picture that is not shown.
        while lines.isEmpty, addBelow() || addAbove() {}
        put(line(of: word) ?? lines.first, for: word)
    }

    private func put(_ l: Line?, for word: Int) {
        guard let l else { return }
        offset = l.top
        cover(l.top - viewport, l.top + 2 * viewport)
        go(to: l.top)
        kept = word
        guide = linesOnShow.contains(l) ? l : linesOnShow.first
    }

    func setGuide(word: Int) {
        if let l = line(of: word), linesOnShow.contains(l) { guide = l }
    }

    /// One screen on: the last line on show becomes the first one, so the eye finds its place. False at the end.
    func forward() -> Bool {
        cover(offset - viewport, offset + 3 * viewport)
        guard let last = linesOnShow.last else { return false }
        var to = last.top
        if to <= offset + 1 {
            // Only one line fits, or a high picture fills the screen.
            to = last.bottom > offset + viewport + Self.slack ? min(offset + viewport, last.bottom) : line(after: last)?.top ?? to
        }
        return move(to: to, forward: true)
    }

    /// One screen back: the first line on show becomes the last one. False at the beginning.
    func back() -> Bool {
        cover(offset - 3 * viewport, offset + viewport)
        guard let first = linesOnShow.first else { return false }
        var from = first.bottom - viewport
        if from >= offset - 1 { from = first.top < offset - Self.slack ? max(first.top, offset - viewport) : offset - viewport }
        var to = from
        if let cut = lines.first(where: { $0.top < from - Self.slack && $0.bottom > from + Self.slack }), cut.isPicture {
            // A picture is shown whole when no line is left out for it.
            if (line(before: first)?.bottom ?? first.top) <= cut.top + viewport { to = cut.top }
        } else {
            // The highest line that still leaves the old first line whole.
            to = lines.first { $0.top >= from - Self.slack }?.top ?? from
        }
        return move(to: to < offset - 1 ? to : line(before: first)?.top ?? to, forward: false)
    }

    private func move(to y: Double, forward: Bool) -> Bool {
        let old = offset
        let to = limited(y)
        guard forward ? to > old + 1 : to < old - 1 else { return false }
        kept = nil
        go(to: to)
        guide = forward ? linesOnShow.first : linesOnShow.last
        return true
    }

    /// One step of the guide. The text moves when the next line is not whole on show; the line it comes from stays on show.
    func step(_ delta: Int) -> SurfaceMove {
        coverScreen()
        guard let from = guide ?? linesOnShow.first else { return .stayed }
        guard let to = delta > 0 ? line(after: from) : line(before: from) else { return .stayed }
        if linesOnShow.contains(to) {
            guide = to
            return .line
        }
        let y: Double
        if delta > 0 {
            // A high picture needs the whole screen.
            y = to.bottom - from.top > viewport ? to.top : from.top
        } else {
            let wanted = max(from.bottom - viewport, to.bottom - viewport)
            y = to.bottom - to.top >= viewport ? to.top : lines.first { $0.top >= wanted - Self.slack }?.top ?? to.top
        }
        let old = offset
        go(to: min(y, to.top))
        guide = line(to.tile, to.index)
        if offset == old { return .line }
        kept = nil
        return .turned
    }

    /// Brings a word on show; false when it is there. A word further down gets the line before it at the top, as with one screen
    /// on.
    func show(_ word: Int, _ rule: ShowRule) -> Bool {
        guard text.total > 0, !tiles.isEmpty else { return false }
        let word = min(max(0, word), text.total - 1)
        if let l = line(of: word) {
            switch rule {
            case .atTop:
                if kept == word || kept == nil && l.words.lowerBound == word, abs(l.top - offset) <= Self.slack { return false }
            case .ifNeeded:
                if linesOnShow.contains(l) { return false }
                let before = l.top > offset ? line(before: l) : nil
                kept = nil
                go(to: before.map { l.bottom - $0.top <= viewport ? $0.top : l.top } ?? l.top)
                guide = line(l.tile, l.index)
                return true
            }
        }
        begin(at: word)
        if rule == .ifNeeded { kept = nil }
        return true
    }
}
