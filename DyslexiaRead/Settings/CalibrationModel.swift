import Foundation
import Observation
import DRCore

// State machine behind "Find my fastest font".
//
//   intro -> ready -> reading -> question -> next -> ready -> ... -> results
//
// It knows nothing about SwiftUI or the app model, so it can be type-checked and exercised on Linux.
// The view hands in the font ids and passages, and a clock, so tests can fake time.
//
// Honest-testing rules:
//  - no timeout and no countdown: the reader decides when they are done
//  - the passage is hidden once "I finished" is tapped, so the question tests what was read
//  - a wrong answer is kept in the list but not timed (Calibration.rank does that)
//  - the seed that orders fonts and passages comes from the clock once per run, here, not in DRCore

@MainActor
@Observable
final class CalibrationModel {
    enum Phase: Equatable {
        case intro      // explains the test
        case ready      // waiting for Start; the passage is not shown yet
        case reading    // passage shown, timer running
        case question   // passage hidden, one question
        case next       // between passages
        case results
    }

    /// A finish tap sooner than this is treated as an accidental double tap and the passage is offered again.
    static let minimumReadingSeconds: Double = 2.0

    private(set) var phase: Phase = .intro
    private(set) var trials: [CalibrationTrial] = []
    /// Index into `trials` of the passage in progress.
    private(set) var trialIndex: Int = 0
    private(set) var results: [TrialResult] = []
    /// Ranked scores, filled in when the last answer is given.
    private(set) var scores: [FontScore] = []
    /// True right after a finish tap that was too quick to be a real read.
    private(set) var lastFinishWasTooQuick = false
    /// True right after a passage was dropped because the app left the foreground while it was being read.
    private(set) var lastReadWasInterrupted = false
    /// Seed used for the current run. A new one is made for every run.
    private(set) var seed: UInt64

    let fontIds: [String]
    let passages: [CalibrationPassage]

    @ObservationIgnored private let now: () -> ContinuousClock.Instant
    @ObservationIgnored private var startedAt: ContinuousClock.Instant?
    @ObservationIgnored private var pendingSeconds: Double = 0

    init(
        fontIds: [String],
        passages: [CalibrationPassage],
        now: @escaping () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.fontIds = fontIds
        self.passages = passages
        self.now = now
        self.seed = CalibrationModel.timeSeed(after: nil)
    }

    // MARK: Read-only helpers for the view

    var trialCount: Int { trials.count }

    /// 1-based number of the passage in progress.
    var trialNumber: Int { min(trialIndex + 1, max(trials.count, 1)) }

    var currentTrial: CalibrationTrial? {
        trialIndex >= 0 && trialIndex < trials.count ? trials[trialIndex] : nil
    }

    var currentPassage: CalibrationPassage? {
        guard let trial = currentTrial else { return nil }
        return passages.first { $0.id == trial.passageId }
    }

    /// False when there are no fonts or no passages to test. The view shows a plain message then.
    var canRun: Bool { !fontIds.isEmpty && !passages.isEmpty }

    /// The fastest font whose answer was right. Nil when nothing could be timed.
    var fastest: FontScore? { scores.first { $0.wpm != nil } }

    // MARK: Transitions. A call in the wrong phase does nothing, so a double tap is harmless.

    /// intro -> ready
    func begin() {
        guard phase == .intro, canRun else { return }
        startRun(after: nil)
    }

    /// ready -> reading. The clock starts now.
    func start() {
        guard phase == .ready, currentPassage != nil else { return }
        lastFinishWasTooQuick = false
        lastReadWasInterrupted = false
        startedAt = now()
        phase = .reading
    }

    /// reading -> question (or back to ready when the tap was far too quick to be a real read).
    func finishReading() {
        guard phase == .reading else { return }
        let seconds = elapsedSeconds()
        startedAt = nil
        if seconds < CalibrationModel.minimumReadingSeconds {
            lastFinishWasTooQuick = true
            phase = .ready
            return
        }
        pendingSeconds = seconds
        phase = .question
    }

    /// reading -> ready, when the app leaves the foreground mid-passage. The clock keeps running while the app is
    /// away, so that time is thrown away rather than paused (the passage stayed on screen meanwhile) and the same
    /// passage is offered again. Any other phase is left alone: in `.question` the time is already taken.
    func interrupt() {
        guard phase == .reading else { return }
        startedAt = nil
        lastFinishWasTooQuick = false
        lastReadWasInterrupted = true
        phase = .ready
    }

    /// question -> next, or question -> results after the last passage.
    func answer(_ optionIndex: Int) {
        guard phase == .question, let trial = currentTrial, let passage = currentPassage else { return }
        results.append(TrialResult(
            fontId: trial.fontId,
            passageId: trial.passageId,
            seconds: pendingSeconds,
            correct: optionIndex == passage.answerIndex
        ))
        if trialIndex + 1 >= trials.count {
            scores = Calibration.rank(results, passages: passages)
            phase = .results
        } else {
            phase = .next
        }
    }

    /// next -> ready
    func advance() {
        guard phase == .next else { return }
        trialIndex += 1
        phase = .ready
    }

    /// results -> ready, with a new seed so the fonts and passages are dealt differently.
    func runAgain() {
        guard canRun else { return }
        startRun(after: seed)
    }

    // MARK: Private

    private func startRun(after previous: UInt64?) {
        seed = CalibrationModel.timeSeed(after: previous)
        trials = Calibration.plan(fontIds: fontIds, passages: passages, seed: seed)
        trialIndex = 0
        results = []
        scores = []
        startedAt = nil
        pendingSeconds = 0
        lastFinishWasTooQuick = false
        lastReadWasInterrupted = false
        phase = trials.isEmpty ? .results : .ready
    }

    private func elapsedSeconds() -> Double {
        guard let startedAt = startedAt else { return 0 }
        let parts = startedAt.duration(to: now()).components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }

    /// Milliseconds since 1970. Taking the maximum with the previous seed + 1 guarantees a run never
    /// repeats the seed of the one before it, even if the clock did not move.
    nonisolated private static func timeSeed(after previous: UInt64?) -> UInt64 {
        let millis = UInt64(max(0, Date().timeIntervalSince1970 * 1000))
        if let previous = previous { return max(millis, previous &+ 1) }
        return millis
    }
}
