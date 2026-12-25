// ReadingSurface.swift
// The line between the reader and the way the text is laid out. The view model knows the text by word numbers: which words
// are on show, which word is saved, which word is spoken. Everything that knows pages, lines, tiles or TextKit is behind this
// protocol, once as pages (`PagedSurface`) and once as one long text (`ScrollSurface`).

import Foundation
import DRCore

/// What a layout depends on. Nothing else may move a line: colours of the page, the veil over pictures and the reading guide
/// are drawn over a finished layout.
struct SurfaceInputs: Equatable {
    /// The style as it is really drawn (comfort extra, the floor for accents and bold word starts included).
    var style: ReaderStyle
    /// The ink, which is part of the laid-out text.
    var textColor: UInt32
    var cpl: Int
    var showPictures: Bool
    /// Height kept under a picture for its caption.
    var captionRoom: CGFloat
    /// The room for text, without the side margins and the space above and below.
    var available: CGSize
}

/// Where the person is, in word numbers.
struct ReadingPlace: Equatable {
    /// The word that is saved and that stays at the top when the layout changes. Usually the first word on show.
    var firstWord: Int
    /// The words on show, whole lines only.
    var visible: Range<Int>
    /// The words of the line the reading guide is on.
    var line: Range<Int>
    /// Share of the text that ends on or before what is on show, 0...100.
    var percent: Int
}

/// What a step did.
enum SurfaceMove: Equatable {
    /// The beginning or the end of the text. Nothing changed.
    case stayed
    /// Only the reading guide moved.
    case line
    /// Other words are on show.
    case turned
}

/// How to bring a word on show.
enum ShowRule: Equatable {
    /// The word opens the page, or lies on the top line.
    case atTop
    /// Move only when the word is not on show yet, and keep the borders of the pages where they are.
    case ifNeeded
}

/// What lies under a finger.
enum SurfaceHit: Equatable {
    case word(Int)
    case picture(Int)
}

@MainActor
protocol ReadingSurface: AnyObject {
    /// nil before the first layout, and for a text without words.
    var place: ReadingPlace? { get }

    /// A finger is on the text or it still rolls. The app never moves the text then.
    var isMoving: Bool { get }

    /// Lays the text out with `word` at the top. The reading guide goes to the line that holds `guide` when that line is on
    /// show, else to the first line.
    func layOut(_ text: ReadingText, inputs: SurfaceInputs, keeping word: Int, guide: Int?)

    /// One page or one screen on, or back.
    func forward() -> SurfaceMove
    func back() -> SurfaceMove

    /// Moves the reading guide one line down (1) or up (-1), and the text with it when that line is not on show.
    func stepLine(_ delta: Int) -> SurfaceMove

    /// Brings `word` on show. Returns true when other words are on show afterwards.
    @discardableResult
    func show(_ word: Int, _ rule: ShowRule) -> Bool

    /// The words of the line that holds `word`, empty when that line is not laid out.
    func line(of word: Int) -> Range<Int>

    /// Marks the word and the sentence being read aloud, nil for none.
    func mark(word: Int?, sentence: Range<Int>?)

    /// Stops a text that still rolls and takes its place, before the app or the reader is left.
    func settle()
}
