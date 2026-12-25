// ScrollTileView.swift
// Draws one tile of the scrolling text. A tile can be many screens high, so it is drawn in slices, each about one screen, and
// only the slices near the screen exist. The lines are drawn by the layout manager that measured them.
//
// App-target code: written for the iOS 17 SDK.

import UIKit
import DRCore

final class ScrollTileView: UIView {
    /// Letters may reach a little over the edge of their column.
    private static let side: CGFloat = 8

    let text: TypesetWindow
    private let sliceHeight: CGFloat
    private var slices: [Int: Slice] = [:]

    init(text: TypesetWindow, height: CGFloat, sliceHeight: CGFloat) {
        self.text = text
        self.sliceHeight = max(200, sliceHeight.rounded(.up))
        super.init(frame: CGRect(x: 0, y: 0, width: text.columnWidth, height: height))
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Keeps the slices that touch `range` (in this view's coordinates) and forgets the others.
    func show(_ range: ClosedRange<CGFloat>) {
        let last = max(0, Int(((bounds.height - 1) / sliceHeight).rounded(.down)))
        let from = max(0, Int((range.lowerBound / sliceHeight).rounded(.down)))
        let to = min(last, Int((range.upperBound / sliceHeight).rounded(.down)))
        for (i, slice) in slices where i < from || i > to {
            slice.removeFromSuperview()
            slices[i] = nil
        }
        guard from <= to else { return }
        for i in from...to where slices[i] == nil {
            let top = CGFloat(i) * sliceHeight
            // The last slice has room for the tails of the last line.
            let slice = Slice(text: text, top: top, inset: Self.side)
            slice.frame = CGRect(x: -Self.side, y: top, width: bounds.width + 2 * Self.side,
                                 height: i == last ? bounds.height - top + 24 : sliceHeight)
            addSubview(slice)
            slices[i] = slice
        }
    }

    private final class Slice: UIView {
        let text: TypesetWindow
        let top: CGFloat
        let inset: CGFloat

        init(text: TypesetWindow, top: CGFloat, inset: CGFloat) {
            self.text = text
            self.top = top
            self.inset = inset
            super.init(frame: .zero)
            isOpaque = false
            backgroundColor = .clear
            contentMode = .redraw
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func draw(_ rect: CGRect) {
            guard let container = text.container(forPage: 0) else { return }
            // Lines that begin just outside reach into the slice with an accent or a tail; the slice cuts them where the next
            // one goes on.
            let area = CGRect(x: 0, y: top + rect.minY - 80, width: text.columnWidth, height: rect.height + 160)
            let glyphs = text.manager.glyphRange(forBoundingRect: area, in: container)
            text.manager.drawGlyphs(forGlyphRange: glyphs, at: CGPoint(x: inset, y: -top))
        }
    }
}
