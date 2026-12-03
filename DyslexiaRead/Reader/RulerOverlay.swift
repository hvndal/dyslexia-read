// RulerOverlay.swift
// Draws the reading ruler from DRCore's `Ruler.boxes`. Two layers share the page's coordinates:
//   behind the text: the grey bar (the text is drawn over it)
//   above the text:  shade, underline and the dimmed lines of the gentle focus mode
// Everything is static. The boxes only change when the reader steps the ruler by a tap, a key or a
// VoiceOver action. Neither layer takes touches or shows up in VoiceOver.
//
// App-target code: written for the iOS 17 SDK, unverified until macOS CI.

import SwiftUI
import DRCore

/// Which side of the text a layer sits on.
enum RulerLayerSide {
    case behindText
    case aboveText
}

struct RulerLayer: View {
    let boxes: [RulerBox]
    let side: RulerLayerSide
    /// Width of the text column.
    let columnWidth: CGFloat
    /// Height of the page.
    let pageHeight: CGFloat

    /// Bands reach a little past the text on both sides, so letters at the edge do not touch the band's end.
    static let bleed: CGFloat = 8

    private var visible: [RulerBox] {
        boxes.filter { side == .behindText ? $0.behindText : !$0.behindText }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(visible.enumerated()), id: \.offset) { _, box in
                Rectangle()
                    .fill(Color(hex: box.color))
                    .opacity(box.alpha)
                    .frame(width: columnWidth + 2 * Self.bleed, height: max(0, CGFloat(box.height)))
                    .offset(x: -Self.bleed, y: CGFloat(box.top))
            }
        }
        .frame(width: columnWidth, height: pageHeight, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
