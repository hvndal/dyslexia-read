// ReaderRules.swift
// Small decisions of the reader that need no text and no screen: what the strip shows, the steps of the speed and sound
// buttons, how long the screen stays on, when a chapter was read to its end. Foundation and DRCore only.

import Foundation
import DRCore

// MARK: - The strip

/// Everything that could be shown in the strip between the page and the bar.
struct ReaderStripState: Equatable {
    var wordCard = false
    /// The session's reading time is up and no voice has to finish its sentence.
    var timeForBreak = false
    /// The person asked for the session's buttons.
    var sessionTools = false
    /// The voice reads something that is not on show.
    var voiceIsAway = false
    var listening = false
    /// The look was changed a moment ago.
    var lookChanged = false
    var recap = false
    var rest = false
    var sleepEnded = false
    var tiredEyes = false
    var wordHint = false
    /// A reading guide is on, so there are lines to step through.
    var guide = false
}

/// The strip shows one thing at a time. First what the person just asked for, then what belongs to the voice, then notes,
/// the quietest last.
enum ReaderStripRule {
    enum Shown: Equatable {
        case wordCard, timeForBreak, sessionTools, backToVoice, listening, putBack, recap, rest, sleepEnded, tiredEyes, wordHint
        case lines, nothing
    }

    static func shown(_ s: ReaderStripState) -> Shown {
        if s.wordCard { return .wordCard }
        if s.timeForBreak { return .timeForBreak }
        if s.sessionTools { return .sessionTools }
        if s.listening { return s.voiceIsAway ? .backToVoice : .listening }
        if s.lookChanged { return .putBack }
        if s.recap { return .recap }
        if s.rest { return .rest }
        if s.sleepEnded { return .sleepEnded }
        if s.tiredEyes { return .tiredEyes }
        if s.wordHint { return .wordHint }
        return s.guide ? .lines : .nothing
    }
}

// MARK: - Buttons that step through values

enum ReaderSteps {
    /// The speeds of the button while listening. Settings has the steps in between.
    static let speeds: [Double] = [0.7, 0.85, 1.0, 1.15, 1.25, 1.5, 1.75, 2.0]

    /// The next speed after `current`, back to the slowest after the last one. Without Plus only the free speeds come up, so
    /// the button never leads into an offer.
    static func speed(after current: Double, isPlus: Bool) -> Double {
        let allowed = speeds.filter { Entitlement.allowedTTSRate($0, isPlus: isPlus) == $0 }
        return allowed.first { $0 > current + 0.001 } ?? allowed.first ?? 1.0
    }

    /// The next sound of a session: silence, then every sound that may be used, then silence again.
    static func sound(after current: StudySound?, isPlus: Bool) -> StudySound? {
        let allowed = StudySound.allCases.filter { isPlus || !$0.isPlus }
        guard let current, let i = allowed.firstIndex(of: current) else { return allowed.first }
        return i + 1 < allowed.count ? allowed[i + 1] : nil
    }
}

// MARK: - Keeping the screen on

enum ScreenAwakeRule {
    /// The screen may switch itself off again after this long without a touch.
    static let limit: TimeInterval = 10 * 60
    /// Pages that the voice turns count like a touch, but not for ever: somebody may have fallen asleep.
    static let voiceLimit: TimeInterval = 60 * 60

    /// `lastTouch`: the last thing the person did. `lastTurn`: the last time other words came on show, whoever did it.
    static func keepsOn(wanted: Bool, inFront: Bool, now: Date, lastTouch: Date, lastTurn: Date) -> Bool {
        guard wanted, inFront else { return false }
        let sinceTouch = now.timeIntervalSince(lastTouch)
        if sinceTouch < limit { return true }
        return sinceTouch < voiceLimit && now.timeIntervalSince(lastTurn) < limit
    }
}

// MARK: - Chapters

enum ChapterRule {
    /// True when moving on from `old` to `new` (first words on show) leaves a chapter behind.
    static func passedEnd(from old: Int, to new: Int, in chapters: [Chapter]) -> Bool {
        guard new > old, let before = Chapters.current(chapters, at: old), let after = Chapters.current(chapters, at: new) else {
            return false
        }
        return after.index > before.index
    }

    /// The word behind the chapter that holds `word`; the end of the text when there are no chapters.
    static func end(after word: Int, in chapters: [Chapter], total: Int) -> Int {
        Chapters.current(chapters, at: word)?.words.upperBound ?? total
    }
}

// MARK: - Pace

/// How fast somebody reads in silence: the words that were on show and how long they were.
enum PaceRule {
    /// Words read when the text moved on from `old` to a place that begins with `next`. Pictures are not words. 0 when the text
    /// moved back or jumped over something that was never on show.
    static func wordsRead(leaving old: Range<Int>, for next: Int, in text: ReadingText) -> Int {
        guard next > old.lowerBound, next <= old.upperBound else { return 0 }
        let pictures = text.pictureWords.reduce(0) { $0 + (($1 >= old.lowerBound && $1 < next) ? 1 : 0) }
        return next - old.lowerBound - pictures
    }
}

// MARK: - "Put it back"

/// What the Comfort button and the panel behind "Settings" change.
enum LookChangeRule {
    /// `now` with the look of `before`. Everything else that was changed meanwhile stays.
    static func putBack(_ before: ReaderSettings, in now: ReaderSettings) -> ReaderSettings {
        var s = now
        s.themeId = before.themeId
        s.fontId = before.fontId
        s.sizePt = before.sizePt
        s.cpl = before.cpl
        s.letterEm = before.letterEm
        s.lineHeight = before.lineHeight
        s.paragraphSpacing = before.paragraphSpacing
        s.ruler = before.ruler
        s.marginGuide = before.marginGuide
        s.comfortOn = before.comfortOn
        s.layout = before.layout
        return s
    }

    static func differs(_ before: ReaderSettings, _ now: ReaderSettings) -> Bool {
        putBack(before, in: now) != now
    }
}
