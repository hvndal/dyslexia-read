import Foundation

/// Cuts a text into tiles for reading by scrolling: whole paragraphs, about `target` words each, laid out one at a time.
/// A page has edges, a tile has none: nothing a person sees depends on where a tile ends.
public enum ReadingTiles {
    /// A tile closes at this many words: about two screens, so it is laid out in a few milliseconds.
    public static let target = 350

    /// Tiles cover every word once, in order. Only a paragraph longer than `limit` words is cut, at the last sentence end
    /// that fits, or at `limit` when it has none. No tile is longer than `limit`.
    public static func cut(_ text: ReadingText, target: Int = target, limit: Int = TextModel.windowSize) -> [Range<Int>] {
        let limit = max(1, limit), target = min(max(1, target), limit)
        var tiles: [Range<Int>] = []
        var open: Range<Int>?
        func close() {
            if let o = open { tiles.append(o) }
            open = nil
        }
        for block in text.blocks {
            let end = block.start + block.words.count
            guard block.words.count <= limit else {
                close()
                var from = block.start
                while end - from > limit {
                    var to = from + limit
                    if let s = text.sentence(at: to), s.lowerBound > from { to = s.lowerBound }
                    tiles.append(from..<to)
                    from = to
                }
                if from < end { tiles.append(from..<end) }
                continue
            }
            if let o = open, end - o.lowerBound > limit { close() }
            let tile = (open?.lowerBound ?? block.start)..<end
            open = tile
            if tile.count >= target { close() }
        }
        close()
        return tiles
    }

    /// Index of the tile that holds `word`, clamped to the first and the last tile.
    public static func index(of word: Int, in tiles: [Range<Int>]) -> Int {
        var lo = 0, hi = tiles.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if tiles[mid].lowerBound <= word { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }
}

/// Heights of the tiles: measured where a tile has been laid out, estimated everywhere else. The sums are kept in a tree
/// (Fenwick), so finding a tile or correcting a height costs a dozen steps in a text of any length.
public struct TileHeights: Equatable, Sendable {
    public private(set) var heights: [Double]
    public private(set) var measured: [Bool]
    private var tree: [Double]

    /// A height that is not a number, not finite or below zero counts as 0.
    public init(estimates: [Double]) {
        heights = estimates.map(Self.usable)
        measured = Array(repeating: false, count: estimates.count)
        tree = [0] + heights
        for i in stride(from: 1, to: tree.count, by: 1) where i + (i & -i) < tree.count { tree[i + (i & -i)] += tree[i] }
    }

    private static func usable(_ h: Double) -> Double { h.isFinite && h > 0 ? h : 0 }

    /// y of the top of tile `index`. The number of tiles gives the full height.
    public func top(of index: Int) -> Double {
        var i = min(max(0, index), heights.count), sum = 0.0
        while i > 0 { sum += tree[i]; i -= i & -i }
        return sum
    }

    public var total: Double { top(of: heights.count) }

    /// The tile at height `y`, clamped to the first and the last tile.
    public func tile(atY y: Double) -> Int {
        guard !heights.isEmpty, y > 0 else { return 0 }
        var at = 0, rest = y, step = 1
        while step * 2 <= heights.count { step *= 2 }
        while step > 0 {
            if at + step <= heights.count, tree[at + step] <= rest { at += step; rest -= tree[at] }
            step /= 2
        }
        return min(at, heights.count - 1)
    }

    /// Stores the real height and returns the change. When the tile lies above the text on show, move the content offset
    /// by the same amount in the same layout pass: then nothing on screen moves.
    @discardableResult
    public mutating func measure(_ height: Double, at index: Int) -> Double {
        guard heights.indices.contains(index) else { return 0 }
        let new = Self.usable(height), change = new - heights[index]
        heights[index] = new
        measured[index] = true
        var i = change == 0 ? tree.count : index + 1
        while i < tree.count { tree[i] += change; i += i & -i }
        return change
    }
}

/// What reading by scrolling needs to know about the lines on screen.
public enum ScrollLines {
    /// Half a point: a line that starts on the edge counts as whole in spite of rounding.
    static let slack = 0.5

    /// Index of the first line that lies wholly below the top edge of the screen. `tops` are the tops of the lines of one
    /// tile, `tileTop` is where the tile lies in the content. nil when every line begins above the edge.
    public static func firstWholeLine(tops: [Double], tileTop: Double, viewportTop: Double) -> Int? {
        tops.firstIndex { tileTop + $0 >= viewportTop - slack }
    }

    public static func firstWholeLine(_ lines: [LineBox], tileTop: Double, viewportTop: Double) -> Int? {
        lines.firstIndex { tileTop + $0.top >= viewportTop - slack }
    }

    /// Index of the last line that ends above the bottom edge of the screen, nil when none does.
    public static func lastWholeLine(_ lines: [LineBox], tileTop: Double, viewportBottom: Double) -> Int? {
        lines.lastIndex { tileTop + $0.top + $0.height <= viewportBottom + slack }
    }
}
