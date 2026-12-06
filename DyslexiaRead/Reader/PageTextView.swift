// PageTextView.swift
// Shows exactly ONE page of text. A non-scrolling, non-editable, non-selectable TextKit 1 text view built on
// that page's own NSTextContainer (from the typesetter's chain), so it draws exactly the lines that were
// measured for the ruler. It is transparent, so the ruler bar and the spoken-word marker can sit behind it,
// and it takes no touches: the touch surface (PageTouch.swift: taps and press and hold) and the controls sit
// above it. A press is mapped to a word through this text view's own layout manager and container.
//
// A page change builds a new text view (ReaderView gives each page its own `.id`). Nothing is edited once
// laid out: the text storage is shared by all pages of the window, so editing it would re-flow every page.
//
// App-target code: written for the iOS 17 SDK, unverified until macOS CI.

import SwiftUI
import UIKit
import DRCore

struct PageTextView: UIViewRepresentable {
    let window: TypesetWindow
    let pageIndex: Int

    private var size: CGSize { CGSize(width: window.columnWidth, height: window.pageHeight) }

    func makeCoordinator() -> Coordinator { Coordinator(window: window) }

    func makeUIView(context: Context) -> UITextView {
        guard let container = window.container(forPage: pageIndex) else {
            // No such page. An empty, inert view keeps SwiftUI happy.
            let empty = UITextView(usingTextLayoutManager: false)
            empty.isUserInteractionEnabled = false
            empty.isAccessibilityElement = false
            return empty
        }
        let expected = container.size
        let view = UITextView(frame: CGRect(origin: CGPoint.zero, size: size), textContainer: container)
        view.isEditable = false
        view.isSelectable = false
        view.isScrollEnabled = false
        view.isUserInteractionEnabled = false
        view.contentInsetAdjustmentBehavior = .never
        view.dataDetectorTypes = []
        view.backgroundColor = UIColor.clear
        view.isOpaque = false
        view.textContainerInset = UIEdgeInsets.zero
        container.lineFragmentPadding = 0
        container.widthTracksTextView = false
        container.heightTracksTextView = false
        // The container was measured at this size. If UIKit changed it, put it back so the page stays the same.
        if container.size != expected { container.size = expected }
        // The SwiftUI wrapper is the one accessibility element (page text, custom actions).
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        // Nothing to update: the view is made for one page, and a different page is a different view.
    }

    /// The page has a fixed size. The text view never decides its own.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        size
    }

    /// Keeps the window (text storage, layout manager, containers) alive as long as the text view lives:
    /// a text view does not retain the storage that its container's layout manager works on.
    final class Coordinator {
        let window: TypesetWindow
        init(window: TypesetWindow) { self.window = window }
    }
}

/// A steady block of the theme's "speak" colour behind the word being read, over a softer band (the theme's
/// `sentenceBand`, the speak colour at about 40% over the page) behind the whole sentence being read
/// (CONTRACT-R4 section 3; which of the two is drawn follows `HighlightMode`). Drawn by SwiftUI in the page's
/// coordinates, under the transparent text view, so marking never touches the text layout. Steady: nothing animates.
struct SpeechMarkerLayer: View {
    let rects: [CGRect]
    var bandRects: [CGRect] = []
    let theme: Theme
    let columnWidth: CGFloat
    let pageHeight: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(bandRects.enumerated()), id: \.offset) { _, rect in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color(hex: theme.sentenceBand))
                    .frame(width: max(0, rect.width), height: max(0, rect.height))
                    .offset(x: rect.minX, y: rect.minY)
            }
            ForEach(Array(rects.enumerated()), id: \.offset) { _, rect in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(theme.speakColor)
                    .frame(width: max(0, rect.width), height: max(0, rect.height))
                    .offset(x: rect.minX, y: rect.minY)
            }
        }
        .frame(width: columnWidth, height: pageHeight, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
