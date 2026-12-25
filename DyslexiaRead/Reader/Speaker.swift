// Speaker.swift
// A small wrapper around AVSpeechSynthesizer for the reader. One utterance is a few whole sentences (see VoicePlan.swift).
//
// - Audio session: through `AudioSessionOwner`, so a study sound goes on when the voice stops.
// - Voice: chosen by VoiceCatalog (VoiceCatalog.swift): the one chosen in Settings when it speaks the document's
//   language (or the language is unknown), otherwise the best installed voice for the document language
//   (premium, then enhanced, then default), otherwise the best for the device language, otherwise English.
// - Rate: SpeechPlan.avRate(for:) from the Settings speed.
// - The word being spoken comes from willSpeakRangeOfSpeechString (an NSRange in UTF-16 units of the
//   utterance text). If no word callback arrives within SpeechPlan.fallbackDelay of the speech starting, the
//   highlight is driven by SpeechPlan.estimatedDurations with a timer, until a real callback shows up. `onNoWords` tells
//   the reader, which then hands over only what is on show, so the text never moves on a guess.
// - `finish(after:)` ends the speech early at a word, for a break at the end of a sentence.
// - Callbacks from an utterance that was stopped or replaced are ignored (compared by identity), and only
//   the end of the speech moves on, so a stale event can never move the text twice.
//
// App-target code (AVFoundation): written for the iOS 17 SDK, unverified until macOS CI.

import AVFoundation
import DRCore

@MainActor
final class Speaker {

    struct Request {
        /// Text of the utterance. Words are separated by one space or one newline.
        var text: String
        /// The words of `text`, for the estimate.
        var words: [String]
        /// UTF-16 start of each word inside `text`.
        var wordOffsets: [Int]
        /// Settings speed, 0.7...2.0 (1.0 is the normal voice speed), already limited to the free range without Plus.
        var rate: Double
        /// `AVSpeechSynthesisVoice.identifier` chosen in Settings, if any.
        var voiceId: String?
        /// Primary language of the document ("en", "de"), if it could be detected.
        var languageCode: String?
    }

    /// Index (into `Request.words`) of the word being spoken.
    var onWord: (@MainActor (Int) -> Void)?
    /// The utterance ended by itself.
    var onFinish: (@MainActor () -> Void)?
    /// The system paused or cancelled the utterance (a call, Siri, another app).
    var onInterrupted: (@MainActor () -> Void)?
    /// This voice does not say which word it speaks. `onWord` is an estimate from now on.
    var onNoWords: (@MainActor () -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private let bridge = SpeakerBridge()
    /// The optional downloaded voice. Its callbacks are passed straight on.
    private let natural = NaturalSpeaker()
    private var current: AVSpeechUtterance?
    private var request: Request?
    private var heardWord = false
    /// The last word that was reported.
    private var word = 0
    /// The speech ends after this word.
    private var lastWord: Int?
    /// The synthesizer was told to stop after the word it is saying.
    private var stopSent = false
    private var timer: Task<Void, Never>?
    private var estimating = false

    init() {
        bridge.owner = self
        synthesizer.delegate = bridge
        natural.onWord = { [weak self] in self?.naturalWord($0) }
        natural.onFinish = { [weak self] in self?.onFinish?() }
        natural.onInterrupted = { [weak self] in self?.onInterrupted?() }
    }

    // MARK: Control

    /// Speaks `r`, replacing anything that is being spoken.
    func start(_ r: Request) {
        stop()
        AudioSessionOwner.shared.claim(.pageVoice)
        request = r
        if let voice = Self.naturalVoice(voiceId: r.voiceId, languageCode: r.languageCode) {
            natural.start(words: r.words, language: voice.language, style: voice.style, rate: r.rate)
            return
        }
        let utterance = AVSpeechUtterance(string: r.text)
        utterance.rate = SpeechPlan.avRate(for: r.rate)
        utterance.voice = Self.voice(languageCode: r.languageCode, preferredId: r.voiceId)
        current = utterance
        synthesizer.speak(utterance)
    }

    /// The natural voice when it was chosen, is downloaded and speaks this language; nil for the system voice.
    static func naturalVoice(voiceId: String?, languageCode: String?) -> (style: String, language: String)? {
        guard let style = NaturalVoice.style(fromVoiceId: voiceId), NaturalVoiceStore.shared.isInstalled,
              let language = NaturalVoice.language(for: languageCode) else { return nil }
        return (style, language)
    }

    /// Ends the speech after the word at `index` instead of at the end of the request; `onFinish` follows as usual. Returns
    /// the last word that will be said. nil: the voice does not tell its words, so it speaks to the end of the request.
    ///
    /// The natural voice speaks in pieces of up to 300 characters and only knows when a piece ends, so it ends with the piece.
    func finish(after index: Int) -> Int? {
        guard let r = request, !r.words.isEmpty else { return nil }
        let index = min(max(index, word), r.words.count - 1)
        if current == nil {
            guard let piece = NaturalVoiceText.pieces(of: r.words).first(where: { $0.contains(index) }) else { return nil }
            lastWord = piece.upperBound - 1
        } else {
            guard !estimating || heardWord else { return nil }
            lastWord = index
            if heardWord, word == index { stopAfterThisWord(r) }
        }
        return lastWord
    }

    /// Stops at once. Late callbacks from the stopped utterance are ignored.
    /// The synthesizer is only told to stop when an utterance of ours is live (or a paused one is left over
    /// from an interruption), so a stop right after `didFinish` cannot produce a stray cancel.
    func stop() {
        natural.stop()
        let hadUtterance = current != nil
        timer?.cancel()
        timer = nil
        current = nil
        request = nil
        heardWord = false
        estimating = false
        word = 0
        lastWord = nil
        stopSent = false
        if (hadUtterance || synthesizer.isPaused), synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    /// Stop, and give the audio session back so other apps' audio can resume.
    func shutdown() {
        stop()
        AudioSessionOwner.shared.release(.pageVoice)
    }

    private func naturalWord(_ index: Int) {
        if let lastWord, index > lastWord {
            endEarly()
            return
        }
        word = index
        onWord?(index)
    }

    /// At the end of the text the utterance ends by itself.
    private func stopAfterThisWord(_ r: Request) {
        guard !stopSent, word < r.words.count - 1 else { return }
        stopSent = true
        synthesizer.stopSpeaking(at: .word)
    }

    /// The word asked for in `finish(after:)` was said.
    private func endEarly() {
        stop()
        onFinish?()
    }

    // MARK: Events (called by the bridge on the main thread)

    fileprivate func didStart(_ id: ObjectIdentifier) {
        guard isCurrent(id) else { return }
        armFallback()
    }

    fileprivate func willSpeak(_ range: NSRange, _ id: ObjectIdentifier) {
        guard isCurrent(id), let r = request else { return }
        heardWord = true
        timer?.cancel()
        timer = nil
        let index = SpeechPlan.wordIndex(atUTF16: range.location, offsets: r.wordOffsets)
        if let lastWord, index > lastWord {
            endEarly()
            return
        }
        word = index
        onWord?(index)
        if index == lastWord, isCurrent(id) { stopAfterThisWord(r) }
    }

    fileprivate func didFinish(_ id: ObjectIdentifier) {
        guard isCurrent(id) else { return }
        timer?.cancel()
        timer = nil
        current = nil
        request = nil
        onFinish?()
    }

    fileprivate func didPauseOrCancel(_ id: ObjectIdentifier) {
        guard isCurrent(id) else { return }
        if let lastWord, word >= lastWord {
            // Cancelled by `finish(after:)`, not by the system.
            endEarly()
            return
        }
        timer?.cancel()
        timer = nil
        current = nil
        request = nil
        onInterrupted?()
    }

    private func isCurrent(_ id: ObjectIdentifier) -> Bool {
        guard let current else { return false }
        return ObjectIdentifier(current) == id
    }

    // MARK: Fallback timing

    /// Waits `SpeechPlan.fallbackDelay` after speech starts. If the voice has sent no word callback by then,
    /// the highlight follows estimated word durations instead.
    private func armFallback() {
        timer?.cancel()
        guard let r = request else { return }
        let started = Date()
        timer = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(SpeechPlan.fallbackDelay * 1_000_000_000))
            guard let self, !Task.isCancelled, !self.heardWord, self.request != nil else { return }
            self.estimating = true
            self.estimate(r, elapsed: Date().timeIntervalSince(started))
            self.onNoWords?()
        }
    }

    private func estimate(_ r: Request, elapsed: Double) {
        let durations = SpeechPlan.estimatedDurations(words: r.words, rate: r.rate)
        guard let start = SpeechTimeline.position(atElapsed: elapsed, durations: durations) else { return }
        timer = Task { @MainActor [weak self] in
            var index = start.index
            var wait = start.remaining
            while !Task.isCancelled {
                guard let self, !self.heardWord, self.request != nil else { return }
                self.onWord?(index)
                let nanos = UInt64(max(0.02, wait) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanos)
                index += 1
                if index >= durations.count { return }
                wait = durations[index]
            }
        }
    }

    // MARK: Voices and language

    /// The voice to use. See `VoiceCatalog.voice(languageCode:preferredId:)` for the order of preference.
    static func voice(languageCode: String?, preferredId: String?) -> AVSpeechSynthesisVoice? {
        VoiceCatalog.voice(languageCode: languageCode, preferredId: preferredId)
    }

    /// Primary language of a text ("en", "de"), or nil when the sample is too short or too uncertain.
    /// See `DocumentLanguage`.
    static func detectLanguage(in text: String) -> String? {
        DocumentLanguage.detect(in: text)
    }
}

// MARK: - Delegate bridge

/// AVSpeechSynthesizer holds its delegate weakly, so the Speaker keeps this object. Events are handed to the
/// main actor in the order they arrive.
private final class SpeakerBridge: NSObject, AVSpeechSynthesizerDelegate {
    weak var owner: Speaker?

    private func onMain(_ work: @escaping @MainActor (Speaker) -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                if let speaker = owner { work(speaker) }
            }
        } else {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    if let speaker = self?.owner { work(speaker) }
                }
            }
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        onMain { $0.didStart(id) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           willSpeakRangeOfSpeechString characterRange: NSRange,
                           utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        onMain { $0.willSpeak(characterRange, id) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        onMain { $0.didFinish(id) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        onMain { $0.didPauseOrCancel(id) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        onMain { $0.didPauseOrCancel(id) }
    }
}
