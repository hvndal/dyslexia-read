// VoicePlan.swift
// What the voice says next. The voice works with the whole text and not with a page, so a sentence is never cut because a
// page ends inside it. Foundation and DRCore only.

import Foundation
import DRCore

enum VoiceStep: Equatable {
    /// Say these words in one go.
    case say(Range<Int>)
    /// A picture stands here: describe it, or give it a moment.
    case picture(Int)
    /// The voice came to the place where it should stop: a break, or the end of a chapter.
    case stop
    /// Nothing is left to read.
    case end
}

enum VoicePlan {
    /// How long the voice waits at a picture that nobody could look at while it read.
    static let pictureSeconds = 4.0

    /// What comes at `word`.
    /// - Parameters:
    ///   - stopAt: the voice does not read this word or any after it.
    ///   - screenEnd: for a voice that cannot say which word it speaks: it reads only what is on show, so the text never
    ///     moves on a guess. nil: whole sentences.
    static func next(at word: Int, in text: ReadingText, stopAt: Int? = nil, screenEnd: Int? = nil) -> VoiceStep {
        let word = max(0, word)
        guard word < text.total else { return .end }
        if let stopAt, word >= stopAt { return .stop }
        if text.isPicture(word) { return .picture(word) }
        var end = text.utterance(from: word).upperBound
        if let screenEnd, screenEnd > word { end = screenEnd }
        if let picture = text.pictureWords.first(where: { $0 > word }) { end = min(end, picture) }
        if let stopAt { end = min(end, stopAt) }
        return .say(word..<max(word + 1, min(end, text.total)))
    }

    /// Whether a silent voice stays a moment at `picture`. It does when going on would turn the picture away before anybody
    /// saw it: the picture came on show just now, or the words before it were not on show with it.
    static func waits(at picture: Int, visible: Range<Int>, justShown: Bool, in text: ReadingText) -> Bool {
        guard let next = PictureText.readable(from: picture, forward: true, in: text), !visible.contains(next) else { return false }
        if justShown { return true }
        guard let before = PictureText.readable(from: picture, forward: false, in: text) else { return true }
        return !visible.contains(before)
    }
}
