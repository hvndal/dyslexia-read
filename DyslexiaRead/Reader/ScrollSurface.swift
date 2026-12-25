// ScrollSurface.swift
// The text as one long scroll. All decisions are in `ScrollStrip`; this class puts what it says on the screen and tells it
// what the finger did.
//
// Only the finger scrolls. The app moves the text in one step and never animates it, and never while a finger is on it or it
// rolls. At rest a whole line lies at the top, and a line that is cut at the bottom is covered with the page colour.
//
// App-target code: written for the iOS 17 SDK.

import SwiftUI
import UIKit
import DRCore

/// Colours and guides: everything that changes without moving a line.
struct ScrollLook: Equatable {
    var theme: Theme
    var ruler: RulerMode
    var dim: Double
    /// `PictureView.softens`
    var veiled: Bool
    var marginGuide: Bool

    /// Distance of the margin guide from the column.
    static let marginGuideGap: CGFloat = 12
    var marginGuideColor: UInt32 { Contrast.mix(theme.text, theme.bg, alpha: 0.18) }
}

@MainActor
final class ScrollSurface: NSObject, ReadingSurface, UIScrollViewDelegate {
    let view = ReadingScrollView()
    let pictures: PictureStore

    /// A finger begins to move the text.
    var onFingerDown: () -> Void = {}
    /// The text came to rest. The place it had before the finger came.
    var onRest: (ReadingPlace?) -> Void = { _ in }
    /// The finger pulled on at the very end of the text.
    var onPullPastEnd: () -> Void = {}
    var onPress: (SurfaceHit) -> Void = { _ in }
    var onDoubleTap: (Int) -> Void = { _ in }
    /// VoiceOver asks for the next screen (true) or the one before.
    var onTurn: (Bool) -> Void = { _ in }
    /// A picture comes near and will be drawn in this size.
    var wantsPicture: (Int, CGSize) -> Void = { _, _ in }
    /// VoiceOver actions of every paragraph.
    var actions: [(name: String, run: @MainActor () -> Void)] = []

    private(set) var isMoving = false

    private var text = ReadingText(blocks: [])
    private var cuts: [Range<Int>] = []
    private var inputs: SurfaceInputs?
    private var strip: ScrollStrip?
    private var columnWidth: CGFloat = 0
    private var look: ScrollLook?

    /// The typeset text of every tile that is laid out, by its index.
    private var windows: [Int: TypesetWindow] = [:]
    private var tileViews: [Int: ScrollTileView] = [:]
    private var pictureViews: [Int: UIView & UIContentView] = [:]
    private var elements: [Int: [ParagraphElement]] = [:]

    // From back to front. Each begins at the left edge of the column and has no size of its own.
    private let behind = UIView(), marks = UIView(), words = UIView(), above = UIView(), images = UIView(), covers = UIView()
    private var markedWord: Int?
    private var markedSentence: Range<Int>?

    private var placeBefore: ReadingPlace?
    private var beganAtEnd = false
    private var restCheck: Timer?

    init(pictures: PictureStore) {
        self.pictures = pictures
        super.init()
        view.surface = self
        view.delegate = self
        view.backgroundColor = .clear
        view.showsVerticalScrollIndicator = false
        view.showsHorizontalScrollIndicator = false
        view.bounces = false
        view.scrollsToTop = false
        view.allowsKeyboardScrolling = false
        view.contentInsetAdjustmentBehavior = .never
        view.decelerationRate = .fast
        for layer in [behind, marks, words, above, images, covers] {
            layer.isUserInteractionEnabled = false
            view.addSubview(layer)
        }
        let press = UILongPressGestureRecognizer(target: self, action: #selector(pressed(_:)))
        press.minimumPressDuration = PageTouchSurface.pressDuration
        press.allowableMovement = 10
        view.addGestureRecognizer(press)
        let twice = UITapGestureRecognizer(target: self, action: #selector(tappedTwice(_:)))
        twice.numberOfTapsRequired = 2
        view.addGestureRecognizer(twice)
    }

    // MARK: ReadingSurface

    var place: ReadingPlace? { strip?.place }

    func layOut(_ text: ReadingText, inputs: SurfaceInputs, keeping word: Int, guide: Int?) {
        if self.text !== text {
            self.text = text
            cuts = ReadingTiles.cut(text)
        }
        self.inputs = inputs
        columnWidth = CGFloat(ReaderTypesetter.column(style: inputs.style, cpl: inputs.cpl, availableWidth: inputs.available.width).width)
        stopRolling()
        clear()
        let next = ScrollStrip(text: text, viewport: Double(inputs.available.height), cuts: cuts,
                               layOut: { [weak self] index, words in self?.typeset(index, words) ?? ScrollStrip.Laid(height: 0, lines: []) })
        strip = next
        next.begin(at: word)
        if let guide { next.setGuide(word: guide) }
        view.setNeedsLayout()
        showStrip()
    }

    func forward() -> SurfaceMove { moves { $0.forward() ? .turned : .stayed } }
    func back() -> SurfaceMove { moves { $0.back() ? .turned : .stayed } }
    func stepLine(_ delta: Int) -> SurfaceMove { moves { $0.step(delta) } }

    func show(_ word: Int, _ rule: ShowRule) -> Bool {
        moves { $0.show(word, rule) ? .turned : .stayed } == .turned
    }

    private func moves(_ step: (ScrollStrip) -> SurfaceMove) -> SurfaceMove {
        guard let strip else { return .stayed }
        stopRolling()
        let move = step(strip)
        showStrip()
        return move
    }

    func line(of word: Int) -> Range<Int> { strip?.line(of: word)?.words ?? word..<word }

    func mark(word: Int?, sentence: Range<Int>?) {
        guard word != markedWord || sentence != markedSentence else { return }
        markedWord = word
        markedSentence = sentence
        drawMarks()
    }

    func settle() {
        guard isMoving else { return }
        stopRolling()
        strip?.settleGuide()
        showStrip()
    }

    // MARK: Laying out

    private func typeset(_ index: Int, _ words: Range<Int>) -> ScrollStrip.Laid {
        guard let inputs else { return ScrollStrip.Laid(height: 0, lines: []) }
        let width = Double(columnWidth), captionRoom = Double(inputs.captionRoom), text = text
        let window = ReaderTypesetter.typeset(
            blocks: text.blocks, words: words, total: text.total, exactEnd: true, style: inputs.style,
            textColor: UIColor(hex: inputs.textColor), columnWidth: columnWidth, pageHeight: 1_000_000,
            pictureRoom: { word in
                guard inputs.showPictures, let picture = text.picture(word) else { return nil }
                return CGFloat(PictureRoom.height(picture, columnWidth: width, limit: PictureRoom.limit(columnWidth: width),
                                                  captionRoom: captionRoom))
            })
        windows[index] = window
        guard let page = window.pages.first else { return ScrollStrip.Laid(height: 0, lines: []) }
        // A paragraph that is cut between two tiles goes on without a gap.
        let begins = text.blockIndex(of: words.upperBound).map { text.blocks[$0].start == words.upperBound } ?? false
        let height = CGFloat(page.bottom) + (begins ? window.lastParagraphGap : 0)
        // Whole pixels, or the letters of the next tile would look softer.
        let scale = max(1, view.traitCollection.displayScale)
        return ScrollStrip.Laid(height: Double((height * scale).rounded(.up) / scale), lines: page.lines)
    }

    private func clear() {
        windows = [:]
        elements = [:]
        tileViews.values.forEach { $0.removeFromSuperview() }
        tileViews = [:]
        pictureViews.values.forEach { $0.removeFromSuperview() }
        pictureViews = [:]
        for layer in [behind, marks, above, covers] { layer.subviews.forEach { $0.removeFromSuperview() } }
    }

    // MARK: On the screen

    /// The app moved the text, or it was laid out: everything is put where the strip says, in one step.
    private func showStrip() {
        guard let strip else { return }
        let by = strip.recentre()
        strip.coverScreen()
        showTiles()
        updateLimits()
        let y = CGFloat(strip.offset)
        if by != 0 || view.contentOffset.y != y { view.setContentOffset(CGPoint(x: 0, y: y), animated: false) }
        drawMarks()
        drawRest()
    }

    /// Tiles, slices and pictures near the screen.
    private func showTiles() {
        guard let strip else { return }
        let alive = Set(strip.tiles.map(\.index))
        for index in windows.keys where !alive.contains(index) {
            windows[index] = nil
            elements[index] = nil
            tileViews.removeValue(forKey: index)?.removeFromSuperview()
        }
        let near = CGFloat(strip.offset - strip.viewport)...CGFloat(strip.offset + 2 * strip.viewport)
        for tile in strip.tiles {
            guard let window = windows[tile.index] else { continue }
            let tileView = tileViews[tile.index] ?? {
                let made = ScrollTileView(text: window, height: CGFloat(tile.height), sliceHeight: CGFloat(strip.viewport))
                words.addSubview(made)
                tileViews[tile.index] = made
                return made
            }()
            let top = CGFloat(tile.top)
            if tileView.frame.minY != top { tileView.frame.origin.y = top }
            tileView.show((near.lowerBound - top)...(near.upperBound - top))
        }
        showPictures(near)
    }

    private func showPictures(_ near: ClosedRange<CGFloat>) {
        guard let strip, let look, !text.pictureWords.isEmpty else { return }
        let lines = strip.lines.filter { $0.isPicture && CGFloat($0.bottom) > near.lowerBound && CGFloat($0.top) < near.upperBound }
        let wanted = Set(lines.map { $0.words.upperBound - 1 })
        for (word, old) in pictureViews where !wanted.contains(word) {
            old.removeFromSuperview()
            pictureViews[word] = nil
        }
        pictures.keep(only: wanted)
        for line in lines {
            // Words of a hidden picture may come before it in its line.
            guard let word = line.words.last(where: { text.isPicture($0) }), let picture = text.picture(word) else { continue }
            let frame = CGRect(x: 0, y: CGFloat(line.top), width: columnWidth, height: CGFloat(line.bottom - line.top))
            let made = pictureViews[word] ?? {
                let made = Self.content(word, picture, look, pictures).makeContentView()
                made.backgroundColor = .clear
                images.addSubview(made)
                pictureViews[word] = made
                wantsPicture(word, frame.size)
                return made
            }()
            if made.frame != frame { made.frame = frame }
        }
    }

    private static func content(_ word: Int, _ picture: DocumentPicture, _ look: ScrollLook, _ store: PictureStore) -> any UIContentConfiguration {
        UIHostingConfiguration {
            StoredPicture(store: store, word: word, picture: picture, theme: look.theme, veiled: look.veiled)
        }
        .margins(.all, 0)
    }

    /// The sheet is far higher than the text. The beginning and the end become its edges as soon as they are laid out.
    private func updateLimits() {
        guard let strip else { return }
        let top = strip.lowest.map { -CGFloat($0) } ?? 0
        if view.contentInset.top != top { view.contentInset = UIEdgeInsets(top: top, left: 0, bottom: 0, right: 0) }
        let height = strip.highest.map { CGFloat($0 + strip.viewport) } ?? CGFloat(2 * ScrollStrip.middle)
        let size = CGSize(width: view.bounds.width, height: height)
        if view.contentSize != size { view.contentSize = size }
    }

    /// The view got its size, or another one.
    fileprivate func placeColumn() {
        let x = ((view.bounds.width - columnWidth) / 2).rounded(.down)
        for layer in [behind, marks, words, above, images, covers] where layer.frame.origin.x != x { layer.frame.origin = CGPoint(x: x, y: 0) }
        guard let strip, !isMoving else { return }
        updateLimits()
        // A view without a size cannot hold an offset yet.
        let y = CGFloat(strip.offset)
        if abs(view.contentOffset.y - y) > 0.6 { view.setContentOffset(CGPoint(x: 0, y: y), animated: false) }
    }

    func paint(_ next: ScrollLook) {
        guard next != look else { return }
        look = next
        for (word, old) in pictureViews {
            if let picture = text.picture(word) { old.configuration = Self.content(word, picture, next, pictures) }
        }
        showTiles()
        drawMarks()
        if !isMoving { drawRest() }
    }

    /// The reading guide, and the covers over cut lines. Only drawn at rest.
    private func drawRest() {
        for layer in [behind, above, covers] { layer.subviews.forEach { $0.removeFromSuperview() } }
        guard let strip, let look else { return }
        if let guide = strip.guide {
            // A few screens are enough: nobody scrolls further without coming to rest.
            let base = strip.offset - 3 * strip.viewport
            let line = LineBox(top: guide.top - base, height: guide.bottom - guide.top, firstWord: guide.words.lowerBound)
            let boxes = Ruler.boxes(mode: look.ruler, theme: look.theme, lines: [line], active: 0,
                                    pageHeight: 7 * strip.viewport, dim: look.dim)
            for box in boxes {
                add(CGRect(x: -RulerLayer.bleed, y: CGFloat(base + box.top), width: columnWidth + 2 * RulerLayer.bleed,
                           height: max(0, CGFloat(box.height))),
                    color: UIColor(hex: box.color).withAlphaComponent(CGFloat(box.alpha)), to: box.behindText ? behind : above)
            }
        }
        if look.marginGuide, let first = strip.tiles.first, let last = strip.tiles.last {
            add(CGRect(x: -ScrollLook.marginGuideGap, y: CGFloat(first.top), width: 1, height: CGFloat(last.bottom - first.top)),
                color: UIColor(hex: look.marginGuideColor), to: behind)
        }
        let cut = strip.cutLines
        for range in [cut.top, cut.bottom].compactMap({ $0 }) {
            add(CGRect(x: -RulerLayer.bleed - 4, y: CGFloat(range.lowerBound), width: columnWidth + 2 * RulerLayer.bleed + 8,
                       height: CGFloat(range.upperBound - range.lowerBound)), color: look.theme.uiBg, to: covers)
        }
    }

    private func drawMarks() {
        marks.subviews.forEach { $0.removeFromSuperview() }
        guard let strip, let look else { return }
        func draw(_ range: Range<Int>, band: Bool) {
            for tile in strip.tiles {
                guard let window = windows[tile.index], tile.words.overlaps(range) else { continue }
                let part = range.clamped(to: tile.words)
                let rects = band ? window.bandRects(words: part, page: 0) : window.markerRects(word: part.lowerBound, page: 0)
                for rect in rects {
                    add(rect.offsetBy(dx: 0, dy: CGFloat(tile.top)), color: band ? UIColor(hex: look.theme.sentenceBand) : UIColor(hex: look.theme.speak),
                        to: marks, radius: 3)
                }
            }
        }
        if let markedSentence { draw(markedSentence, band: true) }
        if let markedWord { draw(markedWord..<(markedWord + 1), band: false) }
    }

    private func add(_ frame: CGRect, color: UIColor, to layer: UIView, radius: CGFloat = 0) {
        let box = UIView(frame: frame)
        box.backgroundColor = color
        box.layer.cornerRadius = radius
        layer.addSubview(box)
    }

    // MARK: The finger

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        if !isMoving { placeBefore = place }
        isMoving = true
        beganAtEnd = strip.flatMap { s in s.highest.map { s.offset >= $0 - 1 } } ?? false
        covers.subviews.forEach { $0.removeFromSuperview() }
        onFingerDown()
        watchForRest()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard isMoving, let strip else { return }
        strip.scrolled(to: Double(view.contentOffset.y))
        // Nothing above moves what is on the screen, so this is safe under the finger.
        strip.coverScreen()
        strip.trim()
        showTiles()
        updateLimits()
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                   targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard let strip else { return }
        let y = strip.rest(near: Double(targetContentOffset.pointee.y), from: Double(view.contentOffset.y))
        showTiles()
        updateLimits()
        targetContentOffset.pointee.y = CGFloat(y)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        let pulled = beganAtEnd && view.panGestureRecognizer.translation(in: view).y < -80
        if !decelerate { rests() }
        if pulled { onPullPastEnd() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { rests() }

    /// A finger that stops a rolling text and lifts again ends in none of the calls above.
    private func watchForRest() {
        restCheck?.invalidate()
        let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                // The text was closed while it rolled.
                guard let self else { return timer.invalidate() }
                guard self.isMoving, !self.view.isTracking, !self.view.isDragging, !self.view.isDecelerating else { return }
                self.rests()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        restCheck = timer
    }

    private func rests() {
        guard isMoving else { return }
        restCheck?.invalidate()
        restCheck = nil
        isMoving = false
        strip?.settleGuide()
        showStrip()
        onRest(placeBefore)
    }

    private func stopRolling() {
        guard isMoving else { return }
        restCheck?.invalidate()
        restCheck = nil
        strip?.scrolled(to: Double(view.contentOffset.y))
        isMoving = false
        view.setContentOffset(view.contentOffset, animated: false)
    }

    private func hit(_ gesture: UIGestureRecognizer) -> SurfaceHit? {
        let point = gesture.location(in: words)
        guard let tile = strip?.tiles.first(where: { point.y >= CGFloat($0.top) && point.y < CGFloat($0.bottom) }) else { return nil }
        return windows[tile.index]?.hit(atColumnPoint: CGPoint(x: point.x, y: point.y - CGFloat(tile.top)), page: 0, in: text)
    }

    @objc private func pressed(_ gesture: UILongPressGestureRecognizer) {
        if gesture.state == .began, !isMoving, let hit = hit(gesture) { onPress(hit) }
    }

    @objc private func tappedTwice(_ gesture: UITapGestureRecognizer) {
        if gesture.state == .ended, !isMoving, case .word(let word)? = hit(gesture) { onDoubleTap(word) }
    }

    // MARK: VoiceOver

    /// One element for each paragraph and picture that is laid out.
    fileprivate var spokenElements: [Any] {
        guard let strip else { return [] }
        let x = words.frame.minX
        return strip.tiles.flatMap { tile -> [ParagraphElement] in
            let all = elements[tile.index] ?? makeElements(tile)
            elements[tile.index] = all
            for e in all { e.accessibilityFrameInContainerSpace = e.box.offsetBy(dx: x, dy: CGFloat(tile.top)) }
            return all
        }
    }

    private func makeElements(_ tile: ScrollStrip.Tile) -> [ParagraphElement] {
        guard let window = windows[tile.index] else { return [] }
        var out: [ParagraphElement] = []
        var at = tile.words.lowerBound
        while at < tile.words.upperBound, let b = text.blockIndex(of: at) {
            let block = text.blocks[b]
            let part = at..<min(tile.words.upperBound, block.start + block.words.count)
            at = part.upperBound
            let isPicture = text.isPicture(part.lowerBound)
            let lines = tile.lines.filter { part.contains($0.firstWord) }
            guard let first = lines.first, let last = lines.last, !isPicture || inputs?.showPictures == true else { continue }
            let element = ParagraphElement(accessibilityContainer: view)
            element.word = part.lowerBound
            element.box = CGRect(x: 0, y: first.top, width: Double(columnWidth), height: last.top + last.height - first.top)
            element.accessibilityAttributedLabel = window.spoken(part, in: text)
            element.accessibilityTraits = isPicture ? .image : block.heading ? [.staticText, .header] : .staticText
            element.accessibilityCustomActions = actions.map { action in
                UIAccessibilityCustomAction(name: action.name) { _ in
                    MainActor.assumeIsolated { action.run() }
                    return true
                }
            }
            element.surface = self
            out.append(element)
        }
        return out
    }

    /// VoiceOver went on to a paragraph that is not on show.
    fileprivate func focused(_ word: Int, box: CGRect) {
        guard !isMoving, let strip, let tile = strip.tiles.first(where: { $0.words.contains(word) }) else { return }
        let top = Double(box.minY) + tile.top, bottom = Double(box.maxY) + tile.top
        guard bottom > strip.offset + strip.viewport || top < strip.offset - 1, top != strip.offset else { return }
        let old = place
        strip.scrolled(to: strip.rest(near: top, from: top))
        strip.settleGuide()
        showStrip()
        onRest(old)
    }
}

/// A picture whose file may still be on its way.
struct StoredPicture: View {
    let store: PictureStore
    let word: Int
    let picture: DocumentPicture
    let theme: Theme
    let veiled: Bool

    var body: some View {
        PictureView(theme: theme, image: store.image(word), alt: picture.alt, caption: picture.caption, veiled: veiled)
    }
}

final class ParagraphElement: UIAccessibilityElement {
    var word = 0
    /// In the tile.
    var box = CGRect.zero
    weak var surface: ScrollSurface?

    override func accessibilityElementDidBecomeFocused() {
        MainActor.assumeIsolated { surface?.focused(word, box: box) }
    }
}

final class ReadingScrollView: UIScrollView {
    weak var surface: ScrollSurface?

    override func layoutSubviews() {
        super.layoutSubviews()
        surface?.placeColumn()
    }

    override var accessibilityElements: [Any]? {
        get { surface?.spokenElements }
        set {}
    }

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        guard let surface else { return false }
        switch direction {
        case .down, .next: surface.onTurn(true)
        case .up, .previous: surface.onTurn(false)
        default: return false
        }
        return true
    }
}

/// Puts the surface's scroll view on the screen. The surface keeps the view, so it survives while another view is on show.
struct ScrollReader: UIViewRepresentable {
    let surface: ScrollSurface
    let look: ScrollLook
    /// Space above and below the text.
    let inset: CGFloat
    let viewport: CGFloat

    func makeUIView(context: Context) -> Host {
        let host = Host()
        host.addSubview(surface.view)
        return host
    }

    func updateUIView(_ host: Host, context: Context) {
        host.inset = inset
        host.viewport = viewport
        if surface.view.superview !== host { host.addSubview(surface.view) }
        surface.paint(look)
        host.setNeedsLayout()
    }

    final class Host: UIView {
        var inset: CGFloat = 0
        var viewport: CGFloat = 0

        override func layoutSubviews() {
            super.layoutSubviews()
            let frame = CGRect(x: 0, y: inset, width: bounds.width, height: viewport)
            for scroll in subviews where scroll.frame != frame { scroll.frame = frame }
        }
    }
}
