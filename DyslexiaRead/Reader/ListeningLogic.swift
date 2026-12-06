// ListeningLogic.swift
// Pure decisions for Listen mode: what the lock screen shows, how far a skip goes, how the sleep timer is
// labelled and stepped, what happens on an audio interruption or a route change, and what the strip above the
// bottom bar says. Foundation only (no MediaPlayer, no AVFoundation, no UIKit), so it type-checks and can be
// tested on Linux. The raw numbers below are the values of the Apple enums, named where they are used.

import Foundation

// MARK: - Lock screen numbers

enum ListenProgress {
    /// Words spoken per second at the normal voice speed. An estimate: the lock screen only needs a
    /// believable bar, and the real voice speed depends on the voice and the text.
    static let wordsPerSecond = 2.6

    /// Length of the whole text in "seconds at normal speed".
    static func duration(totalWords: Int) -> Double {
        Double(max(0, totalWords)) / wordsPerSecond
    }

    /// Where the voice is, in the same unit as `duration`. Never past the end.
    static func elapsed(word: Int, totalWords: Int) -> Double {
        let w = min(max(0, word), max(0, totalWords))
        return Double(w) / wordsPerSecond
    }

    /// 0 while paused, otherwise the Settings speed, so the system moves the bar at the right pace.
    static func playbackRate(playing: Bool, speed: Double) -> Double {
        guard playing else { return 0 }
        return min(max(speed, 0.5), 2.0)
    }

    /// The word to jump to for a skip of `seconds` (negative = back), from `word`. Stays inside the text.
    /// `speed` is the Settings speed, so 30 s means 30 s of listening at that speed.
    static func skipTarget(from word: Int, seconds: Double, speed: Double, totalWords: Int) -> Int {
        guard totalWords > 0 else { return 0 }
        let rate = min(max(speed, 0.5), 2.0)
        let moved = Int((seconds * wordsPerSecond * rate).rounded())
        return min(max(0, word + moved), totalWords - 1)
    }
}

// MARK: - Sleep timer

enum SleepTimer {
    /// The same list Settings offers (0 = off). Stepping goes through it in order and wraps.
    static let steps: [Int] = [0, 10, 15, 30, 45, 60]

    /// The next step after `current`. An unknown value counts as off, so it moves to the first real step.
    static func next(after current: Int) -> Int {
        guard let i = steps.firstIndex(of: current) else { return steps[1] }
        return steps[(i + 1) % steps.count]
    }

    /// Whole minutes left, rounded up (so "1 min" shows until the very end). 0 or less means it is time.
    static func minutesLeft(deadline: Date, now: Date) -> Int {
        let seconds = deadline.timeIntervalSince(now)
        guard seconds > 0 else { return 0 }
        return Int((seconds / 60).rounded(.up))
    }

    /// Whole minutes for a remaining time in seconds, rounded up. 0 only when nothing is left.
    static func minutes(fromRemaining seconds: TimeInterval) -> Int {
        guard seconds > 0 else { return 0 }
        return Int((seconds / 60).rounded(.up))
    }
}

// MARK: - Audio interruptions and routes

enum ListenInterruption {
    enum Decision: Equatable { case pause, resume, ignore }

    /// `AVAudioSession.InterruptionType`: began = 1, ended = 0.
    /// `AVAudioSession.InterruptionOptions.shouldResume` = 1.
    static func decision(typeRaw: UInt, optionsRaw: UInt) -> Decision {
        switch typeRaw {
        case 1: return .pause
        case 0: return (optionsRaw & 1) != 0 ? .resume : .ignore
        default: return .ignore
        }
    }

    /// `AVAudioSession.RouteChangeReason.oldDeviceUnavailable` = 2: headphones were unplugged or a
    /// Bluetooth device went away. The voice must not suddenly come out of the speaker.
    static func shouldPauseOnRouteChange(reasonRaw: UInt) -> Bool {
        reasonRaw == 2
    }
}

// MARK: - The strip above the bottom bar

enum ListenStrip {
    enum Content: Equatable {
        case none, listening, sleepEnded, tiredNudge
        /// The Word card for a word the person pressed (CONTRACT-R3 section 4).
        case wordCard
        /// The one-time "Press and hold a word to hear it" hint.
        case wordHint
        /// "Where was I?": the last sentences read before the stop point, with "Continue" (CONTRACT-R4 section 4).
        case recap
        /// The rest reminder offered at a page turn (CONTRACT-R4 section 4).
        case rest
    }

    /// One thing at a time, in this order:
    /// 1. the Word card (the person just asked for it; opening it stops listening, and starting to listen closes it),
    /// 2. the listening bar,
    /// 3. the sleep note (only when the voice is stopped),
    /// 4. the tired nudge (never while listening),
    /// 5. the one-time hint, which is the quietest and gives way to everything else.
    /// Round 4: the recap card comes right after the listening bar (it is offered when a text is opened, and listening
    /// closes it), and the rest reminder right after the recap (it only appears at a page turn, never while listening).
    static func content(listening: Bool, sleepEnded: Bool, tiredNudge: Bool,
                        wordCard: Bool = false, wordHint: Bool = false,
                        recap: Bool = false, rest: Bool = false) -> Content {
        if wordCard { return .wordCard }
        if listening { return .listening }
        if recap { return .recap }
        if rest { return .rest }
        if sleepEnded { return .sleepEnded }
        if tiredNudge { return .tiredNudge }
        if wordHint { return .wordHint }
        return .none
    }
}
