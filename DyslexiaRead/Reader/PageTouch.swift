// PageTouch.swift
// How a finger reaches the page, and how a point on the page becomes a word.
//
// `PageTouchSurface` is ONE transparent UIKit view that covers the whole page area (the margins too), above the
// page text. It replaces the two SwiftUI tap zones, because a SwiftUI view above a text view takes every touch and
// the long press could never reach the text. It reads two gestures:
//   - a tap: the right 70% turns the page forward, the left 30% turns it back (`PageTapZone`);
//   - a press and hold of 0.35 s (`UILongPressGestureRecognizer`): "hear this word", or what a picture shows. The press is reported once, at
//     the moment it begins. Nothing follows the finger afterwards: no drag, no pan, no continuous tracking.
// The tap waits for the long press to fail (`require(toFail:)`). A long press fails the moment the finger lifts
// before 0.35 s, so a tap is turned into a page turn at touch-up.
//
// Double-tap a paragraph (CONTRACT-R4 section 3): listen from the start of the tapped sentence. There is NO second
// UITapGestureRecognizer with `require(toFail:)`: that would hold back EVERY single tap for the system's multi-tap
// timeout (about a third of a second, not settable) and every page turn would lag. Instead (`DoubleTapRule`):
//   - a tap that is NOT on a word (margins, blank space, the gap between paragraphs) turns the page at once;
//   - a tap ON a word waits 0.25 s after the finger lifts. If a finger comes DOWN again within that time and 30 pt
//     (measured like iOS does: first lift to second touch-down, seen in `touchesBegan`), the page does not turn; when
//     that second tap ends it is a double-tap: listen from the sentence. If the second touch never ends as a tap (it
//     becomes a press and hold, or is cancelled) a 0.5 s safety timer turns the page after all, unless a press began.
//     Otherwise the page turns when the 0.25 s are up (or at once, when a second tap lands elsewhere, and that second
//     tap is then handled on its own).
// So page turns from the text area are delayed by at most 0.25 s, and from the margins not at all.
//
// `TypesetWindow.word(atColumnPoint:page:)` maps a point of the page to a character with the layout manager
// (glyph under the point, then its character), to a word with `RenderedText.wordRanges`, and only accepts it when the
// point is really on or next to that word (the layout manager answers with the nearest glyph even in blank space,
// such as the gap between paragraphs or the area below the last line). The line is picked from the ruler bands, not
// from TextKit's line fragments, because the extra line height sits above the glyphs and a finger that lands a little
// low on a word would otherwise be matched to the line below.
//
// The same view is the page for VoiceOver: one element with the text of the page, its headings and its pictures. When
// VoiceOver has read it to the end it asks for the next page (`.causesPageTurn`), so a text can be heard without a touch.
//
// App-target code: written for the iOS 17 SDK, unverified until macOS CI.

import SwiftUI
import UIKit
import DRCore

// MARK: - The touch surface

struct PageTouchSurface: UIViewRepresentable {
    /// How long a press must last to count as press and hold (CONTRACT-R3 section 4).
    static let pressDuration: TimeInterval = 0.35

    /// A tap landed in this zone.
    let onTurn: (PageTapZone) -> Void
    /// A press and hold began at this point of the surface (in the surface's coordinates), which has this size.
    let onPress: (CGPoint, CGSize) -> Void
    /// True when a point of the surface (of this size) is on a word, so a tap there may become a double-tap.
    var isOnWord: (CGPoint, CGSize) -> Bool = { _, _ in false }
    /// A double-tap at this point (the first tap's) of the surface, which has this size.
    var onDoubleTap: (CGPoint, CGSize) -> Void = { _, _ in }
    let spoken: PageSpeech

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PageTouchView {
        let view = PageTouchView(frame: CGRect.zero)
        view.onTouchDown = { [weak coordinator = context.coordinator] point in coordinator?.touchDown(at: point) }
        view.backgroundColor = UIColor.clear
        view.isOpaque = false
        view.isMultipleTouchEnabled = false
        view.isAccessibilityElement = true
        view.speech = spoken

        let press = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pressed(_:)))
        press.minimumPressDuration = Self.pressDuration
        press.allowableMovement = 10
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.require(toFail: press)
        view.addGestureRecognizer(press)
        view.addGestureRecognizer(tap)

        context.coordinator.onTurn = onTurn
        context.coordinator.onPress = onPress
        context.coordinator.isOnWord = isOnWord
        context.coordinator.onDoubleTap = onDoubleTap
        return view
    }

    func updateUIView(_ view: PageTouchView, context: Context) {
        context.coordinator.onTurn = onTurn
        context.coordinator.onPress = onPress
        context.coordinator.isOnWord = isOnWord
        context.coordinator.onDoubleTap = onDoubleTap
        view.speech = spoken
    }

    static func dismantleUIView(_ view: PageTouchView, coordinator: Coordinator) {
        // A tap still waiting for a possible second tap belongs to a page that is going away: drop it.
        coordinator.cancelPending()
    }

    @MainActor
    final class Coordinator: NSObject {
        var onTurn: (PageTapZone) -> Void = { _ in }
        var onPress: (CGPoint, CGSize) -> Void = { _, _ in }
        var isOnWord: (CGPoint, CGSize) -> Bool = { _, _ in false }
        var onDoubleTap: (CGPoint, CGSize) -> Void = { _, _ in }

        /// Safety: a second touch that came down in time but never ends as a tap turns the page after this long.
        static let secondTouchTimeout: TimeInterval = 0.5

        /// A tap on a word that waits up to `DoubleTapRule.interval` for a second touch.
        private struct Pending {
            var point: CGPoint
            var size: CGSize
            /// When the first tap's finger lifted.
            var time: TimeInterval
            var zone: PageTapZone
            var work: DispatchWorkItem
            /// A second finger came down in time and close by: the next tap that ends is the double-tap.
            var secondDown = false
        }
        private var pending: Pending?

        /// A finger came down on the surface (from `PageTouchView.touchesBegan`, before any recogniser decides).
        func touchDown(at point: CGPoint) {
            guard var first = pending, !first.secondDown else { return }
            let now = ProcessInfo.processInfo.systemUptime
            guard DoubleTapRule.isSecondTap(firstAt: first.time, first.point, secondAt: now, point) else { return }
            // Hold the page turn until this touch ends (a double-tap) or the safety timer gives up.
            first.work.cancel()
            let zone = first.zone
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.pending != nil else { return }
                    self.pending = nil
                    self.onTurn(zone)
                }
            }
            first.work = work
            first.secondDown = true
            pending = first
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.secondTouchTimeout, execute: work)
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended, let view = gesture.view else { return }
            let point = gesture.location(in: view)
            let size = view.bounds.size
            let now = ProcessInfo.processInfo.systemUptime
            let zone = PageTapZone.zone(x: Double(point.x), width: Double(size.width))

            if let first = pending {
                first.work.cancel()
                pending = nil
                if first.secondDown {
                    onDoubleTap(first.point, first.size)
                    return
                }
                // The second finger came down too late or too far away: the first tap was a page turn after all.
                // Turn now, then treat this tap on its own.
                onTurn(first.zone)
            }

            guard isOnWord(point, size) else {
                onTurn(zone)
                return
            }
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, let waiting = self.pending else { return }
                    self.pending = nil
                    self.onTurn(waiting.zone)
                }
            }
            pending = Pending(point: point, size: size, time: now, zone: zone, work: work)
            DispatchQueue.main.asyncAfter(deadline: .now() + DoubleTapRule.interval, execute: work)
        }

        @objc func pressed(_ gesture: UILongPressGestureRecognizer) {
            // Only the moment the press begins counts. Later states (the finger moving or lifting) are ignored.
            guard gesture.state == .began, let view = gesture.view else { return }
            // A press is never the second half of a double-tap: a waiting tap is dropped (no page turn under a press).
            cancelPending()
            onPress(gesture.location(in: view), view.bounds.size)
        }

        func cancelPending() {
            pending?.work.cancel()
            pending = nil
        }
    }
}

// MARK: - From a point to a word

extension TypesetWindow {

    /// The token of global word `word` as `TextModel` made it (punctuation and all), or nil when the word is not in
    /// this window.
    func token(forWord word: Int) -> String? {
        let i = word - rendered.firstWord
        guard rendered.wordRanges.indices.contains(i) else { return nil }
        let range = rendered.wordRanges[i]
        let text = rendered.string as NSString
        guard range.lowerBound >= 0, range.upperBound <= text.length else { return nil }
        return text.substring(with: NSRange(location: range.lowerBound, length: range.upperBound - range.lowerBound))
    }

    /// What lies under `pressed` on page `index`: a picture's whole room counts, a word only when the finger is on it.
    func hit(atColumnPoint pressed: CGPoint, page index: Int, in text: ReadingText) -> SurfaceHit? {
        guard pages.indices.contains(index) else { return nil }
        let lines = pages[index].lines
        if let i = WordHit.lineIndex(atY: Double(pressed.y), lines: lines), text.isPicture(lines[i].firstWord) {
            return pressed.x >= 0 && pressed.x <= columnWidth ? .picture(lines[i].firstWord) : nil
        }
        return word(atColumnPoint: pressed, page: index).flatMap { word in
            token(forWord: word) == TextModel.pictureWord ? nil : .word(word)
        }
    }

    /// `words` as VoiceOver says them: paragraphs on lines of their own, headings marked with their level, and what a picture
    /// shows in the picture's place.
    func spoken(_ words: Range<Int>, in text: ReadingText) -> NSAttributedString {
        let out = NSMutableAttributedString()
        var at = words.lowerBound
        while at < words.upperBound, let b = text.blockIndex(of: at) {
            let block = text.blocks[b]
            let end = min(words.upperBound, block.start + block.words.count)
            var line = PictureText.run(at..<end, in: text)?.text ?? ""
            if let picture = text.picture(at) { line = PictureSpeech.label(picture) }
            if !line.isEmpty {
                if out.length > 0 { out.append(NSAttributedString(string: "\n")) }
                var look: [NSAttributedString.Key: Any] = [:]
                if block.heading { look[.accessibilityTextHeadingLevel] = NSNumber(value: min(max(1, block.level), 6)) }
                out.append(NSAttributedString(string: line, attributes: look))
            }
            at = end
        }
        return out
    }

    /// Global index of the word under `pressed` on page `index`, or nil when the press is not on a word.
    /// `pressed` is in the text column's coordinates: the top left of the page's text is (0, 0), which is also the
    /// coordinate space of the line boxes and `markerRects`.
    func word(atColumnPoint pressed: CGPoint, page index: Int) -> Int? {
        guard pages.indices.contains(index), let container = container(forPage: index) else { return nil }
        let glyphs = manager.glyphRange(for: container)
        guard glyphs.length > 0 else { return nil }

        // First the line, from the ruler bands: they sit centred on each line's glyphs, so a finger that lands a little
        // under a word is still on that word's line. (TextKit's own line fragments carry the extra line height above
        // the glyphs, so the same finger would be inside the line below.) Between paragraphs, above the first line or
        // below the last, there is no band and so no word. From here on the press is at the middle of its band.
        let lines = pages[index].lines
        guard let band = WordHit.lineIndex(atY: Double(pressed.y), lines: lines) else { return nil }
        let point = CGPoint(x: pressed.x, y: CGFloat(WordHit.bandMiddle(lines[band])))

        // The glyph under the point (the nearest one when the point is in blank space), then its character.
        var fraction: CGFloat = 0
        let glyph = manager.glyphIndex(for: point, in: container, fractionOfDistanceThroughGlyph: &fraction)
        guard glyph >= glyphs.location, glyph < NSMaxRange(glyphs) else { return nil }
        let offset = manager.characterIndexForGlyph(at: glyph)

        // The character must be inside a word (or on the space between two words, then the nearer word).
        let text = rendered.string as NSString
        let local = WordHit.wordIndex(
            atOffset: offset, fraction: Double(fraction), ranges: rendered.wordRanges,
            isSpace: { $0 >= 0 && $0 < text.length && text.character(at: $0) == 0x20 })
        guard let local else { return nil }
        let word = rendered.firstWord + local
        guard pages[index].words.contains(word) else { return nil }

        // And the finger must be on or next to the word as it is drawn (sideways as pressed, at the line's height),
        // not far away in empty space.
        let boxes = markerRects(word: word, page: index)
        guard boxes.contains(where: { WordHit.isNear(point, box: $0) }) else { return nil }
        return word
    }
}

// MARK: - The view

/// What VoiceOver needs from the page.
struct PageSpeech {
    let label: NSAttributedString
    /// Empty when the actions are not offered.
    var actions: [(name: String, run: @MainActor () -> Void)] = []
    var hint = ""
    /// The next or the previous page. False when there is none.
    let turn: @MainActor (Bool) -> Bool
}

enum PictureSpeech {
    /// What a picture shows, or just that it is one.
    static func label(_ picture: DocumentPicture) -> String {
        let words = PictureText.description(picture)
        return words.isEmpty ? String(localized: "Picture") : words
    }
}

/// The touch surface's view. It reports every finger that comes down (before the gesture recognisers decide), so the
/// double-tap window can be measured from the first lift to the second touch-down, as iOS measures its own.
final class PageTouchView: UIView {
    var onTouchDown: (@MainActor (CGPoint) -> Void)?

    var speech: PageSpeech? {
        didSet {
            guard let speech else { return }
            if oldValue?.label != speech.label { accessibilityAttributedLabel = speech.label }
            accessibilityHint = speech.hint
            accessibilityTraits = [.staticText, .causesPageTurn]
            accessibilityCustomActions = speech.actions.map { action in
                UIAccessibilityCustomAction(name: action.name) { _ in
                    MainActor.assumeIsolated { action.run() }
                    return true
                }
            }
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first {
            onTouchDown?(touch.location(in: self))
        }
        super.touchesBegan(touches, with: event)
    }

    /// A double tap with VoiceOver would otherwise become a tap in the middle of the page.
    override func accessibilityActivate() -> Bool {
        speech?.turn(true) ?? false
    }

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        guard let speech else { return false }
        switch direction {
        // Left and right name the way the fingers go, as on a paper page.
        case .next, .left, .down: return speech.turn(true)
        case .previous, .right, .up: return speech.turn(false)
        @unknown default: return false
        }
    }
}
