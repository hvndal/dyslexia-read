// ReaderR4Logic.swift
// The pure decisions behind the Round 4 reader features (docs/CONTRACT-R4.md): double-tap to listen from a sentence,
// and when the reader last left a document (for "Where was I?").
// Foundation and DRCore only (no UIKit, no SwiftUI, no AVFoundation), so it type-checks and is tested on Linux
// (applogic harness, Reader7LogicTests.swift). The UIKit and SwiftUI code elsewhere in this folder feeds numbers in
// and draws what comes out.
//
// Sentences are ranges of GLOBAL word indices (`Range<Int>`), as DRCore's `TextModel.sentenceRanges` gives them.
// DRCore owns the rest of the rules: Back 5 s (`SpeechPlan.wordIndex(goingBack:from:durations:)`), "Where was I?"
// (`ResumeRecap`), the rest reminder (`RestReminder`), One word at a time (`RSVPPlan`), Bold word starts (`BoldStart`)
// and Lagom Plus (`Entitlement`). This file only holds what the reader adds on top.

import Foundation
import DRCore

// MARK: - Double-tap

/// Two taps count as a double-tap when the second finger comes DOWN within `interval` seconds of the first finger's
/// LIFT, and within `distance` points of it (measured as iOS measures its own double-tap).
///
/// Why a window of our own: `UITapGestureRecognizer.require(toFail:)` on a two-tap recogniser makes EVERY single tap
/// wait for the system's multi-tap timeout (about a third of a second, not settable), so every page turn would lag.
/// Instead only a tap that lands ON A WORD waits, for 0.25 s after its lift, to see whether a second touch follows. A tap in the
/// margins or on blank space turns the page at once, as before.
enum DoubleTapRule {
    static let interval: TimeInterval = 0.25
    static let distance: Double = 30

    static func isSecondTap(firstAt t0: TimeInterval, _ p0: CGPoint, secondAt t1: TimeInterval, _ p1: CGPoint) -> Bool {
        let dt = t1 - t0
        guard dt.isFinite, dt >= 0, dt <= interval else { return false }
        let dx = Double(p1.x - p0.x), dy = Double(p1.y - p0.y)
        return (dx * dx + dy * dy).squareRoot() <= distance
    }
}

// MARK: - Sentences

enum SentenceMath {
    /// Where double-tap listening starts: the first word of the tapped word's sentence, but never before the first word
    /// of the page on show (a sentence that began on the previous page is read from the top of this page, so a
    /// double-tap never turns the page as a side effect). The tapped word itself when no sentence is known.
    static func listenStart(tappedWord: Int, sentences: [Range<Int>], pageWords: Range<Int>) -> Int {
        var start = tappedWord
        if let sentence = TextModel.sentence(containing: tappedWord, in: sentences) { start = sentence.lowerBound }
        if !pageWords.isEmpty {
            start = min(max(start, pageWords.lowerBound), pageWords.upperBound - 1)
        }
        return start
    }

    /// True when global word `word` begins a sentence (or no sentence data says otherwise).
    static func startsSentence(_ word: Int, sentences: [Range<Int>]) -> Bool {
        guard let sentence = TextModel.sentence(containing: word, in: sentences) else { return true }
        return sentence.lowerBound == word
    }

}

// MARK: - Where was I?

/// When the person last left each document (the reader closed, or the app went to the background with it open).
/// `Document.updated` is not this: the library only saves a position that changed. Kept in UserDefaults as a small
/// dictionary of document id to seconds since 1970, at most `limit` entries (the most recent).
enum ReaderLastLeft {
    static let defaultsKey = "lagom.reader.lastLeft.v1"
    static let limit = 200

    static func date(_ id: UUID, defaults: UserDefaults) -> Date? {
        guard let all = defaults.dictionary(forKey: defaultsKey), let t = all[id.uuidString] as? Double,
              t.isFinite else { return nil }
        return Date(timeIntervalSince1970: t)
    }

    static func mark(_ id: UUID, at date: Date, defaults: UserDefaults) {
        var all: [String: Double] = [:]
        for (k, v) in defaults.dictionary(forKey: defaultsKey) ?? [:] {
            if let t = v as? Double { all[k] = t }
        }
        all[id.uuidString] = date.timeIntervalSince1970
        if all.count > limit {
            let kept = all.sorted { $0.value > $1.value }.prefix(limit)
            all = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
        }
        defaults.set(all, forKey: defaultsKey)
    }
}
