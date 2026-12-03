import Foundation

/// One text line as laid out by the reader.
public struct LineBox: Equatable, Sendable {
    public var top: Double
    public var height: Double
    /// Global index of the first word on this line.
    public var firstWord: Int

    public init(top: Double, height: Double, firstWord: Int) {
        self.top = top
        self.height = height
        self.firstWord = firstWord
    }
}

/// A rectangle the reader paints for the ruler (full width of the page).
public struct RulerBox: Equatable, Sendable {
    public enum Kind: String, Sendable { case bar, shade, underline, dim }

    public var kind: Kind
    public var top: Double
    public var height: Double
    public var color: UInt32
    public var alpha: Double
    /// True when it must be drawn behind the text instead of over it.
    public var behindText: Bool

    public init(kind: Kind, top: Double, height: Double, color: UInt32, alpha: Double, behindText: Bool) {
        self.kind = kind
        self.top = top
        self.height = height
        self.color = color
        self.alpha = alpha
        self.behindText = behindText
    }
}

/// Geometry of the reading ruler. Everything is static: the ruler only jumps to another line when the
/// reader taps a step button, presses a key or uses a VoiceOver action. It never follows a pointer and never eases.
public enum Ruler {
    /// Thickness of the underline rule, in points.
    public static let underlineThickness: Double = 2
    /// Opacity of the underline rule.
    public static let underlineAlpha: Double = 0.55
    /// Shade never gets stronger than this, whatever the dim setting.
    public static let shadeMaxAlpha: Double = 0.5

    /// `dim` is the lightbox / shade strength. Whatever the caller passes, the strength painted never goes
    /// above `theme.maxDimAlpha`, so dimmed text always stays at 4.5:1 or better (settings already cap the
    /// value; this keeps the painting API safe on its own).
    public static func boxes(mode: RulerMode, theme: Theme, lines: [LineBox], active: Int, pageHeight: Double, dim: Double) -> [RulerBox] {
        guard mode != .off, !lines.isEmpty else { return [] }
        let line = lines[clampedActive(active, lineCount: lines.count)]
        let top = line.top
        let height = max(0, line.height)
        let bottom = top + height
        let page = pageHeight.isFinite ? pageHeight : bottom
        let requested = dim.isFinite ? min(1, max(0, dim)) : 0

        switch mode {
        case .off:
            return []
        case .grey:
            return [RulerBox(kind: .bar, top: top, height: height, color: theme.bar, alpha: 1, behindText: true)]
        case .underline:
            let t = min(underlineThickness, height)
            return [RulerBox(kind: .underline, top: bottom - t, height: t, color: theme.text, alpha: underlineAlpha, behindText: false)]
        case .shade:
            // Lines below the active one soften a little. The active line and everything above keep full contrast.
            let alpha = min(requested, shadeMaxAlpha, theme.maxDimAlpha)
            return [RulerBox(kind: .shade, top: bottom, height: max(0, page - bottom), color: theme.bg,
                             alpha: alpha, behindText: false)]
        case .lightbox:
            let alpha = min(requested, theme.maxDimAlpha)
            return [
                RulerBox(kind: .dim, top: 0, height: max(0, top), color: theme.bg, alpha: alpha, behindText: false),
                RulerBox(kind: .dim, top: bottom, height: max(0, page - bottom), color: theme.bg, alpha: alpha, behindText: false),
            ]
        }
    }

    /// `active` forced into `0..<lineCount` (0 when there are no lines).
    public static func clampedActive(_ active: Int, lineCount: Int) -> Int {
        guard lineCount > 0 else { return 0 }
        return min(max(active, 0), lineCount - 1)
    }

    /// Index of the line that holds `word` (global index): the last line whose `firstWord <= word`.
    /// Lines must be in reading order. Returns 0 for an empty list or a word before the first line.
    public static func lineIndex(containingWord word: Int, lines: [LineBox]) -> Int {
        guard !lines.isEmpty else { return 0 }
        var lo = 0, hi = lines.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if lines[mid].firstWord <= word { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    /// Colour a fully dimmed word ends up as when the page colour is painted over it at `alpha`.
    public static func dimmedTextColor(theme: Theme, alpha: Double) -> UInt32 {
        Contrast.mix(theme.bg, theme.text, alpha: alpha)
    }
}
