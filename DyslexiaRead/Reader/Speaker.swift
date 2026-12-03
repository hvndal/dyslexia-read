// Speaker.swift
// A small wrapper around AVSpeechSynthesizer for the reader. One utterance per page.
//
// - Audio session: .playback with mode .spokenAudio.
// - Voice: the one chosen in Settings when it speaks the document's language (or the language is unknown),
//   otherwise the best installed voice for the document language (premium, then enhanced, then default),
//   otherwise the best for the device language.
// - Rate: SpeechPlan.avRate(for:) from the Settings speed.
// - The word being spoken comes from willSpeakRangeOfSpeechString (an NSRange in UTF-16 units of the
//   utterance text). If no word callback arrives within SpeechPlan.fallbackDelay of the speech starting, the
//   highlight is driven by SpeechPlan.estimatedDurations with a timer, until a real callback shows up.
// - Callbacks from an utterance that was stopped or replaced are ignored (compared by identity), and only
//   didFinish moves on to the next page, so a stale event can never turn the page twice.
//
// App-target code (AVFoundation): written for the iOS 17 SDK, unverified until macOS CI.

import AVFoundation
import NaturalLanguage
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
        /// Settings speed, 0.6...1.4 (1.0 is the normal voice speed).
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

    private let synthesizer = AVSpeechSynthesizer()
    private let bridge = SpeakerBridge()
    private var current: AVSpeechUtterance?
    private var request: Request?
    private var heardWord = false
    private var timer: Task<Void, Never>?

    init() {
        bridge.owner = self
        synthesizer.delegate = bridge
    }

    // MARK: Control

    /// Speaks `r`, replacing anything that is being spoken.
    func start(_ r: Request) {
        stop()
        activateAudioSession()
        let utterance = AVSpeechUtterance(string: r.text)
        utterance.rate = SpeechPlan.avRate(for: r.rate)
        utterance.voice = Self.voice(languageCode: r.languageCode, preferredId: r.voiceId)
        current = utterance
        request = r
        heardWord = false
        synthesizer.speak(utterance)
    }

    /// Stops at once. Late callbacks from the stopped utterance are ignored.
    /// The synthesizer is only told to stop when an utterance of ours is live (or a paused one is left over
    /// from an interruption), so a stop right after `didFinish` cannot produce a stray cancel.
    func stop() {
        let hadUtterance = current != nil
        timer?.cancel()
        timer = nil
        current = nil
        request = nil
        heardWord = false
        if (hadUtterance || synthesizer.isPaused), synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    /// Stop, and give the audio session back so other apps' audio can resume.
    func shutdown() {
        stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [])
        try? session.setActive(true)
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
        onWord?(SpeechPlan.wordIndex(atUTF16: range.location, offsets: r.wordOffsets))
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
            self.estimate(r, elapsed: Date().timeIntervalSince(started))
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

    /// The voice to use. See the file header for the order of preference.
    static func voice(languageCode: String?, preferredId: String?) -> AVSpeechSynthesisVoice? {
        let document = (languageCode?.isEmpty == false) ? languageCode : nil
        if let id = preferredId, let chosen = AVSpeechSynthesisVoice(identifier: id) {
            if let document {
                if ReaderVoice.speaks(voiceLanguage: chosen.language, target: document) { return chosen }
            } else {
                return chosen
            }
        }
        let device = Locale.current.language.languageCode?.identifier ?? "en"
        let target = document ?? device
        let region = Locale.current.region?.identifier.lowercased()
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            ReaderVoice.speaks(voiceLanguage: $0.language, target: target)
        }
        return ReaderVoice.best(
            candidates,
            quality: { $0.quality.rawValue },
            regionMatches: { voice in
                guard let region else { return false }
                return voice.language.lowercased().hasSuffix("-" + region)
            },
            identifier: { $0.identifier })
    }

    /// Primary language of a text ("en", "de"), or nil when the sample is too short or too uncertain.
    static func detectLanguage(in text: String) -> String? {
        let sample = String(text.prefix(1200))
        guard sample.count >= 20 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        guard let top = recognizer.languageHypotheses(withMaximum: 1).first,
              top.key != .undetermined, top.value >= 0.5 else { return nil }
        let primary = ReaderVoice.primaryLanguage(top.key.rawValue)
        return primary.isEmpty ? nil : primary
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
