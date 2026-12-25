// PagedReader.swift
// The text as pages on the screen: the page with its guides and pictures, and one touch surface over the whole area. A tap on
// the right 70% turns forward, on the left 30% back. Press and hold hears a word, a double tap listens from its sentence.
//
// App-target code: written for the iOS 17 SDK.

import SwiftUI
import UIKit
import DRCore

struct PagedReader: View {
    let vm: ReaderViewModel
    let pages: PagedSurface
    let look: ScrollLook
    let inset: CGFloat

    var body: some View {
        if let display = pages.display {
            ZStack(alignment: .top) {
                PageLayers(vm: vm, pages: pages, display: display, look: look)
                    .padding(.top, inset)
                    .accessibilityHidden(true)
                PageTouch(vm: vm, pages: pages, pageID: display.id, inset: inset)
            }
            .onChange(of: display.id, initial: true) { _, _ in vm.loadPictures(of: pages) }
        }
    }
}

/// Everything that is drawn, in the coordinates of the column. Redrawn at every spoken word.
private struct PageLayers: View {
    let vm: ReaderViewModel
    let pages: PagedSurface
    let display: PageDisplay
    let look: ScrollLook

    var body: some View {
        let width = pages.columnWidth
        let height = pages.pageHeight
        let boxes = Ruler.boxes(mode: look.ruler, theme: look.theme, lines: pages.lines, active: pages.activeLine,
                                pageHeight: Double(height), dim: look.dim)
        ZStack(alignment: .topLeading) {
            RulerLayer(boxes: boxes, side: .behindText, columnWidth: width, pageHeight: height)
            SpeechMarkerLayer(rects: pages.markerRects, bandRects: pages.bandRects, theme: look.theme,
                              columnWidth: width, pageHeight: height)
            PageTextView(window: display.window, pageIndex: display.pageIndex)
                .id(display.id)
                .frame(width: width, height: height, alignment: .topLeading)
            RulerLayer(boxes: boxes, side: .aboveText, columnWidth: width, pageHeight: height)
            // Above the dims: a picture is never dimmed.
            ForEach(pages.pictures) { slot in
                if let picture = vm.text.picture(slot.word) {
                    StoredPicture(store: vm.pictures, word: slot.word, picture: picture, theme: look.theme, veiled: look.veiled)
                        .frame(width: width, height: slot.height)
                        .offset(y: slot.top)
                }
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .overlay(alignment: .topLeading) {
            if look.marginGuide {
                Rectangle()
                    .fill(Color(hex: look.marginGuideColor))
                    .frame(width: 1, height: height)
                    .offset(x: -ScrollLook.marginGuideGap)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Touch and VoiceOver. Apart from the drawing, so that a spoken word does not put the page's text together again.
private struct PageTouch: View {
    let vm: ReaderViewModel
    let pages: PagedSurface
    /// Another page is another text for VoiceOver.
    let pageID: Int
    let inset: CGFloat

    var body: some View {
        PageTouchSurface(
            onTurn: { zone in
                switch zone {
                case .previous: vm.previousPage()
                case .next: vm.nextPage()
                }
            },
            onPress: { point, size in
                if let hit = pages.hit(atAreaPoint: point, areaSize: size, topInset: inset) { vm.pressed(hit) }
            },
            isOnWord: { point, size in
                if case .word? = pages.hit(atAreaPoint: point, areaSize: size, topInset: inset) { return true }
                return false
            },
            onDoubleTap: { point, size in
                if case .word(let word)? = pages.hit(atAreaPoint: point, areaSize: size, topInset: inset) {
                    vm.listenFromSentence(word: word)
                }
            },
            spoken: PageSpeech(label: pages.spokenPage(), actions: vm.spokenActions,
                               hint: String(localized: "Use the actions menu to turn the page or move the line."),
                               turn: { next in
                                   if next { vm.nextPage() } else { vm.previousPage() }
                                   return true
                               }))
    }
}
