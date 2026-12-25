// PagedSurface.swift
// The text as pages: the way version 1.1 showed it. A window of at most `TextModel.windowSize` words is cut into pages, and a
// page turn shows another page of the window or lays out the next one. Page changes are instant: state is swapped, nothing is
// animated. What a step does is decided by `ReaderCursor` and `PageMath`; this class applies it and talks to TextKit.

import Foundation
import Observation
import UIKit
import DRCore

/// The page on show, ready for `PageTextView`.
struct PageDisplay {
    /// Changes for every page shown and every new layout. The page's text view has it as its identity, so each page gets a
    /// text view of its own.
    let id: Int
    /// The window the page belongs to. Keeps the text storage alive while the page is on show.
    let window: TypesetWindow
    let pageIndex: Int
}

/// The room of a picture on a page, in page coordinates.
struct PictureSlot: Equatable, Identifiable {
    /// Global number of the picture's mark.
    var word: Int
    var top: CGFloat
    var height: CGFloat
    var id: Int { word }
}

@MainActor
@Observable
final class PagedSurface: ReadingSurface {
    /// The page on show. nil before the first layout and for a text without words.
    private(set) var display: PageDisplay?
    /// Ruler bands of the page on show, in page coordinates.
    private(set) var lines: [LineBox] = []
    /// Pictures of the page on show.
    private(set) var pictures: [PictureSlot] = []
    private(set) var cursor = ReaderCursor.empty
    private(set) var columnWidth: CGFloat = 0
    private(set) var pageHeight: CGFloat = 0
    /// Boxes behind the word being spoken, in page coordinates. Empty when nothing is spoken.
    private(set) var markerRects: [CGRect] = []
    /// Boxes behind the sentence being spoken, in page coordinates. Empty when none is drawn.
    private(set) var bandRects: [CGRect] = []

    @ObservationIgnored private var text = ReadingText(blocks: [])
    @ObservationIgnored private var inputs: SurfaceInputs?
    @ObservationIgnored private var window: TypesetWindow?
    @ObservationIgnored private var serial = 0
    @ObservationIgnored private var markedWord: Int?
    @ObservationIgnored private var markedSentence: Range<Int>?
    /// The sentence `bandRects` was measured for, so it is only measured again when the sentence or the page changes.
    @ObservationIgnored private var measuredSentence: Range<Int>?

    private enum Landing {
        case firstPage, lastPage
        /// The page that holds this word.
        case word(Int)
    }

    /// The ruler line on show, always inside the page.
    var activeLine: Int { Ruler.clampedActive(cursor.activeLine, lineCount: lines.count) }

    private var page: TypesetPage? {
        guard let window, window.pages.indices.contains(cursor.pageIndex) else { return nil }
        return window.pages[cursor.pageIndex]
    }

    // MARK: ReadingSurface

    var isMoving: Bool { false }

    var place: ReadingPlace? {
        guard let page else { return nil }
        return ReadingPlace(firstWord: page.words.lowerBound, visible: page.words,
                            line: ReaderSpeech.lineWords(lines: lines, index: activeLine, pageWords: page.words),
                            percent: PageMath.percent(endWord: page.words.upperBound, total: text.total))
    }

    func layOut(_ text: ReadingText, inputs: SurfaceInputs, keeping word: Int, guide: Int?) {
        self.text = text
        self.inputs = inputs
        let column = ReaderTypesetter.column(style: inputs.style, cpl: inputs.cpl, availableWidth: inputs.available.width)
        columnWidth = CGFloat(column.width)
        pageHeight = max(inputs.available.height, ReaderTypesetter.minimumPageHeight(style: inputs.style))
        loadForward(start: word, landing: .firstPage)
        if let guide, let page, page.words.contains(guide), !lines.isEmpty {
            cursor.activeLine = Ruler.lineIndex(containingWord: guide, lines: lines)
        }
    }

    func forward() -> SurfaceMove {
        guard display != nil else { return .stayed }
        var moved = cursor
        return apply(moved.nextPage(), to: moved)
    }

    func back() -> SurfaceMove {
        guard display != nil else { return .stayed }
        var moved = cursor
        return apply(moved.previousPage(), to: moved)
    }

    func stepLine(_ delta: Int) -> SurfaceMove {
        guard display != nil else { return .stayed }
        var moved = cursor
        return apply(moved.stepLine(delta), to: moved)
    }

    func show(_ word: Int, _ rule: ShowRule) -> Bool {
        guard let window, let page, text.total > 0 else { return false }
        let word = min(max(0, word), text.total - 1)
        switch rule {
        case .atTop:
            if page.words.lowerBound == word { return false }
            loadForward(start: word, landing: .firstPage)
        case .ifNeeded:
            if page.words.contains(word) { return false }
            // Whole windows before and after this one keep the borders of the pages; only a far jump starts a new row of pages.
            let before = PageMath.precedingWindow(before: window.firstWord, windowSize: TextModel.windowSize)
            let after = PageMath.forwardWindow(startingAt: window.endWord, total: text.total, windowSize: TextModel.windowSize)
            if (window.firstWord..<window.endWord).contains(word) {
                land(.word(word))
            } else if before.contains(word) {
                loadBackward(before, landing: .word(word))
            } else if window.endWord < text.total, after.contains(word) {
                loadForward(start: window.endWord, landing: .word(word))
            }
            // The new window may end before the word: its unfinished last page is not kept.
            if self.page?.words.contains(word) != true { loadForward(start: word, landing: .firstPage) }
        }
        return true
    }

    func line(of word: Int) -> Range<Int> {
        guard let page, page.words.contains(word), !lines.isEmpty else { return word..<word }
        return ReaderSpeech.lineWords(lines: lines, index: Ruler.lineIndex(containingWord: word, lines: lines), pageWords: page.words)
    }

    func mark(word: Int?, sentence: Range<Int>?) {
        markedWord = word
        markedSentence = sentence
        drawMarks()
    }

    func settle() {}

    // MARK: Windows

    private func apply(_ outcome: ReaderCursor.Outcome, to moved: ReaderCursor) -> SurfaceMove {
        switch outcome {
        case .stayed:
            return .stayed
        case .moved:
            let turned = moved.pageIndex != cursor.pageIndex
            cursor = moved
            if turned { showPage() }
            return turned ? .turned : .line
        case .loadForward(let start):
            loadForward(start: start, landing: .firstPage)
            return .turned
        case .loadBackward(let range):
            loadBackward(range, landing: .lastPage)
            return .turned
        }
    }

    private func loadForward(start: Int, landing: Landing) {
        let range = PageMath.forwardWindow(startingAt: start, total: text.total, windowSize: TextModel.windowSize)
        install(typeset(range, exactEnd: false), landing: landing)
    }

    private func loadBackward(_ range: Range<Int>, landing: Landing) {
        install(typeset(range, exactEnd: true), landing: landing)
    }

    private func typeset(_ range: Range<Int>, exactEnd: Bool) -> TypesetWindow {
        let style = inputs?.style ?? ReaderStyle(ReaderSettings())
        let ink = UIColor(hex: inputs?.textColor ?? Theme.creamWhite.text)
        let width = Double(columnWidth), height = Double(pageHeight)
        let captionRoom = Double(inputs?.captionRoom ?? 0)
        return ReaderTypesetter.typeset(
            blocks: text.blocks, words: range, total: text.total, exactEnd: exactEnd,
            style: style, textColor: ink, columnWidth: columnWidth, pageHeight: pageHeight,
            pictureRoom: { [text, inputs] word in
                guard inputs?.showPictures == true, let picture = text.picture(word) else { return nil }
                return CGFloat(PictureRoom.height(picture, columnWidth: width, limit: PictureRoom.limit(pageHeight: height),
                                                  captionRoom: captionRoom, ceiling: height - 1))
            })
    }

    private func install(_ new: TypesetWindow, landing: Landing) {
        window = new
        guard !new.pages.isEmpty else {
            display = nil
            lines = []
            pictures = []
            cursor = .empty
            drawMarks()
            return
        }
        cursor = ReaderCursor(total: text.total, windowFirstWord: new.firstWord, windowEndWord: new.endWord,
                              lineCounts: new.pages.map { $0.lines.count }, pageIndex: 0, activeLine: 0)
        land(landing)
    }

    private func land(_ landing: Landing) {
        guard let window else { return }
        switch landing {
        case .firstPage:
            cursor.pageIndex = 0
            cursor.activeLine = 0
        case .lastPage:
            cursor.pageIndex = window.pages.count - 1
            cursor.activeLine = max(0, cursor.lineCount - 1)
        case .word(let word):
            cursor.pageIndex = PageMath.pageIndex(containing: word, firstWords: window.pages.map { $0.words.lowerBound })
            cursor.activeLine = 0
        }
        showPage()
    }

    private func showPage() {
        guard let window, let page else { return }
        serial += 1
        display = PageDisplay(id: serial, window: window, pageIndex: cursor.pageIndex)
        lines = page.lines
        pictures = text.pictureWords.isEmpty ? [] : slots(on: page)
        measuredSentence = nil
        drawMarks()
    }

    // MARK: Marks

    /// The word mark and the sentence band. The band is only measured again when the sentence or the page changes.
    private func drawMarks() {
        guard let window, page != nil else {
            clearMarks()
            return
        }
        let marker = markedWord.map { window.markerRects(word: $0, page: cursor.pageIndex) } ?? []
        if markerRects != marker { markerRects = marker }
        guard let sentence = markedSentence else {
            if !bandRects.isEmpty { bandRects = [] }
            measuredSentence = nil
            return
        }
        if measuredSentence != sentence {
            measuredSentence = sentence
            bandRects = window.bandRects(words: sentence, page: cursor.pageIndex)
        }
    }

    private func clearMarks() {
        if !markerRects.isEmpty { markerRects = [] }
        if !bandRects.isEmpty { bandRects = [] }
        measuredSentence = nil
    }

    // MARK: Touch and VoiceOver

    /// Pictures of the page on show and of the pages beside it.
    func picturesNear() -> [PictureSlot] {
        guard let window, !window.pages.isEmpty else { return [] }
        let from = max(0, cursor.pageIndex - 1), to = min(window.pages.count - 1, cursor.pageIndex + 1)
        return (from...max(from, to)).flatMap { slots(on: window.pages[$0]) }
    }

    private func slots(on page: TypesetPage) -> [PictureSlot] {
        page.lines.filter { text.isPicture($0.firstWord) }.map {
            PictureSlot(word: $0.firstWord, top: CGFloat($0.top), height: CGFloat($0.height))
        }
    }

    /// What lies at a point of the page area, which is `areaSize` big. `topInset` is the space above the page inside it.
    func hit(atAreaPoint point: CGPoint, areaSize: CGSize, topInset: CGFloat) -> SurfaceHit? {
        guard let window, page != nil else { return nil }
        let inColumn = WordHit.columnPoint(areaPoint: point, areaWidth: Double(areaSize.width),
                                           columnWidth: Double(columnWidth), topInset: Double(topInset))
        return window.hit(atColumnPoint: inColumn, page: cursor.pageIndex, in: text)
    }

    /// The page as VoiceOver reads it.
    func spokenPage() -> NSAttributedString {
        guard let window, let page else { return NSAttributedString() }
        return window.spoken(page.words, in: text)
    }
}
